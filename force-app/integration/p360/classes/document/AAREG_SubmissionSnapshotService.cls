/**
 * Stores and reads immutable application-letter snapshots for asynchronous archive and customer-copy jobs.
 *
 * Snapshots are JSON ContentVersions linked only to the application with InternalUsers visibility. They are created
 * only while at least one consumer is enabled and remain with the application under its file-retention lifecycle.
 * Snapshot reads use system mode for the archive worker; callers exposed to users must authorize access to the
 * application before reading.
 *
 * @author Team Arbeidsforhold
 * @since 2026-12
 * @group P360 Document
 */
public with sharing class AAREG_SubmissionSnapshotService {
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
        /** Letter date at submission. */
        public Date documentDate;
        /** Letter file title at submission. */
        public String letterTitle;
    }

    /**
     * Creates a snapshot when P360 archiving or customer letter copies are enabled.
     *
     * @param applicationId Submitted Application__c id.
     * @return The snapshot ContentVersion id, or `null` when both consumers are disabled.
     * @throws P360_ContractException When the application cannot be read or the snapshot cannot be created.
     */
    public static Id createForSubmission(Id applicationId) {
        if (!P360_ArchiveProcessingGate.isEnabled() && !AAREG_CustomerLetterCopyGate.isEnabled()) {
            return null;
        }
        return create(applicationId);
    }

    /**
     * Creates an internal-only snapshot of the submitted application letter.
     *
     * @param applicationId Submitted Application__c id.
     * @return The snapshot ContentVersion id.
     * @throws P360_ContractException When the application cannot be read or its letter cannot be built.
     */
    public static Id create(Id applicationId) {
        if (applicationId == null || !AAREG_LetterPdfController.canRead(applicationId)) {
            throw new P360_ContractException('Application submission snapshot source is unavailable.');
        }
        AAREG_LetterDocuments.Letter letter = AAREG_LetterDocuments.build(
            AAREG_LetterDocuments.Kind.APPLICATION,
            applicationId
        );
        if (letter == null) {
            throw new P360_ContractException('Application submission snapshot source is unavailable.');
        }

        Snapshot snapshot = new Snapshot();
        snapshot.archiveHtml = letter.document.render();
        snapshot.customerHtml = letter.document.renderCustomerCopy(
            PageReference.forResource(P360_HtmlDocument.LOGO_RESOURCE).getUrl()
        );
        snapshot.changeApplication = letter.application.AA_changesInApplication__c == true;
        snapshot.documentDate = letter.documentDate;
        snapshot.letterTitle = letter.title;

        ContentVersion snapshotVersion = new ContentVersion(
            Title = letter.title + ' submission snapshot',
            PathOnClient = 'ApplicationSubmissionSnapshot.json',
            VersionData = Blob.valueOf(JSON.serialize(snapshot)),
            ApplicationSubmissionSnapshot__c = true,
            NetworkId = AAREG_CustomerLetterCopyService.contentNetworkId()
        );
        insert as system snapshotVersion;

        ContentVersion savedVersion = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :snapshotVersion.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        insert as system new ContentDocumentLink(
            ContentDocumentId = savedVersion.ContentDocumentId,
            LinkedEntityId = applicationId,
            ShareType = 'V',
            Visibility = 'InternalUsers'
        );
        return snapshotVersion.Id;
    }

    /**
     * Reads a snapshot only when it is marked as a submission snapshot, linked to the requested application, and
     * restricted to internal users.
     * User-facing callers must authorize access to the application before calling this privileged read.
     *
     * @param applicationId Application__c that owns the snapshot.
     * @param snapshotVersionId Snapshot ContentVersion id.
     * @return The immutable letter content and metadata.
     * @throws P360_ContractException When the snapshot is missing, malformed, or does not belong to the application.
     */
    public static Snapshot read(Id applicationId, Id snapshotVersionId) {
        return new SnapshotReader().read(applicationId, snapshotVersionId);
    }

    /**
     * Reads snapshot files despite the archive worker having no record access to the private application.
     */
    private without sharing class SnapshotReader {
        Snapshot read(Id applicationId, Id snapshotVersionId) {
            if (applicationId == null || snapshotVersionId == null) {
                throw new P360_ContractException('Application submission snapshot is unavailable.');
            }
            List<ContentVersion> versions = [
                SELECT ApplicationSubmissionSnapshot__c, ContentDocumentId, VersionData
                FROM ContentVersion
                WHERE Id = :snapshotVersionId AND ApplicationSubmissionSnapshot__c = TRUE
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            if (versions.isEmpty()) {
                throw new P360_ContractException('Application submission snapshot is unavailable.');
            }
            List<ContentDocumentLink> links = [
                SELECT Visibility
                FROM ContentDocumentLink
                WHERE ContentDocumentId = :versions[0].ContentDocumentId AND LinkedEntityId = :applicationId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            if (links.isEmpty() || links[0].Visibility != 'InternalUsers') {
                throw new P360_ContractException('Application submission snapshot is unavailable.');
            }

            Snapshot snapshot;
            try {
                snapshot = (Snapshot) JSON.deserialize(versions[0].VersionData.toString(), Snapshot.class);
            } catch (System.JSONException malformedSnapshot) {
                throw new P360_ContractException('Application submission snapshot is invalid.');
            }
            if (
                snapshot == null ||
                String.isBlank(snapshot.archiveHtml) ||
                String.isBlank(snapshot.customerHtml) ||
                String.isBlank(snapshot.letterTitle) ||
                snapshot.documentDate == null ||
                snapshot.changeApplication == null
            ) {
                throw new P360_ContractException('Application submission snapshot is invalid.');
            }
            return snapshot;
        }
    }
}
