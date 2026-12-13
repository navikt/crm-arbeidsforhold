/**
 * Stores customer letter copies after the transaction that created or changed the source record, so a failing copy
 * never blocks a submission or an agreement change. Rendering a Visualforce PDF counts as a callout, so the job
 * allows callouts. It runs as the user who enqueued it, and stores at most {@link #copiesPerJob} copies before it
 * enqueues the rest as a new job. Nothing is enqueued or stored while {@link AAREG_CustomerLetterCopyGate} is off.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 * @see AAREG_CustomerLetterCopyService
 */
public with sharing class AAREG_CustomerLetterCopyJob implements Queueable, Database.AllowsCallouts {
    /** Maximum number of copies stored by one job. */
    @TestVisible
    private static Integer copiesPerJob = 10;
    /** Test-only switch for exercising the queueable-limit fallback. */
    @TestVisible
    private static Boolean simulateQueueableLimit = false;
    private static final String DEACTIVATED = 'Deactivated';

    private final AAREG_LetterDocuments.Kind letterKind;
    private final List<Id> recordIds;
    private final Map<Id, Id> snapshotIdsByRecordId;
    private final String fallbackCopyKey;
    private final Boolean generalCopy;

    private AAREG_CustomerLetterCopyJob(
        AAREG_LetterDocuments.Kind letterKind,
        List<Id> recordIds,
        Map<Id, Id> snapshotIdsByRecordId,
        String fallbackCopyKey,
        Boolean generalCopy
    ) {
        this.letterKind = letterKind;
        this.recordIds = recordIds;
        this.snapshotIdsByRecordId = new Map<Id, Id>(snapshotIdsByRecordId);
        this.fallbackCopyKey = fallbackCopyKey;
        this.generalCopy = generalCopy;
    }

    /**
     * Enqueues customer copies of a letter kind. Never throws.
     *
     * @param letterKind `APPLICATION`, `AGREEMENT` or `AGREEMENT_TERMINATION`.
     * @param recordIds Application__c ids for application letters, Agreement__c ids for the others.
     * @return True when a job was enqueued; false while customer letters are switched off.
     */
    public static Boolean enqueue(AAREG_LetterDocuments.Kind letterKind, Set<Id> recordIds) {
        return enqueue(letterKind, recordIds, new Map<Id, Id>(), null, true);
    }

    /**
     * Records the copy key and requests the customer copy when customer copies are enabled. Call only from the
     * submission transaction after updating the application as the applicant. The internal field is written in
     * system mode without bypassing record sharing, and is not writable by applicants. Never throws.
     *
     * @param applicationId Submitted Application__c id, already locked by the submission update.
     * @param snapshotId This submission's snapshot id, or `null` when there is no snapshot.
     */
    public static void requestApplicationSubmissionCopy(Id applicationId, Id snapshotId) {
        if (applicationId == null || !AAREG_CustomerLetterCopyGate.isEnabled()) {
            return;
        }
        String fallbackKey = snapshotId == null ? EncodingUtil.convertToHex(Crypto.generateAesKey(128)) : null;
        Savepoint beforeCopyRequest = null;
        try {
            beforeCopyRequest = Database.setSavepoint();
            update as system new Application__c(
                Id = applicationId,
                LatestSubmissionCopyKey__c = snapshotId == null ? fallbackKey : String.valueOf(snapshotId)
            );
            Database.releaseSavepoint(beforeCopyRequest);
        } catch (Exception error) {
            if (beforeCopyRequest != null) {
                Database.rollback(beforeCopyRequest);
                Database.releaseSavepoint(beforeCopyRequest);
            }
            log('Customer letter copy request could not be recorded for ' + applicationId + ': ' + error.getMessage());
            return;
        }
        enqueueApplicationSubmission(applicationId, snapshotId, fallbackKey);
    }

    /**
     * Enqueues the customer PDF copy of a submitted application from the immutable submission snapshot. Without a
     * snapshot, for example when it could not be created, the copy is rendered from the current application instead.
     * Superseded jobs are skipped. New submissions should use {@link #requestApplicationSubmissionCopy} to
     * register the copy source before enqueuing.
     *
     * @param applicationId Submitted Application__c id.
     * @param snapshotId Application_Submission_Snapshot__c id, or `null` to render the current application.
     * @return True when a job was enqueued; false when the copy gate is off or the application id is missing.
     */
    public static Boolean enqueueApplicationSubmission(Id applicationId, Id snapshotId) {
        return enqueueApplicationSubmission(applicationId, snapshotId, null);
    }

    private static Boolean enqueueApplicationSubmission(Id applicationId, Id snapshotId, String fallbackCopyKey) {
        if (applicationId == null) {
            return false;
        }
        Map<Id, Id> snapshotIdsByRecordId = new Map<Id, Id>();
        if (snapshotId != null) {
            snapshotIdsByRecordId.put(applicationId, snapshotId);
        }
        return enqueue(
            AAREG_LetterDocuments.Kind.APPLICATION,
            new Set<Id>{ applicationId },
            snapshotIdsByRecordId,
            fallbackCopyKey,
            false
        );
    }

    private static Boolean enqueue(
        AAREG_LetterDocuments.Kind letterKind,
        Set<Id> recordIds,
        Map<Id, Id> snapshotIdsByRecordId,
        String fallbackCopyKey,
        Boolean generalCopy
    ) {
        try {
            if (
                letterKind == null ||
                recordIds == null ||
                recordIds.isEmpty() ||
                !AAREG_CustomerLetterCopyGate.isEnabled()
            ) {
                return false;
            }
            if (simulateQueueableLimit || Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
                log('Customer letter copies skipped: queueable limit reached for ' + recordIds);
                return false;
            }
            System.enqueueJob(
                new AAREG_CustomerLetterCopyJob(
                    letterKind,
                    new List<Id>(recordIds),
                    snapshotIdsByRecordId,
                    fallbackCopyKey,
                    generalCopy
                )
            );
            return true;
        } catch (Exception error) {
            log('Customer letter copies could not be enqueued for ' + recordIds + ': ' + error.getMessage());
            return false;
        }
    }

    /**
     * Enqueues agreement copies for new agreements, and termination copies for agreements that were just deactivated.
     * Never throws.
     *
     * @param agreements Inserted or updated agreements.
     * @param previousAgreements Agreements before the update, by id, or `null` after insert.
     */
    public static void requestAgreementCopies(List<Agreement__c> agreements, Map<Id, Agreement__c> previousAgreements) {
        Set<Id> recordIds = new Set<Id>();
        for (Agreement__c agreement : agreements) {
            Agreement__c previous = previousAgreements?.get(agreement.Id);
            if (
                previousAgreements == null || (agreement.Status__c == DEACTIVATED && previous?.Status__c != DEACTIVATED)
            ) {
                recordIds.add(agreement.Id);
            }
        }
        enqueue(
            previousAgreements == null
                ? AAREG_LetterDocuments.Kind.AGREEMENT
                : AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION,
            recordIds
        );
    }

    /**
     * Renders all copies first, because rendering counts as a callout and cannot follow DML, then stores them.
     * Copies from superseded submissions are not stored. Errors are logged per record and not rethrown.
     *
     * @param context Queueable context.
     */
    public void execute(QueueableContext context) {
        if (!AAREG_CustomerLetterCopyGate.isEnabled()) {
            return;
        }
        Integer count = Math.min(copiesPerJob, recordIds.size());
        Map<Id, String> problems = new Map<Id, String>();
        Map<Id, AAREG_CustomerLetterCopyService.RenderedCopy> rendered = new Map<Id, AAREG_CustomerLetterCopyService.RenderedCopy>();
        for (Integer index = 0; index < count; index++) {
            Id recordId = recordIds[index];
            try {
                Id snapshotId = snapshotIdsByRecordId.get(recordId);
                rendered.put(
                    recordId,
                    snapshotId == null
                        ? AAREG_CustomerLetterCopyService.render(letterKind, recordId)
                        : AAREG_CustomerLetterCopyService.renderApplicationSubmissionSnapshot(recordId, snapshotId)
                );
            } catch (Exception error) {
                problems.put(recordId, 'Customer letter copy failed for ' + recordId + ': ' + error.getMessage());
            }
        }
        if (letterKind == AAREG_LetterDocuments.Kind.APPLICATION && generalCopy != true && !rendered.isEmpty()) {
            Id applicationId = recordIds[0];
            try {
                if (
                    AAREG_SubmissionSnapshotService.isSuperseded(
                        applicationId,
                        snapshotIdsByRecordId.get(applicationId),
                        fallbackCopyKey
                    )
                ) {
                    rendered.remove(applicationId);
                }
            } catch (Exception error) {
                problems.put(
                    applicationId,
                    'Customer letter copy failed for ' + applicationId + ': ' + error.getMessage()
                );
                rendered.remove(applicationId);
            }
        }
        for (Id recordId : rendered.keySet()) {
            try {
                if (AAREG_CustomerLetterCopyService.store(rendered.get(recordId)) == null) {
                    problems.put(recordId, 'Customer letter copy not stored for ' + recordId);
                }
            } catch (Exception error) {
                problems.put(recordId, 'Customer letter copy failed for ' + recordId + ': ' + error.getMessage());
            }
        }
        if (recordIds.size() > count) {
            Set<Id> remainingRecordIds = new Set<Id>(slice(recordIds, count));
            Map<Id, Id> remainingSnapshotIds = new Map<Id, Id>();
            for (Id recordId : remainingRecordIds) {
                if (snapshotIdsByRecordId.containsKey(recordId)) {
                    remainingSnapshotIds.put(recordId, snapshotIdsByRecordId.get(recordId));
                }
            }
            enqueue(letterKind, remainingRecordIds, remainingSnapshotIds, fallbackCopyKey, generalCopy);
        }
        for (String problem : problems.values()) {
            log(problem);
        }
    }

    private static List<Id> slice(List<Id> values, Integer fromIndex) {
        List<Id> rest = new List<Id>();
        for (Integer index = fromIndex; index < values.size(); index++) {
            rest.add(values[index]);
        }
        return rest;
    }

    private static void log(String message) {
        try {
            LoggerUtility logger = new LoggerUtility();
            logger.error(message, null, CRM_ApplicationDomain.Domain.AAREG);
            logger.publish();
        } catch (Exception loggingError) {
            System.debug(LoggingLevel.ERROR, message);
        }
    }
}
