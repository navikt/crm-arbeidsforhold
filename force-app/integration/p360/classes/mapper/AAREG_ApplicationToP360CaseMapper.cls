/**
 * Maps the approved Aa-registeret application context to the P360 CreateCase contract.
 *
 * @author Kenneth Sørensen
 * @since 2026-09
 * @group P360 Mapper
 */
public with sharing class AAREG_ApplicationToP360CaseMapper {
    private final P360_ICodeTableService codeTableService;

    /**
     * Input values owned by the Aa-registeret application use case.
     */
    public class Input {
        /** Case title to send to P360. */
        public String title;

        /** Salesforce-side external identifier for the application. */
        public String externalId;

        /** Salesforce system name used as the external-system identifier. */
        public String externalSystem;

        /** NAV ident of the caseworker to set as responsible person; null leaves the case without one. */
        public String responsiblePersonIdNumber;
    }

    /**
     * Creates a mapper with an injected code-table service.
     *
     * @param codeTableService Service used to resolve approved P360 default values.
     */
    public AAREG_ApplicationToP360CaseMapper(P360_ICodeTableService codeTableService) {
        this.codeTableService = codeTableService;
    }

    /**
     * Maps application input to a CreateCase request using the approved Default code-table profile. Archive codes
     * are not sent: the P360 DefaultValueSet sets the classification, and P360 rejects an extra primary code.
     *
     * @param input Application values owned by the calling use case.
     * @return Populated P360 CreateCase request.
     * @throws P360_ContractException When input or a required input value is missing.
     * @throws P360_MissingCodeTableMappingException When an approved default value is unavailable.
     */
    public P360_CreateCaseRequestDto mapToCreateCase(Input input) {
        requireInput(input);

        P360_CreateCaseRequestDto request = new P360_CreateCaseRequestDto();
        request.title = input.title;
        request.externalId = input.externalId;
        request.externalSystem = input.externalSystem;
        request.defaultValueSet = value('DefaultValueSet').p360Code;
        request.status = value('CaseStatus').p360Code;
        request.caseType = value('CaseType').p360Code;
        request.accessCode = value('AccessCode').p360Code;
        request.accessGroup = value('CaseAccessGroup').p360Code;
        request.responsibleEnterpriseNumber = value('ResponsibleEnterpriseNumber').p360Code;
        request.responsiblePersonIdNumber = String.isBlank(input.responsiblePersonIdNumber)
            ? null
            : input.responsiblePersonIdNumber;
        return request;
    }

    private P360_CodeTableRowDto value(String tableName) {
        return codeTableService.getValue(tableName, 'Default');
    }

    private void requireInput(Input input) {
        if (input == null) {
            throw new P360_ContractException('Application mapping input is required.');
        }
        if (String.isBlank(input.title)) {
            throw new P360_ContractException('Application mapping title is required.');
        }
        if (String.isBlank(input.externalId)) {
            throw new P360_ContractException('Application mapping external id is required.');
        }
        if (String.isBlank(input.externalSystem)) {
            throw new P360_ContractException('Application mapping external system is required.');
        }
    }
}
