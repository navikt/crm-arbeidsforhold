/**
 * Behaviour tests for the read-only P360 centre in Arbeidsforhold Admin.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 */
@IsTest
private with sharing class AAREG_AdminP360CenterControllerTest {
    private static final String VIEWER = 'AAREG_Admin_Viewer';
    private static Id accessRequestId;

    private static void setFlags(Boolean centerEnabled, String requiredPermission, Boolean archiveProcessing) {
        CustomMetadataDAO.customMetadataRecordsMap.put(
            FeatureToggleBase.METADATA_QUERY,
            new List<Feature_Flag__mdt>{
                new Feature_Flag__mdt(
                    MasterLabel = AAREG_AdminP360CenterController.CENTER_FLAG,
                    DeveloperName = AAREG_AdminP360CenterController.CENTER_FLAG,
                    Is_Enabled__c = centerEnabled,
                    Required_Custom_Permission__c = requiredPermission
                ),
                new Feature_Flag__mdt(
                    MasterLabel = 'P360_Archive_Processing',
                    DeveloperName = 'P360_Archive_Processing',
                    Is_Enabled__c = archiveProcessing
                )
            }
        );
        AAREG_AdminP360CenterController.resetFeatureToggle();
        P360_ArchiveProcessingGate.resetFeatureToggle();
    }

    private static void enableCenter() {
        setFlags(true, null, false);
    }

    private static P360_Archive_Job__c job(String key, String status, Boolean migration) {
        if (accessRequestId == null) {
            Access_Request__c accessRequest = new Access_Request__c();
            insert as system accessRequest;
            accessRequestId = accessRequest.Id;
        }
        return new P360_Archive_Job__c(
            Access_Request__c = accessRequestId,
            Idempotency_Key__c = key,
            Status__c = status,
            Is_Migration__c = migration,
            Archive_Event_Type__c = 'ApplicationDocument',
            Attempt_Count__c = 0,
            Correlation_Id__c = 'corr-' + key
        );
    }

    private static AAREG_AdminP360CenterController.Setting findSetting(
        AAREG_AdminP360CenterController.Center center,
        String key
    ) {
        for (AAREG_AdminP360CenterController.Setting setting : center.settings) {
            if (setting.key == key) {
                return setting;
            }
        }
        System.Assert.fail('Missing setting ' + key);
        return null;
    }

    private static AAREG_AdminP360CenterController.StatusCount findCount(
        AAREG_AdminP360CenterController.Center center,
        String status
    ) {
        for (AAREG_AdminP360CenterController.StatusCount count : center.statusCounts) {
            if (count.status == status) {
                return count;
            }
        }
        System.Assert.fail('Missing status ' + status);
        return null;
    }

    private static AAREG_AdminP360CenterController.Center openCenterAs(User user) {
        AAREG_AdminP360CenterController.Center center;
        System.runAs(user) {
            System.Test.startTest();
            center = AAREG_AdminP360CenterController.getCenter();
            System.Test.stopTest();
        }
        return center;
    }

    /**
     * With the centre flag off, the centre is closed on the server and returns no data.
     *
     * @since 2026-12
     */
    @IsTest
    static void centreFlagOffReturnsNothing() {
        setFlags(false, null, true);
        insert as system job('center-off', 'Failed', false);
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser(VIEWER);

        AAREG_AdminP360CenterController.Center center = openCenterAs(admin);

        System.Assert.isFalse(center.enabled, 'The centre is closed when the flag is off');
        System.Assert.isTrue(center.settings.isEmpty(), 'No settings are returned when closed');
        System.Assert.isTrue(center.jobs.isEmpty(), 'No jobs are returned when closed');
        System.Assert.isTrue(center.codeTableRows.isEmpty(), 'No code tables are returned when closed');
    }

    /**
     * A missing flag record keeps the centre closed.
     *
     * @since 2026-12
     */
    @IsTest
    static void missingCentreFlagKeepsCentreClosed() {
        CustomMetadataDAO.customMetadataRecordsMap.put(FeatureToggleBase.METADATA_QUERY, new List<Feature_Flag__mdt>());
        AAREG_AdminP360CenterController.resetFeatureToggle();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser(VIEWER);

        System.Assert.isFalse(openCenterAs(admin).enabled, 'A missing flag means off');
    }

    /**
     * A flag that requires a custom permission the user lacks keeps the centre closed.
     *
     * @since 2026-12
     */
    @IsTest
    static void centreFlagWithUnheldPermissionKeepsCentreClosed() {
        setFlags(true, 'AAREG_Migration_Run', false);
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser(VIEWER);

        System.Assert.isFalse(openCenterAs(admin).enabled, 'The required custom permission is not held');
    }

    /**
     * A viewer sees the P360 switches, the migration marker and the retry thresholds, while the Named
     * Credential is reported as configured without its name.
     *
     * @since 2026-12
     */
    @IsTest
    static void viewerSeesSwitchesAndThresholdsButNeverTheCredential() {
        setFlags(true, null, true);
        P360_Integration_Setting__c setting = P360_Integration_Setting__c.getOrgDefaults();
        setting.Migration_Completed__c = true;
        setting.Migration_Cutoff__c = Date.newInstance(2026, 1, 1);
        setting.Use_Mock_Transport__c = true;
        setting.Named_Credential_Name__c = 'P360HiddenCredentialName';
        upsert as system setting;
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser(VIEWER);

        AAREG_AdminP360CenterController.Center center = openCenterAs(admin);

        System.Assert.isTrue(center.enabled, 'The centre is open');
        System.Assert.areEqual('true', findSetting(center, 'archiveProcessing').value, 'Processing flag is on');
        System.Assert.areEqual('true', findSetting(center, 'mockTransport').value, 'Mock transport is on');
        System.Assert.areEqual('true', findSetting(center, 'migrationCompleted').value, 'Migration is completed');
        System.Assert.areEqual('2026-01-01', findSetting(center, 'migrationCutoff').value, 'Cutoff is shown');
        System.Assert.areEqual('true', findSetting(center, 'namedCredential').value, 'Credential is configured');
        System.Assert.areEqual(
            String.valueOf(P360_ArchiveJobScheduler.DEFAULT_BATCH_SIZE),
            findSetting(center, 'batchSize').value,
            'Batch size comes from the scheduler'
        );
        System.Assert.areEqual(
            String.valueOf(P360_ArchiveJobWorker.MAX_ATTEMPTS),
            findSetting(center, 'maxAttempts').value,
            'Retry threshold comes from the worker'
        );
        System.Assert.isFalse(
            JSON.serialize(center).contains('P360HiddenCredentialName'),
            'The credential name is never returned'
        );
    }

    /**
     * Job counts are split into migration and new jobs per status, and migration progress uses the
     * migration counts.
     *
     * @since 2026-12
     */
    @IsTest
    static void viewerSeesJobCountsPerStatusSplitByMigration() {
        enableCenter();
        User admin = createCenterUser(false);
        insert as system new List<P360_Archive_Job__c>{
            job('count-m-ok-1', 'Succeeded', true),
            job('count-m-ok-2', 'Succeeded', true),
            job('count-m-pending', 'Pending', true),
            job('count-new-ok', 'Succeeded', false),
            job('count-new-failed', 'Failed', false)
        };
        AAREG_AdminP360CenterController.Center center = openCenterAs(admin);

        System.Assert.isTrue(center.jobsAvailable, 'Jobs are readable');
        System.Assert.areEqual(2, findCount(center, 'Succeeded').migration, 'Two migration jobs succeeded');
        System.Assert.areEqual(1, findCount(center, 'Succeeded').live, 'One new job succeeded');
        System.Assert.areEqual(1, findCount(center, 'Pending').migration, 'One migration job is pending');
        System.Assert.areEqual(1, findCount(center, 'Failed').live, 'One new job failed');
        System.Assert.areEqual(0, findCount(center, 'Failed').migration, 'No migration job failed');
        System.Assert.areEqual(0, findCount(center, 'Manual Review').migration, 'An empty status is still shown');
        System.Assert.areEqual(0, findCount(center, 'Manual Review').live, 'An empty status is still shown');
        System.Assert.areEqual(3, center.migrationTotal, 'Three migration jobs exist');
        System.Assert.areEqual(2, center.migrationSucceeded, 'Two migration jobs are done');
    }

    /**
     * A migration job in Manual Review stops its chain and is shown with its error; the next sequence key
     * belongs to the earliest unfinished chain that is not stopped.
     *
     * @since 2026-12
     */
    @IsTest
    static void stoppedChainIsShownWithReasonAndNextSequenceKeySkipsIt() {
        enableCenter();
        P360_Archive_Job__c stopped = job('chain-stopped', 'Manual Review', true);
        stopped.Sequence_Key__c = '2020-01-01|A|1';
        stopped.Last_Error_Code__c = 'P360_ContractException';
        stopped.Last_Error_Message__c = 'Ugyldig svar';
        P360_Archive_Job__c next = job('chain-next', 'Pending', true);
        next.Sequence_Key__c = '2020-02-01|B|1';
        P360_Archive_Job__c later = job('chain-later', 'Pending', true);
        later.Sequence_Key__c = '2021-01-01|C|1';
        P360_Archive_Job__c downstream = job('chain-downstream', 'Pending', true);
        downstream.Sequence_Key__c = '2020-01-01|A|2';
        List<Access_Request__c> separateChains = new List<Access_Request__c>{
            new Access_Request__c(),
            new Access_Request__c()
        };
        insert as system separateChains;
        next.Access_Request__c = separateChains[0].Id;
        later.Access_Request__c = separateChains[1].Id;
        insert as system new List<P360_Archive_Job__c>{ stopped, downstream, next, later };
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser(VIEWER);

        AAREG_AdminP360CenterController.Center center = openCenterAs(admin);

        System.Assert.areEqual(1, center.stoppedChains.size(), 'One chain is stopped');
        System.Assert.areEqual(stopped.Id, center.stoppedChains[0].id, 'The Manual Review head is shown');
        System.Assert.areEqual(
            'P360_ContractException',
            center.stoppedChains[0].lastErrorCode,
            'The stop reason is shown'
        );
        System.Assert.isFalse(JSON.serialize(center).contains('Ugyldig svar'), 'No free-text detail is returned');
        System.Assert.areEqual('2020-02-01|B|1', center.nextSequenceKey, 'The next unfinished chain is shown');
    }

    /**
     * The job list can be filtered by status and rejects unknown statuses.
     *
     * @since 2026-12
     */
    @IsTest
    static void jobListIsFilteredByStatus() {
        enableCenter();
        insert as system new List<P360_Archive_Job__c>{
            job('filter-failed', 'Failed', false),
            job('filter-done', 'Succeeded', false)
        };
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser(VIEWER);
        List<AAREG_AdminP360CenterController.JobRow> failed;
        String unknownStatusError;

        System.runAs(admin) {
            System.Test.startTest();
            failed = AAREG_AdminP360CenterController.getArchiveJobs('Failed');
            try {
                AAREG_AdminP360CenterController.getArchiveJobs('Deleted');
            } catch (AuraHandledException error) {
                unknownStatusError = error.getMessage();
            }
            System.Test.stopTest();
        }

        System.Assert.areEqual(1, failed.size(), 'Only failed jobs are returned');
        System.Assert.areEqual('Failed', failed[0].status, 'The filtered status is returned');
        System.Assert.isNotNull(unknownStatusError, 'An unknown status is rejected');
    }

    /**
     * With the centre flag off, the job list returns nothing.
     *
     * @since 2026-12
     */
    @IsTest
    static void jobListIsEmptyWhenCentreFlagIsOff() {
        setFlags(false, null, false);
        insert as system job('closed-list', 'Failed', false);
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser(VIEWER);
        List<AAREG_AdminP360CenterController.JobRow> jobs;

        System.runAs(admin) {
            System.Test.startTest();
            jobs = AAREG_AdminP360CenterController.getArchiveJobs(null);
            System.Test.stopTest();
        }

        System.Assert.isTrue(jobs.isEmpty(), 'No jobs are returned when the centre is closed');
    }

    /**
     * A viewer sees the active P360 code table values that are deployed with the package.
     *
     * @since 2026-12
     */
    @IsTest
    static void viewerSeesCodeTableValues() {
        enableCenter();
        User admin = createCenterUser(false);

        AAREG_AdminP360CenterController.Center center = openCenterAs(admin);

        System.Assert.isTrue(center.codeTableAvailable, 'Code tables are readable');
        System.Assert.isFalse(center.codeTableRows.isEmpty(), 'Deployed code table values are shown');
        System.Assert.isNotNull(center.codeTableRows[0].tableName, 'Each row names its table');
    }

    /**
     * A user without the viewer permission set gets no job data, only an unavailable marker.
     *
     * @since 2026-12
     */
    @IsTest
    static void minimumAccessUserGetsNoJobData() {
        enableCenter();
        insert as system job('private-job', 'Failed', true);
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        AAREG_AdminP360CenterController.Center center = openCenterAs(minimumAccessUser);

        System.Assert.isTrue(center.enabled, 'The flag itself is on');
        System.Assert.isFalse(center.jobsAvailable, 'Jobs are not readable without permission');
        System.Assert.isTrue(center.jobs.isEmpty(), 'No job rows leak');
        System.Assert.isTrue(center.stoppedChains.isEmpty(), 'No stopped chains leak');
        System.Assert.isTrue(center.statusCounts.isEmpty(), 'No counts leak');
        System.Assert.isTrue(center.settings.isEmpty(), 'No operational settings leak');
        System.Assert.isTrue(center.codeTableRows.isEmpty(), 'No code tables leak');
    }

    @IsTest
    static void supportCannotInvokePingDirectly() {
        enableCenter();
        User support = createCenterUser(false);
        configurePingEndpoint();
        P360_FakeSifServer p360 = P360_FakeSifServer.start();

        assertPingDenied(support, p360);
    }

    @IsTest
    static void fullAdminCannotInvokePingWithTheCentreOff() {
        setFlags(false, null, false);
        User fullAdmin = createCenterUser(true);
        configurePingEndpoint();
        P360_FakeSifServer p360 = P360_FakeSifServer.start();

        assertPingDenied(fullAdmin, p360);
    }

    @IsTest
    static void fullAdminPingUsesNamedCredentialAndLogsOnlyTheOutcome() {
        enableCenter();
        User fullAdmin = createCenterUser(true);
        configurePingEndpoint();
        P360_FakeSifServer p360 = P360_FakeSifServer.start()
            .answer('CaseService/Ping', 200, '{"Successful":true,"Detail":"synthetic-response-detail"}');

        AAREG_AdminP360CenterController.PingResult result;
        System.runAs(fullAdmin) {
            System.Test.startTest();
            result = AAREG_AdminP360CenterController.ping();
            System.Test.stopTest();
        }

        System.Assert.areEqual(1, p360.receivedRequests.size(), 'Exactly one Ping is requested');
        System.Assert.areEqual(
            'callout:P360AaregIntegrationTest/CaseService/Ping',
            p360.receivedRequests[0].getEndpoint()
        );
        System.Assert.areEqual('{"parameter":{}}', p360.receivedRequests[0].getBody());
        System.Assert.isTrue(result.successful, 'The diagnostic succeeded');
        System.Assert.areEqual('OK', result.outcome);
        System.Assert.isFalse(JSON.serialize(result).contains('synthetic-response-detail'));
        List<Application_Log__c> logs = [
            SELECT Log_Message__c, Pay_Load__c
            FROM Application_Log__c
            WHERE Category__c = 'P360'
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(1, logs.size(), 'The outcome is logged');
        System.Assert.areEqual('P360 Ping: OK (HTTP 200)', logs[0].Log_Message__c);
        System.Assert.isTrue(String.isBlank(logs[0].Pay_Load__c), 'No payload is logged');
    }

    private static User createCenterUser(Boolean allowPing) {
        User user;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            user = P360_TestDataFactory.createMinimumAccessUser();
            Set<String> permissionSetNames = new Set<String>{ VIEWER };
            if (allowPing) {
                permissionSetNames.add('AAREG_Admin_Full_Tools');
            }
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSet permissionSet : [SELECT Id FROM PermissionSet WHERE Name IN :permissionSetNames]) {
                assignments.add(new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = permissionSet.Id));
            }
            insert as system assignments;
        }
        return user;
    }

    private static void configurePingEndpoint() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            P360_Integration_Setting__c config = P360_Integration_Setting__c.getOrgDefaults();
            config.Named_Credential_Name__c = 'P360AaregIntegrationTest';
            upsert as system config;
        }
    }

    private static void assertPingDenied(User user, P360_FakeSifServer p360) {
        System.runAs(user) {
            System.Test.startTest();
            try {
                AAREG_AdminP360CenterController.ping();
                System.Assert.fail('Ping must be denied');
            } catch (AuraHandledException denied) {
                System.Assert.isNotNull(denied.getMessage());
            }
            System.Test.stopTest();
        }
        System.Assert.isTrue(p360.receivedRequests.isEmpty(), 'Denied requests never call P360');
    }

    @IsTest
    static void platforceToolsDoNotAuthoriseMigration() {
        enableCenter();
        User platforce = createCenterUser(true);
        System.runAs(platforce) {
            assertMigrationRejected(Date.newInstance(2026, 1, 1), 'Du har ikkje tilgang');
        }
    }

    @IsTest
    static void standaloneMigrationPermissionDoesNotAuthoriseMigration() {
        enableCenter();
        User operatorWithPermissionOnly = createCenterUser(false);
        PermissionSet migrationPermission = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'AAREG_Admin_P360_Migration'
            LIMIT 1
        ];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as system new PermissionSetAssignment(
                AssigneeId = operatorWithPermissionOnly.Id,
                PermissionSetId = migrationPermission.Id
            );
        }

        System.runAs(operatorWithPermissionOnly) {
            System.Assert.isTrue(
                FeatureManagement.checkPermission('AAREG_Migration_Run'),
                'The user has the standalone migration permission'
            );
            System.Assert.isFalse(
                P360_MigrationEnqueueBatch.hasAdminPermission(),
                'The migration permission does not replace Full admin group membership'
            );
            assertMigrationRejected(Date.newInstance(2026, 1, 1), 'Du har ikkje tilgang');
        }
    }

    @IsTest
    static void evenFullAdminCannotStartWithTheCentreOff() {
        setFlags(false, null, false);
        User fullAdmin = createMigrationOperator();
        System.runAs(fullAdmin) {
            assertMigrationRejected(Date.newInstance(2026, 1, 1), 'Du har ikkje tilgang');
        }
    }

    /**
     * A Full admin without direct archive-job creation access can enqueue an audited migration for a historical application.
     *
     * @since 2026-12
     */
    @IsTest
    static void fullAdminCanQueueHistoricalApplicationAfterConfirmingCutoff() {
        enableCenter();
        User fullAdmin = createMigrationOperator();
        Date cutoff = Date.newInstance(2026, 1, 1);
        insert as system new P360_Integration_Setting__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Migration_Cutoff__c = cutoff
        );
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            Status__c = 'Approved',
            ApplicationSubmittedDate__c = cutoff.addDays(-1)
        );
        insert as system application;

        Id jobId;
        System.runAs(fullAdmin) {
            System.Assert.isFalse(
                Schema.SObjectType.P360_Archive_Job__c.isCreateable(),
                'The migration operator has no direct archive-job Create access'
            );
            System.Test.startTest();
            assertMigrationRejected(null, 'stadfeste');
            assertMigrationRejected(cutoff.addDays(1), 'endra');
            jobId = AAREG_AdminP360CenterController.startMigration(cutoff);
            assertMigrationRejected(cutoff, 'allereie');
            System.Test.stopTest();
        }
        List<P360_Archive_Job__c> jobs = [
            SELECT Access_Request__c, Archive_Event_Type__c, Is_Migration__c, Status__c
            FROM P360_Archive_Job__c
            WHERE Application__c = :application.Id
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(1, jobs.size(), 'The batch queued one archive job for the historical application');
        System.Assert.areEqual(accessRequest.Id, jobs[0].Access_Request__c);
        System.Assert.areEqual('ApplicationDocument', jobs[0].Archive_Event_Type__c);
        System.Assert.isTrue(jobs[0].Is_Migration__c);
        System.Assert.areEqual('Pending', jobs[0].Status__c);
        Application_Log__c audit = [
            SELECT CreatedById, Pay_Load__c
            FROM Application_Log__c
            WHERE Category__c = 'AAREG_P360_Migration'
            WITH SYSTEM_MODE
        ];
        Map<String, Object> details = (Map<String, Object>) JSON.deserializeUntyped(audit.Pay_Load__c);
        System.Assert.areEqual(fullAdmin.Id, audit.CreatedById);
        System.Assert.areEqual(String.valueOf(jobId), details.get('jobId'));
        System.Assert.areEqual('Queued', details.get('outcome'));
    }

    /**
     * Fails a queued Full admin batch without archive jobs when the cutoff changes before execution.
     *
     * @since 2026-12-08
     */
    @IsTest
    static void queuedFullAdminMigrationFailsWhenCutoffChanges() {
        enableCenter();
        User fullAdmin = createMigrationOperator();
        Date cutoff = Date.newInstance(2026, 1, 1);
        P360_TestDataFactory.setMigrationCutoffDate(cutoff);
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        insert as system new Application__c(
            Access_Request__c = accessRequest.Id,
            Status__c = 'Approved',
            ApplicationSubmittedDate__c = cutoff.addDays(-1)
        );

        Id jobId;
        System.Test.startTest();
        System.runAs(fullAdmin) {
            jobId = AAREG_AdminP360CenterController.startMigration(cutoff);
        }
        P360_TestDataFactory.setMigrationCutoffDate(cutoff.addDays(1));
        Boolean cutoffRejectionSurfaced = false;
        try {
            System.Test.stopTest();
        } catch (P360_ContractException error) {
            cutoffRejectionSurfaced = error.getMessage().contains('cutoff changed after the batch was queued');
        }

        AsyncApexJob batchJob = [
            SELECT Status, NumberOfErrors, ExtendedStatus
            FROM AsyncApexJob
            WHERE Id = :jobId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.isTrue(cutoffRejectionSurfaced, 'The changed cutoff rejection is surfaced at batch execution');
        System.Assert.areEqual(
            'Failed',
            batchJob.Status,
            batchJob.ExtendedStatus == null ? 'The stale cutoff batch failed' : batchJob.ExtendedStatus
        );
        System.Assert.isTrue(batchJob.NumberOfErrors > 0, 'The stale cutoff must fail the queued batch');
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM P360_Archive_Job__c WHERE Is_Migration__c = TRUE WITH SYSTEM_MODE],
            'No archive jobs are created after the cutoff changes'
        );
    }

    @IsTest
    static void completedMigrationCannotBeRestartedFromTheCentre() {
        enableCenter();
        User fullAdmin = createMigrationOperator();
        Date cutoff = Date.newInstance(2026, 1, 1);
        insert as system new P360_Integration_Setting__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Migration_Cutoff__c = cutoff,
            Migration_Completed__c = true
        );
        System.runAs(fullAdmin) {
            assertMigrationRejected(cutoff, 'fullført');
        }
    }

    private static User createMigrationOperator() {
        User user;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PermissionSetGroup full = [SELECT Id FROM PermissionSetGroup WHERE DeveloperName = 'AAREG_Admin_Full'];
            System.Test.calculatePermissionSetGroup(full.Id);
            user = P360_TestDataFactory.createMinimumAccessUser();
            insert as system new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetGroupId = full.Id);
        }
        return user;
    }

    private static void assertMigrationRejected(Date cutoff, String messageFragment) {
        try {
            AAREG_AdminP360CenterController.startMigration(cutoff);
            System.Assert.fail('The migration request must be rejected');
        } catch (AuraHandledException denied) {
            System.Assert.isTrue(denied.getMessage().contains(messageFragment), denied.getMessage());
        }
    }
}
