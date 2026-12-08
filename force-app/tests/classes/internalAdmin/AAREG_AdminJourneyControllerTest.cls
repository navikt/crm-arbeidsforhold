/**
 * Behaviour tests for the Arbeidsforhold Admin application journey.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group Arbeidsforhold Admin
 */
@IsTest
private with sharing class AAREG_AdminJourneyControllerTest {
    private static Application__c insertApplication(Date submitted) {
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            ApplicationSubmittedDate__c = submitted
        );
        insert as system application;
        return application;
    }

    private static Set<String> sources(AAREG_AdminJourneyController.Journey journey) {
        Set<String> result = new Set<String>();
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            result.add(entry.source);
        }
        return result;
    }

    @IsTest
    static void journeyCombinesRelatedRecordsInChronologicalOrder() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        insert as system new Application_Decision__c(Application__c = application.Id);
        insert as system new P360_Archive_Job__c(
            Idempotency_Key__c = 'journey-1',
            Status__c = 'Failed',
            Archive_Event_Type__c = 'ApplicationDocument',
            Application__c = application.Id,
            Access_Request__c = application.Access_Request__c,
            Attempt_Count__c = 1,
            Correlation_Id__c = 'corr-journey',
            Last_Error_Code__c = 'P360_TIMEOUT'
        );

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getJourney(application.Id);
            System.Test.stopTest();
        }

        Set<String> found = sources(journey);
        System.Assert.isTrue(found.contains('Application__c'), 'Application events are included');
        System.Assert.isTrue(found.contains('Application_Decision__c'), 'Decisions are included');
        System.Assert.isTrue(found.contains('P360_Archive_Job__c'), 'P360 jobs are included');
        for (Integer i = 1; i < journey.entries.size(); i++) {
            System.Assert.isTrue(
                journey.entries[i - 1].timestamp <= journey.entries[i].timestamp,
                'Entries must be chronological'
            );
        }
        Boolean jobDetailShown = false;
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            jobDetailShown = jobDetailShown || (entry.detail != null && entry.detail.contains('corr-journey'));
        }
        System.Assert.isTrue(jobDetailShown, 'Job correlation id is part of the journey');
    }

    @IsTest
    static void missingStepsAreShownAsNotRecorded() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(null);

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getJourney(application.Id);
            System.Test.stopTest();
        }

        System.Assert.isTrue(journey.missingSteps.contains('Sendt inn'), 'Unsubmitted application shows missing step');
        System.Assert.isTrue(journey.missingSteps.contains('Vedtak'), 'Missing decision is shown');
        System.Assert.isTrue(journey.missingSteps.contains('Arkivert i P360'), 'Missing archive is shown');
    }

    /**
     * The Access Request journey includes events from every related application.
     * @since 2026-12
     */
    @IsTest
    static void accessRequestJourneyCombinesMultipleApplications() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Application__c firstApplication = new Application__c(
            Access_Request__c = accessRequest.Id,
            ApplicationSubmittedDate__c = Date.newInstance(2026, 11, 20)
        );
        Application__c secondApplication = new Application__c(Access_Request__c = accessRequest.Id);
        insert as system new List<Application__c>{ firstApplication, secondApplication };
        insert as system new Application_Decision__c(Application__c = secondApplication.Id);

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(accessRequest.Id);
            System.Test.stopTest();
        }

        Set<Id> applicationEvents = new Set<Id>();
        Boolean includesDecision = false;
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            if (entry.source == 'Application__c' && entry.title == 'Søknad oppretta') {
                applicationEvents.add(entry.recordId);
            }
            includesDecision = includesDecision || entry.source == 'Application_Decision__c';
        }
        System.Assert.areEqual(
            new Set<Id>{ firstApplication.Id, secondApplication.Id },
            applicationEvents,
            'Both applications under the Access Request must appear'
        );
        System.Assert.isTrue(includesDecision, 'A decision under a related application must appear');
    }

    /**
     * Agreements related to an application are included in the Access Request journey.
     * @since 2026-12
     */
    @IsTest
    static void agreementAppearsInAccessRequestJourney() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        Agreement__c agreement = new Agreement__c(Application__c = application.Id, Status__c = 'Active');
        insert as system agreement;

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(application.Access_Request__c);
            System.Test.stopTest();
        }

        Boolean agreementIncluded = false;
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            agreementIncluded = agreementIncluded || (entry.source == 'Agreement__c' && entry.recordId == agreement.Id);
        }
        System.Assert.isTrue(agreementIncluded, 'Agreement must be visible in the full timeline');
    }

    /**
     * A file linked directly to an agreement appears in the parent Access Request journey.
     * @since 2026-12
     */
    @IsTest
    static void accessRequestJourneyIncludesLinkedDocument() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        Agreement__c agreement = new Agreement__c(Application__c = application.Id, Status__c = 'Active');
        insert as system agreement;
        ContentVersion version = new ContentVersion(
            Title = 'Synthetic timeline file',
            PathOnClient = 'timeline-file.txt',
            VersionData = Blob.valueOf('Synthetic test content'),
            FirstPublishLocationId = agreement.Id
        );
        insert as system version;
        ContentVersion savedVersion = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :version.Id];

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(application.Access_Request__c);
            System.Test.stopTest();
        }

        Boolean fileIncluded = false;
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            fileIncluded =
                fileIncluded || (entry.source == 'ContentDocument' && entry.recordId == savedVersion.ContentDocumentId);
        }
        System.Assert.isTrue(fileIncluded, 'Linked documents must appear in the full timeline');
    }

    /**
     * An Access Request the current user cannot read is rejected explicitly.
     * @since 2026-12
     */
    @IsTest
    static void accessRequestWithoutReadAccessGetsExplanation() {
        Application__c application = insertApplication(System.today());
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        String message;

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            try {
                AAREG_AdminJourneyController.getAccessRequestJourney(application.Access_Request__c);
            } catch (AuraHandledException error) {
                message = error.getMessage();
            }
            System.Test.stopTest();
        }

        System.Assert.isNotNull(message, 'Unreadable Access Request must be explained');
    }

    /**
     * Applications hidden by record sharing are counted without exposing their entries.
     * @since 2026-12
     */
    @IsTest
    static void inaccessibleApplicationsAreNotCountedOrReturned() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        PermissionSet viewer = [SELECT Id FROM PermissionSet WHERE Name = 'AAREG_Admin_Viewer' LIMIT 1];
        User runningUser = new User(Id = UserInfo.getUserId());
        System.runAs(runningUser) {
            insert new PermissionSetAssignment(AssigneeId = minimumAccessUser.Id, PermissionSetId = viewer.Id);
        }

        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Application__c application = new Application__c(Access_Request__c = accessRequest.Id);
        insert as system application;

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(accessRequest.Id);
            System.Test.stopTest();
        }

        System.Assert.areEqual(0, journey.hiddenCount, 'Unreadable related record counts must not be disclosed');
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            System.Assert.areNotEqual(
                application.Id,
                entry.recordId,
                'The unreadable application must not be included in the timeline'
            );
        }
    }

    /**
     * The per-source limit does not classify omitted visible tasks as inaccessible.
     * @since 2026-12
     */
    @IsTest
    static void boundedTimelineDoesNotReportOmittedTasksAsHidden() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        List<Task> tasks = new List<Task>();
        for (Integer index = 0; index < 101; index++) {
            tasks.add(
                new Task(
                    WhatId = application.Id,
                    Subject = 'Timeline task',
                    Status = 'Not Started',
                    Priority = 'Normal'
                )
            );
        }
        insert as system tasks;

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(application.Access_Request__c);
            System.Test.stopTest();
        }

        Integer visibleTasks = 0;
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            if (entry.source == 'Task') {
                visibleTasks++;
            }
        }
        System.Assert.areEqual(100, visibleTasks, 'The timeline remains bounded to 100 tasks');
        System.Assert.areEqual(0, journey.hiddenCount, 'Visible tasks omitted by the limit are not hidden by access');
        System.Assert.isTrue(
            String.join(journey.notes, '\n').contains('Oppgåve'),
            'The timeline must identify that the task source reached its limit'
        );
    }

    /**
     * Decisions and agreements under an application beyond the limit are not reported as hidden.
     * @since 2026-12
     */
    @IsTest
    static void recordsUnderOmittedApplicationAreNotReportedAsHidden() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        List<Application__c> applications = new List<Application__c>();
        for (Integer index = 0; index < 101; index++) {
            applications.add(new Application__c(Access_Request__c = accessRequest.Id));
        }
        insert as system applications;
        Application__c omittedApplication = [
            SELECT Id
            FROM Application__c
            WHERE Access_Request__c = :accessRequest.Id
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 1
        ];
        insert as system new Application_Decision__c(Application__c = omittedApplication.Id);
        insert as system new Agreement__c(Application__c = omittedApplication.Id, Status__c = 'Active');

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(accessRequest.Id);
            System.Test.stopTest();
        }

        System.Assert.areEqual(0, journey.hiddenCount, 'Records outside the displayed applications are not hidden');
        System.Assert.isTrue(
            String.join(journey.notes, '\n').contains('Søknader'),
            'The timeline must identify that the application source reached its limit'
        );
    }

    @IsTest
    static void succeededArchiveJobCountsAsArchivedAndDateOnlyStepFollowsSameDayEvents() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        insert as system new P360_Archive_Job__c(
            Idempotency_Key__c = 'journey-archived',
            Status__c = 'Succeeded',
            Archive_Event_Type__c = 'ApplicationDocument',
            Application__c = application.Id,
            Access_Request__c = application.Access_Request__c,
            Attempt_Count__c = 1,
            Correlation_Id__c = 'corr-archived'
        );

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getJourney(application.Id);
            System.Test.stopTest();
        }

        System.Assert.isFalse(journey.missingSteps.contains('Arkivert i P360'), 'Succeeded job means archived');
        Integer createdIndex;
        Integer submittedIndex;
        for (Integer i = 0; i < journey.entries.size(); i++) {
            AAREG_AdminJourneyController.Entry entry = journey.entries[i];
            if (entry.title == 'Søknad oppretta') {
                createdIndex = i;
            } else if (entry.title == 'Sendt inn') {
                submittedIndex = i;
                System.Assert.isTrue(entry.dateOnly, 'Submitted date has no time of day');
            }
        }
        System.Assert.isTrue(submittedIndex > createdIndex, 'Date-only step must not precede same-day creation');
    }

    @IsTest
    static void onlySucceededApplicationDocumentJobCountsAsArchived() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        insert as system new P360_Archive_Job__c(
            Idempotency_Key__c = 'journey-attachment-only',
            Status__c = 'Succeeded',
            Archive_Event_Type__c = 'ApplicationAttachment',
            Application__c = application.Id,
            Access_Request__c = application.Access_Request__c,
            Attempt_Count__c = 1,
            Correlation_Id__c = 'corr-attachment'
        );

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getJourney(application.Id);
            System.Test.stopTest();
        }

        System.Assert.isTrue(
            journey.missingSteps.contains('Arkivert i P360'),
            'An archived attachment alone does not mean the application is archived'
        );
    }

    @IsTest
    static void openResubmissionArchiveIsShownAsNotArchived() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        insert as system new P360_Archive_Job__c(
            Idempotency_Key__c = 'journey-first-submission',
            Status__c = 'Succeeded',
            Archive_Event_Type__c = 'ApplicationDocument',
            Application__c = application.Id,
            Access_Request__c = application.Access_Request__c,
            Attempt_Count__c = 1,
            Correlation_Id__c = 'corr-first'
        );
        insert as system new P360_Archive_Job__c(
            Idempotency_Key__c = 'journey-second-submission',
            Status__c = 'Pending',
            Archive_Event_Type__c = 'ApplicationDocument',
            Application__c = application.Id,
            Access_Request__c = application.Access_Request__c,
            Attempt_Count__c = 0,
            Correlation_Id__c = 'corr-second'
        );

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getJourney(application.Id);
            System.Test.stopTest();
        }

        System.Assert.isTrue(
            journey.missingSteps.contains('Arkivert i P360'),
            'The latest submission is not archived while its job is still open'
        );
    }

    @IsTest
    static void journeyIncludesAgreementsLogsEmailsAndThreads() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        insert as system new Agreement__c(Application__c = application.Id);
        insert as system new Application_Log__c(
            Application_Domain__c = 'AAREG',
            Referrence_ID__c = application.Id,
            Source_Class__c = 'AAREG_ApplicationController',
            Log_Level__c = 'Error',
            Log_Message__c = 'x'.repeat(300)
        );
        insert as system new EmailMessage(
            RelatedToId = application.Id,
            Subject = 'Svar på søknad',
            Incoming = true,
            Status = '0'
        );
        insert as system new Thread__c(CRM_Related_Object__c = application.Id);

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getJourney(application.Id);
            System.Test.stopTest();
        }

        Set<String> found = sources(journey);
        System.Assert.isTrue(found.contains('Agreement__c'), 'Agreements are included');
        System.Assert.isTrue(found.contains('Application_Log__c'), 'Logs referring to the application are included');
        System.Assert.isTrue(found.contains('EmailMessage'), 'Related email is included');
        System.Assert.isTrue(found.contains('Thread__c'), 'Related dialogue is included');
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            if (entry.source == 'Application_Log__c') {
                System.Assert.isNull(entry.detail, 'Log messages may contain payloads and are never shown');
            }
            if (entry.source == 'EmailMessage') {
                System.Assert.areEqual('E-post motteken', entry.title, 'Incoming email is labelled as received');
                System.Assert.isNull(entry.detail, 'Email content is never shown');
            }
            if (entry.source == 'Thread__c') {
                System.Assert.isNull(entry.detail, 'Dialogue names may contain free text and are never shown');
            }
        }
    }

    @IsTest
    static void unknownApplicationIsExplained() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        delete as system application;
        String message;

        System.runAs(admin) {
            System.Test.startTest();
            try {
                AAREG_AdminJourneyController.getJourney(application.Id);
            } catch (AuraHandledException error) {
                message = error.getMessage();
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(
            message != null && message.startsWith('Fann ikkje søknaden'),
            'A missing application must be explained'
        );
    }

    @IsTest
    static void userWithoutAccessGetsExplanation() {
        Application__c application = insertApplication(System.today());
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        String message;

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            try {
                AAREG_AdminJourneyController.getJourney(application.Id);
            } catch (AuraHandledException error) {
                message = error.getMessage();
            }
            System.Test.stopTest();
        }

        System.Assert.isNotNull(message, 'Unreadable application must be explained');
    }
}
