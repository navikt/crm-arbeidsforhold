/**
 * Verifies request validation and the SIF CreateCase/CreateDocument sequence at the P360 archive adapter boundary.
 *
 * @author Kenneth Sørensen
 * @since 2026-09
 * @group P360 Adapter
 */
@IsTest
private class P360_ArchiveAdapterTest {
    /**
     * Verifies that a null archive request is rejected before the RPC client is used.
     *
     * @since 2026-09
     */
    @IsTest
    static void nullRequestIsRejectedBeforeTransport() {
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_TestRpcClient());
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            try {
                adapter.archive((P360_ArchiveRequestDto) null);
                System.Assert.fail('Expected a contract exception.');
            } catch (P360_ContractException caughtError) {
                System.Assert.areEqual(
                    'Archive request is required.',
                    caughtError.getMessage(),
                    'Expected the null request validation message.'
                );
            }
        }
    }

    /**
     * Verifies that an archive request without an external id is rejected before the RPC client is used.
     *
     * @since 2026-09
     */
    @IsTest
    static void missingExternalIdIsRejectedBeforeTransport() {
        P360_ArchiveRequestDto request = P360_TestDataFactory.archiveRequest().withExternalId(null).build();
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_TestRpcClient());
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            try {
                adapter.archive(request);
                System.Assert.fail('Expected a contract exception.');
            } catch (P360_ContractException caughtError) {
                System.Assert.areEqual(
                    'Archive request external id is required.',
                    caughtError.getMessage(),
                    'Expected the missing external id validation message.'
                );
            }
        }
    }

    /**
     * Verifies that a new archive creates the case first and files the document on the returned case number.
     *
     * @since 2026-11
     */
    @IsTest
    static void archiveCreatesCaseThenDocumentWithSifWireFormat() {
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_CapturingRpcClient());
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            P360_ArchiveResponseDto response = adapter.archive(fullRequest(null));

            System.Assert.areEqual(
                2,
                P360_CapturingRpcClient.requests.size(),
                'Expected CreateCase and CreateDocument.'
            );
            P360_RpcRequest caseCall = P360_CapturingRpcClient.requests[0];
            P360_RpcRequest documentCall = P360_CapturingRpcClient.requests[1];
            System.Assert.areEqual('CaseService', caseCall.serviceName);
            System.Assert.areEqual('CreateCase', caseCall.operationName);
            System.Assert.areEqual('DocumentService', documentCall.serviceName);
            System.Assert.areEqual('CreateDocument', documentCall.operationName);
            System.Assert.isTrue(caseCall.headers.isEmpty(), 'The adapter must leave transport headers to the client.');

            Map<String, Object> caseParameter = P360_CapturingRpcClient.parameter(0);
            System.Assert.areEqual('Case title', caseParameter.get('Title'));
            System.Assert.areEqual(
                new Map<String, Object>{ 'Id' => 'ACCESS_REQUEST:a01', 'Type' => 'Salesforce Aa-registeret' },
                caseParameter.get('ExternalId'),
                'SIF expects ExternalId as an Id/Type object.'
            );
            System.Assert.isFalse(caseParameter.containsKey('ExternalSystem'), 'Type is carried inside ExternalId.');
            System.Assert.isFalse(caseParameter.containsKey('ClosedDate'), 'Null values must be omitted.');
            Map<String, Object> archiveCode = (Map<String, Object>) ((List<Object>) caseParameter.get(
                'ArchiveCodes'
            ))[0];
            System.Assert.areEqual(1, archiveCode.get('Sort'));
            System.Assert.areEqual('Arkivnøkkel', archiveCode.get('ArchiveType'));
            System.Assert.areEqual('359', archiveCode.get('ArchiveCode'));

            Map<String, Object> documentParameter = P360_CapturingRpcClient.parameter(1);
            System.Assert.areEqual('26/00001', documentParameter.get('CaseNumber'), 'Expected the created case.');
            System.Assert.areEqual('2026-11-16', documentParameter.get('DocumentDate'));
            System.Assert.areEqual('Dokument inn', documentParameter.get('Category'));
            Map<String, Object> file = (Map<String, Object>) ((List<Object>) documentParameter.get('Files'))[0];
            System.Assert.areEqual('txt', file.get('Format'));
            System.Assert.areEqual('c3ludGhldGlj', file.get('Base64Data'));

            System.Assert.isTrue(response.success);
            System.Assert.areEqual('26/00001', response.externalCaseId);
            System.Assert.areEqual('26/00001-2', response.externalDocumentId);
        }
    }

    /**
     * Verifies that a known case number files the document without creating another case.
     *
     * @since 2026-11
     */
    @IsTest
    static void existingCaseNumberSkipsCaseCreation() {
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_CapturingRpcClient());

        P360_ArchiveResponseDto response = adapter.archive(fullRequest('25/00042'));

        System.Assert.areEqual(1, P360_CapturingRpcClient.requests.size(), 'Expected only CreateDocument.');
        System.Assert.areEqual('CreateDocument', P360_CapturingRpcClient.requests[0].operationName);
        System.Assert.areEqual('25/00042', P360_CapturingRpcClient.parameter(0).get('CaseNumber'));
        System.Assert.areEqual('25/00042', response.externalCaseId);
    }

    /**
     * Verifies that an explicit SIF rejection stops the flow without exposing response details.
     *
     * @since 2026-11
     */
    @IsTest
    static void rejectedCaseStopsBeforeDocumentCreation() {
        P360_CapturingRpcClient.queuedResponses.add(
            P360_CapturingRpcClient.response(200, '{"Successful":false,"ErrorMessage":"untrusted response detail"}')
        );
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_CapturingRpcClient());

        try {
            adapter.archive(fullRequest(null));
            System.Assert.fail('Expected a contract exception.');
        } catch (P360_ContractException caughtError) {
            System.Assert.areEqual('P360 CreateCase was not successful.', caughtError.getMessage());
            System.Assert.isFalse(caughtError.isRetryable);
        }
        System.Assert.areEqual(1, P360_CapturingRpcClient.requests.size(), 'No document may be filed without a case.');
    }

    /**
     * Verifies that a document left behind by an earlier partial failure is named with a fixed hint for manual
     * review, without copying the untrusted P360 response text.
     *
     * @since 2026-12
     */
    @IsTest
    static void existingDocumentRejectionGivesManualReviewHint() {
        P360_CapturingRpcClient.queuedResponses.add(
            P360_CapturingRpcClient.response(
                200,
                '{"Successful":false,"ErrorMessage":"Unable to create Document due to there already exists one with ExternalId.Id \'secret-detail\'"}'
            )
        );
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_CapturingRpcClient());

        try {
            adapter.archive(fullRequest('25/00042'));
            System.Assert.fail('Expected a contract exception.');
        } catch (P360_ContractException caughtError) {
            System.Assert.areEqual(
                'P360 CreateDocument was not successful: a record with this external id already exists in P360.',
                caughtError.getMessage()
            );
            System.Assert.isFalse(caughtError.isRetryable, 'A duplicate document needs manual review.');
        }
    }

    /**
     * Verifies that a rejected code-table value is named with a fixed hint, without copying the response text.
     *
     * @since 2026-12
     */
    @IsTest
    static void unknownCodeValueRejectionGivesCodeTableHint() {
        P360_CapturingRpcClient.queuedResponses.add(
            P360_CapturingRpcClient.response(
                200,
                '{"Successful":false,"ErrorMessage":"SI.Data.Contracts.LookupException: No values found for lookup \'secret-detail\'"}'
            )
        );
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_CapturingRpcClient());

        try {
            adapter.archive(fullRequest('25/00042'));
            System.Assert.fail('Expected a contract exception.');
        } catch (P360_ContractException caughtError) {
            System.Assert.areEqual(
                'P360 CreateDocument was not successful: a code-table value is not known in P360.',
                caughtError.getMessage()
            );
        }
    }

    /**
     * Verifies that unavailable or throttled responses are retryable.
     *
     * @since 2026-11
     */
    @IsTest
    static void unavailableServiceIsRetryable() {
        P360_CapturingRpcClient.queuedResponses.add(P360_CapturingRpcClient.response(503, ''));
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_CapturingRpcClient());

        try {
            adapter.archive(fullRequest(null));
            System.Assert.fail('Expected a retryable exception.');
        } catch (P360_RetryableException caughtError) {
            System.Assert.isTrue(caughtError.isRetryable);
        }
    }

    /**
     * Verifies that a request without CreateDocument parameters is rejected before transport.
     *
     * @since 2026-11
     */
    @IsTest
    static void requestWithoutDocumentIsRejectedBeforeTransport() {
        P360_ArchiveRequestDto request = P360_TestDataFactory.archiveRequest().build();
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_TestRpcClient());

        try {
            adapter.archive(request);
            System.Assert.fail('Expected a contract exception.');
        } catch (P360_ContractException caughtError) {
            System.Assert.areEqual('Archive request CreateDocument parameters are required.', caughtError.getMessage());
        }
    }

    /**
     * A caseworker P360 does not know must not stop the filing: the case is created again without a responsible
     * person, the document is filed, and the skipped person is reported without the P360 response text.
     *
     * @since 2026-12
     */
    @IsTest
    static void unknownResponsiblePersonIsSkippedSoCaseAndDocumentAreStillFiled() {
        P360_CapturingRpcClient.queuedResponses.add(
            P360_CapturingRpcClient.response(
                200,
                '{"Successful":false,"ErrorMessage":"Problem setting responsible person. No contact found with ExternalId: secret-detail"}'
            )
        );
        P360_ArchiveRequestDto request = fullRequest(null);
        request.createCase.responsiblePersonIdNumber = 'X123456';
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_CapturingRpcClient());

        P360_ArchiveResponseDto response = adapter.archive(request);

        List<String> operations = new List<String>();
        for (P360_RpcRequest call : P360_CapturingRpcClient.requests) {
            operations.add(call.operationName);
        }
        System.Assert.areEqual(new List<String>{ 'CreateCase', 'CreateCase', 'CreateDocument' }, operations);
        System.Assert.areEqual('X123456', P360_CapturingRpcClient.parameter(0).get('ResponsiblePersonIdNumber'));
        System.Assert.isFalse(P360_CapturingRpcClient.parameter(1).containsKey('ResponsiblePersonIdNumber'));
        System.Assert.isTrue(response.success);
        System.Assert.isTrue(response.responsiblePersonSkipped, 'The skipped person must be reported for logging.');
        System.Assert.isFalse(response.message.contains('secret-detail'));
    }

    /**
     * A change of caseworker updates the responsible person on the existing case and files no document.
     *
     * @since 2026-12
     */
    @IsTest
    static void caseUpdateChangesResponsiblePersonOnExistingCase() {
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_CapturingRpcClient());

        P360_ArchiveResponseDto response = adapter.archive(caseUpdate('X123456'));

        System.Assert.areEqual(1, P360_CapturingRpcClient.requests.size(), 'Expected only UpdateCase.');
        System.Assert.areEqual('CaseService', P360_CapturingRpcClient.requests[0].serviceName);
        System.Assert.areEqual('UpdateCase', P360_CapturingRpcClient.requests[0].operationName);
        System.Assert.areEqual('X123456', P360_CapturingRpcClient.parameter(0).get('ResponsiblePersonIdNumber'));
        System.Assert.isTrue(response.success);
        System.Assert.areEqual('25/00042', response.externalCaseId);
        System.Assert.isNull(response.externalDocumentId);
        System.Assert.isFalse(response.responsiblePersonSkipped);
    }

    /**
     * A caseworker P360 does not know is skipped on update as well, so the job does not end in manual review.
     *
     * @since 2026-12
     */
    @IsTest
    static void unknownResponsiblePersonOnCaseUpdateIsSkipped() {
        P360_CapturingRpcClient.queuedResponses.add(
            P360_CapturingRpcClient.response(
                200,
                '{"Successful":false,"ErrorMessage":"Problem setting responsible person. No contact found with ExternalId: secret-detail"}'
            )
        );
        P360_ArchiveRequestDto request = caseUpdate('X123456');
        request.updateCase.title = 'Updated case title';
        request.updateCase.status = 'recno:2';
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_CapturingRpcClient());

        P360_ArchiveResponseDto response = adapter.archive(request);

        System.Assert.areEqual(2, P360_CapturingRpcClient.requests.size());
        System.Assert.areEqual('X123456', P360_CapturingRpcClient.parameter(0).get('ResponsiblePersonIdNumber'));
        System.Assert.isFalse(P360_CapturingRpcClient.parameter(1).containsKey('ResponsiblePersonIdNumber'));
        System.Assert.areEqual('25/00042', P360_CapturingRpcClient.parameter(1).get('CaseNumber'));
        System.Assert.areEqual('Updated case title', P360_CapturingRpcClient.parameter(1).get('Title'));
        System.Assert.areEqual('recno:2', P360_CapturingRpcClient.parameter(1).get('Status'));
        System.Assert.isTrue(response.success);
        System.Assert.isTrue(response.responsiblePersonSkipped);
    }

    /**
     * Other case update rejections still need manual review.
     *
     * @since 2026-12
     */
    @IsTest
    static void otherCaseUpdateRejectionIsAContractError() {
        P360_CapturingRpcClient.queuedResponses.add(
            P360_CapturingRpcClient.response(200, '{"Successful":false,"ErrorMessage":"untrusted response detail"}')
        );
        P360_ArchiveAdapter adapter = new P360_ArchiveAdapter(new P360_CapturingRpcClient());

        try {
            adapter.archive(caseUpdate(null));
            System.Assert.fail('Expected a contract exception.');
        } catch (P360_ContractException caughtError) {
            System.Assert.areEqual('P360 UpdateCase was not successful.', caughtError.getMessage());
        }
    }

    /**
     * Rejects a case update that P360 did not explicitly confirm.
     * @since 2026-12
     */
    @IsTest
    static void unconfirmedCaseUpdateIsAContractError() {
        P360_CapturingRpcClient.queuedResponses.add(P360_CapturingRpcClient.response(200, '{}'));
        try {
            new P360_ArchiveAdapter(new P360_CapturingRpcClient()).archive(caseUpdate(null));
            System.Assert.fail('Expected a contract exception.');
        } catch (P360_ContractException caughtError) {
            System.Assert.areEqual('P360 UpdateCase was not successful.', caughtError.getMessage());
        }
    }

    private static P360_ArchiveRequestDto caseUpdate(String navIdent) {
        P360_ArchiveRequestDto request = new P360_ArchiveRequestDto();
        request.externalId = 'CASE_RESPONSIBLE_PERSON:a02:1';
        request.updateCase = new P360_UpdateCaseRequestDto();
        request.updateCase.caseNumber = '25/00042';
        request.updateCase.responsiblePersonIdNumber = navIdent;
        request.updateCase.removeResponsiblePerson = navIdent == null ? true : null;
        return request;
    }

    private static P360_ArchiveRequestDto fullRequest(String existingCaseNumber) {
        P360_ArchiveRequestDto request = P360_TestDataFactory.archiveRequest().build();
        if (existingCaseNumber == null) {
            P360_CreateCaseRequestDto createCase = new P360_CreateCaseRequestDto();
            createCase.title = 'Case title';
            createCase.externalId = 'ACCESS_REQUEST:a01';
            createCase.externalSystem = 'Salesforce Aa-registeret';
            P360_ClassCodeParameterDto archiveCode = new P360_ClassCodeParameterDto();
            archiveCode.sortOrder = 1;
            archiveCode.archiveType = 'Arkivnøkkel';
            archiveCode.archiveCode = '359';
            archiveCode.isManualText = false;
            createCase.archiveCodes = new List<P360_ClassCodeParameterDto>{ archiveCode };
            request.createCase = createCase;
        }
        P360_CreateDocumentRequestDto createDocument = new P360_CreateDocumentRequestDto();
        createDocument.title = 'Document title';
        createDocument.documentDate = Date.newInstance(2026, 11, 16);
        createDocument.category = 'Dokument inn';
        createDocument.status = 'J';
        createDocument.caseNumber = existingCaseNumber;
        createDocument.externalId = 'APPLICATION_DOCUMENT:a02';
        createDocument.externalSystem = 'Salesforce Aa-registeret';
        P360_FileParameterDto file = new P360_FileParameterDto();
        file.title = 'Summary';
        file.format = 'txt';
        file.base64Data = 'c3ludGhldGlj';
        createDocument.files = new List<P360_FileParameterDto>{ file };
        request.createDocument = createDocument;
        return request;
    }
}
