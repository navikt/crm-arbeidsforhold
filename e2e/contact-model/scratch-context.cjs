'use strict';

/** Reads the record Ids the contact-model specs use. Does not include the instance URL or any session. */
function collectScratchContext(query) {
    const first = (soql) => query(soql)[0] ?? {};

    const contactPoint = first(
        "SELECT Id, Contact__c, Organization__c FROM AAREG_Contact_Point__c WHERE Context__c = 'Organization' ORDER BY CreatedDate DESC LIMIT 1"
    );
    const runWithItems = first(
        "SELECT Run__c FROM AAREG_Contact_Migration_Item__c WHERE Run__r.Mode__c = 'APPLY' ORDER BY CreatedDate DESC LIMIT 1"
    );
    const participation = first(
        'SELECT Application__c FROM RelatedContact__c WHERE Contact_Point__c != null ORDER BY CreatedDate DESC LIMIT 1'
    );
    const context = {
        instanceUrl: '',
        orgId: first('SELECT Id FROM Organization').Id,
        applicationId: participation.Application__c,
        organizationId: contactPoint.Organization__c,
        contactId: contactPoint.Contact__c,
        contactPointId: contactPoint.Id,
        migrationRunId: runWithItems.Run__c,
        listViews: query(
            "SELECT DeveloperName, SobjectType FROM ListView WHERE SobjectType IN ('AAREG_Contact_Point__c', 'AAREG_Contact_Migration_Run__c')"
        ).map(({ DeveloperName, SobjectType }) => `${SobjectType}.${DeveloperName}`),
        dashboardId: first("SELECT Id FROM Dashboard WHERE DeveloperName = 'AAREG_Contact_Model_Overview'").Id,
        reports: query("SELECT Id, DeveloperName, Name FROM Report WHERE DeveloperName LIKE 'AAREG_CM_%'").map(
            ({ Id, DeveloperName, Name }) => ({ id: Id, developerName: DeveloperName, name: Name })
        ),
        ...collectPortalContext(query),
        threadId: undefined
    };
    if (context.portalUserId) {
        context.threadId = first(
            `SELECT ParentId FROM Thread__Share WHERE UserOrGroupId = '${context.portalUserId}' AND RowCause = 'Manual' LIMIT 1`
        ).ParentId;
    }
    return context;
}

/** Reads the Experience Cloud network and the seeded portal user. */
function collectPortalContext(query) {
    const first = (soql) => query(soql)[0] ?? {};
    return {
        networkId: first("SELECT Id FROM Network WHERE UrlPathPrefix = 'aaregisteret'").Id,
        portalUserId: first(
            "SELECT Id FROM User WHERE Username LIKE 'aareg.community.test.%@example.invalid' AND IsActive = true LIMIT 1"
        ).Id
    };
}

module.exports = { collectPortalContext, collectScratchContext };
