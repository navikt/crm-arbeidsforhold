/**
 * Read-only data for the Access Request record page overview: header, summary cards for the latest application,
 * decision and agreement. The record page uses native components for the related lists.
 *
 * Queries run in user mode with sharing. Only fields the running user can read are selected, so a missing field
 * permission gives an empty value instead of an error. Objects the user cannot read are reported as hidden. Each call
 * uses up to five bounded queries and does not return free text or integration payloads.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 * @see AAREG_RequestOverviewGate
 */
public with sharing class AAREG_RequestOverviewController {
    private static final Integer LEGAL_BASIS_LIMIT = 20;
    private static final List<String> LEGAL_BASIS_FIELDS = new List<String>{
        'LegalBasisState__c',
        'LegalBasisMunicipality__c',
        'LegalBasisCounty__c',
        'LegalBasisPension__c',
        'LegalBasisElectricitySupervision__c'
    };

    /** Test-only denied paths for exercising hidden-card and unreadable-field responses. */
    @TestVisible
    private static Set<String> unreadablePathsForTest = new Set<String>();

    /**
     * Returns section availability for the running user without reading record data. The check is not client-cached.
     *
     * @return Flags for the summary (enabled) and the independently authorised P360 view (canViewP360).
     */
    @AuraEnabled
    public static Map<String, Boolean> getAvailability() {
        Boolean enabled = AAREG_RequestOverviewGate.isEnabled();
        return new Map<String, Boolean>{
            'enabled' => enabled,
            'canViewP360' => enabled && FeatureManagement.checkPermission(P360_CaseViewService.CASE_VIEW_PERMISSION)
        };
    }

    /**
     * Returns the overview for one Access Request.
     *
     * @param accessRequestId Access_Request__c record id.
     * @return Header values and summary cards for the newest readable records.
     * @throws AuraHandledException When the overview is switched off or the Access Request cannot be read.
     */
    @AuraEnabled
    public static AAREG_RequestOverview getOverview(Id accessRequestId) {
        if (!AAREG_RequestOverviewGate.isEnabled()) {
            throw handled(System.Label.AAREG_RequestOverview_Disabled);
        }
        Access_Request__c accessRequest = readAccessRequest(accessRequestId);
        AAREG_RequestOverview overview = new AAREG_RequestOverview();
        overview.organizationName = (String) value(accessRequest, 'Account__r.Name');
        overview.organizationNumber = (String) value(accessRequest, 'organizationsnummer__c');
        overview.p360CaseNumber = (String) value(accessRequest, 'P360_Case_Number__c');
        addApplications(overview, accessRequest.Id);
        addDecisions(overview, accessRequest.Id);
        addAgreements(overview, accessRequest.Id);
        return overview;
    }

    private static Access_Request__c readAccessRequest(Id accessRequestId) {
        if (accessRequestId == null || accessRequestId.getSobjectType() != Access_Request__c.SObjectType) {
            throw handled(System.Label.AAREG_RequestOverview_NoAccess);
        }
        try {
            List<SObject> records = query(
                Access_Request__c.SObjectType,
                new List<String>{ 'Account__r.Name', 'organizationsnummer__c', 'P360_Case_Number__c' },
                'Id = :recordId',
                null,
                1,
                accessRequestId
            );
            if (!records.isEmpty()) {
                return (Access_Request__c) records[0];
            }
        } catch (QueryException error) {
            // Missing object access is reported as no access below.
        }
        throw handled(System.Label.AAREG_RequestOverview_NoAccess);
    }

    private static void addApplications(AAREG_RequestOverview overview, Id accessRequestId) {
        if (!isReadable(Application__c.SObjectType, 'Access_Request__c')) {
            overview.applicationHidden = true;
            return;
        }
        List<SObject> records = query(
            Application__c.SObjectType,
            new List<String>{
                'Status__c',
                'ApplicationSubmittedDate__c',
                'ApplicationDeadlineForReply__c',
                'CasehandlerOwner__r.Name'
            },
            'Access_Request__c = :recordId',
            'CreatedDate DESC, Id DESC',
            1,
            accessRequestId
        );
        if (records.isEmpty()) {
            return;
        }
        SObject latest = records[0];
        AAREG_RequestOverview.ApplicationSummary summary = new AAREG_RequestOverview.ApplicationSummary();
        summary.id = latest.Id;
        summary.status = picklistLabel(Application__c.SObjectType, 'Status__c', value(latest, 'Status__c'));
        summary.submittedDate = (Date) value(latest, 'ApplicationSubmittedDate__c');
        summary.deadline = (Date) value(latest, 'ApplicationDeadlineForReply__c');
        summary.legalBasis = readLegalBasis(latest.Id);
        overview.caseHandlerName = (String) value(latest, 'CasehandlerOwner__r.Name');
        overview.application = summary;
    }

    private static List<String> readLegalBasis(Id applicationId) {
        List<String> result = new List<String>();
        if (!isReadable(ApplicationBasisCode__c.SObjectType, 'Application__c')) {
            return result;
        }
        List<SObject> records = query(
            ApplicationBasisCode__c.SObjectType,
            LEGAL_BASIS_FIELDS,
            'Application__c = :recordId',
            'CreatedDate ASC, Id ASC',
            LEGAL_BASIS_LIMIT,
            applicationId
        );
        Set<String> seen = new Set<String>();
        for (SObject record : records) {
            for (String field : LEGAL_BASIS_FIELDS) {
                String label = picklistLabel(ApplicationBasisCode__c.SObjectType, field, value(record, field));
                if (String.isNotBlank(label) && seen.add(label)) {
                    result.add(label);
                }
            }
        }
        return result;
    }

    private static void addDecisions(AAREG_RequestOverview overview, Id accessRequestId) {
        if (!isReadable(Application_Decision__c.SObjectType, 'Application__r.Access_Request__c')) {
            overview.decisionHidden = true;
            return;
        }
        List<SObject> records = query(
            Application_Decision__c.SObjectType,
            new List<String>{ 'Status__c', 'Decision_date__c', 'Ready_For_P360_Archive__c' },
            'Application__r.Access_Request__c = :recordId',
            'CreatedDate DESC, Id DESC',
            1,
            accessRequestId
        );
        if (records.isEmpty()) {
            return;
        }
        SObject latest = records[0];
        AAREG_RequestOverview.DecisionSummary summary = new AAREG_RequestOverview.DecisionSummary();
        summary.id = latest.Id;
        summary.result = (String) value(latest, 'Status__c');
        summary.decisionDate = (Date) value(latest, 'Decision_date__c');
        summary.releasedToP360 = (Boolean) value(latest, 'Ready_For_P360_Archive__c');
        overview.decision = summary;
    }

    private static void addAgreements(AAREG_RequestOverview overview, Id accessRequestId) {
        if (!isReadable(Agreement__c.SObjectType, 'Access_Request__c')) {
            overview.agreementHidden = true;
            return;
        }
        String scope = 'Access_Request__c = :recordId';
        if (isReadable(Agreement__c.SObjectType, 'Application__r.Access_Request__c')) {
            scope = '(' + scope + ' OR (Access_Request__c = NULL AND Application__r.Access_Request__c = :recordId))';
        }
        List<SObject> records = query(
            Agreement__c.SObjectType,
            new List<String>{
                'Status__c',
                'APIAccess__c',
                'ExtractionAccess__c',
                'OnlineAccess__c',
                'isRevision__c',
                'RevisionStartDate__c',
                'lastRevisionDate__c',
                'LastRevisionOutcome__c',
                'AA_ConfirmedAgreementCancellationDate__c'
            },
            scope,
            'CreatedDate DESC, Id DESC',
            1,
            accessRequestId
        );
        if (records.isEmpty()) {
            return;
        }
        SObject latest = records[0];
        AAREG_RequestOverview.AgreementSummary summary = new AAREG_RequestOverview.AgreementSummary();
        summary.id = latest.Id;
        summary.status = picklistLabel(Agreement__c.SObjectType, 'Status__c', value(latest, 'Status__c'));
        summary.apiAccess = (Boolean) value(latest, 'APIAccess__c');
        summary.extractionAccess = (Boolean) value(latest, 'ExtractionAccess__c');
        summary.onlineAccess = (Boolean) value(latest, 'OnlineAccess__c');
        summary.inRevision = (Boolean) value(latest, 'isRevision__c');
        summary.revisionStartDate = (Date) value(latest, 'RevisionStartDate__c');
        summary.lastRevisionDate = (Date) value(latest, 'lastRevisionDate__c');
        summary.lastRevisionOutcome = picklistLabel(
            Agreement__c.SObjectType,
            'LastRevisionOutcome__c',
            value(latest, 'LastRevisionOutcome__c')
        );
        summary.terminatedDate = (Date) value(latest, 'AA_ConfirmedAgreementCancellationDate__c');
        overview.agreement = summary;
    }

    /**
     * Runs one bounded user-mode query that selects only the readable fields from the requested list.
     */
    private static List<SObject> query(
        SObjectType objectType,
        List<String> fields,
        String condition,
        String ordering,
        Integer maxRows,
        Id recordId
    ) {
        List<String> selected = new List<String>{ 'Id' };
        for (String field : fields) {
            if (isReadable(objectType, field)) {
                selected.add(field);
            }
        }
        String soql =
            'SELECT ' +
            String.join(selected, ', ') +
            ' FROM ' +
            objectType.getDescribe().getName() +
            ' WHERE ' +
            condition +
            (ordering == null ? '' : ' ORDER BY ' + ordering) +
            ' LIMIT ' +
            maxRows;
        return Database.queryWithBinds(soql, new Map<String, Object>{ 'recordId' => recordId }, AccessLevel.USER_MODE);
    }

    private static String picklistLabel(SObjectType objectType, String fieldName, Object rawValue) {
        if (rawValue == null) {
            return null;
        }
        String apiValue = (String) rawValue;
        SObjectField field = objectType.getDescribe().fields.getMap().get(fieldName);
        for (Schema.PicklistEntry entry : field.getDescribe().getPicklistValues()) {
            if (entry.getValue() == apiValue) {
                return entry.getLabel();
            }
        }
        return apiValue;
    }

    private static Boolean isReadable(SObjectType objectType, String path) {
        String accessPath = objectType.getDescribe().getName() + '.' + path;
        if (System.Test.isRunningTest() && unreadablePathsForTest.contains(accessPath)) {
            return false;
        }
        if (!objectType.getDescribe().isAccessible()) {
            return false;
        }
        List<String> parts = path.split('\\.');
        SObjectType currentType = objectType;
        for (Integer index = 0; index < parts.size(); index++) {
            Boolean isLast = index == parts.size() - 1;
            String fieldName = isLast ? parts[index] : relationshipField(parts[index]);
            SObjectField field = currentType.getDescribe().fields.getMap().get(fieldName);
            if (field == null || !field.getDescribe().isAccessible()) {
                return false;
            }
            if (!isLast) {
                List<SObjectType> targets = field.getDescribe().getReferenceTo();
                if (targets.size() != 1 || !targets[0].getDescribe().isAccessible()) {
                    return false;
                }
                currentType = targets[0];
            }
        }
        return true;
    }

    private static String relationshipField(String relationshipName) {
        return relationshipName.endsWith('__r') ? relationshipName.removeEnd('__r') + '__c' : relationshipName + 'Id';
    }

    private static Object value(SObject record, String path) {
        List<String> parts = path.split('\\.');
        SObject current = record;
        try {
            for (Integer index = 0; index < parts.size() - 1; index++) {
                current = current.getSObject(parts[index]);
                if (current == null) {
                    return null;
                }
            }
            return current.get(parts[parts.size() - 1]);
        } catch (SObjectException notSelected) {
            return null;
        }
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }
}
