/**
 * Ends agreement revisions with a structured outcome and reason.
 *
 * Runs in user mode, so the caller needs read and edit access to the agreement and its revision fields.
 * The agreements are locked before their revision state is read, so concurrent submissions are serialised.
 * Ending a revision that is no longer in progress is a no-op, so a retried flow interview cannot overwrite
 * the first outcome. A terminated outcome is only recorded after AAREG_deactivateAgreement has deactivated
 * the agreement, so an abandoned deactivation leaves the revision open.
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
    /** The agreement was deactivated through the existing deactivation flow before the revision ended. */
    public static final String OUTCOME_TERMINATED = 'Terminated';

    private static final Set<String> OUTCOMES = new Set<String>{
        OUTCOME_CONTINUED,
        OUTCOME_CHANGED,
        OUTCOME_TERMINATED
    };
    private static final String STATUS_ACTIVE = 'Active';
    private static final String STATUS_DEACTIVATED = 'Deactivated';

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
    }

    /** Result for one request, in request order. */
    public class EndRevisionResult {
        /** True when this call ended the revision; false when it was already ended. */
        @InvocableVariable(label='Ended')
        public Boolean ended = false;
    }

    /**
     * Ends the revisions and stores outcome, reason and end date. Continued and Changed agreements return to
     * Active; Terminated agreements keep the Deactivated status set by the deactivation flow.
     *
     * @param requests One request per agreement.
     * @return One result per request, in the same order.
     * @throws RevisionException When an outcome or reason is missing or invalid, a terminated agreement is not
     *         deactivated, or the agreement cannot be read or updated.
     */
    @InvocableMethod(
        label='End agreement revision'
        description='Ends an agreement revision with a structured outcome and reason.'
        category='Agreement'
    )
    public static List<EndRevisionResult> endRevision(List<EndRevisionRequest> requests) {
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
                if (request.outcome == OUTCOME_TERMINATED && agreement.Status__c != STATUS_DEACTIVATED) {
                    throw new RevisionException(
                        'The agreement must be deactivated before the revision can end as terminated.'
                    );
                }
                toUpdate.put(agreement.Id, ended(agreement.Id, request));
                result.ended = true;
            }
            results.add(result);
        }

        try {
            update as user toUpdate.values();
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
                    SELECT Id, isRevision__c, Status__c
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

    private static Agreement__c ended(Id agreementId, EndRevisionRequest request) {
        return new Agreement__c(
            Id = agreementId,
            isRevision__c = false,
            Status__c = request.outcome == OUTCOME_TERMINATED ? STATUS_DEACTIVATED : STATUS_ACTIVE,
            LastRevisionOutcome__c = request.outcome,
            LastRevisionReason__c = request.reason.trim(),
            lastRevisionDate__c = System.today()
        );
    }
}
