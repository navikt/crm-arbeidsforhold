/**
 * Maps the applicant organisation to the external party of a P360 document. P360 requires an external sender on
 * incoming documents and an external recipient on outgoing documents (SIF API §8.1.3).
 *
 * The organisation is sent as an unregistered contact, so filing does not depend on the organisation already
 * existing in the P360 contact register. The organisation number is sent as its reference number.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Mapper
 */
public with sharing class AAREG_OrganisationToP360ContactMapper {
    /** Code-table key for the external sender of an incoming document. */
    public static final String SENDER = 'Sender';

    /** Code-table key for the external recipient of an outgoing document. */
    public static final String RECIPIENT = 'Recipient';

    private static final String ROLE_TABLE = 'DocumentContactRole';

    private final P360_ICodeTableService codeTableService;

    /** Organisation values owned by the Aa-registeret use case. */
    public class Input {
        /** Required organisation name. */
        public String name;

        /** Organisation number from the Central Coordinating Register for Legal Entities. */
        public String organisationNumber;

        /** Optional mailing address. */
        public String address;

        /** Optional postal code. */
        public String zipCode;

        /** Optional postal place. */
        public String zipPlace;
    }

    /**
     * Creates a mapper with an injected code-table service.
     *
     * @param codeTableService Service used to resolve the P360 contact role.
     */
    public AAREG_OrganisationToP360ContactMapper(P360_ICodeTableService codeTableService) {
        this.codeTableService = codeTableService;
    }

    /**
     * Fails when the organisation cannot be named as the document's external party.
     *
     * @param input Organisation values.
     * @param documentKind Document kind named in the error message.
     * @throws P360_ContractException When the input or the organisation name is missing.
     */
    public static void requireOrganisation(Input input, String documentKind) {
        if (input == null || String.isBlank(input.name)) {
            throw new P360_ContractException(
                documentKind + ' document mapping organisation name is required for the external party.'
            );
        }
    }

    /**
     * Maps the organisation to an unregistered document contact with the configured role.
     *
     * @param input Organisation values; the name is required.
     * @param roleKey {@link SENDER} or {@link RECIPIENT}.
     * @return Contact list with the organisation as the only document contact.
     * @throws P360_MissingCodeTableMappingException When the role is not configured.
     */
    public List<P360_UnregisteredContactParameterDto> mapToContacts(Input input, String roleKey) {
        P360_UnregisteredContactParameterDto contact = new P360_UnregisteredContactParameterDto();
        contact.role = codeTableService.getValue(ROLE_TABLE, roleKey).p360Code;
        contact.contactName = input.name.trim();
        contact.referenceNumber = blankToNull(input.organisationNumber);
        contact.address = blankToNull(input.address);
        contact.zipCode = blankToNull(input.zipCode);
        contact.zipPlace = blankToNull(input.zipPlace);
        return new List<P360_UnregisteredContactParameterDto>{ contact };
    }

    private static String blankToNull(String value) {
        return String.isBlank(value) ? null : value.trim();
    }
}
