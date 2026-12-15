/**
 * Tests that shielded persons stay outside the contact model (ADR-0008, K9).
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group Contact Model
 */
@IsTest
private class AAREG_ContactModelShieldingTest {
    @TestSetup
    static void setUp() {
        AAREG_ContactModelTestDataFactory.setUpPrimaryAccount();
        AAREG_ContactModelTestDataFactory.createOrganization('Bedrift AS');
        AAREG_ContactModelTestDataFactory.createPortalUser('Open', '01010111111');
        AAREG_ContactModelTestDataFactory.createPortalUser('Shielded', '01010122222');
    }

    private static User portalUser(String lastName) {
        return [SELECT Id FROM User WHERE LastName = :lastName AND ContactId != NULL LIMIT 1];
    }

    private static Account organization() {
        return [SELECT Id FROM Account WHERE Name = 'Bedrift AS' LIMIT 1];
    }

    private static User createContactModelReader() {
        User reader = AAREG_ContactModelTestDataFactory.createMinimumAccessUser(
            'Reader',
            'AAREG_Arbeidsforhold_Saksbehandling'
        );
        List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
        for (PermissionSet permissionSet : [
            SELECT Id
            FROM PermissionSet
            WHERE Name IN ('AAREG_ContactModel_Admin', 'AAREG_Arbeidsforhold_Support')
        ]) {
            assignments.add(new PermissionSetAssignment(AssigneeId = reader.Id, PermissionSetId = permissionSet.Id));
        }
        System.Assert.areEqual(2, assignments.size(), 'Both permission sets must exist');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as system assignments;
        }
        return reader;
    }

    @IsTest
    static void confidentialAddressAndNavEmployeesAreShielded() {
        User open = portalUser('Open');
        User shielded = portalUser('Shielded');
        AAREG_ContactModelTestDataFactory.shieldPerson(shielded);

        System.Test.startTest();
        Set<Id> result = AAREG_ContactModelShielding.shieldedUserIds(new Set<Id>{ open.Id, shielded.Id });
        Id openAccountId = [SELECT Contact.AccountId FROM User WHERE Id = :open.Id WITH SYSTEM_MODE].Contact.AccountId;
        Person__c employee = new Person__c(
            Name = '20088100000',
            INT_IsNavEmployee__c = true,
            INT_IsDeceased__c = false
        );
        insert as system employee;
        update as system new Account(Id = openAccountId, CRM_Person__c = employee.Id);
        Boolean employeeShielded = AAREG_ContactModelShielding.isShieldedUser(open.Id);
        System.Test.stopTest();

        System.Assert.areEqual(new Set<Id>{ shielded.Id }, result, 'Only the confidential person');
        System.Assert.isTrue(employeeShielded, 'Nav employees are shielded');
        System.Assert.isFalse(AAREG_ContactModelShielding.isShieldedUser(null), 'No user');
        System.Assert.isTrue(AAREG_ContactModelShielding.shieldedUserIds(null).isEmpty(), 'Null input');
    }

    @IsTest
    static void shieldedSubmitterGetsNoDomainContactOrProfile() {
        User open = portalUser('Open');
        User shielded = portalUser('Shielded');
        AAREG_ContactModelTestDataFactory.shieldPerson(shielded);
        Application__c openApplication = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            open,
            organization(),
            'open@bedrift.example'
        );
        Application__c shieldedApplication = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            shielded,
            organization(),
            'shielded@bedrift.example'
        );

        System.Test.startTest();
        AAREG_ContactModelService.recordSubmissions(
            new Map<Id, Id>{ openApplication.Id => open.Id, shieldedApplication.Id => shielded.Id }
        );
        System.Test.stopTest();

        System.Assert.isNotNull(AAREG_ContactModelService.findContactForUser(open.Id), 'Open submitter recorded');
        System.Assert.isNull(AAREG_ContactModelService.findContactForUser(shielded.Id), 'Shielded submitter skipped');
        System.Assert.areEqual(
            0,
            [
                SELECT COUNT()
                FROM AAREG_Contact_Point__c
                WHERE Email__c = 'shielded@bedrift.example'
                WITH SYSTEM_MODE
            ],
            'No contact point for the shielded submitter'
        );
        try {
            AAREG_ContactModelService.ensureContactForUser(shielded.Id);
            System.Assert.fail('Expected ContactModelException');
        } catch (AAREG_ContactModelService.ContactModelException error) {
            System.Assert.isTrue(error.getMessage().contains('Shielded'), error.getMessage());
        }
    }

    @IsTest
    static void panelMasksPersonsShieldedAfterTheirDataWasCreated() {
        User reader = createContactModelReader();
        User shielded = portalUser('Shielded');
        Account organization = organization();
        Application__c application = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            shielded,
            organization,
            'shielded@bedrift.example'
        );
        AAREG_ContactModelService.recordSubmissions(new Map<Id, Id>{ application.Id => shielded.Id });
        Contact contact = AAREG_ContactModelService.findContactForUser(shielded.Id);
        update as system new Account(Id = organization.Id, OwnerId = reader.Id);
        update as system new Contact(Id = contact.Id, OwnerId = reader.Id);
        update as system new Application__c(Id = application.Id, OwnerId = reader.Id);
        List<AAREG_Contact_Point__c> points = [
            SELECT Id
            FROM AAREG_Contact_Point__c
            WHERE Contact__c = :contact.Id
            WITH SYSTEM_MODE
        ];
        for (AAREG_Contact_Point__c point : points) {
            point.OwnerId = reader.Id;
        }
        update as system points;
        List<RelatedContact__c> participations = [
            SELECT Id
            FROM RelatedContact__c
            WHERE Application__c = :application.Id
            WITH SYSTEM_MODE
        ];
        for (RelatedContact__c participation : participations) {
            participation.OwnerId = reader.Id;
        }
        update as system participations;
        AAREG_ContactModelTestDataFactory.shieldPerson(shielded);

        AAREG_ContactModelPanelController.Panel contactPanel;
        AAREG_ContactModelPanelController.Panel accountPanel;
        AAREG_ContactModelPanelController.Panel applicationPanel;
        System.runAs(reader) {
            System.Assert.isFalse(Schema.SObjectType.Person__c.fields.INT_Confidential__c.isAccessible());
            System.Test.startTest();
            contactPanel = AAREG_ContactModelPanelController.getPanel(contact.Id);
            accountPanel = AAREG_ContactModelPanelController.getPanel(organization.Id);
            applicationPanel = AAREG_ContactModelPanelController.getPanel(application.Id);
            System.Test.stopTest();
        }

        System.Assert.isFalse(contactPanel.summary.contains('Skjerma'), contactPanel.summary);
        System.Assert.areEqual(5, contactPanel.sections.size(), 'The normal contact sections remain available');
        for (AAREG_ContactModelPanelController.Section section : contactPanel.sections) {
            System.Assert.isTrue(section.rows.isEmpty(), 'No contact-model data is returned for a shielded contact');
        }
        System.Assert.areEqual('0 tilgjengelege personar er kopla til organisasjonen.', accountPanel.summary);
        System.Assert.areEqual(
            '0 av 0 tilgjengelege deltakingar er kopla til ein domenekontakt.',
            applicationPanel.summary
        );
        String accountJson = JSON.serialize(accountPanel);
        String applicationJson = JSON.serialize(applicationPanel);
        System.Assert.isFalse(accountJson.contains('shielded@bedrift.example'), accountJson);
        System.Assert.isFalse(accountJson.contains('Shielded'), 'Name masked: ' + accountJson);
        System.Assert.isFalse(accountJson.contains('Skjerma person'), accountJson);
        System.Assert.isFalse(accountJson.contains(String.valueOf(contact.Id)), accountJson);
        System.Assert.isFalse(applicationJson.contains('Shielded'), 'Name masked: ' + applicationJson);
        System.Assert.isFalse(applicationJson.contains('Skjerma person'), applicationJson);
        System.Assert.isFalse(applicationJson.contains(String.valueOf(contact.Id)), applicationJson);
    }

    /**
     * Direct application and inquiry links disappear when a domain contact becomes shielded.
     * @since 2026-12
     */
    @IsTest
    static void directLinksDisappearWhenPersonBecomesShielded() {
        User reader = createContactModelReader();
        User submitter = portalUser('Shielded');
        Application__c application = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            submitter,
            organization(),
            'shielded@bedrift.example'
        );
        AAREG_ContactModelService.recordSubmissions(new Map<Id, Id>{ application.Id => submitter.Id });
        Contact contact = AAREG_ContactModelService.findContactForUser(submitter.Id);
        update as system new Contact(Id = contact.Id, OwnerId = reader.Id);
        update as system new Application__c(Id = application.Id, Contact__c = contact.Id, OwnerId = reader.Id);
        Inquiry__c inquiry = new Inquiry__c(
            ContactId__c = contact.Id,
            Subject__c = 'Synthetic inquiry',
            OwnerId = reader.Id
        );
        insert as system inquiry;

        System.Test.startTest();
        System.runAs(reader) {
            String visiblePanel = JSON.serialize(AAREG_ContactModelPanelController.getPanel(contact.Id));
            System.Assert.isTrue(
                visiblePanel.contains(String.valueOf(application.Id)),
                'The direct application is visible first'
            );
            System.Assert.isTrue(
                visiblePanel.contains(String.valueOf(inquiry.Id)),
                'The direct inquiry is visible first'
            );
        }
        AAREG_ContactModelTestDataFactory.shieldPerson(submitter);
        System.runAs(reader) {
            AAREG_ContactModelPanelController.Panel shieldedPanel = AAREG_ContactModelPanelController.getPanel(
                contact.Id
            );
            AAREG_ContactModelPanelController.Panel limitedPanel = AAREG_ContactModelPanelController.getDirectContactLinks(
                contact.Id
            );
            for (AAREG_ContactModelPanelController.Section section : shieldedPanel.sections) {
                System.Assert.isTrue(section.rows.isEmpty(), 'No links remain in the shielded panel');
            }
            System.Assert.areEqual(2, limitedPanel.sections.size(), 'The limited view retains its ordinary sections');
            for (AAREG_ContactModelPanelController.Section section : limitedPanel.sections) {
                System.Assert.isTrue(section.rows.isEmpty(), 'No direct links remain in the limited view');
            }
        }
        System.Test.stopTest();
    }

    /**
     * A non-pilot reader cannot distinguish a shielded contact from one without direct links.
     * @since 2026-12
     */
    @IsTest
    static void limitedViewDoesNotRevealShielding() {
        User reader = AAREG_ContactModelTestDataFactory.createMinimumAccessUser(
            'LimitedReader',
            'AAREG_Arbeidsforhold_Saksbehandling'
        );
        PermissionSet support = [SELECT Id FROM PermissionSet WHERE Name = 'AAREG_Arbeidsforhold_Support' LIMIT 1];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as system new PermissionSetAssignment(AssigneeId = reader.Id, PermissionSetId = support.Id);
        }
        User open = portalUser('Open');
        User shielded = portalUser('Shielded');
        Application__c openApplication = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            open,
            organization(),
            'open@bedrift.example'
        );
        Application__c shieldedApplication = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            shielded,
            organization(),
            'shielded@bedrift.example'
        );
        AAREG_ContactModelService.recordSubmissions(
            new Map<Id, Id>{ openApplication.Id => open.Id, shieldedApplication.Id => shielded.Id }
        );
        Contact openContact = AAREG_ContactModelService.findContactForUser(open.Id);
        Contact shieldedContact = AAREG_ContactModelService.findContactForUser(shielded.Id);
        update as system new List<Contact>{
            new Contact(Id = openContact.Id, OwnerId = reader.Id),
            new Contact(Id = shieldedContact.Id, OwnerId = reader.Id)
        };
        update as system new Application__c(
            Id = shieldedApplication.Id,
            Contact__c = shieldedContact.Id,
            OwnerId = reader.Id
        );
        Inquiry__c inquiry = new Inquiry__c(
            ContactId__c = shieldedContact.Id,
            Subject__c = 'Synthetic inquiry',
            OwnerId = reader.Id
        );
        insert as system inquiry;

        String noLinks;
        System.runAs(reader) {
            System.Assert.isFalse(FeatureManagement.checkPermission('AAREG_ContactModelPilot'));
            System.Assert.isFalse(FeatureManagement.checkPermission('AAREG_ContactModelMigrate'));
            System.Assert.isFalse(Schema.SObjectType.Person__c.fields.INT_Confidential__c.isAccessible());
            noLinks = JSON.serialize(AAREG_ContactModelPanelController.getDirectContactLinks(openContact.Id));
            String visible = JSON.serialize(
                AAREG_ContactModelPanelController.getDirectContactLinks(shieldedContact.Id)
            );
            System.Assert.isTrue(visible.contains(String.valueOf(shieldedApplication.Id)));
            System.Assert.isTrue(visible.contains(String.valueOf(inquiry.Id)));
        }

        AAREG_ContactModelTestDataFactory.shieldPerson(shielded);
        System.runAs(reader) {
            System.Test.startTest();
            String limited = JSON.serialize(
                AAREG_ContactModelPanelController.getDirectContactLinks(shieldedContact.Id)
            );
            System.Test.stopTest();
            System.Assert.areEqual(noLinks, limited, 'Shielding must not be disclosed to a contact reader');
        }
    }

    /**
     * A pilot reader without person-field access cannot see a contact's shielding status.
     * @since 2026-12
     */
    @IsTest
    static void pilotViewDoesNotRevealShieldingWithoutPersonAccess() {
        User reader = AAREG_ContactModelTestDataFactory.createMinimumAccessUser(
            'PilotReader',
            'AAREG_Arbeidsforhold_Saksbehandling'
        );
        PermissionSet pilot = [SELECT Id FROM PermissionSet WHERE Name = 'AAREG_ContactModel_Pilot' LIMIT 1];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as system new PermissionSetAssignment(AssigneeId = reader.Id, PermissionSetId = pilot.Id);
        }
        User shielded = portalUser('Shielded');
        Application__c application = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            shielded,
            organization(),
            'shielded@bedrift.example'
        );
        AAREG_ContactModelService.recordSubmissions(new Map<Id, Id>{ application.Id => shielded.Id });
        Contact contact = AAREG_ContactModelService.findContactForUser(shielded.Id);
        update as system new Contact(Id = contact.Id, OwnerId = reader.Id);
        AAREG_ContactModelTestDataFactory.shieldPerson(shielded);

        System.runAs(reader) {
            System.Assert.isTrue(FeatureManagement.checkPermission('AAREG_ContactModelPilot'));
            System.Assert.isFalse(Schema.SObjectType.Person__c.fields.INT_Confidential__c.isAccessible());
            System.Test.startTest();
            AAREG_ContactModelPanelController.Panel panel = AAREG_ContactModelPanelController.getPanel(contact.Id);
            System.Test.stopTest();
            System.Assert.isFalse(panel.summary.contains('Skjerma'), 'Shielding status must not be disclosed');
        }
    }

    @IsTest
    static void shieldedPortalUserHasNoProfileOrRoleFirstStart() {
        AAREG_ContactModelTestDataFactory.setFlags(
            new Map<String, Boolean>{
                AAREG_ContactModelGate.MASTER => true,
                AAREG_ContactModelGate.PROFILE => true,
                AAREG_ContactModelGate.ORG_SELECTOR => true
            },
            null
        );
        User shielded = portalUser('Shielded');
        AAREG_ContactModelTestDataFactory.shieldPerson(shielded);

        System.runAs(shielded) {
            System.Test.startTest();
            AAREG_ContactModelPortalController.Settings settings = AAREG_ContactModelPortalController.getSettings();
            System.Assert.isFalse(settings.profile, 'Profile hidden');
            System.Assert.isFalse(settings.orgSelector, 'Legacy application start');
            try {
                AAREG_ContactModelPortalController.getProfile(null);
                System.Assert.fail('Expected AuraHandledException');
            } catch (AuraHandledException error) {
                System.Assert.areEqual('Funksjonen er ikkje tilgjengeleg for deg.', error.getMessage(), 'Readable');
            }
            try {
                AAREG_ContactModelPortalController.selectApplicationOrganization('910000001');
                System.Assert.fail('Expected AuraHandledException');
            } catch (AuraHandledException error) {
                System.Assert.areEqual('Funksjonen er ikkje tilgjengeleg for deg.', error.getMessage(), 'Readable');
            }
            System.Test.stopTest();
        }
    }
}
