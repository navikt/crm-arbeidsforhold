/**
 * Fail-closed switch for the customer letters built from the shared letter template: stored customer copies, their
 * download links in the portal, the `AAREG_LetterPDF` page and the new decision PDF. While the switch is off, the
 * portal offers no copies and the decision PDF is rendered by the previous `AAREG_decisionInternalPDF` page.
 *
 * The switch is org-wide, because copies are stored by asynchronous jobs that do not run as the customer. A flag with a
 * required custom permission is therefore treated as off. A missing record or an error also means off.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 */
public with sharing class AAREG_CustomerLetterCopyGate {
    /** Developer name of the Feature_Flag__mdt record. */
    public static final String FLAG_NAME = 'AAREG_Customer_Letter_Copies';

    @TestVisible
    private static FeatureToggleBase featureToggle;

    /**
     * Returns whether customer letters from the shared template are switched on for this org.
     *
     * @return True only when the flag is enabled and has no required custom permission.
     */
    public static Boolean isEnabled() {
        try {
            if (featureToggle == null) {
                featureToggle = new FeatureToggleBase();
            }
            Feature_Flag__mdt flag = featureToggle.getFeatureFlag(FLAG_NAME);
            return flag != null && flag.Is_Enabled__c == true && String.isBlank(flag.Required_Custom_Permission__c);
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
