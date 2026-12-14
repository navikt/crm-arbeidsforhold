/**
 * Tests the contact model panel on contact, account and application record pages.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group Contact Model
 */
@IsTest
private class AAREG_ContactModelPanelControllerTest {
    @TestSetup
    static void setUp() {
        AAREG_ContactModelTestDataFactory.setUpPrimaryAccount();
    }

    @IsTest
    static void contactAccountAndApplicationShowTheModel() {
        User submitter = AAREG_ContactModelTestDataFactory.createMinimumAccessUser('Nordmann', null);
        Account organization = AAREG_ContactModelTestDataFactory.createOrganization('Bedrift AS');
        Application__c application = AAREG_ContactModelTestDataFactory.createApplication(
            organization,
            'kari@bedrift.example'
        );
        AAREG_ContactModelService.recordSubmissions(new Map<Id, Id>{ application.Id => submitter.Id });
        Contact contact = AAREG_ContactModelService.findContactForUser(submitter.Id);

        AAREG_ContactModelTestDataFactory.assignToCurrentUser('AAREG_ContactModel_Admin');

        AAREG_ContactModelPanelController.Panel contactPanel;
        AAREG_ContactModelPanelController.Panel accountPanel;
        AAREG_ContactModelPanelController.Panel applicationPanel;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            System.Test.startTest();
            contactPanel = AAREG_ContactModelPanelController.getPanel(contact.Id);
            accountPanel = AAREG_ContactModelPanelController.getPanel(organization.Id);
            applicationPanel = AAREG_ContactModelPanelController.getPanel(application.Id);
            System.Test.stopTest();
        }

        System.Assert.isTrue(contactPanel.summary.startsWith('Domenekontakt'), contactPanel.summary);
        System.Assert.areEqual(1, section(contactPanel, 'organizations').rows.size(), 'One organization relation');
        Map<String, Object> point = section(contactPanel, 'contactPoints').rows[0];
        System.Assert.areEqual('kari@bedrift.example', point.get('email'), 'Administrator sees the address');

        System.Assert.areEqual(1, section(accountPanel, 'people').rows.size(), 'One person at the organization');
        System.Assert.areEqual(
            '1 av 1 tilgjengelege deltakingar er kopla til ein domenekontakt.',
            applicationPanel.summary,
            'Submitter is linked'
        );
    }

    /**
     * Direct application links appear separately from application roles.
     * @since 2026-12
     */
    @IsTest
    static void contactShowsOnlyDirectlyLinkedApplications() {
        User reader = createPilotCaseHandler();
        Contact contact = new Contact(LastName = 'Synthetic Contact', OwnerId = reader.Id);
        insert as system contact;
        Contact otherContact = new Contact(LastName = 'Other Contact', OwnerId = reader.Id);
        insert as system otherContact;
        Application__c linked = new Application__c(Contact__c = contact.Id, OwnerId = reader.Id);
        insert as system linked;
        insert as system new Application__c(Contact__c = otherContact.Id, OwnerId = reader.Id);

        AAREG_ContactModelPanelController.Panel panel;
        System.runAs(reader) {
            System.Test.startTest();
            panel = AAREG_ContactModelPanelController.getPanel(contact.Id);
            System.Test.stopTest();
        }

        List<Map<String, Object>> rows = section(panel, 'applications').rows;
        System.Assert.areEqual(1, rows.size(), 'Only applications linked to this contact are shown');
        System.Assert.areEqual(linked.Id, rows[0].get('id'), 'The directly linked application is shown');
    }

    /**
     * Direct inquiries are limited to the selected contact.
     * @since 2026-12
     */
    @IsTest
    static void contactShowsOnlyDirectlyLinkedInquiries() {
        User reader = createPilotCaseHandler();
        assignPermissionSet(reader, 'AAREG_Arbeidsforhold_Support');
        Contact contact = new Contact(LastName = 'Synthetic Contact', OwnerId = reader.Id);
        insert as system contact;
        Contact otherContact = new Contact(LastName = 'Other Contact', OwnerId = reader.Id);
        insert as system otherContact;
        Inquiry__c linked = new Inquiry__c(
            ContactId__c = contact.Id,
            Subject__c = 'Synthetic inquiry',
            OwnerId = reader.Id
        );
        insert as system linked;
        insert as system new Inquiry__c(
            ContactId__c = otherContact.Id,
            Subject__c = 'Other inquiry',
            OwnerId = reader.Id
        );

        AAREG_ContactModelPanelController.Panel panel;
        System.runAs(reader) {
            System.Test.startTest();
            panel = AAREG_ContactModelPanelController.getPanel(contact.Id);
            System.Test.stopTest();
        }

        List<Map<String, Object>> rows = section(panel, 'inquiries').rows;
        System.Assert.areEqual(1, rows.size(), 'Only inquiries linked to this contact are shown');
        System.Assert.areEqual(linked.Id, rows[0].get('id'), 'The directly linked inquiry is shown');
    }

    /**
     * The limited view shows shared inquiries for the selected contact, but not unshared or unrelated inquiries.
     * @since 2026-12
     */
    @IsTest
    static void directInquiriesRespectContactAndRecordSharing() {
        User reader = AAREG_ContactModelTestDataFactory.createMinimumAccessUser(
            'Saksbehandler',
            'AAREG_Arbeidsforhold_Saksbehandling'
        );
        assignPermissionSet(reader, 'AAREG_Arbeidsforhold_Support_Read_Only');
        Contact contact = new Contact(LastName = 'Synthetic Contact', OwnerId = reader.Id);
        Contact otherContact = new Contact(LastName = 'Other Contact', OwnerId = reader.Id);
        insert as system new List<Contact>{ contact, otherContact };
        Inquiry__c shared = new Inquiry__c(ContactId__c = contact.Id, Subject__c = 'Shared inquiry');
        Inquiry__c privateInquiry = new Inquiry__c(ContactId__c = contact.Id, Subject__c = 'Private inquiry');
        Inquiry__c unrelated = new Inquiry__c(
            ContactId__c = otherContact.Id,
            Subject__c = 'Unrelated inquiry',
            OwnerId = reader.Id
        );
        insert as system new List<Inquiry__c>{ shared, privateInquiry, unrelated };
        insert as system new Inquiry__Share(
            ParentId = shared.Id,
            UserOrGroupId = reader.Id,
            AccessLevel = 'Read',
            RowCause = Schema.Inquiry__Share.RowCause.Manual
        );

        System.runAs(reader) {
            System.Assert.isTrue(Schema.SObjectType.Inquiry__c.isAccessible(), 'The inquiry object is readable');
            System.Assert.isFalse(Schema.SObjectType.Inquiry__c.isCreateable(), 'Inquiry creation is not granted');
            System.Assert.isFalse(Schema.SObjectType.Inquiry__c.isUpdateable(), 'Inquiry editing is not granted');
            System.Assert.isFalse(Schema.SObjectType.Inquiry__c.isDeletable(), 'Inquiry deletion is not granted');
            System.Test.startTest();
            AAREG_ContactModelPanelController.Panel panel = AAREG_ContactModelPanelController.getDirectContactLinks(
                contact.Id
            );
            System.Test.stopTest();

            List<Map<String, Object>> inquiries = section(panel, 'inquiries').rows;
            System.Assert.areEqual(1, inquiries.size(), 'Only shared inquiries for the selected contact are shown');
            System.Assert.areEqual(shared.Id, inquiries[0].get('id'), 'The shared inquiry is shown');
        }
    }

    /**
     * Direct application links respect record sharing and missing inquiry access.
     * @since 2026-12
     */
    @IsTest
    static void directLinksRespectSharingAndObjectAccess() {
        User caseHandler = createPilotCaseHandler();
        Contact contact = new Contact(LastName = 'Synthetic Contact', OwnerId = caseHandler.Id);
        insert as system contact;
        Application__c visible = new Application__c(Contact__c = contact.Id, OwnerId = caseHandler.Id);
        insert as system visible;
        Application__c privateApplication = new Application__c(Contact__c = contact.Id);
        insert as system privateApplication;
        insert as system new Inquiry__c(ContactId__c = contact.Id, Subject__c = 'Synthetic inquiry');

        AAREG_ContactModelPanelController.Panel panel;
        System.runAs(caseHandler) {
            System.Test.startTest();
            panel = AAREG_ContactModelPanelController.getPanel(contact.Id);
            System.Test.stopTest();
        }

        List<Map<String, Object>> applications = section(panel, 'applications').rows;
        System.Assert.areEqual(1, applications.size(), 'Only shared applications are shown');
        System.Assert.areEqual(visible.Id, applications[0].get('id'), 'The owned application is shown');
        AAREG_ContactModelPanelController.Section inquiries = section(panel, 'inquiries');
        System.Assert.isTrue(inquiries.rows.isEmpty(), 'Inquiries are not shown without object access');
        System.Assert.isTrue(inquiries.emptyText.contains('ikkje tilgang'), inquiries.emptyText);
    }

    /**
     * The limited view respects record sharing and object access.
     * @since 2026-12
     */
    @IsTest
    static void limitedViewShowsOnlyReadableDirectLinks() {
        User caseHandler = AAREG_ContactModelTestDataFactory.createMinimumAccessUser(
            'Saksbehandler',
            'AAREG_Arbeidsforhold_Saksbehandling'
        );
        Contact contact = new Contact(LastName = 'Synthetic Contact', OwnerId = caseHandler.Id);
        insert as system contact;
        Application__c visible = new Application__c(Contact__c = contact.Id, OwnerId = caseHandler.Id);
        insert as system visible;
        insert as system new Application__c(Contact__c = contact.Id);
        insert as system new Inquiry__c(ContactId__c = contact.Id, Subject__c = 'Synthetic inquiry');

        System.runAs(caseHandler) {
            System.Test.startTest();
            AAREG_ContactModelPanelController.Panel panel = AAREG_ContactModelPanelController.getDirectContactLinks(
                contact.Id
            );
            System.Test.stopTest();
            System.Assert.areEqual(2, panel.sections.size(), 'Only direct links are returned');
            System.Assert.areEqual(1, section(panel, 'applications').rows.size(), 'Only shared applications are shown');
            System.Assert.areEqual(visible.Id, section(panel, 'applications').rows[0].get('id'));
            System.Assert.isTrue(section(panel, 'inquiries').rows.isEmpty(), 'No inquiry object access');
            System.Assert.isTrue(section(panel, 'inquiries').emptyText.contains('ikkje tilgang'));
        }
    }

    /**
     * The limited view rejects invalid or unreadable contacts even when a linked application is readable.
     * @since 2026-12
     */
    @IsTest
    static void limitedViewRejectsInvalidOrUnreadableContacts() {
        User caseHandler = AAREG_ContactModelTestDataFactory.createMinimumAccessUser(
            'Saksbehandler',
            'AAREG_Arbeidsforhold_Saksbehandling'
        );
        Account wrongType = new Account(Name = 'Synthetic Account', OwnerId = caseHandler.Id);
        insert as system wrongType;
        Contact deletedContact = new Contact(LastName = 'Deleted Contact', OwnerId = caseHandler.Id);
        insert as system deletedContact;
        delete as system deletedContact;
        Contact privateContact = new Contact(LastName = 'Private Contact');
        insert as system privateContact;
        Application__c visibleApplication = new Application__c(
            Contact__c = privateContact.Id,
            OwnerId = caseHandler.Id
        );
        insert as system visibleApplication;

        System.runAs(caseHandler) {
            System.Assert.isFalse(FeatureManagement.checkPermission('AAREG_ContactModelPilot'));
            System.Assert.isFalse(FeatureManagement.checkPermission('AAREG_ContactModelMigrate'));
            System.Assert.areEqual(
                1,
                [SELECT COUNT() FROM Application__c WHERE Id = :visibleApplication.Id WITH USER_MODE],
                'The linked application is readable'
            );
            System.Assert.areEqual(
                0,
                [SELECT COUNT() FROM Contact WHERE Id = :privateContact.Id WITH USER_MODE],
                'The contact is not readable'
            );
            System.Test.startTest();
            for (Id contactId : new List<Id>{ null, wrongType.Id, deletedContact.Id, privateContact.Id }) {
                try {
                    AAREG_ContactModelPanelController.getDirectContactLinks(contactId);
                    System.Assert.fail('Invalid or unreadable contacts must be rejected');
                } catch (AuraHandledException expected) {
                    System.Assert.isNotNull(expected);
                }
            }
            System.Test.stopTest();
        }
    }

    /**
     * The full panel rejects callers without pilot or migration permission.
     * @since 2026-12
     */
    @IsTest
    static void fullPanelRejectsCaseHandlerWithoutContactModelPermission() {
        User caseHandler = AAREG_ContactModelTestDataFactory.createMinimumAccessUser(
            'Saksbehandler',
            'AAREG_Arbeidsforhold_Saksbehandling'
        );
        Contact contact = new Contact(LastName = 'Synthetic Contact', OwnerId = caseHandler.Id);
        Account account = new Account(Name = 'Synthetic Account', OwnerId = caseHandler.Id);
        Application__c application = new Application__c(OwnerId = caseHandler.Id);
        insert as system contact;
        insert as system account;
        insert as system application;

        System.runAs(caseHandler) {
            System.Assert.isFalse(FeatureManagement.checkPermission('AAREG_ContactModelPilot'));
            System.Assert.isFalse(FeatureManagement.checkPermission('AAREG_ContactModelMigrate'));
            System.Test.startTest();
            for (Id recordId : new List<Id>{ contact.Id, account.Id, application.Id }) {
                try {
                    AAREG_ContactModelPanelController.getPanel(recordId);
                    System.Assert.fail('The full panel must reject a caller without contact model permission');
                } catch (AuraHandledException expected) {
                    System.Assert.isNotNull(expected);
                }
            }
            System.Test.stopTest();
        }
    }

    @IsTest
    static void unsupportedOrMissingRecordGivesSummaryOnly() {
        AAREG_ContactModelTestDataFactory.assignToCurrentUser('AAREG_ContactModel_Admin');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            System.Assert.areEqual('Ingen post.', AAREG_ContactModelPanelController.getPanel(null).summary, 'Null');
            AAREG_ContactModelPanelController.Panel panel = AAREG_ContactModelPanelController.getPanel(
                UserInfo.getUserId()
            );
            System.Assert.isTrue(panel.sections.isEmpty(), 'No sections for users');
        }
    }

    @IsTest
    static void caseHandlerWithoutContactPointAccessSeesNoAddresses() {
        User caseHandler = createPilotCaseHandler();
        Contact contact = new Contact(LastName = 'Nordmann');
        insert contact;

        AAREG_ContactModelPanelController.Panel panel;
        System.runAs(caseHandler) {
            panel = AAREG_ContactModelPanelController.getPanel(contact.Id);
        }

        AAREG_ContactModelPanelController.Section points = section(panel, 'contactPoints');
        System.Assert.isTrue(points.rows.isEmpty(), 'No contact points without object access');
        System.Assert.isTrue(points.emptyText.contains('ikkje tilgang'), points.emptyText);
    }

    private static User createPilotCaseHandler() {
        User caseHandler = AAREG_ContactModelTestDataFactory.createMinimumAccessUser(
            'Saksbehandler',
            'AAREG_Arbeidsforhold_Saksbehandling'
        );
        assignPermissionSet(caseHandler, 'AAREG_ContactModel_Pilot');
        return caseHandler;
    }

    private static void assignPermissionSet(User user, String permissionSetName) {
        PermissionSet permissionSet = [SELECT Id FROM PermissionSet WHERE Name = :permissionSetName LIMIT 1];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as system new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = permissionSet.Id);
        }
    }

    private static AAREG_ContactModelPanelController.Section section(
        AAREG_ContactModelPanelController.Panel panel,
        String key
    ) {
        for (AAREG_ContactModelPanelController.Section candidate : panel.sections) {
            if (candidate.key == key) {
                return candidate;
            }
        }
        System.Assert.fail('Missing section ' + key + ' in ' + JSON.serialize(panel));
        return null;
    }
}
