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

    private static void setAccessRequestJourneyFlag(Boolean enabled, String requiredPermission) {
        CustomMetadataDAO.customMetadataRecordsMap.put(
            FeatureToggleBase.METADATA_QUERY,
            new List<Feature_Flag__mdt>{
                new Feature_Flag__mdt(
                    MasterLabel = AAREG_AdminJourneyGate.ACCESS_REQUEST_JOURNEY,
                    DeveloperName = AAREG_AdminJourneyGate.ACCESS_REQUEST_JOURNEY,
                    Is_Enabled__c = enabled,
                    Required_Custom_Permission__c = requiredPermission
                )
            }
        );
        AAREG_AdminJourneyGate.resetFeatureToggle();
    }

    private static void enableAccessRequestJourney() {
        setAccessRequestJourneyFlag(true, null);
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
        enableAccessRequestJourney();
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
        enableAccessRequestJourney();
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
        enableAccessRequestJourney();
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
     * One document linked to both the application and its request appears once in the draft phase.
     * @since 2026-12-08
     */
    @IsTest
    static void normalUploadLinkedToBothParentsAppearsOnce() {
        enableAccessRequestJourney();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        ContentVersion version = new ContentVersion(
            Title = 'Synthetic draft file',
            PathOnClient = 'draft-file.txt',
            VersionData = Blob.valueOf('Synthetic test content'),
            FirstPublishLocationId = application.Id
        );
        insert as system version;
        ContentVersion savedVersion = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :version.Id];
        insert as system new ContentDocumentLink(
            LinkedEntityId = application.Access_Request__c,
            ContentDocumentId = savedVersion.ContentDocumentId,
            ShareType = 'I'
        );

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(application.Access_Request__c);
            System.Test.stopTest();
        }

        Integer matchingFiles = 0;
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            if (entry.source == 'ContentDocument' && entry.recordId == savedVersion.ContentDocumentId) {
                matchingFiles++;
                System.Assert.areEqual('DRAFT', entry.phase, 'Application uploads belong to the draft phase');
            }
        }
        System.Assert.areEqual(1, matchingFiles, 'The same upload linked to two parents appears once');
    }

    /**
     * Agreement-linked documents retain the agreement phase in the Access Request journey.
     * @since 2026-12-08
     */
    @IsTest
    static void agreementLinkedDocumentUsesAgreementPhase() {
        enableAccessRequestJourney();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        Agreement__c agreement = new Agreement__c(Application__c = application.Id, Status__c = 'Active');
        insert as system agreement;
        ContentVersion version = new ContentVersion(
            Title = 'Synthetic agreement file',
            PathOnClient = 'agreement-file.txt',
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

        AAREG_AdminJourneyController.Entry fileEntry;
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            if (entry.source == 'ContentDocument' && entry.recordId == savedVersion.ContentDocumentId) {
                fileEntry = entry;
            }
        }
        System.Assert.isNotNull(fileEntry, 'The agreement-linked file must be included');
        System.Assert.areEqual('AGREEMENT', fileEntry.phase, 'The file must retain its parent phase');
    }

    /**
     * A file uploaded earlier and linked to the application later is placed at the time it was linked.
     * @since 2026-12-08
     */
    @IsTest
    static void fileIsPlacedWhenItWasLinkedToTheApplication() {
        enableAccessRequestJourney();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        ContentVersion version = new ContentVersion(
            Title = 'Synthetic earlier file',
            PathOnClient = 'earlier-file.txt',
            VersionData = Blob.valueOf('Synthetic test content')
        );
        insert as system version;
        Id documentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :version.Id WITH SYSTEM_MODE]
        .ContentDocumentId;
        System.Test.setCreatedDate(documentId, Datetime.now().addDays(-3));
        insert as system new ContentDocumentLink(
            LinkedEntityId = application.Id,
            ContentDocumentId = documentId,
            ShareType = 'I'
        );
        Datetime linkedAt = [
            SELECT SystemModstamp
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :application.Id AND ContentDocumentId = :documentId
            WITH SYSTEM_MODE
        ]
        .SystemModstamp;

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(application.Access_Request__c);
            System.Test.stopTest();
        }

        AAREG_AdminJourneyController.Entry fileEntry;
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            if (entry.source == 'ContentDocument' && entry.recordId == documentId) {
                fileEntry = entry;
            }
        }
        System.Assert.isNotNull(fileEntry, 'The linked file must be included');
        System.Assert.areEqual(linkedAt, fileEntry.timestamp, 'The file event uses the time it was linked');
    }

    /**
     * Both links on one page resolve to the timestamp and phase of the agreement link.
     * @since 2026-12-08
     */
    @IsTest
    static void agreementLinkSuppliesPhaseAndTimeForTheSameFileOnOnePage() {
        Application__c application = insertApplication(null);
        Agreement__c agreement = new Agreement__c(Application__c = application.Id, Status__c = 'Active');
        insert as system agreement;
        ContentVersion version = new ContentVersion(
            Title = 'Synthetic file linked twice',
            PathOnClient = 'linked-twice.txt',
            VersionData = Blob.valueOf('Synthetic test content'),
            FirstPublishLocationId = application.Id
        );
        insert as system version;
        Id documentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :version.Id WITH SYSTEM_MODE]
        .ContentDocumentId;
        ContentDocumentLink agreementLink = new ContentDocumentLink(
            LinkedEntityId = agreement.Id,
            ContentDocumentId = documentId,
            ShareType = 'I'
        );
        insert as system agreementLink;
        ContentDocumentLink applicationLink = [
            SELECT Id
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :application.Id AND ContentDocumentId = :documentId
            WITH SYSTEM_MODE
        ];
        Datetime earlier = Datetime.newInstanceGmt(2026, 11, 4, 10, 0, 0);
        Datetime later = earlier.addDays(1);
        List<ContentDocumentLink> page = (List<ContentDocumentLink>) JSON.deserialize(
            JSON.serialize(
                new List<Map<String, Object>>{
                    new Map<String, Object>{
                        'Id' => applicationLink.Id,
                        'ContentDocumentId' => documentId,
                        'LinkedEntityId' => application.Id,
                        'SystemModstamp' => earlier
                    },
                    new Map<String, Object>{
                        'Id' => agreementLink.Id,
                        'ContentDocumentId' => documentId,
                        'LinkedEntityId' => agreement.Id,
                        'SystemModstamp' => later
                    }
                }
            ),
            List<ContentDocumentLink>.class
        );
        AAREG_AdminJourneyController.Journey journey = new AAREG_AdminJourneyController.Journey();

        AAREG_AdminJourneyController.collectRequestFileEntries(
            journey,
            page,
            new Map<Id, String>{ application.Id => 'DRAFT', agreement.Id => 'AGREEMENT' }
        );

        System.Assert.areEqual(1, journey.entries.size());
        System.Assert.areEqual('AGREEMENT', journey.entries[0].phase);
        System.Assert.areEqual(later, journey.entries[0].timestamp);
        System.Assert.areEqual(agreementLink.Id, journey.entries[0].sourceRecordId);
    }

    /**
     * An SMS sent through a dialogue on the application appears without its content or recipient.
     * @since 2026-12-08
     */
    @IsTest
    static void smsSentThroughApplicationDialogueAppearsWithoutContent() {
        enableAccessRequestJourney();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        Thread__c applicationThread = new Thread__c(CRM_Related_Object__c = application.Id);
        Thread__c unrelatedThread = new Thread__c();
        insert as system new List<Thread__c>{ applicationThread, unrelatedThread };
        SMS__c applicationSms = new SMS__c(
            Thread__c = applicationThread.Id,
            Domain__c = 'AAREG',
            Type__c = 'Security Alert',
            Status__c = 'Sent',
            Message__c = 'Synthetic message text'
        );
        SMS__c unrelatedSms = new SMS__c(
            Thread__c = unrelatedThread.Id,
            Domain__c = 'AAREG',
            Type__c = 'Security Alert',
            Status__c = 'Sent'
        );
        insert as system new List<SMS__c>{ applicationSms, unrelatedSms };

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(application.Access_Request__c);
            System.Test.stopTest();
        }

        AAREG_AdminJourneyController.Entry smsEntry;
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            if (entry.source == 'SMS__c') {
                System.Assert.areNotEqual(unrelatedSms.Id, entry.recordId, 'SMS on other dialogues are excluded');
                smsEntry = entry;
            }
        }
        System.Assert.isNotNull(smsEntry, 'SMS on the application dialogue must be included');
        System.Assert.areEqual(applicationSms.Id, smsEntry.recordId, 'The entry links to the SMS record');
        System.Assert.isFalse(
            smsEntry.detail.contains('Synthetic message text'),
            'SMS content is never shown in the timeline'
        );
        System.Assert.areEqual(
            'Status: Sent, type: Security Alert',
            smsEntry.detail,
            'Only structured SMS values are shown'
        );
    }

    /**
     * Denied SMS and dialogue access only explains the missing source without revealing related message counts.
     * @since 2026-12-08
     */
    @IsTest
    static void smsDenialDoesNotRevealEntriesOrCounts() {
        enableAccessRequestJourney();
        User reader = P360_TestDataFactory.createMinimumAccessUser();
        grantJourneySmsPermissions(reader, false, false, false);
        Access_Request__c request = new Access_Request__c();
        insert as system request;
        Id ownerId = UserInfo.getUserId();
        Id dialogueId = insertJourneyDialogue(request.Id, ownerId);
        Integer hiddenBeforeSms = readHiddenCount(reader, request.Id);
        insertJourneySms(dialogueId, ownerId);

        System.runAs(reader) {
            System.Assert.isFalse(Schema.SObjectType.SMS__c.isAccessible(), 'The reader must lack SMS object access');
            System.Test.startTest();
            AAREG_AdminJourneyController.Journey journey = AAREG_AdminJourneyController.getAccessRequestJourney(
                request.Id
            );
            System.Test.stopTest();
            System.Assert.isFalse(sources(journey).contains('SMS__c'));
            System.Assert.isTrue(journey.notes.contains(System.Label.AAREG_AdminJourney_SmsHidden));
            System.Assert.areEqual(hiddenBeforeSms, journey.hiddenCount, 'Unreadable messages are not counted');
        }
    }

    /**
     * A reader with just the SMS summary fields can read the event but cannot read its text or recipient.
     * @since 2026-12-08
     */
    @IsTest
    static void smsSummaryDoesNotRequireMessageOrRecipientAccess() {
        enableAccessRequestJourney();
        User reader = P360_TestDataFactory.createMinimumAccessUser();
        grantJourneySmsPermissions(reader, true, true, true);
        Access_Request__c request = new Access_Request__c();
        insert as system request;
        SMS__c message = insertJourneySms(insertJourneyDialogue(request.Id, reader.Id), reader.Id);
        Datetime sentAt = [SELECT CreatedDate FROM SMS__c WHERE Id = :message.Id WITH SYSTEM_MODE].CreatedDate;

        System.runAs(reader) {
            System.Assert.isFalse(SMS__c.Message__c.getDescribe().isAccessible());
            System.Assert.isFalse(SMS__c.Recipient__c.getDescribe().isAccessible());
            System.Test.startTest();
            AAREG_AdminJourneyController.Journey journey = AAREG_AdminJourneyController.getAccessRequestJourney(
                request.Id
            );
            System.Test.stopTest();
            List<AAREG_AdminJourneyController.Entry> smsEntries = new List<AAREG_AdminJourneyController.Entry>();
            for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
                if (entry.source == 'SMS__c') {
                    smsEntries.add(entry);
                }
            }
            System.Assert.areEqual(1, smsEntries.size());
            System.Assert.areEqual(message.Id, smsEntries[0].recordId);
            System.Assert.areEqual(sentAt, smsEntries[0].timestamp);
            System.Assert.areEqual('Status: Sent, type: Security Alert', smsEntries[0].detail);
        }
    }

    private static void assertUnreadableSmsDoesNotRevealMessages(Boolean readThread, Boolean readStatus) {
        enableAccessRequestJourney();
        User reader = P360_TestDataFactory.createMinimumAccessUser();
        grantJourneySmsPermissions(reader, true, readThread, readStatus);
        Access_Request__c request = new Access_Request__c();
        insert as system request;
        Id dialogueId = insertJourneyDialogue(request.Id, reader.Id);
        Integer hiddenBeforeSms = readHiddenCount(reader, request.Id);
        insertJourneySms(dialogueId, reader.Id);

        System.runAs(reader) {
            System.Assert.isTrue(Schema.SObjectType.SMS__c.isAccessible());
            System.Assert.areEqual(readThread, Schema.SObjectType.Thread__c.isAccessible());
            System.Assert.areEqual(readStatus, SMS__c.Status__c.getDescribe().isAccessible());
            System.Test.startTest();
            AAREG_AdminJourneyController.Journey journey = AAREG_AdminJourneyController.getAccessRequestJourney(
                request.Id
            );
            System.Test.stopTest();
            System.Assert.isFalse(sources(journey).contains('SMS__c'));
            System.Assert.isTrue(journey.notes.contains(System.Label.AAREG_AdminJourney_SmsUnreadable));
            System.Assert.areEqual(
                hiddenBeforeSms,
                journey.hiddenCount,
                'An unreadable SMS must not affect the count even if the dialogue itself is counted'
            );
        }
    }

    /**
     * SMS linked to a thread hidden by record sharing contributes no journey entries or hidden-record count.
     * @since 2026-12-08
     */
    @IsTest
    static void smsOnUnsharedThreadDoesNotRevealEntriesOrCounts() {
        enableAccessRequestJourney();
        User reader = P360_TestDataFactory.createMinimumAccessUser();
        grantJourneySmsPermissions(reader, true, true, true);
        Access_Request__c request = new Access_Request__c();
        insert as system request;
        Id ownerId = UserInfo.getUserId();
        Id dialogueId = insertJourneyDialogue(request.Id, ownerId);
        Integer hiddenBeforeSms = readHiddenCount(reader, request.Id);
        insertJourneySms(dialogueId, ownerId);

        UserRecordAccess dialogueAccess = [
            SELECT RecordId, HasReadAccess
            FROM UserRecordAccess
            WHERE UserId = :reader.Id AND RecordId = :dialogueId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.isFalse(dialogueAccess.HasReadAccess, 'The fixture must hide the owning thread by sharing');

        System.runAs(reader) {
            System.Assert.isTrue(Schema.SObjectType.Thread__c.isAccessible(), 'The user can read thread objects');
            System.Assert.isTrue(Schema.SObjectType.SMS__c.isAccessible(), 'The user can read SMS objects');
            System.Test.startTest();
            AAREG_AdminJourneyController.Journey journey = AAREG_AdminJourneyController.getAccessRequestJourney(
                request.Id
            );
            System.Test.stopTest();
            System.Assert.isFalse(sources(journey).contains('Thread__c'), 'A shared-away thread is not returned');
            System.Assert.isFalse(sources(journey).contains('SMS__c'), 'SMS on the hidden thread is not returned');
            System.Assert.areEqual(
                hiddenBeforeSms,
                journey.hiddenCount,
                'Records hidden by sharing do not change the hidden-record count'
            );
        }
    }

    /**
     * SMS object access alone does not reveal messages when their status cannot be read.
     * @since 2026-12-08
     */
    @IsTest
    static void unreadableSmsStatusDoesNotRevealMessages() {
        assertUnreadableSmsDoesNotRevealMessages(true, false);
    }

    /**
     * SMS summary access does not reveal messages when the dialogue object cannot be read.
     * @since 2026-12-08
     */
    @IsTest
    static void unreadableDialogueDoesNotRevealMessages() {
        assertUnreadableSmsDoesNotRevealMessages(false, true);
    }

    private static Integer readHiddenCount(User reader, Id requestId) {
        Integer hiddenCount;
        System.runAs(reader) {
            hiddenCount = AAREG_AdminJourneyController.getAccessRequestJourney(requestId).hiddenCount;
        }
        return hiddenCount;
    }

    private static Id insertJourneyDialogue(Id requestId, Id ownerId) {
        Thread__c dialogue = new Thread__c(CRM_Related_Object__c = requestId);
        System.runAs(new User(Id = ownerId)) {
            insert as system dialogue;
        }
        return dialogue.Id;
    }

    private static SMS__c insertJourneySms(Id dialogueId, Id ownerId) {
        SMS__c message = new SMS__c(
            Thread__c = dialogueId,
            Domain__c = 'AAREG',
            Type__c = 'Security Alert',
            Status__c = 'Sent',
            Message__c = 'Synthetic message text'
        );
        System.runAs(new User(Id = ownerId)) {
            insert as system message;
        }
        return message;
    }

    private static void grantJourneySmsPermissions(
        User reader,
        Boolean readSms,
        Boolean readThread,
        Boolean readStatus
    ) {
        User runningUser = new User(Id = UserInfo.getUserId());
        PermissionSet viewer = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'AAREG_Admin_Viewer'
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.runAs(runningUser) {
            insert as system new PermissionSetAssignment(AssigneeId = reader.Id, PermissionSetId = viewer.Id);
            if (!readSms) {
                return;
            }
            PermissionSet summary = new PermissionSet(
                Name = 'AAREG_Test_Sms_Summary',
                Label = 'AAREG Test SMS Summary'
            );
            insert as system summary;
            List<ObjectPermissions> objects = new List<ObjectPermissions>{
                new ObjectPermissions(ParentId = summary.Id, SobjectType = 'SMS__c', PermissionsRead = true)
            };
            List<FieldPermissions> fields = new List<FieldPermissions>{
                new FieldPermissions(
                    ParentId = summary.Id,
                    SobjectType = 'SMS__c',
                    Field = 'SMS__c.Type__c',
                    PermissionsRead = true
                )
            };
            if (readThread) {
                objects.add(
                    new ObjectPermissions(ParentId = summary.Id, SobjectType = 'Thread__c', PermissionsRead = true)
                );
                fields.add(
                    new FieldPermissions(
                        ParentId = summary.Id,
                        SobjectType = 'Thread__c',
                        Field = 'Thread__c.CRM_Related_Object__c',
                        PermissionsRead = true
                    )
                );
                fields.add(
                    new FieldPermissions(
                        ParentId = summary.Id,
                        SobjectType = 'SMS__c',
                        Field = 'SMS__c.Thread__c',
                        PermissionsRead = true
                    )
                );
            }
            if (readStatus) {
                fields.add(
                    new FieldPermissions(
                        ParentId = summary.Id,
                        SobjectType = 'SMS__c',
                        Field = 'SMS__c.Status__c',
                        PermissionsRead = true
                    )
                );
            }
            insert as system objects;
            List<FieldPermissions> permissionableFields = new List<FieldPermissions>();
            for (FieldPermissions field : fields) {
                String fieldApiName = field.Field.substringAfter('.');
                if (
                    Schema.getGlobalDescribe()
                        .get(field.SobjectType)
                        .getDescribe()
                        .fields.getMap()
                        .get(fieldApiName)
                        .getDescribe()
                        .isPermissionable()
                ) {
                    permissionableFields.add(field);
                }
            }
            insert as system permissionableFields;
            insert as system new PermissionSetAssignment(AssigneeId = reader.Id, PermissionSetId = summary.Id);
        }
    }

    /**
     * An Admin Viewer can read the structured outcome used by the agreement history timeline.
     * @since 2026-12-08
     */
    @IsTest
    static void adminViewerCanReadAgreementRevisionOutcome() {
        User viewerUser = P360_TestDataFactory.createMinimumAccessUser();
        PermissionSet viewer = [SELECT Id FROM PermissionSet WHERE Name = 'AAREG_Admin_Viewer' LIMIT 1];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as system new PermissionSetAssignment(AssigneeId = viewerUser.Id, PermissionSetId = viewer.Id);
        }

        System.runAs(viewerUser) {
            System.Test.startTest();
            Boolean canReadOutcome = Agreement__c.LastRevisionOutcome__c.getDescribe().isAccessible();
            System.Test.stopTest();
            System.Assert.isTrue(canReadOutcome, 'The Admin Viewer must have read access to the revision outcome');
        }
    }

    /**
     * Expected steps are not reported as missing while their event sources are truncated.
     * @since 2026-12-08
     */
    @IsTest
    static void truncatedSourcesDoNotReportDecisionsAgreementsOrArchivesAsMissing() {
        enableAccessRequestJourney();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        List<Application__c> applications = new List<Application__c>();
        for (Integer index = 0; index < 4; index++) {
            applications.add(
                new Application__c(Access_Request__c = accessRequest.Id, ApplicationSubmittedDate__c = System.today())
            );
        }
        insert as system applications;
        Map<Id, Application__c> storedApplications = new Map<Id, Application__c>(
            [SELECT Id, Name FROM Application__c WHERE Access_Request__c = :accessRequest.Id WITH SYSTEM_MODE]
        );
        Application__c decisionBeyondPage = storedApplications.get(applications[1].Id);
        Application__c agreementBeyondPage = storedApplications.get(applications[2].Id);
        Application__c archiveBeyondPage = storedApplications.get(applications[3].Id);

        List<Application_Decision__c> decisions = new List<Application_Decision__c>();
        decisions.add(new Application_Decision__c(Application__c = agreementBeyondPage.Id));
        for (Integer index = 0; index < 99; index++) {
            decisions.add(new Application_Decision__c(Application__c = applications[0].Id));
        }
        decisions.add(new Application_Decision__c(Application__c = decisionBeyondPage.Id));
        insert as system decisions;
        Datetime afterFirstPage = System.now().addMinutes(1);
        System.Test.setCreatedDate(decisions[100].Id, afterFirstPage);
        insert as system new Application_Decision_Details__c(
            Application_Decision__c = decisions[0].Id,
            Approved__c = true,
            Purpose__c = 'Kontroll av førerkort',
            Processing_Basis__c = 'Behandlingsgrunnlag',
            Legal_Basis__c = 'Lov om test § 1',
            API_Access__c = true,
            Online_Access__c = true,
            Extraction_Access__c = false
        );

        List<Agreement__c> agreements = new List<Agreement__c>();
        for (Integer index = 0; index < 100; index++) {
            agreements.add(new Agreement__c(Application__c = applications[0].Id, Status__c = 'Active'));
        }
        agreements.add(new Agreement__c(Application__c = agreementBeyondPage.Id, Status__c = 'Active'));
        insert as system agreements;
        System.Test.setCreatedDate(agreements[100].Id, afterFirstPage);

        List<P360_Archive_Job__c> jobs = new List<P360_Archive_Job__c>();
        for (Integer index = 0; index < 100; index++) {
            jobs.add(
                new P360_Archive_Job__c(
                    Idempotency_Key__c = 'journey-truncated-' + index,
                    Status__c = 'Failed',
                    Archive_Event_Type__c = 'ApplicationDocument',
                    Application__c = applications[0].Id,
                    Access_Request__c = accessRequest.Id,
                    Attempt_Count__c = 1,
                    Correlation_Id__c = 'journey-truncated-' + index
                )
            );
        }
        jobs.add(
            new P360_Archive_Job__c(
                Idempotency_Key__c = 'journey-truncated-archive',
                Status__c = 'Succeeded',
                Archive_Event_Type__c = 'ApplicationDocument',
                Application__c = archiveBeyondPage.Id,
                Access_Request__c = accessRequest.Id,
                Attempt_Count__c = 1,
                Correlation_Id__c = 'journey-truncated-archive'
            )
        );
        insert as system jobs;
        System.Test.setCreatedDate(jobs[100].Id, afterFirstPage);

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(accessRequest.Id);
            System.Test.stopTest();
        }

        Set<String> truncatedSources = new Set<String>();
        for (AAREG_AdminJourneyController.SourceContinuation continuation : journey.continuations) {
            truncatedSources.add(continuation.source);
        }
        System.Assert.isTrue(
            truncatedSources.containsAll(
                new Set<String>{ 'Application_Decision__c', 'Agreement__c', 'P360_Archive_Job__c' }
            ),
            'All three event sources must be truncated for this scenario'
        );
        System.Assert.isTrue(
            journey.missingSteps.contains(archiveBeyondPage.Name + ': Vedtak'),
            'An application without a decision must still be reported'
        );
        System.Assert.isTrue(
            journey.missingSteps.contains(decisionBeyondPage.Name + ': Arkivert i P360'),
            'An application without a successful archive must still be reported'
        );
        System.Assert.isFalse(
            journey.missingSteps.contains(decisionBeyondPage.Name + ': Vedtak'),
            'A decision beyond the first page must not be reported as missing'
        );
        System.Assert.isFalse(
            journey.missingSteps.contains(agreementBeyondPage.Name + ': Avtale'),
            'An agreement beyond the first page must not be reported as missing'
        );
        System.Assert.isFalse(
            journey.missingSteps.contains(archiveBeyondPage.Name + ': Arkivert i P360'),
            'A successful archive job beyond the first page must not be reported as missing'
        );
    }

    /**
     * A task continuation returns remaining nondeleted tasks and then signals completion.
     * @since 2026-12-08
     */
    @IsTest
    static void nextSourcePageReturnsRemainingTasks() {
        enableAccessRequestJourney();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        List<Task> tasks = new List<Task>();
        for (Integer index = 0; index < 101; index++) {
            tasks.add(
                new Task(
                    WhatId = application.Id,
                    Subject = 'Timeline page task',
                    Status = 'Not Started',
                    Priority = 'Normal'
                )
            );
        }
        insert as system tasks;
        Task deletedTask = new Task(
            WhatId = application.Id,
            Subject = 'Deleted timeline task',
            Status = 'Not Started',
            Priority = 'Normal'
        );
        insert as system deletedTask;
        delete as system deletedTask;

        AAREG_AdminJourneyController.Journey firstPage;
        System.runAs(admin) {
            firstPage = AAREG_AdminJourneyController.getAccessRequestJourney(application.Access_Request__c);
        }

        AAREG_AdminJourneyController.SourceContinuation continuation;
        Integer firstPageTasks = 0;
        for (AAREG_AdminJourneyController.Entry entry : firstPage.entries) {
            if (entry.source == 'Task') {
                firstPageTasks++;
                System.Assert.areNotEqual(deletedTask.Id, entry.recordId, 'Deleted tasks must not be shown');
            }
        }
        for (AAREG_AdminJourneyController.SourceContinuation page : firstPage.continuations) {
            if (page.source == 'Task') {
                continuation = page;
            }
        }
        System.Assert.areEqual(100, firstPageTasks, 'The first page is bounded to 100 tasks');
        System.Assert.isNotNull(continuation, 'The truncated source must return a continuation');

        AAREG_AdminJourneyController.Journey nextPage;
        System.runAs(admin) {
            System.Test.startTest();
            nextPage = AAREG_AdminJourneyController.getMoreAccessRequestJourneyEvents(
                application.Access_Request__c,
                continuation.source,
                continuation.afterTimestamp,
                continuation.afterRecordId
            );
            System.Test.stopTest();
        }

        Integer nextPageTasks = 0;
        for (AAREG_AdminJourneyController.Entry entry : nextPage.entries) {
            if (entry.source == 'Task') {
                nextPageTasks++;
                System.Assert.areNotEqual(deletedTask.Id, entry.recordId, 'Deleted tasks must not be paginated');
            }
        }
        System.Assert.areEqual(1, nextPageTasks, 'The next page returns the remaining task');
        for (AAREG_AdminJourneyController.SourceContinuation page : nextPage.continuations) {
            System.Assert.areNotEqual('Task', page.source, 'The task continuation is removed when exhausted');
        }
    }

    /**
     * Generated application lifecycle events stay within the 100-event source page limit.
     * @since 2026-12-08
     */
    @IsTest
    static void applicationLifecycleEventsRespectPerSourcePageLimit() {
        enableAccessRequestJourney();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        List<Application__c> applications = new List<Application__c>();
        for (Integer index = 0; index < 21; index++) {
            applications.add(
                new Application__c(
                    Access_Request__c = accessRequest.Id,
                    ApplicationSubmittedDate__c = System.today(),
                    DecisionDate__c = System.today(),
                    AA_ApplicationArchivedDate__c = System.now(),
                    AA_DecisionArchivedDate__c = System.now()
                )
            );
        }
        insert as system applications;

        AAREG_AdminJourneyController.Journey firstPage;
        System.runAs(admin) {
            firstPage = AAREG_AdminJourneyController.getAccessRequestJourney(accessRequest.Id);
        }
        Integer firstPageApplicationEvents = 0;
        AAREG_AdminJourneyController.SourceContinuation continuation;
        for (AAREG_AdminJourneyController.Entry entry : firstPage.entries) {
            if (entry.source == 'Application__c') {
                firstPageApplicationEvents++;
            }
        }
        for (AAREG_AdminJourneyController.SourceContinuation page : firstPage.continuations) {
            if (page.source == 'Application__c') {
                continuation = page;
            }
        }

        System.Assert.areEqual(100, firstPageApplicationEvents, 'No application page may exceed 100 events');
        System.Assert.isNotNull(continuation, 'Remaining application events must have a continuation');

        AAREG_AdminJourneyController.Journey nextPage;
        System.runAs(admin) {
            System.Test.startTest();
            nextPage = AAREG_AdminJourneyController.getMoreAccessRequestJourneyEvents(
                accessRequest.Id,
                continuation.source,
                continuation.afterTimestamp,
                continuation.afterRecordId
            );
            System.Test.stopTest();
        }
        Integer nextPageApplicationEvents = 0;
        for (AAREG_AdminJourneyController.Entry entry : nextPage.entries) {
            if (entry.source == 'Application__c') {
                nextPageApplicationEvents++;
            }
        }
        System.Assert.areEqual(
            5,
            nextPageApplicationEvents,
            'The next application page returns remaining lifecycle events'
        );
        for (AAREG_AdminJourneyController.SourceContinuation page : nextPage.continuations) {
            System.Assert.areNotEqual('Application__c', page.source, 'The exhausted application source is removed');
        }
    }

    /**
     * Related activity remains in scope when its application is beyond the first application page.
     * @since 2026-12-08
     */
    @IsTest
    static void relatedEventsIncludeApplicationsBeyondVisibleApplicationPage() {
        enableAccessRequestJourney();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        List<Application__c> applications = new List<Application__c>();
        for (Integer index = 0; index < 101; index++) {
            applications.add(new Application__c(Access_Request__c = accessRequest.Id));
        }
        insert as system applications;
        List<Application__c> orderedApplications = [
            SELECT Id
            FROM Application__c
            WHERE Access_Request__c = :accessRequest.Id
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
        ];
        Id beyondVisiblePageId = orderedApplications[100].Id;
        Task relatedTask = new Task(
            WhatId = beyondVisiblePageId,
            Subject = 'Activity outside the first application page',
            Status = 'Not Started',
            Priority = 'Normal'
        );
        insert as system relatedTask;

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(accessRequest.Id);
            System.Test.stopTest();
        }

        Boolean taskIncluded = false;
        Boolean applicationIncluded = false;
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            taskIncluded = taskIncluded || (entry.source == 'Task' && entry.recordId == relatedTask.Id);
            applicationIncluded =
                applicationIncluded || (entry.source == 'Application__c' && entry.recordId == beyondVisiblePageId);
        }
        System.Assert.isTrue(taskIncluded, 'Related task must be found using the complete application scope');
        System.Assert.isFalse(applicationIncluded, 'The first page remains bounded to 100 application events');

        AAREG_AdminJourneyController.SourceContinuation applicationContinuation;
        for (AAREG_AdminJourneyController.SourceContinuation continuation : journey.continuations) {
            if (continuation.source == 'Application__c') {
                applicationContinuation = continuation;
            }
        }
        System.Assert.isNotNull(applicationContinuation, 'The remaining applications must be pageable');
        Integer queryRows;
        System.runAs(admin) {
            Integer before = Limits.getQueryRows();
            AAREG_AdminJourneyController.getMoreAccessRequestJourneyEvents(
                accessRequest.Id,
                applicationContinuation.source,
                applicationContinuation.afterTimestamp,
                applicationContinuation.afterRecordId
            );
            queryRows = Limits.getQueryRows() - before;
        }
        System.Assert.isTrue(
            queryRows < applications.size(),
            'An application continuation must not query the entire parent scope'
        );
    }

    /**
     * An Access Request the current user cannot read is rejected explicitly.
     * @since 2026-12
     */
    @IsTest
    static void accessRequestWithoutReadAccessGetsExplanation() {
        enableAccessRequestJourney();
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
        enableAccessRequestJourney();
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
        enableAccessRequestJourney();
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
        Boolean taskContinuationAvailable = false;
        for (AAREG_AdminJourneyController.SourceContinuation continuation : journey.continuations) {
            taskContinuationAvailable = taskContinuationAvailable || continuation.source == 'Task';
        }
        System.Assert.isTrue(
            taskContinuationAvailable,
            'The timeline must identify that the task source reached its limit'
        );
    }

    /**
     * Decisions and agreements under an application beyond the limit are not reported as hidden.
     * @since 2026-12
     */
    @IsTest
    static void recordsUnderOmittedApplicationAreNotReportedAsHidden() {
        enableAccessRequestJourney();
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
        Boolean applicationContinuationAvailable = false;
        for (AAREG_AdminJourneyController.SourceContinuation continuation : journey.continuations) {
            applicationContinuationAvailable =
                applicationContinuationAvailable || continuation.source == 'Application__c';
        }
        System.Assert.isTrue(
            applicationContinuationAvailable,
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

    @IsTest
    static void accessRequestJourneyIsUnavailableWhileTheFlagIsOff() {
        setAccessRequestJourneyFlag(false, null);
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        String message;

        System.runAs(admin) {
            System.Test.startTest();
            try {
                AAREG_AdminJourneyController.getAccessRequestJourney(application.Access_Request__c);
            } catch (AuraHandledException error) {
                message = error.getMessage();
            }
            System.Test.stopTest();
        }

        System.Assert.areEqual(
            System.Label.AAREG_AdminJourney_AccessRequestDisabled,
            message,
            'The Access Request timeline must stay closed while its flag is off'
        );
    }

    @IsTest
    static void moreAccessRequestEventsAreUnavailableWhenTheFlagIsMissing() {
        CustomMetadataDAO.customMetadataRecordsMap.put(FeatureToggleBase.METADATA_QUERY, new List<Feature_Flag__mdt>());
        AAREG_AdminJourneyGate.resetFeatureToggle();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        String message;

        System.runAs(admin) {
            System.Test.startTest();
            try {
                AAREG_AdminJourneyController.getMoreAccessRequestJourneyEvents(
                    application.Access_Request__c,
                    'Task',
                    System.now(),
                    application.Id
                );
            } catch (AuraHandledException error) {
                message = error.getMessage();
            }
            System.Test.stopTest();
        }

        System.Assert.areEqual(
            System.Label.AAREG_AdminJourney_AccessRequestDisabled,
            message,
            'A missing flag must keep later timeline pages closed'
        );
    }

    @IsTest
    static void accessRequestJourneyStaysClosedForUsersWithoutTheRequiredPermission() {
        setAccessRequestJourneyFlag(true, 'AAREG_ContactModelPilot');
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        PermissionSet viewer = [SELECT Id FROM PermissionSet WHERE Name = 'AAREG_Admin_Viewer' LIMIT 1];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as system new PermissionSetAssignment(
                AssigneeId = minimumAccessUser.Id,
                PermissionSetId = viewer.Id
            );
        }
        Application__c application = insertApplication(System.today());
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

        System.Assert.areEqual(
            System.Label.AAREG_AdminJourney_AccessRequestDisabled,
            message,
            'Users without the pilot permission must not see the Access Request timeline'
        );
    }

    /**
     * Related activity is read for the newest parents only, and the user is told when older parents are left out.
     * @since 2026-12-08
     */
    @IsTest
    static void relatedScopeIsBoundedAndTheLimitIsShown() {
        enableAccessRequestJourney();
        AAREG_AdminJourneyController.maxRelatedParents = 2;
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        List<Application__c> applications = new List<Application__c>();
        for (Integer index = 0; index < 3; index++) {
            applications.add(new Application__c(Access_Request__c = accessRequest.Id));
        }
        insert as system applications;
        List<Task> tasks = new List<Task>();
        for (Integer index = 0; index < 3; index++) {
            System.Test.setCreatedDate(applications[index].Id, System.now().addDays(index - 3));
            tasks.add(
                new Task(
                    WhatId = applications[index].Id,
                    Subject = 'Activity ' + index,
                    Status = 'Not Started',
                    Priority = 'Normal'
                )
            );
        }
        insert as system tasks;

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(accessRequest.Id);
            System.Test.stopTest();
        }

        Set<Id> shownTasks = new Set<Id>();
        for (AAREG_AdminJourneyController.Entry entry : journey.entries) {
            if (entry.source == 'Task') {
                shownTasks.add(entry.recordId);
            }
        }
        System.Assert.isFalse(
            shownTasks.contains(tasks[0].Id),
            'Activity on the oldest application is outside the bound'
        );
        System.Assert.isTrue(shownTasks.contains(tasks[1].Id), 'Activity on newer applications is shown');
        System.Assert.isTrue(shownTasks.contains(tasks[2].Id), 'Activity on the newest application is shown');
        System.Assert.isTrue(
            journey.notes.contains(
                String.format(System.Label.AAREG_AdminJourney_RelatedScopeLimited, new List<Object>{ 2 })
            ),
            'The user must be told that older related records are left out'
        );
    }

    private static Application__c insertArchivedApplicationWithOpenResubmissionJob() {
        Application__c application = insertApplication(System.today());
        update as system new Application__c(Id = application.Id, AA_ApplicationArchivedDate__c = System.now());
        insert as system new P360_Archive_Job__c(
            Idempotency_Key__c = 'journey-legacy-resubmission',
            Status__c = 'Pending',
            Archive_Event_Type__c = 'ApplicationDocument',
            Application__c = application.Id,
            Access_Request__c = application.Access_Request__c,
            Attempt_Count__c = 0,
            Correlation_Id__c = 'corr-legacy-resubmission'
        );
        return [SELECT Id, Name, Access_Request__c FROM Application__c WHERE Id = :application.Id WITH SYSTEM_MODE];
    }

    /**
     * An older archive date must not hide that the latest submission has not been archived.
     *
     * @since 2026-12-08
     */
    @IsTest
    static void openResubmissionArchiveIsNotHiddenByAnOlderArchiveDateInTheAccessRequestJourney() {
        enableAccessRequestJourney();
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertArchivedApplicationWithOpenResubmissionJob();

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getAccessRequestJourney(application.Access_Request__c);
            System.Test.stopTest();
        }

        System.Assert.isTrue(
            journey.missingSteps.contains(application.Name + ': Arkivert i P360'),
            'The latest archive job decides whether the application is archived'
        );
    }

    /**
     * The application journey follows the same archive rule as the Access Request journey.
     *
     * @since 2026-12-08
     */
    @IsTest
    static void openResubmissionArchiveIsNotHiddenByAnOlderArchiveDateInTheApplicationJourney() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertArchivedApplicationWithOpenResubmissionJob();

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getJourney(application.Id);
            System.Test.stopTest();
        }

        System.Assert.isTrue(
            journey.missingSteps.contains('Arkivert i P360'),
            'The latest archive job decides whether the application is archived'
        );
    }

    /**
     * Field history cannot be created in Apex tests, so the phase rule is verified at its own seam.
     *
     * @since 2026-12-08
     */
    @IsTest
    static void resubmittingRequestedInformationBelongsToTheSubmissionPhase() {
        System.Assert.areEqual(
            'SUBMISSION',
            AAREG_AdminJourneyController.historyPhase('Status__c', 'Additional Information Required', 'In Progress'),
            'Sending in requested information is a submission'
        );
        System.Assert.isNull(
            AAREG_AdminJourneyController.historyPhase('Status__c', 'Submitted', 'In Progress'),
            'Other status changes keep the default phase'
        );
        System.Assert.isNull(
            AAREG_AdminJourneyController.historyPhase(
                'Casehandler_Status__c',
                'Additional Information Required',
                'In Progress'
            ),
            'Only the application status marks a resubmission'
        );
    }

    /**
     * The newest archive job decides the status even when older jobs fill the displayed page.
     *
     * @since 2026-12-08
     */
    @IsTest
    static void latestArchiveJobBeyondTheDisplayedPageDecidesTheApplicationStatus() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Application__c application = insertApplication(System.today());
        update as system new Application__c(Id = application.Id, AA_ApplicationArchivedDate__c = System.now());
        List<P360_Archive_Job__c> jobs = new List<P360_Archive_Job__c>();
        for (Integer index = 0; index <= 100; index++) {
            jobs.add(
                new P360_Archive_Job__c(
                    Idempotency_Key__c = 'journey-many-jobs-' + index,
                    Status__c = index < 100 ? 'Failed' : 'Succeeded',
                    Archive_Event_Type__c = 'ApplicationDocument',
                    Application__c = application.Id,
                    Access_Request__c = application.Access_Request__c,
                    Attempt_Count__c = 1,
                    Correlation_Id__c = 'corr-many-' + index
                )
            );
        }
        insert as system jobs;

        AAREG_AdminJourneyController.Journey journey;
        System.runAs(admin) {
            System.Test.startTest();
            journey = AAREG_AdminJourneyController.getJourney(application.Id);
            System.Test.stopTest();
        }

        System.Assert.isFalse(
            journey.missingSteps.contains('Arkivert i P360'),
            'A successful latest job beyond the first page means the application is archived'
        );
    }

    @IsTest
    static void accessRequestJourneyAvailabilityFollowsTheFlag() {
        User admin = P360_TestDataFactory.grantPermissionSetToRunningUser('AAREG_Admin_Viewer');
        Boolean whenOff;
        Boolean whenOn;

        System.runAs(admin) {
            System.Test.startTest();
            setAccessRequestJourneyFlag(false, null);
            whenOff = AAREG_AdminJourneyController.isAccessRequestJourneyEnabled();
            enableAccessRequestJourney();
            whenOn = AAREG_AdminJourneyController.isAccessRequestJourneyEnabled();
            System.Test.stopTest();
        }

        System.Assert.isFalse(whenOff, 'The record page must hide the timeline while its flag is off');
        System.Assert.isTrue(whenOn, 'The record page must show the timeline once its flag is on');
    }
}
