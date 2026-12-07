/**
 * Default P360 RPC client that posts SIF operations through the Named Credential configured in
 * `P360_Integration_Setting__c.Named_Credential_Name__c`.
 *
 * The Named Credential and its External Credential own the endpoint, OAuth token and the `authkey` and
 * `clientid` headers. This client never reads or sets credential values. HTTP 401 and 403 become
 * `P360_AuthenticationException`; every other status is returned so `P360_ArchiveAdapter` can classify it.
 * Exception messages never contain the request or response body because the archive worker stores them.
 *
 * @author Kenneth Sørensen
 * @since 2026-04 F2 foundation
 * @group P360 RPC Client
 */
public with sharing class P360_RpcClient implements P360_IRpcClient {
    @TestVisible
    private static final Integer TIMEOUT_MILLISECONDS = 25000;

    private static final String SETTING_MISSING_MESSAGE = 'P360_Integration_Setting__c.Named_Credential_Name__c is not configured.';
    private static final Pattern SIF_NAME = Pattern.compile('^[A-Za-z]+$');
    private static final Pattern NAMED_CREDENTIAL_NAME = Pattern.compile('^[A-Za-z][A-Za-z0-9_]*$');
    private static final Set<String> RESERVED_HEADERS = new Set<String>{
        'authorization',
        'authkey',
        'clientid',
        'content-type'
    };
    private static final List<String> RETRYABLE_CALLOUT_SIGNALS = new List<String>{
        'connect timed out',
        'unable to tunnel',
        'connection refused',
        'connection reset',
        'unknownhost',
        'unknown host'
    };

    /**
     * Sends one SIF operation to P360.
     *
     * @param request RPC request with SIF service name, operation name, JSON body and optional extra headers.
     * @return P360_RpcResponse HTTP status, body and headers for every status except 401 and 403.
     * @throws P360_ContractException When the request is incomplete, uses unsafe names, sets reserved headers,
     *         or cannot be unwrapped in flat-body mode.
     * @throws P360_ConfigException When the Named Credential is not configured, has an unsafe name, or the
     *         running user lacks credential access.
     * @throws P360_AuthenticationException When P360 rejects the credentials with HTTP 401 or 403.
     * @throws P360_TimeoutException When P360 does not answer in time; P360 may already have accepted the request.
     * @throws P360_RetryableException When the connection could not be established.
     * @throws P360_TransportException For other callout failures, without the platform message.
     */
    public P360_RpcResponse send(P360_RpcRequest request) {
        validate(request);
        P360_Integration_Setting__c setting = P360_Integration_Setting__c.getOrgDefaults();
        String namedCredential = namedCredential(setting);
        HttpRequest httpRequest = buildRequest(request, namedCredential, setting.Send_Flat_Body__c == true);

        HttpResponse httpResponse = execute(httpRequest, request.operationName);
        Integer statusCode = httpResponse.getStatusCode();
        if (statusCode == 401 || statusCode == 403) {
            throw (P360_AuthenticationException) new P360_AuthenticationException(
                    'P360 rejected the credentials for ' + request.operationName + ' with HTTP ' + statusCode + '.'
                )
                .withRetryable(false);
        }
        return toResponse(httpResponse);
    }

    private static void validate(P360_RpcRequest request) {
        if (request == null) {
            throw contractError('P360 RPC request is required.');
        }
        if (!isSifName(request.serviceName) || !isSifName(request.operationName)) {
            throw contractError('P360 RPC service and operation names must contain letters only.');
        }
        if (String.isBlank(request.body)) {
            throw contractError('P360 RPC request body is required for ' + request.operationName + '.');
        }
        if (request.headers == null) {
            return;
        }
        for (String header : request.headers.keySet()) {
            if (header == null || RESERVED_HEADERS.contains(header.toLowerCase())) {
                throw contractError('P360 RPC request may not set a reserved header.');
            }
        }
    }

    private static Boolean isSifName(String name) {
        return name != null && SIF_NAME.matcher(name).matches();
    }

    private static String namedCredential(P360_Integration_Setting__c setting) {
        String name = setting == null ? null : setting.Named_Credential_Name__c;
        if (String.isBlank(name)) {
            throw (P360_ConfigException) new P360_ConfigException(SETTING_MISSING_MESSAGE).withRetryable(false);
        }
        name = name.trim();
        if (!NAMED_CREDENTIAL_NAME.matcher(name).matches()) {
            throw (P360_ConfigException) new P360_ConfigException(
                    'P360_Integration_Setting__c.Named_Credential_Name__c is not a valid Named Credential API name.'
                )
                .withRetryable(false);
        }
        return name;
    }

    private static HttpRequest buildRequest(P360_RpcRequest request, String namedCredential, Boolean sendFlatBody) {
        HttpRequest httpRequest = new HttpRequest();
        httpRequest.setEndpoint('callout:' + namedCredential + '/' + request.serviceName + '/' + request.operationName);
        httpRequest.setMethod('POST');
        httpRequest.setTimeout(TIMEOUT_MILLISECONDS);
        if (request.headers != null) {
            for (String header : request.headers.keySet()) {
                httpRequest.setHeader(header, request.headers.get(header));
            }
        }
        httpRequest.setHeader('Content-Type', 'application/json; charset=utf-8');
        httpRequest.setHeader('Accept', 'application/json');
        httpRequest.setBody(sendFlatBody ? unwrapParameter(request) : request.body);
        return httpRequest;
    }

    /**
     * Returns the value of the single `parameter` object without re-serialising it, so large base64 file
     * content is not copied into an untyped map.
     */
    private static String unwrapParameter(P360_RpcRequest request) {
        if (!hasSingleParameterObject(request.body)) {
            throw contractError(
                'Flat-body mode requires a body with exactly one parameter object for ' + request.operationName + '.'
            );
        }
        String body = request.body;
        return body.substring(body.indexOf(':') + 1, body.lastIndexOf('}')).trim();
    }

    private static Boolean hasSingleParameterObject(String body) {
        try {
            JSONParser parser = JSON.createParser(body);
            if (parser.nextToken() != JSONToken.START_OBJECT) {
                return false;
            }
            Integer fieldCount = 0;
            Boolean parameterIsObject = false;
            while (parser.nextToken() == JSONToken.FIELD_NAME) {
                fieldCount++;
                String fieldName = parser.getText();
                JSONToken valueToken = parser.nextToken();
                parameterIsObject = fieldName == 'parameter' && valueToken == JSONToken.START_OBJECT;
                parser.skipChildren();
            }
            return fieldCount == 1 && parameterIsObject && parser.nextToken() == null;
        } catch (JSONException malformed) {
            return false;
        }
    }

    private static HttpResponse execute(HttpRequest httpRequest, String operationName) {
        try {
            return new Http().send(httpRequest);
        } catch (CalloutException calloutError) {
            throw classify(calloutError, operationName);
        }
    }

    private static P360_IntegrationException classify(CalloutException calloutError, String operationName) {
        String message = String.valueOf(calloutError.getMessage()).toLowerCase();
        if (message.contains('read timed out')) {
            return new P360_TimeoutException(
                    'P360 did not answer ' + operationName + ' in time. P360 may have accepted the request.'
                )
                .withRetryable(false);
        }
        for (String signal : RETRYABLE_CALLOUT_SIGNALS) {
            if (message.contains(signal)) {
                return new P360_RetryableException('Could not connect to P360 for ' + operationName + '.');
            }
        }
        if (message.contains('credential')) {
            return new P360_ConfigException(
                    'The running user cannot use the configured P360 Named Credential for ' + operationName + '.'
                )
                .withRetryable(false);
        }
        return new P360_TransportException('P360 callout failed for ' + operationName + '.').withRetryable(false);
    }

    private static P360_RpcResponse toResponse(HttpResponse httpResponse) {
        P360_RpcResponse response = new P360_RpcResponse();
        response.statusCode = httpResponse.getStatusCode();
        response.body = httpResponse.getBody();
        response.headers = new Map<String, String>();
        for (String header : httpResponse.getHeaderKeys()) {
            if (header != null) {
                response.headers.put(header, httpResponse.getHeader(header));
            }
        }
        return response;
    }

    private static P360_ContractException contractError(String message) {
        return (P360_ContractException) new P360_ContractException(message).withRetryable(false);
    }
}
