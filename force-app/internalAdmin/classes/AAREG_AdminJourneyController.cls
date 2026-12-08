/**
 * Application journey for the Arbeidsforhold Admin app.
 *
 * Combines the application, tracked field changes, decisions, agreements, files, P360 jobs,
 * logs, email, threads and SMS sent through those threads into one chronological timeline. Displayed
 * records and values are read in user mode with sharing. A dedicated with-sharing counter uses aggregate
 * system mode to count only rows visible through record sharing; it returns counts rather than record
 * data. Payloads, message text and recipients are never read.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group Arbeidsforhold Admin
 */
public with sharing class AAREG_AdminJourneyController {
    private static final Integer MAX_PER_SOURCE = 100;
    private static final Integer QUERY_LIMIT = MAX_PER_SOURCE + 1;
    private static final Integer MAX_APPLICATION_EVENTS_PER_RECORD = 5;
    private static final Integer MAX_APPLICATIONS_PER_PAGE = MAX_PER_SOURCE / MAX_APPLICATION_EVENTS_PER_RECORD;
    private static final Integer APPLICATION_QUERY_LIMIT = MAX_APPLICATIONS_PER_PAGE + 1;
    @TestVisible
    private static Integer maxRelatedParents = 2000;

    /**
     * The journey for one application.
     */
    public class Journey {
        /** Access Request record anchoring a full lifecycle journey. */
        @AuraEnabled
        public Id accessRequestId;

        /** Display name of the Access Request when the journey is request-scoped. */
        @AuraEnabled
        public String accessRequestName;
        @AuraEnabled
        public Id applicationId;
        @AuraEnabled
        public String applicationName;
        @AuraEnabled
        public List<Entry> entries = new List<Entry>();
        @AuraEnabled
        public List<String> missingSteps = new List<String>();
        @AuraEnabled
        public Integer hiddenCount = 0;
        @AuraEnabled
        public List<String> notes = new List<String>();
        /**
         * Available per-source continuation cursors.
         * @since 2026-12
         */
        @AuraEnabled
        public List<SourceContinuation> continuations = new List<SourceContinuation>();
    }

    /**
     * Cursor for loading the next bounded page from an event source.
     *
     * @author Kenneth Sørensen
     * @since 2026-12
     * @group Arbeidsforhold Admin
     */
    public class SourceContinuation {
        /**
         * Event source to continue.
         * @since 2026-12
         */
        @AuraEnabled
        public String source;
        /**
         * Timestamp of the last record returned for this source.
         * @since 2026-12
         */
        @AuraEnabled
        public Datetime afterTimestamp;
        /**
         * Record id of the last record returned for this source.
         * @since 2026-12
         */
        @AuraEnabled
        public Id afterRecordId;

        /**
         * Creates a continuation cursor.
         *
         * @param source Event source to continue.
         * @param afterTimestamp Timestamp of the last record returned.
         * @param afterRecordId Record id of the last record returned.
         */
        public SourceContinuation(String source, Datetime afterTimestamp, Id afterRecordId) {
            this.source = source;
            this.afterTimestamp = afterTimestamp;
            this.afterRecordId = afterRecordId;
        }
    }

    /**
     * One event on the timeline.
     */
    public class Entry implements Comparable {
        @AuraEnabled
        public Datetime timestamp;
        @AuraEnabled
        public String source;
        @AuraEnabled
        public String title;
        @AuraEnabled
        public String detail;
        @AuraEnabled
        public Id recordId;
        @AuraEnabled
        public Boolean dateOnly = false;
        /**
         * Display phase when the source record has a parent-specific phase.
         * @since 2026-12
         */
        @AuraEnabled
        public String phase;
        /**
         * Underlying source record id used to continue a paged source.
         * @since 2026-12
         */
        @AuraEnabled
        public Id sourceRecordId;

        Entry(Datetime timestamp, String source, String title, String detail, Id recordId) {
            this.timestamp = timestamp;
            this.source = source;
            this.title = title;
            this.detail = detail;
            this.recordId = recordId;
        }

        /**
         * Orders entries by timestamp, oldest first.
         *
         * @param other Entry to compare with.
         * @return Negative, zero or positive as for Comparable.
         */
        public Integer compareTo(Object other) {
            Datetime otherTime = ((Entry) other).timestamp;
            if (timestamp == otherTime) {
                return 0;
            }
            return timestamp < otherTime ? -1 : 1;
        }
    }

    /**
     * Returns the chronological journey for one application.
     *
     * @param applicationId Application__c record id.
     * @return Journey with entries, missing steps, hidden count and notes.
     * @throws AuraHandledException When the application cannot be read by the current user.
     * @since 2026-11
     */
    @AuraEnabled
    public static Journey getJourney(Id applicationId) {
        Application__c application = readApplication(applicationId);
        Journey journey = new Journey();
        journey.applicationId = application.Id;
        journey.applicationName = application.Name;

        addApplicationEvents(journey, application);
        addHistory(journey, applicationId);
        Integer decisions = addDecisions(journey, applicationId);
        addAgreements(journey, applicationId);
        addFiles(journey, applicationId);
        String latestArchiveStatus = addJobs(journey, applicationId);
        addLogs(journey, applicationId);
        addEmails(journey, applicationId);
        addThreads(journey, applicationId);

        if (application.ApplicationSubmittedDate__c == null) {
            journey.missingSteps.add('Sendt inn');
        }
        if (decisions == 0 && application.DecisionDate__c == null) {
            journey.missingSteps.add('Vedtak');
        }
        if (!isArchived(latestArchiveStatus, application)) {
            journey.missingSteps.add('Arkivert i P360');
        }
        journey.notes.add('SMS blir knytt til henvendingar, ikkje til søknader, og er derfor ikkje med her.');
        journey.entries.sort();
        return journey;
    }

    /**
     * Returns one bounded timeline covering every readable application under an Access Request.
     * Counts use aggregate system mode within a with-sharing boundary, so they do not expose rows
     * hidden by record sharing. All displayed records and field values are queried in user mode.
     * Free-text payloads and message bodies are excluded.
     *
     * @param accessRequestId Access_Request__c record id.
     * @return Chronological journey with hidden record counts and unrecorded expected steps.
     * @throws AuraHandledException When the Access Request timeline is switched off (see AAREG_AdminJourneyGate)
     *     or the Access Request cannot be read by the current user.
     * @since 2026-12
     */
    @AuraEnabled
    public static Journey getAccessRequestJourney(Id accessRequestId) {
        requireAccessRequestJourney();
        return buildAccessRequestJourney(readAccessRequest(accessRequestId), new PageRequest());
    }

    /**
     * Returns whether the Access Request timeline is switched on for the running user, so the record page can hide
     * the component instead of showing an error while the feature is off. The check is not client-cached.
     *
     * @return True when AAREG_AdminJourneyGate allows the Access Request timeline.
     * @since 2026-12
     */
    @AuraEnabled
    public static Boolean isAccessRequestJourneyEnabled() {
        return AAREG_AdminJourneyGate.isAccessRequestJourneyEnabled();
    }

    /**
     * Returns the next bounded page for one event source in an Access Request journey.
     *
     * @param accessRequestId Access_Request__c record id.
     * @param source Allowlisted event source whose next page is requested.
     * @param afterTimestamp Timestamp of the last record on the preceding page.
     * @param afterRecordId Id of the last record on the preceding page.
     * @return Journey page with entries and a continuation when more records remain.
     * @throws AuraHandledException When the timeline is switched off, or the Access Request or source cannot be read.
     * @since 2026-12
     */
    @AuraEnabled
    public static Journey getMoreAccessRequestJourneyEvents(
        Id accessRequestId,
        String source,
        Datetime afterTimestamp,
        Id afterRecordId
    ) {
        requireAccessRequestJourney();
        if (!PAGEABLE_SOURCES.contains(source) || afterTimestamp == null || afterRecordId == null) {
            throw handled(System.Label.AAREG_AdminJourney_InvalidContinuation);
        }
        PageRequest pageRequest = new PageRequest();
        pageRequest.source = source;
        pageRequest.afterTimestamp = afterTimestamp;
        pageRequest.afterRecordId = afterRecordId;
        return buildAccessRequestJourney(readAccessRequest(accessRequestId), pageRequest);
    }

    private static void requireAccessRequestJourney() {
        if (!AAREG_AdminJourneyGate.isAccessRequestJourneyEnabled()) {
            throw handled(System.Label.AAREG_AdminJourney_AccessRequestDisabled);
        }
    }

    private static Journey buildAccessRequestJourney(Access_Request__c accessRequest, PageRequest pageRequest) {
        Id accessRequestId = accessRequest.Id;
        Journey journey = new Journey();
        journey.accessRequestId = accessRequest.Id;
        journey.accessRequestName = accessRequest.Name;
        if (shouldReadSource(pageRequest, 'Access_Request__c')) {
            journey.entries.add(
                new Entry(
                    accessRequest.CreatedDate,
                    'Access_Request__c',
                    'Tilgangsførespurnad oppretta',
                    null,
                    accessRequest.Id
                )
            );
        }

        List<Application__c> applications = readApplications(journey, accessRequestId, pageRequest);
        for (Application__c application : applications) {
            addApplicationEvents(journey, application);
        }
        if (pageRequest.source == null || pageRequest.source == 'Application__c') {
            addRequestMissingSteps(journey, applications);
        }

        addRequestHistory(
            journey,
            'Access_Request__History',
            new Set<Id>{ accessRequestId },
            'Access_Request__c',
            new Set<String>{ 'P360_Case_Id__c', 'P360_Case_Number__c' },
            Schema.SObjectType.Access_Request__c.fields.getMap(),
            pageRequest
        );
        if (pageRequest.source == 'Application__c' || pageRequest.source == 'Access_Request__History') {
            journey.entries.sort();
            return journey;
        }

        RelatedRecordIds relatedRecordIds = readRelatedRecordIds(journey, accessRequestId);
        Set<Id> applicationIds = relatedRecordIds.applicationIds;
        Set<Id> relatedIds = relatedRecordIds.allIds;
        addRequestDecisions(journey, applicationIds, pageRequest);
        addRequestAgreements(journey, accessRequestId, applicationIds, pageRequest);
        addRequestJobs(journey, accessRequestId, applicationIds, pageRequest);

        addRequestHistory(
            journey,
            'Application__History',
            applicationIds,
            'Application__c',
            new Set<String>{
                'Status__c',
                'Casehandler_Status__c',
                'CasehandlerOwner__c',
                'ApplicationDeadlineForReply__c'
            },
            Schema.SObjectType.Application__c.fields.getMap(),
            pageRequest
        );
        addRequestFiles(journey, relatedIds, relatedRecordIds.phaseById, pageRequest);
        addRequestHistory(
            journey,
            'Application_Decision__History',
            relatedRecordIds.decisionIds,
            'Application_Decision__c',
            new Set<String>{ 'Process_status__c' },
            Schema.SObjectType.Application_Decision__c.fields.getMap(),
            pageRequest
        );
        addRequestHistory(
            journey,
            'Agreement__History',
            relatedRecordIds.agreementIds,
            'Agreement__c',
            new Set<String>{
                'Status__c',
                'isRevision__c',
                'lastRevisionDate__c',
                'AA_ConfirmedAgreementCancellation__c',
                'LastRevisionOutcome__c'
            },
            Schema.SObjectType.Agreement__c.fields.getMap(),
            pageRequest
        );
        addRequestTasks(journey, relatedIds, pageRequest);
        addRequestEmails(journey, relatedIds, pageRequest);
        addRequestThreads(journey, relatedIds, pageRequest);
        addRequestSms(journey, relatedIds, pageRequest);
        addRequestLogs(journey, relatedIds, pageRequest);

        if (pageRequest.source == null) {
            journey.notes.add(System.Label.AAREG_AdminJourney_SmsThroughDialogueOnly);
            journey.notes.add('Val av vedlegg for innsending er ikkje lagra som historikk i Salesforce.');
            journey.notes.add(System.Label.AAREG_AdminJourney_OrganizationChangeNotRecorded);
        }
        journey.entries.sort();
        return journey;
    }

    private class PageRequest {
        private String source;
        private Datetime afterTimestamp;
        private Id afterRecordId;

        private PageRequest() {
            afterTimestamp = Datetime.newInstance(1970, 1, 1);
        }
    }

    private class RelatedRecordIds {
        private Set<Id> allIds = new Set<Id>();
        private Set<Id> applicationIds = new Set<Id>();
        private Set<Id> decisionIds = new Set<Id>();
        private Set<Id> agreementIds = new Set<Id>();
        private Map<Id, String> phaseById = new Map<Id, String>();
    }

    private static final Set<String> PAGEABLE_SOURCES = new Set<String>{
        'Application__c',
        'Application_Decision__c',
        'Agreement__c',
        'P360_Archive_Job__c',
        'ContentDocumentLink',
        'Task',
        'EmailMessage',
        'Thread__c',
        'SMS__c',
        'Application_Log__c',
        'Access_Request__History',
        'Application__History',
        'Application_Decision__History',
        'Agreement__History'
    };

    private static Boolean shouldReadSource(PageRequest pageRequest, String source) {
        return pageRequest.source == null || pageRequest.source == source;
    }

    private static RelatedRecordIds readRelatedRecordIds(Journey journey, Id accessRequestId) {
        RelatedRecordIds related = new RelatedRecordIds();
        related.allIds.add(accessRequestId);
        Integer parentQueryLimit = maxRelatedParents + 1;
        Boolean scopeLimited = false;
        try {
            List<Application__c> applications = [
                SELECT Id
                FROM Application__c
                WHERE Access_Request__c = :accessRequestId
                WITH USER_MODE
                ORDER BY CreatedDate DESC, Id DESC
                LIMIT :parentQueryLimit
            ];
            scopeLimited |= applications.size() > maxRelatedParents;
            for (Integer i = 0; i < Math.min(applications.size(), maxRelatedParents); i++) {
                Id applicationId = applications[i].Id;
                related.applicationIds.add(applicationId);
                related.allIds.add(applicationId);
                related.phaseById.put(applicationId, 'DRAFT');
            }
        } catch (QueryException error) {
            journey.notes.add('Søknader kunne ikkje lesast for å finne relaterte hendingar.');
        }
        if (!related.applicationIds.isEmpty()) {
            try {
                List<Application_Decision__c> decisions = [
                    SELECT Id
                    FROM Application_Decision__c
                    WHERE Application__c IN :related.applicationIds
                    WITH USER_MODE
                    ORDER BY CreatedDate DESC, Id DESC
                    LIMIT :parentQueryLimit
                ];
                scopeLimited |= decisions.size() > maxRelatedParents;
                for (Integer i = 0; i < Math.min(decisions.size(), maxRelatedParents); i++) {
                    Id decisionId = decisions[i].Id;
                    related.decisionIds.add(decisionId);
                    related.allIds.add(decisionId);
                    related.phaseById.put(decisionId, 'DECISION');
                }
            } catch (QueryException error) {
                journey.notes.add('Vedtak kunne ikkje lesast for å finne relaterte hendingar.');
            }
        }
        try {
            List<Agreement__c> agreements = [
                SELECT Id
                FROM Agreement__c
                WHERE Access_Request__c = :accessRequestId OR Application__c IN :related.applicationIds
                WITH USER_MODE
                ORDER BY CreatedDate DESC, Id DESC
                LIMIT :parentQueryLimit
            ];
            scopeLimited |= agreements.size() > maxRelatedParents;
            for (Integer i = 0; i < Math.min(agreements.size(), maxRelatedParents); i++) {
                Id agreementId = agreements[i].Id;
                related.agreementIds.add(agreementId);
                related.allIds.add(agreementId);
                related.phaseById.put(agreementId, 'AGREEMENT');
            }
        } catch (QueryException error) {
            journey.notes.add('Avtalar kunne ikkje lesast for å finne relaterte hendingar.');
        }
        if (scopeLimited) {
            journey.notes.add(
                String.format(
                    System.Label.AAREG_AdminJourney_RelatedScopeLimited,
                    new List<Object>{ String.valueOf(maxRelatedParents) }
                )
            );
        }
        return related;
    }

    private static void addRequestMissingSteps(Journey journey, List<Application__c> applications) {
        if (applications.isEmpty()) {
            return;
        }
        Set<Id> applicationIds = new Map<Id, Application__c>(applications).keySet();
        Set<Id> applicationsWithDecisions = new Set<Id>();
        Set<Id> applicationsWithApprovedDecisions = new Set<Id>();
        Set<Id> applicationsWithAgreements = new Set<Id>();
        Set<Id> applicationsWithSuccessfulArchives = new Set<Id>();
        Set<String> approvedStatuses = new Set<String>{ 'Innvilget', 'Delvis innvilget' };
        try {
            Map<Id, Datetime> latestDecisionDateByApplication = new Map<Id, Datetime>();
            for (AggregateResult result : [
                SELECT Application__c applicationId, MAX(CreatedDate) latestCreatedDate
                FROM Application_Decision__c
                WHERE Application__c IN :applicationIds
                WITH USER_MODE
                GROUP BY Application__c
            ]) {
                Id applicationId = (Id) result.get('applicationId');
                applicationsWithDecisions.add(applicationId);
                latestDecisionDateByApplication.put(applicationId, (Datetime) result.get('latestCreatedDate'));
            }
            Set<Datetime> latestDecisionDates = new Set<Datetime>(latestDecisionDateByApplication.values());
            Set<Id> evaluatedLatestDecisions = new Set<Id>();
            for (Application_Decision__c decision : [
                SELECT Application__c, CreatedDate, Status__c
                FROM Application_Decision__c
                WHERE Application__c IN :applicationIds AND CreatedDate IN :latestDecisionDates
                WITH USER_MODE
                ORDER BY CreatedDate DESC, Id DESC
            ]) {
                if (
                    decision.CreatedDate == latestDecisionDateByApplication.get(decision.Application__c) &&
                    evaluatedLatestDecisions.add(decision.Application__c) &&
                    approvedStatuses.contains(decision.Status__c)
                ) {
                    applicationsWithApprovedDecisions.add(decision.Application__c);
                }
            }
        } catch (QueryException error) {
            journey.notes.add('Samsvar mellom søknader og vedtak kunne ikkje kontrollerast.');
            applicationsWithDecisions.addAll(applicationIds);
            applicationsWithApprovedDecisions.clear();
        }
        try {
            for (AggregateResult result : [
                SELECT Application__c applicationId
                FROM Agreement__c
                WHERE Application__c IN :applicationIds
                WITH USER_MODE
                GROUP BY Application__c
            ]) {
                applicationsWithAgreements.add((Id) result.get('applicationId'));
            }
        } catch (QueryException error) {
            journey.notes.add('Samsvar mellom søknader og avtalar kunne ikkje kontrollerast.');
            applicationsWithAgreements.addAll(applicationIds);
        }
        Map<Id, Datetime> latestArchiveDateByApplication = new Map<Id, Datetime>();
        try {
            for (AggregateResult result : [
                SELECT Application__c applicationId, MAX(CreatedDate) latestCreatedDate
                FROM P360_Archive_Job__c
                WHERE Application__c IN :applicationIds AND Archive_Event_Type__c = 'ApplicationDocument'
                WITH USER_MODE
                GROUP BY Application__c
            ]) {
                latestArchiveDateByApplication.put(
                    (Id) result.get('applicationId'),
                    (Datetime) result.get('latestCreatedDate')
                );
            }
            Set<Datetime> latestArchiveDates = new Set<Datetime>(latestArchiveDateByApplication.values());
            Set<Id> evaluatedLatestArchives = new Set<Id>();
            for (P360_Archive_Job__c job : [
                SELECT Application__c, CreatedDate, Status__c
                FROM P360_Archive_Job__c
                WHERE
                    Application__c IN :applicationIds
                    AND Archive_Event_Type__c = 'ApplicationDocument'
                    AND CreatedDate IN :latestArchiveDates
                WITH USER_MODE
                ORDER BY CreatedDate DESC, Id DESC
            ]) {
                if (
                    job.CreatedDate == latestArchiveDateByApplication.get(job.Application__c) &&
                    evaluatedLatestArchives.add(job.Application__c) &&
                    job.Status__c == 'Succeeded'
                ) {
                    applicationsWithSuccessfulArchives.add(job.Application__c);
                }
            }
        } catch (QueryException error) {
            journey.notes.add('Samsvar mellom søknader og P360 kunne ikkje kontrollerast.');
            applicationsWithSuccessfulArchives.addAll(applicationIds);
        }

        for (Application__c application : applications) {
            if (application.ApplicationSubmittedDate__c == null) {
                journey.missingSteps.add(application.Name + ': Sendt inn');
            }
            if (!applicationsWithDecisions.contains(application.Id) && application.DecisionDate__c == null) {
                journey.missingSteps.add(application.Name + ': Vedtak');
            }
            Boolean archived =
                applicationsWithSuccessfulArchives.contains(application.Id) ||
                (!latestArchiveDateByApplication.containsKey(application.Id) && isArchived(null, application));
            if (!archived) {
                journey.missingSteps.add(application.Name + ': Arkivert i P360');
            }
            if (
                applicationsWithApprovedDecisions.contains(application.Id) &&
                !applicationsWithAgreements.contains(application.Id)
            ) {
                journey.missingSteps.add(application.Name + ': Avtale');
            }
        }
    }

    private static Access_Request__c readAccessRequest(Id accessRequestId) {
        List<Access_Request__c> requests;
        try {
            requests = [
                SELECT Id, Name, CreatedDate
                FROM Access_Request__c
                WHERE Id = :accessRequestId
                WITH USER_MODE
                LIMIT 1
            ];
        } catch (QueryException error) {
            throw handled('Du har ikkje lesetilgang til tilgangsførespurnader.');
        }
        if (requests.isEmpty()) {
            throw handled('Fann ikkje tilgangsførespurnaden, eller han er ikkje delt med deg.');
        }
        return requests[0];
    }

    private static List<Application__c> readApplications(Journey journey, Id accessRequestId, PageRequest pageRequest) {
        if (!shouldReadSource(pageRequest, 'Application__c')) {
            return new List<Application__c>();
        }
        String scope = 'Access_Request__c = :accessRequestId';
        Map<String, Object> binds = new Map<String, Object>{ 'accessRequestId' => accessRequestId };
        if (!Schema.SObjectType.Application__c.isAccessible()) {
            addHiddenRecords(journey, 'Application__c', scope, binds, 0);
            journey.notes.add('Søknader er skjulte fordi du manglar lesetilgang.');
            return new List<Application__c>();
        }
        List<Application__c> applications;
        try {
            applications = [
                SELECT
                    Id,
                    Name,
                    CreatedDate,
                    Status__c,
                    ApplicationSubmittedDate__c,
                    DecisionDate__c,
                    AA_ApplicationArchivedDate__c,
                    AA_DecisionArchivedDate__c
                FROM Application__c
                WHERE
                    Access_Request__c = :accessRequestId
                    AND (CreatedDate > :pageRequest.afterTimestamp
                    OR (CreatedDate = :pageRequest.afterTimestamp
                    AND Id > :pageRequest.afterRecordId))
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :APPLICATION_QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Application__c', scope, binds, 0);
            journey.notes.add('Søknader kunne ikkje lesast.');
            return new List<Application__c>();
        }
        limitApplicationRecords(journey, scope, binds, applications, pageRequest);
        return applications;
    }

    private static void limitApplicationRecords(
        Journey journey,
        String scope,
        Map<String, Object> binds,
        List<Application__c> applications,
        PageRequest pageRequest
    ) {
        if (applications.size() > MAX_APPLICATIONS_PER_PAGE) {
            while (applications.size() > MAX_APPLICATIONS_PER_PAGE) {
                applications.remove(applications.size() - 1);
            }
            Application__c lastApplication = applications[applications.size() - 1];
            journey.continuations.add(
                new SourceContinuation('Application__c', lastApplication.CreatedDate, lastApplication.Id)
            );
            return;
        }
        if (pageRequest.source == null) {
            addHiddenRecords(journey, 'Application__c', scope, binds, applications.size());
        }
    }

    private static void addRequestDecisions(Journey journey, Set<Id> applicationIds, PageRequest pageRequest) {
        if (!shouldReadSource(pageRequest, 'Application_Decision__c')) {
            return;
        }
        String scope = 'Application__c IN :applicationIds';
        Map<String, Object> binds = new Map<String, Object>{ 'applicationIds' => applicationIds };
        if (!Schema.SObjectType.Application_Decision__c.isAccessible()) {
            addHiddenRecords(journey, 'Application_Decision__c', scope, binds, 0);
            journey.notes.add('Vedtak er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<Application_Decision__c> decisions;
        try {
            decisions = [
                SELECT Id, Name, CreatedDate, Application__c, Process_status__c, Status__c
                FROM Application_Decision__c
                WHERE
                    Application__c IN :applicationIds
                    AND (CreatedDate > :pageRequest.afterTimestamp
                    OR (CreatedDate = :pageRequest.afterTimestamp
                    AND Id > :pageRequest.afterRecordId))
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Application_Decision__c', scope, binds, 0);
            journey.notes.add('Vedtak kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(
            journey,
            'Application_Decision__c',
            'Application__c IN :applicationIds',
            new Map<String, Object>{ 'applicationIds' => applicationIds },
            decisions,
            'Application_Decision__c',
            pageRequest
        );
        for (Application_Decision__c decision : decisions) {
            journey.entries.add(
                new Entry(
                    decision.CreatedDate,
                    'Application_Decision__c',
                    'Vedtak ' + decision.Name,
                    'Prosess-status: ' + decision.Process_status__c,
                    decision.Id
                )
            );
        }
    }

    private static void addRequestAgreements(
        Journey journey,
        Id accessRequestId,
        Set<Id> applicationIds,
        PageRequest pageRequest
    ) {
        if (!shouldReadSource(pageRequest, 'Agreement__c')) {
            return;
        }
        String scope = 'Access_Request__c = :accessRequestId OR Application__c IN :applicationIds';
        Map<String, Object> binds = new Map<String, Object>{
            'accessRequestId' => accessRequestId,
            'applicationIds' => applicationIds
        };
        if (!Schema.SObjectType.Agreement__c.isAccessible()) {
            addHiddenRecords(journey, 'Agreement__c', scope, binds, 0);
            journey.notes.add('Avtalar er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<Agreement__c> agreements;
        try {
            agreements = [
                SELECT Id, Name, CreatedDate, Status__c, Application__c
                FROM Agreement__c
                WHERE
                    (Access_Request__c = :accessRequestId
                    OR Application__c IN :applicationIds)
                    AND (CreatedDate > :pageRequest.afterTimestamp
                    OR (CreatedDate = :pageRequest.afterTimestamp
                    AND Id > :pageRequest.afterRecordId))
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Agreement__c', scope, binds, 0);
            journey.notes.add('Avtalar kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(
            journey,
            'Agreement__c',
            'Access_Request__c = :accessRequestId OR Application__c IN :applicationIds',
            new Map<String, Object>{ 'accessRequestId' => accessRequestId, 'applicationIds' => applicationIds },
            agreements,
            'Agreement__c',
            pageRequest
        );
        for (Agreement__c agreement : agreements) {
            journey.entries.add(
                new Entry(
                    agreement.CreatedDate,
                    'Agreement__c',
                    'Avtale ' + agreement.Name,
                    'Status: ' + agreement.Status__c,
                    agreement.Id
                )
            );
        }
    }

    private static void addRequestJobs(
        Journey journey,
        Id accessRequestId,
        Set<Id> applicationIds,
        PageRequest pageRequest
    ) {
        if (!shouldReadSource(pageRequest, 'P360_Archive_Job__c')) {
            return;
        }
        String scope = 'Access_Request__c = :accessRequestId OR Application__c IN :applicationIds';
        Map<String, Object> binds = new Map<String, Object>{
            'accessRequestId' => accessRequestId,
            'applicationIds' => applicationIds
        };
        if (!Schema.SObjectType.P360_Archive_Job__c.isAccessible()) {
            addHiddenRecords(journey, 'P360_Archive_Job__c', scope, binds, 0);
            journey.notes.add('P360-jobbar er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<P360_Archive_Job__c> jobs;
        try {
            jobs = [
                SELECT
                    Id,
                    Name,
                    CreatedDate,
                    Status__c,
                    Archive_Event_Type__c,
                    Attempt_Count__c,
                    Last_Error_Code__c,
                    Application__c
                FROM P360_Archive_Job__c
                WHERE
                    (Access_Request__c = :accessRequestId
                    OR Application__c IN :applicationIds)
                    AND (CreatedDate > :pageRequest.afterTimestamp
                    OR (CreatedDate = :pageRequest.afterTimestamp
                    AND Id > :pageRequest.afterRecordId))
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'P360_Archive_Job__c', scope, binds, 0);
            journey.notes.add('P360-jobbar kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(
            journey,
            'P360_Archive_Job__c',
            'Access_Request__c = :accessRequestId OR Application__c IN :applicationIds',
            new Map<String, Object>{ 'accessRequestId' => accessRequestId, 'applicationIds' => applicationIds },
            jobs,
            'P360_Archive_Job__c',
            pageRequest
        );
        for (P360_Archive_Job__c job : jobs) {
            String detail =
                'Status: ' +
                job.Status__c +
                ', forsøk: ' +
                (job.Attempt_Count__c == null ? 0 : job.Attempt_Count__c.intValue());
            if (String.isNotBlank(job.Last_Error_Code__c)) {
                detail += ', siste feil: ' + job.Last_Error_Code__c;
            }
            journey.entries.add(
                new Entry(
                    job.CreatedDate,
                    'P360_Archive_Job__c',
                    'P360-jobb ' + job.Archive_Event_Type__c,
                    detail,
                    job.Id
                )
            );
        }
    }

    private static void addRequestFiles(
        Journey journey,
        Set<Id> relatedIds,
        Map<Id, String> phaseById,
        PageRequest pageRequest
    ) {
        if (!shouldReadSource(pageRequest, 'ContentDocumentLink')) {
            return;
        }
        String scope = 'LinkedEntityId IN :relatedIds';
        Map<String, Object> binds = new Map<String, Object>{ 'relatedIds' => relatedIds };
        if (!Schema.SObjectType.ContentDocumentLink.isAccessible()) {
            addHiddenRecords(journey, 'ContentDocumentLink', scope, binds, 0);
            journey.notes.add('Vedlegg er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<ContentDocumentLink> links;
        try {
            links = [
                SELECT Id, ContentDocumentId, LinkedEntityId, SystemModstamp
                FROM ContentDocumentLink
                WHERE
                    LinkedEntityId IN :relatedIds
                    AND (SystemModstamp > :pageRequest.afterTimestamp
                    OR (SystemModstamp = :pageRequest.afterTimestamp
                    AND Id > :pageRequest.afterRecordId))
                WITH USER_MODE
                ORDER BY SystemModstamp, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'ContentDocumentLink', scope, binds, 0);
            journey.notes.add('Vedlegg kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, 'ContentDocumentLink', scope, binds, links, 'ContentDocumentLink', pageRequest);
        collectRequestFileEntries(journey, links, phaseById);
    }

    /** Allows a deterministic page test because Salesforce manages link timestamps. */
    @TestVisible
    private static void collectRequestFileEntries(
        Journey journey,
        List<ContentDocumentLink> links,
        Map<Id, String> phaseById
    ) {
        Map<Id, Entry> entriesByDocumentId = new Map<Id, Entry>();
        for (ContentDocumentLink link : links) {
            String phase = phaseById.get(link.LinkedEntityId);
            Entry existing = entriesByDocumentId.get(link.ContentDocumentId);
            if (existing == null) {
                // A link is not edited after it is created, so SystemModstamp is the time the file was linked.
                existing = new Entry(
                    link.SystemModstamp,
                    'ContentDocument',
                    'Vedlegg lagt til',
                    null,
                    link.ContentDocumentId
                );
                existing.sourceRecordId = link.Id;
                existing.phase = phase == null ? 'DRAFT' : phase;
                entriesByDocumentId.put(link.ContentDocumentId, existing);
                journey.entries.add(existing);
            } else if (phaseRank(phase) > phaseRank(existing.phase)) {
                existing.phase = phase;
                existing.sourceRecordId = link.Id;
                existing.timestamp = link.SystemModstamp;
            }
        }
    }

    private static Integer phaseRank(String phase) {
        if (phase == 'AGREEMENT') {
            return 5;
        }
        if (phase == 'DECISION') {
            return 4;
        }
        if (phase == 'CASE_HANDLING') {
            return 3;
        }
        if (phase == 'SUBMISSION') {
            return 2;
        }
        if (phase == 'DRAFT') {
            return 1;
        }
        return 0;
    }

    private static void addRequestTasks(Journey journey, Set<Id> relatedIds, PageRequest pageRequest) {
        if (!shouldReadSource(pageRequest, 'Task')) {
            return;
        }
        String scope = 'WhatId IN :relatedIds AND IsDeleted = false';
        Map<String, Object> binds = new Map<String, Object>{ 'relatedIds' => relatedIds };
        if (!Schema.SObjectType.Task.isAccessible()) {
            addHiddenRecords(journey, 'Task', scope, binds, 0);
            journey.notes.add('Oppgåver er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<Task> tasks;
        try {
            tasks = [
                SELECT Id, CreatedDate, Status, TaskSubtype
                FROM Task
                WHERE
                    WhatId IN :relatedIds
                    AND IsDeleted = FALSE
                    AND (CreatedDate > :pageRequest.afterTimestamp
                    OR (CreatedDate = :pageRequest.afterTimestamp
                    AND Id > :pageRequest.afterRecordId))
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
                ALL ROWS
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Task', scope, binds, 0);
            journey.notes.add('Oppgåver kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, 'Task', scope, binds, tasks, 'Task', pageRequest);
        for (Task task : tasks) {
            journey.entries.add(
                new Entry(
                    task.CreatedDate,
                    'Task',
                    'Oppgåve oppretta',
                    'Status: ' + task.Status + ', type: ' + task.TaskSubtype,
                    task.Id
                )
            );
        }
    }

    private static void addRequestEmails(Journey journey, Set<Id> relatedIds, PageRequest pageRequest) {
        if (!shouldReadSource(pageRequest, 'EmailMessage')) {
            return;
        }
        String scope = 'RelatedToId IN :relatedIds';
        Map<String, Object> binds = new Map<String, Object>{ 'relatedIds' => relatedIds };
        if (!Schema.SObjectType.EmailMessage.isAccessible()) {
            addHiddenRecords(journey, 'EmailMessage', scope, binds, 0);
            journey.notes.add('E-postar er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<EmailMessage> emails;
        try {
            emails = [
                SELECT Id, CreatedDate, MessageDate, Incoming
                FROM EmailMessage
                WHERE
                    RelatedToId IN :relatedIds
                    AND (CreatedDate > :pageRequest.afterTimestamp
                    OR (CreatedDate = :pageRequest.afterTimestamp
                    AND Id > :pageRequest.afterRecordId))
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'EmailMessage', scope, binds, 0);
            journey.notes.add('E-postar kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, 'EmailMessage', scope, binds, emails, 'EmailMessage', pageRequest);
        for (EmailMessage email : emails) {
            journey.entries.add(
                new Entry(
                    email.MessageDate == null ? email.CreatedDate : email.MessageDate,
                    'EmailMessage',
                    email.Incoming ? 'E-post motteken' : 'E-post send',
                    null,
                    email.Id
                )
            );
        }
    }

    private static void addRequestThreads(Journey journey, Set<Id> relatedIds, PageRequest pageRequest) {
        if (!shouldReadSource(pageRequest, 'Thread__c')) {
            return;
        }
        String scope = 'CRM_Related_Object__c IN :relatedIds';
        Map<String, Object> binds = new Map<String, Object>{ 'relatedIds' => relatedIds };
        if (!Schema.SObjectType.Thread__c.isAccessible()) {
            addHiddenRecords(journey, 'Thread__c', scope, binds, 0);
            journey.notes.add('Dialogar er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<Thread__c> threads;
        try {
            threads = [
                SELECT Id, CreatedDate
                FROM Thread__c
                WHERE
                    CRM_Related_Object__c IN :relatedIds
                    AND (CreatedDate > :pageRequest.afterTimestamp
                    OR (CreatedDate = :pageRequest.afterTimestamp
                    AND Id > :pageRequest.afterRecordId))
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Thread__c', scope, binds, 0);
            journey.notes.add('Dialogar kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, 'Thread__c', scope, binds, threads, 'Thread__c', pageRequest);
        for (Thread__c thread : threads) {
            journey.entries.add(new Entry(thread.CreatedDate, 'Thread__c', 'Dialog oppretta', null, thread.Id));
        }
    }

    // SMS are linked to applications only through a dialogue. Message text and recipient are never read.
    private static void addRequestSms(Journey journey, Set<Id> relatedIds, PageRequest pageRequest) {
        if (!shouldReadSource(pageRequest, 'SMS__c')) {
            return;
        }
        if (!Schema.SObjectType.SMS__c.isAccessible()) {
            journey.notes.add(System.Label.AAREG_AdminJourney_SmsHidden);
            return;
        }
        if (!Schema.SObjectType.Thread__c.isAccessible()) {
            journey.notes.add(System.Label.AAREG_AdminJourney_SmsUnreadable);
            return;
        }
        List<SMS__c> messages;
        try {
            messages = [
                SELECT Id, CreatedDate, Status__c, Type__c
                FROM SMS__c
                WHERE
                    Thread__c IN (SELECT Id FROM Thread__c WHERE CRM_Related_Object__c IN :relatedIds)
                    AND (CreatedDate > :pageRequest.afterTimestamp
                    OR (CreatedDate = :pageRequest.afterTimestamp
                    AND Id > :pageRequest.afterRecordId))
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            journey.notes.add(System.Label.AAREG_AdminJourney_SmsUnreadable);
            return;
        }
        trimToSourcePage(journey, messages, 'SMS__c');
        for (SMS__c message : messages) {
            journey.entries.add(
                new Entry(
                    message.CreatedDate,
                    'SMS__c',
                    'SMS',
                    'Status: ' + message.Status__c + ', type: ' + message.Type__c,
                    message.Id
                )
            );
        }
    }

    private static void addRequestLogs(Journey journey, Set<Id> relatedIds, PageRequest pageRequest) {
        if (!shouldReadSource(pageRequest, 'Application_Log__c')) {
            return;
        }
        Set<String> references = new Set<String>();
        for (Id relatedId : relatedIds) {
            references.add(String.valueOf(relatedId));
            references.add(String.valueOf(relatedId).left(15));
        }
        String scope = 'Referrence_ID__c IN :references';
        Map<String, Object> binds = new Map<String, Object>{ 'references' => references };
        if (!Schema.SObjectType.Application_Log__c.isAccessible()) {
            addHiddenRecords(journey, 'Application_Log__c', scope, binds, 0);
            journey.notes.add('Integrasjonsloggar er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<Application_Log__c> logs;
        try {
            logs = [
                SELECT Id, CreatedDate, Log_Level__c, Source_Class__c
                FROM Application_Log__c
                WHERE
                    Referrence_ID__c IN :references
                    AND (CreatedDate > :pageRequest.afterTimestamp
                    OR (CreatedDate = :pageRequest.afterTimestamp
                    AND Id > :pageRequest.afterRecordId))
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Application_Log__c', scope, binds, 0);
            journey.notes.add('Integrasjonsloggar kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, 'Application_Log__c', scope, binds, logs, 'Application_Log__c', pageRequest);
        for (Application_Log__c log : logs) {
            journey.entries.add(
                new Entry(
                    log.CreatedDate,
                    'Application_Log__c',
                    log.Log_Level__c + ' frå ' + log.Source_Class__c,
                    null,
                    log.Id
                )
            );
        }
    }

    private static void addRequestHistory(
        Journey journey,
        String historyObject,
        Set<Id> parentIds,
        String source,
        Set<String> allowedFields,
        Map<String, Schema.SObjectField> fields,
        PageRequest pageRequest
    ) {
        if (parentIds.isEmpty() || !shouldReadSource(pageRequest, historyObject)) {
            return;
        }
        String scope = 'ParentId IN :parentIds AND Field IN :allowedFields';
        Map<String, Object> binds = new Map<String, Object>{
            'parentIds' => parentIds,
            'allowedFields' => allowedFields,
            'afterTimestamp' => pageRequest.afterTimestamp,
            'afterRecordId' => pageRequest.afterRecordId,
            'queryLimit' => QUERY_LIMIT
        };
        List<SObject> history;
        try {
            history = Database.queryWithBinds(
                'SELECT Id, ParentId, Field, OldValue, NewValue, CreatedDate FROM ' +
                    historyObject +
                    ' WHERE ' +
                    scope +
                    ' AND (CreatedDate > :afterTimestamp OR (CreatedDate = :afterTimestamp AND Id > :afterRecordId))' +
                    ' ORDER BY CreatedDate, Id LIMIT :queryLimit',
                binds,
                AccessLevel.USER_MODE
            );
        } catch (QueryException error) {
            journey.notes.add('Historikk for ' + source + ' kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(
            journey,
            historyObject,
            scope,
            new Map<String, Object>{ 'parentIds' => parentIds, 'allowedFields' => allowedFields },
            history,
            historyObject,
            pageRequest
        );
        Set<String> casehandlerChanges = new Set<String>();
        for (SObject change : history) {
            String fieldName = (String) change.get('Field');
            Schema.SObjectField field = fields.get(fieldName);
            String label = field == null ? fieldName : field.getDescribe().getLabel();
            Boolean isCasehandlerChange = fieldName == 'CasehandlerOwner__c';
            // Lookup history is stored as an id row and a name row; show one identity-free event.
            if (
                isCasehandlerChange &&
                !casehandlerChanges.add(String.valueOf(change.get('ParentId')) + change.get('CreatedDate'))
            ) {
                continue;
            }
            Entry entry = new Entry(
                (Datetime) change.get('CreatedDate'),
                historyObject,
                isCasehandlerChange ? 'Saksbehandlar endra' : 'Endra ' + label,
                isCasehandlerChange
                    ? null
                    : displayValue(change.get('OldValue')) + ' → ' + displayValue(change.get('NewValue')),
                (Id) change.get('ParentId')
            );
            entry.sourceRecordId = (Id) change.get('Id');
            if (historyObject == 'Application__History') {
                entry.phase = historyPhase(fieldName, change.get('OldValue'), change.get('NewValue'));
            }
            journey.entries.add(entry);
        }
    }

    private static void limitVisibleRecords(
        Journey journey,
        String objectName,
        String whereClause,
        Map<String, Object> binds,
        List<SObject> records,
        String source,
        PageRequest pageRequest
    ) {
        if (!trimToSourcePage(journey, records, source) && pageRequest.source == null) {
            addHiddenRecords(journey, objectName, whereClause, binds, records.size());
        }
    }

    private static Boolean trimToSourcePage(Journey journey, List<SObject> records, String source) {
        if (records.size() > MAX_PER_SOURCE) {
            while (records.size() > MAX_PER_SOURCE) {
                records.remove(records.size() - 1);
            }
            SObject lastRecord = records[records.size() - 1];
            journey.continuations.add(
                new SourceContinuation(source, sourceTimestamp(lastRecord, source), (Id) lastRecord.get('Id'))
            );
            return true;
        }
        return false;
    }

    private static Datetime sourceTimestamp(SObject record, String source) {
        if (source == 'ContentDocumentLink') {
            return (Datetime) record.get('SystemModstamp');
        }
        return (Datetime) record.get('CreatedDate');
    }

    private static void addHiddenRecords(
        Journey journey,
        String objectName,
        String whereClause,
        Map<String, Object> binds,
        Integer visibleCount
    ) {
        Integer totalCount = new HiddenRecordCounter().count(objectName, whereClause, binds);
        journey.hiddenCount += Math.max(0, totalCount - visibleCount);
    }

    private static Application__c readApplication(Id applicationId) {
        List<Application__c> applications;
        try {
            applications = [
                SELECT
                    Id,
                    Name,
                    CreatedDate,
                    Status__c,
                    ApplicationSubmittedDate__c,
                    DecisionDate__c,
                    AA_ApplicationArchivedDate__c,
                    AA_DecisionArchivedDate__c
                FROM Application__c
                WHERE Id = :applicationId
                WITH USER_MODE
                LIMIT 1
            ];
        } catch (QueryException error) {
            throw handled('Du har ikkje lesetilgang til søknader. Be om permission set-et AAREG_Admin_Viewer.');
        }
        if (applications.isEmpty()) {
            throw handled('Fann ikkje søknaden, eller han er ikkje delt med deg.');
        }
        return applications[0];
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }

    private static void addApplicationEvents(Journey journey, Application__c application) {
        String source = 'Application__c';
        journey.entries.add(
            new Entry(
                application.CreatedDate,
                source,
                'Søknad oppretta',
                'Status no: ' + application.Status__c,
                application.Id
            )
        );
        addDateEvent(journey, application.ApplicationSubmittedDate__c, 'Sendt inn', application.Id);
        addDateEvent(journey, application.DecisionDate__c, 'Vedtaksdato', application.Id);
        addTimeEvent(journey, application.AA_ApplicationArchivedDate__c, 'Søknad arkivert i P360', application.Id);
        addTimeEvent(journey, application.AA_DecisionArchivedDate__c, 'Vedtak arkivert i P360', application.Id);
    }

    private static void addDateEvent(Journey journey, Date value, String title, Id recordId) {
        if (value != null) {
            // Date-only steps are placed at the end of the day so they never precede same-day events with a time.
            Entry entry = new Entry(
                Datetime.newInstance(value, Time.newInstance(23, 59, 59, 0)),
                'Application__c',
                title,
                'Dato utan klokkeslett',
                recordId
            );
            entry.dateOnly = true;
            journey.entries.add(entry);
        }
    }

    private static void addTimeEvent(Journey journey, Datetime value, String title, Id recordId) {
        if (value != null) {
            journey.entries.add(new Entry(value, 'Application__c', title, null, recordId));
        }
    }

    private static void addHistory(Journey journey, Id applicationId) {
        Set<String> allowedFields = new Set<String>{
            'Status__c',
            'Casehandler_Status__c',
            'CasehandlerOwner__c',
            'ApplicationDeadlineForReply__c'
        };
        try {
            List<Application__History> history = [
                SELECT Id, Field, OldValue, NewValue, CreatedDate
                FROM Application__History
                WHERE ParentId = :applicationId AND Field IN :allowedFields
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :MAX_PER_SOURCE
            ];
            Map<String, Schema.SObjectField> fields = Schema.SObjectType.Application__c.fields.getMap();
            Set<Datetime> casehandlerChanges = new Set<Datetime>();
            for (Application__History change : history) {
                if (change.Field == 'CasehandlerOwner__c') {
                    // Lookup history is stored as an id row and a name row; show one identity-free event.
                    if (casehandlerChanges.add(change.CreatedDate)) {
                        Entry entry = new Entry(
                            change.CreatedDate,
                            'Application__History',
                            'Saksbehandlar endra',
                            null,
                            applicationId
                        );
                        entry.sourceRecordId = change.Id;
                        journey.entries.add(entry);
                    }
                    continue;
                }
                Schema.SObjectField field = fields.get(change.Field);
                String label = field == null ? change.Field : field.getDescribe().getLabel();
                Entry entry = new Entry(
                    change.CreatedDate,
                    'Application__History',
                    'Endra ' + label,
                    displayValue(change.OldValue) + ' → ' + displayValue(change.NewValue),
                    applicationId
                );
                entry.sourceRecordId = change.Id;
                entry.phase = historyPhase(change.Field, change.OldValue, change.NewValue);
                journey.entries.add(entry);
            }
            if (history.isEmpty()) {
                journey.notes.add(
                    'Ingen sporte feltendringar enno. Feltsporing gjeld berre endringar etter at ho vart slått på.'
                );
            }
        } catch (QueryException error) {
            journey.notes.add('Feltendringar kunne ikkje lesast: ' + error.getMessage());
        }
    }

    @TestVisible
    private static String historyPhase(String fieldName, Object oldValue, Object newValue) {
        if (fieldName == 'Status__c' && oldValue == 'Additional Information Required' && newValue == 'In Progress') {
            return 'SUBMISSION';
        }
        return null;
    }

    private static String displayValue(Object value) {
        return value == null ? '(tom)' : String.valueOf(value);
    }

    private static Integer addDecisions(Journey journey, Id applicationId) {
        if (
            !countHiddenWhenUnreadable(
                journey,
                Schema.SObjectType.Application_Decision__c,
                'Application_Decision__c',
                'Application__c',
                applicationId
            )
        ) {
            return 0;
        }
        List<Application_Decision__c> decisions = [
            SELECT Id, Name, CreatedDate, Process_status__c
            FROM Application_Decision__c
            WHERE Application__c = :applicationId
            WITH USER_MODE
            ORDER BY CreatedDate
            LIMIT :MAX_PER_SOURCE
        ];
        for (Application_Decision__c decision : decisions) {
            journey.entries.add(
                new Entry(
                    decision.CreatedDate,
                    'Application_Decision__c',
                    'Vedtak ' + decision.Name,
                    'Prosess-status: ' + decision.Process_status__c,
                    decision.Id
                )
            );
        }
        return decisions.size();
    }

    private static void addAgreements(Journey journey, Id applicationId) {
        if (
            !countHiddenWhenUnreadable(
                journey,
                Schema.SObjectType.Agreement__c,
                'Agreement__c',
                'Application__c',
                applicationId
            )
        ) {
            return;
        }
        for (Agreement__c agreement : [
            SELECT Id, Name, CreatedDate, Status__c
            FROM Agreement__c
            WHERE Application__c = :applicationId
            WITH USER_MODE
            ORDER BY CreatedDate
            LIMIT :MAX_PER_SOURCE
        ]) {
            journey.entries.add(
                new Entry(
                    agreement.CreatedDate,
                    'Agreement__c',
                    'Avtale ' + agreement.Name,
                    'Status: ' + agreement.Status__c,
                    agreement.Id
                )
            );
        }
    }

    private static void addFiles(Journey journey, Id applicationId) {
        try {
            for (ContentDocumentLink link : [
                SELECT
                    ContentDocumentId,
                    ContentDocument.Title,
                    ContentDocument.FileExtension,
                    ContentDocument.CreatedDate
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :applicationId
                WITH USER_MODE
                LIMIT :MAX_PER_SOURCE
            ]) {
                journey.entries.add(
                    new Entry(
                        link.ContentDocument.CreatedDate,
                        'ContentDocument',
                        'Fil lasta opp',
                        link.ContentDocument.Title +
                        (link.ContentDocument.FileExtension == null ? '' : '.' + link.ContentDocument.FileExtension),
                        link.ContentDocumentId
                    )
                );
            }
        } catch (QueryException error) {
            journey.notes.add('Filer kunne ikkje lesast: ' + error.getMessage());
        }
    }

    private static Boolean isArchived(String latestArchiveStatus, Application__c application) {
        if (latestArchiveStatus != null) {
            return latestArchiveStatus == 'Succeeded';
        }
        return application.AA_ApplicationArchivedDate__c != null || application.AA_DecisionArchivedDate__c != null;
    }

    private static String addJobs(Journey journey, Id applicationId) {
        if (
            !countHiddenWhenUnreadable(
                journey,
                Schema.SObjectType.P360_Archive_Job__c,
                'P360_Archive_Job__c',
                'Application__c',
                applicationId
            )
        ) {
            return null;
        }
        for (P360_Archive_Job__c job : [
            SELECT
                Id,
                Name,
                CreatedDate,
                Status__c,
                Archive_Event_Type__c,
                Attempt_Count__c,
                Correlation_Id__c,
                Last_Error_Code__c
            FROM P360_Archive_Job__c
            WHERE Application__c = :applicationId
            WITH USER_MODE
            ORDER BY CreatedDate, Id
            LIMIT :MAX_PER_SOURCE
        ]) {
            String detail =
                'Status: ' +
                job.Status__c +
                ', forsøk: ' +
                (job.Attempt_Count__c == null ? 0 : job.Attempt_Count__c.intValue()) +
                ', korrelasjons-ID: ' +
                job.Correlation_Id__c;
            if (String.isNotBlank(job.Last_Error_Code__c)) {
                detail += ', siste feil: ' + job.Last_Error_Code__c;
            }
            journey.entries.add(
                new Entry(
                    job.CreatedDate,
                    'P360_Archive_Job__c',
                    'P360-jobb ' + job.Archive_Event_Type__c,
                    detail,
                    job.Id
                )
            );
        }
        List<P360_Archive_Job__c> latestApplicationDocumentJobs = [
            SELECT Status__c
            FROM P360_Archive_Job__c
            WHERE Application__c = :applicationId AND Archive_Event_Type__c = 'ApplicationDocument'
            WITH USER_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 1
        ];
        return latestApplicationDocumentJobs.isEmpty() ? null : latestApplicationDocumentJobs[0].Status__c;
    }

    private static void addLogs(Journey journey, Id applicationId) {
        if (!Schema.SObjectType.Application_Log__c.isAccessible()) {
            journey.notes.add('Du har ikkje lesetilgang til Application_Log__c; loggar er ikkje med.');
            return;
        }
        Set<String> references = new Set<String>{
            String.valueOf(applicationId),
            String.valueOf(applicationId).left(15)
        };
        for (Application_Log__c log : [
            SELECT Id, Name, CreatedDate, Log_Level__c, Source_Class__c
            FROM Application_Log__c
            WHERE Referrence_ID__c IN :references
            WITH USER_MODE
            ORDER BY CreatedDate
            LIMIT :MAX_PER_SOURCE
        ]) {
            journey.entries.add(
                new Entry(
                    log.CreatedDate,
                    'Application_Log__c',
                    log.Log_Level__c + ' frå ' + log.Source_Class__c,
                    null,
                    log.Id
                )
            );
        }
    }

    private static void addEmails(Journey journey, Id applicationId) {
        try {
            for (EmailMessage email : [
                SELECT Id, MessageDate, Incoming
                FROM EmailMessage
                WHERE RelatedToId = :applicationId
                WITH USER_MODE
                ORDER BY MessageDate
                LIMIT :MAX_PER_SOURCE
            ]) {
                journey.entries.add(
                    new Entry(
                        email.MessageDate,
                        'EmailMessage',
                        email.Incoming ? 'E-post motteken' : 'E-post send',
                        null,
                        email.Id
                    )
                );
            }
        } catch (QueryException error) {
            journey.notes.add('E-post kunne ikkje lesast: ' + error.getMessage());
        }
    }

    private static void addThreads(Journey journey, Id applicationId) {
        try {
            for (Thread__c thread : [
                SELECT Id, CreatedDate
                FROM Thread__c
                WHERE CRM_Related_Object__c = :applicationId
                WITH USER_MODE
                ORDER BY CreatedDate
                LIMIT :MAX_PER_SOURCE
            ]) {
                journey.entries.add(new Entry(thread.CreatedDate, 'Thread__c', 'Dialog oppretta', null, thread.Id));
            }
        } catch (QueryException error) {
            journey.notes.add('Dialogar kunne ikkje lesast: ' + error.getMessage());
        }
    }

    private static Boolean countHiddenWhenUnreadable(
        Journey journey,
        Schema.DescribeSObjectResult describe,
        String objectName,
        String lookupField,
        Id applicationId
    ) {
        if (describe.isAccessible()) {
            return true;
        }
        journey.hiddenCount += new HiddenRecordCounter()
            .count(
                objectName,
                lookupField + ' = :applicationId',
                new Map<String, Object>{ 'applicationId' => applicationId }
            );
        journey.notes.add('Du har ikkje lesetilgang til ' + objectName + '.');
        return false;
    }

    private with sharing class HiddenRecordCounter {
        private Integer count(String objectName, String whereClause, Map<String, Object> binds) {
            return Database.countQueryWithBinds(
                'SELECT COUNT() FROM ' +
                    objectName +
                    ' WHERE ' +
                    whereClause +
                    (objectName == 'Task' ? ' ALL ROWS' : ''),
                binds,
                AccessLevel.SYSTEM_MODE
            );
        }
    }
}
