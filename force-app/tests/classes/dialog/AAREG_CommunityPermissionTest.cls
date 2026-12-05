/**
 * Verifies that the AAREG_CommunityPermission permission set gives portal users what they need to start a
 * support thread, independent of the profile they are assigned.
 *
 * @author Kenneth Sørensen
 * @since December 2026
 * @group AAREG DIALOG
 */
@IsTest
private class AAREG_CommunityPermissionTest {
    private static User createMinimumAccessUserWithCommunityPermission() {
        Profile minimumAccessProfile = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1];
        User user = new User(
            FirstName = 'Community',
            LastName = 'Permission',
            Email = 'community.permission@example.invalid',
            Username = 'aareg.community.permission.' + System.currentTimeMillis() + '@example.invalid',
            Alias = 'cperm',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'no_NO',
            TimeZoneSidKey = 'Europe/Oslo',
            EmailEncodingKey = 'UTF-8',
            ProfileId = minimumAccessProfile.Id
        );
        insert user;

        PermissionSet communityPermission = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'AAREG_CommunityPermission'
            LIMIT 1
        ];
        insert new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = communityPermission.Id);
        return user;
    }

    /**
     * A minimum-access user with the community permission can insert an AAREG support thread in user mode.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void portalUserCanCreateAaregThreadInUserMode() {
        User minimumAccessUser = createMinimumAccessUserWithCommunityPermission();
        Id threadRecordTypeId = Schema.SObjectType.Thread__c.getRecordTypeInfosByDeveloperName()
            .get('AAREG_Thread')
            .getRecordTypeId();

        Database.SaveResult result;
        System.Test.startTest();
        System.runAs(minimumAccessUser) {
            result = Database.insert(new Thread__c(RecordTypeId = threadRecordTypeId), false, AccessLevel.USER_MODE);
        }
        System.Test.stopTest();

        System.Assert.isTrue(result.isSuccess(), 'Insert failed: ' + JSON.serialize(result.getErrors()));
    }
}
