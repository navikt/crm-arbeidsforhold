/**
 * Verifies that the P360 connectivity check reports a shareable outcome without exposing P360 content.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 RPC Client
 */
@IsTest
private class P360_ConnectivityCheckTest {
    private static final String PERSONAL_DETAIL = '01017012345';

    @TestSetup
    static void configureNamedCredential() {
        insert as system new P360_Integration_Setting__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Named_Credential_Name__c = 'P360AaregIntegrationTest'
        );
    }

    /**
     * Verifies that a successful ping reports OK through the configured Named Credential.
     *
     * @since 2026-12
     */
    @IsTest
    static void successfulPingReportsOk() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        P360_FakeSifServer p360 = P360_FakeSifServer.start();

        P360_ConnectivityCheck.Result result;
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            result = new P360_ConnectivityCheck().ping();
            System.Test.stopTest();
        }

        System.Assert.areEqual(
            'callout:P360AaregIntegrationTest/CaseService/Ping',
            p360.receivedRequests[0].getEndpoint()
        );
        System.Assert.areEqual('CaseService/Ping', result.operation);
        System.Assert.areEqual(200, result.statusCode);
        System.Assert.areEqual('OK', result.outcome);
        System.Assert.isTrue(result.successful);
        System.Assert.isNotNull(result.durationMilliseconds);
    }

    /**
     * Verifies that a ping answered with HTTP 200 and an empty JSON null body, as the P360 test tenant does, reports OK.
     *
     * @since 2026-12
     */
    @IsTest
    static void pingAnsweredWithNullBodyReportsOk() {
        P360_FakeSifServer.start().answer('CaseService/Ping', 200, 'null');

        System.Test.startTest();
        P360_ConnectivityCheck.Result result = new P360_ConnectivityCheck().ping();
        System.Test.stopTest();

        System.Assert.areEqual('OK', result.outcome);
        System.Assert.isTrue(result.successful);
        System.Assert.areEqual(200, result.statusCode);
    }

    /**
     * Verifies that a case lookup sends only the case number and reports how many cases P360 found.
     *
     * @since 2026-12
     */
    @IsTest
    static void caseLookupReportsCountWithoutCaseContent() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start();

        System.Test.startTest();
        P360_ConnectivityCheck.Result result = new P360_ConnectivityCheck().findCase(P360_FakeSifServer.CASE_NUMBER);
        System.Test.stopTest();

        System.Assert.areEqual(new List<String>{ 'CaseService/GetCases' }, p360.operations());
        System.Assert.areEqual(P360_FakeSifServer.CASE_NUMBER, p360.parameter(0).get('CaseNumber'));
        System.Assert.areEqual('OK', result.outcome);
        System.Assert.areEqual(1, result.totalCount);
        System.Assert.isFalse(JSON.serialize(result).contains('Synthetic case'), 'Case content must not be returned.');
    }

    /**
     * Reports a missing case lookup response as unreadable.
     * @since 2026-12
     */
    @IsTest
    static void emptyCaseLookupResponseIsUnreadable() {
        P360_FakeSifServer.start().answer('CaseService/GetCases', 200, 'null');
        System.Test.startTest();
        P360_ConnectivityCheck.Result result = new P360_ConnectivityCheck().findCase(P360_FakeSifServer.CASE_NUMBER);
        System.Test.stopTest();
        System.Assert.areEqual('UNREADABLE_RESPONSE', result.outcome);
        System.Assert.areEqual(null, result.successful);
    }

    /**
     * Verifies that rejected and failed calls are reported by type without P360 error text.
     *
     * @since 2026-12
     */
    @IsTest
    static void failuresAreReportedWithoutP360ErrorText() {
        P360_FakeSifServer.start()
            .rejects('CaseService/Ping', 'Rejected ' + PERSONAL_DETAIL)
            .answer('CaseService/GetCases', 401, '{"Message":"' + PERSONAL_DETAIL + '"}');

        System.Test.startTest();
        P360_ConnectivityCheck.Result rejected = new P360_ConnectivityCheck().ping();
        P360_ConnectivityCheck.Result unauthorised = new P360_ConnectivityCheck().findCase('26/00001');
        System.Test.stopTest();

        System.Assert.areEqual('P360_UNSUCCESSFUL', rejected.outcome);
        System.Assert.isFalse(rejected.successful);
        System.Assert.areEqual('P360_AuthenticationException', unauthorised.outcome);
        System.Assert.isFalse(unauthorised.retryable);
        System.Assert.isFalse(JSON.serialize(rejected).contains(PERSONAL_DETAIL));
        System.Assert.isFalse(JSON.serialize(unauthorised).contains(PERSONAL_DETAIL));
    }

    /**
     * Verifies that malformed case numbers are refused before any callout.
     *
     * @since 2026-12
     */
    @IsTest
    static void malformedCaseNumberIsRefusedBeforeCallout() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start();

        System.Test.startTest();
        try {
            new P360_ConnectivityCheck().findCase(PERSONAL_DETAIL);
            System.Assert.fail('Expected a contract error.');
        } catch (P360_ContractException expected) {
            System.Assert.isFalse(expected.getMessage().contains(PERSONAL_DETAIL));
        }
        System.Test.stopTest();

        System.Assert.areEqual(0, p360.receivedRequests.size());
    }
}
