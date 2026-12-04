/**
 * Read-only smoke check that proves an environment can reach P360 through the configured Named Credential.
 *
 * Intended for anonymous Apex in the SIT2 and production setup runbooks, for example
 * `System.debug(JSON.serialize(new P360_ConnectivityCheck().ping()));`. It always uses the real
 * `P360_RpcClient`, never the mock or scratch client, and the result never contains a response body or
 * P360 error text, so it can be shared in an issue without exposing data.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 RPC Client
 */
public with sharing class P360_ConnectivityCheck {
    private static final Pattern CASE_NUMBER = Pattern.compile('^[0-9]{2}/[0-9]{1,6}$');

    private final P360_IRpcClient client;

    /**
     * Creates a check that calls P360 through the real HTTP transport.
     */
    public P360_ConnectivityCheck() {
        this(new P360_RpcClient());
    }

    @TestVisible
    private P360_ConnectivityCheck(P360_IRpcClient client) {
        this.client = client;
    }

    /**
     * Calls `CaseService/Ping` with an empty parameter object.
     *
     * @return Result Outcome of the call without any response content.
     */
    public Result ping() {
        return call('Ping', '{"parameter":{}}');
    }

    /**
     * Looks up one case by case number with `CaseService/GetCases`, without creating or changing anything.
     *
     * @param caseNumber P360 case number in the form `26/00042`.
     * @return Result Outcome and number of cases found, without any case content.
     * @throws P360_ContractException When the case number is not in the expected form.
     */
    public Result findCase(String caseNumber) {
        if (caseNumber == null || !CASE_NUMBER.matcher(caseNumber).matches()) {
            throw (P360_ContractException) new P360_ContractException('Case number must have the form YY/NNNNN.')
                .withRetryable(false);
        }
        return call(
            'GetCases',
            JSON.serialize(
                new Map<String, Object>{ 'parameter' => new Map<String, Object>{ 'CaseNumber' => caseNumber } }
            )
        );
    }

    private Result call(String operationName, String body) {
        Result result = new Result();
        result.operation = 'CaseService/' + operationName;
        Long started = System.currentTimeMillis();
        try {
            P360_RpcRequest request = new P360_RpcRequest();
            request.serviceName = 'CaseService';
            request.operationName = operationName;
            request.body = body;
            request.headers = new Map<String, String>();
            P360_RpcResponse response = client.send(request);
            result.statusCode = response.statusCode;
            readOutcome(response, result);
        } catch (P360_IntegrationException error) {
            result.outcome = error.getTypeName();
            result.retryable = error.isRetryable;
        }
        result.durationMilliseconds = System.currentTimeMillis() - started;
        return result;
    }

    private static void readOutcome(P360_RpcResponse response, Result result) {
        if (response.statusCode == null || response.statusCode < 200 || response.statusCode > 299) {
            result.outcome = 'HTTP_ERROR';
            return;
        }
        try {
            Object parsed = String.isBlank(response.body) ? null : JSON.deserializeUntyped(response.body);
            if (parsed == null) {
                if (result.operation == 'CaseService/Ping') {
                    result.successful = true;
                    result.outcome = 'OK';
                } else {
                    result.outcome = 'UNREADABLE_RESPONSE';
                }
                return;
            }
            Map<String, Object> body = (Map<String, Object>) parsed;
            result.successful = body.get('Successful') == true;
            Object totalCount = body.get('TotalCount');
            result.totalCount = totalCount instanceof Integer ? (Integer) totalCount : null;
            result.outcome = result.successful ? 'OK' : 'P360_UNSUCCESSFUL';
        } catch (Exception unreadable) {
            result.outcome = 'UNREADABLE_RESPONSE';
        }
    }

    /**
     * Shareable outcome of one connectivity call. Contains no response body or P360 error text.
     */
    public class Result {
        /** Service and operation that was called, for example `CaseService/Ping`. */
        public String operation;

        /** HTTP status code, or null when the call failed before a response. */
        public Integer statusCode;

        /** Value of the P360 `Successful` flag, or null when no readable response was received. */
        public Boolean successful;

        /** P360 `TotalCount` for case lookups, when present. */
        public Integer totalCount;

        /** `OK`, `P360_UNSUCCESSFUL`, `HTTP_ERROR`, `UNREADABLE_RESPONSE` or the P360 exception type name. */
        public String outcome;

        /** Whether the failure is classified as retryable, when the call threw. */
        public Boolean retryable;

        /** Wall-clock duration of the call in milliseconds. */
        public Long durationMilliseconds;
    }
}
