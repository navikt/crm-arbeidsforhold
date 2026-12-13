/**
 * Processes claimed P360 archive jobs: calls the archive adapter and classifies the outcome.
 *
 * @author Kenneth Sørensen
 * @since 2026-09 R2
 * @group P360 Archive Job
 */
public with sharing class P360_ArchiveJobWorker implements Queueable, Database.AllowsCallouts {
    /** Attempts before a retryable failure goes to Manual Review; shown read-only in Arbeidsforhold Admin. */
    public static final Integer MAX_ATTEMPTS = 5;
    @TestVisible
    private static final List<Integer> BACKOFF_MINUTES_SCHEDULE = new List<Integer>{ 1, 5, 15, 60, 360 };

    /**
     * Returns the retry delays for the read-only Arbeidsforhold Admin view.
     *
     * @return A copy of the delay schedule in minutes.
     */
    public static List<Integer> getBackoffMinutes() {
        return BACKOFF_MINUTES_SCHEDULE.clone();
    }

    private static final String APPLICATION_DOCUMENT_EVENT = 'ApplicationDocument';
    private static final String DECISION_DOCUMENT_EVENT = 'DecisionDocument';
    private static final String AGREEMENT_DOCUMENT_EVENT = 'AgreementDocument';
    private static final String CASE_RESPONSIBLE_PERSON_EVENT = 'CaseResponsiblePerson';
    private static final String AGREEMENT_TERMINATION_EVENT = 'AgreementTermination';

    private final Set<Id> jobIds;
    private final Map<Id, String> createdCaseNumbers = new Map<Id, String>();
    private final Map<Id, P360_UpdateCaseRequestDto> completedResponsiblePersonUpdates = new Map<Id, P360_UpdateCaseRequestDto>();
    @TestVisible
    private P360_IArchiveAdapter adapter;

    /**
     * Creates a worker for a batch of already-claimed job ids.
     *
     * @param jobIds Ids of jobs claimed by `P360_ArchiveJobClaimService`.
     */
    public P360_ArchiveJobWorker(Set<Id> jobIds) {
        this.jobIds = jobIds;
    }

    /**
     * Processes each claimed job and updates it to Succeeded, Failed (with a scheduled retry), or Manual Review.
     * Records the adapter attempt start time with the persisted outcome, without DML before callouts.
     * Disabled processing restores claims without changing the last actual attempt timestamp.
     * Application document jobs are built from the submitted application, decision document jobs from the decision
     * letter and agreement document jobs from the agreement; decisions and agreements wait for the application's
     * P360 case. Other event types are sent with
     * only their identity and are rejected by the adapter until their document content is implemented.
     * A P360 case created for an access request is saved on that access request after all callouts, also when the
     * document step then fails, so the next submission or retry reuses the case instead of creating a duplicate.
     * Jobs for the same access request later in the same batch reuse that case as well.
     *
     * @param context Queueable context supplied by the platform.
     * @since 2026-10
     */
    public void execute(QueueableContext context) {
        if (!P360_ArchiveProcessingGate.isEnabled()) {
            restoreClaimedJobs();
            return;
        }

        List<P360_Archive_Job__c> jobs = [
            SELECT
                Id,
                Idempotency_Key__c,
                Attempt_Count__c,
                Correlation_Id__c,
                Archive_Event_Type__c,
                Application__c,
                Submission_Snapshot_Id__c,
                Application_Decision__c,
                Agreement__c,
                Access_Request__c,
                Is_Migration__c
            FROM P360_Archive_Job__c
            WHERE Id IN :jobIds
            ORDER BY Sequence_Key__c ASC NULLS LAST, Queued_Date__c ASC, Id ASC
        ];

        List<P360_Archive_Job__c> toUpdate = new List<P360_Archive_Job__c>();
        for (P360_Archive_Job__c job : jobs) {
            DateTime attemptedAt = System.now();
            P360_Archive_Job__c outcome = processJob(job);
            outcome.Last_Attempt_Date__c = attemptedAt;
            toUpdate.add(outcome);
        }
        update toUpdate;
        new CreatedCaseWriter().save(createdCaseNumbers);
        queueResponsiblePersonReconciliation();
    }

    private void queueResponsiblePersonReconciliation() {
        if (completedResponsiblePersonUpdates.isEmpty()) {
            return;
        }

        Map<Id, Application__c> currentApplications = new ResponsiblePersonApplicationReader()
            .byIds(completedResponsiblePersonUpdates.keySet());
        List<Application__c> staleApplications = new List<Application__c>();
        for (Application__c application : currentApplications.values()) {
            P360_UpdateCaseRequestDto sentUpdate = completedResponsiblePersonUpdates.get(application.Id);
            Boolean currentlyUnassigned = application.CasehandlerOwner__c == null;
            Boolean sentRemoval = sentUpdate.removeResponsiblePerson == true;
            if (
                currentlyUnassigned != sentRemoval ||
                (!currentlyUnassigned && application.AA_CaseHandlerNavIdent__c != sentUpdate.responsiblePersonIdNumber)
            ) {
                staleApplications.add(application);
            }
        }
        P360_ArchiveJobService.requestCaseResponsiblePersonUpdate(staleApplications);
    }

    private void restoreClaimedJobs() {
        List<P360_Archive_Job__c> claimedJobs = [
            SELECT Id, Status__c, Attempt_Count__c
            FROM P360_Archive_Job__c
            WHERE Id IN :jobIds
        ];

        List<P360_Archive_Job__c> jobsToRestore = new List<P360_Archive_Job__c>();
        for (P360_Archive_Job__c job : claimedJobs) {
            if (job.Status__c != 'In Progress') {
                continue;
            }

            Decimal attempts = job.Attempt_Count__c == null ? 0 : job.Attempt_Count__c;
            jobsToRestore.add(
                new P360_Archive_Job__c(
                    Id = job.Id,
                    Status__c = 'Pending',
                    Attempt_Count__c = attempts > 0 ? attempts - 1 : 0,
                    Started_Date__c = null,
                    Lease_Expires_Date__c = null,
                    Next_Attempt_Date__c = null
                )
            );
        }

        if (!jobsToRestore.isEmpty()) {
            update jobsToRestore;
        }
    }

    private P360_Archive_Job__c processJob(P360_Archive_Job__c job) {
        P360_ArchiveRequestDto request;
        try {
            if (adapter == null) {
                adapter = new P360_AdapterFactory().createArchiveAdapter();
            }
            request = buildRequest(job);
            reuseCaseCreatedInBatch(job, request);
            P360_ArchiveResponseDto response = adapter.archive(request);
            if (response == null || response.success != true) {
                throw new P360_ContractException('P360 adapter did not confirm a successful archive.');
            }
            if (response.responsiblePersonSkipped == true) {
                logFailureSafely(job, 'ResponsiblePersonSkipped');
            } else if (job.Archive_Event_Type__c == CASE_RESPONSIBLE_PERSON_EVENT) {
                completedResponsiblePersonUpdates.put(job.Application__c, request.updateCase);
            }
            return new P360_Archive_Job__c(Id = job.Id, Status__c = 'Succeeded');
        } catch (P360_IntegrationException error) {
            P360_Archive_Job__c failure = classifyFailure(job, error);
            String logStatus = failure.Status__c == 'Failed' ? 'RetryScheduled' : 'ManualReview';
            logFailureSafely(job, logStatus);
            return failure;
        } finally {
            rememberCreatedCase(job, request);
        }
    }

    // The access request is read before this batch saves its case number, so reuse a case created earlier in the batch.
    private void reuseCaseCreatedInBatch(P360_Archive_Job__c job, P360_ArchiveRequestDto request) {
        String caseNumber = createdCaseNumbers.get(job.Access_Request__c);
        if (caseNumber != null && request.createCase != null && request.createDocument != null) {
            request.createCase = null;
            request.createDocument.caseNumber = caseNumber;
        }
        if (
            caseNumber != null &&
            request.updateCase != null &&
            String.isBlank(request.updateCase.caseNumber) &&
            String.isBlank(request.updateCase.externalId)
        ) {
            request.updateCase.caseNumber = caseNumber;
        }
    }

    // The adapter sets CreateDocument's case number from the CreateCase result.
    private void rememberCreatedCase(P360_Archive_Job__c job, P360_ArchiveRequestDto request) {
        if (
            job.Access_Request__c != null &&
            request?.createCase != null &&
            String.isNotBlank(request.createDocument?.caseNumber)
        ) {
            createdCaseNumbers.put(job.Access_Request__c, request.createDocument.caseNumber);
        }
    }

    private static P360_ArchiveRequestDto buildRequest(P360_Archive_Job__c job) {
        if (job.Archive_Event_Type__c == APPLICATION_DOCUMENT_EVENT) {
            return new AAREG_ApplicationArchiveRequestBuilder().build(job);
        }
        if (job.Archive_Event_Type__c == DECISION_DOCUMENT_EVENT) {
            return new AAREG_DecisionArchiveRequestBuilder().build(job);
        }
        if (
            job.Archive_Event_Type__c == AGREEMENT_DOCUMENT_EVENT ||
            job.Archive_Event_Type__c == AGREEMENT_TERMINATION_EVENT
        ) {
            return new AAREG_AgreementArchiveRequestBuilder().build(job);
        }
        if (job.Archive_Event_Type__c == CASE_RESPONSIBLE_PERSON_EVENT) {
            return new AAREG_ResponsiblePersonRequestBuilder().build(job);
        }
        P360_ArchiveRequestDto request = new P360_ArchiveRequestDto();
        request.correlationId = job.Correlation_Id__c;
        request.externalId = job.Idempotency_Key__c;
        return request;
    }

    private void logFailureSafely(P360_Archive_Job__c job, String status) {
        try {
            IntegrationLogger.logFailure(
                new IntegrationLogContext('P360', job.Archive_Event_Type__c, status)
                    .withCorrelationId(job.Correlation_Id__c)
            );
        } catch (Exception ignored) {
        }
    }

    private P360_Archive_Job__c classifyFailure(P360_Archive_Job__c job, P360_IntegrationException error) {
        Integer attempts = job.Attempt_Count__c == null ? 1 : job.Attempt_Count__c.intValue();
        String errorCode = error.getTypeName();
        String errorMessage = limitErrorMessage(error.getMessage());

        if (error.isRetryable && attempts < MAX_ATTEMPTS) {
            Integer backoffIndex = Math.min(attempts - 1, BACKOFF_MINUTES_SCHEDULE.size() - 1);
            return new P360_Archive_Job__c(
                Id = job.Id,
                Status__c = 'Failed',
                Last_Error_Code__c = errorCode,
                Last_Error_Message__c = errorMessage,
                Next_Attempt_Date__c = System.now().addMinutes(BACKOFF_MINUTES_SCHEDULE[backoffIndex])
            );
        }

        return new P360_Archive_Job__c(
            Id = job.Id,
            Status__c = 'Manual Review',
            Last_Error_Code__c = errorCode,
            Last_Error_Message__c = errorMessage
        );
    }

    /**
     * Saves P360 case numbers on access requests that have none. Runs in system mode because the processing
     * user has no access to access requests; it writes only the case number of access requests in the batch.
     */
    private without sharing class CreatedCaseWriter {
        void save(Map<Id, String> caseNumberByAccessRequest) {
            if (caseNumberByAccessRequest.isEmpty()) {
                return;
            }
            List<Access_Request__c> updates = new List<Access_Request__c>();
            for (Access_Request__c accessRequest : [
                SELECT Id
                FROM Access_Request__c
                WHERE Id IN :caseNumberByAccessRequest.keySet() AND P360_Case_Number__c = NULL
                WITH SYSTEM_MODE
            ]) {
                updates.add(
                    new Access_Request__c(
                        Id = accessRequest.Id,
                        P360_Case_Number__c = caseNumberByAccessRequest.get(accessRequest.Id)
                    )
                );
            }
            update as system updates;
        }
    }

    /**
     * Reads the current assignment in system mode, limited to applications whose claimed jobs completed an update.
     * The processing user need not have application field access; no application data is exposed to a caller.
     */
    private without sharing class ResponsiblePersonApplicationReader {
        Map<Id, Application__c> byIds(Set<Id> applicationIds) {
            return new Map<Id, Application__c>(
                [
                    SELECT Id, Access_Request__c, CasehandlerOwner__c, AA_CaseHandlerNavIdent__c
                    FROM Application__c
                    WHERE Id IN :applicationIds
                    WITH SYSTEM_MODE
                ]
            );
        }
    }

    private static String limitErrorMessage(String errorMessage) {
        Integer maximumLength = P360_Archive_Job__c.Last_Error_Message__c.getDescribe().getLength();
        return errorMessage != null &&
            errorMessage.length() > maximumLength
            ? errorMessage.substring(0, maximumLength)
            : errorMessage;
    }
}
