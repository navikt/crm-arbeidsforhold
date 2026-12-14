/**
 * Fail-closed switch for the operative actions in Arbeidsforhold Admin.
 *
 * The actions are on when the Feature_Flag__mdt record is enabled and the running user holds its required custom
 * permission, if one is set. A missing record or an error means off. Each action also checks its own custom permission.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 * @see AAREG_AdminActionService
 */
public with sharing class AAREG_AdminOperativeActionsGate {
    /** Developer name of the flag that turns on the operative actions. */
    public static final String OPERATIVE_ACTIONS = 'AAREG_Admin_Operative_Actions';

    @TestVisible
    private static FeatureToggleBase featureToggle;

    /**
     * Returns whether the operative actions are on for the running user.
     *
     * @return True only when the flag is enabled and any required custom permission is held.
     */
    public static Boolean isEnabled() {
        try {
            if (featureToggle == null) {
                featureToggle = new FeatureToggleBase();
            }
            Feature_Flag__mdt flag = featureToggle.getFeatureFlag(OPERATIVE_ACTIONS);
            if (flag == null || flag.Is_Enabled__c != true) {
                return false;
            }
            return String.isBlank(flag.Required_Custom_Permission__c) ||
                FeatureManagement.checkPermission(flag.Required_Custom_Permission__c);
        } catch (Exception error) {
            return false;
        }
    }

    /**
     * Resets the cached feature-toggle instance between test metadata fixtures.
     */
    @TestVisible
    private static void resetFeatureToggle() {
        featureToggle = null;
    }
}
