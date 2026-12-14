/**
 * Creates server-owned contexts for private support-message uploads.
 *
 * A batch records the authorized organization and signed-in user. It is inserted in system mode because portal users
 * must not be able to create their own provenance. Subsequent operations must authorize and validate the bound context.
 *
 * @since 2026-11
 * @group AAREG Dialog
 */
public with sharing class AAREG_MessageUploadService {
    /**
     * Indicates that the requested organization does not match the user's selected context.
     */
    public class UploadContextException extends Exception {
    }

    /**
     * Identifies a draft and the token for its server-owned upload context.
     */
    public class DraftContext {
        /** Draft created for the authorized organization. */
        public Id draftId;
        /** Random token; the corresponding batch stores only its digest. */
        public String token;
    }

    /**
     * Creates a batch bound to the signed-in user and authorized organization.
     *
     * @param roleKey Role to authorize for support.
     * @param organizationNumber Organization displayed on the form.
     * @return Random upload token; only its SHA-256 digest is stored.
     * @throws AAREG_RoleAccessService.AccessDeniedException When support access is not granted.
     * @throws UploadContextException When the selected organization has changed or is not an organization context.
     */
    public static String beginBatch(String roleKey, String organizationNumber) {
        AAREG_RoleAccessService.Decision decision = requireSelectedOrganization(roleKey, organizationNumber);
        String token = EncodingUtil.convertToHex(Crypto.generateAesKey(256));
        AAREG_MessageUploadBatch__c batch = newBatch(decision, token, null);
        insert as system batch;
        return token;
    }

    /**
     * Creates a draft and a server-owned binding to the authorized organization as one unit.
     *
     * @param roleKey Role to authorize for support.
     * @param organizationNumber Organization displayed on the form.
     * @return Draft identifier and random upload token.
     * @throws AAREG_RoleAccessService.AccessDeniedException When support access is not granted.
     * @throws UploadContextException When the selected organization has changed or is not an organization context.
     * @throws DmlException When the draft or its binding cannot be created.
     */
    public static DraftContext beginDraft(String roleKey, String organizationNumber) {
        AAREG_RoleAccessService.Decision decision = requireSelectedOrganization(roleKey, organizationNumber);
        String token = EncodingUtil.convertToHex(Crypto.generateAesKey(256));
        Savepoint savepoint = Database.setSavepoint();
        try {
            Inquiry__c draft = new Inquiry__c(
                Subject__c = 'Draft - File Uploads',
                Status__c = 'Draft',
                CreatedByOrganizationNumber__c = decision.organizationNumber
            );
            insert as user draft;
            AAREG_MessageUploadBatch__c batch = newBatch(decision, token, draft.Id);
            insert as system batch;
            DraftContext context = new DraftContext();
            context.draftId = draft.Id;
            context.token = token;
            return context;
        } catch (Exception error) {
            Database.rollback(savepoint);
            throw error;
        }
    }

    /**
     * Revalidates the binding before an existing controller updates a server-bound draft.
     *
     * Unbound legacy drafts are left to their existing authorization path. Bound drafts must still belong to the
     * signed-in uploader, remain drafts for the originally authorized organization, and point to that organization's
     * account. System-mode reads are limited to verifying this server-owned provenance; the controller still performs
     * the update in user mode.
     *
     * @param draftId Draft to validate before an update.
     * @throws UploadContextException When the draft binding, ownership, status or organization no longer matches.
     * @throws AAREG_RoleAccessService.AccessDeniedException When support access is no longer granted.
     */
    public static void validateDraftForUpdate(Id draftId) {
        validateDraft(draftId, true, false);
    }

    /**
     * Requires a server-owned binding and current support access before submission.
     *
     * This internal boundary requires the selected organization to match the binding, then locks and checks the
     * draft. It does not submit it or validate attachments. Callers must still enforce user-mode access and complete
     * file validation in the same transaction. Completion after an organization switch is not yet supported.
     *
     * @param draftId Draft to validate and lock.
     * @throws UploadContextException When the binding is missing or the draft does not match it.
     * @throws AAREG_RoleAccessService.AccessDeniedException When support access is not granted.
     * @since 2026-12
     */
    public static void requireBoundDraftForSubmission(Id draftId) {
        validateDraft(draftId, true, true);
    }

    /**
     * Authorizes and locks a bound draft for L1 submission.
     *
     * @param draftId Draft to validate and lock.
     * @return Server-verified role, uploader, and organization context.
     * @throws UploadContextException When the draft binding is missing or no longer matches.
     * @throws AAREG_RoleAccessService.AccessDeniedException When support access is not granted.
     * @since 2026-12
     */
    public static AAREG_MessageUploadBatch__c authorizeBoundDraftForSubmission(Id draftId) {
        return validateDraft(draftId, true, true);
    }

    /**
     * Requires a server-owned binding before a pilot user edits a draft.
     *
     * @param draftId Draft to validate and lock before editing.
     * @return Server-verified role, uploader, and organization context.
     * @throws UploadContextException When the binding is missing or no longer matches.
     * @throws AAREG_RoleAccessService.AccessDeniedException When support access is no longer granted.
     * @since 2026-12
     */
    public static AAREG_MessageUploadBatch__c requireBoundDraftForEdit(Id draftId) {
        return validateDraft(draftId, false, true);
    }

    /**
     * Rejects L1 submission when any file is linked to the draft.
     *
     * System-mode access is limited to detecting attachments that must remain outside the
     * text-only pilot path.
     *
     * @param draftId Draft to inspect.
     * @throws UploadContextException When the draft has one or more uploaded files.
     * @since 2026-12
     */
    public static void requireNoUploadedFiles(Id draftId) {
        if (new DraftFileReader().hasUploadedFiles(draftId)) {
            throw new UploadContextException('Files are not supported for L1 support submission.');
        }
    }

    /**
     * Deletes the temporary bound draft and its binding after successful application-message creation.
     *
     * The caller must pass the context returned by authorizeBoundDraftForSubmission in this transaction.
     * System-mode deletion is limited to that uploader's matching, file-free Draft and its binding.
     *
     * @param draftId Draft to remove after its message has been created.
     * @param context Context returned by authorizeBoundDraftForSubmission.
     * @throws UploadContextException When the draft, binding, or file state changed.
     * @throws DmlException When the temporary records cannot be deleted.
     * @since 2026-12
     */
    public static void discardBoundDraftAfterApplicationSubmission(Id draftId, AAREG_MessageUploadBatch__c context) {
        if (
            context == null ||
            context.Uploader__c != UserInfo.getUserId() ||
            String.isBlank(context.OrganizationNumber__c) ||
            String.isBlank(context.RoleKey__c)
        ) {
            throw new UploadContextException('The verified draft context is required.');
        }

        List<AAREG_MessageUploadBatch__c> batches = new BoundBatchReader().find(draftId, true);
        if (
            batches.size() != 1 ||
            batches[0].Uploader__c != context.Uploader__c ||
            batches[0].OrganizationNumber__c != context.OrganizationNumber__c ||
            batches[0].RoleKey__c != context.RoleKey__c
        ) {
            throw new UploadContextException('The draft binding changed during submission.');
        }

        List<Inquiry__c> drafts = [
            SELECT CreatedById, Status__c, CreatedByOrganizationNumber__c, AccountId__c
            FROM Inquiry__c
            WHERE Id = :draftId
            WITH SYSTEM_MODE
            LIMIT 1
            FOR UPDATE
        ];
        if (drafts.isEmpty()) {
            throw new UploadContextException('The bound draft is unavailable.');
        }

        Inquiry__c draft = drafts[0];
        if (
            draft.CreatedById != context.Uploader__c ||
            draft.Status__c != 'Draft' ||
            AAREG_RoleAccessService.normalizeOrganizationNumber(draft.CreatedByOrganizationNumber__c) !=
            context.OrganizationNumber__c ||
            draft.AccountId__c == null ||
            AAREG_RoleAccessService.normalizeOrganizationNumber(
                new BoundAccountReader().organizationNumber(draft.AccountId__c)
            ) != context.OrganizationNumber__c
        ) {
            throw new UploadContextException('The bound draft no longer matches its authorized organization.');
        }

        requireNoUploadedFiles(draftId);
        delete as system batches;
        delete as system drafts;
    }

    /**
     * Revalidates draft edits against the original organization after a context switch.
     *
     * Server-owned bindings are read without sharing solely to prevent an inaccessible binding from being treated
     * as a legacy draft. The controller must still enforce user-mode access to the draft.
     *
     * @param draftId Draft to validate and lock before editing.
     * @throws UploadContextException When the draft binding, ownership, status or organization no longer matches.
     * @throws AAREG_RoleAccessService.AccessDeniedException When support access is no longer granted.
     * @since 2026-12
     */
    public static void validateDraftForEdit(Id draftId) {
        validateDraft(draftId, false, false);
    }

    private static AAREG_MessageUploadBatch__c validateDraft(
        Id draftId,
        Boolean requireCurrentSelection,
        Boolean requireBinding
    ) {
        BoundBatchReader batchReader = new BoundBatchReader();
        List<AAREG_MessageUploadBatch__c> batches = batchReader.find(draftId, false);
        if (batches.isEmpty()) {
            if (requireBinding) {
                throw new UploadContextException('The draft has no server-owned binding.');
            }
            return null;
        }
        if (batches.size() != 1 || batches[0].Uploader__c != UserInfo.getUserId()) {
            throw new UploadContextException('The bound draft is not available to this user.');
        }
        AAREG_MessageUploadBatch__c batch = batches[0];
        if (requireCurrentSelection) {
            requireSelectedOrganization(batch.RoleKey__c, batch.OrganizationNumber__c);
        } else {
            requireOrganization(batch.RoleKey__c, batch.OrganizationNumber__c);
        }
        List<Inquiry__c> drafts = [
            SELECT CreatedById, Status__c, CreatedByOrganizationNumber__c, AccountId__c
            FROM Inquiry__c
            WHERE Id = :draftId
            WITH SYSTEM_MODE
            LIMIT 1
            FOR UPDATE
        ];
        List<AAREG_MessageUploadBatch__c> lockedBatches = batchReader.find(draftId, true);
        if (
            lockedBatches.size() != 1 ||
            lockedBatches[0].Id != batch.Id ||
            lockedBatches[0].Uploader__c != batch.Uploader__c ||
            lockedBatches[0].OrganizationNumber__c != batch.OrganizationNumber__c ||
            lockedBatches[0].RoleKey__c != batch.RoleKey__c
        ) {
            throw new UploadContextException('The draft binding changed during authorization.');
        }
        if (drafts.isEmpty()) {
            throw new UploadContextException('The bound draft is unavailable.');
        }
        Inquiry__c draft = drafts[0];
        if (
            draft.CreatedById != batch.Uploader__c ||
            draft.Status__c != 'Draft' ||
            AAREG_RoleAccessService.normalizeOrganizationNumber(draft.CreatedByOrganizationNumber__c) !=
            batch.OrganizationNumber__c ||
            draft.AccountId__c == null
        ) {
            throw new UploadContextException('The bound draft no longer matches its authorized organization.');
        }
        if (
            AAREG_RoleAccessService.normalizeOrganizationNumber(
                new BoundAccountReader().organizationNumber(draft.AccountId__c)
            ) != batch.OrganizationNumber__c
        ) {
            throw new UploadContextException('The bound draft account no longer matches its authorized organization.');
        }
        return batch;
    }

    private without sharing class BoundBatchReader {
        private List<AAREG_MessageUploadBatch__c> find(Id draftId, Boolean lockRows) {
            if (lockRows) {
                return [
                    SELECT Id, Uploader__c, OrganizationNumber__c, RoleKey__c
                    FROM AAREG_MessageUploadBatch__c
                    WHERE DraftInquiry__c = :draftId
                    WITH SYSTEM_MODE
                    LIMIT 2
                    FOR UPDATE
                ];
            }
            return [
                SELECT Id, Uploader__c, OrganizationNumber__c, RoleKey__c
                FROM AAREG_MessageUploadBatch__c
                WHERE DraftInquiry__c = :draftId
                WITH SYSTEM_MODE
                LIMIT 2
            ];
        }
    }

    /**
     * Reads only the organization number for the account already bound to a verified draft.
     */
    private without sharing class BoundAccountReader {
        private String organizationNumber(Id accountId) {
            List<Account> accounts = [
                SELECT INT_OrganizationNumber__c
                FROM Account
                WHERE Id = :accountId
                WITH SYSTEM_MODE
                LIMIT 1
                FOR UPDATE
            ];
            return accounts.isEmpty() ? null : accounts[0].INT_OrganizationNumber__c;
        }
    }

    private without sharing class DraftFileReader {
        private Boolean hasUploadedFiles(Id draftId) {
            return ![
                    SELECT Id
                    FROM ContentDocumentLink
                    WHERE LinkedEntityId = :draftId
                    LIMIT 1
                ]
                .isEmpty();
        }
    }

    private static AAREG_RoleAccessService.Decision requireSelectedOrganization(
        String roleKey,
        String organizationNumber
    ) {
        AAREG_RoleAccessService.Decision decision = requireOrganization(roleKey, organizationNumber);
        User currentUser = [
            SELECT LastUsedOrganization__c
            FROM User
            WHERE Id = :UserInfo.getUserId()
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (
            AAREG_RoleAccessService.normalizeOrganizationNumber(currentUser.LastUsedOrganization__c) !=
            decision.organizationNumber
        ) {
            throw new UploadContextException('The selected organization has changed.');
        }
        return decision;
    }

    private static AAREG_RoleAccessService.Decision requireOrganization(String roleKey, String organizationNumber) {
        AAREG_RoleAccessService.Decision decision = AAREG_RoleAccessService.require(
            roleKey,
            organizationNumber,
            'SUPPORT'
        );
        if (decision.contextType != AAREG_RoleAccessService.CONTEXT_ORGANIZATION) {
            throw new UploadContextException('An organization context is required.');
        }
        return decision;
    }

    private static AAREG_MessageUploadBatch__c newBatch(
        AAREG_RoleAccessService.Decision decision,
        String token,
        Id draftId
    ) {
        return new AAREG_MessageUploadBatch__c(
            Uploader__c = UserInfo.getUserId(),
            OrganizationNumber__c = decision.organizationNumber,
            RoleKey__c = decision.roleKey,
            DraftInquiry__c = draftId,
            TokenHash__c = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(token)))
        );
    }
}
