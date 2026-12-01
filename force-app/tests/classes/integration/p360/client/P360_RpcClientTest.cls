/**
 * Verifies the HTTP contract of the P360 RPC client against a fake SIF endpoint behind the Named Credential.
 *
 * @author Kenneth Sørensen
 * @since 2026-09
 * @group P360 RPC Client
 */
@IsTest
private class P360_RpcClientTest {
    private static final String NAMED_CREDENTIAL = 'P360AaregIntegrationTest';

    /**
     * Verifies that a SIF operation is posted as JSON to the operation path of the configured Named Credential.
     *
     * @since 2026-12
     */
    @IsTest
    static void sendsOperationToConfiguredNamedCredential() {
        configure(NAMED_CREDENTIAL, false);
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        P360_FakeSifServer p360 = P360_FakeSifServer.start();

        P360_RpcResponse response;
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            response = new P360_RpcClient().send(request('CaseService', 'CreateCase', '{"parameter":{"Title":"T"}}'));
            System.Test.stopTest();
        }

        HttpRequest sent = p360.receivedRequests[0];
        System.Assert.areEqual('callout:P360AaregIntegrationTest/CaseService/CreateCase', sent.getEndpoint());
        System.Assert.areEqual('POST', sent.getMethod());
        System.Assert.areEqual('application/json; charset=utf-8', sent.getHeader('Content-Type'));
        System.Assert.areEqual('application/json', sent.getHeader('Accept'));
        System.Assert.areEqual('{"parameter":{"Title":"T"}}', sent.getBody(), 'The SIF envelope is sent unchanged.');
        System.Assert.areEqual(200, response.statusCode);
        System.Assert.areEqual(P360_FakeSifServer.CASE_NUMBER, readJson(response.body).get('CaseNumber'));
        System.Assert.areEqual('application/json; charset=utf-8', response.headers.get('Content-Type'));
    }

    /**
     * Verifies that a tenant configured for flat bodies receives the parameter object without the SIF envelope.
     *
     * @since 2026-12
     */
    @IsTest
    static void sendsFlatBodyWhenTenantIsConfiguredForIt() {
        configure(NAMED_CREDENTIAL, true);
        P360_FakeSifServer p360 = P360_FakeSifServer.start();

        System.Test.startTest();
        new P360_RpcClient()
            .send(request('DocumentService', 'CreateDocument', '{ "parameter" : {"Title":"T","Files":[{"A":1}]} }'));
        System.Test.stopTest();

        System.Assert.areEqual('{"Title":"T","Files":[{"A":1}]}', p360.receivedRequests[0].getBody());
    }

    /**
     * Verifies that flat-body mode refuses a body it cannot unwrap safely instead of sending something else.
     *
     * @since 2026-12
     */
    @IsTest
    static void flatBodyModeRejectsBodyWithoutSingleParameterObject() {
        configure(NAMED_CREDENTIAL, true);
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        List<String> bodies = new List<String>{
            '{"Title":"T"}',
            '{"parameter":{"Title":"T"},"Extra":{}}',
            '{"parameter":"T"}',
            '[]'
        };

        System.Test.startTest();
        for (String body : bodies) {
            try {
                new P360_RpcClient().send(request('CaseService', 'CreateCase', body));
                System.Assert.fail('Expected a contract error for ' + body);
            } catch (P360_ContractException expected) {
                System.Assert.isFalse(expected.isRetryable);
            }
        }
        System.Test.stopTest();

        System.Assert.areEqual(0, p360.receivedRequests.size(), 'Nothing may reach P360.');
    }

    /**
     * Verifies that a missing Named Credential setting is reported as configuration, not as a P360 failure.
     *
     * @since 2026-12
     */
    @IsTest
    static void missingNamedCredentialSettingIsConfigurationError() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start();

        System.Test.startTest();
        try {
            new P360_RpcClient().send(request('CaseService', 'Ping', '{"parameter":{}}'));
            System.Assert.fail('Expected a configuration error.');
        } catch (P360_ConfigException expected) {
            System.Assert.areEqual(
                'P360_Integration_Setting__c.Named_Credential_Name__c is not configured.',
                expected.getMessage()
            );
            System.Assert.isFalse(expected.isRetryable);
        }
        System.Test.stopTest();

        System.Assert.areEqual(0, p360.receivedRequests.size());
    }

    /**
     * Verifies that names which could change the callout target are rejected before any callout.
     *
     * @since 2026-12
     */
    @IsTest
    static void unsafeNamesAreRejectedBeforeCallout() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start();

        System.Test.startTest();
        configure('Other/../../x', false);
        assertConfigError(request('CaseService', 'Ping', '{"parameter":{}}'));
        configure(NAMED_CREDENTIAL, false);
        assertContractError(request('CaseService/../x', 'Ping', '{"parameter":{}}'));
        assertContractError(request('CaseService', 'Ping?x=1', '{"parameter":{}}'));
        assertContractError(request('CaseService', 'Ping', ' '));
        assertContractError(null);
        System.Test.stopTest();

        System.Assert.areEqual(0, p360.receivedRequests.size());
    }

    /**
     * Verifies that callers cannot override credential headers that belong to the Named Credential.
     *
     * @since 2026-12
     */
    @IsTest
    static void credentialHeadersCannotBeSetByCaller() {
        configure(NAMED_CREDENTIAL, false);
        P360_FakeSifServer p360 = P360_FakeSifServer.start();

        System.Test.startTest();
        for (String header : new List<String>{ 'Authorization', 'AUTHKEY', 'clientid', 'Content-Type' }) {
            P360_RpcRequest rpcRequest = request('CaseService', 'Ping', '{"parameter":{}}');
            rpcRequest.headers = new Map<String, String>{ header => 'x' };
            assertContractError(rpcRequest);
        }
        P360_RpcRequest correlated = request('CaseService', 'Ping', '{"parameter":{}}');
        correlated.headers = new Map<String, String>{ 'X-Correlation-ID' => 'abc' };
        new P360_RpcClient().send(correlated);
        System.Test.stopTest();

        System.Assert.areEqual(1, p360.receivedRequests.size());
        System.Assert.areEqual('abc', p360.receivedRequests[0].getHeader('X-Correlation-ID'));
    }

    /**
     * Verifies that rejected credentials stop as a non-retryable authentication error without the response body.
     *
     * @since 2026-12
     */
    @IsTest
    static void rejectedCredentialsRaiseAuthenticationError() {
        configure(NAMED_CREDENTIAL, false);
        P360_FakeSifServer p360 = P360_FakeSifServer.start()
            .answer('CaseService/Ping', 401, '{"Message":"Personal detail 01017012345"}')
            .answer('CaseService/GetCases', 403, '{"Message":"Personal detail 01017012345"}');

        System.Test.startTest();
        for (String operation : new List<String>{ 'Ping', 'GetCases' }) {
            try {
                new P360_RpcClient().send(request('CaseService', operation, '{"parameter":{}}'));
                System.Assert.fail('Expected an authentication error.');
            } catch (P360_AuthenticationException expected) {
                System.Assert.isFalse(expected.isRetryable);
                System.Assert.isFalse(expected.getMessage().contains('01017012345'));
                System.Assert.isTrue(expected.getMessage().contains(operation));
            }
        }
        System.Test.stopTest();
    }

    /**
     * Verifies that P360 status codes other than authentication failures are returned for the adapter to classify.
     *
     * @since 2026-12
     */
    @IsTest
    static void otherHttpStatusesAreReturnedToCaller() {
        configure(NAMED_CREDENTIAL, false);
        P360_FakeSifServer.start().unavailableFor('CaseService/CreateCase');

        System.Test.startTest();
        P360_RpcResponse response = new P360_RpcClient().send(request('CaseService', 'CreateCase', '{"parameter":{}}'));
        System.Test.stopTest();

        System.Assert.areEqual(503, response.statusCode);
    }

    /**
     * Verifies callout failures: a read timeout may have been accepted by P360 and is not retried automatically,
     * a refused connection is retryable, and missing credential access is configuration.
     *
     * @since 2026-12
     */
    @IsTest
    static void calloutFailuresAreClassifiedBySafety() {
        configure(NAMED_CREDENTIAL, false);
        P360_FakeSifServer.start()
            .timesOutOn('CaseService/CreateCase')
            .throwOn('CaseService/GetCases', 'Unable to tunnel through proxy. Proxy returns "HTTP/1.1 503"')
            .throwOn('CaseService/Ping', 'connect timed out')
            .throwOn(
                'DocumentService/CreateDocument',
                'We couldn\'t access the credential(s). You might not have the required permissions.'
            )
            .throwOn('DocumentService/GetDocuments', 'Unexpected failure');

        System.Test.startTest();
        P360_IntegrationException timeout = failure('CaseService', 'CreateCase');
        P360_IntegrationException tunnel = failure('CaseService', 'GetCases');
        P360_IntegrationException connect = failure('CaseService', 'Ping');
        P360_IntegrationException access = failure('DocumentService', 'CreateDocument');
        P360_IntegrationException unknown = failure('DocumentService', 'GetDocuments');
        System.Test.stopTest();

        System.Assert.isInstanceOfType(timeout, P360_TimeoutException.class);
        System.Assert.isFalse(timeout.isRetryable, 'P360 may already have accepted the request.');
        System.Assert.isInstanceOfType(tunnel, P360_RetryableException.class);
        System.Assert.isInstanceOfType(connect, P360_RetryableException.class);
        System.Assert.isInstanceOfType(access, P360_ConfigException.class);
        System.Assert.isFalse(access.isRetryable);
        System.Assert.isInstanceOfType(unknown, P360_TransportException.class);
        System.Assert.isFalse(unknown.isRetryable, 'An unknown failure may have reached P360.');
        System.Assert.isFalse(unknown.getMessage().contains('Unexpected failure'));
    }

    private static P360_IntegrationException failure(String serviceName, String operationName) {
        try {
            new P360_RpcClient().send(request(serviceName, operationName, '{"parameter":{}}'));
        } catch (P360_IntegrationException error) {
            return error;
        }
        System.Assert.fail('Expected ' + operationName + ' to fail.');
        return null;
    }

    private static void assertConfigError(P360_RpcRequest rpcRequest) {
        try {
            new P360_RpcClient().send(rpcRequest);
            System.Assert.fail('Expected a configuration error.');
        } catch (P360_ConfigException expected) {
            System.Assert.isFalse(expected.isRetryable);
        }
    }

    private static void assertContractError(P360_RpcRequest rpcRequest) {
        try {
            new P360_RpcClient().send(rpcRequest);
            System.Assert.fail('Expected a contract error.');
        } catch (P360_ContractException expected) {
            System.Assert.isFalse(expected.isRetryable);
        }
    }

    private static P360_RpcRequest request(String serviceName, String operationName, String body) {
        P360_RpcRequest rpcRequest = new P360_RpcRequest();
        rpcRequest.serviceName = serviceName;
        rpcRequest.operationName = operationName;
        rpcRequest.body = body;
        rpcRequest.headers = new Map<String, String>();
        return rpcRequest;
    }

    private static void configure(String namedCredential, Boolean sendFlatBody) {
        P360_Integration_Setting__c setting = P360_Integration_Setting__c.getOrgDefaults();
        if (setting.Id == null) {
            setting.SetupOwnerId = UserInfo.getOrganizationId();
        }
        setting.Named_Credential_Name__c = namedCredential;
        setting.Send_Flat_Body__c = sendFlatBody;
        upsert as system setting;
    }

    private static Map<String, Object> readJson(String body) {
        return (Map<String, Object>) JSON.deserializeUntyped(body);
    }
}
