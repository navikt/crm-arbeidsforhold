/**
 * Creates and reuses P360 archive jobs at the internal orchestration boundary.
 *
 * @author Kenneth Sørensen
 * @since 2026-09
 * @group P360 Archive Job
 */
public with sharing class P360_ArchiveJobService {
    private static final String APPLICATION_DOCUMENT_EVENT = 'ApplicationDocument';
    private static final String APPLICATION_ATTACHMENT_EVENT = 'ApplicationAttachment';
    private static final String DECISION_DOCUMENT_EVENT = 'DecisionDocument';
    private static final String AGREEMENT_DOCUMENT_EVENT = 'AgreementDocument';
    private static final String AGREEMENT_TERMINATION_EVENT = 'AgreementTermination';
    private static final String CASE_RESPONSIBLE_PERSON_EVENT = 'CaseResponsiblePerson';
    private static final String PENDING_STATUS = 'Pending';

    /**
     * Gets or creates the single archive job for an application document event.
     *
     * @param accessRequestId Related Access_Request__c identifier.
     * @param applicationId Source Application__c identifier.
     * @param correlationId Correlation identifier for the first queued attempt.
     * @return Existing or newly created P360 archive job.
     * @throws P360_ContractException When a required identifier is missing.
     */
    public static P360_Archive_Job__c getOrCreateApplicationDocumentJob(
        Id accessRequestId,
        Id applicationId,
        String correlationId
    ) {
        requireId(accessRequestId, 'Access request id');
        requireId(applicationId, 'Application id');
        if (String.isBlank(correlationId)) {
            throw new P360_ContractException('Correlation id is required for an archive job.');
        }

        String idempotencyKey = P360_IdempotencyKey.forApplicationDocument(applicationId);
        P360_Archive_Job__c existingJob = findByIdempotencyKey(idempotencyKey);
        if (existingJob != null) {
            return existingJob;
        }

        P360_Archive_Job__c archiveJob = new P360_Archive_Job__c(
            Access_Request__c = accessRequestId,
            Application__c = applicationId,
            Archive_Event_Type__c = APPLICATION_DOCUMENT_EVENT,
            Attempt_Count__c = 0,
            Correlation_Id__c = correlationId,
            Idempotency_Key__c = idempotencyKey,
            Queued_Date__c = System.now(),
            Status__c = PENDING_STATUS
        );

        try {
            insert as system archiveJob;
            return archiveJob;
        } catch (DmlException error) {
            if (error.getDmlType(0) == StatusCode.DUPLICATE_VALUE) {
                return findByIdempotencyKey(idempotencyKey);
            }
            throw error;
        }
    }

    /**
     * Gets or creates the single archive job for an application attachment event.
     *
     * @param accessRequestId Related Access_Request__c identifier.
     * @param applicationId Source Application__c identifier.
     * @param contentVersionId Source ContentVersion identifier.
     * @param correlationId Correlation identifier for the first queued attempt.
     * @return Existing or newly created attachment archive job.
     * @throws P360_ContractException When a required identifier is missing.
     */
    public static P360_Archive_Job__c getOrCreateApplicationAttachmentJob(
        Id accessRequestId,
        Id applicationId,
        Id contentVersionId,
        String correlationId
    ) {
        requireId(accessRequestId, 'Access request id');
        requireId(applicationId, 'Application id');
        requireId(contentVersionId, 'Content version id');
        if (String.isBlank(correlationId)) {
            throw new P360_ContractException('Correlation id is required for an archive job.');
        }

        String idempotencyKey = P360_IdempotencyKey.forApplicationAttachment(applicationId, contentVersionId);
        P360_Archive_Job__c existingJob = findByIdempotencyKey(idempotencyKey);
        if (existingJob != null) {
            return existingJob;
        }

        P360_Archive_Job__c archiveJob = new P360_Archive_Job__c(
            Access_Request__c = accessRequestId,
            Application__c = applicationId,
            Archive_Event_Type__c = APPLICATION_ATTACHMENT_EVENT,
            Attempt_Count__c = 0,
            Correlation_Id__c = correlationId,
            Idempotency_Key__c = idempotencyKey,
            Queued_Date__c = System.now(),
            Status__c = PENDING_STATUS
        );

        try {
            insert as system archiveJob;
            return archiveJob;
        } catch (DmlException error) {
            if (error.getDmlType(0) == StatusCode.DUPLICATE_VALUE) {
                return findByIdempotencyKey(idempotencyKey);
            }
            throw error;
        }
    }

    /**
     * Gets or creates the single archive job for a decision document event.
     *
     * @param accessRequestId Related Access_Request__c identifier.
     * @param applicationDecisionId Source Application_Decision__c identifier.
     * @param correlationId Correlation identifier for the first queued attempt.
     * @return Existing or newly created decision document archive job.
     * @throws P360_ContractException When a required identifier is missing.
     */
    public static P360_Archive_Job__c getOrCreateDecisionDocumentJob(
        Id accessRequestId,
        Id applicationDecisionId,
        String correlationId
    ) {
        requireId(accessRequestId, 'Access request id');
        requireId(applicationDecisionId, 'Application decision id');
        if (String.isBlank(correlationId)) {
            throw new P360_ContractException('Correlation id is required for an archive job.');
        }

        String idempotencyKey = P360_IdempotencyKey.forDecisionDocument(applicationDecisionId);
        P360_Archive_Job__c existingJob = findByIdempotencyKey(idempotencyKey);
        if (existingJob != null) {
            return existingJob;
        }

        P360_Archive_Job__c archiveJob = newDecisionDocumentJob(accessRequestId, applicationDecisionId, correlationId);

        try {
            insert as system archiveJob;
            return archiveJob;
        } catch (DmlException error) {
            if (error.getDmlType(0) == StatusCode.DUPLICATE_VALUE) {
                return findByIdempotencyKey(idempotencyKey);
            }
            throw error;
        }
    }

    /**
     * Queues archive jobs for decisions already authorized for release by the archive guard.
     * The unique idempotency key preserves existing jobs, including jobs not visible to the releasing user.
     * Job creation runs in system mode; an unexpected insert failure must not leave a decision released without its job.
     *
     * @param decisions Released decisions with their applications' access request loaded.
     * @throws P360_ContractException If a job cannot be created for a reason other than an existing idempotency key.
     */
    public static void requestDecisionDocumentArchive(List<Application_Decision__c> decisions) {
        List<P360_Archive_Job__c> jobs = new List<P360_Archive_Job__c>();
        for (Application_Decision__c decision : decisions) {
            Id accessRequestId = decision.Application__r?.Access_Request__c;
            if (accessRequestId != null) {
                jobs.add(
                    newDecisionDocumentJob(accessRequestId, decision.Id, DECISION_DOCUMENT_EVENT + ':' + decision.Id)
                );
            }
        }
        if (jobs.isEmpty()) {
            return;
        }
        for (Database.SaveResult result : Database.insert(jobs, false, AccessLevel.SYSTEM_MODE)) {
            for (Database.Error error : result.getErrors()) {
                if (error.getStatusCode() != StatusCode.DUPLICATE_VALUE) {
                    throw new P360_ContractException('Unable to queue decision document archive job.');
                }
            }
        }
    }

    private static P360_Archive_Job__c newDecisionDocumentJob(Id accessRequestId, Id decisionId, String correlationId) {
        return new P360_Archive_Job__c(
            Access_Request__c = accessRequestId,
            Application_Decision__c = decisionId,
            Archive_Event_Type__c = DECISION_DOCUMENT_EVENT,
            Attempt_Count__c = 0,
            Correlation_Id__c = correlationId,
            Idempotency_Key__c = P360_IdempotencyKey.forDecisionDocument(decisionId),
            Queued_Date__c = System.now(),
            Status__c = PENDING_STATUS
        );
    }

    /**
     * Gets or creates the single archive job for an agreement document event.
     *
     * @param accessRequestId Related Access_Request__c identifier.
     * @param agreementId Source Agreement__c identifier.
     * @param correlationId Correlation identifier for the first queued attempt.
     * @return Existing or newly created agreement document archive job.
     * @throws P360_ContractException When a required identifier is missing.
     */
    public static P360_Archive_Job__c getOrCreateAgreementDocumentJob(
        Id accessRequestId,
        Id agreementId,
        String correlationId
    ) {
        requireId(accessRequestId, 'Access request id');
        requireId(agreementId, 'Agreement id');
        if (String.isBlank(correlationId)) {
            throw new P360_ContractException('Correlation id is required for an archive job.');
        }

        String idempotencyKey = P360_IdempotencyKey.forAgreementDocument(agreementId);
        P360_Archive_Job__c existingJob = findByIdempotencyKey(idempotencyKey);
        if (existingJob != null) {
            return existingJob;
        }

        P360_Archive_Job__c archiveJob = new P360_Archive_Job__c(
            Access_Request__c = accessRequestId,
            Agreement__c = agreementId,
            Archive_Event_Type__c = AGREEMENT_DOCUMENT_EVENT,
            Attempt_Count__c = 0,
            Correlation_Id__c = correlationId,
            Idempotency_Key__c = idempotencyKey,
            Queued_Date__c = System.now(),
            Status__c = PENDING_STATUS
        );

        try {
            insert as system archiveJob;
            return archiveJob;
        } catch (DmlException error) {
            if (error.getDmlType(0) == StatusCode.DUPLICATE_VALUE) {
                return findByIdempotencyKey(idempotencyKey);
            }
            throw error;
        }
    }

    /**
     * Queues the application document archive job when an application is submitted.
     * Does nothing while P360 archive processing is disabled. Failures are logged without detail and never
     * block the submission. A repeated submission reuses an open job (Pending, In Progress or Failed with a
     * scheduled retry); a resubmission after a completed job (Succeeded or Manual Review) queues a new job so
     * that a complete new document set is archived.
     *
     * @param accessRequestId Related Access_Request__c identifier.
     * @param applicationId Submitted Application__c identifier.
     * @param snapshotId Immutable submission snapshot record id.
     * @since 2026-12
     */
    public static void requestApplicationArchiveOnSubmit(Id accessRequestId, Id applicationId, Id snapshotId) {
        String correlationId = APPLICATION_DOCUMENT_EVENT + ':' + applicationId;
        try {
            if (!P360_ArchiveProcessingGate.isEnabled()) {
                return;
            }
            requireId(accessRequestId, 'Access request id');
            requireId(applicationId, 'Application id');
            requireId(snapshotId, 'Application submission snapshot id');
            new SubmissionJobQueue().queue(accessRequestId, applicationId, snapshotId);
        } catch (Exception error) {
            try {
                IntegrationLogger.logFailure(
                    new IntegrationLogContext('P360', APPLICATION_DOCUMENT_EVENT, 'EnqueueFailed')
                        .withCorrelationId(correlationId)
                );
            } catch (Exception ignored) {
            }
        }
    }

    /**
     * Queues one agreement document archive job per new agreement linked to an access request.
     * Does nothing while P360 archive processing is disabled. Caseworkers who create agreements have no access to
     * archive jobs, so the jobs are inserted in system mode. Duplicate jobs are ignored, and other failures are
     * logged without detail and never block the agreement.
     *
     * @param agreements Newly inserted agreements.
     * @since 2026-11
     */
    public static void requestAgreementArchiveOnCreate(List<Agreement__c> agreements) {
        queueAgreementJobs(agreements, AGREEMENT_DOCUMENT_EVENT);
    }

    /**
     * Queues one termination archive job per ended agreement linked to an access request, with the same gate,
     * system-mode insert, duplicate handling and non-blocking failure logging as
     * {@link #requestAgreementArchiveOnCreate(List)}. An agreement has at most one termination job.
     *
     * @param agreements Agreements whose status has just changed to Deactivated.
     * @since 2026-12
     */
    public static void requestAgreementTerminationArchive(List<Agreement__c> agreements) {
        queueAgreementJobs(agreements, AGREEMENT_TERMINATION_EVENT);
    }

    private static void queueAgreementJobs(List<Agreement__c> agreements, String eventType) {
        try {
            if (agreements == null || agreements.isEmpty() || !P360_ArchiveProcessingGate.isEnabled()) {
                return;
            }
            List<P360_Archive_Job__c> archiveJobs = new List<P360_Archive_Job__c>();
            for (Agreement__c agreement : agreements) {
                if (agreement.Id == null || agreement.Access_Request__c == null) {
                    continue;
                }
                archiveJobs.add(
                    new P360_Archive_Job__c(
                        Access_Request__c = agreement.Access_Request__c,
                        Agreement__c = agreement.Id,
                        Archive_Event_Type__c = eventType,
                        Attempt_Count__c = 0,
                        Correlation_Id__c = eventType + ':' + agreement.Id,
                        Idempotency_Key__c = eventType == AGREEMENT_TERMINATION_EVENT
                            ? P360_IdempotencyKey.forAgreementTermination(agreement.Id)
                            : P360_IdempotencyKey.forAgreementDocument(agreement.Id),
                        Queued_Date__c = System.now(),
                        Status__c = PENDING_STATUS
                    )
                );
            }
            if (archiveJobs.isEmpty()) {
                return;
            }
            for (Database.SaveResult result : Database.insert(archiveJobs, false, AccessLevel.SYSTEM_MODE)) {
                if (!result.isSuccess() && !isDuplicate(result)) {
                    logEnqueueFailure(eventType);
                }
            }
        } catch (Exception error) {
            logEnqueueFailure(eventType);
        }
    }

    /**
     * Queues an update of the P360 case's responsible person for applications whose caseworker has changed.
     * The job reads the current caseworker when it runs, so a change joins an update that is still waiting
     * (Pending or Failed). An update that is running or finished may already have read the previous caseworker, so
     * the change gets a new job. Does nothing while P360 archive processing is disabled. Caseworkers have no access to
     * archive jobs, so the lookup and insert run in system mode; failures are logged without detail and never block
     * the application.
     *
     * @param applications Applications whose `CasehandlerOwner__c` has just changed and that have an access request.
     * @since 2026-12
     */
    public static void requestCaseResponsiblePersonUpdate(List<Application__c> applications) {
        try {
            if (applications == null || applications.isEmpty() || !P360_ArchiveProcessingGate.isEnabled()) {
                return;
            }
            List<P360_Archive_Job__c> archiveJobs = new ResponsiblePersonJobQueue().newJobs(applications);
            if (archiveJobs.isEmpty()) {
                return;
            }
            for (Database.SaveResult result : Database.insert(archiveJobs, false, AccessLevel.SYSTEM_MODE)) {
                if (!result.isSuccess() && !isDuplicate(result)) {
                    logEnqueueFailure(CASE_RESPONSIBLE_PERSON_EVENT);
                }
            }
        } catch (Exception error) {
            logEnqueueFailure(CASE_RESPONSIBLE_PERSON_EVENT);
        }
    }

    /**
     * Reads existing responsible-person jobs without sharing, because caseworkers cannot see archive jobs.
     * Only server-derived identifiers are used and no job data is returned to the caller.
     */
    private without sharing class ResponsiblePersonJobQueue {
        List<P360_Archive_Job__c> newJobs(List<Application__c> applications) {
            Map<Id, Application__c> applicationById = new Map<Id, Application__c>();
            for (Application__c application : applications) {
                if (application.Id != null && application.Access_Request__c != null) {
                    applicationById.put(application.Id, application);
                }
            }
            Map<Id, Integer> jobCountByApplication = new Map<Id, Integer>();
            Set<Id> applicationsWithWaitingJob = new Set<Id>();
            for (P360_Archive_Job__c existingJob : [
                SELECT Application__c, Status__c
                FROM P360_Archive_Job__c
                WHERE
                    Application__c IN :applicationById.keySet()
                    AND Archive_Event_Type__c = :CASE_RESPONSIBLE_PERSON_EVENT
                WITH SYSTEM_MODE
            ]) {
                Integer count = jobCountByApplication.get(existingJob.Application__c);
                jobCountByApplication.put(existingJob.Application__c, count == null ? 1 : count + 1);
                if (existingJob.Status__c == PENDING_STATUS || existingJob.Status__c == 'Failed') {
                    applicationsWithWaitingJob.add(existingJob.Application__c);
                }
            }
            List<P360_Archive_Job__c> archiveJobs = new List<P360_Archive_Job__c>();
            for (Application__c application : applicationById.values()) {
                if (applicationsWithWaitingJob.contains(application.Id)) {
                    continue;
                }
                Integer previousJobs = jobCountByApplication.get(application.Id);
                archiveJobs.add(
                    new P360_Archive_Job__c(
                        Access_Request__c = application.Access_Request__c,
                        Application__c = application.Id,
                        Archive_Event_Type__c = CASE_RESPONSIBLE_PERSON_EVENT,
                        Attempt_Count__c = 0,
                        Correlation_Id__c = CASE_RESPONSIBLE_PERSON_EVENT + ':' + application.Id,
                        Idempotency_Key__c = P360_IdempotencyKey.forCaseResponsiblePerson(
                            application.Id,
                            (previousJobs == null ? 0 : previousJobs) + 1
                        ),
                        Queued_Date__c = System.now(),
                        Status__c = PENDING_STATUS
                    )
                );
            }
            return archiveJobs;
        }
    }

    private static Boolean isDuplicate(Database.SaveResult result) {
        for (Database.Error error : result.getErrors()) {
            if (error.getStatusCode() == StatusCode.DUPLICATE_VALUE) {
                return true;
            }
        }
        return false;
    }

    private static void logEnqueueFailure(String eventType) {
        try {
            IntegrationLogger.logFailure(new IntegrationLogContext('P360', eventType, 'EnqueueFailed'));
        } catch (Exception ignored) {
        }
    }

    /**
     * Submissions run as the applicant, who cannot see archive jobs created for colleagues in the same
     * organisation. Job lookup therefore runs without sharing so that a resubmission never collides silently
     * with an invisible existing job. Applicants have no object or field access to archive jobs, so the lookup and
     * insert run in system mode. Only server-derived identifiers are used and no job data is returned.
     */
    private without sharing class SubmissionJobQueue {
        void queue(Id accessRequestId, Id applicationId, Id snapshotId) {
            List<P360_Archive_Job__c> existingJobs = [
                SELECT Id, Status__c, Submission_Snapshot_Id__c
                FROM P360_Archive_Job__c
                WHERE Application__c = :applicationId AND Archive_Event_Type__c = :APPLICATION_DOCUMENT_EVENT
                WITH SYSTEM_MODE
            ];
            for (P360_Archive_Job__c existingJob : existingJobs) {
                if (existingJob.Submission_Snapshot_Id__c == String.valueOf(snapshotId)) {
                    return;
                }
            }

            Integer submissionNumber = existingJobs.size() + 1;
            String idempotencyKey = P360_IdempotencyKey.forApplicationDocumentSubmission(
                applicationId,
                submissionNumber
            );
            String correlationId = APPLICATION_DOCUMENT_EVENT + ':' + applicationId;
            if (submissionNumber > 1) {
                correlationId += ':' + submissionNumber;
            }
            P360_Archive_Job__c archiveJob = new P360_Archive_Job__c(
                Access_Request__c = accessRequestId,
                Application__c = applicationId,
                Archive_Event_Type__c = APPLICATION_DOCUMENT_EVENT,
                Attempt_Count__c = 0,
                Correlation_Id__c = correlationId,
                Idempotency_Key__c = idempotencyKey,
                Queued_Date__c = System.now(),
                Submission_Snapshot_Id__c = String.valueOf(snapshotId),
                Status__c = PENDING_STATUS
            );
            Database.SaveResult result = Database.insert(archiveJob, false, AccessLevel.SYSTEM_MODE);
            if (!result.isSuccess() && !isDuplicate(result)) {
                throw new P360_ContractException('Application archive job could not be queued.');
            }
        }

        private Boolean isDuplicate(Database.SaveResult result) {
            for (Database.Error error : result.getErrors()) {
                if (error.getStatusCode() == StatusCode.DUPLICATE_VALUE) {
                    return true;
                }
            }
            return false;
        }
    }

    private static P360_Archive_Job__c findByIdempotencyKey(String idempotencyKey) {
        return new IdempotentJobLookup().find(idempotencyKey);
    }

    /**
     * Jobs are queued from triggers run by caseworkers, who have no access to archive jobs and may not see jobs
     * created by colleagues. The lookup therefore runs without sharing in system mode, so an existing job is
     * always reused instead of colliding with the idempotency key.
     */
    private without sharing class IdempotentJobLookup {
        P360_Archive_Job__c find(String idempotencyKey) {
            List<P360_Archive_Job__c> jobs = [
                SELECT
                    Access_Request__c,
                    Application__c,
                    Archive_Event_Type__c,
                    Attempt_Count__c,
                    Correlation_Id__c,
                    Idempotency_Key__c,
                    Queued_Date__c,
                    Status__c
                FROM P360_Archive_Job__c
                WHERE Idempotency_Key__c = :idempotencyKey
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            return jobs.isEmpty() ? null : jobs[0];
        }
    }

    private static void requireId(Id value, String fieldName) {
        if (value == null) {
            throw new P360_ContractException(fieldName + ' is required for an archive job.');
        }
    }
}
