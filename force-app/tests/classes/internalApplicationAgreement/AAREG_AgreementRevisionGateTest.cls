@IsTest
private class AAREG_AgreementRevisionGateTest {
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

    @IsTest
    static void revisionKeepsTheLegacyEndingWhenTheFlagIsOff() {
        setFlag(false, null);

        System.Test.startTest();
        Boolean enabled = evaluate();
        System.Test.stopTest();

        System.Assert.isFalse(enabled, 'A disabled flag keeps the legacy revision ending');
    }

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

    @IsTest
    static void pilotPermissionLimitsTheStructuredOutcomeToPilotUsers() {
        setFlag(true, 'AAREG_Permission_That_Nobody_Has');

        System.Test.startTest();
        Boolean enabled = evaluate();
        System.Test.stopTest();

        System.Assert.isFalse(enabled, 'Users without the pilot permission keep the legacy ending');
    }

    @IsTest
    static void everyFlowInterviewGetsAnAnswer() {
        setFlag(true, null);

        System.Test.startTest();
        List<Boolean> results = AAREG_AgreementRevisionGate.isStructuredOutcomeEnabled(new List<Id>{ null, null });
        System.Test.stopTest();

        System.Assert.areEqual(new List<Boolean>{ true, true }, results, 'Bulk flow interviews get one result each');
    }
}
