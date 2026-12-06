/**
 * P360 archive adapter: files one document via SIF `CaseService/CreateCase` and `DocumentService/CreateDocument`,
 * or updates an existing case via `CaseService/UpdateCase`.
 * A case is created first unless the document already names an existing case.
 * Transport, credentials and headers belong to the injected RPC client; P360 response details are not propagated.
 *
 * @author Kenneth Sørensen
 * @since 2026-04 F2 foundation
 * @group P360 Adapter
 */
public with sharing class P360_ArchiveAdapter implements P360_IArchiveAdapter {
    private static final String UNKNOWN_RESPONSIBLE_PERSON_HINT = ': the responsible person is not known in P360';

    @TestVisible
    private final P360_IRpcClient rpcClient;

    /**
     * Creates a new adapter instance.
     *
     * @param rpcClient Low-level RPC client used for P360 transport.
     */
    public P360_ArchiveAdapter(P360_IRpcClient rpcClient) {
        this.rpcClient = rpcClient;
    }

    /**
     * Archives one request in P360.
     *
     * @param request P360 archive request DTO with CreateDocument and, for a new case, CreateCase parameters.
     * @return Successful archive response with the P360 case number and document number.
     * @throws P360_ContractException When the request is incomplete, or P360 rejects or returns an unreadable result.
     * @throws P360_RetryableException When P360 is unavailable or throttles the request.
     * @throws P360_TransportException When the RPC client cannot deliver the request.
     */
    public P360_ArchiveResponseDto archive(P360_ArchiveRequestDto request) {
        if (request == null) {
            throw new P360_ContractException('Archive request is required.');
        }
        if (String.isBlank(request.externalId)) {
            throw new P360_ContractException('Archive request external id is required.');
        }
        if (request.updateCase != null && request.createDocument == null) {
            return updateCase(request.updateCase);
        }
        if (request.createDocument == null) {
            throw new P360_ContractException('Archive request CreateDocument parameters are required.');
        }

        P360_CreateDocumentRequestDto document = request.createDocument;
        Boolean hasCaseIdentity = String.isNotBlank(document.caseNumber) || String.isNotBlank(document.caseExternalId);
        if (String.isNotBlank(document.caseNumber) && String.isNotBlank(document.caseExternalId)) {
            throw new P360_ContractException('CreateDocument must use exactly one case identity.');
        }
        Boolean responsiblePersonSkipped = false;
        if (!hasCaseIdentity) {
            if (request.createCase == null) {
                throw new P360_ContractException('Archive request requires an existing case or CreateCase parameters.');
            }
            Map<String, Object> caseResult;
            try {
                caseResult = send(
                    'CaseService',
                    'CreateCase',
                    P360_SifRequestSerializer.createCase(request.createCase)
                );
            } catch (P360_ContractException rejection) {
                if (
                    String.isBlank(request.createCase.responsiblePersonIdNumber) ||
                    !isUnknownResponsiblePerson(rejection)
                ) {
                    throw rejection;
                }
                request.createCase.responsiblePersonIdNumber = null;
                responsiblePersonSkipped = true;
                caseResult = send(
                    'CaseService',
                    'CreateCase',
                    P360_SifRequestSerializer.createCase(request.createCase)
                );
            }
            document.caseNumber = requireText(caseResult, 'CaseNumber', 'CreateCase');
        }

        Map<String, Object> documentResult = send(
            'DocumentService',
            'CreateDocument',
            P360_SifRequestSerializer.createDocument(document)
        );

        P360_ArchiveResponseDto response = new P360_ArchiveResponseDto();
        response.success = true;
        response.message = 'Archived in P360.';
        response.externalCaseId = String.isNotBlank(document.caseNumber)
            ? document.caseNumber
            : document.caseExternalId;
        response.externalDocumentId = requireText(documentResult, 'DocumentNumber', 'CreateDocument');
        response.responsiblePersonSkipped = responsiblePersonSkipped;
        return response;
    }

    /**
     * Updates an existing case without filing a document. A responsible person P360 does not know is skipped and
     * reported, so a caseworker change never blocks the case.
     */
    private P360_ArchiveResponseDto updateCase(P360_UpdateCaseRequestDto updateCase) {
        if (String.isBlank(updateCase.caseNumber) && String.isBlank(updateCase.externalId)) {
            throw new P360_RetryableException('The P360 case has not been created yet.');
        }
        P360_ArchiveResponseDto response = new P360_ArchiveResponseDto();
        response.success = true;
        response.message = 'Case updated in P360.';
        response.externalCaseId = String.isNotBlank(updateCase.caseNumber)
            ? updateCase.caseNumber
            : updateCase.externalId;
        try {
            send('CaseService', 'UpdateCase', P360_SifRequestSerializer.updateCase(updateCase));
        } catch (P360_ContractException rejection) {
            if (String.isBlank(updateCase.responsiblePersonIdNumber) || !isUnknownResponsiblePerson(rejection)) {
                throw rejection;
            }
            updateCase.responsiblePersonIdNumber = null;
            send('CaseService', 'UpdateCase', P360_SifRequestSerializer.updateCase(updateCase));
            response.responsiblePersonSkipped = true;
            response.message = 'Case updated in P360 without the unknown responsible person.';
        }
        return response;
    }

    private static Boolean isUnknownResponsiblePerson(P360_ContractException rejection) {
        return rejection.getMessage().contains(UNKNOWN_RESPONSIBLE_PERSON_HINT);
    }

    private Map<String, Object> send(String serviceName, String operationName, String body) {
        P360_RpcRequest rpcRequest = new P360_RpcRequest();
        rpcRequest.serviceName = serviceName;
        rpcRequest.operationName = operationName;
        rpcRequest.body = body;
        rpcRequest.headers = new Map<String, String>();

        P360_RpcResponse rpcResponse = rpcClient.send(rpcRequest);
        if (rpcResponse == null) {
            throw new P360_ContractException('P360 ' + operationName + ' returned no response.');
        }
        Integer statusCode = rpcResponse.statusCode;
        if (statusCode != null && (statusCode == 408 || statusCode == 429 || statusCode >= 500)) {
            throw new P360_RetryableException('P360 ' + operationName + ' is temporarily unavailable: ' + statusCode);
        }
        if (statusCode != null && (statusCode < 200 || statusCode > 299)) {
            throw new P360_ContractException('P360 ' + operationName + ' returned HTTP status ' + statusCode + '.');
        }

        Map<String, Object> result;
        try {
            result = (Map<String, Object>) JSON.deserializeUntyped(rpcResponse.body);
        } catch (Exception parseError) {
            throw new P360_ContractException('P360 ' + operationName + ' returned an unreadable response.');
        }
        if (result == null || result.get('Successful') == false) {
            throw new P360_ContractException(
                'P360 ' + operationName + ' was not successful' + rejectionHint(result) + '.'
            );
        }
        if (operationName == 'UpdateCase' && result.get('Successful') != true) {
            throw new P360_ContractException('P360 UpdateCase was not successful.');
        }
        return result;
    }

    /**
     * Names known SIF rejection causes with fixed text, so the response text itself is never copied into logs.
     */
    private static String rejectionHint(Map<String, Object> result) {
        Object errorMessage = result == null ? null : result.get('ErrorMessage');
        String detail = errorMessage == null ? '' : String.valueOf(errorMessage);
        if (detail.contains('already exists one with ExternalId')) {
            return ': a record with this external id already exists in P360';
        }
        if (detail.contains('Problem setting responsible person')) {
            return UNKNOWN_RESPONSIBLE_PERSON_HINT;
        }
        if (detail.contains('LookupException') || detail.contains('Invalid token or data')) {
            return ': a code-table value is not known in P360';
        }
        return '';
    }

    private static String requireText(Map<String, Object> result, String fieldName, String operationName) {
        Object value = result.get(fieldName);
        if (value == null || String.isBlank(String.valueOf(value))) {
            throw new P360_ContractException('P360 ' + operationName + ' returned no ' + fieldName + '.');
        }
        return String.valueOf(value);
    }
}
