/**
 * Claims eligible P360 archive jobs into In Progress with a lease, ready for a worker to process.
 *
 * @author Kenneth Sørensen
 * @since 2026-09 R2
 * @group P360 Archive Job
 */
public with sharing class P360_ArchiveJobClaimService {
    @TestVisible
    private static final Integer LEASE_MINUTES = 10;

    /**
     * Claims up to `batchSize` eligible jobs (new Pending jobs, or Failed jobs whose next attempt is due)
     * into In Progress with a fresh lease, and increments their attempt count.
     *
     * Until `P360_Integration_Setting__c.Migration_Completed__c` is true, only migration jobs are claimed and all
     * other jobs are held. Migration jobs are claimed in `Sequence_Key__c` order with at most one job per access
     * request, and only when every earlier migration job for that access request has succeeded. A job in Manual
     * Review therefore stops its own chain but not the others.
     *
     * @param batchSize Maximum number of jobs to claim in this call; null or non-positive values claim no jobs.
     * @return Ids of the jobs that were claimed, in claim order.
     * @since 2026-10
     */
    public static List<Id> claimNextBatch(Integer batchSize) {
        if (!P360_ArchiveProcessingGate.isEnabled()) {
            return new List<Id>();
        }
        if (batchSize == null || batchSize <= 0) {
            return new List<Id>();
        }

        DateTime now = System.now();

        List<P360_Archive_Job__c> claimable = isMigrationCompleted()
            ? [
                  SELECT Id, Attempt_Count__c
                  FROM P360_Archive_Job__c
                  WHERE Status__c = 'Pending' OR (Status__c = 'Failed' AND Next_Attempt_Date__c <= :now)
                  ORDER BY Queued_Date__c ASC
                  LIMIT :batchSize
              ]
            : nextMigrationJobs(batchSize, now);

        if (claimable.isEmpty()) {
            return new List<Id>();
        }

        List<P360_Archive_Job__c> toUpdate = new List<P360_Archive_Job__c>();
        for (P360_Archive_Job__c job : claimable) {
            Decimal currentAttempts = job.Attempt_Count__c == null ? 0 : job.Attempt_Count__c;
            toUpdate.add(
                new P360_Archive_Job__c(
                    Id = job.Id,
                    Status__c = 'In Progress',
                    Started_Date__c = now,
                    Lease_Expires_Date__c = now.addMinutes(LEASE_MINUTES),
                    Attempt_Count__c = currentAttempts + 1
                )
            );
        }
        update toUpdate;

        List<Id> claimedIds = new List<Id>();
        for (P360_Archive_Job__c job : toUpdate) {
            claimedIds.add(job.Id);
        }
        return claimedIds;
    }

    private static Boolean isMigrationCompleted() {
        return P360_Integration_Setting__c.getOrgDefaults().Migration_Completed__c == true;
    }

    // The first open job of each chain is its head; a chain whose head is waiting or in Manual Review is skipped.
    private static List<P360_Archive_Job__c> nextMigrationJobs(Integer batchSize, DateTime now) {
        Set<Id> seenChains = new Set<Id>();
        List<P360_Archive_Job__c> heads = new List<P360_Archive_Job__c>();
        for (P360_Archive_Job__c job : [
            SELECT Id, Attempt_Count__c, Access_Request__c, Status__c, Next_Attempt_Date__c
            FROM P360_Archive_Job__c
            WHERE Is_Migration__c = TRUE AND Status__c != 'Succeeded'
            ORDER BY Sequence_Key__c ASC, Queued_Date__c ASC, Id ASC
        ]) {
            Id chain = job.Access_Request__c == null ? job.Id : job.Access_Request__c;
            if (!seenChains.add(chain)) {
                continue;
            }
            Boolean due =
                job.Status__c == 'Pending' ||
                (job.Status__c == 'Failed' &&
                job.Next_Attempt_Date__c != null &&
                job.Next_Attempt_Date__c <= now);
            if (due) {
                heads.add(job);
                if (heads.size() == batchSize) {
                    break;
                }
            }
        }
        return heads;
    }
}
