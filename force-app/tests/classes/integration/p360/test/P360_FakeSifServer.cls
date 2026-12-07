/**
 * Test-only stand-in for the Public 360 SIF RPC endpoint behind the Named Credential.
 * Answers like P360 by default, records every HTTP request, and lets a test make one operation fail.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Test Utility
 * @example
 * {@code
 * P360_FakeSifServer p360 = P360_FakeSifServer.start().unavailableFor('CaseService/CreateCase');
 * // ... run the code under test ...
 * System.Assert.areEqual(new List<String>{ 'CaseService/CreateCase' }, p360.operations());
 * }
 */
@IsTest
public with sharing class P360_FakeSifServer implements HttpCalloutMock {
    /** Case number the fake server gives every created case. */
    public static final String CASE_NUMBER = '26/00042';

    /** HTTP requests in the order they reached the fake server. */
    public final List<HttpRequest> receivedRequests = new List<HttpRequest>();

    private final Map<String, Behaviour> behaviourByOperation = new Map<String, Behaviour>();
    private Integer createdDocuments = 0;

    /**
     * Creates a fake server and registers it as the callout mock for the running test.
     *
     * @return The registered fake server.
     */
    public static P360_FakeSifServer start() {
        P360_FakeSifServer server = new P360_FakeSifServer();
        System.Test.setMock(HttpCalloutMock.class, server);
        return server;
    }

    /**
     * Makes P360 answer one operation with HTTP 503, like a tenant under maintenance.
     *
     * @param operation Service and operation, for example `CaseService/CreateCase`.
     * @return This fake server.
     */
    public P360_FakeSifServer unavailableFor(String operation) {
        return answer(operation, 503, '{"Message":"Service Unavailable"}');
    }

    /**
     * Makes P360 reject one operation with HTTP 200 and `Successful=false`, the way SIF reports business errors.
     *
     * @param operation Service and operation, for example `DocumentService/CreateDocument`.
     * @param errorMessage P360 error text; tests use it to prove the text is never stored or logged.
     * @return This fake server.
     */
    public P360_FakeSifServer rejects(String operation, String errorMessage) {
        return answer(
            operation,
            200,
            JSON.serialize(
                new Map<String, Object>{
                    'Successful' => false,
                    'ErrorMessage' => errorMessage,
                    'ErrorDetails' => errorMessage
                }
            )
        );
    }

    /**
     * Makes P360 reject one operation only when the request sets a responsible person, like P360 does for a
     * caseworker it does not know. The same request without the responsible person succeeds.
     *
     * @param operation Service and operation, for example `CaseService/UpdateCase`.
     * @param errorMessage P360 error text; tests use it to prove the text is never stored or logged.
     * @return This fake server.
     */
    public P360_FakeSifServer rejectsResponsiblePerson(String operation, String errorMessage) {
        rejects(operation, errorMessage);
        behaviourByOperation.get(operation).onlyWithResponsiblePerson = true;
        return this;
    }

    /**
     * Makes one operation answer with the given HTTP status and body.
     *
     * @param operation Service and operation, for example `CaseService/Ping`.
     * @param statusCode HTTP status code.
     * @param body Response body.
     * @return This fake server.
     */
    public P360_FakeSifServer answer(String operation, Integer statusCode, String body) {
        Behaviour behaviour = new Behaviour();
        behaviour.statusCode = statusCode;
        behaviour.body = body;
        behaviourByOperation.put(operation, behaviour);
        return this;
    }

    /**
     * Makes one operation fail with the platform exception for a callout that reached P360 but got no answer.
     *
     * @param operation Service and operation.
     * @return This fake server.
     */
    public P360_FakeSifServer timesOutOn(String operation) {
        return throwOn(operation, 'Read timed out');
    }

    /**
     * Makes one operation fail with the given platform callout exception message.
     *
     * @param operation Service and operation.
     * @param calloutError Message of the `System.CalloutException` the platform would raise.
     * @return This fake server.
     */
    public P360_FakeSifServer throwOn(String operation, String calloutError) {
        Behaviour behaviour = new Behaviour();
        behaviour.calloutError = calloutError;
        behaviourByOperation.put(operation, behaviour);
        return this;
    }

    /**
     * Records the request and answers it like the P360 SIF RPC endpoint.
     *
     * @param request HTTP request sent through the Named Credential.
     * @return Configured answer, or a successful SIF result for the operation.
     * @throws System.CalloutException When the test configured a callout failure for the operation.
     */
    public HttpResponse respond(HttpRequest request) {
        receivedRequests.add(request);
        String operation = operationOf(request);
        Behaviour behaviour = behaviourByOperation.get(operation);
        if (behaviour != null && behaviour.onlyWithResponsiblePerson && !setsResponsiblePerson(request)) {
            behaviour = null;
        }
        if (behaviour != null && behaviour.calloutError != null) {
            throw new System.CalloutException(behaviour.calloutError);
        }
        if (behaviour != null) {
            return response(behaviour.statusCode, behaviour.body);
        }
        return response(200, JSON.serialize(successfulResult(operation)));
    }

    /**
     * Returns the received operations in order, for example `CaseService/CreateCase`.
     *
     * @return Received operations.
     */
    public List<String> operations() {
        List<String> operations = new List<String>();
        for (HttpRequest request : receivedRequests) {
            operations.add(operationOf(request));
        }
        return operations;
    }

    /**
     * Returns the parsed JSON body of a received request.
     *
     * @param index Request index.
     * @return Parsed body.
     */
    public Map<String, Object> body(Integer index) {
        return (Map<String, Object>) JSON.deserializeUntyped(receivedRequests[index].getBody());
    }

    /**
     * Returns the SIF `parameter` object of a received request.
     *
     * @param index Request index.
     * @return Parsed parameter object.
     */
    public Map<String, Object> parameter(Integer index) {
        return (Map<String, Object>) body(index).get('parameter');
    }

    private Map<String, Object> successfulResult(String operation) {
        Map<String, Object> result = new Map<String, Object>{ 'Successful' => true };
        if (operation == 'CaseService/CreateCase') {
            result.put('CaseNumber', CASE_NUMBER);
            result.put('Recno', 200001);
        } else if (operation == 'DocumentService/CreateDocument') {
            createdDocuments++;
            result.put('DocumentNumber', CASE_NUMBER + '-' + createdDocuments);
            result.put('Recno', 300000 + createdDocuments);
        } else if (operation == 'CaseService/GetCases') {
            result.put('TotalCount', 1);
            result.put(
                'Cases',
                new List<Object>{ new Map<String, Object>{ 'CaseNumber' => CASE_NUMBER, 'Title' => 'Synthetic case' } }
            );
        }
        return result;
    }

    private static Boolean setsResponsiblePerson(HttpRequest request) {
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(request.getBody());
        Map<String, Object> parameter = body.containsKey('parameter')
            ? (Map<String, Object>) body.get('parameter')
            : body;
        return parameter.get('ResponsiblePersonIdNumber') != null;
    }

    private static String operationOf(HttpRequest request) {
        List<String> segments = request.getEndpoint().split('/');
        Integer size = segments.size();
        return size < 2 ? request.getEndpoint() : segments[size - 2] + '/' + segments[size - 1];
    }

    private static HttpResponse response(Integer statusCode, String body) {
        HttpResponse response = new HttpResponse();
        response.setStatusCode(statusCode);
        response.setHeader('Content-Type', 'application/json; charset=utf-8');
        response.setBody(body);
        return response;
    }

    private class Behaviour {
        Integer statusCode;
        String body;
        String calloutError;
        Boolean onlyWithResponsiblePerson = false;
    }
}
