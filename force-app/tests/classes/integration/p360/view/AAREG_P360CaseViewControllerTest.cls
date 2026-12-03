/**
 * Verifies the Lightning contract of the P360 case view: rejections reach the component as safe messages, and a
 * refused download keeps its audit record.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Case View
 */
@IsTest
private class AAREG_P360CaseViewControllerTest {
    @TestSetup
    static void createAccessRequest() {
        insert as system new P360_Integration_Setting__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Named_Credential_Name__c = 'P360AaregIntegrationTest'
        );
        insert as system new Access_Request__c(P360_Case_Number__c = '26/00042');
    }

    /**
     * Verifies that a user without the case view permission gets a readable message instead of data.
     */
    @IsTest
    static void userWithoutAccessGetsReadableMessage() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        Id recordId = [SELECT Id FROM Access_Request__c LIMIT 1].Id;

        String message;
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            try {
                AAREG_P360CaseViewController.getCaseView(recordId);
            } catch (AuraHandledException error) {
                message = error.getMessage();
            }
            System.Test.stopTest();
        }

        System.Assert.areEqual('Du har ikkje tilgang til P360-saka.', message);
    }

    /**
     * Verifies that a refused download is returned as a message and its audit record is kept.
     */
    @IsTest
    static void refusedDownloadReturnsMessageAndKeepsAudit() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        Id recordId = [SELECT Id FROM Access_Request__c LIMIT 1].Id;
        User viewer = grantCaseView();

        P360_CaseViewService.FileContent result;
        System.runAs(viewer) {
            System.Test.startTest();
            result = AAREG_P360CaseViewController.downloadFile(recordId, '26/00042-1', '310992');
            System.Test.stopTest();
        }

        System.Assert.areEqual('Du har ikkje løyve til å laste ned filer frå P360.', result.errorMessage);
        System.Assert.isNull(result.base64Data);
        System.Assert.isTrue(p360.operations().isEmpty());
        System.Assert.areEqual('Denied', [SELECT Outcome__c FROM AAREG_Admin_Action__c WITH SYSTEM_MODE].Outcome__c);
    }

    private static User grantCaseView() {
        User runningUser = new User(Id = UserInfo.getUserId());
        System.runAs(runningUser) {
            PermissionSet permissionSet = new PermissionSet(
                Name = 'P360CaseViewCtrlTest',
                Label = 'P360 View Ctrl Test'
            );
            insert permissionSet;
            CustomPermission caseView = [
                SELECT Id
                FROM CustomPermission
                WHERE DeveloperName = :P360_CaseViewService.CASE_VIEW_PERMISSION
            ];
            insert new SetupEntityAccess(ParentId = permissionSet.Id, SetupEntityId = caseView.Id);
            insert new PermissionSetAssignment(AssigneeId = runningUser.Id, PermissionSetId = permissionSet.Id);
        }
        return runningUser;
    }
}
