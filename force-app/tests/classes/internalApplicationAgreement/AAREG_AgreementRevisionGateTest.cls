/**
 * Tests that the structured revision outcome stays off unless its feature flag, and any pilot permission, allow it.
 *
 * @author Kenneth Sørensen
 * @since 2026-12-05
 * @group Agreement
 */
@IsTest
private class AAREG_AgreementRevisionGateTest {
    private static final String PILOT_PERMISSION = 'AAREG_ContactModelPilot';
    private static final String PILOT_PERMISSION_SET = 'AAREG_ContactModel_Pilot';

    private static void setFlag(Boolean enabled, String requiredPermission) {
        CustomMetadataDAO.customMetadataRecordsMap.put(
            FeatureToggleBase.METADATA_QUERY,
            new List<Feature_Flag__mdt>{
                new Feature_Flag__mdt(
                    MasterLabel = AAREG_AgreementRevisionGate.STRUCTURED_OUTCOME,
                    DeveloperName = AAREG_AgreementRevisionGate.STRUCTURED_OUTCOME,
                    Is_Enabled__c = enabled,
                    Required_Custom_Permission__c = requiredPermission
                )
            }
        );
        AAREG_AgreementRevisionGate.featureToggle = null;
    }

    private static Boolean evaluate() {
        return AAREG_AgreementRevisionGate.isStructuredOutcomeEnabled(new List<Id>{ null })[0];
    }

    private static User createMinimumAccessUser() {
        return P360_TestDataFactory.createMinimumAccessUser();
    }

    /**
     * A missing flag record keeps the legacy revision ending.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void revisionKeepsTheLegacyEndingWhenTheFlagIsMissing() {
        CustomMetadataDAO.customMetadataRecordsMap.put(FeatureToggleBase.METADATA_QUERY, new List<Feature_Flag__mdt>());
        User caseworker = createMinimumAccessUser();

        Boolean enabled;
        System.Test.startTest();
        System.runAs(caseworker) {
            enabled = evaluate();
        }
        System.Test.stopTest();

        System.Assert.isFalse(enabled, 'A missing flag keeps the legacy revision ending');
    }

    /**
     * A disabled flag keeps the legacy revision ending.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void revisionKeepsTheLegacyEndingWhenTheFlagIsOff() {
        setFlag(false, null);

        System.Test.startTest();
        Boolean enabled = evaluate();
        System.Test.stopTest();

        System.Assert.isFalse(enabled, 'A disabled flag keeps the legacy revision ending');
    }

    /**
     * An enabled flag without a pilot permission applies to every user.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void revisionRequiresAnOutcomeWhenTheFlagIsOn() {
        setFlag(true, null);
        User caseworker = createMinimumAccessUser();

        Boolean enabled;
        System.Test.startTest();
        System.runAs(caseworker) {
            enabled = evaluate();
        }
        System.Test.stopTest();

        System.Assert.isTrue(enabled, 'An enabled flag without a pilot permission applies to everyone');
    }

    /**
     * A user without the required pilot permission keeps the legacy ending.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void pilotPermissionLimitsTheStructuredOutcomeToPilotUsers() {
        setFlag(true, PILOT_PERMISSION);
        User caseworker = createMinimumAccessUser();

        Boolean enabled;
        System.Test.startTest();
        System.runAs(caseworker) {
            enabled = evaluate();
        }
        System.Test.stopTest();

        System.Assert.isFalse(enabled, 'Users without the pilot permission keep the legacy ending');
    }

    /**
     * A user holding the required pilot permission gets the structured outcome.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void pilotUserGetsTheStructuredOutcome() {
        setFlag(true, PILOT_PERMISSION);
        User pilotUser = AAREG_ContactModelTestDataFactory.createMinimumAccessUser('Pilot', PILOT_PERMISSION_SET);

        Boolean enabled;
        System.Test.startTest();
        System.runAs(pilotUser) {
            enabled = evaluate();
        }
        System.Test.stopTest();

        System.Assert.isTrue(enabled, 'Users with the pilot permission get the structured outcome');
    }

    /**
     * Bulk flow interviews get one answer each.
     *
     * @since 2026-12-05
     */
    @IsTest
    static void everyFlowInterviewGetsAnAnswer() {
        setFlag(true, null);

        System.Test.startTest();
        List<Boolean> results = AAREG_AgreementRevisionGate.isStructuredOutcomeEnabled(new List<Id>{ null, null });
        System.Test.stopTest();

        System.Assert.areEqual(new List<Boolean>{ true, true }, results, 'Bulk flow interviews get one result each');
    }
}
