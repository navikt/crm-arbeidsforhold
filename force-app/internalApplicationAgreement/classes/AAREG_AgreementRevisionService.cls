/**
 * Ends agreement revisions with a structured outcome and reason.
 *
 * Runs in user mode, so the caller needs read and edit access to the agreement and its revision fields.
 * The agreements are locked before their revision state is read, so concurrent submissions are serialised.
 * Ending a revision that is no longer in progress is a no-op, so a retried flow interview cannot overwrite
 * the first outcome. A screen opened before the agreement last changed is rejected, so it cannot end a newer
 * revision. A terminated outcome deactivates the agreement in the same transaction, with the same field
 * changes as AAREG_deactivateAgreement.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group Agreement
 * @see AAREG_Agreement_revision
 */
public with sharing class AAREG_AgreementRevisionService {
    /** The agreement continues unchanged. */
    public static final String OUTCOME_CONTINUED = 'Continued';
    /** The agreement continues with changes described in the reason. */
    public static final String OUTCOME_CHANGED = 'Changed';
    /** The agreement is deactivated when the revision ends. */
    public static final String OUTCOME_TERMINATED = 'Terminated';

    private static final Set<String> OUTCOMES = new Set<String>{
        OUTCOME_CONTINUED,
        OUTCOME_CHANGED,
        OUTCOME_TERMINATED
    };
    private static final String STATUS_ACTIVE = 'Active';
    private static final String STATUS_DEACTIVATED = 'Deactivated';
    private static final String STATUS_UNDER_REVIEW = 'Under review';

    /** Thrown when a revision cannot be ended; the flow shows the message on its fault path. */
    public class RevisionException extends Exception {
    }

    /** Input for ending one revision. */
    public class EndRevisionRequest {
        /** The agreement under revision. */
        @InvocableVariable(label='Agreement ID' required=true)
        public Id agreementId;
        /** One of Continued, Changed or Terminated. */
        @InvocableVariable(label='Outcome' required=true)
        public String outcome;
        /** Internal reason for the outcome. Must not contain personal data. */
        @InvocableVariable(label='Reason' required=true)
        public String reason;
        /** LastModifiedDate of the agreement when the screen was opened. */
        @InvocableVariable(label='Agreement last modified when opened' required=true)
        public Datetime expectedLastModified;
        /** For Terminated: keep API, extraction and online access, as in AAREG_deactivateAgreement. */
        @InvocableVariable(label='Keep access')
        public Boolean keepAccess = false;
    }

    /** Result for one request, in request order. */
    public class EndRevisionResult {
        /** True when this call ended the revision; false when it was already ended. */
        @InvocableVariable(label='Ended')
        public Boolean ended = false;
    }

    /**
     * Ends the revisions and stores outcome, reason and end date. Continued and Changed agreements return to
     * Active; Terminated agreements are deactivated.
     *
     * @param requests One request per agreement.
     * @return One result per request, in the same order.
     * @throws RevisionException When an outcome or reason is missing or invalid, the agreement changed after the
     *         screen was opened or is no longer under review, or the agreement cannot be read or updated.
     */
    @InvocableMethod(
        label='End agreement revision'
        description='Ends an agreement revision with a structured outcome and reason.'
        category='Agreement'
    )
    public static List<EndRevisionResult> endRevision(List<EndRevisionRequest> requests) {
        return endRevision(requests, AccessLevel.USER_MODE);
    }

    /**
     * Ends the revisions as `endRevision(requests)`, with a chosen access level for the update. The agreements are
     * always read in user mode, so the running user must see them. Arbeidsforhold Admin passes system mode after
     * checking its own custom permission, so operators need no edit access to the revision fields.
     *
     * @param requests One request per agreement.
     * @param writeAccess `AccessLevel.USER_MODE` to enforce object and field access on the update, or
     *        `AccessLevel.SYSTEM_MODE` when the caller has authorised the change. Any other value means user mode.
     *        Record sharing applies in both.
     * @return One result per request, in the same order.
     * @throws RevisionException As for `endRevision(requests)`.
     * @see AAREG_AdminActionService
     */
    public static List<EndRevisionResult> endRevision(List<EndRevisionRequest> requests, AccessLevel writeAccess) {
        Boolean systemWrite = writeAccess == AccessLevel.SYSTEM_MODE;
        Set<Id> agreementIds = new Set<Id>();
        for (EndRevisionRequest request : requests) {
            validate(request);
            agreementIds.add(request.agreementId);
        }

        Map<Id, Agreement__c> agreements = loadAgreements(agreementIds);
        Map<Id, Agreement__c> toUpdate = new Map<Id, Agreement__c>();
        List<EndRevisionResult> results = new List<EndRevisionResult>();
        for (EndRevisionRequest request : requests) {
            Agreement__c agreement = agreements.get(request.agreementId);
            if (agreement == null) {
                throw new RevisionException('The agreement was not found or you do not have access to it.');
            }
            EndRevisionResult result = new EndRevisionResult();
            if (agreement.isRevision__c && !toUpdate.containsKey(agreement.Id)) {
                if (!sameSecond(agreement.LastModifiedDate, request.expectedLastModified)) {
                    throw new RevisionException(
                        'The agreement has changed since the revision was opened. Reload the agreement and try again.'
                    );
                }
                if (agreement.Status__c != STATUS_UNDER_REVIEW) {
                    throw new RevisionException('Only an agreement under review can end a revision.');
                }
                toUpdate.put(agreement.Id, ended(agreement.Id, request));
                result.ended = true;
            }
            results.add(result);
        }

        if (
            !systemWrite &&
            !toUpdate.isEmpty() &&
            !Agreement__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isUpdateable()
        ) {
            throw new RevisionException(
                'The revision could not be ended: you do not have permission to edit agreements.'
            );
        }
        try {
            Database.update(toUpdate.values(), systemWrite ? AccessLevel.SYSTEM_MODE : AccessLevel.USER_MODE);
        } catch (DmlException e) {
            throw new RevisionException('The revision could not be ended: ' + e.getDmlMessage(0));
        }
        return results;
    }

    private static void validate(EndRevisionRequest request) {
        if (request == null || request.agreementId == null) {
            throw new RevisionException('An agreement is required.');
        }
        if (!OUTCOMES.contains(request.outcome)) {
            throw new RevisionException('The outcome must be Continued, Changed or Terminated.');
        }
        if (String.isBlank(request.reason)) {
            throw new RevisionException('A reason is required to end a revision.');
        }
    }

    private static Map<Id, Agreement__c> loadAgreements(Set<Id> agreementIds) {
        try {
            return new Map<Id, Agreement__c>(
                [
                    SELECT Id, isRevision__c, Status__c, LastModifiedDate
                    FROM Agreement__c
                    WHERE Id IN :agreementIds
                    WITH USER_MODE
                    FOR UPDATE
                ]
            );
        } catch (QueryException e) {
            throw new RevisionException('The agreement was not found or you do not have access to it.');
        }
    }

    // Flow datetimes have second precision, so milliseconds are ignored.
    private static Boolean sameSecond(Datetime stored, Datetime expected) {
        return expected != null && stored.getTime() / 1000 == expected.getTime() / 1000;
    }

    private static Agreement__c ended(Id agreementId, EndRevisionRequest request) {
        Agreement__c agreement = new Agreement__c(
            Id = agreementId,
            isRevision__c = false,
            Status__c = STATUS_ACTIVE,
            LastRevisionOutcome__c = request.outcome,
            LastRevisionReason__c = request.reason.trim(),
            lastRevisionDate__c = System.today()
        );
        if (request.outcome == OUTCOME_TERMINATED) {
            agreement.Status__c = STATUS_DEACTIVATED;
            agreement.AA_ConfirmedAgreementCancellation__c = true;
            agreement.AA_ConfirmedAgreementCancellationDate__c = System.today();
            agreement.isNoDeactivationAccess__c = request.keepAccess == true;
            if (request.keepAccess != true) {
                agreement.APIAccess__c = false;
                agreement.ExtractionAccess__c = false;
                agreement.OnlineAccess__c = false;
            }
        }
        return agreement;
    }
}
