/**
 * Builds the P360 UpdateCase request that keeps the case's responsible person ("Ansvarlig person") in step with
 * the application's caseworker. The caseworker is identified in P360 by NAV ident; an application without a
 * caseworker removes the responsible person. The current caseworker is read when the job runs, so several changes
 * waiting in one job send only the latest state.
 *
 * Data access: the application is read in system mode without sharing, limited to the application referenced by the
 * claimed archive job.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Mapper
 */
public with sharing class AAREG_ResponsiblePersonRequestBuilder {
    /**
     * Builds the UpdateCase request for one responsible-person job.
     *
     * @param job Archive job with `Application__c`, `Idempotency_Key__c` and `Correlation_Id__c`.
     * @return Archive request with UpdateCase parameters. The case number is blank when the application's case has
     *         not been saved yet; the worker fills it from a case created earlier in the batch, or the adapter fails
     *         as retryable.
     * @throws P360_ContractException When the job is incomplete, the application cannot be read, or the caseworker
     *         has no NAV ident.
     */
    public P360_ArchiveRequestDto build(P360_Archive_Job__c job) {
        if (job == null || job.Application__c == null || String.isBlank(job.Idempotency_Key__c)) {
            throw new P360_ContractException('Responsible person job is incomplete.');
        }
        List<Application__c> applications = new ApplicationReader().application(job.Application__c);
        if (applications.isEmpty()) {
            throw new P360_ContractException('Responsible person source is unavailable.');
        }
        Application__c application = applications[0];

        P360_UpdateCaseRequestDto updateCase = new P360_UpdateCaseRequestDto();
        updateCase.caseNumber = application.Access_Request__r?.P360_Case_Number__c;
        if (application.CasehandlerOwner__c == null) {
            updateCase.removeResponsiblePerson = true;
        } else if (String.isBlank(application.AA_CaseHandlerNavIdent__c)) {
            throw new P360_ContractException('The caseworker has no NAV ident.');
        } else {
            updateCase.responsiblePersonIdNumber = application.AA_CaseHandlerNavIdent__c;
        }

        P360_ArchiveRequestDto request = new P360_ArchiveRequestDto();
        request.correlationId = job.Correlation_Id__c;
        request.externalId = job.Idempotency_Key__c;
        request.updateCase = updateCase;
        return request;
    }

    /**
     * Reads the caseworker independent of the processing user's sharing and field access, limited to the single
     * application referenced by a claimed archive job.
     */
    private without sharing class ApplicationReader {
        List<Application__c> application(Id applicationId) {
            return [
                SELECT Id, CasehandlerOwner__c, AA_CaseHandlerNavIdent__c, Access_Request__r.P360_Case_Number__c
                FROM Application__c
                WHERE Id = :applicationId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
        }
    }
}
