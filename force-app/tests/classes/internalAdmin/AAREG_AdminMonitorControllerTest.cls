/**
 * Behaviour tests for the Arbeidsforhold Admin integration monitor.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group Arbeidsforhold Admin
 */
@IsTest
private with sharing class AAREG_AdminMonitorControllerTest {
    private static Id accessRequestId;

    private static P360_Archive_Job__c job(String key, String status) {
        if (accessRequestId == null) {
            Access_Request__c accessRequest = new Access_Request__c();
            insert as system accessRequest;
            accessRequestId = accessRequest.Id;
        }
        return new P360_Archive_Job__c(
            Access_Request__c = accessRequestId,
            Idempotency_Key__c = key,
            Status__c = status,
            Archive_Event_Type__c = 'ApplicationDocument',
            Attempt_Count__c = 0,
            Correlation_Id__c = 'corr-' + key
        );
    }

    private static AAREG_AdminMonitorController.JobRow findJob(AAREG_AdminMonitorController.Monitor monitor, Id jobId) {
        for (AAREG_AdminMonitorController.JobRow row : monitor.jobs) {
            if (row.id == jobId) {
                return row;
            }
        }
        System.Assert.fail('Missing job ' + jobId);
        return null;
    }

    @IsTest
    static void failedJobShowsAttemptsCorrelationAndTruncatedError() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        P360_Archive_Job__c failed = job('monitor-failed', 'Failed');
        failed.Attempt_Count__c = 3;
        failed.Correlation_Id__c = 'corr-123';
        failed.Last_Error_Code__c = 'P360_TIMEOUT';
        failed.Last_Error_Message__c = 'x'.repeat(400);
        insert as system failed;

        AAREG_AdminMonitorController.Monitor monitor;
        System.runAs(admin) {
            System.Test.startTest();
            monitor = AAREG_AdminMonitorController.getMonitor();
            System.Test.stopTest();
        }

        AAREG_AdminMonitorController.JobRow row = findJob(monitor, failed.Id);
        System.Assert.isTrue(monitor.jobsAvailable, 'Admin should read jobs');
        System.Assert.areEqual(3, row.attempts, 'Attempts should be shown');
        System.Assert.areEqual('corr-123', row.correlationId, 'Correlation id should be shown');
        System.Assert.areEqual('P360_TIMEOUT', row.lastErrorCode, 'Error code should be shown');
        System.Assert.isTrue(row.lastErrorMessage.length() <= 255, 'Error message should be truncated');
    }

    @IsTest
    static void inProgressJobWithPastLeaseIsFlaggedAsExpired() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        P360_Archive_Job__c stuck = job('monitor-stuck', 'In Progress');
        stuck.Lease_Expires_Date__c = System.now().addMinutes(-5);
        P360_Archive_Job__c running = job('monitor-running', 'In Progress');
        running.Lease_Expires_Date__c = System.now().addMinutes(30);
        insert as system new List<P360_Archive_Job__c>{ stuck, running };

        AAREG_AdminMonitorController.Monitor monitor;
        System.runAs(admin) {
            System.Test.startTest();
            monitor = AAREG_AdminMonitorController.getMonitor();
            System.Test.stopTest();
        }

        System.Assert.isTrue(findJob(monitor, stuck.Id).leaseExpired, 'Past lease should be flagged');
        System.Assert.isFalse(findJob(monitor, running.Id).leaseExpired, 'Future lease is not expired');
    }

    @IsTest
    static void logSourcesAreSummarisedWithoutPayload() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        insert as system new List<Application_Log__c>{
            new Application_Log__c(
                Application_Domain__c = 'AAREG',
                Source_Class__c = 'AAREG_AltinnService',
                Log_Level__c = 'Error',
                Log_Message__c = 'Altinn svarte 500',
                Pay_Load__c = 'SECRET-PAYLOAD'
            ),
            new Application_Log__c(
                Application_Domain__c = 'AAREG',
                Source_Class__c = 'AAREG_AltinnService',
                Log_Level__c = 'Info',
                Log_Message__c = 'OK'
            )
        };

        AAREG_AdminMonitorController.Monitor monitor;
        System.runAs(admin) {
            System.Test.startTest();
            monitor = AAREG_AdminMonitorController.getMonitor();
            System.Test.stopTest();
        }

        AAREG_AdminMonitorController.SourceSummary altinn;
        for (AAREG_AdminMonitorController.SourceSummary source : monitor.sources) {
            if (source.sourceClass == 'AAREG_AltinnService') {
                altinn = source;
            }
        }
        System.Assert.isNotNull(altinn, 'Source class should be summarised');
        System.Assert.areEqual(2, altinn.total, 'All entries are counted');
        System.Assert.areEqual(1, altinn.errors, 'Only error entries are counted as errors');
        System.Assert.areEqual('Altinn svarte 500', altinn.lastErrorMessage, 'Latest error is shown');
        System.Assert.isFalse(JSON.serialize(monitor).contains('SECRET-PAYLOAD'), 'Payload must never be exposed');
    }

    @IsTest
    static void minimumAccessUserGetsExplanationInsteadOfData() {
        insert as system job('monitor-private', 'Failed');
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        AAREG_AdminMonitorController.Monitor monitor;

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            monitor = AAREG_AdminMonitorController.getMonitor();
            System.Test.stopTest();
        }

        System.Assert.isFalse(monitor.jobsAvailable, 'Jobs are not readable without permission');
        System.Assert.isNotNull(monitor.jobsMessage, 'The user gets an explanation');
        System.Assert.isTrue(monitor.jobs.isEmpty(), 'No job data leaks');
    }

    /**
     * A user who can read the monitored objects but not their optional fields gets an explanation
     * for each data source instead of an unhandled query error.
     *
     * @since 2026-11
     */
    @IsTest
    static void userWithoutFieldAccessGetsExplanationInsteadOfQueryError() {
        PermissionSet objectReadOnly = new PermissionSet(
            Name = 'AAREG_Monitor_Object_Read_Only_Test',
            Label = 'AAREG Monitor Object Read Only Test'
        );
        insert objectReadOnly;
        insert new List<ObjectPermissions>{
            new ObjectPermissions(
                ParentId = objectReadOnly.Id,
                SobjectType = 'P360_Archive_Job__c',
                PermissionsRead = true
            ),
            new ObjectPermissions(
                ParentId = objectReadOnly.Id,
                SobjectType = 'Application_Log__c',
                PermissionsRead = true
            )
        };
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        insert new PermissionSetAssignment(AssigneeId = minimumAccessUser.Id, PermissionSetId = objectReadOnly.Id);
        AAREG_AdminMonitorController.Monitor monitor;
        Boolean logFieldsReadable;

        System.runAs(minimumAccessUser) {
            // Package installs with AllUsers security can grant dependency fields to every profile.
            logFieldsReadable = canReadLogFields();
            System.Test.startTest();
            monitor = AAREG_AdminMonitorController.getMonitor();
            System.Test.stopTest();
        }

        System.Assert.isFalse(monitor.jobsAvailable, 'Jobs are unavailable without field access');
        System.Assert.isTrue(
            monitor.jobsMessage.startsWith('Kunne ikkje lese P360-jobbar'),
            'The user is told that jobs could not be read'
        );
        System.Assert.areEqual(
            logFieldsReadable,
            monitor.logsAvailable,
            'Logs are available only when the user can read the log fields'
        );
        if (!logFieldsReadable) {
            System.Assert.isTrue(
                monitor.logsMessage.startsWith('Kunne ikkje lese loggar'),
                'The user is told that logs could not be read'
            );
        }
    }

    private static Boolean canReadLogFields() {
        Map<String, Schema.SObjectField> fields = Schema.SObjectType.Application_Log__c.fields.getMap();
        for (
            String fieldName : new List<String>{
                'Source_Class__c',
                'Log_Level__c',
                'Log_Message__c',
                'Application_Domain__c'
            }
        ) {
            if (!fields.get(fieldName).getDescribe().isAccessible()) {
                return false;
            }
        }
        return true;
    }
}
