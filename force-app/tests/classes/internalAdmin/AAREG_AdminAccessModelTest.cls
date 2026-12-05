/**
 * Behaviour tests for the Arbeidsforhold Admin record visibility model (ADR-0010).
 * Visibility comes from the public groups AAREG_Admin_Read and AAREG_Admin_Edit and their
 * criteria-based sharing rules. No View All, Modify All or role hierarchy is involved.
 * Apex tests do not evaluate criteria-based sharing rules, so positive visibility is verified in the
 * scratch org with scripts/apex/verifyAdminSharing.apex.
 *
 * @since 2026-12
 * @group Arbeidsforhold Admin
 */
@IsTest
private with sharing class AAREG_AdminAccessModelTest {
    private static User createGroupedUser(String groupName) {
        User user = P360_TestDataFactory.createMinimumAccessUser();
        PermissionSet viewer = [SELECT Id FROM PermissionSet WHERE Name = 'AAREG_Admin_Viewer' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = viewer.Id);
        if (groupName != null) {
            Group adminGroup = [SELECT Id FROM Group WHERE DeveloperName = :groupName AND Type = 'Regular' LIMIT 1];
            insert new GroupMember(GroupId = adminGroup.Id, UserOrGroupId = user.Id);
        }
        return user;
    }

    private static Map<String, Id> createRecordsOwnedByAnotherUser() {
        Account account = AAREG_TestDataFactory.getAccount();
        insert as system account;
        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        insert as system application;
        Agreement__c agreement = AAREG_TestDataFactory.getAgreement(account.Id);
        insert as system agreement;
        Inquiry__c inquiry = AAREG_TestDataFactory.getInquiry();
        insert as system inquiry;
        return new Map<String, Id>{
            'Application__c' => application.Id,
            'Agreement__c' => agreement.Id,
            'Inquiry__c' => inquiry.Id
        };
    }

    @IsTest
    static void adminGroupsExistWithoutRoleHierarchy() {
        System.Test.startTest();
        List<Group> groups = [
            SELECT DeveloperName, DoesIncludeBosses
            FROM Group
            WHERE DeveloperName IN ('AAREG_Admin_Read', 'AAREG_Admin_Edit') AND Type = 'Regular'
        ];
        System.Test.stopTest();

        System.Assert.areEqual(2, groups.size(), 'Both admin groups are deployed');
        for (Group adminGroup : groups) {
            System.Assert.isFalse(
                adminGroup.DoesIncludeBosses,
                adminGroup.DeveloperName + ' must not use the role hierarchy'
            );
        }
    }

    @IsTest
    static void userOutsideTheAdminGroupsSeesNoRecordsTheyDoNotOwn() {
        User outsider;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            outsider = createGroupedUser(null);
        }
        Map<String, Id> recordIds = createRecordsOwnedByAnotherUser();

        System.Test.startTest();
        Integer visible;
        System.runAs(outsider) {
            visible =
                [SELECT COUNT() FROM Application__c WHERE Id = :recordIds.get('Application__c')] +
                [SELECT COUNT() FROM Agreement__c WHERE Id = :recordIds.get('Agreement__c')] +
                [SELECT COUNT() FROM Inquiry__c WHERE Id = :recordIds.get('Inquiry__c')];
        }
        System.Test.stopTest();

        System.Assert.areEqual(0, visible, 'Read permission alone gives no record visibility');
    }
}
