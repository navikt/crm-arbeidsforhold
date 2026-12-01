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
        List<AAREG_MessageUploadBatch__c> batches = [
            SELECT Uploader__c, OrganizationNumber__c, RoleKey__c
            FROM AAREG_MessageUploadBatch__c
            WHERE DraftInquiry__c = :draftId
            WITH SYSTEM_MODE
            LIMIT 2
        ];
        if (batches.isEmpty()) {
            return;
        }
        if (batches.size() != 1 || batches[0].Uploader__c != UserInfo.getUserId()) {
            throw new UploadContextException('The bound draft is not available to this user.');
        }
        AAREG_MessageUploadBatch__c batch = batches[0];
        AAREG_RoleAccessService.Decision decision = requireSelectedOrganization(
            batch.RoleKey__c,
            batch.OrganizationNumber__c
        );
        List<Inquiry__c> drafts = [
            SELECT CreatedById, Status__c, CreatedByOrganizationNumber__c, AccountId__c
            FROM Inquiry__c
            WHERE Id = :draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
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
            ];
            return accounts.isEmpty() ? null : accounts[0].INT_OrganizationNumber__c;
        }
    }

    private static AAREG_RoleAccessService.Decision requireSelectedOrganization(
        String roleKey,
        String organizationNumber
    ) {
        AAREG_RoleAccessService.Decision decision = AAREG_RoleAccessService.require(
            roleKey,
            organizationNumber,
            'SUPPORT'
        );
        if (decision.contextType != AAREG_RoleAccessService.CONTEXT_ORGANIZATION) {
            throw new UploadContextException('An organization context is required.');
        }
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
