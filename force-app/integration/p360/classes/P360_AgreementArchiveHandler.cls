/**
 * Queues P360 archive jobs for new and ended agreements.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Archive Job
 */
public with sharing class P360_AgreementArchiveHandler {
    private static final String DEACTIVATED = 'Deactivated';

    /**
     * Queues one agreement document archive job per new agreement linked to an access request.
     *
     * @param agreements Newly inserted agreements.
     * @since 2026-11
     */
    public static void afterInsert(List<Agreement__c> agreements) {
        P360_ArchiveJobService.requestAgreementArchiveOnCreate(agreements);
    }

    /**
     * Queues one termination archive job per agreement whose status changed to Deactivated.
     *
     * @param agreements Updated agreements.
     * @param previousAgreements Agreements before the update, by id.
     * @since 2026-12
     */
    public static void afterUpdate(List<Agreement__c> agreements, Map<Id, Agreement__c> previousAgreements) {
        List<Agreement__c> ended = new List<Agreement__c>();
        for (Agreement__c agreement : agreements) {
            Agreement__c previous = previousAgreements.get(agreement.Id);
            if (agreement.Status__c == DEACTIVATED && previous?.Status__c != DEACTIVATED) {
                ended.add(agreement);
            }
        }
        P360_ArchiveJobService.requestAgreementTerminationArchive(ended);
    }
}
