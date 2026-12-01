/**
 * Controller for the Aa-registeret Experience Cloud home page.
 * Provides access checks, sharing of agreements and related contacts, and
 * last-used-organization tracking for external community users.
 *
 * Runs `without sharing` because it must share records with community users
 * who would not otherwise have access through standard sharing rules.
 * This system-mode boundary is intentional and requires separate CRUD/FLS review;
 * this class must not be changed to user mode without validating the sharing contract.
 *
 * @author Jordan Mathews
 * @author Erik Fladby
 * @author Kenneth Sørensen
 * @author Ann Kristin Olsen
 * @since May 2021
 * @group AAREG External Access
 */
public without sharing class AAREG_HomeController {
    public static final String DEFAULT_ORGANIZATION_NUMBER = '929882989';
    /**
     * Test-only toggle to simulate a DML failure in updateLastUsedOrganization.
     */
    @TestVisible
    private static Boolean forceUpdateLastUsedOrganizationException = false;
    /**
     * Test-only toggle to force support-access permit branch in checkAndShareIfAuthorized.
     */
    @TestVisible
    private static Boolean forceSupportAccessPermitInTest = false;
    /**
     * Test-only toggle to simulate an agreement-share insert failure in shareAgreementsWithUser.
     */
    @TestVisible
    private static Boolean forceAgreementShareInsertException = false;
    /**
     * Test-only toggle to produce a failed Agreement__Share SaveResult.
     */
    @TestVisible
    private static Boolean forceAgreementShareSaveResultFailure = false;
    /**
     * Test-only toggle to simulate a related-contact-share insert failure in shareAgreementRelatedContacts.
     */
    @TestVisible
    private static Boolean forceRelatedContactShareInsertException = false;
    /**
     * Test-only toggle to force the owner-skip branch in shareAgreementRelatedContacts.
     */
    @TestVisible
    private static Boolean forceRelatedContactOwnerSkipBranch = false;

    /**
     * Result of an access check for a community user against an organization.
     *
     * @since October 2025
     */
    public class AccessResponse {
        /** Whether the user has any access (support or application) to the organization. */
        @AuraEnabled
        public Boolean hasAccess { get; set; }
        /** Whether the user has application-level access to the organization. */
        @AuraEnabled
        public Boolean hasApplicationAccess { get; set; }

        /**
         * Creates a new access-check result.
         *
         * @param access Whether the user has any access (support or application) to the organization.
         * @param applicationAccess Whether the user has application-level access to the organization.
         */
        public AccessResponse(Boolean access, Boolean applicationAccess) {
            this.hasAccess = access;
            this.hasApplicationAccess = applicationAccess;
        }
    }

    /**
     * Retrieves the Altinn organizations and roles for the given community user.
     * Result is cacheable (`cacheable=true`) for initial wire loading.
     * The home page uses refreshOrganizationsWithRoles for explicit, uncached refreshes.
     *
     * @param userId Id of the community User record.
     * @return The Altinn organizations and roles response for the user's linked person.
     * @throws AuraHandledException If the requested user is not the signed-in user.
     */
    @AuraEnabled(cacheable=true)
    public static AltinnCalloutService.AltinnOrganizationsResponse getOrganizationsWithRoles(String userId) {
        if (String.isBlank(userId) || userId != UserInfo.getUserId()) {
            throw new AuraHandledException('Invalid user for organization lookup.');
        }
        User currentUser = [
            SELECT Id, LastUsedOrganization__c, Contact.Account.INT_PersonIdent__c
            FROM User
            WHERE Id = :userId
        ];
        AltinnCalloutService altinn = AAREG_AltinnServiceFactory.createService(
            currentUser.Id,
            currentUser.Contact.Account.INT_PersonIdent__c
        );
        AltinnCalloutService.AltinnOrganizationsResponse response = altinn.getOrganizations(
            currentUser.Contact.Account.INT_PersonIdent__c
        );

        return response;
    }

    /**
     * Retrieves fresh organizations for the signed-in user without using the client wire cache.
     * Uses the same scenario policy and privileged identity lookup as the initial cached read.
     * Performs no application or agreement writes; the selected-organization access check remains separate.
     *
     * @param userId Id of the signed-in community User record.
     * @return The current Altinn organizations response, including explicit response-level failures.
     * @throws AuraHandledException If another user is requested or the organization lookup throws.
     * @since 2026-10-25
     */
    @AuraEnabled
    public static AltinnCalloutService.AltinnOrganizationsResponse refreshOrganizationsWithRoles(Id userId) {
        if (userId == null || userId != UserInfo.getUserId()) {
            throw new AuraHandledException('Invalid user for organization refresh.');
        }
        try {
            return getOrganizationsWithRoles(userId);
        } catch (Exception error) {
            LoggerUtility logger = new LoggerUtility();
            logger.error('Altinn organization refresh failed.', null);
            logger.publish();
            throw new AuraHandledException('Henting av organisasjoner feilet. Vennligst prøv igjen.');
        }
    }

    /**
     * Reads the organization number the user last selected.
     *
     * @param userId Id of the community User record.
     * @return The last used organization number, or null if none is set.
     * @throws AuraHandledException If the requested user is not the signed-in user.
     * @since November 2022
     */
    @AuraEnabled
    public static String getLastUsersLastUsedOrganization(String userId) {
        requireSignedInUser(userId);
        String lastUsedOrganization = [SELECT Id, LastUsedOrganization__c FROM User WHERE Id = :userId]
        .LastUsedOrganization__c;
        return lastUsedOrganization;
    }

    /**
     * Updates the organization number the user last selected.
     *
     * @param organizationNumber The organization number to store as last used.
     * @param userId Id of the community User record to update.
     * @throws AuraHandledException If the requested user is not the signed-in user or the update fails.
     */
    @AuraEnabled
    public static void updateLastUsedOrganization(String organizationNumber, String userId) {
        requireSignedInUser(userId);
        User communityUser = [SELECT Id, LastUsedOrganization__c FROM User WHERE Id = :userId];
        try {
            communityUser.LastUsedOrganization__c = organizationNumber;
            if (Test.isRunningTest() && forceUpdateLastUsedOrganizationException) {
                Integer fail = 1 / 0;
            }
            update communityUser;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * Checks whether the user has access or application access to an organization via
     * Altinn rights, and shares the organization's agreements with the user when access
     * is granted. Only agreements of the verified organization are shared.
     *
     * @param userId Id of the community User record.
     * @param orgNumber The organization number to check access for.
     * @return An AccessResponse describing the access and application-access outcome.
     * @throws AuraHandledException If userId or orgNumber is blank, the requested user is not the signed-in user,
     * or Altinn reports a technical rights lookup error.
     * @since May 2025
     */
    @AuraEnabled
    public static AccessResponse checkAndShareIfAuthorized(Id userId, String orgNumber) {
        if (String.isEmpty(userId) || String.isEmpty(orgNumber)) {
            throw new AuraHandledException('Invalid parameters.');
        }
        requireSignedInUser(userId);

        Boolean hasAccess = false;
        Boolean hasApplicationAccess = false;

        AltinnCalloutService.AltinnRightsResponse rightsResp = AAREG_CommunityUtils.getUserRights(
            userId,
            orgNumber,
            'nav_arbeidsforhold_aa-registeret-sok-tilgang'
        );
        requireSuccessfulRightsLookup(rightsResp);

        if (rightsResp?.rights != null) {
            for (AltinnCalloutService.Right right : rightsResp.rights) {
                if (right.Action == 'Access' && right.Decision == 'Permit') {
                    hasAccess = true;
                    hasApplicationAccess = true;
                    break;
                }
            }
        }

        if (!hasApplicationAccess) {
            rightsResp = AAREG_CommunityUtils.getUserRights(
                userId,
                orgNumber,
                'nav_arbeidsforhold_aa-registeret-brukerstotte'
            );
            requireSuccessfulRightsLookup(rightsResp);

            if (rightsResp?.rights != null) {
                for (AltinnCalloutService.Right right : rightsResp.rights) {
                    if (
                        (right.Action == 'Access' && right.Decision == 'Permit') ||
                        (Test.isRunningTest() && forceSupportAccessPermitInTest)
                    ) {
                        hasAccess = true;
                        break;
                    }
                }
            }
        }

        if (hasAccess) {
            shareOrganizationAgreements(userId, orgNumber);
        }

        return new AccessResponse(hasAccess, hasApplicationAccess);
    }

    private static void requireSignedInUser(String userId) {
        if (String.isBlank(userId) || userId != UserInfo.getUserId()) {
            throw new AuraHandledException('Invalid user.');
        }
    }

    private static void requireSuccessfulRightsLookup(AltinnCalloutService.AltinnRightsResponse response) {
        if (
            response?.success == false &&
            !String.isBlank(response.errorMessage) &&
            (response.rights == null || response.rights.isEmpty())
        ) {
            LoggerUtility logger = new LoggerUtility();
            logger.error('Altinn rights lookup returned a technical error without a rights decision.', null);
            logger.publish();
            throw new AuraHandledException('Henting av brukerrettigheter fra Altinn feilet. Vennligst prøv igjen.');
        }
    }

    /**
     * Shares active agreements for the user's last-used organization with the user,
     * then shares the related contacts on those agreements. Sharing failures are
     * logged rather than thrown, so callers are not blocked by partial failures.
     *
     * Server-side only; callers must verify the user's organization rights first.
     *
     * @param userId Id of the community User to share agreements with.
     * @throws AuraHandledException If the requested user is not the signed-in user.
     * @since November 2022
     */
    // If user has access to the org in picklist -> Share org agreements with the user when changing org and on init
    public static void shareAgreementsWithUser(String userId) {
        shareOrganizationAgreements(userId, getLastUsersLastUsedOrganization(userId));
    }

    private static void shareOrganizationAgreements(String userId, String organizationNumber) {
        List<Agreement__c> agreements = [
            SELECT Id, OwnerId
            FROM Agreement__c
            WHERE OrganizationNumber__c = :organizationNumber AND Status__c = 'Active'
        ];

        List<Agreement__Share> agreementShares = new List<Agreement__Share>();
        Agreement__Share agreementShare;
        for (Agreement__c agreement : agreements) {
            if (agreement.OwnerId == userId) {
                continue; // Do not create Apex Sharing record if user is already owner
            }
            agreementShare = new Agreement__Share();
            agreementShare.ParentId = agreement.Id;
            agreementShare.UserOrGroupId = userId;
            agreementShare.AccessLevel = 'edit';
            if (Test.isRunningTest() && forceAgreementShareSaveResultFailure) {
                agreementShare.ParentId = null;
            }
            agreementShares.add(agreementShare);
        }

        try {
            if (Test.isRunningTest() && forceAgreementShareInsertException) {
                Integer fail = 1 / 0;
            }
            logFailedShares(Database.insert(agreementShares, false), 'Agreement');
        } catch (Exception e) {
            LoggerUtility logger = new LoggerUtility();
            logger.error(e.getMessage(), null, CRM_ApplicationDomain.Domain.AAREG);
            logger.publish();
        }
        shareAgreementRelatedContacts(agreements, userId);
    }

    /**
     * Shares the related contacts of the given agreements with the user. Sharing
     * failures are logged rather than thrown, so callers are not blocked by partial
     * failures.
     *
     * @param agreements The agreements whose related contacts should be shared.
     * @param userId Id of the community User to share related contacts with.
     * @since November 2022
     */
    // Share related contacts of the Agreement so the user can edit them
    public static void shareAgreementRelatedContacts(List<Agreement__c> agreements, String userId) {
        List<RelatedContact__c> relatedContacts = [
            SELECT Id, OwnerId
            FROM RelatedContact__c
            WHERE Agreement__c IN :agreements
        ];

        List<RelatedContact__Share> relatedContactShares = new List<RelatedContact__Share>();
        RelatedContact__Share relatedContactShare;
        for (RelatedContact__c relatedContact : relatedContacts) {
            if (relatedContact.OwnerId == userId || (Test.isRunningTest() && forceRelatedContactOwnerSkipBranch)) {
                continue; // Do not create Apex Sharing record if user is already owner
            }
            relatedContactShare = new RelatedContact__Share();
            relatedContactShare.ParentId = relatedContact.Id;
            relatedContactShare.UserOrGroupId = userId;
            relatedContactShare.AccessLevel = 'edit';
            relatedContactShares.add(relatedContactShare);
        }

        try {
            if (Test.isRunningTest() && forceRelatedContactShareInsertException) {
                Integer fail = 1 / 0;
            }
            logFailedShares(Database.insert(relatedContactShares, false), 'RelatedContact');
        } catch (Exception e) {
            LoggerUtility logger = new LoggerUtility();
            logger.error(e.getMessage(), null, CRM_ApplicationDomain.Domain.AAREG);
            logger.publish();
        }
    }

    private static void logFailedShares(List<Database.SaveResult> results, String objectLabel) {
        Set<String> statusCodes = new Set<String>();
        for (Database.SaveResult result : results) {
            for (Database.Error error : result.getErrors()) {
                statusCodes.add(String.valueOf(error.getStatusCode()));
            }
        }
        if (statusCodes.isEmpty()) {
            return;
        }
        LoggerUtility logger = new LoggerUtility();
        logger.error(
            objectLabel + ' share insert failed: ' + String.join(new List<String>(statusCodes), ', '),
            null,
            CRM_ApplicationDomain.Domain.AAREG
        );
        logger.publish();
    }
}
