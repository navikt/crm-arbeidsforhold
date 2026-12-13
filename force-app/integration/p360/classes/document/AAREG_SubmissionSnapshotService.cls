/**
 * Stores and reads immutable application-letter snapshots for asynchronous archive and customer-copy jobs.
 *
 * A snapshot is an `Application_Submission_Snapshot__c` record in master-detail to the application. It holds the
 * submitted letter and the ids of the attachment versions that were current at submission, so later edits or
 * resubmissions never change what an earlier job archives or copies. No permission set grants access to the object,
 * so applicants cannot read, download or delete snapshots even though they create them; the snapshot is deleted with
 * the application. Snapshots are created only while at least one consumer is enabled.
 *
 * Snapshot reads use system mode for the archive worker; callers exposed to users must authorize access to the
 * application before reading.
 *
 * @author Team Arbeidsforhold
 * @since 2026-12
 * @group P360 Document
 */
public with sharing class AAREG_SubmissionSnapshotService {
    private static final Integer MAX_CONTENT_LENGTH = 131072;

    @TestVisible
    private static Exception simulatedCreateFailure;

    /**
     * The immutable letter content and metadata captured when an application is submitted.
     */
    public class Snapshot {
        /** HTML sent to P360, including archive-only notes and the embedded logo. */
        public String archiveHtml;
        /** HTML rendered as the customer PDF, excluding archive-only notes. */
        public String customerHtml;
        /** Whether the application was a change application at submission. */
        public Boolean changeApplication;
        /** Title of the P360 case created for the first application, from the letter layout at submission. */
        public String caseTitle;
        /** Title of the P360 document, from the letter layout at submission. */
        public String archiveTitle;
        /** File title rendered with the customer channel at submission. */
        public String customerLetterTitle;
        /** Letter date at submission. */
        public Date documentDate;
        /** P360 letter file title at submission. */
        public String letterTitle;
        /** ContentVersion ids of the attachments that were current at submission, oldest first. */
        public List<Id> attachmentVersionIds;
    }

    /**
     * Creates a snapshot when P360 archiving or customer letter copies are enabled.
     *
     * While archiving is enabled a failure is thrown, so the submission is never accepted without its archive source.
     * While only customer copies are enabled, a snapshot failure is rolled back and logged without detail, and `null`
     * is returned so the submission still succeeds and the copy job falls back to the current letter. Invalid letter
     * configuration always blocks submission.
     *
     * @param applicationId Submitted Application__c id.
     * @return The snapshot id, or `null` when both consumers are disabled or a copy-only snapshot failed.
     * @throws P360_ContractException When archiving is enabled and the snapshot cannot be created, or letter
     *         configuration is invalid.
     */
    public static Id createForSubmission(Id applicationId) {
        Boolean archiveEnabled = P360_ArchiveProcessingGate.isEnabled();
        if (!archiveEnabled && !AAREG_CustomerLetterCopyGate.isEnabled()) {
            return null;
        }
        if (archiveEnabled) {
            return create(applicationId);
        }
        Savepoint beforeSnapshot = Database.setSavepoint();
        try {
            return create(applicationId);
        } catch (Exception error) {
            Database.rollback(beforeSnapshot);
            if (isLetterConfigurationFailure(error)) {
                throw error;
            }
            logCopyOnlyFailure(applicationId, error);
            return null;
        } finally {
            Database.releaseSavepoint(beforeSnapshot);
        }
    }

    /**
     * Creates an internal-only snapshot of the submitted application letter and its current attachment versions.
     *
     * @param applicationId Submitted Application__c id.
     * @return The snapshot id.
     * @throws P360_ContractException When the application cannot be read, its letter cannot be built or is configured
     *         invalidly, or the snapshot is too large.
     */
    public static Id create(Id applicationId) {
        if (simulatedCreateFailure != null) {
            throw simulatedCreateFailure;
        }
        if (applicationId == null || !AAREG_LetterPdfController.canRead(applicationId)) {
            throw new P360_ContractException('Application submission snapshot source is unavailable.');
        }
        String submissionVariant = new SnapshotReader().hasEarlierSubmission(applicationId)
            ? AAREG_LetterLayout.VARIANT_RESUBMISSION
            : AAREG_LetterLayout.VARIANT_FIRST_SUBMISSION;
        AAREG_LetterDocuments.Letter letter = buildLetter(
            applicationId,
            AAREG_LetterLayout.CHANNEL_P360,
            submissionVariant
        );
        AAREG_LetterDocuments.Letter customerLetter = buildLetter(
            applicationId,
            AAREG_LetterLayout.CHANNEL_CUSTOMER,
            submissionVariant
        );

        Snapshot snapshot = new Snapshot();
        snapshot.archiveHtml = letter.document.render();
        snapshot.customerHtml = customerLetter.document.renderCustomerCopy(
            PageReference.forResource(P360_HtmlDocument.LOGO_RESOURCE).getUrl()
        );
        snapshot.changeApplication = letter.application.AA_changesInApplication__c == true;
        snapshot.caseTitle = letter.caseTitle;
        snapshot.archiveTitle = letter.archiveTitle;
        snapshot.customerLetterTitle = customerLetter.title;
        snapshot.documentDate = letter.documentDate;
        snapshot.letterTitle = letter.title;
        snapshot.attachmentVersionIds = new AAREG_LetterSourceReader().currentAttachmentVersionIds(applicationId);

        String content = JSON.serialize(snapshot);
        if (content.length() > MAX_CONTENT_LENGTH) {
            throw new P360_ContractException('Application submission snapshot is too large.');
        }
        Application_Submission_Snapshot__c record = new Application_Submission_Snapshot__c(
            Application__c = applicationId,
            Content__c = content
        );
        insert as system record;
        return record.Id;
    }

    /**
     * Reads a snapshot only when it belongs to the requested application.
     * User-facing callers must authorize access to the application before calling this privileged read.
     *
     * @param applicationId Application__c that owns the snapshot.
     * @param snapshotId Application_Submission_Snapshot__c id.
     * @return The immutable letter content and metadata.
     * @throws P360_ContractException When the snapshot is missing, malformed, or does not belong to the application.
     */
    public static Snapshot read(Id applicationId, Id snapshotId) {
        return new SnapshotReader().read(applicationId, snapshotId);
    }

    /**
     * Locks the application until the end of the transaction and checks whether a snapshot copy is still current.
     *
     * @param applicationId Application__c that owns the snapshot.
     * @param snapshotId Application_Submission_Snapshot__c id.
     * @return True when this snapshot is no longer the current source of the customer copy.
     * @since 2026-12
     */
    public static Boolean isSuperseded(Id applicationId, Id snapshotId) {
        return isSuperseded(applicationId, snapshotId, null);
    }

    /**
     * Locks the application until the end of the transaction and checks whether its customer copy source is current.
     * The submission transaction updates the same row, so a newer submission cannot commit between check and store.
     *
     * @param applicationId Application__c being copied.
     * @param snapshotId Submission snapshot id, or `null` for a live-data fallback.
     * @param fallbackCopyKey Submission key carried by a live-data fallback job.
     * @return True when this job must not store a customer copy.
     */
    public static Boolean isSuperseded(Id applicationId, Id snapshotId, String fallbackCopyKey) {
        return new SnapshotReader().isSuperseded(applicationId, snapshotId, fallbackCopyKey);
    }

    private static AAREG_LetterDocuments.Letter buildLetter(Id applicationId, String channel, String variant) {
        AAREG_LetterDocuments.Options options = new AAREG_LetterDocuments.Options(channel);
        options.variants.add(variant);
        AAREG_LetterDocuments.Letter letter;
        try {
            letter = AAREG_LetterDocuments.build(AAREG_LetterDocuments.Kind.APPLICATION, applicationId, options);
        } catch (AAREG_LetterLayout.ConfigurationException configurationError) {
            throw new P360_ContractException('Letter configuration is invalid: ' + configurationError.getMessage());
        }
        if (letter == null) {
            throw new P360_ContractException('Application submission snapshot source is unavailable.');
        }
        if (channel == AAREG_LetterLayout.CHANNEL_P360 && String.isBlank(letter.title)) {
            throw new P360_ContractException(
                'Letter configuration is invalid: application.fileTitle resolves to a blank value.'
            );
        }
        if (channel == AAREG_LetterLayout.CHANNEL_P360 && String.isBlank(letter.caseTitle)) {
            throw new P360_ContractException(
                'Letter configuration is invalid: application.caseTitle resolves to a blank value.'
            );
        }
        if (channel == AAREG_LetterLayout.CHANNEL_P360 && String.isBlank(letter.archiveTitle)) {
            throw new P360_ContractException(
                'Letter configuration is invalid: application.archiveTitle resolves to a blank value.'
            );
        }
        return letter;
    }

    private static void logCopyOnlyFailure(Id applicationId, Exception error) {
        String message = 'Application submission snapshot failed for ' + applicationId + ': ' + error.getTypeName();
        try {
            LoggerUtility logger = new LoggerUtility();
            logger.error(message, null, CRM_ApplicationDomain.Domain.AAREG);
            logger.publish();
        } catch (Exception loggingError) {
            System.debug(LoggingLevel.ERROR, message);
        }
    }

    private static Boolean isLetterConfigurationFailure(Exception error) {
        String message = error.getMessage();
        return error instanceof P360_ContractException &&
            message != null &&
            message.startsWith('Letter configuration is invalid:');
    }

    private static Boolean restoreLegacyTitles(Snapshot snapshot) {
        if (String.isBlank(snapshot.customerLetterTitle)) {
            snapshot.customerLetterTitle = snapshot.letterTitle;
        }
        if (String.isNotBlank(snapshot.caseTitle) && String.isNotBlank(snapshot.archiveTitle)) {
            return true;
        }
        if (String.isBlank(snapshot.letterTitle)) {
            return false;
        }

        Boolean changeApplication = snapshot.changeApplication;
        if (changeApplication == null) {
            if (snapshot.letterTitle.startsWith('Endringssøknad ')) {
                changeApplication = true;
            } else if (snapshot.letterTitle.startsWith('Søknad ')) {
                changeApplication = false;
            } else {
                return false;
            }
        }
        String fileTitlePrefix = changeApplication ? 'Endringssøknad ' : 'Søknad ';
        if (!snapshot.letterTitle.startsWith(fileTitlePrefix)) {
            return false;
        }
        String applicationName = snapshot.letterTitle.substring(fileTitlePrefix.length());
        if (String.isBlank(applicationName)) {
            return false;
        }
        snapshot.changeApplication = changeApplication;
        snapshot.caseTitle = 'Søknad om tilgang til Aa-registeret ' + applicationName;
        snapshot.archiveTitle =
            (changeApplication ? 'Endringssøknad' : 'Søknad') +
            ' om tilgang til Aa-registeret ' +
            applicationName;
        return true;
    }

    /**
     * Reads snapshots despite the archive worker having no record access to the private application.
     */
    private without sharing class SnapshotReader {
        Snapshot read(Id applicationId, Id snapshotId) {
            if (applicationId == null || snapshotId == null) {
                throw new P360_ContractException('Application submission snapshot is unavailable.');
            }
            List<Application_Submission_Snapshot__c> records = [
                SELECT Content__c
                FROM Application_Submission_Snapshot__c
                WHERE Id = :snapshotId AND Application__c = :applicationId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            if (records.isEmpty()) {
                throw new P360_ContractException('Application submission snapshot is unavailable.');
            }

            Snapshot snapshot;
            try {
                snapshot = (Snapshot) JSON.deserialize(records[0].Content__c, Snapshot.class);
            } catch (Exception malformedSnapshot) {
                throw new P360_ContractException('Application submission snapshot is invalid.');
            }
            if (
                snapshot == null ||
                String.isBlank(snapshot.archiveHtml) ||
                String.isBlank(snapshot.customerHtml) ||
                String.isBlank(snapshot.letterTitle) ||
                snapshot.documentDate == null ||
                snapshot.attachmentVersionIds == null
            ) {
                throw new P360_ContractException('Application submission snapshot is invalid.');
            }
            if (!restoreLegacyTitles(snapshot)) {
                throw new P360_ContractException('Application submission snapshot is invalid.');
            }
            return snapshot;
        }

        Boolean isSuperseded(Id applicationId, Id snapshotId, String fallbackCopyKey) {
            List<Application__c> locked = [
                SELECT LatestSubmissionCopyKey__c
                FROM Application__c
                WHERE Id = :applicationId
                WITH SYSTEM_MODE
                LIMIT 1
                FOR UPDATE
            ];
            if (locked.isEmpty()) {
                return true;
            }
            String latestKey = locked[0].LatestSubmissionCopyKey__c;
            String expectedKey = snapshotId == null ? fallbackCopyKey : String.valueOf(snapshotId);
            if (latestKey != null || fallbackCopyKey != null) {
                if (latestKey != expectedKey) {
                    return true;
                }
            }
            if (snapshotId == null) {
                return false;
            }
            List<Application_Submission_Snapshot__c> latest = [
                SELECT Id
                FROM Application_Submission_Snapshot__c
                WHERE Application__c = :applicationId
                WITH SYSTEM_MODE
                ORDER BY CreatedDate DESC, Id DESC
                LIMIT 1
            ];
            return !latest.isEmpty() && latest[0].Id != snapshotId;
        }

        Boolean hasEarlierSubmission(Id applicationId) {
            Integer earlierSnapshots = [
                SELECT COUNT()
                FROM Application_Submission_Snapshot__c
                WHERE Application__c = :applicationId
                WITH SYSTEM_MODE
            ];
            return earlierSnapshots > 0 || new AAREG_LetterSourceReader().applicationSubmissionCount(applicationId) > 0;
        }
    }
}
