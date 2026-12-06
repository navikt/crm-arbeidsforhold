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
    private static final String DEACTIVATED = 'Deactivated';

    private final AAREG_LetterDocuments.Kind letterKind;
    private final List<Id> recordIds;
    private final Map<Id, Id> snapshotVersionIdsByRecordId;

    private AAREG_CustomerLetterCopyJob(
        AAREG_LetterDocuments.Kind letterKind,
        List<Id> recordIds,
        Map<Id, Id> snapshotVersionIdsByRecordId
    ) {
        this.letterKind = letterKind;
        this.recordIds = recordIds;
        this.snapshotVersionIdsByRecordId = new Map<Id, Id>(snapshotVersionIdsByRecordId);
    }

    /**
     * Enqueues customer copies of a letter kind. Never throws.
     *
     * @param letterKind `APPLICATION`, `AGREEMENT` or `AGREEMENT_TERMINATION`.
     * @param recordIds Application__c ids for application letters, Agreement__c ids for the others.
     * @return True when a job was enqueued; false while customer letters are switched off.
     */
    public static Boolean enqueue(AAREG_LetterDocuments.Kind letterKind, Set<Id> recordIds) {
        return enqueue(letterKind, recordIds, new Map<Id, Id>());
    }

    /**
     * Enqueues the customer PDF copy of a submitted application from the immutable submission snapshot.
     *
     * @param applicationId Submitted Application__c id.
     * @param snapshotVersionId Snapshot ContentVersion id.
     * @return True when a job was enqueued; false when the copy gate is off or an id is missing.
     */
    public static Boolean enqueueApplicationSubmission(Id applicationId, Id snapshotVersionId) {
        if (applicationId == null || snapshotVersionId == null) {
            return false;
        }
        return enqueue(
            AAREG_LetterDocuments.Kind.APPLICATION,
            new Set<Id>{ applicationId },
            new Map<Id, Id>{ applicationId => snapshotVersionId }
        );
    }

    private static Boolean enqueue(
        AAREG_LetterDocuments.Kind letterKind,
        Set<Id> recordIds,
        Map<Id, Id> snapshotVersionIdsByRecordId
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
            if (Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
                log('Customer letter copies skipped: queueable limit reached for ' + recordIds);
                return false;
            }
            System.enqueueJob(
                new AAREG_CustomerLetterCopyJob(letterKind, new List<Id>(recordIds), snapshotVersionIdsByRecordId)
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
     * Errors are logged per record and not rethrown.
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
                Id snapshotVersionId = snapshotVersionIdsByRecordId.get(recordId);
                rendered.put(
                    recordId,
                    snapshotVersionId == null
                        ? AAREG_CustomerLetterCopyService.render(letterKind, recordId)
                        : AAREG_CustomerLetterCopyService.renderApplicationSubmissionSnapshot(
                              recordId,
                              snapshotVersionId
                          )
                );
            } catch (Exception error) {
                problems.put(recordId, 'Customer letter copy failed for ' + recordId + ': ' + error.getMessage());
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
                if (snapshotVersionIdsByRecordId.containsKey(recordId)) {
                    remainingSnapshotIds.put(recordId, snapshotVersionIdsByRecordId.get(recordId));
                }
            }
            enqueue(letterKind, remainingRecordIds, remainingSnapshotIds);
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
