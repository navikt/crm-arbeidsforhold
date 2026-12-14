/**
 * Supplies the P360 centre with read-only operational data and a restricted connectivity diagnostic.
 *
 * Archive jobs and code tables are read in user mode. The centre never returns credentials, archive
 * payloads or free-text error details.
 */
public with sharing class AAREG_AdminP360CenterController {
    /** Developer name of the feature flag for the P360 centre. */
    public static final String CENTER_FLAG = 'AAREG_Admin_P360_Center';

    private static final String PING_PERMISSION = 'AAREG_P360_Ping';
    private static final Integer JOB_LIMIT = 100;
    private static final Integer CHAIN_SEARCH_LIMIT = 2000;

    @TestVisible
    private static FeatureToggleBase featureToggle;

    /** Snapshot for the centre. A disabled snapshot contains no view data or action permissions. */
    public class Center {
        @AuraEnabled
        public Boolean enabled = false;
        @AuraEnabled
        public Boolean jobsAvailable = false;
        @AuraEnabled
        public Boolean codeTableAvailable = false;
        @AuraEnabled
        public Boolean canPing = false;
        /** Whether the running user can request migration from this centre. */
        @AuraEnabled
        public Boolean canStartMigration = false;
        /** Exclusive cutoff that must be confirmed before enqueueing. */
        @AuraEnabled
        public Date migrationCutoff;
        @AuraEnabled
        public Boolean chainsTruncated = false;
        @AuraEnabled
        public Integer migrationTotal = 0;
        @AuraEnabled
        public Integer migrationSucceeded = 0;
        @AuraEnabled
        public String nextSequenceKey;
        @AuraEnabled
        public List<Setting> settings = new List<Setting>();
        @AuraEnabled
        public List<StatusCount> statusCounts = new List<StatusCount>();
        @AuraEnabled
        public List<JobRow> jobs = new List<JobRow>();
        @AuraEnabled
        public List<JobRow> stoppedChains = new List<JobRow>();
        @AuraEnabled
        public List<CodeTableRow> codeTableRows = new List<CodeTableRow>();
    }

    /** One read-only setting with a user-facing explanation. */
    public class Setting {
        @AuraEnabled
        public String key;
        @AuraEnabled
        public String label;
        @AuraEnabled
        public String value;
        @AuraEnabled
        public String explanation;

        Setting(String key, String label, Object value, String explanation) {
            this.key = key;
            this.label = label;
            this.value = value == null ? 'Ikkje sett' : String.valueOf(value);
            this.explanation = explanation;
        }
    }

    /** Visible archive job counts for one status. */
    public class StatusCount {
        @AuraEnabled
        public String status;
        @AuraEnabled
        public Integer migration;
        @AuraEnabled
        public Integer live;
    }

    /** A job's operational state, without free-text error or request data. */
    public class JobRow {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public String status;
        @AuraEnabled
        public String eventType;
        @AuraEnabled
        public String lastErrorCode;
    }

    /** Read-only mapping from the packaged P360 code table. */
    public class CodeTableRow {
        @AuraEnabled
        public String key;
        @AuraEnabled
        public String tableName;
        @AuraEnabled
        public String salesforceKey;
        @AuraEnabled
        public String code;
        @AuraEnabled
        public String label;
    }

    /** Technical outcome of a Ping without the endpoint, credentials or response contents. */
    public class PingResult {
        @AuraEnabled
        public Boolean successful;
        @AuraEnabled
        public String outcome;
        @AuraEnabled
        public Integer statusCode;
    }

    /**
     * Returns fresh operational state when the feature flag is on. Unreadable sections are marked unavailable.
     *
     * @return Centre snapshot for the running user.
     */
    @AuraEnabled
    public static Center getCenter() {
        Center center = new Center();
        center.enabled = isEnabled();
        if (!center.enabled || !P360_Archive_Job__c.SObjectType.getDescribe().isAccessible()) {
            return center;
        }
        center.canPing = FeatureManagement.checkPermission(PING_PERMISSION);
        center.canStartMigration = P360_MigrationEnqueueBatch.hasAdminPermission();
        if (center.canStartMigration) {
            P360_Integration_Setting__c config = P360_Integration_Setting__c.getOrgDefaults();
            if (config?.Migration_Completed__c != true) {
                center.migrationCutoff = config?.Migration_Cutoff__c;
            }
        }
        center.settings = getSettings();
        try {
            loadArchiveState(center);
        } catch (QueryException inaccessible) {
            center.jobs.clear();
            center.stoppedChains.clear();
            center.statusCounts.clear();
            center.migrationTotal = 0;
            center.migrationSucceeded = 0;
            center.nextSequenceKey = null;
            center.chainsTruncated = false;
        }
        loadCodeTables(center);
        return center;
    }

    /**
     * Reads the newest visible jobs, optionally restricted to an active status.
     *
     * @param status An active archive job status or null for all statuses.
     * @return Up to 100 rows, or an empty list when the centre is off.
     * @throws AuraHandledException When the status is invalid or job data is unreadable.
     */
    @AuraEnabled
    public static List<JobRow> getArchiveJobs(String status) {
        if (!isEnabled()) {
            return new List<JobRow>();
        }
        if (status != null && !activeStatuses().contains(status)) {
            throw new AuraHandledException('Ukjend arkivstatus.');
        }
        try {
            return queryJobs(status);
        } catch (QueryException inaccessible) {
            throw new AuraHandledException('Kunne ikkje lese P360-arkivjobbar.');
        }
    }

    /**
     * Tests the real Named Credential using the existing empty P360 Ping request. Publishes only the
     * technical outcome to the shared log.
     *
     * @return Safe diagnostic outcome.
     * @throws AuraHandledException When the centre is off, permission is missing, or the diagnostic cannot run.
     */
    @AuraEnabled
    public static PingResult ping() {
        if (!isEnabled() || !FeatureManagement.checkPermission(PING_PERMISSION)) {
            throw new AuraHandledException('Du har ikkje tilgang til å teste P360-tilkoplinga.');
        }
        try {
            P360_ConnectivityCheck.Result response = new P360_ConnectivityCheck().ping();
            PingResult result = new PingResult();
            result.successful = response.successful == true;
            result.statusCode = response.statusCode;
            result.outcome = response.outcome;

            LoggerUtility logger = new LoggerUtility('P360');
            logger.logMessage(
                result.successful ? LoggerUtility.LogLevel.INFO : LoggerUtility.LogLevel.ERROR,
                null,
                'AAREG_AdminP360CenterController',
                'P360 Ping: ' + result.outcome + (result.statusCode == null ? '' : ' (HTTP ' + result.statusCode + ')'),
                null,
                null,
                CRM_ApplicationDomain.Domain.AAREG
            );
            logger.publish();
            return result;
        } catch (Exception error) {
            throw new AuraHandledException('Kunne ikkje fullføre eller logge P360-tilkoplingstesten.');
        }
    }

    /**
     * Queues the migration for the explicitly confirmed configured cutoff. Does not change processing switches.
     *
     * @param confirmedCutoff The cutoff displayed and confirmed by the operator.
     * @return Id of the queued batch.
     * @throws AuraHandledException When the request is refused or the batch could not be queued and audited.
     */
    @AuraEnabled
    public static Id startMigration(Date confirmedCutoff) {
        try {
            return P360_MigrationEnqueueBatch.runFromAdmin(confirmedCutoff);
        } catch (P360_MigrationEnqueueBatch.MigrationStartException refused) {
            throw migrationError(refused.getMessage());
        } catch (Exception error) {
            throw migrationError(
                'Kunne ikkje leggje P360-migreringa i kø. Kontroller Apex Jobs før du prøver på nytt.'
            );
        }
    }

    private static AuraHandledException migrationError(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }

    /**
     * Returns whether the centre is enabled for the caller, including any permission required by the flag.
     *
     * @return True only when the configured gate is open.
     */
    public static Boolean isEnabled() {
        try {
            if (featureToggle == null) {
                featureToggle = new FeatureToggleBase();
            }
            Feature_Flag__mdt flag = featureToggle.getFeatureFlag(CENTER_FLAG);
            return flag != null &&
                flag.Is_Enabled__c == true &&
                (String.isBlank(flag.Required_Custom_Permission__c) ||
                FeatureManagement.checkPermission(flag.Required_Custom_Permission__c));
        } catch (FeatureToggleException error) {
            return false;
        }
    }

    @TestVisible
    private static void resetFeatureToggle() {
        featureToggle = null;
    }

    private static List<Setting> getSettings() {
        P360_Integration_Setting__c config = P360_Integration_Setting__c.getOrgDefaults();
        List<String> backoffMinutes = new List<String>();
        for (Integer minutes : P360_ArchiveJobWorker.getBackoffMinutes()) {
            backoffMinutes.add(String.valueOf(minutes));
        }
        return new List<Setting>{
            new Setting(
                'archiveProcessing',
                'P360-arkivering',
                P360_ArchiveProcessingGate.isEnabled(),
                'Styrer om arkivjobbar blir handsama.'
            ),
            new Setting(
                'mockTransport',
                'Mock-transport',
                config?.Use_Mock_Transport__c == true,
                'Simulerer vanleg arkivering. Tilkoplingstesten bruker alltid den verkelege tilkoplinga.'
            ),
            new Setting(
                'migrationCompleted',
                'Migrering fullført',
                config?.Migration_Completed__c == true,
                'Ordinære arkivjobbar ventar til migreringa er markert som fullført.'
            ),
            new Setting(
                'migrationCutoff',
                'Migreringsgrense',
                formatDate(config?.Migration_Cutoff__c),
                'Berre innsendingar og hendingar før denne datoen blir migrerte.'
            ),
            new Setting(
                'batchSize',
                'Batchstorleik',
                P360_ArchiveJobScheduler.DEFAULT_BATCH_SIZE,
                'Kor mange arkivjobbar som kan takast per planlagd køyring.'
            ),
            new Setting(
                'maxAttempts',
                'Maks forsøk',
                P360_ArchiveJobWorker.MAX_ATTEMPTS,
                'Etter siste forsøk må jobben vurderast manuelt.'
            ),
            new Setting(
                'backoffMinutes',
                'Ventetid mellom forsøk (minutt)',
                String.join(backoffMinutes, ', '),
                'Ventetid før neste forsøk når feilen kan prøvast på nytt.'
            ),
            new Setting(
                'namedCredential',
                'Named Credential sett',
                String.isNotBlank(config?.Named_Credential_Name__c),
                'Viser berre om eit alias er sett, ikkje kva alias det er eller om det fungerer.'
            )
        };
    }

    private static String formatDate(Date dateValue) {
        return dateValue == null
            ? null
            : Datetime.newInstanceGmt(dateValue, Time.newInstance(0, 0, 0, 0)).formatGmt('yyyy-MM-dd');
    }

    private static List<String> activeStatuses() {
        List<String> statuses = new List<String>();
        for (Schema.PicklistEntry entry : P360_Archive_Job__c.Status__c.getDescribe().getPicklistValues()) {
            if (entry.isActive()) {
                statuses.add(entry.getValue());
            }
        }
        return statuses;
    }

    private static void loadArchiveState(Center center) {
        Map<String, StatusCount> countsByStatus = new Map<String, StatusCount>();
        for (String status : activeStatuses()) {
            StatusCount count = new StatusCount();
            count.status = status;
            count.migration = 0;
            count.live = 0;
            countsByStatus.put(status, count);
            center.statusCounts.add(count);
        }
        Set<String> statuses = countsByStatus.keySet();
        for (AggregateResult row : [
            SELECT Status__c, Is_Migration__c, COUNT(Id) jobCount
            FROM P360_Archive_Job__c
            WHERE Status__c IN :statuses
            WITH USER_MODE
            GROUP BY Status__c, Is_Migration__c
        ]) {
            StatusCount count = countsByStatus.get((String) row.get('Status__c'));
            Integer jobCount = (Integer) row.get('jobCount');
            if ((Boolean) row.get('Is_Migration__c') == true) {
                count.migration = jobCount;
                center.migrationTotal += jobCount;
                if (count.status == 'Succeeded') {
                    center.migrationSucceeded = jobCount;
                }
            } else {
                count.live = jobCount;
            }
        }
        center.jobs = queryJobs(null);
        loadMigrationChains(center);
        center.jobsAvailable = true;
    }

    private static List<JobRow> queryJobs(String status) {
        String query = 'SELECT Id, Name, Status__c, Archive_Event_Type__c, Last_Error_Code__c FROM P360_Archive_Job__c';
        if (status != null) {
            query += ' WHERE Status__c = :status';
        }
        List<JobRow> rows = new List<JobRow>();
        for (
            SObject job : Database.queryWithBinds(
                query + ' ORDER BY CreatedDate DESC, Id DESC LIMIT :jobLimit',
                new Map<String, Object>{ 'status' => status, 'jobLimit' => JOB_LIMIT },
                AccessLevel.USER_MODE
            )
        ) {
            rows.add(toJobRow((P360_Archive_Job__c) job));
        }
        return rows;
    }

    private static void loadMigrationChains(Center center) {
        Integer queryLimit = CHAIN_SEARCH_LIMIT + 1;
        List<P360_Archive_Job__c> unfinished = [
            SELECT Id, Name, Status__c, Archive_Event_Type__c, Last_Error_Code__c, Access_Request__c, Sequence_Key__c
            FROM P360_Archive_Job__c
            WHERE Is_Migration__c = TRUE AND Status__c != 'Succeeded'
            WITH USER_MODE
            ORDER BY Sequence_Key__c ASC, Queued_Date__c ASC, Id ASC
            LIMIT :queryLimit
        ];
        center.chainsTruncated = unfinished.size() > CHAIN_SEARCH_LIMIT;
        Set<Id> seenChains = new Set<Id>();
        Boolean foundNext = false;
        for (Integer index = 0; index < Math.min(unfinished.size(), CHAIN_SEARCH_LIMIT); index++) {
            P360_Archive_Job__c job = unfinished[index];
            if (!seenChains.add(job.Access_Request__c ?? job.Id)) {
                continue;
            }
            if (job.Status__c == 'Manual Review') {
                center.stoppedChains.add(toJobRow(job));
            } else if (!foundNext) {
                center.nextSequenceKey = job.Sequence_Key__c;
                foundNext = true;
            }
        }
    }

    private static JobRow toJobRow(P360_Archive_Job__c job) {
        JobRow row = new JobRow();
        row.id = job.Id;
        row.name = job.Name;
        row.status = job.Status__c;
        row.eventType = job.Archive_Event_Type__c;
        row.lastErrorCode = job.Last_Error_Code__c;
        return row;
    }

    private static void loadCodeTables(Center center) {
        try {
            for (P360_Code_Table_Value__mdt record : [
                SELECT DeveloperName, Table_Name__c, Salesforce_Key__c, P360_Code__c, Display_Label__c
                FROM P360_Code_Table_Value__mdt
                WHERE Active__c = TRUE
                WITH USER_MODE
                ORDER BY Table_Name__c, Sort_Order__c, DeveloperName
            ]) {
                CodeTableRow row = new CodeTableRow();
                row.key = record.DeveloperName;
                row.tableName = record.Table_Name__c;
                row.salesforceKey = record.Salesforce_Key__c;
                row.code = record.P360_Code__c;
                row.label = record.Display_Label__c;
                center.codeTableRows.add(row);
            }
            center.codeTableAvailable = true;
        } catch (QueryException inaccessible) {
            center.codeTableRows.clear();
        }
    }
}
