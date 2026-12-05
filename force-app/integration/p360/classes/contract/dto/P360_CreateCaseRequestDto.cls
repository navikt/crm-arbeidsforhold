/**
 * Internal DTO for the SIF CreateCaseParameter contract.
 *
 * @author Kenneth Sørensen
 * @since 2026-09
 * @group P360 DTO
 */
public class P360_CreateCaseRequestDto {
    /** Authenticated 360 user context. */
    public String adContextUser;

    /** Required case title. */
    public String title;

    /** P360 standard value set used for default case metadata. */
    public String defaultValueSet;

    /** Optional title screened from public search. */
    public String unofficialTitle;

    /** External ID for idempotency and lookup. */
    public String externalId;

    /** External ID type; SIF defaults to SIF WS Case when omitted. */
    public String externalSystem;

    /** Optional name of the external key. */
    public String externalName;

    /** Start date of the case progress. */
    public Date startDate;

    /** Case status code or recno. */
    public String status;

    /** Closing date used with a closing status. */
    public Date closedDate;

    /** Journal unit code or recno. */
    public String journalUnit;

    /** Subarchive code or recno. */
    public String subArchive;

    /** Classification codes used by the case. */
    public List<P360_ClassCodeParameterDto> archiveCodes;

    /** Case type code or recno; SIF defaults to the Noark case type. */
    public String caseType;

    /** Access code or recno for the case. */
    public String accessCode;

    /** Access group for the case. */
    public String accessGroup;

    /** Responsible NAV enterprise number. */
    public String responsibleEnterpriseNumber;

    /** Case category code or recno. */
    public String category;

    /**
     * NAV ident of the case's responsible person ("Ansvarlig person"). P360 looks the person up by contact
     * external id; null leaves the case without a responsible person.
     */
    public String responsiblePersonIdNumber;
}
