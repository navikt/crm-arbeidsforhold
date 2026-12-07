/**
 * Reads the P360 case of an Access Request live from P360 for Arbeidsforhold Admin, and lets users with the
 * download permission fetch a single file without storing it in Salesforce.
 *
 * A load makes at most two SIF calls: `CaseService/GetCases` by stored case number, or by external reference
 * (`ACCESS_REQUEST:<Access Request Id>`) when no case number is stored, followed by `DocumentService/GetDocuments`
 * for the validated case.
 * When P360 cannot answer, the view falls back to the P360 references stored in Salesforce and states why.
 *
 * Access: the custom permission `AAREG_P360_Case_View` and read access to the Access Request record (checked in
 * user mode) are required. The stored P360 references and archive job status are then read in system mode, because
 * they are a subset of what the live P360 view shows the same user. Responses are mapped to view classes; raw
 * P360 JSON, P360 error text and contact e-mail addresses never reach the browser or the log.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Case View
 * @see AAREG_P360CaseViewController
 */
public with sharing class P360_CaseViewService {
    /** Custom permission required to see the case view. */
    public static final String CASE_VIEW_PERMISSION = 'AAREG_P360_Case_View';
    /** Custom permission required to download a P360 file. */
    public static final String FILE_DOWNLOAD_PERMISSION = 'AAREG_P360_File_Download';
    /** View source when the data came live from P360. */
    public static final String SOURCE_P360 = 'P360';
    /** View source when the data is the fallback stored in Salesforce. */
    public static final String SOURCE_SALESFORCE = 'SALESFORCE';

    private static final String DOWNLOAD_ACTION = 'P360_FILE_DOWNLOAD';
    private static final String FALLBACK_SUFFIX = ' Viser lagra data frå Salesforce.';
    private static final String OUTSIDE_SALESFORCE = 'Oppretta utanfor Salesforce';
    private static final String CASE_EXTERNAL_ID_PREFIX = 'ACCESS_REQUEST:';
    private static final Integer MAX_JOBS = 50;
    /** Time zone used when a P360 timestamp does not include an explicit offset. */
    private static final String P360_TIME_ZONE = 'Europe/Oslo';
    private static final Pattern CASE_NUMBER = Pattern.compile('^[0-9]{2}/[0-9]{1,7}$');
    private static final Pattern DOCUMENT_NUMBER = Pattern.compile('^[0-9]{2}/[0-9]{1,7}-[0-9]{1,6}$');
    private static final Pattern P360_DATETIME = Pattern.compile(
        '^(\\d{4}-\\d{2}-\\d{2}[T ]\\d{2}:\\d{2}:\\d{2})(?:\\.\\d+)?(Z|[+-]\\d{2}:?\\d{2})?$'
    );
    private static final Pattern RECNO = Pattern.compile('^[0-9]{1,12}$');
    private static final Map<String, String> CONTENT_TYPES = new Map<String, String>{
        'PDF' => 'application/pdf',
        'HTML' => 'text/html',
        'HTM' => 'text/html',
        'TXT' => 'text/plain',
        'XML' => 'application/xml',
        'PNG' => 'image/png',
        'JPG' => 'image/jpeg',
        'JPEG' => 'image/jpeg',
        'DOC' => 'application/msword',
        'DOCX' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'XLSX' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
    };

    private final P360_IRpcClient client;

    /**
     * Creates a service that uses the RPC client selected by {@link P360_AdapterFactory}.
     */
    public P360_CaseViewService() {
        this.client = null;
    }

    @TestVisible
    private P360_CaseViewService(P360_IRpcClient client) {
        this.client = client;
    }

    /**
     * Returns the P360 case, documents and files for an Access Request, or the stored fallback with a reason.
     *
     * @param accessRequestId Access Request Id.
     * @return CaseView Live view from P360, or stored data with `fallbackReason` set.
     * @throws CaseViewAccessException When the user lacks `AAREG_P360_Case_View` or cannot read the record.
     */
    public CaseView getCaseView(Id accessRequestId) {
        requirePermission(CASE_VIEW_PERMISSION);
        StoredCase stored = loadStoredCase(accessRequestId);
        CaseView view = stored.toView();
        view.canDownload = FeatureManagement.checkPermission(FILE_DOWNLOAD_PERMISSION);

        P360_Integration_Setting__c settings = P360_Integration_Setting__c.getOrgDefaults();
        if (settings != null && settings.Use_Mock_Transport__c == true) {
            return fallback(view, 'P360-transporten er slått av i dette miljøet.');
        }
        try {
            Map<String, Object> p360Case = findCase(stored);
            if (p360Case == null) {
                return fallback(view, 'P360 fann ikkje saka.');
            }
            String caseNumber = text(p360Case.get('CaseNumber'));
            List<Object> documents = findDocuments(caseNumber);
            return liveView(view, p360Case, documents, stored, settings);
        } catch (LookupFailureException failure) {
            return fallback(view, failure.getMessage());
        } catch (P360_TimeoutException error) {
            logFailure(accessRequestId, error.getTypeName(), null);
            return fallback(view, 'P360 svarte ikkje i tide.');
        } catch (P360_ConfigException error) {
            return fallback(view, 'P360 er ikkje sett opp i dette miljøet.');
        } catch (P360_IntegrationException error) {
            logFailure(accessRequestId, error.getTypeName(), null);
            return fallback(view, 'P360 kunne ikkje nåast.');
        }
    }

    /**
     * Fetches one file from P360 and returns it to the caller without storing it in Salesforce. Every attempt,
     * also a denied one, writes an `AAREG_Admin_Action__c` audit record without file content.
     *
     * @param accessRequestId Access Request Id whose P360 case must own the document.
     * @param documentNumber P360 document number, for example `26/00042-1`.
     * @param fileRecno P360 file recno.
     * @return FileContent File name, content type and Base64 content.
     * @throws CaseViewAccessException When the user lacks a permission or the document belongs to another case.
     * @throws CaseViewException When P360 cannot return the file.
     */
    public FileContent downloadFile(Id accessRequestId, String documentNumber, String fileRecno) {
        Audit audit = new Audit(accessRequestId, documentNumber);
        try {
            requirePermission(CASE_VIEW_PERMISSION);
        } catch (CaseViewAccessException denied) {
            throw audit.deny('NO_CASE_VIEW_PERMISSION', denied.getMessage());
        }

        StoredCase stored;
        try {
            stored = loadStoredCase(accessRequestId);
        } catch (CaseViewAccessException denied) {
            throw audit.deny('ACCESS_REQUEST_NOT_VISIBLE', denied.getMessage());
        }

        if (!FeatureManagement.checkPermission(FILE_DOWNLOAD_PERMISSION)) {
            throw audit.deny('NO_FILE_DOWNLOAD_PERMISSION', 'Du har ikkje løyve til å laste ned filer frå P360.');
        }
        if (
            String.isBlank(documentNumber) ||
            String.isBlank(fileRecno) ||
            !DOCUMENT_NUMBER.matcher(documentNumber).matches() ||
            !RECNO.matcher(fileRecno).matches()
        ) {
            throw audit.deny('INVALID_INPUT', 'Ugyldig dokument eller fil.');
        }
        P360_Integration_Setting__c settings = P360_Integration_Setting__c.getOrgDefaults();
        if (settings != null && settings.Use_Mock_Transport__c == true) {
            throw audit.deny('MOCK_TRANSPORT_ENABLED', 'P360-transporten er slått av i dette miljøet.');
        }

        String caseNumber = stored.caseNumber;
        if (String.isBlank(caseNumber)) {
            try {
                Map<String, Object> p360Case = findCase(stored);
                caseNumber = p360Case == null ? null : text(p360Case.get('CaseNumber'));
            } catch (LookupFailureException failure) {
                throw audit.fail('P360_LOOKUP_FAILED', 'Kunne ikkje finne saka i P360.');
            } catch (P360_IntegrationException error) {
                logFailure(accessRequestId, error.getTypeName(), null);
                throw audit.fail(error.getTypeName(), 'Kunne ikkje finne saka i P360.');
            }
        }
        if (String.isBlank(caseNumber) || !CASE_NUMBER.matcher(caseNumber).matches()) {
            throw audit.deny('CASE_NOT_FOUND', 'Dokumentet høyrer ikkje til saka.');
        }
        if (!documentNumber.startsWith(caseNumber + '-')) {
            throw audit.deny('DOCUMENT_NOT_IN_CASE', 'Dokumentet høyrer ikkje til saka.');
        }

        Map<String, Object> document;
        try {
            List<Object> documents = documentsOf(
                call(
                    'DocumentService',
                    'GetDocuments',
                    new Map<String, Object>{ 'DocumentNumber' => documentNumber, 'IncludeFileData' => true }
                )
            );
            document = null;
            for (Object item : documents) {
                Map<String, Object> candidate = (Map<String, Object>) item;
                if (text(candidate.get('DocumentNumber')) == documentNumber) {
                    if (document != null) {
                        throw new LookupFailureException('P360 svarte med eit ukjent format.');
                    }
                    document = candidate;
                }
            }
        } catch (LookupFailureException failure) {
            throw audit.fail('P360_LOOKUP_FAILED', 'Kunne ikkje hente fila frå P360. ' + failure.getMessage());
        } catch (P360_IntegrationException error) {
            logFailure(accessRequestId, error.getTypeName(), null);
            throw audit.fail(error.getTypeName(), 'Kunne ikkje hente fila frå P360.');
        }
        if (
            document == null ||
            text(document.get('DocumentNumber')) != documentNumber ||
            text(document.get('CaseNumber')) != caseNumber
        ) {
            throw audit.deny('DOCUMENT_NOT_IN_CASE', 'Dokumentet høyrer ikkje til saka.');
        }
        Map<String, Object> file = findFile(document, fileRecno);
        if (file == null || String.isBlank(text(file.get('Base64Data')))) {
            throw audit.fail('FILE_NOT_AVAILABLE', 'P360 returnerte ikkje innhaldet i fila.');
        }

        FileContent content = new FileContent();
        String format = text(file.get('Format'));
        String title = text(file.get('Title'));
        content.fileName = fileName(title, format);
        content.contentType = contentType(format);
        content.base64Data = text(file.get('Base64Data'));
        audit.succeed(text(file.get('Recno')));
        return content;
    }

    private static void requirePermission(String permissionName) {
        if (!FeatureManagement.checkPermission(permissionName)) {
            throw new CaseViewAccessException('Du har ikkje tilgang til P360-saka.');
        }
    }

    private static StoredCase loadStoredCase(Id accessRequestId) {
        if (accessRequestId == null || accessRequestId.getSObjectType() != Access_Request__c.SObjectType) {
            throw new CaseViewAccessException('Du har ikkje tilgang til P360-saka.');
        }
        List<Access_Request__c> visible;
        try {
            visible = [
                SELECT Id
                FROM Access_Request__c
                WHERE Id = :accessRequestId
                WITH USER_MODE
                LIMIT 1
            ];
        } catch (QueryException accessFailure) {
            throw new CaseViewAccessException('Du har ikkje tilgang til P360-saka.');
        }
        if (visible.isEmpty()) {
            throw new CaseViewAccessException('Du har ikkje tilgang til P360-saka.');
        }
        StoredCase stored = new StoredCase();
        stored.accessRequestId = accessRequestId;
        Access_Request__c accessRequest = [
            SELECT Id, Name, P360_Case_Number__c, LastModifiedDate
            FROM Access_Request__c
            WHERE Id = :accessRequestId
            WITH SYSTEM_MODE
        ];
        stored.accessRequestName = accessRequest.Name;
        stored.caseNumber = accessRequest.P360_Case_Number__c;
        stored.storedAt = accessRequest.LastModifiedDate;

        for (Application__c application : [
            SELECT P360_Document_Number__c
            FROM Application__c
            WHERE Access_Request__c = :accessRequestId AND P360_Document_Number__c != NULL
            WITH SYSTEM_MODE
            ORDER BY CreatedDate
        ]) {
            stored.addDocument(application.P360_Document_Number__c, 'Søknad');
        }
        for (Application_Decision__c decision : [
            SELECT P360_Document_Number__c
            FROM Application_Decision__c
            WHERE Application__r.Access_Request__c = :accessRequestId AND P360_Document_Number__c != NULL
            WITH SYSTEM_MODE
            ORDER BY CreatedDate
        ]) {
            stored.addDocument(decision.P360_Document_Number__c, 'Vedtak');
        }
        for (Agreement__c agreement : [
            SELECT P360_Document_Number__c
            FROM Agreement__c
            WHERE Access_Request__c = :accessRequestId AND P360_Document_Number__c != NULL
            WITH SYSTEM_MODE
            ORDER BY CreatedDate
        ]) {
            stored.addDocument(agreement.P360_Document_Number__c, 'Avtale');
        }
        AggregateResult latestApplicationUpdate = [
            SELECT MAX(LastModifiedDate) latest
            FROM Application__c
            WHERE Access_Request__c = :accessRequestId
            WITH SYSTEM_MODE
        ];
        updateStoredAt(stored, (Datetime) latestApplicationUpdate.get('latest'));
        AggregateResult latestDecisionUpdate = [
            SELECT MAX(LastModifiedDate) latest
            FROM Application_Decision__c
            WHERE Application__r.Access_Request__c = :accessRequestId
            WITH SYSTEM_MODE
        ];
        updateStoredAt(stored, (Datetime) latestDecisionUpdate.get('latest'));
        AggregateResult latestAgreementUpdate = [
            SELECT MAX(LastModifiedDate) latest
            FROM Agreement__c
            WHERE Access_Request__c = :accessRequestId
            WITH SYSTEM_MODE
        ];
        updateStoredAt(stored, (Datetime) latestAgreementUpdate.get('latest'));
        for (P360_Archive_Job__c job : [
            SELECT Name, Archive_Event_Type__c, Status__c, Last_Attempt_Date__c, Last_Error_Code__c, LastModifiedDate
            FROM P360_Archive_Job__c
            WHERE Access_Request__c = :accessRequestId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC
            LIMIT :MAX_JOBS
        ]) {
            JobView jobView = new JobView();
            jobView.name = job.Name;
            jobView.eventType = job.Archive_Event_Type__c;
            jobView.status = job.Status__c;
            jobView.lastAttemptDate = job.Last_Attempt_Date__c;
            jobView.lastErrorCode = job.Last_Error_Code__c;
            stored.jobs.add(jobView);
            updateStoredAt(stored, job.LastModifiedDate);
        }
        return stored;
    }

    private static void updateStoredAt(StoredCase stored, Datetime modifiedAt) {
        if (modifiedAt != null && modifiedAt > stored.storedAt) {
            stored.storedAt = modifiedAt;
        }
    }

    private Map<String, Object> findCase(StoredCase stored) {
        Map<String, Object> parameter = String.isNotBlank(stored.caseNumber)
            ? new Map<String, Object>{ 'CaseNumber' => stored.caseNumber }
            : new Map<String, Object>{
                  'ExternalId' => new Map<String, Object>{
                      'Id' => externalCaseId(stored.accessRequestId),
                      'Type' => AAREG_ApplicationArchiveRequestBuilder.externalSystem()
                  }
              };
        parameter.put('IncludeDocuments', false);
        Map<String, Object> result = call('CaseService', 'GetCases', parameter);
        Object rawCases = result.get('Cases');
        if (!(rawCases instanceof List<Object>)) {
            throw new LookupFailureException('P360 svarte med eit ukjent format.');
        }
        List<Object> cases = (List<Object>) rawCases;
        if (cases.isEmpty()) {
            return null;
        }
        if (cases.size() != 1 || !(cases[0] instanceof Map<String, Object>)) {
            throw new LookupFailureException('P360 svarte med eit ukjent format.');
        }
        Map<String, Object> p360Case = (Map<String, Object>) cases[0];
        String caseNumber = text(p360Case.get('CaseNumber'));
        if (String.isBlank(caseNumber) || !CASE_NUMBER.matcher(caseNumber).matches()) {
            throw new LookupFailureException('P360 svarte med eit ukjent format.');
        }
        if (String.isNotBlank(stored.caseNumber)) {
            if (caseNumber != stored.caseNumber) {
                throw new LookupFailureException('P360 svarte med eit ukjent format.');
            }
        } else {
            Map<String, Object> externalId = child(p360Case, 'ExternalId');
            if (
                text(externalId.get('Id')) != externalCaseId(stored.accessRequestId) ||
                text(externalId.get('Type')) != AAREG_ApplicationArchiveRequestBuilder.externalSystem()
            ) {
                throw new LookupFailureException('P360 svarte med eit ukjent format.');
            }
        }
        return p360Case;
    }

    private List<Object> findDocuments(String caseNumber) {
        if (String.isBlank(caseNumber) || !CASE_NUMBER.matcher(caseNumber).matches()) {
            throw new LookupFailureException('P360 svarte med eit ukjent format.');
        }
        List<Object> documents = documentsOf(
            call('DocumentService', 'GetDocuments', new Map<String, Object>{ 'CaseNumber' => caseNumber })
        );
        for (Object item : documents) {
            Map<String, Object> document = (Map<String, Object>) item;
            if (text(document.get('CaseNumber')) != caseNumber) {
                throw new LookupFailureException('P360 svarte med eit ukjent format.');
            }
        }
        return documents;
    }

    private static List<Object> documentsOf(Map<String, Object> result) {
        Object rawDocuments = result.get('Documents');
        if (!(rawDocuments instanceof List<Object>)) {
            throw new LookupFailureException('P360 svarte med eit ukjent format.');
        }
        List<Object> documents = (List<Object>) rawDocuments;
        for (Object document : documents) {
            if (!(document instanceof Map<String, Object>)) {
                throw new LookupFailureException('P360 svarte med eit ukjent format.');
            }
            String documentNumber = text(((Map<String, Object>) document).get('DocumentNumber'));
            if (String.isBlank(documentNumber) || !DOCUMENT_NUMBER.matcher(documentNumber).matches()) {
                throw new LookupFailureException('P360 svarte med eit ukjent format.');
            }
        }
        return documents;
    }

    private Map<String, Object> call(String serviceName, String operationName, Map<String, Object> parameter) {
        P360_RpcRequest request = new P360_RpcRequest();
        request.serviceName = serviceName;
        request.operationName = operationName;
        request.body = JSON.serialize(new Map<String, Object>{ 'parameter' => parameter });
        request.headers = new Map<String, String>();
        P360_IRpcClient rpcClient = client == null ? new P360_AdapterFactory().createRpcClient() : client;
        P360_RpcResponse response = rpcClient.send(request);
        if (response.statusCode < 200 || response.statusCode > 299) {
            logFailure(null, operationName, response.statusCode);
            throw new LookupFailureException('P360 svarte med feil (HTTP ' + response.statusCode + ').');
        }
        Object parsed;
        try {
            parsed = String.isBlank(response.body) ? null : JSON.deserializeUntyped(response.body);
        } catch (JSONException error) {
            throw new LookupFailureException('P360 svarte med eit ukjent format.');
        }
        if (!(parsed instanceof Map<String, Object>)) {
            throw new LookupFailureException('P360 svarte med eit ukjent format.');
        }
        Map<String, Object> result = (Map<String, Object>) parsed;
        if (result.get('Successful') == false) {
            logFailure(null, operationName, response.statusCode);
            throw new LookupFailureException('P360 avviste oppslaget.');
        }
        return result;
    }

    private static CaseView liveView(
        CaseView view,
        Map<String, Object> p360Case,
        List<Object> documents,
        StoredCase stored,
        P360_Integration_Setting__c settings
    ) {
        String webBaseUrl = webBaseUrl(settings);
        String externalSystem = AAREG_ApplicationArchiveRequestBuilder.externalSystem();
        view.source = SOURCE_P360;
        view.fallbackReason = null;
        view.caseNumber = text(p360Case.get('CaseNumber'));
        view.title = text(p360Case.get('Title'));
        view.status = text(p360Case.get('Status'));
        view.responsiblePersonName = text(p360Case.get('ResponsiblePersonName'));
        view.externalReference = text(child(p360Case, 'ExternalId').get('Id'));
        view.createdDate = dateTimeOf(p360Case.get('CreatedDate'));
        view.lastChangedDate = dateTimeOf(p360Case.get('LastChangedDate'));
        view.url = link(webBaseUrl, p360Case.get('URL'));
        view.documents = new List<DocumentView>();
        for (Object item : documents) {
            if (item instanceof Map<String, Object>) {
                view.documents.add(documentView((Map<String, Object>) item, stored, externalSystem, webBaseUrl));
            }
        }
        return view;
    }

    private static DocumentView documentView(
        Map<String, Object> document,
        StoredCase stored,
        String externalSystem,
        String webBaseUrl
    ) {
        DocumentView view = new DocumentView();
        view.documentNumber = text(document.get('DocumentNumber'));
        view.title = text(document.get('Title'));
        view.category = text(child(document, 'Category').get('Description'));
        view.direction = text(child(document, 'Type').get('Description'));
        view.status = text(document.get('StatusDescription'));
        view.documentDate = dateOf(document.get('DocumentDate'));
        view.url = link(webBaseUrl, document.get('URL'));
        String storedOrigin = stored.originByDocumentNumber.get(view.documentNumber);
        if (storedOrigin != null) {
            view.origin = storedOrigin;
            view.createdBySalesforce = true;
        } else if (text(child(document, 'ExternalId').get('Type')) == externalSystem) {
            view.origin = 'Salesforce';
            view.createdBySalesforce = true;
        } else {
            view.origin = OUTSIDE_SALESFORCE;
            view.createdBySalesforce = false;
        }
        view.contacts = new List<String>();
        for (Object item : listOf(document.get('Contacts'))) {
            Map<String, Object> contact = (Map<String, Object>) item;
            String name = text(contact.get('SearchName'));
            if (String.isNotBlank(name)) {
                String role = text(contact.get('Role'));
                view.contacts.add(String.isBlank(role) ? name : role + ': ' + name);
            }
        }
        view.files = new List<FileView>();
        for (Object item : listOf(document.get('Files'))) {
            Map<String, Object> file = (Map<String, Object>) item;
            FileView fileView = new FileView();
            fileView.recno = text(file.get('Recno'));
            fileView.title = text(file.get('Title'));
            fileView.format = text(file.get('Format'));
            fileView.version = file.get('Version') instanceof Integer ? (Integer) file.get('Version') : null;
            fileView.relationType = text(file.get('RelationTypeDescription'));
            view.files.add(fileView);
        }
        return view;
    }

    private static Map<String, Object> findFile(Map<String, Object> document, String fileRecno) {
        for (Object item : listOf(document.get('Files'))) {
            Map<String, Object> file = (Map<String, Object>) item;
            if (text(file.get('Recno')) == fileRecno) {
                return file;
            }
        }
        return null;
    }

    private static CaseView fallback(CaseView view, String reason) {
        view.source = SOURCE_SALESFORCE;
        view.fallbackReason = reason + FALLBACK_SUFFIX;
        return view;
    }

    private static void logFailure(Id accessRequestId, String failure, Integer statusCode) {
        LoggerUtility logger = new LoggerUtility();
        logger.error(
            'P360 case view failed: ' +
                failure +
                (statusCode == null ? '' : ' HTTP ' + statusCode) +
                (accessRequestId == null ? '' : ' for ' + accessRequestId),
            null,
            CRM_ApplicationDomain.Domain.AAREG
        );
        logger.publish();
    }

    private static String webBaseUrl(P360_Integration_Setting__c settings) {
        String base = settings == null ? null : settings.Web_Base_Url__c;
        return String.isNotBlank(base) && base.startsWithIgnoreCase('https://') ? base.removeEnd('/') : null;
    }

    private static String link(String webBaseUrl, Object relativeUrl) {
        String path = text(relativeUrl);
        return webBaseUrl == null || path == null || !path.startsWith('/') ? null : webBaseUrl + path;
    }

    private static String fileName(String title, String format) {
        String name = String.isBlank(title) ? 'p360-fil' : title.replaceAll('[\\\\/:*?"<>|]', '_');
        return String.isBlank(format) || name.endsWithIgnoreCase('.' + format)
            ? name
            : name + '.' + format.toLowerCase();
    }

    private static String contentType(String format) {
        String type = format == null ? null : CONTENT_TYPES.get(format.toUpperCase());
        return type == null ? 'application/octet-stream' : type;
    }

    private static Map<String, Object> child(Map<String, Object> parent, String key) {
        return parent.get(key) instanceof Map<String, Object>
            ? (Map<String, Object>) parent.get(key)
            : new Map<String, Object>();
    }

    private static List<Object> listOf(Object value) {
        List<Object> items = new List<Object>();
        if (value instanceof List<Object>) {
            for (Object item : (List<Object>) value) {
                if (item instanceof Map<String, Object>) {
                    items.add(item);
                }
            }
        }
        return items;
    }

    private static String text(Object value) {
        return value == null ? null : String.valueOf(value);
    }

    private static String externalCaseId(Id accessRequestId) {
        return CASE_EXTERNAL_ID_PREFIX + accessRequestId;
    }

    private static Datetime dateTimeOf(Object value) {
        String raw = text(value);
        if (String.isBlank(raw)) {
            return null;
        }
        try {
            Matcher matcher = P360_DATETIME.matcher(raw);
            if (!matcher.matches()) {
                return null;
            }
            Datetime wallClock = Datetime.valueOfGmt(matcher.group(1).replace('T', ' '));
            String zone = matcher.group(2);
            if (String.isBlank(zone)) {
                return p360LocalDateTimeToUtc(wallClock);
            }
            if (zone.equalsIgnoreCase('Z')) {
                return wallClock;
            }
            String offset = zone.replace(':', '');
            Integer offsetMinutes =
                Integer.valueOf(offset.substring(1, 3)) * 60 + Integer.valueOf(offset.substring(3, 5));
            if (offset.startsWith('-')) {
                offsetMinutes *= -1;
            }
            return wallClock.addMinutes(-offsetMinutes);
        } catch (Exception error) {
            return null;
        }
    }

    private static Datetime p360LocalDateTimeToUtc(Datetime wallClock) {
        TimeZone p360TimeZone = TimeZone.getTimeZone(P360_TIME_ZONE);
        Integer initialOffset = p360TimeZone.getOffset(wallClock);
        Datetime utc = wallClock.addSeconds(-(initialOffset / 1000));
        Integer actualOffset = p360TimeZone.getOffset(utc);
        if (actualOffset != initialOffset) {
            utc = wallClock.addSeconds(-(actualOffset / 1000));
            if (p360TimeZone.getOffset(utc) != actualOffset) {
                return null;
            }
        }
        return utc;
    }

    private static Date dateOf(Object value) {
        String raw = text(value);
        if (String.isBlank(raw)) {
            return null;
        }
        Matcher matcher = P360_DATETIME.matcher(raw);
        if (!matcher.matches()) {
            return null;
        }
        try {
            return Date.valueOf(matcher.group(1).substring(0, 10));
        } catch (Exception error) {
            return null;
        }
    }

    /**
     * P360 case as shown in Arbeidsforhold Admin.
     */
    public class CaseView {
        /** `P360` when live, `SALESFORCE` when the stored fallback is shown. */
        @AuraEnabled
        public String source;
        /** Why the stored fallback is shown; null when live. */
        @AuraEnabled
        public String fallbackReason;
        /** When the stored fallback data was last changed. */
        @AuraEnabled
        public Datetime storedAt;
        /** P360 case number. */
        @AuraEnabled
        public String caseNumber;
        /** Case title. */
        @AuraEnabled
        public String title;
        /** Case status. */
        @AuraEnabled
        public String status;
        /** Responsible case worker in P360. */
        @AuraEnabled
        public String responsiblePersonName;
        /** External reference (Ekstern ref.) on the case. */
        @AuraEnabled
        public String externalReference;
        /** When the case was created in P360. */
        @AuraEnabled
        public Datetime createdDate;
        /** When the case was last changed in P360. */
        @AuraEnabled
        public Datetime lastChangedDate;
        /** Link to the case in the P360 web client, when `Web_Base_Url__c` is configured. */
        @AuraEnabled
        public String url;
        /** Whether the user may download files. */
        @AuraEnabled
        public Boolean canDownload;
        /** Documents under the case. */
        @AuraEnabled
        public List<DocumentView> documents = new List<DocumentView>();
        /** P360 archive jobs for the Access Request, newest first. */
        @AuraEnabled
        public List<JobView> jobs = new List<JobView>();
    }

    /**
     * P360 document under the case.
     */
    public class DocumentView {
        /** P360 document number. */
        @AuraEnabled
        public String documentNumber;
        /** Document title. */
        @AuraEnabled
        public String title;
        /** Document category. */
        @AuraEnabled
        public String category;
        /** Incoming, outgoing or internal. */
        @AuraEnabled
        public String direction;
        /** Journal status. */
        @AuraEnabled
        public String status;
        /** Document date. */
        @AuraEnabled
        public Date documentDate;
        /** Søknad, Vedtak, Avtale, Salesforce or «Oppretta utanfor Salesforce». */
        @AuraEnabled
        public String origin;
        /** Whether Salesforce created the document. */
        @AuraEnabled
        public Boolean createdBySalesforce;
        /** Sender and recipient as `Role: Name`, without contact details. */
        @AuraEnabled
        public List<String> contacts = new List<String>();
        /** Link to the document in the P360 web client, when configured. */
        @AuraEnabled
        public String url;
        /** Files under the document. */
        @AuraEnabled
        public List<FileView> files = new List<FileView>();
    }

    /**
     * File metadata under a P360 document. SIF does not return file size.
     */
    public class FileView {
        /** P360 file recno. */
        @AuraEnabled
        public String recno;
        /** File title. */
        @AuraEnabled
        public String title;
        /** File format, for example PDF. */
        @AuraEnabled
        public String format;
        /** File version. */
        @AuraEnabled
        public Integer version;
        /** Relation to the document, for example Hovuddokument. */
        @AuraEnabled
        public String relationType;
    }

    /**
     * P360 archive job stored in Salesforce.
     */
    public class JobView {
        /** Job number. */
        @AuraEnabled
        public String name;
        /** Archive event type. */
        @AuraEnabled
        public String eventType;
        /** Job status. */
        @AuraEnabled
        public String status;
        /** Last attempt. */
        @AuraEnabled
        public Datetime lastAttemptDate;
        /** Last technical error code. */
        @AuraEnabled
        public String lastErrorCode;
    }

    /**
     * Downloaded file content. Never stored in Salesforce.
     */
    public class FileContent {
        /** File name for the browser. */
        @AuraEnabled
        public String fileName;
        /** MIME type. */
        @AuraEnabled
        public String contentType;
        /** Base64 file content. */
        @AuraEnabled
        public String base64Data;
        /** User-facing reason when the download was refused or failed. */
        @AuraEnabled
        public String errorMessage;
    }

    /**
     * Raised when the case view or a download cannot be completed. The message is safe to show the user.
     */
    public virtual class CaseViewException extends Exception {
    }

    /**
     * Raised when the user lacks access. The message is safe to show the user.
     */
    public class CaseViewAccessException extends CaseViewException {
    }

    private class LookupFailureException extends Exception {
    }

    private class StoredCase {
        Id accessRequestId;
        String accessRequestName;
        String caseNumber;
        Datetime storedAt;
        Map<String, String> originByDocumentNumber = new Map<String, String>();
        List<DocumentView> documents = new List<DocumentView>();
        List<JobView> jobs = new List<JobView>();

        void addDocument(String documentNumber, String origin) {
            originByDocumentNumber.put(documentNumber, origin);
            DocumentView document = new DocumentView();
            document.documentNumber = documentNumber;
            document.origin = origin;
            document.createdBySalesforce = true;
            documents.add(document);
        }

        CaseView toView() {
            CaseView view = new CaseView();
            view.source = SOURCE_SALESFORCE;
            view.caseNumber = caseNumber;
            view.externalReference = accessRequestName;
            view.storedAt = storedAt;
            view.documents = documents;
            view.jobs = jobs;
            return view;
        }
    }

    private class Audit {
        private final Id accessRequestId;
        private final String documentNumber;
        private String fileRecno;

        Audit(Id accessRequestId, String documentNumber) {
            this.accessRequestId = accessRequestId != null &&
                accessRequestId.getSObjectType() == Access_Request__c.SObjectType
                ? accessRequestId
                : null;
            this.documentNumber = documentNumber != null && DOCUMENT_NUMBER.matcher(documentNumber).matches()
                ? documentNumber
                : null;
        }

        CaseViewAccessException deny(String reason, String message) {
            write('Denied', reason);
            return new CaseViewAccessException(message);
        }

        CaseViewException fail(String reason, String message) {
            write('Failed', reason);
            return new CaseViewException(message);
        }

        void succeed(String validatedFileRecno) {
            fileRecno = validatedFileRecno;
            write('Succeeded', null);
        }

        private void write(String outcome, String reason) {
            AAREG_Admin_Action__c action = new AAREG_Admin_Action__c(
                Action__c = DOWNLOAD_ACTION,
                Target_Record_Id__c = accessRequestId == null ? null : String.valueOf(accessRequestId),
                Reference__c = documentNumber == null ? null : documentNumber.left(255),
                Detail__c = fileRecno,
                Outcome__c = outcome,
                Reason__c = reason == null ? null : reason.left(255)
            );
            Database.insert(action, AccessLevel.SYSTEM_MODE);
        }
    }
}
