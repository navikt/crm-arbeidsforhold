/**
 * Fail-closed switch for the Access Request lifecycle timeline in Arbeidsforhold Admin.
 *
 * The timeline is on when the Feature_Flag__mdt record is enabled and the running user holds its required custom
 * permission, if one is set. A missing record or an error means off. The application journey is not affected.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 * @see AAREG_AdminJourneyController
 */
public with sharing class AAREG_AdminJourneyGate {
    /** Developer name of the flag that turns on the Access Request lifecycle timeline. */
    public static final String ACCESS_REQUEST_JOURNEY = 'AAREG_Admin_Access_Request_Journey';

    @TestVisible
    private static FeatureToggleBase featureToggle;

    /**
     * Returns whether the Access Request lifecycle timeline is on for the running user.
     *
     * @return True only when the flag is enabled and any required custom permission is held.
     */
    public static Boolean isAccessRequestJourneyEnabled() {
        try {
            if (featureToggle == null) {
                featureToggle = new FeatureToggleBase();
            }
            Feature_Flag__mdt flag = featureToggle.getFeatureFlag(ACCESS_REQUEST_JOURNEY);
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
