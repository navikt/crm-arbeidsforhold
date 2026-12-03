/**
 * Lightning entry point for the P360 case view on Access Request in Arbeidsforhold Admin.
 *
 * Runs `with sharing`; all access checks are in {@link P360_CaseViewService}. Download refusals are returned as
 * `errorMessage` instead of thrown, so the audit record written for the attempt is not rolled back.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Case View
 * @see P360_CaseViewService
 */
public with sharing class AAREG_P360CaseViewController {
    private static final String GENERIC_ERROR = 'Kunne ikkje vise P360-saka. Prøv igjen seinare.';

    /**
     * Returns the live P360 case view for an Access Request, or the stored fallback with a reason.
     *
     * @param recordId Access Request Id.
     * @return P360_CaseViewService.CaseView Case, documents, files and archive jobs.
     * @throws AuraHandledException When the user lacks access or the view cannot be built.
     */
    @AuraEnabled
    public static P360_CaseViewService.CaseView getCaseView(Id recordId) {
        try {
            return new P360_CaseViewService().getCaseView(recordId);
        } catch (P360_CaseViewService.CaseViewException error) {
            throw handled(error.getMessage());
        } catch (Exception error) {
            throw handled(GENERIC_ERROR);
        }
    }

    /**
     * Fetches one P360 file for viewing or download without storing it in Salesforce.
     *
     * @param recordId Access Request Id.
     * @param documentNumber P360 document number.
     * @param fileRecno P360 file recno.
     * @return P360_CaseViewService.FileContent File content, or `errorMessage` when refused or failed.
     * @throws AuraHandledException When an unexpected error occurs.
     */
    @AuraEnabled
    public static P360_CaseViewService.FileContent downloadFile(Id recordId, String documentNumber, String fileRecno) {
        try {
            return new P360_CaseViewService().downloadFile(recordId, documentNumber, fileRecno);
        } catch (P360_CaseViewService.CaseViewException error) {
            P360_CaseViewService.FileContent refused = new P360_CaseViewService.FileContent();
            refused.errorMessage = error.getMessage();
            return refused;
        } catch (Exception error) {
            throw handled(GENERIC_ERROR);
        }
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }
}
