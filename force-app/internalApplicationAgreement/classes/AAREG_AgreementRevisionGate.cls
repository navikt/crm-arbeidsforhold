/**
 * Fail-closed switch for the structured end of agreement revisions.
 *
 * When the Feature_Flag__mdt record is enabled, and the running user holds its required custom permission if one
 * is set, AAREG_Agreement_revision asks for an outcome and a reason and ends the revision through
 * AAREG_AgreementRevisionService. Otherwise the flow keeps the legacy ending. Missing records and errors mean off.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Agreement
 * @see AAREG_Agreement_revision
 */
public with sharing class AAREG_AgreementRevisionGate {
    /** Developer name of the flag that turns on the structured revision outcome. */
    public static final String STRUCTURED_OUTCOME = 'AAREG_Agreement_Revision_Outcome';

    @TestVisible
    private static FeatureToggleBase featureToggle;

    /**
     * Returns whether the structured revision outcome is on for the running user.
     *
     * @param agreementIds One agreement per flow interview; only used to return one answer per interview.
     * @return One result per input, in the same order.
     */
    @InvocableMethod(
        label='Is structured revision outcome enabled'
        description='True when the agreement revision must end with an outcome and a reason.'
        category='Agreement'
    )
    public static List<Boolean> isStructuredOutcomeEnabled(List<Id> agreementIds) {
        Boolean enabled = isEnabled();
        List<Boolean> results = new List<Boolean>();
        for (Integer index = 0; index < agreementIds.size(); index++) {
            results.add(enabled);
        }
        return results;
    }

    private static Boolean isEnabled() {
        try {
            if (featureToggle == null) {
                featureToggle = new FeatureToggleBase();
            }
            Feature_Flag__mdt flag = featureToggle.getFeatureFlag(STRUCTURED_OUTCOME);
            if (flag == null || flag.Is_Enabled__c != true) {
                return false;
            }
            return String.isBlank(flag.Required_Custom_Permission__c) ||
                FeatureManagement.checkPermission(flag.Required_Custom_Permission__c);
        } catch (Exception error) {
            return false;
        }
    }
}
