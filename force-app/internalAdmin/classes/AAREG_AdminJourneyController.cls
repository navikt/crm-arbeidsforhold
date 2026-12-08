/**
 * Application journey for the Arbeidsforhold Admin app.
 *
 * Combines the application, tracked field changes, decisions, agreements, files, P360 jobs,
 * logs, email and threads into one chronological timeline. Displayed records and values are read
 * in user mode with sharing. A dedicated with-sharing counter uses aggregate system mode to count
 * only rows visible through record sharing; it returns counts rather than record data. Payloads
 * are never read.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group Arbeidsforhold Admin
 */
public with sharing class AAREG_AdminJourneyController {
    private static final Integer MAX_PER_SOURCE = 100;
    private static final Integer QUERY_LIMIT = MAX_PER_SOURCE + 1;

    /**
     * The journey for one application.
     */
    public class Journey {
        /** Access Request record anchoring a full lifecycle journey. */
        @AuraEnabled
        public Id accessRequestId;

        /** Display name of the Access Request when the journey is request-scoped. */
        @AuraEnabled
        public String accessRequestName;
        @AuraEnabled
        public Id applicationId;
        @AuraEnabled
        public String applicationName;
        @AuraEnabled
        public List<Entry> entries = new List<Entry>();
        @AuraEnabled
        public List<String> missingSteps = new List<String>();
        @AuraEnabled
        public Integer hiddenCount = 0;
        @AuraEnabled
        public List<String> notes = new List<String>();
    }

    /**
     * One event on the timeline.
     */
    public class Entry implements Comparable {
        @AuraEnabled
        public Datetime timestamp;
        @AuraEnabled
        public String source;
        @AuraEnabled
        public String title;
        @AuraEnabled
        public String detail;
        @AuraEnabled
        public Id recordId;
        @AuraEnabled
        public Boolean dateOnly = false;

        Entry(Datetime timestamp, String source, String title, String detail, Id recordId) {
            this.timestamp = timestamp;
            this.source = source;
            this.title = title;
            this.detail = detail;
            this.recordId = recordId;
        }

        /**
         * Orders entries by timestamp, oldest first.
         *
         * @param other Entry to compare with.
         * @return Negative, zero or positive as for Comparable.
         */
        public Integer compareTo(Object other) {
            Datetime otherTime = ((Entry) other).timestamp;
            if (timestamp == otherTime) {
                return 0;
            }
            return timestamp < otherTime ? -1 : 1;
        }
    }

    /**
     * Returns the chronological journey for one application.
     *
     * @param applicationId Application__c record id.
     * @return Journey with entries, missing steps, hidden count and notes.
     * @throws AuraHandledException When the application cannot be read by the current user.
     * @since 2026-11
     */
    @AuraEnabled
    public static Journey getJourney(Id applicationId) {
        Application__c application = readApplication(applicationId);
        Journey journey = new Journey();
        journey.applicationId = application.Id;
        journey.applicationName = application.Name;

        addApplicationEvents(journey, application);
        addHistory(journey, applicationId);
        Integer decisions = addDecisions(journey, applicationId);
        addAgreements(journey, applicationId);
        addFiles(journey, applicationId);
        Boolean archivedByJob = addJobs(journey, applicationId);
        addLogs(journey, applicationId);
        addEmails(journey, applicationId);
        addThreads(journey, applicationId);

        if (application.ApplicationSubmittedDate__c == null) {
            journey.missingSteps.add('Sendt inn');
        }
        if (decisions == 0 && application.DecisionDate__c == null) {
            journey.missingSteps.add('Vedtak');
        }
        if (
            !archivedByJob &&
            application.AA_ApplicationArchivedDate__c == null &&
            application.AA_DecisionArchivedDate__c == null
        ) {
            journey.missingSteps.add('Arkivert i P360');
        }
        journey.notes.add('SMS blir knytt til henvendingar, ikkje til søknader, og er derfor ikkje med her.');
        journey.entries.sort();
        return journey;
    }

    /**
     * Returns one bounded timeline covering every readable application under an Access Request.
     * Counts use aggregate system mode within a with-sharing boundary, so they do not expose rows
     * hidden by record sharing. All displayed records and field values are queried in user mode.
     * Free-text payloads and message bodies are excluded.
     *
     * @param accessRequestId Access_Request__c record id.
     * @return Chronological journey with hidden record counts and unrecorded expected steps.
     * @throws AuraHandledException When the Access Request cannot be read by the current user.
     * @since 2026-12
     */
    @AuraEnabled
    public static Journey getAccessRequestJourney(Id accessRequestId) {
        Access_Request__c accessRequest = readAccessRequest(accessRequestId);
        Journey journey = new Journey();
        journey.accessRequestId = accessRequest.Id;
        journey.accessRequestName = accessRequest.Name;
        journey.entries.add(
            new Entry(
                accessRequest.CreatedDate,
                'Access_Request__c',
                'Tilgangsførespurnad oppretta',
                null,
                accessRequest.Id
            )
        );

        List<Application__c> applications = readApplications(journey, accessRequestId);
        Set<Id> applicationIds = new Map<Id, Application__c>(applications).keySet();
        Set<Id> relatedIds = new Set<Id>{ accessRequestId };
        relatedIds.addAll(applicationIds);

        Map<Id, String> decisionStatuses = addRequestDecisions(journey, accessRequestId, applicationIds);
        Map<Id, Integer> agreementCounts = addRequestAgreements(journey, accessRequestId, applicationIds);
        Map<Id, String> latestArchiveStatus = addRequestJobs(journey, accessRequestId, applicationIds);
        relatedIds.addAll(requestRecordIds(journey, 'Application_Decision__c'));
        relatedIds.addAll(requestRecordIds(journey, 'Agreement__c'));

        for (Application__c application : applications) {
            addApplicationEvents(journey, application);
            if (application.ApplicationSubmittedDate__c == null) {
                journey.missingSteps.add(application.Name + ': Sendt inn');
            }
            if (decisionStatuses.get(application.Id) == null && application.DecisionDate__c == null) {
                journey.missingSteps.add(application.Name + ': Vedtak');
            }
            if (
                latestArchiveStatus.get(application.Id) != 'Succeeded' &&
                application.AA_ApplicationArchivedDate__c == null &&
                application.AA_DecisionArchivedDate__c == null
            ) {
                journey.missingSteps.add(application.Name + ': Arkivert i P360');
            }
            if (
                new Set<String>{ 'Innvilget', 'Delvis innvilget' }.contains(decisionStatuses.get(application.Id)) &&
                agreementCounts.get(application.Id) == null
            ) {
                journey.missingSteps.add(application.Name + ': Avtale');
            }
        }

        addRequestHistory(
            journey,
            'Access_Request__History',
            new Set<Id>{ accessRequestId },
            'Access_Request__c',
            new Set<String>{ 'P360_Case_Id__c', 'P360_Case_Number__c' },
            Schema.SObjectType.Access_Request__c.fields.getMap()
        );
        addRequestHistory(
            journey,
            'Application__History',
            applicationIds,
            'Application__c',
            new Set<String>{
                'Status__c',
                'Casehandler_Status__c',
                'CasehandlerOwner__c',
                'ApplicationDeadlineForReply__c'
            },
            Schema.SObjectType.Application__c.fields.getMap()
        );
        addRequestFiles(journey, relatedIds);
        addRequestHistory(
            journey,
            'Application_Decision__History',
            requestRecordIds(journey, 'Application_Decision__c'),
            'Application_Decision__c',
            new Set<String>{ 'Process_status__c' },
            Schema.SObjectType.Application_Decision__c.fields.getMap()
        );
        addRequestHistory(
            journey,
            'Agreement__History',
            requestRecordIds(journey, 'Agreement__c'),
            'Agreement__c',
            new Set<String>{
                'Status__c',
                'isRevision__c',
                'lastRevisionDate__c',
                'AA_ConfirmedAgreementCancellation__c'
            },
            Schema.SObjectType.Agreement__c.fields.getMap()
        );
        addRequestTasks(journey, relatedIds);
        addRequestEmails(journey, relatedIds);
        addRequestThreads(journey, relatedIds);
        addRequestLogs(journey, relatedIds);

        journey.notes.add('SMS blir knytt til henvendingar, ikkje til søknader, og er derfor ikkje med her.');
        journey.notes.add('Val av vedlegg for innsending er ikkje lagra som historikk i Salesforce.');
        journey.entries.sort();
        return journey;
    }

    private static Access_Request__c readAccessRequest(Id accessRequestId) {
        List<Access_Request__c> requests;
        try {
            requests = [
                SELECT Id, Name, CreatedDate
                FROM Access_Request__c
                WHERE Id = :accessRequestId
                WITH USER_MODE
                LIMIT 1
            ];
        } catch (QueryException error) {
            throw handled('Du har ikkje lesetilgang til tilgangsførespurnader.');
        }
        if (requests.isEmpty()) {
            throw handled('Fann ikkje tilgangsførespurnaden, eller han er ikkje delt med deg.');
        }
        return requests[0];
    }

    private static List<Application__c> readApplications(Journey journey, Id accessRequestId) {
        String scope = 'Access_Request__c = :accessRequestId';
        Map<String, Object> binds = new Map<String, Object>{ 'accessRequestId' => accessRequestId };
        if (!Schema.SObjectType.Application__c.isAccessible()) {
            addHiddenRecords(journey, 'Application__c', scope, binds, 0);
            journey.notes.add('Søknader er skjulte fordi du manglar lesetilgang.');
            return new List<Application__c>();
        }
        List<Application__c> applications;
        try {
            applications = [
                SELECT
                    Id,
                    Name,
                    CreatedDate,
                    Status__c,
                    ApplicationSubmittedDate__c,
                    DecisionDate__c,
                    AA_ApplicationArchivedDate__c,
                    AA_DecisionArchivedDate__c
                FROM Application__c
                WHERE Access_Request__c = :accessRequestId
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Application__c', scope, binds, 0);
            journey.notes.add('Søknader kunne ikkje lesast.');
            return new List<Application__c>();
        }
        limitVisibleRecords(journey, 'Application__c', scope, binds, applications, 'Søknader');
        return applications;
    }

    private static Map<Id, String> addRequestDecisions(Journey journey, Id accessRequestId, Set<Id> applicationIds) {
        Map<Id, String> latestStatus = new Map<Id, String>();
        String scope = 'Application__c IN :applicationIds';
        Map<String, Object> binds = new Map<String, Object>{ 'applicationIds' => applicationIds };
        if (!Schema.SObjectType.Application_Decision__c.isAccessible()) {
            addHiddenRecords(journey, 'Application_Decision__c', scope, binds, 0);
            journey.notes.add('Vedtak er skjulte fordi du manglar lesetilgang.');
            return latestStatus;
        }
        List<Application_Decision__c> decisions;
        try {
            decisions = [
                SELECT Id, Name, CreatedDate, Application__c, Process_status__c, Status__c
                FROM Application_Decision__c
                WHERE Application__c IN :applicationIds
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Application_Decision__c', scope, binds, 0);
            journey.notes.add('Vedtak kunne ikkje lesast.');
            return latestStatus;
        }
        limitVisibleRecords(
            journey,
            'Application_Decision__c',
            'Application__c IN :applicationIds',
            new Map<String, Object>{ 'applicationIds' => applicationIds },
            decisions,
            'Vedtak'
        );
        for (Application_Decision__c decision : decisions) {
            latestStatus.put(decision.Application__c, decision.Status__c);
            journey.entries.add(
                new Entry(
                    decision.CreatedDate,
                    'Application_Decision__c',
                    'Vedtak ' + decision.Name,
                    'Prosess-status: ' + decision.Process_status__c,
                    decision.Id
                )
            );
        }
        return latestStatus;
    }

    private static Map<Id, Integer> addRequestAgreements(Journey journey, Id accessRequestId, Set<Id> applicationIds) {
        Map<Id, Integer> counts = new Map<Id, Integer>();
        String scope = 'Access_Request__c = :accessRequestId OR Application__c IN :applicationIds';
        Map<String, Object> binds = new Map<String, Object>{
            'accessRequestId' => accessRequestId,
            'applicationIds' => applicationIds
        };
        if (!Schema.SObjectType.Agreement__c.isAccessible()) {
            addHiddenRecords(journey, 'Agreement__c', scope, binds, 0);
            journey.notes.add('Avtalar er skjulte fordi du manglar lesetilgang.');
            return counts;
        }
        List<Agreement__c> agreements;
        try {
            agreements = [
                SELECT Id, Name, CreatedDate, Status__c, Application__c
                FROM Agreement__c
                WHERE Access_Request__c = :accessRequestId OR Application__c IN :applicationIds
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Agreement__c', scope, binds, 0);
            journey.notes.add('Avtalar kunne ikkje lesast.');
            return counts;
        }
        limitVisibleRecords(
            journey,
            'Agreement__c',
            'Access_Request__c = :accessRequestId OR Application__c IN :applicationIds',
            new Map<String, Object>{ 'accessRequestId' => accessRequestId, 'applicationIds' => applicationIds },
            agreements,
            'Avtalar'
        );
        for (Agreement__c agreement : agreements) {
            if (agreement.Application__c != null) {
                Integer count = counts.containsKey(agreement.Application__c) ? counts.get(agreement.Application__c) : 0;
                counts.put(agreement.Application__c, count + 1);
            }
            journey.entries.add(
                new Entry(
                    agreement.CreatedDate,
                    'Agreement__c',
                    'Avtale ' + agreement.Name,
                    'Status: ' + agreement.Status__c,
                    agreement.Id
                )
            );
        }
        return counts;
    }

    private static Map<Id, String> addRequestJobs(Journey journey, Id accessRequestId, Set<Id> applicationIds) {
        Map<Id, String> latestStatus = new Map<Id, String>();
        String scope = 'Access_Request__c = :accessRequestId OR Application__c IN :applicationIds';
        Map<String, Object> binds = new Map<String, Object>{
            'accessRequestId' => accessRequestId,
            'applicationIds' => applicationIds
        };
        if (!Schema.SObjectType.P360_Archive_Job__c.isAccessible()) {
            addHiddenRecords(journey, 'P360_Archive_Job__c', scope, binds, 0);
            journey.notes.add('P360-jobbar er skjulte fordi du manglar lesetilgang.');
            return latestStatus;
        }
        List<P360_Archive_Job__c> jobs;
        try {
            jobs = [
                SELECT
                    Id,
                    Name,
                    CreatedDate,
                    Status__c,
                    Archive_Event_Type__c,
                    Attempt_Count__c,
                    Last_Error_Code__c,
                    Application__c
                FROM P360_Archive_Job__c
                WHERE Access_Request__c = :accessRequestId OR Application__c IN :applicationIds
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'P360_Archive_Job__c', scope, binds, 0);
            journey.notes.add('P360-jobbar kunne ikkje lesast.');
            return latestStatus;
        }
        limitVisibleRecords(
            journey,
            'P360_Archive_Job__c',
            'Access_Request__c = :accessRequestId OR Application__c IN :applicationIds',
            new Map<String, Object>{ 'accessRequestId' => accessRequestId, 'applicationIds' => applicationIds },
            jobs,
            'P360-jobbar'
        );
        for (P360_Archive_Job__c job : jobs) {
            if (job.Application__c != null && job.Archive_Event_Type__c == 'ApplicationDocument') {
                latestStatus.put(job.Application__c, job.Status__c);
            }
            String detail =
                'Status: ' +
                job.Status__c +
                ', forsøk: ' +
                (job.Attempt_Count__c == null ? 0 : job.Attempt_Count__c.intValue());
            if (String.isNotBlank(job.Last_Error_Code__c)) {
                detail += ', siste feil: ' + job.Last_Error_Code__c;
            }
            journey.entries.add(
                new Entry(
                    job.CreatedDate,
                    'P360_Archive_Job__c',
                    'P360-jobb ' + job.Archive_Event_Type__c,
                    detail,
                    job.Id
                )
            );
        }
        return latestStatus;
    }

    private static void addRequestFiles(Journey journey, Set<Id> relatedIds) {
        String scope = 'LinkedEntityId IN :relatedIds';
        Map<String, Object> binds = new Map<String, Object>{ 'relatedIds' => relatedIds };
        if (!Schema.SObjectType.ContentDocumentLink.isAccessible()) {
            addHiddenRecords(journey, 'ContentDocumentLink', scope, binds, 0);
            journey.notes.add('Vedlegg er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<ContentDocumentLink> links;
        try {
            links = [
                SELECT Id, ContentDocumentId, ContentDocument.CreatedDate
                FROM ContentDocumentLink
                WHERE LinkedEntityId IN :relatedIds
                WITH USER_MODE
                ORDER BY ContentDocument.CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'ContentDocumentLink', scope, binds, 0);
            journey.notes.add('Vedlegg kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, 'ContentDocumentLink', scope, binds, links, 'Vedlegg');
        for (ContentDocumentLink link : links) {
            journey.entries.add(
                new Entry(
                    link.ContentDocument.CreatedDate,
                    'ContentDocument',
                    'Vedlegg lagt til',
                    null,
                    link.ContentDocumentId
                )
            );
        }
    }

    private static void addRequestTasks(Journey journey, Set<Id> relatedIds) {
        String scope = 'WhatId IN :relatedIds';
        Map<String, Object> binds = new Map<String, Object>{ 'relatedIds' => relatedIds };
        if (!Schema.SObjectType.Task.isAccessible()) {
            addHiddenRecords(journey, 'Task', scope, binds, 0);
            journey.notes.add('Oppgåver er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<Task> tasks;
        try {
            tasks = [
                SELECT Id, CreatedDate, Status, TaskSubtype
                FROM Task
                WHERE WhatId IN :relatedIds
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Task', scope, binds, 0);
            journey.notes.add('Oppgåver kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, 'Task', scope, binds, tasks, 'Oppgåver');
        for (Task task : tasks) {
            journey.entries.add(
                new Entry(
                    task.CreatedDate,
                    'Task',
                    'Oppgåve oppretta',
                    'Status: ' + task.Status + ', type: ' + task.TaskSubtype,
                    task.Id
                )
            );
        }
    }

    private static void addRequestEmails(Journey journey, Set<Id> relatedIds) {
        String scope = 'RelatedToId IN :relatedIds';
        Map<String, Object> binds = new Map<String, Object>{ 'relatedIds' => relatedIds };
        if (!Schema.SObjectType.EmailMessage.isAccessible()) {
            addHiddenRecords(journey, 'EmailMessage', scope, binds, 0);
            journey.notes.add('E-postar er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<EmailMessage> emails;
        try {
            emails = [
                SELECT Id, CreatedDate, MessageDate, Incoming
                FROM EmailMessage
                WHERE RelatedToId IN :relatedIds
                WITH USER_MODE
                ORDER BY MessageDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'EmailMessage', scope, binds, 0);
            journey.notes.add('E-postar kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, 'EmailMessage', scope, binds, emails, 'E-postar');
        for (EmailMessage email : emails) {
            journey.entries.add(
                new Entry(
                    email.MessageDate == null ? email.CreatedDate : email.MessageDate,
                    'EmailMessage',
                    email.Incoming ? 'E-post motteken' : 'E-post send',
                    null,
                    email.Id
                )
            );
        }
    }

    private static void addRequestThreads(Journey journey, Set<Id> relatedIds) {
        String scope = 'CRM_Related_Object__c IN :relatedIds';
        Map<String, Object> binds = new Map<String, Object>{ 'relatedIds' => relatedIds };
        if (!Schema.SObjectType.Thread__c.isAccessible()) {
            addHiddenRecords(journey, 'Thread__c', scope, binds, 0);
            journey.notes.add('Dialogar er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<Thread__c> threads;
        try {
            threads = [
                SELECT Id, CreatedDate
                FROM Thread__c
                WHERE CRM_Related_Object__c IN :relatedIds
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Thread__c', scope, binds, 0);
            journey.notes.add('Dialogar kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, 'Thread__c', scope, binds, threads, 'Dialogar');
        for (Thread__c thread : threads) {
            journey.entries.add(new Entry(thread.CreatedDate, 'Thread__c', 'Dialog oppretta', null, thread.Id));
        }
    }

    private static void addRequestLogs(Journey journey, Set<Id> relatedIds) {
        Set<String> references = new Set<String>();
        for (Id relatedId : relatedIds) {
            references.add(String.valueOf(relatedId));
            references.add(String.valueOf(relatedId).left(15));
        }
        String scope = 'Referrence_ID__c IN :references';
        Map<String, Object> binds = new Map<String, Object>{ 'references' => references };
        if (!Schema.SObjectType.Application_Log__c.isAccessible()) {
            addHiddenRecords(journey, 'Application_Log__c', scope, binds, 0);
            journey.notes.add('Integrasjonsloggar er skjulte fordi du manglar lesetilgang.');
            return;
        }
        List<Application_Log__c> logs;
        try {
            logs = [
                SELECT Id, CreatedDate, Log_Level__c, Source_Class__c
                FROM Application_Log__c
                WHERE Referrence_ID__c IN :references
                WITH USER_MODE
                ORDER BY CreatedDate, Id
                LIMIT :QUERY_LIMIT
            ];
        } catch (QueryException error) {
            addHiddenRecords(journey, 'Application_Log__c', scope, binds, 0);
            journey.notes.add('Integrasjonsloggar kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, 'Application_Log__c', scope, binds, logs, 'Integrasjonsloggar');
        for (Application_Log__c log : logs) {
            journey.entries.add(
                new Entry(
                    log.CreatedDate,
                    'Application_Log__c',
                    log.Log_Level__c + ' frå ' + log.Source_Class__c,
                    null,
                    log.Id
                )
            );
        }
    }

    private static void addRequestHistory(
        Journey journey,
        String historyObject,
        Set<Id> parentIds,
        String source,
        Set<String> allowedFields,
        Map<String, Schema.SObjectField> fields
    ) {
        if (parentIds.isEmpty()) {
            return;
        }
        String scope = 'ParentId IN :parentIds AND Field IN :allowedFields';
        Map<String, Object> binds = new Map<String, Object>{
            'parentIds' => parentIds,
            'allowedFields' => allowedFields
        };
        List<SObject> history;
        try {
            Map<String, Object> queryBinds = binds.clone();
            queryBinds.put('queryLimit', QUERY_LIMIT);
            history = Database.queryWithBinds(
                'SELECT ParentId, Field, OldValue, NewValue, CreatedDate FROM ' +
                    historyObject +
                    ' WHERE ' +
                    scope +
                    ' ORDER BY CreatedDate LIMIT :queryLimit',
                queryBinds,
                AccessLevel.USER_MODE
            );
        } catch (QueryException error) {
            journey.notes.add('Historikk for ' + source + ' kunne ikkje lesast.');
            return;
        }
        limitVisibleRecords(journey, historyObject, scope, binds, history, 'Historikk for ' + source);
        Set<String> casehandlerChanges = new Set<String>();
        for (SObject change : history) {
            String fieldName = (String) change.get('Field');
            Schema.SObjectField field = fields.get(fieldName);
            String label = field == null ? fieldName : field.getDescribe().getLabel();
            Boolean isCasehandlerChange = fieldName == 'CasehandlerOwner__c';
            // Lookup history is stored as an id row and a name row; show one identity-free event.
            if (
                isCasehandlerChange &&
                !casehandlerChanges.add(String.valueOf(change.get('ParentId')) + change.get('CreatedDate'))
            ) {
                continue;
            }
            journey.entries.add(
                new Entry(
                    (Datetime) change.get('CreatedDate'),
                    historyObject,
                    isCasehandlerChange ? 'Saksbehandlar endra' : 'Endra ' + label,
                    isCasehandlerChange
                        ? null
                        : displayValue(change.get('OldValue')) + ' → ' + displayValue(change.get('NewValue')),
                    (Id) change.get('ParentId')
                )
            );
        }
    }

    private static void limitVisibleRecords(
        Journey journey,
        String objectName,
        String whereClause,
        Map<String, Object> binds,
        List<SObject> records,
        String label
    ) {
        if (records.size() > MAX_PER_SOURCE) {
            while (records.size() > MAX_PER_SOURCE) {
                records.remove(records.size() - 1);
            }
            journey.notes.add(label + ': viser dei første ' + MAX_PER_SOURCE + '. Fleire finst.');
            return;
        }
        addHiddenRecords(journey, objectName, whereClause, binds, records.size());
    }

    private static void addHiddenRecords(
        Journey journey,
        String objectName,
        String whereClause,
        Map<String, Object> binds,
        Integer visibleCount
    ) {
        Integer totalCount = new HiddenRecordCounter().count(objectName, whereClause, binds);
        journey.hiddenCount += Math.max(0, totalCount - visibleCount);
    }

    private static Set<Id> requestRecordIds(Journey journey, String source) {
        Set<Id> recordIds = new Set<Id>();
        for (Entry entry : journey.entries) {
            if (entry.source == source && entry.recordId != null) {
                recordIds.add(entry.recordId);
            }
        }
        return recordIds;
    }

    private static Application__c readApplication(Id applicationId) {
        List<Application__c> applications;
        try {
            applications = [
                SELECT
                    Id,
                    Name,
                    CreatedDate,
                    Status__c,
                    ApplicationSubmittedDate__c,
                    DecisionDate__c,
                    AA_ApplicationArchivedDate__c,
                    AA_DecisionArchivedDate__c
                FROM Application__c
                WHERE Id = :applicationId
                WITH USER_MODE
                LIMIT 1
            ];
        } catch (QueryException error) {
            throw handled('Du har ikkje lesetilgang til søknader. Be om permission set-et AAREG_Admin_Viewer.');
        }
        if (applications.isEmpty()) {
            throw handled('Fann ikkje søknaden, eller han er ikkje delt med deg.');
        }
        return applications[0];
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }

    private static void addApplicationEvents(Journey journey, Application__c application) {
        String source = 'Application__c';
        journey.entries.add(
            new Entry(
                application.CreatedDate,
                source,
                'Søknad oppretta',
                'Status no: ' + application.Status__c,
                application.Id
            )
        );
        addDateEvent(journey, application.ApplicationSubmittedDate__c, 'Sendt inn', application.Id);
        addDateEvent(journey, application.DecisionDate__c, 'Vedtaksdato', application.Id);
        addTimeEvent(journey, application.AA_ApplicationArchivedDate__c, 'Søknad arkivert i P360', application.Id);
        addTimeEvent(journey, application.AA_DecisionArchivedDate__c, 'Vedtak arkivert i P360', application.Id);
    }

    private static void addDateEvent(Journey journey, Date value, String title, Id recordId) {
        if (value != null) {
            // Date-only steps are placed at the end of the day so they never precede same-day events with a time.
            Entry entry = new Entry(
                Datetime.newInstance(value, Time.newInstance(23, 59, 59, 0)),
                'Application__c',
                title,
                'Dato utan klokkeslett',
                recordId
            );
            entry.dateOnly = true;
            journey.entries.add(entry);
        }
    }

    private static void addTimeEvent(Journey journey, Datetime value, String title, Id recordId) {
        if (value != null) {
            journey.entries.add(new Entry(value, 'Application__c', title, null, recordId));
        }
    }

    private static void addHistory(Journey journey, Id applicationId) {
        Set<String> allowedFields = new Set<String>{
            'Status__c',
            'Casehandler_Status__c',
            'CasehandlerOwner__c',
            'ApplicationDeadlineForReply__c'
        };
        try {
            List<Application__History> history = [
                SELECT Field, OldValue, NewValue, CreatedDate
                FROM Application__History
                WHERE ParentId = :applicationId AND Field IN :allowedFields
                WITH USER_MODE
                ORDER BY CreatedDate
                LIMIT :MAX_PER_SOURCE
            ];
            Map<String, Schema.SObjectField> fields = Schema.SObjectType.Application__c.fields.getMap();
            Set<Datetime> casehandlerChanges = new Set<Datetime>();
            for (Application__History change : history) {
                if (change.Field == 'CasehandlerOwner__c') {
                    // Lookup history is stored as an id row and a name row; show one identity-free event.
                    if (casehandlerChanges.add(change.CreatedDate)) {
                        journey.entries.add(
                            new Entry(
                                change.CreatedDate,
                                'Application__History',
                                'Saksbehandlar endra',
                                null,
                                applicationId
                            )
                        );
                    }
                    continue;
                }
                Schema.SObjectField field = fields.get(change.Field);
                String label = field == null ? change.Field : field.getDescribe().getLabel();
                journey.entries.add(
                    new Entry(
                        change.CreatedDate,
                        'Application__History',
                        'Endra ' + label,
                        displayValue(change.OldValue) + ' → ' + displayValue(change.NewValue),
                        applicationId
                    )
                );
            }
            if (history.isEmpty()) {
                journey.notes.add(
                    'Ingen sporte feltendringar enno. Feltsporing gjeld berre endringar etter at ho vart slått på.'
                );
            }
        } catch (QueryException error) {
            journey.notes.add('Feltendringar kunne ikkje lesast: ' + error.getMessage());
        }
    }

    private static String displayValue(Object value) {
        return value == null ? '(tom)' : String.valueOf(value);
    }

    private static Integer addDecisions(Journey journey, Id applicationId) {
        if (
            !countHiddenWhenUnreadable(
                journey,
                Schema.SObjectType.Application_Decision__c,
                'Application_Decision__c',
                'Application__c',
                applicationId
            )
        ) {
            return 0;
        }
        List<Application_Decision__c> decisions = [
            SELECT Id, Name, CreatedDate, Process_status__c
            FROM Application_Decision__c
            WHERE Application__c = :applicationId
            WITH USER_MODE
            ORDER BY CreatedDate
            LIMIT :MAX_PER_SOURCE
        ];
        for (Application_Decision__c decision : decisions) {
            journey.entries.add(
                new Entry(
                    decision.CreatedDate,
                    'Application_Decision__c',
                    'Vedtak ' + decision.Name,
                    'Prosess-status: ' + decision.Process_status__c,
                    decision.Id
                )
            );
        }
        return decisions.size();
    }

    private static void addAgreements(Journey journey, Id applicationId) {
        if (
            !countHiddenWhenUnreadable(
                journey,
                Schema.SObjectType.Agreement__c,
                'Agreement__c',
                'Application__c',
                applicationId
            )
        ) {
            return;
        }
        for (Agreement__c agreement : [
            SELECT Id, Name, CreatedDate, Status__c
            FROM Agreement__c
            WHERE Application__c = :applicationId
            WITH USER_MODE
            ORDER BY CreatedDate
            LIMIT :MAX_PER_SOURCE
        ]) {
            journey.entries.add(
                new Entry(
                    agreement.CreatedDate,
                    'Agreement__c',
                    'Avtale ' + agreement.Name,
                    'Status: ' + agreement.Status__c,
                    agreement.Id
                )
            );
        }
    }

    private static void addFiles(Journey journey, Id applicationId) {
        try {
            for (ContentDocumentLink link : [
                SELECT
                    ContentDocumentId,
                    ContentDocument.Title,
                    ContentDocument.FileExtension,
                    ContentDocument.CreatedDate
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :applicationId
                WITH USER_MODE
                LIMIT :MAX_PER_SOURCE
            ]) {
                journey.entries.add(
                    new Entry(
                        link.ContentDocument.CreatedDate,
                        'ContentDocument',
                        'Fil lasta opp',
                        link.ContentDocument.Title +
                        (link.ContentDocument.FileExtension == null ? '' : '.' + link.ContentDocument.FileExtension),
                        link.ContentDocumentId
                    )
                );
            }
        } catch (QueryException error) {
            journey.notes.add('Filer kunne ikkje lesast: ' + error.getMessage());
        }
    }

    private static Boolean addJobs(Journey journey, Id applicationId) {
        if (
            !countHiddenWhenUnreadable(
                journey,
                Schema.SObjectType.P360_Archive_Job__c,
                'P360_Archive_Job__c',
                'Application__c',
                applicationId
            )
        ) {
            return false;
        }
        String latestApplicationDocumentStatus;
        for (P360_Archive_Job__c job : [
            SELECT
                Id,
                Name,
                CreatedDate,
                Status__c,
                Archive_Event_Type__c,
                Attempt_Count__c,
                Correlation_Id__c,
                Last_Error_Code__c
            FROM P360_Archive_Job__c
            WHERE Application__c = :applicationId
            WITH USER_MODE
            ORDER BY CreatedDate, Id
            LIMIT :MAX_PER_SOURCE
        ]) {
            if (job.Archive_Event_Type__c == 'ApplicationDocument') {
                latestApplicationDocumentStatus = job.Status__c;
            }
            String detail =
                'Status: ' +
                job.Status__c +
                ', forsøk: ' +
                (job.Attempt_Count__c == null ? 0 : job.Attempt_Count__c.intValue()) +
                ', korrelasjons-ID: ' +
                job.Correlation_Id__c;
            if (String.isNotBlank(job.Last_Error_Code__c)) {
                detail += ', siste feil: ' + job.Last_Error_Code__c;
            }
            journey.entries.add(
                new Entry(
                    job.CreatedDate,
                    'P360_Archive_Job__c',
                    'P360-jobb ' + job.Archive_Event_Type__c,
                    detail,
                    job.Id
                )
            );
        }
        return latestApplicationDocumentStatus == 'Succeeded';
    }

    private static void addLogs(Journey journey, Id applicationId) {
        if (!Schema.SObjectType.Application_Log__c.isAccessible()) {
            journey.notes.add('Du har ikkje lesetilgang til Application_Log__c; loggar er ikkje med.');
            return;
        }
        Set<String> references = new Set<String>{
            String.valueOf(applicationId),
            String.valueOf(applicationId).left(15)
        };
        for (Application_Log__c log : [
            SELECT Id, Name, CreatedDate, Log_Level__c, Source_Class__c
            FROM Application_Log__c
            WHERE Referrence_ID__c IN :references
            WITH USER_MODE
            ORDER BY CreatedDate
            LIMIT :MAX_PER_SOURCE
        ]) {
            journey.entries.add(
                new Entry(
                    log.CreatedDate,
                    'Application_Log__c',
                    log.Log_Level__c + ' frå ' + log.Source_Class__c,
                    null,
                    log.Id
                )
            );
        }
    }

    private static void addEmails(Journey journey, Id applicationId) {
        try {
            for (EmailMessage email : [
                SELECT Id, MessageDate, Incoming
                FROM EmailMessage
                WHERE RelatedToId = :applicationId
                WITH USER_MODE
                ORDER BY MessageDate
                LIMIT :MAX_PER_SOURCE
            ]) {
                journey.entries.add(
                    new Entry(
                        email.MessageDate,
                        'EmailMessage',
                        email.Incoming ? 'E-post motteken' : 'E-post send',
                        null,
                        email.Id
                    )
                );
            }
        } catch (QueryException error) {
            journey.notes.add('E-post kunne ikkje lesast: ' + error.getMessage());
        }
    }

    private static void addThreads(Journey journey, Id applicationId) {
        try {
            for (Thread__c thread : [
                SELECT Id, CreatedDate
                FROM Thread__c
                WHERE CRM_Related_Object__c = :applicationId
                WITH USER_MODE
                ORDER BY CreatedDate
                LIMIT :MAX_PER_SOURCE
            ]) {
                journey.entries.add(new Entry(thread.CreatedDate, 'Thread__c', 'Dialog oppretta', null, thread.Id));
            }
        } catch (QueryException error) {
            journey.notes.add('Dialogar kunne ikkje lesast: ' + error.getMessage());
        }
    }

    private static Boolean countHiddenWhenUnreadable(
        Journey journey,
        Schema.DescribeSObjectResult describe,
        String objectName,
        String lookupField,
        Id applicationId
    ) {
        if (describe.isAccessible()) {
            return true;
        }
        journey.hiddenCount += new HiddenRecordCounter()
            .count(
                objectName,
                lookupField + ' = :applicationId',
                new Map<String, Object>{ 'applicationId' => applicationId }
            );
        journey.notes.add('Du har ikkje lesetilgang til ' + objectName + '.');
        return false;
    }

    private with sharing class HiddenRecordCounter {
        private Integer count(String objectName, String whereClause, Map<String, Object> binds) {
            return Database.countQueryWithBinds(
                'SELECT COUNT() FROM ' + objectName + ' WHERE ' + whereClause,
                binds,
                AccessLevel.SYSTEM_MODE
            );
        }
    }
}
