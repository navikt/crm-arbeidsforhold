/**
 * Stores customer copies of Aa-registeret letters as PDF files, so customers can download the same application,
 * agreement and termination letter that is archived in P360. Decision letters are stored by
 * `AAREG_ApplicationDecisionPDFFileService`.
 *
 * A copy is a file marked with `ContentVersion.LetterKind__c` and shared with all users of the records it is filed on:
 * the application and its access request for application letters, and the agreement, its application and its access
 * request for agreement and termination letters. A new copy of the same letter becomes a new version of the same file.
 * The marker keeps copies apart from uploaded attachments, so they are never archived in P360 as attachments.
 *
 * Security: a copy is only made when the running user can read the source record. The file is written in system mode,
 * because customers have no field access to `LetterKind__c` and may not own the existing file.
 *
 * While {@link AAREG_CustomerLetterCopyGate} is off, no copy is stored and no download URL is returned.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 * @see AAREG_CustomerLetterCopyJob
 */
public with sharing class AAREG_CustomerLetterCopyService {
    private static final String DOWNLOAD_URL = '/sfc/servlet.shepherd/document/download/{0}?operationContext=S1';

    /**
     * A rendered letter that is ready to be stored as a customer copy.
     */
    public class RenderedCopy {
        private AAREG_LetterDocuments.Kind letterKind;
        private Id recordId;
        private String title;
        private Set<Id> linkTargetIds;
        private Blob pdf;
    }

    /**
     * Renders a letter as PDF and stores it as the customer copy. Must run where Visualforce can render, such as a
     * Queueable that allows callouts, not in a trigger.
     *
     * @param letterKind `APPLICATION`, `AGREEMENT` or `AGREEMENT_TERMINATION`.
     * @param recordId Application__c id for application letters, Agreement__c id for the others.
     * @return The stored ContentVersion id, or `null` when the kind is not a copy kind, the record does not exist, or
     *         the running user cannot read it.
     */
    public static Id saveCopy(AAREG_LetterDocuments.Kind letterKind, Id recordId) {
        return store(render(letterKind, recordId));
    }

    /**
     * Renders a letter as PDF without writing anything. Rendering counts as a callout, so render every letter of a
     * transaction before storing any of them.
     *
     * @param letterKind `APPLICATION`, `AGREEMENT` or `AGREEMENT_TERMINATION`.
     * @param recordId Application__c id for application letters, Agreement__c id for the others.
     * @return The rendered letter, or `null` for an unsupported kind, an unavailable or unreadable record, or a
     *         termination letter for an agreement that is not deactivated.
     */
    public static RenderedCopy render(AAREG_LetterDocuments.Kind letterKind, Id recordId) {
        if (
            letterKind == AAREG_LetterDocuments.Kind.DECISION ||
            !AAREG_CustomerLetterCopyGate.isEnabled() ||
            !AAREG_LetterPdfController.canRead(recordId)
        ) {
            return null;
        }
        AAREG_LetterDocuments.Letter letter = AAREG_LetterDocuments.build(
            letterKind,
            recordId,
            new AAREG_LetterDocuments.Options(AAREG_LetterLayout.CHANNEL_CUSTOMER)
        );
        if (
            letter == null ||
            (letterKind == AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION &&
            letter.agreement.Status__c != 'Deactivated')
        ) {
            return null;
        }
        RenderedCopy rendered = new RenderedCopy();
        rendered.letterKind = letterKind;
        rendered.recordId = recordId;
        rendered.title = letter.title;
        rendered.linkTargetIds = linkTargets(letter);
        rendered.pdf = AAREG_LetterPdfController.renderPdf(letterKind, recordId);
        return rendered;
    }

    /**
     * Renders a submitted application copy from its immutable snapshot, after confirming the running user can read
     * the application. The snapshot itself remains internal-only; the PDF is shared through the existing customer
     * copy flow.
     *
     * @param applicationId Submitted Application__c id.
     * @param snapshotId Application_Submission_Snapshot__c id.
     * @return Rendered customer copy, or `null` when the running user cannot read the application.
     * @throws P360_ContractException When the snapshot is unavailable or does not belong to the application.
     * @since 2026-12
     */
    public static RenderedCopy renderApplicationSubmissionSnapshot(Id applicationId, Id snapshotId) {
        if (!AAREG_CustomerLetterCopyGate.isEnabled() || !AAREG_LetterPdfController.canRead(applicationId)) {
            return null;
        }
        AAREG_SubmissionSnapshotService.Snapshot snapshot = AAREG_SubmissionSnapshotService.read(
            applicationId,
            snapshotId
        );
        List<Application__c> applications = new AAREG_LetterSourceReader().application(applicationId);
        if (applications.isEmpty()) {
            return null;
        }

        RenderedCopy rendered = new RenderedCopy();
        rendered.letterKind = AAREG_LetterDocuments.Kind.APPLICATION;
        rendered.recordId = applicationId;
        rendered.title = snapshot.customerLetterTitle;
        rendered.linkTargetIds = new Set<Id>{ applicationId, applications[0].Access_Request__c };
        rendered.linkTargetIds.remove(null);
        rendered.pdf = AAREG_LetterPdfController.renderPdf(
            AAREG_LetterDocuments.Kind.APPLICATION,
            applicationId,
            snapshotId
        );
        return rendered;
    }

    /**
     * Stores a rendered letter as the customer copy: a new version of the existing copy, or a new file filed on the
     * letter's own record. The file is also filed on the related application and access request when the running user
     * can link to them. Nothing is stored when the file cannot be filed on the letter's own record.
     *
     * @param rendered Letter from `render`, or `null`.
     * @return The stored ContentVersion id, or `null` when `rendered` is `null`.
     * @throws DmlException When the file cannot be stored or filed on the letter's own record.
     */
    public static Id store(RenderedCopy rendered) {
        if (rendered == null) {
            return null;
        }
        ContentVersion copy = new ContentVersion(
            Title = rendered.title,
            PathOnClient = rendered.title + '.pdf',
            VersionData = rendered.pdf,
            LetterKind__c = rendered.letterKind.name(),
            NetworkId = contentNetworkId()
        );
        Id existingDocumentId = latestCopyDocumentIds(rendered.letterKind, new Set<Id>{ rendered.recordId })
            .get(rendered.recordId);
        if (existingDocumentId != null && addVersion(copy, existingDocumentId)) {
            return copy.Id;
        }
        copy.ContentDocumentId = null;
        Savepoint beforeCopy = Database.setSavepoint();
        try {
            insert as system copy;
            shareWithCustomer(copy.Id, rendered.recordId, rendered.linkTargetIds);
        } catch (Exception error) {
            Database.rollback(beforeCopy);
            throw error;
        } finally {
            Database.releaseSavepoint(beforeCopy);
        }
        return copy.Id;
    }

    /**
     * Returns the download URLs of the customer copies of a letter kind on records the running user can see.
     *
     * @param letterKind Letter kind.
     * @param recordIds Records the copies are filed on, such as applications or agreements.
     * @return Download URL per record id, for records with a copy; empty while customer letters are switched off.
     */
    public static Map<Id, String> downloadUrls(AAREG_LetterDocuments.Kind letterKind, Set<Id> recordIds) {
        Map<Id, String> urls = new Map<Id, String>();
        if (!AAREG_CustomerLetterCopyGate.isEnabled()) {
            return urls;
        }
        Map<Id, Id> documentIds = latestCopyDocumentIds(letterKind, recordIds, AccessLevel.USER_MODE);
        for (Id recordId : documentIds.keySet()) {
            urls.put(recordId, String.format(DOWNLOAD_URL, new List<Object>{ documentIds.get(recordId) }));
        }
        return urls;
    }

    /**
     * Portal users can only create files inside a site. Queueables have no site context, so the user's own site is used.
     *
     * @return The current or membership Network id for portal users, or `null` for standard users.
     */
    public static Id contentNetworkId() {
        if (UserInfo.getUserType() == 'Standard') {
            return null;
        }
        if (Network.getNetworkId() != null) {
            return Network.getNetworkId();
        }
        List<NetworkMember> memberships = [
            SELECT NetworkId
            FROM NetworkMember
            WHERE MemberId = :UserInfo.getUserId()
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return memberships.isEmpty() ? null : memberships[0].NetworkId;
    }

    private static Boolean addVersion(ContentVersion copy, Id documentId) {
        copy.ContentDocumentId = documentId;
        Database.SaveResult result = Database.insert(copy, false, AccessLevel.SYSTEM_MODE);
        return result.isSuccess();
    }

    private static void shareWithCustomer(Id versionId, Id ownRecordId, Set<Id> recordIds) {
        Id documentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :versionId WITH SYSTEM_MODE]
        .ContentDocumentId;
        insert as system customerLink(documentId, ownRecordId);
        List<ContentDocumentLink> relatedLinks = new List<ContentDocumentLink>();
        for (Id recordId : recordIds) {
            if (recordId != ownRecordId) {
                relatedLinks.add(customerLink(documentId, recordId));
            }
        }
        // Customers may no longer see the related case after it is reassigned; the copy stays on their own record.
        Database.insert(relatedLinks, false, AccessLevel.SYSTEM_MODE);
    }

    private static ContentDocumentLink customerLink(Id documentId, Id recordId) {
        return new ContentDocumentLink(
            ContentDocumentId = documentId,
            LinkedEntityId = recordId,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );
    }

    private static Set<Id> linkTargets(AAREG_LetterDocuments.Letter letter) {
        Set<Id> targets = letter.application != null
            ? new Set<Id>{ letter.application.Id, letter.application.Access_Request__c }
            : new Set<Id>{ letter.agreement.Id, letter.agreement.Application__c, letter.agreement.Access_Request__c };
        targets.remove(null);
        return targets;
    }

    private static Map<Id, Id> latestCopyDocumentIds(AAREG_LetterDocuments.Kind letterKind, Set<Id> recordIds) {
        return latestCopyDocumentIds(letterKind, recordIds, AccessLevel.SYSTEM_MODE);
    }

    private static Map<Id, Id> latestCopyDocumentIds(
        AAREG_LetterDocuments.Kind letterKind,
        Set<Id> recordIds,
        AccessLevel linkAccess
    ) {
        Map<Id, Id> latestDocumentIds = new Map<Id, Id>();
        if (letterKind == null || recordIds == null || recordIds.isEmpty()) {
            return latestDocumentIds;
        }
        Map<Id, Set<Id>> recordIdsByDocumentId = new Map<Id, Set<Id>>();
        List<ContentDocumentLink> links = Database.queryWithBinds(
            'SELECT LinkedEntityId, ContentDocumentId FROM ContentDocumentLink WHERE LinkedEntityId IN :recordIds',
            new Map<String, Object>{ 'recordIds' => recordIds },
            linkAccess
        );
        for (ContentDocumentLink link : links) {
            if (!recordIdsByDocumentId.containsKey(link.ContentDocumentId)) {
                recordIdsByDocumentId.put(link.ContentDocumentId, new Set<Id>());
            }
            recordIdsByDocumentId.get(link.ContentDocumentId).add(link.LinkedEntityId);
        }
        if (recordIdsByDocumentId.isEmpty()) {
            return latestDocumentIds;
        }
        Set<Id> documentIds = recordIdsByDocumentId.keySet();
        String kindName = letterKind.name();
        for (ContentVersion version : [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE ContentDocumentId IN :documentIds AND IsLatest = TRUE AND LetterKind__c = :kindName
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC, Id DESC
        ]) {
            for (Id recordId : recordIdsByDocumentId.get(version.ContentDocumentId)) {
                if (!latestDocumentIds.containsKey(recordId)) {
                    latestDocumentIds.put(recordId, version.ContentDocumentId);
                }
            }
        }
        return latestDocumentIds;
    }
}
