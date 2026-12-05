@IsTest
private class AAREG_AgreementRevisionServiceTest {
    private static final String REASON = 'Vilkåra er gjennomgått og stadfesta.';

    @TestSetup
    static void setup() {
        Account account = AAREG_TestDataFactory.getAccount();
        insert account;
    }

    @IsTest
    static void continuedOutcomeReactivatesAgreementAndStoresOutcome() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);

        List<AAREG_AgreementRevisionService.EndRevisionResult> results;
        System.Test.startTest();
        System.runAs(caseworker) {
            results = AAREG_AgreementRevisionService.endRevision(
                new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                    request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_CONTINUED, REASON)
                }
            );
        }
        System.Test.stopTest();

        Agreement__c stored = reload(agreement.Id);
        System.Assert.isTrue(results[0].ended, 'The revision should be ended');
        System.Assert.areEqual('Active', stored.Status__c, 'A continued agreement returns to Active');
        System.Assert.isFalse(stored.isRevision__c, 'The agreement is no longer under revision');
        System.Assert.areEqual(AAREG_AgreementRevisionService.OUTCOME_CONTINUED, stored.LastRevisionOutcome__c);
        System.Assert.areEqual(REASON, stored.LastRevisionReason__c);
        System.Assert.areEqual(System.today(), stored.lastRevisionDate__c, 'The revision end date is recorded');
    }

    @IsTest
    static void changedOutcomeReactivatesAgreementAndStoresOutcome() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);

        System.Test.startTest();
        System.runAs(caseworker) {
            AAREG_AgreementRevisionService.endRevision(
                new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                    request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_CHANGED, REASON)
                }
            );
        }
        System.Test.stopTest();

        Agreement__c stored = reload(agreement.Id);
        System.Assert.areEqual('Active', stored.Status__c, 'A changed agreement continues as Active');
        System.Assert.areEqual(AAREG_AgreementRevisionService.OUTCOME_CHANGED, stored.LastRevisionOutcome__c);
    }

    @IsTest
    static void terminatedOutcomeIsRecordedAfterTheAgreementIsDeactivated() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);
        agreement.Status__c = 'Deactivated';
        update as system agreement;

        List<AAREG_AgreementRevisionService.EndRevisionResult> results;
        System.Test.startTest();
        System.runAs(caseworker) {
            results = AAREG_AgreementRevisionService.endRevision(
                new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                    request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_TERMINATED, REASON)
                }
            );
        }
        System.Test.stopTest();

        Agreement__c stored = reload(agreement.Id);
        System.Assert.isTrue(results[0].ended, 'The revision should be ended');
        System.Assert.areEqual('Deactivated', stored.Status__c, 'A terminated agreement stays deactivated');
        System.Assert.isFalse(stored.isRevision__c, 'The agreement is no longer under revision');
        System.Assert.areEqual(AAREG_AgreementRevisionService.OUTCOME_TERMINATED, stored.LastRevisionOutcome__c);
    }

    @IsTest
    static void terminatedOutcomeIsRejectedUntilTheAgreementIsDeactivated() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);

        String message;
        System.Test.startTest();
        System.runAs(caseworker) {
            try {
                AAREG_AgreementRevisionService.endRevision(
                    new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                        request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_TERMINATED, REASON)
                    }
                );
            } catch (AAREG_AgreementRevisionService.RevisionException e) {
                message = e.getMessage();
            }
        }
        System.Test.stopTest();

        Agreement__c stored = reload(agreement.Id);
        System.Assert.isNotNull(message, 'A terminated outcome needs a completed deactivation');
        System.Assert.isTrue(stored.isRevision__c, 'The agreement stays under revision');
        System.Assert.areEqual('Under review', stored.Status__c, 'The status is unchanged');
        System.Assert.isNull(stored.LastRevisionOutcome__c, 'No outcome is recorded');
    }

    @IsTest
    static void endingWithoutReasonIsRejected() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);

        String message;
        System.Test.startTest();
        System.runAs(caseworker) {
            try {
                AAREG_AgreementRevisionService.endRevision(
                    new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                        request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_CONTINUED, '  ')
                    }
                );
            } catch (AAREG_AgreementRevisionService.RevisionException e) {
                message = e.getMessage();
            }
        }
        System.Test.stopTest();

        System.Assert.isNotNull(message, 'A revision cannot end without a reason');
        System.Assert.isTrue(reload(agreement.Id).isRevision__c, 'The agreement stays under revision');
    }

    @IsTest
    static void endingWithUnknownOutcomeIsRejected() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);

        String message;
        System.Test.startTest();
        System.runAs(caseworker) {
            try {
                AAREG_AgreementRevisionService.endRevision(
                    new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                        request(agreement.Id, 'Maybe', REASON)
                    }
                );
            } catch (AAREG_AgreementRevisionService.RevisionException e) {
                message = e.getMessage();
            }
        }
        System.Test.stopTest();

        System.Assert.isNotNull(message, 'Only the defined outcomes are accepted');
        System.Assert.isTrue(reload(agreement.Id).isRevision__c, 'The agreement stays under revision');
    }

    @IsTest
    static void endingTheSameRevisionTwiceLeavesTheFirstOutcome() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);

        List<AAREG_AgreementRevisionService.EndRevisionResult> retry;
        System.Test.startTest();
        System.runAs(caseworker) {
            AAREG_AgreementRevisionService.endRevision(
                new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                    request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_CONTINUED, REASON)
                }
            );
            retry = AAREG_AgreementRevisionService.endRevision(
                new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                    request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_TERMINATED, 'Ny grunn')
                }
            );
        }
        System.Test.stopTest();

        Agreement__c stored = reload(agreement.Id);
        System.Assert.isFalse(retry[0].ended, 'A retry must not end the revision again');
        System.Assert.areEqual(AAREG_AgreementRevisionService.OUTCOME_CONTINUED, stored.LastRevisionOutcome__c);
        System.Assert.areEqual(REASON, stored.LastRevisionReason__c);
    }

    @IsTest
    static void endsManyRevisionsInOneTransaction() {
        User caseworker = createCaseworker();
        Id accountId = [SELECT Id FROM Account LIMIT 1].Id;
        List<Agreement__c> agreements = new List<Agreement__c>();
        for (Integer i = 0; i < 200; i++) {
            agreements.add(underRevision(accountId, caseworker.Id));
        }
        insert agreements;
        List<AAREG_AgreementRevisionService.EndRevisionRequest> requests = new List<AAREG_AgreementRevisionService.EndRevisionRequest>();
        for (Agreement__c agreement : agreements) {
            requests.add(request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_CONTINUED, REASON));
        }

        List<AAREG_AgreementRevisionService.EndRevisionResult> results;
        System.Test.startTest();
        System.runAs(caseworker) {
            results = AAREG_AgreementRevisionService.endRevision(requests);
        }
        System.Test.stopTest();

        System.Assert.areEqual(200, results.size(), 'One result per request');
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM Agreement__c WHERE isRevision__c = TRUE],
            'All revisions are ended'
        );
    }

    @IsTest
    static void userWithoutAccessToTheAgreementCannotEndTheRevision() {
        User minimumAccessUser;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            minimumAccessUser = Integration_TestDataFactory.createMinimumAccessUser();
        }
        Agreement__c agreement = insertAgreementUnderRevision(UserInfo.getUserId());

        Boolean denied = false;
        System.Test.startTest();
        System.runAs(minimumAccessUser) {
            try {
                AAREG_AgreementRevisionService.endRevision(
                    new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                        request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_CONTINUED, REASON)
                    }
                );
            } catch (AAREG_AgreementRevisionService.RevisionException e) {
                denied = true;
            }
        }
        System.Test.stopTest();

        System.Assert.isTrue(denied, 'A user without access must not end a revision');
        System.Assert.isTrue(reload(agreement.Id).isRevision__c, 'The agreement stays under revision');
    }

    private static AAREG_AgreementRevisionService.EndRevisionRequest request(
        Id agreementId,
        String outcome,
        String reason
    ) {
        AAREG_AgreementRevisionService.EndRevisionRequest request = new AAREG_AgreementRevisionService.EndRevisionRequest();
        request.agreementId = agreementId;
        request.outcome = outcome;
        request.reason = reason;
        return request;
    }

    private static Agreement__c insertAgreementUnderRevision(Id ownerId) {
        Agreement__c agreement = underRevision([SELECT Id FROM Account LIMIT 1].Id, ownerId);
        insert agreement;
        return agreement;
    }

    private static Agreement__c underRevision(Id accountId, Id ownerId) {
        Agreement__c agreement = AAREG_TestDataFactory.getAgreement(accountId);
        agreement.Status__c = 'Under review';
        agreement.isRevision__c = true;
        agreement.RevisionStartDate__c = System.today().addDays(-7);
        agreement.OwnerId = ownerId;
        return agreement;
    }

    private static Agreement__c reload(Id agreementId) {
        return [
            SELECT Status__c, isRevision__c, lastRevisionDate__c, LastRevisionOutcome__c, LastRevisionReason__c
            FROM Agreement__c
            WHERE Id = :agreementId
        ];
    }

    private static User createCaseworker() {
        User caseworker;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            caseworker = Integration_TestDataFactory.createMinimumAccessUser();
            PermissionSet caseworkerSet = [
                SELECT Id
                FROM PermissionSet
                WHERE Name = 'AAREG_Arbeidsforhold_Saksbehandling'
            ];
            insert new PermissionSetAssignment(AssigneeId = caseworker.Id, PermissionSetId = caseworkerSet.Id);
        }
        return caseworker;
    }
}
