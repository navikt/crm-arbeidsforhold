/**
 * Tests that ending an agreement revision stores the outcome atomically, applies termination choices and rejects
 * stale, invalid or unauthorised requests.
 *
 * @author Kenneth Sørensen
 * @since 2026-12-04
 * @group Agreement
 */
@IsTest
private class AAREG_AgreementRevisionServiceTest {
    private static final String REASON = 'Vilkåra er gjennomgått og stadfesta.';

    @TestSetup
    static void setup() {
        Account account = AAREG_TestDataFactory.getAccount();
        insert as system account;
    }

    /**
     * A continued outcome returns the agreement to Active and stores the outcome.
     *
     * @since 2026-12-04
     */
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

    /**
     * A changed outcome returns the agreement to Active and stores the outcome.
     *
     * @since 2026-12-04
     */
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

    /**
     * A terminated outcome deactivates the agreement, confirms cancellation and removes all access.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void terminatedOutcomeDeactivatesAgreementAndAccess() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);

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
        System.Assert.areEqual('Deactivated', stored.Status__c, 'A terminated agreement is deactivated');
        System.Assert.isFalse(stored.isRevision__c, 'The agreement is no longer under revision');
        System.Assert.areEqual(AAREG_AgreementRevisionService.OUTCOME_TERMINATED, stored.LastRevisionOutcome__c);
        System.Assert.isTrue(stored.AA_ConfirmedAgreementCancellation__c, 'The cancellation is confirmed');
        System.Assert.areEqual(System.today(), stored.AA_ConfirmedAgreementCancellationDate__c);
        System.Assert.isFalse(stored.APIAccess__c, 'API access is revoked');
        System.Assert.isFalse(stored.OnlineAccess__c, 'Online access is revoked');
        System.Assert.isFalse(stored.ExtractionAccess__c, 'Extraction access is revoked');
    }

    /**
     * A terminated outcome with keep access deactivates the agreement but keeps all access.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void terminatedOutcomeCanKeepAccess() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);
        AAREG_AgreementRevisionService.EndRevisionRequest keepAccess = request(
            agreement.Id,
            AAREG_AgreementRevisionService.OUTCOME_TERMINATED,
            REASON
        );
        keepAccess.keepAccess = true;

        System.Test.startTest();
        System.runAs(caseworker) {
            AAREG_AgreementRevisionService.endRevision(
                new List<AAREG_AgreementRevisionService.EndRevisionRequest>{ keepAccess }
            );
        }
        System.Test.stopTest();

        Agreement__c stored = reload(agreement.Id);
        System.Assert.areEqual('Deactivated', stored.Status__c, 'A terminated agreement is deactivated');
        System.Assert.isTrue(stored.isNoDeactivationAccess__c, 'The agreement records that access was kept');
        System.Assert.isTrue(stored.APIAccess__c, 'API access is kept');
        System.Assert.isTrue(stored.ExtractionAccess__c, 'Extraction access is kept');
        System.Assert.isTrue(stored.OnlineAccess__c, 'Online access is kept');
    }

    /**
     * Terminating without keeping access clears a keep-access marker from an earlier deactivation.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void terminatingWithoutKeepingAccessClearsAnEarlierKeepAccessMarker() {
        User caseworker = createCaseworker();
        Agreement__c agreement = underRevision([SELECT Id FROM Account LIMIT 1].Id, caseworker.Id);
        agreement.isNoDeactivationAccess__c = true;
        insert as system agreement;

        System.Test.startTest();
        System.runAs(caseworker) {
            AAREG_AgreementRevisionService.endRevision(
                new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                    request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_TERMINATED, REASON)
                }
            );
        }
        System.Test.stopTest();

        Agreement__c stored = reload(agreement.Id);
        System.Assert.isFalse(stored.isNoDeactivationAccess__c, 'The stored choice reflects the current termination');
        System.Assert.isFalse(stored.OnlineAccess__c, 'Online access is removed');
    }

    /**
     * A screen opened before the agreement last changed cannot end the revision.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void staleScreenCannotEndARevisionThatChangedAfterItWasOpened() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);
        AAREG_AgreementRevisionService.EndRevisionRequest stale = request(
            agreement.Id,
            AAREG_AgreementRevisionService.OUTCOME_CONTINUED,
            REASON
        );
        stale.expectedLastModified = stale.expectedLastModified.addSeconds(-5);

        String message;
        System.Test.startTest();
        System.runAs(caseworker) {
            try {
                AAREG_AgreementRevisionService.endRevision(
                    new List<AAREG_AgreementRevisionService.EndRevisionRequest>{ stale }
                );
            } catch (AAREG_AgreementRevisionService.RevisionException e) {
                message = e.getMessage();
            }
        }
        System.Test.stopTest();

        Agreement__c stored = reload(agreement.Id);
        System.Assert.isNotNull(message, 'A screen opened before the last change must be reloaded');
        System.Assert.isTrue(stored.isRevision__c, 'The agreement stays under revision');
        System.Assert.isNull(stored.LastRevisionOutcome__c, 'No outcome is recorded');
    }

    /**
     * A continued outcome cannot reactivate an agreement that is no longer under review.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void continuedOutcomeCannotReactivateADeactivatedAgreement() {
        User caseworker = createCaseworker();
        Agreement__c agreement = insertAgreementUnderRevision(caseworker.Id);
        agreement.Status__c = 'Deactivated';
        update as system agreement;

        String message;
        System.Test.startTest();
        System.runAs(caseworker) {
            try {
                AAREG_AgreementRevisionService.endRevision(
                    new List<AAREG_AgreementRevisionService.EndRevisionRequest>{
                        request(agreement.Id, AAREG_AgreementRevisionService.OUTCOME_CONTINUED, REASON)
                    }
                );
            } catch (AAREG_AgreementRevisionService.RevisionException e) {
                message = e.getMessage();
            }
        }
        System.Test.stopTest();

        Agreement__c stored = reload(agreement.Id);
        System.Assert.isNotNull(message, 'Only agreements under review can end a revision');
        System.Assert.areEqual('Deactivated', stored.Status__c, 'The deactivated status is kept');
        System.Assert.isTrue(stored.isRevision__c, 'The revision flag is unchanged');
    }

    /**
     * Ending a revision without a reason is rejected.
     *
     * @since 2026-12-04
     */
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

    /**
     * Ending a revision with an unknown outcome is rejected.
     *
     * @since 2026-12-04
     */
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

    /**
     * Ending the same revision twice keeps the first outcome.
     *
     * @since 2026-12-04
     */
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

    /**
     * Two hundred revisions end in one bulk transaction.
     *
     * @since 2026-12-04
     */
    @IsTest
    static void endsManyRevisionsInOneTransaction() {
        User caseworker = createCaseworker();
        Id accountId = [SELECT Id FROM Account LIMIT 1].Id;
        List<Agreement__c> agreements = new List<Agreement__c>();
        for (Integer i = 0; i < 200; i++) {
            agreements.add(underRevision(accountId, caseworker.Id));
        }
        insert as system agreements;
        List<AAREG_AgreementRevisionService.EndRevisionRequest> requests = new List<AAREG_AgreementRevisionService.EndRevisionRequest>();
        for (Agreement__c agreement : [SELECT Id, LastModifiedDate FROM Agreement__c WITH SYSTEM_MODE]) {
            requests.add(
                request(
                    agreement.Id,
                    AAREG_AgreementRevisionService.OUTCOME_CONTINUED,
                    REASON,
                    agreement.LastModifiedDate
                )
            );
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
            [SELECT COUNT() FROM Agreement__c WHERE isRevision__c = TRUE WITH SYSTEM_MODE],
            'All revisions are ended'
        );
    }

    /**
     * A user without access to the agreement cannot end its revision.
     *
     * @since 2026-12-04
     */
    @IsTest
    static void userWithoutAccessToTheAgreementCannotEndTheRevision() {
        User minimumAccessUser;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            minimumAccessUser = Integration_TestDataFactory.createMinimumAccessUser();
        }
        Agreement__c agreement = insertAgreementUnderRevision(UserInfo.getUserId());

        Boolean denied = false;
        AAREG_AgreementRevisionService.EndRevisionRequest continued = request(
            agreement.Id,
            AAREG_AgreementRevisionService.OUTCOME_CONTINUED,
            REASON
        );
        System.Test.startTest();
        System.runAs(minimumAccessUser) {
            try {
                AAREG_AgreementRevisionService.endRevision(
                    new List<AAREG_AgreementRevisionService.EndRevisionRequest>{ continued }
                );
            } catch (AAREG_AgreementRevisionService.RevisionException e) {
                denied = true;
            }
        }
        System.Test.stopTest();

        System.Assert.isTrue(denied, 'A user without access must not end a revision');
        System.Assert.isTrue(reload(agreement.Id).isRevision__c, 'The agreement stays under revision');
    }

    /**
     * A user who can read the agreement but not edit it cannot end the revision, and nothing is stored.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void readOnlyUserCannotEndTheRevision() {
        User readOnlyUser = createUserWithPermissionSet('AAREG_Arbeidsforhold_Support_Read_Only');
        Agreement__c agreement = insertAgreementUnderRevision(readOnlyUser.Id);

        String message;
        System.Test.startTest();
        System.runAs(readOnlyUser) {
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
        System.Assert.isNotNull(message, 'A user without edit access gets a revision error');
        System.Assert.isTrue(
            message.startsWith('The revision could not be ended'),
            'The write is denied, not the read: ' + message
        );
        System.Assert.isTrue(stored.isRevision__c, 'The agreement stays under revision');
        System.Assert.areEqual('Under review', stored.Status__c, 'The status is unchanged');
        System.Assert.isTrue(stored.OnlineAccess__c, 'Access is unchanged');
    }

    private static AAREG_AgreementRevisionService.EndRevisionRequest request(
        Id agreementId,
        String outcome,
        String reason
    ) {
        return request(
            agreementId,
            outcome,
            reason,
            [SELECT LastModifiedDate FROM Agreement__c WHERE Id = :agreementId WITH SYSTEM_MODE].LastModifiedDate
        );
    }

    private static AAREG_AgreementRevisionService.EndRevisionRequest request(
        Id agreementId,
        String outcome,
        String reason,
        Datetime expectedLastModified
    ) {
        AAREG_AgreementRevisionService.EndRevisionRequest request = new AAREG_AgreementRevisionService.EndRevisionRequest();
        request.agreementId = agreementId;
        request.outcome = outcome;
        request.reason = reason;
        request.expectedLastModified = expectedLastModified;
        return request;
    }

    private static Agreement__c insertAgreementUnderRevision(Id ownerId) {
        Agreement__c agreement = underRevision([SELECT Id FROM Account LIMIT 1].Id, ownerId);
        insert as system agreement;
        return agreement;
    }

    private static Agreement__c underRevision(Id accountId, Id ownerId) {
        Agreement__c agreement = AAREG_TestDataFactory.getAgreement(accountId);
        agreement.Status__c = 'Under review';
        agreement.isRevision__c = true;
        agreement.OnlineAccess__c = true;
        agreement.RevisionStartDate__c = System.today().addDays(-7);
        agreement.OwnerId = ownerId;
        return agreement;
    }

    private static Agreement__c reload(Id agreementId) {
        return [
            SELECT
                Status__c,
                isRevision__c,
                lastRevisionDate__c,
                LastRevisionOutcome__c,
                LastRevisionReason__c,
                AA_ConfirmedAgreementCancellation__c,
                AA_ConfirmedAgreementCancellationDate__c,
                APIAccess__c,
                OnlineAccess__c,
                ExtractionAccess__c,
                isNoDeactivationAccess__c
            FROM Agreement__c
            WHERE Id = :agreementId
            WITH SYSTEM_MODE
        ];
    }

    private static User createCaseworker() {
        return createUserWithPermissionSet('AAREG_Arbeidsforhold_Saksbehandling');
    }

    private static User createUserWithPermissionSet(String permissionSetName) {
        User user;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            user = Integration_TestDataFactory.createMinimumAccessUser();
            PermissionSet permissionSet = [
                SELECT Id
                FROM PermissionSet
                WHERE Name = :permissionSetName
                WITH SYSTEM_MODE
            ];
            insert as system new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = permissionSet.Id);
        }
        return user;
    }
}
