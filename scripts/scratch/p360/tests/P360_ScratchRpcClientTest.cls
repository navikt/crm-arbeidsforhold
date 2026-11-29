/**
 * Exercises synthetic RPC capture without a P360 server or product archive side effects.
 * Existing-user runAs blocks activate permission-set grants made in test setup.
 *
 * @since 2026-11
 * @group P360 Scratch Contract
 */
@IsTest
private class P360_ScratchRpcClientTest {
    /**
     * Separates permission setup from configuration data before each isolated scenario.
     *
     * @since 2026-11
     */
    @TestSetup
    static void configureReceiver() {
        Id permissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'P360_Scratch_Capture_Access'].Id;
        if (
            [
                SELECT COUNT()
                FROM PermissionSetAssignment
                WHERE AssigneeId = :UserInfo.getUserId() AND PermissionSetId = :permissionSetId
            ] == 0
        ) {
            insert new PermissionSetAssignment(AssigneeId = UserInfo.getUserId(), PermissionSetId = permissionSetId);
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new P360ScratchSetting__c(
                SetupOwnerId = UserInfo.getOrganizationId(),
                Enabled__c = true,
                Scenario__c = 'Success',
                MaxFileBytes__c = 32
            );
        }
    }

    /**
     * Stores inspectable file bytes and returns the same simulated identity on repeated requests.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldCaptureSyntheticDocumentWithoutMakingCallouts() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        insert new PermissionSetAssignment(
            AssigneeId = minimumAccessUser.Id,
            PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'P360_Scratch_Capture_Access']
            .Id
        );
        System.runAs(minimumAccessUser) {
            P360_RpcRequest request = documentRequest('scratch-p360-document-1', 'synthetic attachment');
            P360_IRpcClient receiver = new P360_ScratchRpcClient();

            System.Test.startTest();
            P360_RpcResponse first = receiver.send(request);
            P360_RpcResponse repeated = receiver.send(request);
            System.Assert.areEqual(0, Limits.getCallouts(), 'Capture must never send an HTTP request.');
            System.Test.stopTest();

            List<P360ScratchCapture__c> receipts = [
                SELECT RequestBody__c, ResponseBody__c, Attempts__c, Outcome__c
                FROM P360ScratchCapture__c
                WITH USER_MODE
            ];
            System.Assert.areEqual(1, receipts.size(), 'Identical retries must not create another simulated document.');
            System.Assert.areEqual(request.body, receipts[0].RequestBody__c);
            System.Assert.areEqual(2, receipts[0].Attempts__c);
            System.Assert.areEqual('Accepted', receipts[0].Outcome__c);
            System.Assert.areEqual(200, first.statusCode);
            System.Assert.areEqual('scratch-only', first.headers.get('X-P360-Simulation'));
            System.Assert.areEqual(first.body, repeated.body);
            System.Assert.areEqual(first.body, receipts[0].ResponseBody__c);
            Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(first.body);
            System.Assert.areEqual(true, response.get('Successful'));
            System.Assert.isNotNull(response.get('Recno'));
        }
        System.Assert.areEqual(0, [SELECT COUNT() FROM P360_Archive_Job__c], 'Capture is not product archiving.');
    }

    /**
     * Shows a reviewer what was sent and returned without reading raw JSON or Base64.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldExposeReadableSummaryOfCapturedDocument() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        insert new PermissionSetAssignment(
            AssigneeId = minimumAccessUser.Id,
            PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'P360_Scratch_Capture_Access']
            .Id
        );
        String sourceRecordId = minimumAccessUser.Id;
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            new P360_ScratchRpcClient()
                .send(documentRequest('APPLICATION_DOCUMENT:' + sourceRecordId, 'synthetic attachment'));
            System.Test.stopTest();

            P360ScratchCapture__c receipt = [
                SELECT
                    Name,
                    Title__c,
                    ExternalSystem__c,
                    ExternalId__c,
                    SourceRecordId__c,
                    P360Number__c,
                    ParentCaseNumber__c,
                    FileCount__c,
                    FileDetails__c
                FROM P360ScratchCapture__c
                WITH USER_MODE
            ];
            System.Assert.areEqual('Synthetic scratch document', receipt.Title__c);
            System.Assert.areEqual('Scratch P360', receipt.ExternalSystem__c);
            System.Assert.areEqual('APPLICATION_DOCUMENT:' + sourceRecordId, receipt.ExternalId__c);
            System.Assert.areEqual(sourceRecordId, receipt.SourceRecordId__c);
            System.Assert.areEqual(receipt.Name, receipt.P360Number__c, 'The simulated document number is shown.');
            System.Assert.areEqual('SCRATCH-CASE-1', receipt.ParentCaseNumber__c);
            System.Assert.areEqual(1, receipt.FileCount__c);
            System.Assert.isTrue(
                receipt.FileDetails__c.contains('Synthetic attachment (txt, 20 bytes)'),
                receipt.FileDetails__c
            );
            System.Assert.isTrue(
                receipt.FileDetails__c.contains('synthetic attachment'),
                'Text files are decoded for inspection.'
            );
        }
    }

    /**
     * Lets a person in the browser see every value sent to P360, open the files and move between case and document.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldShowEverythingSentToP360ForHumanReview() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        insert new PermissionSetAssignment(
            AssigneeId = minimumAccessUser.Id,
            PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'P360_Scratch_Capture_Access']
            .Id
        );
        String sourceRecordId = minimumAccessUser.Id;
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            P360_ScratchRpcClient receiver = new P360_ScratchRpcClient();
            Map<String, Object> created = (Map<String, Object>) JSON.deserializeUntyped(
                receiver.send(caseRequest('ACCESS_REQUEST:' + sourceRecordId)).body
            );
            String caseNumber = (String) created.get('CaseNumber');
            receiver.send(
                documentRequest('APPLICATION_DOCUMENT:' + sourceRecordId, 'synthetic attachment', caseNumber)
            );
            System.Test.stopTest();

            P360ScratchCapture__c caseCapture = [
                SELECT Id, RequestFields__c
                FROM P360ScratchCapture__c
                WHERE Operation__c = 'CaseService/CreateCase'
                WITH USER_MODE
            ];
            P360ScratchCapture__c documentCapture = [
                SELECT Id, RequestFields__c, ParentCapture__c, SourceRecord__c
                FROM P360ScratchCapture__c
                WHERE Operation__c = 'DocumentService/CreateDocument'
                WITH USER_MODE
            ];
            System.Assert.isTrue(
                caseCapture.RequestFields__c.contains('ArchiveCodes[1].ArchiveCode: 359'),
                caseCapture.RequestFields__c
            );
            System.Assert.isTrue(caseCapture.RequestFields__c.contains('AccessCode: U'), caseCapture.RequestFields__c);
            System.Assert.isTrue(
                documentCapture.RequestFields__c.contains('Category: Synthetic'),
                documentCapture.RequestFields__c
            );
            System.Assert.isTrue(
                documentCapture.RequestFields__c.contains('Files[1].Title: Synthetic attachment'),
                documentCapture.RequestFields__c
            );
            System.Assert.isFalse(
                documentCapture.RequestFields__c.contains(
                    EncodingUtil.base64Encode(Blob.valueOf('synthetic attachment'))
                ),
                'Base64 file content is replaced by an openable file.'
            );
            System.Assert.areEqual(caseCapture.Id, documentCapture.ParentCapture__c, 'The document links to its case.');
            System.Assert.isTrue(
                documentCapture.SourceRecord__c.contains('Synthetic scratch document'),
                'The source link shows the title, not only an Id.'
            );
            List<ContentDocumentLink> files = [
                SELECT ContentDocument.Title
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :documentCapture.Id
            ];
            System.Assert.areEqual(1, files.size(), 'Each sent file can be opened from the receipt.');
            System.Assert.areEqual('Synthetic attachment', files[0].ContentDocument.Title);
        }
    }

    /**
     * Gives an earlier synthetic receipt a readable summary and one openable file without duplicating it.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldBackfillReadableSummaryOfEarlierCapture() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        insert new PermissionSetAssignment(
            AssigneeId = minimumAccessUser.Id,
            PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'P360_Scratch_Capture_Access']
            .Id
        );
        String identity = 'APPLICATION_DOCUMENT:' + minimumAccessUser.Id;
        P360_RpcRequest request = documentRequest(identity, 'synthetic attachment');
        System.runAs(minimumAccessUser) {
            P360ScratchCapture__c earlier = new P360ScratchCapture__c(
                RequestKey__c = EncodingUtil.convertToHex(
                    Crypto.generateDigest(
                        'SHA-256',
                        Blob.valueOf('DocumentService/CreateDocument\nScratch P360\n' + identity)
                    )
                ),
                Operation__c = 'DocumentService/CreateDocument',
                RequestBody__c = request.body,
                PayloadHash__c = EncodingUtil.convertToHex(
                    Crypto.generateDigest('SHA-256', Blob.valueOf(request.body))
                ),
                Outcome__c = 'Accepted',
                Attempts__c = 1
            );
            insert as user earlier;
            earlier = [SELECT Id, Name FROM P360ScratchCapture__c WHERE Id = :earlier.Id WITH USER_MODE];
            earlier.ResponseBody__c = JSON.serialize(
                new Map<String, Object>{ 'Successful' => true, 'DocumentNumber' => earlier.Name }
            );
            update as user earlier;

            System.Test.startTest();
            Integer described = P360_ScratchRpcClient.describeExisting();
            Integer repeated = P360_ScratchRpcClient.describeExisting();
            System.Assert.areEqual(0, Limits.getCallouts(), 'Backfill must never send an HTTP request.');
            System.Test.stopTest();

            P360ScratchCapture__c receipt = [
                SELECT
                    Title__c,
                    ExternalSystem__c,
                    SourceRecordId__c,
                    P360Number__c,
                    ParentCaseNumber__c,
                    FileCount__c,
                    FileDetails__c
                FROM P360ScratchCapture__c
                WHERE Id = :earlier.Id
                WITH USER_MODE
            ];
            System.Assert.areEqual(1, described, 'The earlier receipt receives a summary.');
            System.Assert.areEqual(0, repeated, 'Repeated backfill does not process the same receipt.');
            System.Assert.areEqual('Synthetic scratch document', receipt.Title__c);
            System.Assert.areEqual('Scratch P360', receipt.ExternalSystem__c);
            System.Assert.areEqual(String.valueOf(minimumAccessUser.Id), receipt.SourceRecordId__c);
            System.Assert.areEqual(earlier.Name, receipt.P360Number__c);
            System.Assert.areEqual('SCRATCH-CASE-1', receipt.ParentCaseNumber__c);
            System.Assert.areEqual(1, receipt.FileCount__c);
            System.Assert.isTrue(receipt.FileDetails__c.contains('synthetic attachment'), receipt.FileDetails__c);

            List<ContentDocumentLink> links = [
                SELECT ContentDocumentId, ContentDocument.Title
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :earlier.Id
                WITH USER_MODE
            ];
            System.Assert.areEqual(1, links.size(), 'Repeated backfill must not duplicate the file.');
            System.Assert.areEqual('Synthetic attachment', links[0].ContentDocument.Title);
            ContentVersion file = [
                SELECT VersionData
                FROM ContentVersion
                WHERE ContentDocumentId = :links[0].ContentDocumentId AND IsLatest = TRUE
                WITH USER_MODE
                LIMIT 1
            ];
            System.Assert.areEqual('synthetic attachment', file.VersionData.toString());
        }
    }

    @IsTest
    static void shouldRecognizeMultipleFilesWithTheSameNameOnRepeatedBackfill() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            P360_RpcRequest request = documentRequest('multiple-files', 'first synthetic file');
            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(request.body);
            Map<String, Object> parameter = (Map<String, Object>) body.get('parameter');
            List<Object> files = (List<Object>) parameter.get('Files');
            files.add(
                new Map<String, Object>{
                    'Title' => 'Synthetic attachment',
                    'Format' => 'txt',
                    'Base64Data' => EncodingUtil.base64Encode(Blob.valueOf('second synthetic file'))
                }
            );
            request.body = JSON.serialize(body);
            new P360_ScratchRpcClient().send(request);
            P360ScratchCapture__c receipt = [
                SELECT Id, FileCount__c
                FROM P360ScratchCapture__c
                WITH USER_MODE
            ];

            System.Test.startTest();
            Integer count = P360_ScratchRpcClient.describeExisting();
            System.Test.stopTest();

            System.Assert.areEqual(0, count, 'An already summarized receipt must not be changed.');
            System.Assert.areEqual(2, receipt.FileCount__c);
            System.Assert.areEqual(
                2,
                [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :receipt.Id WITH USER_MODE],
                'The existing files must not be duplicated.'
            );
        }
    }

    /**
     * Refuses to link a document when earlier case receipts claim the same simulated case number.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldStopBackfillWhenEarlierCasesHaveTheSameNumber() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        insert new PermissionSetAssignment(
            AssigneeId = minimumAccessUser.Id,
            PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'P360_Scratch_Capture_Access']
            .Id
        );
        System.runAs(minimumAccessUser) {
            P360ScratchCapture__c firstCase = earlierCapture(caseRequest('earlier-case-1'), 'SCRATCH-SHARED');
            P360ScratchCapture__c secondCase = earlierCapture(caseRequest('earlier-case-2'), 'SCRATCH-SHARED');
            P360ScratchCapture__c document = earlierCapture(
                documentRequest('earlier-document', 'synthetic attachment', 'SCRATCH-SHARED'),
                'SCRATCH-DOCUMENT'
            );
            List<P360ScratchCapture__c> receipts = new List<P360ScratchCapture__c>{ firstCase, secondCase, document };
            insert as user receipts;
            Set<Id> receiptIds = new Set<Id>{ firstCase.Id, secondCase.Id, document.Id };

            System.Test.startTest();
            try {
                P360_ScratchRpcClient.describeExisting();
                System.Assert.fail('Ambiguous case numbers must stop the entire backfill.');
            } catch (P360_ContractException expected) {
                System.Assert.isTrue(expected.getMessage().contains('same simulated number'), expected.getMessage());
            }
            System.Test.stopTest();

            for (P360ScratchCapture__c receipt : [
                SELECT RequestFields__c, P360Number__c, ParentCapture__c
                FROM P360ScratchCapture__c
                WHERE Id IN :receiptIds
                WITH USER_MODE
            ]) {
                System.Assert.isNull(receipt.RequestFields__c, 'No receipt may receive a partial summary.');
                System.Assert.isNull(receipt.P360Number__c);
                System.Assert.isNull(receipt.ParentCapture__c);
            }
            System.Assert.areEqual(
                0,
                [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :document.Id],
                'No file may be created when the backfill is refused.'
            );
        }
    }

    @IsTest
    static void shouldLinkAnEarlierDocumentToAnEarlierCaseInTheSameBackfill() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            P360ScratchCapture__c caseReceipt = earlierCapture(caseRequest('earlier-case'), 'SCRATCH-CASE');
            P360ScratchCapture__c document = earlierCapture(
                documentRequest('earlier-document', 'synthetic attachment', 'SCRATCH-CASE'),
                'SCRATCH-DOCUMENT'
            );
            List<P360ScratchCapture__c> receipts = new List<P360ScratchCapture__c>{ caseReceipt, document };
            insert as user receipts;

            System.Test.startTest();
            Integer count = P360_ScratchRpcClient.describeExisting();
            System.Test.stopTest();

            document = [
                SELECT ParentCapture__c, ParentCaseNumber__c
                FROM P360ScratchCapture__c
                WHERE Id = :document.Id
                WITH USER_MODE
            ];
            System.Assert.areEqual(2, count);
            System.Assert.areEqual('SCRATCH-CASE', document.ParentCaseNumber__c);
            System.Assert.areEqual(caseReceipt.Id, document.ParentCapture__c);
        }
    }

    @IsTest
    static void shouldStopBackfillWhenASummarizedReceiptHasAnUnreadableRequest() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            new P360_ScratchRpcClient().send(caseRequest('already-summarized'));
            P360ScratchCapture__c unreadable = [
                SELECT Name, RequestBody__c
                FROM P360ScratchCapture__c
                WITH USER_MODE
            ];
            unreadable.RequestBody__c = 'not-json';
            update as user unreadable;
            P360ScratchCapture__c pending = earlierCapture(caseRequest('pending-case'), 'SCRATCH-PENDING');
            insert as user pending;

            System.Test.startTest();
            try {
                P360_ScratchRpcClient.describeExisting();
                System.Assert.fail('An unreadable receipt must stop the entire backfill.');
            } catch (P360_ContractException expected) {
                System.Assert.isTrue(expected.getMessage().contains(unreadable.Name), expected.getMessage());
                System.Assert.isFalse(expected.getMessage().contains('not-json'));
            }
            System.Test.stopTest();

            pending = [SELECT RequestFields__c FROM P360ScratchCapture__c WHERE Id = :pending.Id WITH USER_MODE];
            System.Assert.isNull(pending.RequestFields__c, 'No other receipt may be changed.');
        }
    }

    @IsTest
    static void shouldStopBackfillWhenASummarizedDocumentIsMissingFileDetails() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            new P360_ScratchRpcClient().send(documentRequest('already-summarized', 'synthetic attachment'));
            P360ScratchCapture__c partial = [
                SELECT Name, FileDetails__c
                FROM P360ScratchCapture__c
                WITH USER_MODE
            ];
            partial.FileDetails__c = null;
            update as user partial;
            P360ScratchCapture__c pending = earlierCapture(caseRequest('pending-case'), 'SCRATCH-PENDING');
            insert as user pending;

            System.Test.startTest();
            try {
                P360_ScratchRpcClient.describeExisting();
                System.Assert.fail('A partially summarized receipt must stop the entire backfill.');
            } catch (P360_ContractException expected) {
                System.Assert.isTrue(expected.getMessage().contains(partial.Name), expected.getMessage());
            }
            System.Test.stopTest();

            pending = [SELECT RequestFields__c FROM P360ScratchCapture__c WHERE Id = :pending.Id WITH USER_MODE];
            System.Assert.isNull(pending.RequestFields__c, 'No other receipt may be changed.');
        }
    }

    @IsTest
    static void shouldStopBackfillWhenAnExistingFileHasDifferentContent() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            new P360_ScratchRpcClient().send(documentRequest('already-summarized', 'synthetic attachment'));
            P360ScratchCapture__c changed = [
                SELECT Name
                FROM P360ScratchCapture__c
                WITH USER_MODE
            ];
            ContentDocumentLink link = [
                SELECT ContentDocumentId
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :changed.Id
                WITH USER_MODE
                LIMIT 1
            ];
            ContentVersion changedFile = new ContentVersion(
                ContentDocumentId = link.ContentDocumentId,
                Title = 'Synthetic attachment',
                PathOnClient = 'Synthetic attachment.txt',
                VersionData = Blob.valueOf('different synthetic content')
            );
            insert as user changedFile;
            P360ScratchCapture__c pending = earlierCapture(caseRequest('pending-case'), 'SCRATCH-PENDING');
            insert as user pending;

            System.Test.startTest();
            try {
                P360_ScratchRpcClient.describeExisting();
                System.Assert.fail('A changed file must stop the entire backfill.');
            } catch (P360_ContractException expected) {
                System.Assert.isTrue(expected.getMessage().contains(changed.Name), expected.getMessage());
                System.Assert.isFalse(expected.getMessage().contains('different synthetic content'));
            }
            System.Test.stopTest();

            pending = [SELECT RequestFields__c FROM P360ScratchCapture__c WHERE Id = :pending.Id WITH USER_MODE];
            System.Assert.isNull(pending.RequestFields__c, 'No other receipt may be changed.');
        }
    }

    @IsTest
    static void shouldStopBackfillWhenASummarizedDocumentHasTheWrongParentCase() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            P360_ScratchRpcClient receiver = new P360_ScratchRpcClient();
            Map<String, Object> firstCase = (Map<String, Object>) JSON.deserializeUntyped(
                receiver.send(caseRequest('first-case')).body
            );
            Map<String, Object> secondCase = (Map<String, Object>) JSON.deserializeUntyped(
                receiver.send(caseRequest('second-case')).body
            );
            receiver.send(
                documentRequest('already-summarized', 'synthetic attachment', (String) firstCase.get('CaseNumber'))
            );
            String wrongCaseNumber = (String) secondCase.get('CaseNumber');
            P360ScratchCapture__c wrongCase = [
                SELECT Id
                FROM P360ScratchCapture__c
                WHERE P360Number__c = :wrongCaseNumber
                WITH USER_MODE
            ];
            P360ScratchCapture__c document = [
                SELECT Name, ParentCapture__c
                FROM P360ScratchCapture__c
                WHERE Operation__c = 'DocumentService/CreateDocument'
                WITH USER_MODE
            ];
            document.ParentCapture__c = wrongCase.Id;
            update as user document;
            P360ScratchCapture__c pending = earlierCapture(caseRequest('pending-case'), 'SCRATCH-PENDING');
            insert as user pending;

            System.Test.startTest();
            try {
                P360_ScratchRpcClient.describeExisting();
                System.Assert.fail('A wrong parent case must stop the entire backfill.');
            } catch (P360_ContractException expected) {
                System.Assert.isTrue(expected.getMessage().contains(document.Name), expected.getMessage());
            }
            System.Test.stopTest();

            pending = [SELECT RequestFields__c FROM P360ScratchCapture__c WHERE Id = :pending.Id WITH USER_MODE];
            document = [SELECT ParentCapture__c FROM P360ScratchCapture__c WHERE Id = :document.Id WITH USER_MODE];
            System.Assert.isNull(pending.RequestFields__c, 'No other receipt may be changed.');
            System.Assert.areEqual(wrongCase.Id, document.ParentCapture__c, 'The conflict must not be changed.');
        }
    }

    @IsTest
    static void shouldRollbackAllSummariesWhenAFileCannotBeSaved() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            P360ScratchCapture__c caseReceipt = earlierCapture(caseRequest('earlier-case'), 'SCRATCH-CASE');
            P360_RpcRequest documentRequestWithLongFileName = documentRequest(
                'earlier-document',
                'synthetic attachment',
                'SCRATCH-CASE'
            );
            documentRequestWithLongFileName.body = documentRequestWithLongFileName.body.replace(
                'Synthetic attachment',
                'x'.repeat(256)
            );
            P360ScratchCapture__c document = earlierCapture(documentRequestWithLongFileName, 'SCRATCH-DOCUMENT');
            List<P360ScratchCapture__c> receipts = new List<P360ScratchCapture__c>{ caseReceipt, document };
            insert as user receipts;
            Set<Id> receiptIds = new Set<Id>{ caseReceipt.Id, document.Id };
            document = [SELECT Name FROM P360ScratchCapture__c WHERE Id = :document.Id WITH USER_MODE];

            String failure;
            System.Test.startTest();
            try {
                P360_ScratchRpcClient.describeExisting();
                System.Assert.fail('An invalid file must stop the entire backfill.');
            } catch (P360_ContractException expected) {
                failure = expected.getMessage();
            }
            System.Test.stopTest();

            for (P360ScratchCapture__c receipt : [
                SELECT RequestFields__c, P360Number__c, ParentCapture__c
                FROM P360ScratchCapture__c
                WHERE Id IN :receiptIds
                WITH USER_MODE
            ]) {
                System.Assert.isNull(receipt.RequestFields__c, 'All summaries must be rolled back.');
                System.Assert.isNull(receipt.P360Number__c);
                System.Assert.isNull(receipt.ParentCapture__c);
            }
            System.Assert.areEqual(0, [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :document.Id]);
            System.Assert.isTrue(failure.contains(document.Name), failure);
            System.Assert.isFalse(failure.contains('x'.repeat(256)), 'The failure must not expose file content.');
        }
    }

    @IsTest
    static void shouldRejectAnEarlierReceiptWithAChangedPayloadHash() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            P360ScratchCapture__c invalid = earlierCapture(caseRequest('bad-hash'), 'SCRATCH-BAD');
            invalid.PayloadHash__c = '0'.repeat(64);
            assertBackfillRejectsWithoutChanges(invalid, 'integrity');
        }
    }

    @IsTest
    static void shouldRejectAnEarlierReceiptWithoutTheSyntheticMarker() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            P360_RpcRequest request = caseRequest('other-system');
            request.body = request.body.replace('Scratch P360', 'Other System');
            assertBackfillRejectsWithoutChanges(earlierCapture(request, 'SCRATCH-BAD'), 'synthetic identity');
        }
    }

    @IsTest
    static void shouldRejectAnEarlierReceiptWithAnUnreadableResponse() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            P360ScratchCapture__c invalid = earlierCapture(caseRequest('bad-response'), 'SCRATCH-BAD');
            invalid.ResponseBody__c = '{';
            assertBackfillRejectsWithoutChanges(invalid, 'valid JSON');
        }
    }

    @IsTest
    static void shouldRejectAnEarlierReceiptWithAnExistingFile() {
        User captureUser = userWithCapturePermission();
        System.runAs(captureUser) {
            P360ScratchCapture__c invalid = earlierCapture(
                documentRequest('existing-file', 'synthetic attachment'),
                'SCRATCH-DOCUMENT'
            );
            insert as user invalid;
            ContentVersion existingFile = new ContentVersion(
                Title = 'Existing synthetic file',
                PathOnClient = 'existing.txt',
                VersionData = Blob.valueOf('synthetic'),
                FirstPublishLocationId = invalid.Id
            );
            insert as user existingFile;
            invalid = [SELECT Id, Name FROM P360ScratchCapture__c WHERE Id = :invalid.Id WITH USER_MODE];
            P360ScratchCapture__c pending = earlierCapture(caseRequest('pending-case'), 'SCRATCH-PENDING');
            insert as user pending;

            System.Test.startTest();
            try {
                P360_ScratchRpcClient.describeExisting();
                System.Assert.fail('An existing file without a summary must stop the entire backfill.');
            } catch (P360_ContractException expected) {
                System.Assert.isTrue(expected.getMessage().contains(invalid.Name), expected.getMessage());
            }
            System.Test.stopTest();

            pending = [SELECT RequestFields__c FROM P360ScratchCapture__c WHERE Id = :pending.Id WITH USER_MODE];
            System.Assert.isNull(pending.RequestFields__c);
            System.Assert.areEqual(1, [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :invalid.Id]);
        }
    }

    @IsTest
    static void shouldRefuseBackfillWhenTheReceiverIsDisabled() {
        User captureUser = userWithCapturePermission();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            P360ScratchSetting__c setting = P360ScratchSetting__c.getOrgDefaults();
            setting.Enabled__c = false;
            update setting;
        }

        System.runAs(captureUser) {
            P360ScratchCapture__c pending = earlierCapture(caseRequest('pending-case'), 'SCRATCH-PENDING');
            insert as user pending;

            System.Test.startTest();
            try {
                P360_ScratchRpcClient.describeExisting();
                System.Assert.fail('Backfill must require an enabled scratch receiver.');
            } catch (P360_ContractException expected) {
                System.Assert.areEqual('Synthetic capture must be explicitly enabled.', expected.getMessage());
            }
            System.Test.stopTest();

            pending = [SELECT RequestFields__c FROM P360ScratchCapture__c WHERE Id = :pending.Id WITH USER_MODE];
            System.Assert.isNull(pending.RequestFields__c);
        }
    }

    @IsTest
    static void shouldDenyBackfillWithoutCapturePermissions() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        P360ScratchCapture__c pending = earlierCapture(caseRequest('pending-case'), 'SCRATCH-PENDING');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as user pending;
        }
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            try {
                P360_ScratchRpcClient.describeExisting();
                System.Assert.fail('Backfill must respect the caller object permissions.');
            } catch (System.QueryException expected) {
                System.Assert.isNotNull(expected.getMessage());
            } catch (System.SecurityException expected) {
                System.Assert.isNotNull(expected.getMessage());
            }
            System.Test.stopTest();
        }

        pending = [SELECT RequestFields__c FROM P360ScratchCapture__c WHERE Id = :pending.Id WITH USER_MODE];
        System.Assert.isNull(pending.RequestFields__c);
    }

    /**
     * Preserves an accepted but unacknowledged document for explicit recovery by external identity.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldResolveUnknownOutcomeByLookupWithoutRecreatingDocument() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            configureScenario('UnknownOutcome');
            P360_RpcRequest request = documentRequest('scratch-p360-unknown', 'synthetic');
            P360_IRpcClient receiver = new P360_ScratchRpcClient();

            System.Test.startTest();
            try {
                receiver.send(request);
                System.Assert.fail('The response must be lost after simulated acceptance.');
            } catch (P360_TimeoutException expected) {
                System.Assert.isFalse(expected.isRetryable, 'An unknown create outcome is not safe to retry blindly.');
            }
            try {
                receiver.send(request);
                System.Assert.fail('A repeated create must require explicit reconciliation.');
            } catch (P360_ContractException expected) {
                System.Assert.areEqual('Lookup is required before repeating an unknown create.', expected.getMessage());
            }
            request.operationName = 'GetDocuments';
            P360_RpcResponse lookup = receiver.send(request);
            System.Test.stopTest();

            P360ScratchCapture__c receipt = [
                SELECT ResponseBody__c, Outcome__c, Attempts__c
                FROM P360ScratchCapture__c
            ];
            Map<String, Object> recovered = (Map<String, Object>) JSON.deserializeUntyped(lookup.body);
            List<Object> documents = (List<Object>) recovered.get('Documents');
            System.Assert.areEqual(1, documents.size());
            Map<String, Object> original = (Map<String, Object>) JSON.deserializeUntyped(receipt.ResponseBody__c);
            System.Assert.areEqual(original.get('Recno'), ((Map<String, Object>) documents[0]).get('Recno'));
            System.Assert.areEqual(
                'UnknownOutcome',
                receipt.Outcome__c,
                'Lookup does not silently mark work reconciled.'
            );
            System.Assert.areEqual(1, receipt.Attempts__c);
            System.Assert.areEqual(1, [SELECT COUNT() FROM P360ScratchCapture__c]);
        }
    }

    /**
     * Allows a definitely unaccepted transient request to succeed after a configuration change.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldRetryOnlyDefinitelyUnacceptedRequests() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            configureScenario('RetryableFailure');
            P360_RpcRequest request = documentRequest('scratch-p360-retry', 'synthetic');
            P360_IRpcClient receiver = new P360_ScratchRpcClient();

            System.Test.startTest();
            try {
                receiver.send(request);
                System.Assert.fail('A configured transient rejection must be visible to the caller.');
            } catch (P360_RetryableException expected) {
                System.Assert.isTrue(expected.isRetryable);
            }
            P360ScratchCapture__c rejected = [SELECT Outcome__c, ResponseBody__c FROM P360ScratchCapture__c];
            System.Assert.areEqual('RetryableFailure', rejected.Outcome__c);
            System.Assert.isNull(rejected.ResponseBody__c, 'A failed request has no simulated archive identity.');
            configureScenario('Success');
            P360_RpcResponse accepted = receiver.send(request);
            System.Test.stopTest();

            P360ScratchCapture__c receipt = [SELECT Id, Outcome__c, Attempts__c FROM P360ScratchCapture__c];
            System.Assert.areEqual(rejected.Id, receipt.Id);
            System.Assert.areEqual(2, receipt.Attempts__c);
            System.Assert.areEqual('Accepted', receipt.Outcome__c);
            System.Assert.areEqual(
                true,
                ((Map<String, Object>) JSON.deserializeUntyped(accepted.body)).get('Successful')
            );
        }
    }

    /**
     * Returns an explicit unsuccessful SIF-shaped result for a permanent synthetic rejection.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldKeepPermanentRejectionDistinctFromAcceptance() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            configureScenario('PermanentFailure');
            System.Test.startTest();
            P360_RpcResponse result = new P360_ScratchRpcClient()
                .send(documentRequest('scratch-p360-permanent', 'synthetic'));
            System.Test.stopTest();
            Map<String, Object> rejected = (Map<String, Object>) JSON.deserializeUntyped(result.body);
            System.Assert.areEqual(false, rejected.get('Successful'));
            System.Assert.isNotNull(rejected.get('ErrorMessage'));
            System.Assert.isFalse(
                rejected.containsKey('Recno'),
                'A rejected request must not receive an archive identity.'
            );
            System.Assert.areEqual('Rejected', [SELECT Outcome__c FROM P360ScratchCapture__c].Outcome__c);
        }
    }

    /**
     * Rejects changed content instead of overwriting an earlier receipt with the same external identity.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldRejectChangedContentForAnExistingIdentity() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            P360_IRpcClient receiver = new P360_ScratchRpcClient();
            P360_RpcRequest original = documentRequest('scratch-p360-immutable', 'original synthetic bytes');
            System.Test.startTest();
            receiver.send(original);
            assertRejected(
                documentRequest('scratch-p360-immutable', 'changed synthetic bytes'),
                'An external identity cannot be reused with a changed payload.'
            );
            System.Test.stopTest();
            System.Assert.areEqual(original.body, [SELECT RequestBody__c FROM P360ScratchCapture__c].RequestBody__c);
        }
    }

    /**
     * Enforces the configured decoded-byte boundary and rejects malformed encoded content without persisting it.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldEnforceExactFileLimitAndRejectMalformedBase64() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            System.Test.startTest();
            new P360_ScratchRpcClient().send(documentRequest('scratch-p360-at-limit', 'x'.repeat(32)));
            assertRejected(
                documentRequest('scratch-p360-over-limit', 'x'.repeat(33)),
                'Synthetic file exceeds the configured byte limit or is empty.'
            );
            P360_RpcRequest malformed = documentRequest('scratch-p360-invalid-base64', 'synthetic');
            malformed.body = malformed.body.replace(EncodingUtil.base64Encode(Blob.valueOf('synthetic')), '%%%');
            assertRejected(malformed, 'Synthetic file data must be valid base64.');
            System.Test.stopTest();
            System.Assert.areEqual(1, [SELECT COUNT() FROM P360ScratchCapture__c]);
        }
    }

    /**
     * Fails closed for disabled capture, invalid configuration and credential-bearing requests.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldRejectUnsafeConfigurationAndHeaders() {
        P360ScratchSetting__c setting = P360ScratchSetting__c.getOrgDefaults();
        setting.Enabled__c = false;
        update setting;
        P360_RpcRequest request = documentRequest('scratch-p360-guard', 'synthetic');
        System.Test.startTest();
        assertRejected(request, 'Synthetic capture must be explicitly enabled.');
        setting.Enabled__c = true;
        setting.Scenario__c = 'typo';
        update setting;
        assertRejected(request, 'Unsupported scratch scenario.');
        setting.Scenario__c = 'Success';
        setting.MaxFileBytes__c = 32769;
        update setting;
        assertRejected(request, 'Maximum synthetic file bytes must be between 1 and 32768.');
        setting.MaxFileBytes__c = 32;
        update setting;
        request.headers = new Map<String, String>{ 'Authorization' => 'synthetic-not-a-credential' };
        assertRejected(request, 'Capture requests must not contain transport headers or credentials.');
        System.Test.stopTest();
        System.Assert.areEqual(0, [SELECT COUNT() FROM P360ScratchCapture__c]);
    }

    /**
     * Refuses capture for a minimum-access user who has not received the scratch-only permission set.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldDenyUsersWithoutCapturePermissions() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            try {
                new P360_ScratchRpcClient().send(documentRequest('scratch-p360-denied', 'synthetic'));
                System.Assert.fail('Capture must respect the caller object permissions.');
            } catch (System.QueryException expected) {
                System.Assert.isNotNull(expected.getMessage());
            } catch (System.SecurityException expected) {
                System.Assert.isNotNull(expected.getMessage());
            }
            System.Test.stopTest();
        }
        System.Assert.areEqual(0, [SELECT COUNT() FROM P360ScratchCapture__c]);
    }

    private static void configureScenario(String scenario) {
        P360ScratchSetting__c setting = P360ScratchSetting__c.getOrgDefaults();
        setting.Scenario__c = scenario;
        update setting;
    }

    private static void assertRejected(P360_RpcRequest request, String expectedMessage) {
        try {
            new P360_ScratchRpcClient().send(request);
            System.Assert.fail('The request must be explicitly rejected.');
        } catch (P360_ContractException expected) {
            System.Assert.areEqual(expectedMessage, expected.getMessage());
        }
    }

    private static User userWithCapturePermission() {
        User user = P360_TestDataFactory.createMinimumAccessUser();
        insert new PermissionSetAssignment(
            AssigneeId = user.Id,
            PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'P360_Scratch_Capture_Access']
            .Id
        );
        return user;
    }

    private static void assertBackfillRejectsWithoutChanges(P360ScratchCapture__c invalid, String reason) {
        P360ScratchCapture__c pending = earlierCapture(caseRequest('pending-case'), 'SCRATCH-PENDING');
        List<P360ScratchCapture__c> receipts = new List<P360ScratchCapture__c>{ invalid, pending };
        insert as user receipts;
        invalid = [SELECT Id, Name FROM P360ScratchCapture__c WHERE Id = :invalid.Id WITH USER_MODE];

        System.Test.startTest();
        try {
            P360_ScratchRpcClient.describeExisting();
            System.Assert.fail('The invalid receipt must stop the entire backfill.');
        } catch (P360_ContractException expected) {
            System.Assert.isTrue(expected.getMessage().contains(invalid.Name), expected.getMessage());
            System.Assert.isTrue(expected.getMessage().contains(reason), expected.getMessage());
        }
        System.Test.stopTest();

        pending = [SELECT RequestFields__c FROM P360ScratchCapture__c WHERE Id = :pending.Id WITH USER_MODE];
        System.Assert.isNull(pending.RequestFields__c, 'No other receipt may be changed.');
    }

    private static P360ScratchCapture__c earlierCapture(P360_RpcRequest request, String returnedNumber) {
        Map<String, Object> parameter = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(
                request.body
            ))
            .get('parameter');
        Map<String, Object> externalId = (Map<String, Object>) parameter.get('ExternalId');
        String operation = request.serviceName + '/' + request.operationName;
        String identity = (String) externalId.get('Type') + '\n' + (String) externalId.get('Id');
        String responseField = request.operationName == 'CreateCase' ? 'CaseNumber' : 'DocumentNumber';
        return new P360ScratchCapture__c(
            RequestKey__c = EncodingUtil.convertToHex(
                Crypto.generateDigest('SHA-256', Blob.valueOf(operation + '\n' + identity))
            ),
            Operation__c = operation,
            RequestBody__c = request.body,
            ResponseBody__c = JSON.serialize(
                new Map<String, Object>{ 'Successful' => true, responseField => returnedNumber }
            ),
            PayloadHash__c = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(request.body))),
            Outcome__c = 'Accepted',
            Attempts__c = 1
        );
    }

    private static P360_RpcRequest caseRequest(String externalId) {
        P360_RpcRequest request = new P360_RpcRequest();
        request.serviceName = 'CaseService';
        request.operationName = 'CreateCase';
        request.body = JSON.serialize(
            new Map<String, Object>{
                'parameter' => new Map<String, Object>{
                    'Title' => 'Synthetic scratch case',
                    'ExternalId' => new Map<String, Object>{ 'Id' => externalId, 'Type' => 'Scratch P360' },
                    'AccessCode' => 'U',
                    'ArchiveCodes' => new List<Object>{
                        new Map<String, Object>{ 'ArchiveCode' => '359', 'ArchiveType' => 'Arkivnøkkel' }
                    }
                }
            }
        );
        return request;
    }

    private static P360_RpcRequest documentRequest(String externalId, String content) {
        return documentRequest(externalId, content, 'SCRATCH-CASE-1');
    }

    private static P360_RpcRequest documentRequest(String externalId, String content, String caseNumber) {
        P360_RpcRequest request = new P360_RpcRequest();
        request.serviceName = 'DocumentService';
        request.operationName = 'CreateDocument';
        request.body = JSON.serialize(
            new Map<String, Object>{
                'parameter' => new Map<String, Object>{
                    'Title' => 'Synthetic scratch document',
                    'ExternalId' => new Map<String, Object>{ 'Id' => externalId, 'Type' => 'Scratch P360' },
                    'ADUserContext' => 'scratch-p360-user',
                    'CaseNumber' => caseNumber,
                    'Category' => 'Synthetic',
                    'Status' => 'Synthetic',
                    'Files' => new List<Object>{
                        new Map<String, Object>{
                            'Title' => 'Synthetic attachment',
                            'Format' => 'txt',
                            'Base64Data' => EncodingUtil.base64Encode(Blob.valueOf(content))
                        }
                    }
                }
            }
        );
        return request;
    }
}
