/**
 * Queues P360 archive jobs for new agreements.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Archive Job
 */
public with sharing class P360_AgreementArchiveHandler {
    /**
     * Queues one agreement document archive job per new agreement linked to an access request.
     *
     * @param agreements Newly inserted agreements.
     * @since 2026-11
     */
    public static void afterInsert(List<Agreement__c> agreements) {
        P360_ArchiveJobService.requestAgreementArchiveOnCreate(agreements);
    }
}
