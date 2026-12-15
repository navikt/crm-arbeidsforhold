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

        private AltinnStub(String rightsDecision) {
            this.rightsDecision = rightsDecision;
        }

        public Object getOrganizations(String personIdent) {
            return null;
        }

        public Object getRights(String personIdent, String organizationNumber, String serviceCode) {
            AltinnCalloutService.AltinnRightsResponse response = new AltinnCalloutService.AltinnRightsResponse();
            response.success = true;
            AltinnCalloutService.Right right = new AltinnCalloutService.Right();
            right.Action = 'Access';
            right.Decision = rightsDecision;
            response.rights = new List<AltinnCalloutService.Right>{ right };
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
                AAREG_ContactModelGate.MASTER => true,
                AAREG_ContactModelGate.ENTRY_PORTAL => true,
                AAREG_ContactModelGate.ROLE_EMPLOYER => true
            },
            null
        );
        AAREG_RoleAccessService.altinnOverride = new AltinnCalloutService(new AltinnStub(rightsDecision));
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
            new Map<String, Boolean>{
                AAREG_ContactModelGate.MASTER => true,
                AAREG_ContactModelGate.ENTRY_PORTAL => false
            },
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
     * Rejects metadata updates to a bound draft after the uploader selects another organization.
     *
     * @since 2026-11
     */
    @IsTest
    static void changedOrganizationCannotUpdateBoundDraft() {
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
        System.Assert.isTrue(rejected, 'A draft bound to the previous organization must reject further updates.');
        System.Assert.isNull(draft.InquiryDescription__c, 'Rejected metadata must not be persisted.');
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
