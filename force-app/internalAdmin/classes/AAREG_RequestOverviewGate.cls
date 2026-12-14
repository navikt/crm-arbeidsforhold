/**
 * Fail-closed switch for the Access Request record page overview (header, summary cards and tabs).
 *
 * The overview requires the case-handler capability, an enabled flag and any additional permission configured in
 * that flag. A missing flag or an error means off. Existing record page components are not affected.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 * @see AAREG_RequestOverviewController
 */
public with sharing class AAREG_RequestOverviewGate {
    /** Developer name of the flag that turns on the Access Request record page overview. */
    public static final String ACCESS_REQUEST_OVERVIEW = 'AAREG_Admin_Access_Request_Overview';
    private static final String OVERVIEW_PERMISSION = 'AAREG_Access_Request_Overview';

    /** Allows tests to discard the metadata cache between fixtures. */
    @TestVisible
    private static FeatureToggleBase featureToggle;

    /**
     * Returns whether the Access Request overview is on for the running user.
     *
     * @return True only when both the overview permission and the enabled flag allow access.
     */
    public static Boolean isEnabled() {
        try {
            if (!FeatureManagement.checkPermission(OVERVIEW_PERMISSION)) {
                return false;
            }
            if (featureToggle == null) {
                featureToggle = new FeatureToggleBase();
            }
            Feature_Flag__mdt flag = featureToggle.getFeatureFlag(ACCESS_REQUEST_OVERVIEW);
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
