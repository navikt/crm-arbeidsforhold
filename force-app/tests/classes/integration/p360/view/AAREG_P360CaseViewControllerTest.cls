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
        User viewer = createMinimumAccessCaseViewer();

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

    /**
     * Verifies that a download denied by the case-view permission returns a safe message and keeps its audit.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void downloadWithoutCaseViewPermissionReturnsMessageAndKeepsAudit() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        Id recordId = [SELECT Id FROM Access_Request__c LIMIT 1].Id;
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        P360_CaseViewService.FileContent result;
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            result = AAREG_P360CaseViewController.downloadFile(recordId, '26/00042-1', '310992');
            System.Test.stopTest();
        }

        System.Assert.areEqual('Du har ikkje tilgang til P360-saka.', result.errorMessage);
        System.Assert.isNull(result.base64Data);
        System.Assert.isTrue(p360.operations().isEmpty());
        AAREG_Admin_Action__c audit = [
            SELECT Outcome__c, Reason__c
            FROM AAREG_Admin_Action__c
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Denied', audit.Outcome__c);
        System.Assert.areEqual('NO_CASE_VIEW_PERMISSION', audit.Reason__c);
    }

    /**
     * Verifies that an unreadable Access Request is denied and audited before any P360 call.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void downloadWithoutRecordAccessReturnsMessageAndKeepsAudit() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        Id recordId = [SELECT Id FROM Access_Request__c LIMIT 1].Id;
        User minimumAccessUser = grantCaseView(P360_TestDataFactory.createMinimumAccessUser());

        P360_CaseViewService.FileContent result;
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            result = AAREG_P360CaseViewController.downloadFile(recordId, '26/00042-1', '310992');
            System.Test.stopTest();
        }

        System.Assert.areEqual('Du har ikkje tilgang til P360-saka.', result.errorMessage);
        System.Assert.isNull(result.base64Data);
        System.Assert.isTrue(p360.operations().isEmpty());
        AAREG_Admin_Action__c audit = [
            SELECT Outcome__c, Reason__c
            FROM AAREG_Admin_Action__c
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Denied', audit.Outcome__c);
        System.Assert.areEqual('ACCESS_REQUEST_NOT_VISIBLE', audit.Reason__c);
    }

    private static User createMinimumAccessCaseViewer() {
        User viewer = P360_TestDataFactory.createMinimumAccessUser();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PermissionSet viewerPermissionSet = [
                SELECT Id
                FROM PermissionSet
                WHERE Name = 'AAREG_Admin_Viewer'
                LIMIT 1
            ];
            PermissionSet caseViewPermissionSet = [
                SELECT Id
                FROM PermissionSet
                WHERE Name = 'AAREG_Admin_P360_Read'
                LIMIT 1
            ];
            insert as system new List<PermissionSetAssignment>{
                new PermissionSetAssignment(AssigneeId = viewer.Id, PermissionSetId = viewerPermissionSet.Id),
                new PermissionSetAssignment(AssigneeId = viewer.Id, PermissionSetId = caseViewPermissionSet.Id)
            };
        }
        return viewer;
    }

    private static User grantCaseView(User targetUser) {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PermissionSet permissionSet = new PermissionSet(
                Name = 'P360CaseViewRecordAccessTest',
                Label = 'P360 Case View Record Access Test'
            );
            insert permissionSet;
            CustomPermission caseView = [
                SELECT Id
                FROM CustomPermission
                WHERE DeveloperName = :P360_CaseViewService.CASE_VIEW_PERMISSION
            ];
            insert new SetupEntityAccess(ParentId = permissionSet.Id, SetupEntityId = caseView.Id);
            insert new PermissionSetAssignment(AssigneeId = targetUser.Id, PermissionSetId = permissionSet.Id);
        }
        return targetUser;
    }
}
