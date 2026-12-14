/**
 * Verifies the live P360 case view on Access Request: what the user sees, the fallback when P360 does not answer,
 * the access checks, and the audited file download.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Case View
 */
@IsTest
private class P360_CaseViewServiceTest {
    private static final String CASE_NUMBER = '26/00042';
    private static final String P360_ERROR_TEXT = 'Intern P360-feil for 01017012345';

    @TestSetup
    static void createAccessRequestWithArchivedDocuments() {
        insert as system new P360_Integration_Setting__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Named_Credential_Name__c = 'P360AaregIntegrationTest',
            Web_Base_Url__c = 'https://p360.example.com'
        );
        Access_Request__c accessRequest = new Access_Request__c(P360_Case_Number__c = CASE_NUMBER);
        insert as system accessRequest;
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            P360_Document_Number__c = CASE_NUMBER + '-1'
        );
        insert as system application;
        insert as system new Application_Decision__c(
            Application__c = application.Id,
            P360_Document_Number__c = CASE_NUMBER + '-2'
        );
        insert as system new P360_Archive_Job__c(
            Access_Request__c = accessRequest.Id,
            Application__c = application.Id,
            Archive_Event_Type__c = 'ApplicationDocument',
            Status__c = 'Succeeded',
            Idempotency_Key__c = 'case-view-test-1',
            Correlation_Id__c = 'case-view-test-1'
        );
    }

    /**
     * Verifies that the case, its documents and their files are shown live from P360, with Salesforce-created
     * documents recognised and unknown documents marked as created outside Salesforce.
     */
    @IsTest
    static void caseDocumentsAndFilesAreShownFromP360() {
        P360_FakeSifServer p360 = answeringWithCaseAndDocuments();
        User viewer = createMinimumAccessCaseViewer();

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('P360', view.source);
        System.Assert.isNull(view.fallbackReason);
        System.Assert.areEqual(CASE_NUMBER, view.caseNumber);
        System.Assert.areEqual('Tilgang til Aa-registeret', view.title);
        System.Assert.areEqual('Under behandling', view.status);
        System.Assert.areEqual('Saksbehandlar Test', view.responsiblePersonName);
        System.Assert.areEqual(externalCaseId(), view.externalReference);
        System.Assert.areEqual('https://p360.example.com/locator/case/200001', view.url);
        System.Assert.areEqual(Datetime.newInstanceGmt(2026, 12, 1, 8, 0, 0), view.createdDate);
        System.Assert.areEqual(Datetime.newInstanceGmt(2026, 12, 3, 20, 19, 29), view.lastChangedDate);
        System.Assert.areEqual(3, view.documents.size());

        P360_CaseViewService.DocumentView application = view.documents[0];
        System.Assert.areEqual(CASE_NUMBER + '-1', application.documentNumber);
        System.Assert.areEqual('Søknad', application.origin);
        System.Assert.isTrue(application.createdBySalesforce);
        System.Assert.areEqual('Inngåande', application.direction);
        System.Assert.areEqual('Journalført', application.status);
        System.Assert.areEqual('Avsendar: Testverksemd AS', application.contacts[0]);
        System.Assert.areEqual(1, application.files.size());
        System.Assert.areEqual('310992', application.files[0].recno);
        System.Assert.areEqual('PDF', application.files[0].format);
        System.Assert.areEqual(1, application.files[0].version);
        System.Assert.areEqual('Hovuddokument', application.files[0].relationType);

        System.Assert.areEqual('Vedtak', view.documents[1].origin);
        System.Assert.isFalse(view.documents[2].createdBySalesforce);
        System.Assert.areEqual('Oppretta utanfor Salesforce', view.documents[2].origin);
        System.Assert.isFalse(view.canDownload);
        System.Assert.areEqual(
            new List<String>{ 'CaseService/GetCases', 'DocumentService/GetDocuments' },
            p360.operations()
        );
        System.Assert.areEqual(CASE_NUMBER, p360.parameter(0).get('CaseNumber'));
        System.Assert.areEqual(CASE_NUMBER, p360.parameter(1).get('CaseNumber'));
    }

    /**
     * Verifies that a P360 document's calendar date is stable for a UTC viewer.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void p360DocumentDateIsStableForUtcViewer() {
        answeringWithCaseAndDocuments();
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });
        update as system new User(Id = viewer.Id, TimeZoneSidKey = 'GMT');

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual(Date.newInstance(2026, 12, 3), view.documents[0].documentDate);
    }

    /**
     * Falls back to stored data when P360 returns a document from another case.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void documentFromAnotherCaseIsNotExposed() {
        Map<String, Object> foreignDocument = document(
            '26/09999-1',
            'Private document from another case',
            'I',
            'Inngåande'
        );
        foreignDocument.put('CaseNumber', '26/09999');
        Map<String, Object> documentResult = new Map<String, Object>{
            'Successful' => true,
            'Documents' => new List<Object>{ document(CASE_NUMBER + '-1', 'Søknad', 'I', 'Inngåande'), foreignDocument }
        };
        P360_FakeSifServer p360 = P360_FakeSifServer.start()
            .answer('CaseService/GetCases', 200, caseResponse(CASE_NUMBER))
            .answer('DocumentService/GetDocuments', 200, JSON.serialize(documentResult));
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('SALESFORCE', view.source);
        System.Assert.areEqual(
            'P360 svarte med eit ukjent format. Viser lagra data frå Salesforce.',
            view.fallbackReason
        );
        assertStoredData(view);
        System.Assert.isFalse(JSON.serialize(view).contains('Private document from another case'));
        System.Assert.areEqual(
            new List<String>{ 'CaseService/GetCases', 'DocumentService/GetDocuments' },
            p360.operations()
        );
    }

    /**
     * Verifies that the stored fallback timestamp includes changes to related records.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void storedTimestampIncludesRelatedRecordChanges() {
        Access_Request__c accessRequest = [
            SELECT Id, LastModifiedDate
            FROM Access_Request__c
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        Application__c application = [
            SELECT Id, AccountName__c, P360_Document_Number__c
            FROM Application__c
            WHERE Access_Request__c = :accessRequest.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        application.AccountName__c = 'Updated after archival';
        application.P360_Document_Number__c = null;
        update as system application;
        application = [
            SELECT LastModifiedDate
            FROM Application__c
            WHERE Id = :application.Id
            WITH SYSTEM_MODE
        ];
        System.Assert.isTrue(application.LastModifiedDate > accessRequest.LastModifiedDate);

        answeringWithCaseAndDocuments();
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequest.Id);
            System.Test.stopTest();
        }

        System.Assert.areEqual(application.LastModifiedDate, view.storedAt);
    }

    /**
     * Verifies that an Access Request without a stored case number is looked up by its external reference.
     */
    @IsTest
    static void caseWithoutStoredNumberIsFoundByExternalReference() {
        Access_Request__c accessRequest = [SELECT Id, Name FROM Access_Request__c LIMIT 1];
        update as system new Access_Request__c(Id = accessRequest.Id, P360_Case_Number__c = null);
        P360_FakeSifServer p360 = answeringWithCaseAndDocuments();
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        System.runAs(viewer) {
            System.Test.startTest();
            new P360_CaseViewService().getCaseView(accessRequest.Id);
            System.Test.stopTest();
        }

        Map<String, Object> externalId = (Map<String, Object>) p360.parameter(0).get('ExternalId');
        System.Assert.areEqual(externalCaseId(), externalId.get('Id'));
        System.Assert.areEqual(AAREG_ApplicationArchiveRequestBuilder.externalSystem(), externalId.get('Type'));
        System.Assert.areEqual(CASE_NUMBER, p360.parameter(1).get('CaseNumber'));
    }

    /**
     * Verifies that a case P360 does not know is shown with the stored data, without a documents call.
     */
    @IsTest
    static void unknownCaseShowsStoredDataWithoutDocuments() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start()
            .answer('CaseService/GetCases', 200, '{"Successful":true,"TotalCount":0,"Cases":[]}');
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('SALESFORCE', view.source);
        System.Assert.areEqual('P360 fann ikkje saka. Viser lagra data frå Salesforce.', view.fallbackReason);
        assertStoredData(view);
        System.Assert.areEqual(new List<String>{ 'CaseService/GetCases' }, p360.operations());
    }

    /**
     * Verifies that a malformed case response falls back without requesting documents.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void malformedCaseResponseFallsBackWithoutDocumentLookup() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start()
            .answer('CaseService/GetCases', 200, '{"Successful":true,"Cases":{}}');
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('SALESFORCE', view.source);
        System.Assert.areEqual(
            'P360 svarte med eit ukjent format. Viser lagra data frå Salesforce.',
            view.fallbackReason
        );
        System.Assert.areEqual(new List<String>{ 'CaseService/GetCases' }, p360.operations());
    }

    /**
     * Verifies that a case response without a valid matching case number falls back before requesting documents.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void caseWithoutMatchingNumberFallsBackWithoutDocumentLookup() {
        String response = JSON.serialize(
            new Map<String, Object>{
                'Successful' => true,
                'Cases' => new List<Object>{
                    new Map<String, Object>{ 'CaseNumber' => '26/09999', 'Title' => 'Different case' }
                }
            }
        );
        P360_FakeSifServer p360 = P360_FakeSifServer.start().answer('CaseService/GetCases', 200, response);
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('SALESFORCE', view.source);
        System.Assert.areEqual(
            'P360 svarte med eit ukjent format. Viser lagra data frå Salesforce.',
            view.fallbackReason
        );
        System.Assert.areEqual(new List<String>{ 'CaseService/GetCases' }, p360.operations());
    }

    /**
     * Verifies that a case response without a case number never triggers an unscoped document lookup.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void caseWithoutNumberFallsBackWithoutDocumentLookup() {
        String response = JSON.serialize(
            new Map<String, Object>{
                'Successful' => true,
                'Cases' => new List<Object>{
                    new Map<String, Object>{
                        'Title' => 'Case without a number',
                        'ExternalId' => new Map<String, Object>{
                            'Id' => externalCaseId(),
                            'Type' => AAREG_ApplicationArchiveRequestBuilder.externalSystem()
                        }
                    }
                }
            }
        );
        P360_FakeSifServer p360 = P360_FakeSifServer.start().answer('CaseService/GetCases', 200, response);
        Access_Request__c accessRequest = [SELECT Id FROM Access_Request__c LIMIT 1];
        update as system new Access_Request__c(Id = accessRequest.Id, P360_Case_Number__c = null);
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequest.Id);
            System.Test.stopTest();
        }

        System.Assert.areEqual('SALESFORCE', view.source);
        System.Assert.areEqual(
            'P360 svarte med eit ukjent format. Viser lagra data frå Salesforce.',
            view.fallbackReason
        );
        System.Assert.areEqual(new List<String>{ 'CaseService/GetCases' }, p360.operations());
    }

    /**
     * Verifies that a malformed document collection falls back instead of showing an empty live case.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void malformedDocumentCollectionFallsBackToStoredData() {
        P360_FakeSifServer p360 = answeringWithCaseAndDocuments()
            .answer('DocumentService/GetDocuments', 200, '{"Successful":true,"Documents":{}}');
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('SALESFORCE', view.source);
        System.Assert.areEqual(
            'P360 svarte med eit ukjent format. Viser lagra data frå Salesforce.',
            view.fallbackReason
        );
        assertStoredData(view);
        System.Assert.areEqual(
            new List<String>{ 'CaseService/GetCases', 'DocumentService/GetDocuments' },
            p360.operations()
        );
    }

    /**
     * Verifies that a live document without its required identifier falls back to stored data.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void documentWithoutNumberFallsBackToStoredData() {
        P360_FakeSifServer p360 = answeringWithCaseAndDocuments()
            .answer('DocumentService/GetDocuments', 200, '{"Successful":true,"Documents":[{"Title":"No number"}]}');
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('SALESFORCE', view.source);
        System.Assert.areEqual(
            'P360 svarte med eit ukjent format. Viser lagra data frå Salesforce.',
            view.fallbackReason
        );
        assertStoredData(view);
        System.Assert.areEqual(
            new List<String>{ 'CaseService/GetCases', 'DocumentService/GetDocuments' },
            p360.operations()
        );
    }

    /**
     * Verifies that a valid empty document list is distinct from a malformed response.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void emptyDocumentCollectionShowsLiveCase() {
        P360_FakeSifServer p360 = answeringWithCaseAndDocuments()
            .answer('DocumentService/GetDocuments', 200, '{"Successful":true,"Documents":[]}');
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('P360', view.source);
        System.Assert.areEqual(0, view.documents.size());
        System.Assert.isNull(view.fallbackReason);
        System.Assert.areEqual(
            new List<String>{ 'CaseService/GetCases', 'DocumentService/GetDocuments' },
            p360.operations()
        );
    }

    /**
     * Verifies that the configured RPC client is used by the case view.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void configuredRpcClientIsUsedByCaseView() {
        P360_Integration_Setting__c settings = [
            SELECT Id
            FROM P360_Integration_Setting__c
            WHERE SetupOwnerId = :UserInfo.getOrganizationId()
            LIMIT 1
        ];
        update as system new P360_Integration_Setting__c(
            Id = settings.Id,
            Rpc_Client_Class__c = 'P360_CapturingRpcClient',
            Use_Mock_Transport__c = false
        );
        P360_CapturingRpcClient.requests = new List<P360_RpcRequest>();
        P360_CapturingRpcClient.queuedResponses = new List<P360_RpcResponse>{
            P360_CapturingRpcClient.response(200, '{"Successful":true,"Cases":[]}')
        };
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('SALESFORCE', view.source);
        System.Assert.areEqual(1, P360_CapturingRpcClient.requests.size());
        System.Assert.areEqual('CaseService', P360_CapturingRpcClient.requests[0].serviceName);
        System.Assert.areEqual('GetCases', P360_CapturingRpcClient.requests[0].operationName);
        System.Assert.areEqual(CASE_NUMBER, P360_CapturingRpcClient.parameter(0).get('CaseNumber'));
    }

    /**
     * Verifies that a timeout shows the stored data and the reason instead of an error.
     */
    @IsTest
    static void timeoutShowsStoredDataAndReason() {
        P360_FakeSifServer.start().timesOutOn('CaseService/GetCases');
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('SALESFORCE', view.source);
        System.Assert.areEqual('P360 svarte ikkje i tide. Viser lagra data frå Salesforce.', view.fallbackReason);
        assertStoredData(view);
    }

    /**
     * Verifies that HTTP 500 on documents falls back to stored data and never exposes the P360 error text.
     */
    @IsTest
    static void serverErrorShowsStoredDataWithoutP360Text() {
        answeringWithCaseAndDocuments().answer('DocumentService/GetDocuments', 500, P360_ERROR_TEXT);
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('SALESFORCE', view.source);
        System.Assert.areEqual(
            'P360 svarte med feil (HTTP 500). Viser lagra data frå Salesforce.',
            view.fallbackReason
        );
        System.Assert.isFalse(JSON.serialize(view).contains('01017012345'));
        assertStoredData(view);
    }

    /**
     * Verifies that a SIF business error falls back to stored data without the P360 error text.
     */
    @IsTest
    static void rejectedLookupShowsStoredDataWithoutP360Text() {
        P360_FakeSifServer.start().rejects('CaseService/GetCases', P360_ERROR_TEXT);
        User viewer = grantCustomPermissions(new List<String>{ 'AAREG_P360_Case_View' });

        P360_CaseViewService.CaseView view;
        System.runAs(viewer) {
            System.Test.startTest();
            view = new P360_CaseViewService().getCaseView(accessRequestId());
            System.Test.stopTest();
        }

        System.Assert.areEqual('P360 avviste oppslaget. Viser lagra data frå Salesforce.', view.fallbackReason);
        System.Assert.isFalse(JSON.serialize(view).contains('01017012345'));
    }

    /**
     * Verifies that a user without the case view permission is rejected before P360 is called.
     */
    @IsTest
    static void userWithoutCaseViewPermissionIsRejected() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        Id accessRequestId = accessRequestId();

        Boolean rejected = false;
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            try {
                new P360_CaseViewService().getCaseView(accessRequestId);
            } catch (P360_CaseViewService.CaseViewAccessException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(rejected);
        System.Assert.isTrue(p360.operations().isEmpty());
    }

    /**
     * Verifies that a user with the download permission gets the file content, an audit record is written and
     * no file is stored in Salesforce.
     */
    @IsTest
    static void downloadReturnsFileAndWritesAudit() {
        P360_FakeSifServer p360 = answeringWithFileContent(CASE_NUMBER);
        User downloader = grantCustomPermissions(
            new List<String>{ 'AAREG_P360_Case_View', 'AAREG_P360_File_Download' }
        );

        P360_CaseViewService.FileContent file;
        System.runAs(downloader) {
            System.Test.startTest();
            file = new P360_CaseViewService().downloadFile(accessRequestId(), CASE_NUMBER + '-1', '310992');
            System.Test.stopTest();
        }

        System.Assert.areEqual('Søknad.pdf', file.fileName);
        System.Assert.areEqual('application/pdf', file.contentType);
        System.Assert.areEqual(EncodingUtil.base64Encode(Blob.valueOf('%PDF-1.4')), file.base64Data);
        System.Assert.areEqual(true, p360.parameter(0).get('IncludeFileData'));
        System.Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion WITH SYSTEM_MODE]);
        AAREG_Admin_Action__c audit = [
            SELECT Action__c, Target_Record_Id__c, Reference__c, Detail__c, Outcome__c, CreatedById
            FROM AAREG_Admin_Action__c
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('P360_FILE_DOWNLOAD', audit.Action__c);
        System.Assert.areEqual(accessRequestId(), audit.Target_Record_Id__c);
        System.Assert.areEqual(CASE_NUMBER + '-1', audit.Reference__c);
        System.Assert.areEqual('310992', audit.Detail__c);
        System.Assert.isFalse(audit.Detail__c.contains('Søknad'));
        System.Assert.areEqual('Succeeded', audit.Outcome__c);
        System.Assert.areEqual(downloader.Id, audit.CreatedById);
    }

    /**
     * Verifies that a download without a stored case number resolves the P360 case by its external identity first.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void downloadWithoutStoredCaseNumberResolvesCaseBeforeFetchingFile() {
        Access_Request__c accessRequest = [SELECT Id FROM Access_Request__c LIMIT 1];
        update as system new Access_Request__c(Id = accessRequest.Id, P360_Case_Number__c = null);
        P360_FakeSifServer p360 = answeringWithFileContent(CASE_NUMBER)
            .answer('CaseService/GetCases', 200, caseResponse(CASE_NUMBER));
        User downloader = grantCustomPermissions(
            new List<String>{ 'AAREG_P360_Case_View', 'AAREG_P360_File_Download' }
        );

        P360_CaseViewService.FileContent file;
        System.runAs(downloader) {
            System.Test.startTest();
            file = new P360_CaseViewService().downloadFile(accessRequest.Id, CASE_NUMBER + '-1', '310992');
            System.Test.stopTest();
        }

        System.Assert.areEqual('Søknad.pdf', file.fileName);
        System.Assert.areEqual(
            new List<String>{ 'CaseService/GetCases', 'DocumentService/GetDocuments' },
            p360.operations()
        );
        Map<String, Object> externalId = (Map<String, Object>) p360.parameter(0).get('ExternalId');
        System.Assert.areEqual(externalCaseId(), externalId.get('Id'));
        System.Assert.areEqual(CASE_NUMBER + '-1', p360.parameter(1).get('DocumentNumber'));
        System.Assert.areEqual('Succeeded', [SELECT Outcome__c FROM AAREG_Admin_Action__c WITH SYSTEM_MODE].Outcome__c);
    }

    /**
     * Verifies that mock transport configuration prevents direct downloads and audits the refusal.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void mockTransportPreventsAndAuditsDownload() {
        P360_Integration_Setting__c settings = [
            SELECT Id
            FROM P360_Integration_Setting__c
            WHERE SetupOwnerId = :UserInfo.getOrganizationId()
            LIMIT 1
        ];
        update as system new P360_Integration_Setting__c(Id = settings.Id, Use_Mock_Transport__c = true);
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        User downloader = grantCustomPermissions(
            new List<String>{ 'AAREG_P360_Case_View', 'AAREG_P360_File_Download' }
        );

        Boolean rejected = false;
        System.runAs(downloader) {
            System.Test.startTest();
            try {
                new P360_CaseViewService().downloadFile(accessRequestId(), CASE_NUMBER + '-1', '01017012345');
            } catch (P360_CaseViewService.CaseViewAccessException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(rejected);
        System.Assert.isTrue(p360.operations().isEmpty());
        AAREG_Admin_Action__c audit = [
            SELECT Outcome__c, Reason__c
            FROM AAREG_Admin_Action__c
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Denied', audit.Outcome__c);
        System.Assert.areEqual('MOCK_TRANSPORT_ENABLED', audit.Reason__c);
    }

    /**
     * Verifies that unvalidated download input is not persisted in the audit record.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void invalidDownloadInputIsAuditedWithoutPersistingInput() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        User downloader = grantCustomPermissions(
            new List<String>{ 'AAREG_P360_Case_View', 'AAREG_P360_File_Download' }
        );

        Boolean rejected = false;
        System.runAs(downloader) {
            System.Test.startTest();
            try {
                new P360_CaseViewService().downloadFile(accessRequestId(), 'private-text-marker', 'not-a-recno');
            } catch (P360_CaseViewService.CaseViewAccessException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(rejected);
        System.Assert.isTrue(p360.operations().isEmpty());
        AAREG_Admin_Action__c audit = [
            SELECT Reference__c, Detail__c, Outcome__c
            FROM AAREG_Admin_Action__c
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Denied', audit.Outcome__c);
        System.Assert.isNull(audit.Reference__c);
        System.Assert.isNull(audit.Detail__c);
    }

    /**
     * Verifies that a user without the download permission is rejected, P360 is not called and the attempt is
     * audited.
     */
    @IsTest
    static void downloadWithoutPermissionIsRejectedAndAudited() {
        P360_FakeSifServer p360 = answeringWithFileContent(CASE_NUMBER);
        User viewer = createMinimumAccessCaseViewer();

        Boolean rejected = false;
        System.runAs(viewer) {
            System.Test.startTest();
            try {
                new P360_CaseViewService().downloadFile(accessRequestId(), CASE_NUMBER + '-1', '310992');
            } catch (P360_CaseViewService.CaseViewAccessException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(rejected);
        System.Assert.isTrue(p360.operations().isEmpty());
        AAREG_Admin_Action__c audit = [
            SELECT Outcome__c, Detail__c
            FROM AAREG_Admin_Action__c
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Denied', audit.Outcome__c);
        System.Assert.isNull(audit.Detail__c);
    }

    /**
     * Verifies that a document P360 files under another case cannot be downloaded through this Access Request.
     */
    @IsTest
    static void documentFromAnotherCaseIsRejected() {
        answeringWithFileContent('26/09999');
        User downloader = grantCustomPermissions(
            new List<String>{ 'AAREG_P360_Case_View', 'AAREG_P360_File_Download' }
        );

        Boolean rejected = false;
        System.runAs(downloader) {
            System.Test.startTest();
            try {
                new P360_CaseViewService().downloadFile(accessRequestId(), CASE_NUMBER + '-1', '310992');
            } catch (P360_CaseViewService.CaseViewAccessException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(rejected);
        AAREG_Admin_Action__c audit = [SELECT Outcome__c, Reason__c FROM AAREG_Admin_Action__c WITH SYSTEM_MODE];
        System.Assert.areEqual('Denied', audit.Outcome__c);
        System.Assert.areEqual('DOCUMENT_NOT_IN_CASE', audit.Reason__c);
    }

    private static void assertStoredData(P360_CaseViewService.CaseView view) {
        System.Assert.areEqual(CASE_NUMBER, view.caseNumber);
        System.Assert.areEqual(2, view.documents.size());
        System.Assert.areEqual(CASE_NUMBER + '-1', view.documents[0].documentNumber);
        System.Assert.areEqual('Søknad', view.documents[0].origin);
        System.Assert.areEqual('Vedtak', view.documents[1].origin);
        System.Assert.areEqual(1, view.jobs.size());
        System.Assert.areEqual('Succeeded', view.jobs[0].status);
        System.Assert.isNotNull(view.storedAt);
    }

    private static Id accessRequestId() {
        return [SELECT Id FROM Access_Request__c LIMIT 1].Id;
    }

    private static User grantCustomPermissions(List<String> customPermissionNames) {
        User runningUser = new User(Id = UserInfo.getUserId());
        System.runAs(runningUser) {
            PermissionSet permissionSet = new PermissionSet(Name = 'P360CaseViewTest', Label = 'P360 Case View Test');
            insert permissionSet;
            List<SetupEntityAccess> grants = new List<SetupEntityAccess>();
            for (CustomPermission permission : [
                SELECT Id
                FROM CustomPermission
                WHERE DeveloperName IN :customPermissionNames
            ]) {
                grants.add(new SetupEntityAccess(ParentId = permissionSet.Id, SetupEntityId = permission.Id));
            }
            insert grants;
            insert new PermissionSetAssignment(AssigneeId = runningUser.Id, PermissionSetId = permissionSet.Id);
        }
        return runningUser;
    }

    private static User createMinimumAccessCaseViewer() {
        User viewer = P360_TestDataFactory.createMinimumAccessUser();
        Id recordId = accessRequestId();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PermissionSet viewerPermissionSet = [
                SELECT Id
                FROM PermissionSet
                WHERE Name = 'AAREG_Admin_Viewer'
                LIMIT 1
            ];
            PermissionSet caseViewPermissionSet = [
                SELECT Id
                FROM PermissionSet
                WHERE Name = 'AAREG_Admin_P360_Read'
                LIMIT 1
            ];
            insert as system new List<PermissionSetAssignment>{
                new PermissionSetAssignment(AssigneeId = viewer.Id, PermissionSetId = viewerPermissionSet.Id),
                new PermissionSetAssignment(AssigneeId = viewer.Id, PermissionSetId = caseViewPermissionSet.Id)
            };
            Application__c application = [
                SELECT Id
                FROM Application__c
                WHERE Access_Request__c = :recordId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            insert as system new Application__Share(
                ParentId = application.Id,
                UserOrGroupId = viewer.Id,
                AccessLevel = 'Read',
                RowCause = Schema.Application__Share.RowCause.Manual
            );
        }
        return viewer;
    }

    private static P360_FakeSifServer answeringWithCaseAndDocuments() {
        Map<String, Object> documentResult = new Map<String, Object>{
            'Successful' => true,
            'Documents' => new List<Object>{
                document(CASE_NUMBER + '-1', 'Søknad', 'I', 'Inngåande'),
                document(CASE_NUMBER + '-2', 'Vedtak', 'U', 'Utgåande'),
                document(CASE_NUMBER + '-9', 'Notat frå arkivet', 'N', 'Notat')
            }
        };
        return P360_FakeSifServer.start()
            .answer('CaseService/GetCases', 200, caseResponse(CASE_NUMBER))
            .answer('DocumentService/GetDocuments', 200, JSON.serialize(documentResult));
    }

    private static String caseResponse(String caseNumber) {
        Map<String, Object> caseResult = new Map<String, Object>{
            'Successful' => true,
            'TotalCount' => 1,
            'Cases' => new List<Object>{
                new Map<String, Object>{
                    'Recno' => 200001,
                    'CaseNumber' => caseNumber,
                    'Title' => 'Tilgang til Aa-registeret',
                    'Status' => 'Under behandling',
                    'ResponsiblePersonName' => 'Saksbehandlar Test',
                    'ExternalId' => new Map<String, Object>{
                        'Id' => externalCaseId(),
                        'Type' => AAREG_ApplicationArchiveRequestBuilder.externalSystem()
                    },
                    'CreatedDate' => '2026-12-01T10:00:00+02:00',
                    'LastChangedDate' => '2026-12-03 21:19:29',
                    'URL' => '/locator/case/200001'
                }
            }
        };
        return JSON.serialize(caseResult);
    }

    private static String externalCaseId() {
        return 'ACCESS_REQUEST:' + accessRequestId();
    }

    private static Map<String, Object> document(String documentNumber, String title, String typeCode, String typeName) {
        return new Map<String, Object>{
            'DocumentNumber' => documentNumber,
            'Title' => title,
            'CaseNumber' => CASE_NUMBER,
            'Category' => new Map<String, Object>{ 'Code' => typeCode, 'Description' => typeName },
            'Type' => new Map<String, Object>{ 'Code' => typeCode, 'Description' => typeName },
            'StatusCode' => 'J',
            'StatusDescription' => 'Journalført',
            'DocumentDate' => '2026-12-03T00:00:00',
            'URL' => '/locator/document/' + documentNumber,
            'Contacts' => new List<Object>{
                new Map<String, Object>{
                    'Role' => 'Avsendar',
                    'SearchName' => 'Testverksemd AS',
                    'Email' => 'post@example.com'
                }
            },
            'Files' => new List<Object>{
                new Map<String, Object>{
                    'Recno' => 310992,
                    'Title' => title,
                    'Format' => 'PDF',
                    'Version' => 1,
                    'RelationTypeDescription' => 'Hovuddokument'
                }
            }
        };
    }

    private static P360_FakeSifServer answeringWithFileContent(String caseNumber) {
        Map<String, Object> file = new Map<String, Object>{
            'Recno' => '310992',
            'Title' => 'Søknad',
            'Format' => 'PDF',
            'Base64Data' => EncodingUtil.base64Encode(Blob.valueOf('%PDF-1.4'))
        };
        Map<String, Object> result = new Map<String, Object>{
            'Successful' => true,
            'Documents' => new List<Object>{
                new Map<String, Object>{
                    'DocumentNumber' => CASE_NUMBER + '-1',
                    'CaseNumber' => caseNumber,
                    'Files' => new List<Object>{ file }
                }
            }
        };
        return P360_FakeSifServer.start().answer('DocumentService/GetDocuments', 200, JSON.serialize(result));
    }
}
