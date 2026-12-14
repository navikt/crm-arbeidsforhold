/**
 * Tests the server-created context for private message uploads without attaching or deleting files.
 *
 * @since 2026-11
 * @group AAREG Dialog
 */
@IsTest
private class AAREG_MessageUploadServiceTest {
    private static final String ORGANIZATION = '910000001';

    private class AltinnStub implements IAltinnCalloutService {
        private String rightsDecision;
        private String allowedOrganization;

        private AltinnStub(String rightsDecision) {
            this.rightsDecision = rightsDecision;
        }

        private AltinnStub(String rightsDecision, String allowedOrganization) {
            this.rightsDecision = rightsDecision;
            this.allowedOrganization = allowedOrganization;
        }

        public Object getOrganizations(String personIdent) {
            return null;
        }

        public Object getRights(String personIdent, String organizationNumber, String serviceCode) {
            AltinnCalloutService.AltinnRightsResponse response = new AltinnCalloutService.AltinnRightsResponse();
            response.success = true;
            AltinnCalloutService.Right right = new AltinnCalloutService.Right();
            right.Action = 'Access';
            right.Decision = allowedOrganization == null ||
                allowedOrganization == organizationNumber
                ? rightsDecision
                : 'Deny';
            response.rights = new List<AltinnCalloutService.Right>{ right };
            return response;
        }
    }

    private class AltinnFailureStub implements IAltinnCalloutService {
        public Object getOrganizations(String personIdent) {
            return null;
        }

        public Object getRights(String personIdent, String organizationNumber, String serviceCode) {
            AltinnCalloutService.AltinnRightsResponse response = new AltinnCalloutService.AltinnRightsResponse();
            response.success = false;
            response.errorMessage = 'Synthetic access source failure';
            return response;
        }
    }

    /**
     * Creates a synthetic portal user with a selected organization and the existing portal permission set.
     *
     * @since 2026-11
     */
    @TestSetup
    static void setUp() {
        User uploader = AAREG_ContactModelTestDataFactory.createPortalUser('MessageUploader', '99999999999');
        PermissionSet portalPermission = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'AAREG_CommunityPermission'
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update as system new User(Id = uploader.Id, LastUsedOrganization__c = ORGANIZATION);
            insert as system new PermissionSetAssignment(
                AssigneeId = uploader.Id,
                PermissionSetId = portalPermission.Id
            );
        }
    }

    private static User uploader() {
        return [SELECT Id FROM User WHERE LastName = 'MessageUploader' AND ContactId != NULL WITH SYSTEM_MODE LIMIT 1];
    }

    private static void enablePortal(String rightsDecision) {
        AAREG_ContactModelTestDataFactory.setFlags(
            new Map<String, Boolean>{
                AAREG_ContactModelGate.ENTRY_PORTAL => true,
                AAREG_ContactModelGate.ROLE_EMPLOYER => true
            },
            null
        );
        AAREG_RoleAccessService.altinnOverride = new AltinnCalloutService(new AltinnStub(rightsDecision));
    }

    private with sharing class SharingProbe {
        private Integer visibleBatchCount(Id batchId) {
            return [SELECT COUNT() FROM AAREG_MessageUploadBatch__c WHERE Id = :batchId WITH SYSTEM_MODE];
        }
    }

    /**
     * Binds the batch to the signed-in user and authorized organization and persists only the token digest.
     *
     * @since 2026-11
     */
    @IsTest
    static void authorizedUploaderGetsAContextBoundToken() {
        enablePortal('Permit');
        User uploader = uploader();
        String token;
        System.runAs(uploader) {
            System.Test.startTest();
            token = AAREG_MessageUploadService.beginBatch('Employer', ORGANIZATION);
            System.Test.stopTest();
        }
        System.Assert.isTrue(Pattern.matches('^[a-f0-9]{64}$', token), 'The token must have 256 bits of randomness.');
        List<AAREG_MessageUploadBatch__c> batches = [
            SELECT Uploader__c, OrganizationNumber__c, RoleKey__c, TokenHash__c
            FROM AAREG_MessageUploadBatch__c
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(1, batches.size());
        System.Assert.areEqual(uploader.Id, batches[0].Uploader__c);
        System.Assert.areEqual(ORGANIZATION, batches[0].OrganizationNumber__c);
        System.Assert.areEqual('Employer', batches[0].RoleKey__c);
        System.Assert.areEqual(
            EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(token))),
            batches[0].TokenHash__c,
            'The database must store the digest, not the client token.'
        );
    }

    /**
     * Keeps a draft and its server-owned binding on the original organization after another selection.
     *
     * @since 2026-11
     */
    @IsTest
    static void draftRemainsBoundToItsOriginalOrganization() {
        enablePortal('Permit');
        User uploader = uploader();
        Account organizationAccount = new Account(
            Name = 'Synthetic organization',
            INT_OrganizationNumber__c = ORGANIZATION
        );
        insert as system organizationAccount;
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(uploader) {
            System.Test.startTest();
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
            System.Test.stopTest();
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update as system new User(Id = uploader.Id, LastUsedOrganization__c = '920000002');
        }
        Inquiry__c draft = [
            SELECT Status__c, CreatedByOrganizationNumber__c, AccountId__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        AAREG_MessageUploadBatch__c batch = [
            SELECT DraftInquiry__c, OrganizationNumber__c, Uploader__c, TokenHash__c
            FROM AAREG_MessageUploadBatch__c
            WHERE DraftInquiry__c = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual('Draft', draft.Status__c);
        System.Assert.areEqual(ORGANIZATION, draft.CreatedByOrganizationNumber__c);
        System.Assert.areEqual(organizationAccount.Id, draft.AccountId__c);
        System.Assert.areEqual(ORGANIZATION, batch.OrganizationNumber__c);
        System.Assert.areEqual(uploader.Id, batch.Uploader__c);
        System.Assert.areEqual(
            EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(context.token))),
            batch.TokenHash__c
        );
    }

    @IsTest
    static void authorizedSupportCreatesServerBoundDraftThroughController() {
        enablePortal('Permit');
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        User uploader = uploader();
        Id draftId;

        System.runAs(uploader) {
            System.Test.startTest();
            draftId = AAREG_contactSupportController.initBoundDraftRecord('Employer', ORGANIZATION);
            System.Test.stopTest();
        }

        Inquiry__c draft = [
            SELECT CreatedById, Status__c, CreatedByOrganizationNumber__c
            FROM Inquiry__c
            WHERE Id = :draftId
            WITH SYSTEM_MODE
        ];
        AAREG_MessageUploadBatch__c binding = [
            SELECT DraftInquiry__c, Uploader__c, RoleKey__c, OrganizationNumber__c
            FROM AAREG_MessageUploadBatch__c
            WHERE DraftInquiry__c = :draftId
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(uploader.Id, draft.CreatedById);
        System.Assert.areEqual('Draft', draft.Status__c);
        System.Assert.areEqual(ORGANIZATION, draft.CreatedByOrganizationNumber__c);
        System.Assert.areEqual(draftId, binding.DraftInquiry__c);
        System.Assert.areEqual(uploader.Id, binding.Uploader__c);
        System.Assert.areEqual('Employer', binding.RoleKey__c);
        System.Assert.areEqual(ORGANIZATION, binding.OrganizationNumber__c);
    }

    @IsTest
    static void missingSupportCannotCreateDraftThroughController() {
        enablePortal('Deny');
        Boolean denied = false;
        System.runAs(uploader()) {
            System.Test.startTest();
            try {
                AAREG_contactSupportController.initBoundDraftRecord('Employer', ORGANIZATION);
            } catch (AuraHandledException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(denied, 'Missing support access must be rejected.');
        System.Assert.areEqual(0, [SELECT COUNT() FROM Inquiry__c WITH SYSTEM_MODE]);
        System.Assert.areEqual(0, [SELECT COUNT() FROM AAREG_MessageUploadBatch__c WITH SYSTEM_MODE]);
    }

    /**
     * Rejects legacy draft creation using a different user's identity.
     *
     * @since 2026-12
     */
    @IsTest
    static void legacyDraftCannotUseAnotherUsersIdentity() {
        User user = uploader();
        Id anotherUserId = UserInfo.getUserId();
        Boolean denied = false;
        System.runAs(user) {
            System.Test.startTest();
            try {
                AAREG_contactSupportController.initDraftRecord(String.valueOf(anotherUserId));
            } catch (AuraHandledException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(denied, 'A draft must not be created using another user identity.');
        System.Assert.areEqual(0, [SELECT COUNT() FROM Inquiry__c WITH SYSTEM_MODE]);
    }

    /**
     * Preserves legacy draft creation for the signed-in user when the new portal is disabled.
     *
     * @since 2026-12
     */
    @IsTest
    static void legacyDraftCanUseSignedInUserWhenPortalIsDisabled() {
        AAREG_ContactModelTestDataFactory.setFlags(
            new Map<String, Boolean>{ AAREG_ContactModelGate.ENTRY_PORTAL => false },
            null
        );
        User user = uploader();
        Id draftId;
        System.runAs(user) {
            System.Test.startTest();
            draftId = AAREG_contactSupportController.initDraftRecord(String.valueOf(user.Id));
            System.Test.stopTest();
        }
        Inquiry__c draft = [
            SELECT CreatedById, CreatedByOrganizationNumber__c, Status__c
            FROM Inquiry__c
            WHERE Id = :draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual(user.Id, draft.CreatedById);
        System.Assert.areEqual(ORGANIZATION, draft.CreatedByOrganizationNumber__c);
        System.Assert.areEqual('Draft', draft.Status__c);
    }

    /**
     * Accepts the signed-in user's equivalent 15-character Salesforce identifier.
     *
     * @since 2026-12
     */
    @IsTest
    static void legacyDraftAcceptsShortSignedInUserIdentity() {
        User user = uploader();
        Id draftId;
        System.runAs(user) {
            System.Test.startTest();
            draftId = AAREG_contactSupportController.initDraftRecord(String.valueOf(user.Id).substring(0, 15));
            System.Test.stopTest();
        }
        Inquiry__c draft = [
            SELECT CreatedById, CreatedByOrganizationNumber__c
            FROM Inquiry__c
            WHERE Id = :draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual(user.Id, draft.CreatedById);
        System.Assert.areEqual(ORGANIZATION, draft.CreatedByOrganizationNumber__c);
    }

    /**
     * Rejects direct legacy draft creation when the user has no support access.
     *
     * @since 2026-12
     */
    @IsTest
    static void missingSupportCannotCreateLegacyDraft() {
        enablePortal('Deny');
        User user = uploader();
        Boolean denied = false;
        System.runAs(user) {
            System.Test.startTest();
            AAREG_RoleAccessService.Decision decision = AAREG_RoleAccessService.decide('Employer', ORGANIZATION);
            System.Assert.isFalse(decision.capabilities.contains('SUPPORT'));
            try {
                AAREG_contactSupportController.initDraftRecord(String.valueOf(user.Id));
            } catch (AuraHandledException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(denied, 'Missing support access must reject the legacy draft entry point.');
        System.Assert.areEqual(0, [SELECT COUNT() FROM Inquiry__c WITH SYSTEM_MODE]);
    }

    /**
     * Rejects direct submission of an unbound draft when the user has no support access.
     *
     * @since 2026-12
     */
    @IsTest
    static void missingSupportCannotSubmitLegacyDraft() {
        enablePortal('Deny');
        User user = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        Inquiry__c draft = new Inquiry__c(
            Subject__c = 'Synthetic draft',
            Status__c = 'Draft',
            CreatedByOrganizationNumber__c = ORGANIZATION
        );
        Boolean denied = false;
        System.runAs(user) {
            insert as user draft;
            System.Test.startTest();
            AAREG_RoleAccessService.Decision decision = AAREG_RoleAccessService.decide('Employer', ORGANIZATION);
            System.Assert.isFalse(decision.capabilities.contains('SUPPORT'));
            try {
                AAREG_contactSupportController.createFinalInquiry(
                    String.valueOf(user.Id),
                    draft.Id,
                    JSON.serialize(
                        new Map<String, Object>{
                            'Subject__c' => 'Synthetic inquiry',
                            'InquiryDescription__c' => 'Synthetic message'
                        }
                    )
                );
            } catch (AuraHandledException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }
        Inquiry__c storedDraft = [
            SELECT Status__c
            FROM Inquiry__c
            WHERE Id = :draft.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.isTrue(denied, 'Missing support access must reject the legacy submission entry point.');
        System.Assert.areEqual('Draft', storedDraft.Status__c);
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM Thread__c WHERE CRM_Related_Object__c = :draft.Id WITH SYSTEM_MODE]
        );
    }

    /**
     * Rejects a form for the old organization before creating any upload batch.
     *
     * @since 2026-11
     */
    @IsTest
    static void changedOrganizationCreatesNoBatch() {
        enablePortal('Permit');
        User uploader = uploader();
        update as system new User(Id = uploader.Id, LastUsedOrganization__c = '920000002');
        Boolean rejected = false;
        System.runAs(uploader) {
            System.Test.startTest();
            try {
                AAREG_MessageUploadService.beginBatch('Employer', ORGANIZATION);
            } catch (AAREG_MessageUploadService.UploadContextException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(rejected, 'A form for another organization must be rejected.');
        System.Assert.areEqual(0, [SELECT COUNT() FROM AAREG_MessageUploadBatch__c WITH SYSTEM_MODE]);
    }

    /**
     * Creates no batch when Altinn does not grant support access.
     *
     * @since 2026-11
     */
    @IsTest
    static void missingSupportAccessCreatesNoBatch() {
        enablePortal('Deny');
        Boolean rejected = false;
        System.runAs(uploader()) {
            System.Test.startTest();
            try {
                AAREG_MessageUploadService.beginBatch('Employer', ORGANIZATION);
            } catch (AAREG_RoleAccessService.AccessDeniedException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(rejected);
        System.Assert.areEqual(0, [SELECT COUNT() FROM AAREG_MessageUploadBatch__c WITH SYSTEM_MODE]);
    }

    /**
     * Keeps the new upload path unavailable to a minimum-access user when the pilot is off.
     *
     * @since 2026-11
     */
    @IsTest
    static void disabledPilotCreatesNoBatch() {
        User minimumAccessUser = AAREG_ContactModelTestDataFactory.createMinimumAccessUser('NoUpload', null);
        AAREG_ContactModelTestDataFactory.setFlags(
            new Map<String, Boolean>{ AAREG_ContactModelGate.ENTRY_PORTAL => false },
            null
        );
        Boolean rejected = false;
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            try {
                AAREG_MessageUploadService.beginBatch('Employer', ORGANIZATION);
            } catch (AAREG_RoleAccessService.AccessDeniedException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(rejected);
        System.Assert.areEqual(0, [SELECT COUNT() FROM AAREG_MessageUploadBatch__c WITH SYSTEM_MODE]);
    }

    /**
     * Prevents direct client creation of server-owned provenance records.
     *
     * @since 2026-11
     */
    @IsTest
    static void uploaderCannotForgeABatch() {
        User uploader = uploader();
        Boolean rejected = false;
        System.runAs(uploader) {
            System.Test.startTest();
            try {
                insert as user new AAREG_MessageUploadBatch__c(
                    Uploader__c = uploader.Id,
                    OrganizationNumber__c = ORGANIZATION,
                    RoleKey__c = 'Employer',
                    TokenHash__c = 'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff'
                );
            } catch (DmlException error) {
                rejected = true;
            } catch (System.SecurityException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(rejected, 'A portal user must have no direct create access to the batch object.');
        System.Assert.areEqual(0, [SELECT COUNT() FROM AAREG_MessageUploadBatch__c WITH SYSTEM_MODE]);
    }

    /**
     * Prevents an uploader from changing the organization on a server-owned binding.
     *
     * @since 2026-11
     */
    @IsTest
    static void uploaderCannotChangeTheBoundOrganization() {
        enablePortal('Permit');
        User uploader = uploader();
        System.runAs(uploader) {
            AAREG_MessageUploadService.beginBatch('Employer', ORGANIZATION);
        }
        AAREG_MessageUploadBatch__c batch = [
            SELECT Id
            FROM AAREG_MessageUploadBatch__c
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        Boolean rejected = false;
        System.runAs(uploader) {
            System.Test.startTest();
            try {
                update as user new AAREG_MessageUploadBatch__c(Id = batch.Id, OrganizationNumber__c = '920000002');
            } catch (DmlException error) {
                rejected = true;
            } catch (System.SecurityException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(rejected, 'A portal user must not be able to change the server-owned organization.');
        batch = [
            SELECT OrganizationNumber__c
            FROM AAREG_MessageUploadBatch__c
            WHERE Id = :batch.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual(ORGANIZATION, batch.OrganizationNumber__c);
    }

    /**
     * Keeps a draft with its original organization when its owner updates it after switching organizations.
     *
     * @since 2026-12
     */
    @IsTest
    static void ownerCanUpdateOriginalDraftAfterSwitchingOrganization() {
        enablePortal('Permit');
        AAREG_RoleAccessService.altinnOverride = new AltinnCalloutService(new AltinnStub('Permit', ORGANIZATION));
        User uploader = uploader();
        Account originalAccount = new Account(
            Name = 'Synthetic organization',
            INT_OrganizationNumber__c = ORGANIZATION
        );
        insert as system originalAccount;
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(uploader) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update as system new User(Id = uploader.Id, LastUsedOrganization__c = '920000002');
        }

        System.runAs(uploader) {
            System.Test.startTest();
            AAREG_contactSupportController.updateDraftRecord(
                context.draftId,
                JSON.serialize(new Map<String, Object>{ 'InquiryDescription__c' => 'Original organization draft' })
            );
            System.Test.stopTest();
        }

        Inquiry__c draft = [
            SELECT InquiryDescription__c, CreatedByOrganizationNumber__c, AccountId__c, Status__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual('Original organization draft', draft.InquiryDescription__c);
        System.Assert.areEqual(ORGANIZATION, draft.CreatedByOrganizationNumber__c);
        System.Assert.areEqual(originalAccount.Id, draft.AccountId__c);
        System.Assert.areEqual('Draft', draft.Status__c);
    }

    /**
     * Rejects a draft update after a switch when the original organization's access is revoked.
     *
     * @since 2026-12
     */
    @IsTest
    static void revokedOriginalAccessCannotUpdateDraftAfterSwitch() {
        enablePortal('Permit');
        User uploader = uploader();
        Account organizationAccount = new Account(
            Name = 'Synthetic organization',
            INT_OrganizationNumber__c = ORGANIZATION
        );
        insert as system organizationAccount;
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(uploader) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update as system new User(Id = uploader.Id, LastUsedOrganization__c = '920000002');
        }
        AAREG_RoleAccessService.altinnOverride = new AltinnCalloutService(new AltinnStub('Permit', '920000002'));

        Boolean rejected = false;
        System.runAs(uploader) {
            System.Test.startTest();
            try {
                AAREG_contactSupportController.updateDraftRecord(
                    context.draftId,
                    JSON.serialize(new Map<String, Object>{ 'InquiryDescription__c' => 'Must not be saved' })
                );
            } catch (AuraHandledException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }

        Inquiry__c draft = [
            SELECT InquiryDescription__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.isTrue(rejected, 'Updates must be rejected when access to the bound organization is revoked.');
        System.Assert.isNull(draft.InquiryDescription__c, 'Rejected metadata must not be persisted.');
    }

    /**
     * Rejects an update when a visible draft has an inaccessible binding owned by another uploader.
     *
     * @since 2026-12
     */
    @IsTest
    static void inaccessibleBindingCannotBypassDraftOwnership() {
        enablePortal('Permit');
        User uploader = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(uploader) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        AAREG_MessageUploadBatch__c batch = [
            SELECT Id
            FROM AAREG_MessageUploadBatch__c
            WHERE DraftInquiry__c = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        update as system new AAREG_MessageUploadBatch__c(
            Id = batch.Id,
            OwnerId = UserInfo.getUserId(),
            Uploader__c = UserInfo.getUserId()
        );

        Boolean rejected = false;
        System.runAs(uploader) {
            System.Assert.areEqual(
                1,
                [SELECT COUNT() FROM Inquiry__c WHERE Id = :context.draftId WITH USER_MODE],
                'The draft must be visible to exercise the hidden-binding case.'
            );
            System.Assert.areEqual(
                0,
                new SharingProbe().visibleBatchCount(batch.Id),
                'The binding must be hidden by sharing for this scenario.'
            );
            System.Test.startTest();
            try {
                AAREG_contactSupportController.updateDraftRecord(
                    context.draftId,
                    JSON.serialize(new Map<String, Object>{ 'InquiryDescription__c' => 'Must not be saved' })
                );
            } catch (AuraHandledException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }
        Inquiry__c draft = [
            SELECT InquiryDescription__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.isTrue(rejected, 'A hidden binding must not bypass the uploader check.');
        System.Assert.isNull(draft.InquiryDescription__c);
    }

    /**
     * Rejects an unbound draft at the strict submission boundary.
     *
     * @since 2026-12
     */
    @IsTest
    static void unboundDraftIsRejectedAtSubmissionBoundary() {
        enablePortal('Permit');
        User user = uploader();
        Inquiry__c draft = new Inquiry__c(
            Subject__c = 'Synthetic draft',
            Status__c = 'Draft',
            CreatedByOrganizationNumber__c = ORGANIZATION
        );
        Boolean denied = false;
        System.runAs(user) {
            insert as user draft;
            System.Test.startTest();
            try {
                AAREG_MessageUploadService.requireBoundDraftForSubmission(draft.Id);
            } catch (AAREG_MessageUploadService.UploadContextException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(denied, 'A draft without a server-owned binding must not pass the submission boundary.');
        Inquiry__c storedDraft = [
            SELECT Status__c
            FROM Inquiry__c
            WHERE Id = :draft.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual('Draft', storedDraft.Status__c);
    }

    /**
     * Rejects a bound draft when its owner's support access has been revoked.
     *
     * @since 2026-12
     */
    @IsTest
    static void revokedSupportCannotPassSubmissionBoundary() {
        enablePortal('Permit');
        User user = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        AAREG_RoleAccessService.altinnOverride = new AltinnCalloutService(new AltinnStub('Deny'));
        Boolean denied = false;
        System.runAs(user) {
            System.Test.startTest();
            try {
                AAREG_MessageUploadService.requireBoundDraftForSubmission(context.draftId);
            } catch (AAREG_RoleAccessService.AccessDeniedException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(denied, 'The bound organization must still grant support access.');
    }

    /**
     * Rejects a bound draft when the rights source is unavailable.
     *
     * @since 2026-12
     */
    @IsTest
    static void technicalFailureCannotPassSubmissionBoundary() {
        enablePortal('Permit');
        User user = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        AAREG_RoleAccessService.altinnOverride = new AltinnCalloutService(new AltinnFailureStub());
        String failure;
        System.runAs(user) {
            System.Test.startTest();
            try {
                AAREG_MessageUploadService.requireBoundDraftForSubmission(context.draftId);
            } catch (AAREG_RoleAccessService.AccessDeniedException expected) {
                failure = expected.getMessage();
            }
            System.Test.stopTest();
        }
        System.Assert.areEqual(
            AAREG_RoleAccessService.TECHNICAL_ERROR,
            failure,
            'A failed rights source must not grant access or be presented as a definitive denial.'
        );
    }

    /**
     * Rejects submission when the server binding belongs to a different uploader.
     *
     * @since 2026-12
     */
    @IsTest
    static void anotherUploaderCannotPassSubmissionBoundary() {
        enablePortal('Permit');
        User user = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        AAREG_MessageUploadBatch__c binding = [
            SELECT Id
            FROM AAREG_MessageUploadBatch__c
            WHERE DraftInquiry__c = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        update as system new AAREG_MessageUploadBatch__c(
            Id = binding.Id,
            OwnerId = UserInfo.getUserId(),
            Uploader__c = UserInfo.getUserId()
        );
        Boolean denied = false;
        System.runAs(user) {
            System.Assert.areEqual(
                0,
                new SharingProbe().visibleBatchCount(binding.Id),
                'The binding must be hidden to verify that sharing cannot bypass the check.'
            );
            System.Test.startTest();
            try {
                AAREG_MessageUploadService.requireBoundDraftForSubmission(context.draftId);
            } catch (AAREG_MessageUploadService.UploadContextException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(denied, 'A hidden binding for another uploader must be rejected.');
    }

    /**
     * Accepts the owner's bound draft while the original organization still grants support.
     *
     * @since 2026-12
     */
    @IsTest
    static void authorizedOwnerPassesSubmissionBoundary() {
        enablePortal('Permit');
        User user = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
            System.Test.startTest();
            AAREG_MessageUploadService.requireBoundDraftForSubmission(context.draftId);
            System.Test.stopTest();
        }
        Inquiry__c draft = [
            SELECT Status__c, CreatedByOrganizationNumber__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual('Draft', draft.Status__c);
        System.Assert.areEqual(ORGANIZATION, draft.CreatedByOrganizationNumber__c);
    }

    /**
     * Creates a thread and initial message when the authorized owner submits a bound draft.
     *
     * @since 2026-12
     */
    @IsTest
    static void authorizedOwnerSubmitsBoundDraftWithMessage() {
        enablePortal('Permit');
        User user = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        Id result;
        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
            System.Test.startTest();
            result = AAREG_contactSupportController.createFinalInquiry(
                String.valueOf(user.Id),
                context.draftId,
                JSON.serialize(
                    new Map<String, Object>{
                        'Subject__c' => 'Synthetic subject',
                        'InquiryDescription__c' => 'Synthetic message'
                    }
                )
            );
            System.Test.stopTest();
        }

        Inquiry__c submitted = [
            SELECT Status__c, CreatedByOrganizationNumber__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        List<Thread__c> threads = [
            SELECT Id, AAREG_Thread_Subject__c
            FROM Thread__c
            WHERE CRM_Related_Object__c = :context.draftId
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(context.draftId, result);
        System.Assert.areEqual('New', submitted.Status__c);
        System.Assert.areEqual(ORGANIZATION, submitted.CreatedByOrganizationNumber__c);
        System.Assert.areEqual(1, threads.size());
        System.Assert.areEqual('Synthetic subject', threads[0].AAREG_Thread_Subject__c);
        Id threadId = threads[0].Id;
        List<Message__c> messages = [
            SELECT CRM_Message_Text__c
            FROM Message__c
            WHERE CRM_Thread__c = :threadId
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(1, messages.size());
        System.Assert.areEqual('Synthetic message', messages[0].CRM_Message_Text__c);
    }

    /**
     * Rejects legacy finalization when the L1 server boundary is enabled.
     *
     * @since 2026-12
     */
    @IsTest
    static void l1PilotCannotSubmitThroughLegacyFinalizer() {
        enablePortal('Permit');
        User user = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        enableL1SubmissionFlag();
        AAREG_contactSupportController.forceSkipFinalInquiryThreadCreation = true;
        Boolean denied = false;

        System.runAs(user) {
            System.Test.startTest();
            try {
                AAREG_contactSupportController.createFinalInquiry(
                    user.Id,
                    context.draftId,
                    JSON.serialize(new Map<String, Object>{ 'InquiryDescription__c' => 'Synthetic message' })
                );
            } catch (AuraHandledException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(denied, 'The pilot must not bypass the L1 server boundary through the legacy submit API.');
        System.Assert.areEqual(
            'Draft',
            [SELECT Status__c FROM Inquiry__c WHERE Id = :context.draftId WITH SYSTEM_MODE].Status__c
        );
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM Thread__c WHERE CRM_Related_Object__c = :context.draftId WITH SYSTEM_MODE]
        );
    }

    /**
     * Rejects legacy draft creation when the L1 server boundary is enabled.
     *
     * @since 2026-12
     */
    @IsTest
    static void l1PilotCannotCreateDraftThroughLegacyEntryPoint() {
        enablePortal('Permit');
        enableL1SubmissionFlag();
        User user = uploader();
        Boolean denied = false;

        System.runAs(user) {
            System.Test.startTest();
            try {
                AAREG_contactSupportController.initDraftRecord(user.Id);
            } catch (AuraHandledException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(denied, 'The pilot must create drafts through the bound server entry point.');
        System.Assert.areEqual(0, [SELECT COUNT() FROM Inquiry__c WITH SYSTEM_MODE]);
    }

    /**
     * Finalizes a bound general inquiry and its initial thread message in one request without attachments.
     *
     * @since 2026-12
     */
    @IsTest
    static void l1PilotSubmitsBoundGeneralInquiryAtomically() {
        enablePortal('Permit');
        enableL1SubmissionFlag();
        User user = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
            System.Test.startTest();
            AAREG_contactSupportController.submitL1SupportInquiry(
                context.draftId,
                null,
                l1Metadata('Generelt spørsmål')
            );
            System.Test.stopTest();
        }

        Inquiry__c submitted = [
            SELECT Status__c, Subject__c, InquiryDescription__c, Email__c, TypeOfInquiry__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        Thread__c thread = [
            SELECT Id, AAREG_Thread_Subject__c
            FROM Thread__c
            WHERE CRM_Related_Object__c = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        Message__c message = [
            SELECT CRM_Message_Text__c
            FROM Message__c
            WHERE CRM_Thread__c = :thread.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual('New', submitted.Status__c);
        System.Assert.areEqual('Synthetic subject', submitted.Subject__c);
        System.Assert.areEqual('Synthetic message', submitted.InquiryDescription__c);
        System.Assert.areEqual('sender@example.invalid', submitted.Email__c);
        System.Assert.areEqual('Generelt spørsmål', submitted.TypeOfInquiry__c);
        System.Assert.areEqual('Synthetic subject', thread.AAREG_Thread_Subject__c);
        System.Assert.areEqual('Synthetic message', message.CRM_Message_Text__c);
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :context.draftId WITH SYSTEM_MODE]
        );
    }

    /**
     * Rejects L1 submission when a file is already linked to the bound draft.
     *
     * @since 2026-12
     */
    @IsTest
    static void l1PilotRejectsBoundDraftWithUploadedFiles() {
        enablePortal('Permit');
        enableL1SubmissionFlag();
        User user = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        ContentVersion version = new ContentVersion(
            Title = 'Synthetic attachment',
            PathOnClient = 'synthetic.txt',
            VersionData = Blob.valueOf('synthetic')
        );
        insert as system version;
        Id documentId = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :version.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ]
        .ContentDocumentId;
        insert as system new ContentDocumentLink(
            ContentDocumentId = documentId,
            LinkedEntityId = context.draftId,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );
        System.Assert.areEqual(
            1,
            [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :context.draftId WITH SYSTEM_MODE],
            'The test file must be linked before the text-only submission is attempted.'
        );
        Boolean fileCheckRejected = false;
        System.runAs(user) {
            try {
                AAREG_MessageUploadService.requireNoUploadedFiles(context.draftId);
            } catch (AAREG_MessageUploadService.UploadContextException expected) {
                fileCheckRejected = true;
            }
        }
        System.Assert.isTrue(fileCheckRejected, 'The server must detect links hidden by record sharing.');
        Boolean denied = false;

        System.runAs(user) {
            System.Test.startTest();
            try {
                AAREG_contactSupportController.submitL1SupportInquiry(
                    context.draftId,
                    null,
                    l1Metadata('Generelt spørsmål')
                );
            } catch (AuraHandledException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(denied, 'The text-only L1 path must not submit uploaded files.');
        System.Assert.areEqual(
            'Draft',
            [SELECT Status__c FROM Inquiry__c WHERE Id = :context.draftId WITH SYSTEM_MODE].Status__c
        );
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM Thread__c WHERE CRM_Related_Object__c = :context.draftId WITH SYSTEM_MODE]
        );
    }

    /**
     * Links application support to an accessible application in the bound organization.
     *
     * @since 2026-12
     */
    @IsTest
    static void l1PilotSubmitsApplicationSupportForBoundOrganization() {
        enablePortal('Permit');
        enableL1SubmissionFlag();
        User user = uploader();
        Account organizationAccount = new Account(
            Name = 'Synthetic organization',
            INT_OrganizationNumber__c = ORGANIZATION
        );
        insert as system organizationAccount;
        Application__c application = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            user,
            organizationAccount,
            'sender@example.invalid'
        );
        application.OrganizationNumber__c = ORGANIZATION;
        update as system application;
        Application__c applicationContext = [
            SELECT OrganizationNumber__c, Status__c
            FROM Application__c
            WHERE Id = :application.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.runAs(user) {
            System.Assert.areEqual(
                1,
                [SELECT COUNT() FROM Application__c WHERE Id = :application.Id WITH USER_MODE],
                'The submitting user must be able to access the selected application.'
            );
        }
        System.Assert.areEqual(ORGANIZATION, applicationContext.OrganizationNumber__c);
        AAREG_MessageUploadService.DraftContext context;

        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
            System.Test.startTest();
            AAREG_contactSupportController.submitL1SupportInquiry(
                context.draftId,
                application.Id,
                l1Metadata('Søknad under behandling')
            );
            System.Test.stopTest();
        }

        Thread__c thread = [
            SELECT Id, CRM_Related_Object__c, AAREG_Thread_Subject__c
            FROM Thread__c
            WHERE CRM_Related_Object__c = :application.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        Message__c message = [
            SELECT CRM_Message_Text__c
            FROM Message__c
            WHERE CRM_Thread__c = :thread.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual(application.Id, thread.CRM_Related_Object__c);
        System.Assert.areEqual('Synthetic subject', thread.AAREG_Thread_Subject__c);
        System.Assert.areEqual('Synthetic message', message.CRM_Message_Text__c);
        System.Assert.areEqual(0, [SELECT COUNT() FROM Inquiry__c WHERE Id = :context.draftId WITH SYSTEM_MODE]);
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM AAREG_MessageUploadBatch__c WHERE DraftInquiry__c = :context.draftId WITH SYSTEM_MODE]
        );
    }

    /**
     * Rejects an accessible application that belongs to a different organization than the bound draft.
     *
     * @since 2026-12
     */
    @IsTest
    static void l1PilotCannotSubmitApplicationSupportAcrossOrganizations() {
        enablePortal('Permit');
        enableL1SubmissionFlag();
        User user = uploader();
        Account authorizedOrganization = new Account(
            Name = 'Authorized synthetic organization',
            INT_OrganizationNumber__c = ORGANIZATION
        );
        Account otherOrganization = new Account(
            Name = 'Other synthetic organization',
            INT_OrganizationNumber__c = '920000002'
        );
        insert as system new List<Account>{ authorizedOrganization, otherOrganization };
        Application__c application = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            user,
            otherOrganization,
            'sender@example.invalid'
        );
        application.OrganizationNumber__c = '920000002';
        update as system application;
        System.runAs(user) {
            System.Assert.areEqual(
                1,
                [SELECT COUNT() FROM Application__c WHERE Id = :application.Id WITH USER_MODE],
                'The application should be accessible so the organization check is the rejecting condition.'
            );
        }
        AAREG_MessageUploadService.DraftContext context;
        Boolean denied = false;

        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
            System.Test.startTest();
            try {
                AAREG_contactSupportController.submitL1SupportInquiry(
                    context.draftId,
                    application.Id,
                    l1Metadata('Søknad under behandling')
                );
            } catch (AuraHandledException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(denied, 'An application from another organization must not receive the message.');
        System.Assert.areEqual(
            'Draft',
            [SELECT Status__c FROM Inquiry__c WHERE Id = :context.draftId WITH SYSTEM_MODE].Status__c
        );
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM Thread__c WHERE CRM_Related_Object__c = :application.Id WITH SYSTEM_MODE]
        );
    }

    /**
     * Rejects a bound draft submission when support access is revoked after draft creation.
     *
     * @since 2026-12
     */
    @IsTest
    static void revokedSupportCannotSubmitBoundDraft() {
        enablePortal('Permit');
        User user = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(user) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        AAREG_RoleAccessService.altinnOverride = new AltinnCalloutService(new AltinnStub('Deny'));

        Boolean denied = false;
        System.runAs(user) {
            System.Test.startTest();
            try {
                AAREG_contactSupportController.createFinalInquiry(
                    String.valueOf(user.Id),
                    context.draftId,
                    JSON.serialize(new Map<String, Object>{ 'InquiryDescription__c' => 'Must not be submitted' })
                );
            } catch (AuraHandledException expected) {
                denied = true;
            }
            System.Test.stopTest();
        }

        Inquiry__c draft = [
            SELECT Status__c, InquiryDescription__c, CreatedByOrganizationNumber__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.isTrue(denied, 'Submission must be rejected when support access is revoked.');
        System.Assert.areEqual('Draft', draft.Status__c);
        System.Assert.isNull(draft.InquiryDescription__c);
        System.Assert.areEqual(ORGANIZATION, draft.CreatedByOrganizationNumber__c);
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM Thread__c WHERE CRM_Related_Object__c = :context.draftId WITH SYSTEM_MODE]
        );
    }

    /**
     * Rejects final submission of a bound draft after the uploader selects another organization.
     *
     * @since 2026-11
     */
    @IsTest
    static void changedOrganizationCannotSubmitBoundDraft() {
        enablePortal('Permit');
        User uploader = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(uploader) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update as system new User(Id = uploader.Id, LastUsedOrganization__c = '920000002');
        }

        AAREG_contactSupportController.forceSkipFinalInquiryThreadCreation = true;
        Boolean rejected = false;
        System.runAs(uploader) {
            System.Test.startTest();
            try {
                AAREG_contactSupportController.createFinalInquiry(
                    uploader.Id,
                    context.draftId,
                    JSON.serialize(new Map<String, Object>{ 'InquiryDescription__c' => 'Must not be submitted' })
                );
            } catch (AuraHandledException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }

        Inquiry__c draft = [
            SELECT Status__c, InquiryDescription__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.isTrue(rejected, 'A draft bound to the previous organization must not be submitted.');
        System.Assert.areEqual('Draft', draft.Status__c, 'A rejected submission must leave the draft unchanged.');
        System.Assert.isNull(draft.InquiryDescription__c, 'Rejected submission text must not be persisted.');
    }

    /**
     * Submits a bound draft when the uploader remains in the originally authorized organization.
     *
     * @since 2026-11
     */
    @IsTest
    static void activeOrganizationCanSubmitBoundDraft() {
        enablePortal('Permit');
        User uploader = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(uploader) {
            System.Test.startTest();
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
            System.Test.stopTest();
        }

        AAREG_contactSupportController.forceSkipFinalInquiryThreadCreation = true;
        System.runAs(uploader) {
            AAREG_contactSupportController.createFinalInquiry(
                uploader.Id,
                context.draftId,
                JSON.serialize(new Map<String, Object>{ 'InquiryDescription__c' => 'Submitted text' })
            );
        }

        Inquiry__c submitted = [
            SELECT Status__c, InquiryDescription__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual('New', submitted.Status__c);
        System.Assert.areEqual('Submitted text', submitted.InquiryDescription__c);
    }

    private static void enableL1SubmissionFlag() {
        AAREG_ContactModelTestDataFactory.setFlags(
            new Map<String, Boolean>{
                AAREG_ContactModelGate.ENTRY_PORTAL => true,
                AAREG_ContactModelGate.ROLE_EMPLOYER => true,
                'AAREG_L1_SupportSubmission' => true
            },
            null
        );
    }

    private static String l1Metadata(String inquiryType) {
        return JSON.serialize(
            new Map<String, Object>{
                'Subject__c' => 'Synthetic subject',
                'InquiryDescription__c' => 'Synthetic message',
                'Email__c' => 'sender@example.invalid',
                'TypeOfInquiry__c' => inquiryType
            }
        );
    }

    /**
     * Rejects linking uploaded files to a bound draft after the uploader selects another organization.
     *
     * @since 2026-11
     */
    @IsTest
    static void changedOrganizationCannotLinkFilesToBoundDraft() {
        enablePortal('Permit');
        User uploader = uploader();
        insert as system new Account(Name = 'Synthetic organization', INT_OrganizationNumber__c = ORGANIZATION);
        AAREG_MessageUploadService.DraftContext context;
        System.runAs(uploader) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        ContentVersion version = new ContentVersion(
            Title = 'Synthetic attachment',
            PathOnClient = 'synthetic.txt',
            VersionData = Blob.valueOf('synthetic')
        );
        insert as system version;
        Id documentId = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :version.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ]
        .ContentDocumentId;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update as system new User(Id = uploader.Id, LastUsedOrganization__c = '920000002');
        }

        Boolean rejected = false;
        System.runAs(uploader) {
            System.Test.startTest();
            try {
                AAREG_contactSupportController.enrichUploadedFiles(new List<Id>{ documentId }, context.draftId);
            } catch (AuraHandledException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }

        Integer links = [
            SELECT COUNT()
            FROM ContentDocumentLink
            WHERE ContentDocumentId = :documentId AND LinkedEntityId = :context.draftId
            WITH SYSTEM_MODE
        ];
        System.Assert.isTrue(rejected, 'Files must not be linked to a draft bound to the previous organization.');
        System.Assert.areEqual(0, links, 'A rejected link request must not create a file link.');
        Integer organizationRejections = 0;
        for (Application_Log__c log : [SELECT Log_Message__c FROM Application_Log__c WITH SYSTEM_MODE]) {
            if (log.Log_Message__c?.contains('The selected organization has changed.') == true) {
                organizationRejections++;
            }
        }
        System.Assert.areEqual(
            1,
            organizationRejections,
            'The bound organization must be validated before any file access is attempted.'
        );
    }

    /**
     * Rejects a bound draft whose account is changed to another organization.
     *
     * @since 2026-11
     */
    @IsTest
    static void accountForAnotherOrganizationCannotUpdateBoundDraft() {
        enablePortal('Permit');
        User uploader = uploader();
        Account originalAccount = new Account(
            Name = 'Original synthetic organization',
            INT_OrganizationNumber__c = ORGANIZATION
        );
        Account otherAccount = new Account(
            Name = 'Other synthetic organization',
            INT_OrganizationNumber__c = '920000002'
        );
        insert as system new List<Account>{ originalAccount, otherAccount };

        AAREG_MessageUploadService.DraftContext context;
        System.runAs(uploader) {
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
        }
        update as system new Inquiry__c(Id = context.draftId, AccountId__c = otherAccount.Id);

        Boolean rejected = false;
        System.runAs(uploader) {
            System.Test.startTest();
            try {
                AAREG_MessageUploadService.validateDraftForUpdate(context.draftId);
            } catch (AAREG_MessageUploadService.UploadContextException error) {
                rejected = true;
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(rejected, 'A bound draft must not be redirected to another organization.');
    }

    /**
     * Saves draft metadata when the uploader remains in the originally authorized organization.
     *
     * @since 2026-11
     */
    @IsTest
    static void activeOrganizationCanUpdateBoundDraft() {
        enablePortal('Permit');
        User uploader = uploader();
        Account organizationAccount = new Account(
            Name = 'Synthetic organization',
            INT_OrganizationNumber__c = ORGANIZATION
        );
        insert as system organizationAccount;

        AAREG_MessageUploadService.DraftContext context;
        Id updatedDraftId;
        System.runAs(uploader) {
            System.Test.startTest();
            context = AAREG_MessageUploadService.beginDraft('Employer', ORGANIZATION);
            System.Test.stopTest();
        }

        Inquiry__c draftBeforeUpdate = [
            SELECT CreatedByOrganizationNumber__c, AccountId__c
            FROM Inquiry__c
            WHERE Id = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        Account boundAccount = [
            SELECT INT_OrganizationNumber__c
            FROM Account
            WHERE Id = :draftBeforeUpdate.AccountId__c
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        AAREG_MessageUploadBatch__c batch = [
            SELECT OrganizationNumber__c
            FROM AAREG_MessageUploadBatch__c
            WHERE DraftInquiry__c = :context.draftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual(ORGANIZATION, draftBeforeUpdate.CreatedByOrganizationNumber__c);
        System.Assert.areEqual(ORGANIZATION, batch.OrganizationNumber__c);
        System.Assert.areEqual(
            ORGANIZATION,
            boundAccount.INT_OrganizationNumber__c,
            'The draft must be linked to the account for its bound organization.'
        );

        System.runAs(uploader) {
            AAREG_MessageUploadService.validateDraftForUpdate(context.draftId);
            updatedDraftId = AAREG_contactSupportController.updateDraftRecord(
                context.draftId,
                JSON.serialize(new Map<String, Object>{ 'InquiryDescription__c' => 'Bound draft text' })
            );
        }

        Inquiry__c draft = [
            SELECT InquiryDescription__c
            FROM Inquiry__c
            WHERE Id = :updatedDraftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual(context.draftId, updatedDraftId);
        System.Assert.areEqual('Bound draft text', draft.InquiryDescription__c);
    }
}
