/**
 * Queues P360 migration archive jobs for applications, decisions, agreements and terminations that existed before
 * P360 archiving was switched on.
 *
 * Each chain is an access request with at least one submitted application. Its jobs get a sequence key
 * `firstSubmission|accessRequest|eventDate|rank|record`, so the claim service archives chains in the order their
 * first application came in, and the events within a chain by date. Jobs use the same idempotency keys as live
 * archiving: running the batch again creates no duplicates, and an open live job for the same event joins the
 * migration sequence instead. Finished live jobs are left as they are.
 *
 * The batch only creates jobs and does not depend on the archive processing flag. It runs without sharing in
 * system mode because it is an operator task over all records. The runbook entry requires archive-job creation
 * access; the Admin entry uses the dedicated Full admin permission without granting direct job creation access.
 * Each queued batch captures the exclusive cutoff and refuses to process with a changed cutoff.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Archive Job
 * @see P360_ArchiveJobClaimService
 */
public without sharing class P360_MigrationEnqueueBatch implements Database.Batchable<SObject> {
    /** Number of access requests handled per batch transaction by {@link #run()}. */
    public static final Integer DEFAULT_SCOPE_SIZE = 50;

    private static final String APPLICATION_DOCUMENT_EVENT = 'ApplicationDocument';
    private static final String DECISION_DOCUMENT_EVENT = 'DecisionDocument';
    private static final String AGREEMENT_DOCUMENT_EVENT = 'AgreementDocument';
    private static final String AGREEMENT_TERMINATION_EVENT = 'AgreementTermination';
    private static final String PENDING_STATUS = 'Pending';
    private static final String SUCCEEDED_STATUS = 'Succeeded';
    private static final String DEACTIVATED_AGREEMENT_STATUS = 'Deactivated';
    private static final Set<String> FINISHED_DECISION_STATUSES = new Set<String>{ 'Completed', 'Archived', 'Closed' };
    private static final Set<String> ACTIVE_BATCH_STATUSES = new Set<String>{
        'Holding',
        'Queued',
        'Preparing',
        'Processing'
    };
    private static final String MIGRATION_ADMIN_GROUP = 'AAREG_Admin_Full';
    private static final String MIGRATION_PERMISSION = 'AAREG_Migration_Run';
    private Boolean startedFromAdmin = false;
    private Date queuedCutoff;

    /** Safe, operator-facing refusal to start a migration. */
    public class MigrationStartException extends Exception {
    }

    /**
     * Starts the migration batch with {@link #DEFAULT_SCOPE_SIZE} access requests per transaction.
     *
     * @return Id of the started AsyncApexJob.
     * @throws P360_ContractException When the running user cannot create P360 archive jobs or the cutoff is unset.
     * @throws MigrationStartException When another migration batch is active.
     */
    public static Id run() {
        requireCreatePermission();
        P360_Integration_Setting__c config = lockMigrationSettings();
        if (config?.Migration_Cutoff__c == null) {
            throw new P360_ContractException('A P360 migration cutoff date must be configured before the batch runs.');
        }
        requireNoActiveBatch();
        return enqueue(config.Migration_Cutoff__c, false);
    }

    /**
     * Checks the effective permission and active Full admin group assignment for the current user.
     *
     * @return True for a Full admin authorised to request migration.
     */
    public static Boolean hasAdminPermission() {
        if (!FeatureManagement.checkPermission(MIGRATION_PERMISSION)) {
            return false;
        }
        Id userId = UserInfo.getUserId();
        Datetime now = System.now();
        return ![
                SELECT Id
                FROM PermissionSetAssignment
                WHERE
                    AssigneeId = :userId
                    AND PermissionSetGroup.DeveloperName = :MIGRATION_ADMIN_GROUP
                    AND (ExpirationDate = NULL
                    OR ExpirationDate > :now)
                WITH SYSTEM_MODE
                LIMIT 1
            ]
            .isEmpty();
    }

    /**
     * Queues an authorised and confirmed Admin migration, and records the audit in the same transaction.
     *
     * @param confirmedCutoff Exclusive cutoff the operator confirmed in the app.
     * @return Id of the queued batch.
     * @throws MigrationStartException If permission, confirmation, configuration or availability checks fail.
     */
    public static Id runFromAdmin(Date confirmedCutoff) {
        if (!AAREG_AdminP360CenterController.isEnabled() || !hasAdminPermission()) {
            throw new MigrationStartException('Du har ikkje tilgang til å starte P360-migrering.');
        }
        if (confirmedCutoff == null) {
            throw new MigrationStartException('Du må stadfeste migreringsgrensa før du kan starte.');
        }
        P360_Integration_Setting__c config = lockMigrationSettings();
        if (config?.Migration_Completed__c == true) {
            throw new MigrationStartException('P360-migreringa er markert som fullført.');
        }
        if (config?.Migration_Cutoff__c == null || config.Migration_Cutoff__c != confirmedCutoff) {
            throw new MigrationStartException('Migreringsgrensa manglar eller er endra. Last sida på nytt.');
        }
        requireNoActiveBatch();
        Savepoint beforeEnqueue = Database.setSavepoint();
        try {
            Id jobId = enqueue(confirmedCutoff, true);
            insert as system new Application_Log__c(
                Application_Domain__c = 'AAREG',
                Category__c = 'AAREG_P360_Migration',
                Source_Class__c = 'P360_MigrationEnqueueBatch',
                Log_Level__c = 'Info',
                Log_Message__c = 'P360 migration batch queued from Arbeidsforhold Admin.',
                Pay_Load__c = JSON.serialize(
                    new Map<String, Object>{
                        'action' => 'StartMigration',
                        'jobId' => jobId,
                        'cutoff' => confirmedCutoff,
                        'outcome' => 'Queued'
                    }
                )
            );
            return jobId;
        } catch (Exception error) {
            Database.rollback(beforeEnqueue);
            throw error;
        }
    }

    private static P360_Integration_Setting__c lockMigrationSettings() {
        // Both entry points serialize enqueueing against the same existing org-default row.
        Id orgId = UserInfo.getOrganizationId();
        List<P360_Integration_Setting__c> settings = [
            SELECT Migration_Cutoff__c, Migration_Completed__c
            FROM P360_Integration_Setting__c
            WHERE SetupOwnerId = :orgId
            WITH SYSTEM_MODE
            LIMIT 1
            FOR UPDATE
        ];
        return settings.isEmpty() ? null : settings[0];
    }

    private static void requireNoActiveBatch() {
        if (
            ![
                    SELECT Id
                    FROM AsyncApexJob
                    WHERE
                        ApexClass.Name = 'P360_MigrationEnqueueBatch'
                        AND JobType = 'BatchApex'
                        AND Status IN :ACTIVE_BATCH_STATUSES
                    WITH SYSTEM_MODE
                    LIMIT 1
                ]
                .isEmpty()
        ) {
            throw new MigrationStartException('Ein P360-migreringsbatch køyrer allereie eller ligg i kø.');
        }
    }

    private static Id enqueue(Date cutoff, Boolean fromAdmin) {
        P360_MigrationEnqueueBatch batch = new P360_MigrationEnqueueBatch();
        batch.queuedCutoff = cutoff;
        batch.startedFromAdmin = fromAdmin;
        return Database.executeBatch(batch, DEFAULT_SCOPE_SIZE);
    }

    /**
     * Selects access requests with at least one application submitted before the configured migration cutoff.
     *
     * @param context Batch context supplied by the platform.
     * @return Query locator over the access requests to migrate.
     * @throws P360_ContractException When the running user cannot create P360 archive jobs or the cutoff is unset.
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        Date cutoff = validatedBatchCutoff();
        return Database.getQueryLocator(
            'SELECT Id FROM Access_Request__c WHERE Id IN (SELECT Access_Request__c FROM Application__c ' +
                'WHERE Status__c != \'Draft\' AND ApplicationSubmittedDate__c < ' +
                String.valueOf(cutoff) +
                ')',
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * Queues the migration jobs for one scope of access requests.
     *
     * @param context Batch context supplied by the platform; may be null when called directly.
     * @param scope Access requests to migrate.
     * @throws P360_ContractException When the running user cannot create P360 archive jobs, the cutoff is unset, or a
     *         job cannot be saved for a reason other than an existing job.
     */
    public void execute(Database.BatchableContext context, List<Access_Request__c> scope) {
        Date cutoff = validatedBatchCutoff();
        Set<Id> chainIds = new Map<Id, Access_Request__c>(scope).keySet();
        Map<String, P360_Archive_Job__c> jobsByKey = new Map<String, P360_Archive_Job__c>();
        Map<Id, Date> firstSubmissionByChain = addApplicationJobs(chainIds, jobsByKey, cutoff);
        addDecisionJobs(firstSubmissionByChain, jobsByKey, cutoff);
        addAgreementJobs(firstSubmissionByChain, jobsByKey, cutoff);
        saveJobs(jobsByKey);
    }

    /**
     * Required by {@link Database.Batchable}; the jobs are processed by the archive scheduler.
     *
     * @param context Batch context supplied by the platform.
     */
    public void finish(Database.BatchableContext context) {
    }

    private Map<Id, Date> addApplicationJobs(
        Set<Id> chainIds,
        Map<String, P360_Archive_Job__c> jobsByKey,
        Date cutoff
    ) {
        List<Application__c> applications = [
            SELECT Id, Access_Request__c, ApplicationSubmittedDate__c
            FROM Application__c
            WHERE Access_Request__c IN :chainIds AND Status__c != 'Draft' AND ApplicationSubmittedDate__c < :cutoff
            WITH SYSTEM_MODE
        ];
        Map<Id, Date> firstSubmissionByChain = new Map<Id, Date>();
        for (Application__c application : applications) {
            Date first = firstSubmissionByChain.get(application.Access_Request__c);
            if (first == null || application.ApplicationSubmittedDate__c < first) {
                firstSubmissionByChain.put(application.Access_Request__c, application.ApplicationSubmittedDate__c);
            }
        }
        for (Application__c application : applications) {
            P360_Archive_Job__c job = newJob(
                firstSubmissionByChain,
                application.Access_Request__c,
                APPLICATION_DOCUMENT_EVENT,
                application.Id,
                application.ApplicationSubmittedDate__c,
                1
            );
            job.Application__c = application.Id;
            job.Idempotency_Key__c = P360_IdempotencyKey.forApplicationDocumentSubmission(application.Id, 1);
            jobsByKey.put(job.Idempotency_Key__c, job);
        }
        return firstSubmissionByChain;
    }

    private void addDecisionJobs(
        Map<Id, Date> firstSubmissionByChain,
        Map<String, P360_Archive_Job__c> jobsByKey,
        Date cutoff
    ) {
        if (firstSubmissionByChain.isEmpty()) {
            return;
        }
        Set<Id> migrationChainIds = firstSubmissionByChain.keySet();
        DateTime cutoffBoundary = DateTime.newInstance(cutoff, Time.newInstance(0, 0, 0, 0));
        for (Application_Decision__c decision : [
            SELECT Id, Application__r.Access_Request__c, Decision_date__c, CreatedDate
            FROM Application_Decision__c
            WHERE
                Application__r.Access_Request__c IN :migrationChainIds
                AND Process_status__c IN :FINISHED_DECISION_STATUSES
                AND Application__r.Status__c != 'Draft'
                AND Application__r.ApplicationSubmittedDate__c < :cutoff
                AND (Decision_date__c < :cutoff
                OR (Decision_date__c = NULL
                AND CreatedDate < :cutoffBoundary))
            WITH SYSTEM_MODE
        ]) {
            Date eventDate = decision.Decision_date__c != null
                ? decision.Decision_date__c
                : decision.CreatedDate.date();
            P360_Archive_Job__c job = newJob(
                firstSubmissionByChain,
                decision.Application__r.Access_Request__c,
                DECISION_DOCUMENT_EVENT,
                decision.Id,
                eventDate,
                2
            );
            job.Application_Decision__c = decision.Id;
            job.Idempotency_Key__c = P360_IdempotencyKey.forDecisionDocument(decision.Id);
            jobsByKey.put(job.Idempotency_Key__c, job);
        }
    }

    private void addAgreementJobs(
        Map<Id, Date> firstSubmissionByChain,
        Map<String, P360_Archive_Job__c> jobsByKey,
        Date cutoff
    ) {
        if (firstSubmissionByChain.isEmpty()) {
            return;
        }
        Set<Id> migrationChainIds = firstSubmissionByChain.keySet();
        DateTime cutoffBoundary = DateTime.newInstance(cutoff, Time.newInstance(0, 0, 0, 0));
        for (Agreement__c agreement : [
            SELECT
                Id,
                Access_Request__c,
                Status__c,
                lastRevisionDate__c,
                AA_ConfirmedAgreementCancellationDate__c,
                CreatedDate,
                LastModifiedDate
            FROM Agreement__c
            WHERE
                Access_Request__c IN :migrationChainIds
                AND (lastRevisionDate__c < :cutoff
                OR (lastRevisionDate__c = NULL
                AND CreatedDate < :cutoffBoundary)
                OR (Status__c = :DEACTIVATED_AGREEMENT_STATUS
                AND (AA_ConfirmedAgreementCancellationDate__c < :cutoff
                OR (AA_ConfirmedAgreementCancellationDate__c = NULL
                AND LastModifiedDate < :cutoffBoundary))))
            WITH SYSTEM_MODE
        ]) {
            Date agreementDate = agreement.lastRevisionDate__c != null
                ? agreement.lastRevisionDate__c
                : agreement.CreatedDate.date();
            if (agreementDate < cutoff) {
                P360_Archive_Job__c documentJob = newJob(
                    firstSubmissionByChain,
                    agreement.Access_Request__c,
                    AGREEMENT_DOCUMENT_EVENT,
                    agreement.Id,
                    agreementDate,
                    3
                );
                documentJob.Agreement__c = agreement.Id;
                documentJob.Idempotency_Key__c = P360_IdempotencyKey.forAgreementDocument(agreement.Id);
                jobsByKey.put(documentJob.Idempotency_Key__c, documentJob);
            }

            if (agreement.Status__c != DEACTIVATED_AGREEMENT_STATUS) {
                continue;
            }
            Date terminationDate = agreement.AA_ConfirmedAgreementCancellationDate__c != null
                ? agreement.AA_ConfirmedAgreementCancellationDate__c
                : agreement.LastModifiedDate.date();
            if (terminationDate >= cutoff) {
                continue;
            }
            P360_Archive_Job__c terminationJob = newJob(
                firstSubmissionByChain,
                agreement.Access_Request__c,
                AGREEMENT_TERMINATION_EVENT,
                agreement.Id,
                terminationDate,
                4
            );
            terminationJob.Agreement__c = agreement.Id;
            terminationJob.Idempotency_Key__c = P360_IdempotencyKey.forAgreementTermination(agreement.Id);
            jobsByKey.put(terminationJob.Idempotency_Key__c, terminationJob);
        }
    }

    private P360_Archive_Job__c newJob(
        Map<Id, Date> firstSubmissionByChain,
        Id accessRequestId,
        String eventType,
        Id sourceId,
        Date eventDate,
        Integer rank
    ) {
        return new P360_Archive_Job__c(
            Access_Request__c = accessRequestId,
            Archive_Event_Type__c = eventType,
            Attempt_Count__c = 0,
            Correlation_Id__c = eventType + ':' + sourceId,
            Is_Migration__c = true,
            Queued_Date__c = System.now(),
            Sequence_Key__c = String.join(
                new List<String>{
                    formatDate(firstSubmissionByChain.get(accessRequestId)),
                    accessRequestId,
                    formatDate(eventDate),
                    String.valueOf(rank),
                    sourceId
                },
                '|'
            ),
            Status__c = PENDING_STATUS
        );
    }

    private static String formatDate(Date value) {
        return String.valueOf(value).remove('-');
    }

    private static void requireCreatePermission() {
        if (!Schema.SObjectType.P360_Archive_Job__c.isCreateable()) {
            throw new P360_ContractException('The running user cannot create P360 archive jobs.');
        }
    }

    private Date validatedBatchCutoff() {
        if (startedFromAdmin) {
            if (!hasAdminPermission()) {
                throw new P360_ContractException('The migration operator no longer has Full admin migration access.');
            }
        } else {
            requireCreatePermission();
        }
        P360_Integration_Setting__c settings = P360_Integration_Setting__c.getOrgDefaults();
        if (settings == null || settings.Migration_Cutoff__c == null) {
            throw new P360_ContractException('A P360 migration cutoff date must be configured before the batch runs.');
        }
        if (queuedCutoff != null && settings.Migration_Cutoff__c != queuedCutoff) {
            throw new P360_ContractException('The P360 migration cutoff changed after the batch was queued.');
        }
        if (startedFromAdmin && settings.Migration_Completed__c == true) {
            throw new P360_ContractException('P360 migration was marked completed after the batch was queued.');
        }
        return settings.Migration_Cutoff__c;
    }

    private void saveJobs(Map<String, P360_Archive_Job__c> jobsByKey) {
        if (jobsByKey.isEmpty()) {
            return;
        }
        List<P360_Archive_Job__c> jobs = jobsByKey.values();
        Set<String> existingKeys = new Set<String>();
        List<Database.SaveResult> results = Database.insert(jobs, false, AccessLevel.SYSTEM_MODE);
        for (Integer index = 0; index < results.size(); index++) {
            if (results[index].isSuccess()) {
                continue;
            }
            Database.Error error = results[index].getErrors()[0];
            if (error.getStatusCode() != StatusCode.DUPLICATE_VALUE) {
                throw new P360_ContractException('A P360 migration job could not be queued: ' + error.getStatusCode());
            }
            existingKeys.add(jobs[index].Idempotency_Key__c);
        }
        adoptOpenLiveJobs(existingKeys, jobsByKey);
    }

    private void adoptOpenLiveJobs(Set<String> existingKeys, Map<String, P360_Archive_Job__c> jobsByKey) {
        if (existingKeys.isEmpty()) {
            return;
        }
        List<P360_Archive_Job__c> adoptedJobs = new List<P360_Archive_Job__c>();
        for (P360_Archive_Job__c existing : [
            SELECT Id, Idempotency_Key__c
            FROM P360_Archive_Job__c
            WHERE
                Idempotency_Key__c IN :existingKeys
                AND Is_Migration__c = FALSE
                AND Status__c != :SUCCEEDED_STATUS
                AND Sequence_Key__c = NULL
            WITH SYSTEM_MODE
        ]) {
            adoptedJobs.add(
                new P360_Archive_Job__c(
                    Id = existing.Id,
                    Is_Migration__c = true,
                    Sequence_Key__c = jobsByKey.get(existing.Idempotency_Key__c).Sequence_Key__c
                )
            );
        }
        update as system adoptedJobs;
    }
}
