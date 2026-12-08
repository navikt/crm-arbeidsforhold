import { LightningElement, api } from 'lwc';
import getApplicationActions from '@salesforce/apex/AAREG_AdminActionController.getApplicationActions';
import getCaseHandlers from '@salesforce/apex/AAREG_AdminActionController.getCaseHandlers';
import changeCaseHandler from '@salesforce/apex/AAREG_AdminActionController.changeCaseHandler';
import releaseDecisions from '@salesforce/apex/AAREG_AdminActionController.releaseDecisions';
import endAgreementRevision from '@salesforce/apex/AAREG_AdminActionController.endAgreementRevision';
import { summarize, describeError } from 'c/aaregAdminActionSummary';
import TITLE from '@salesforce/label/c.AAREG_AdminAction_Title';
import CASE_HANDLER from '@salesforce/label/c.AAREG_AdminAction_CaseHandler';
import NO_CASE_HANDLER from '@salesforce/label/c.AAREG_AdminAction_NoCaseHandler';
import CHANGE_CASE_HANDLER from '@salesforce/label/c.AAREG_AdminAction_ChangeCaseHandler';
import NEW_CASE_HANDLER from '@salesforce/label/c.AAREG_AdminAction_NewCaseHandler';
import CASE_HANDLER_HELP from '@salesforce/label/c.AAREG_AdminAction_CaseHandlerHelp';
import DECISIONS from '@salesforce/label/c.AAREG_AdminAction_Decisions';
import RELEASE_DECISION from '@salesforce/label/c.AAREG_AdminAction_ReleaseDecision';
import RELEASED from '@salesforce/label/c.AAREG_AdminAction_Released';
import RELEASE_HELP from '@salesforce/label/c.AAREG_AdminAction_ReleaseHelp';
import AGREEMENTS_UNDER_REVISION from '@salesforce/label/c.AAREG_AdminAction_AgreementsUnderRevision';
import END_REVISION from '@salesforce/label/c.AAREG_AdminAction_EndRevision';
import REVISION_OUTCOME from '@salesforce/label/c.AAREG_AdminAction_RevisionOutcome';
import REVISION_CONTINUED from '@salesforce/label/c.AAREG_AdminAction_RevisionContinued';
import REVISION_CHANGED from '@salesforce/label/c.AAREG_AdminAction_RevisionChanged';
import REVISION_HELP from '@salesforce/label/c.AAREG_AdminAction_RevisionHelp';

const DIALOG_CASE_HANDLER = 'caseHandler';
const DIALOG_RELEASE = 'release';
const DIALOG_REVISION = 'revision';

export default class AaregAdminOperativeActions extends LightningElement {
    labels = {
        title: TITLE,
        caseHandler: CASE_HANDLER,
        noCaseHandler: NO_CASE_HANDLER,
        changeCaseHandler: CHANGE_CASE_HANDLER,
        newCaseHandler: NEW_CASE_HANDLER,
        decisions: DECISIONS,
        releaseDecision: RELEASE_DECISION,
        released: RELEASED,
        agreementsUnderRevision: AGREEMENTS_UNDER_REVISION,
        endRevision: END_REVISION,
        revisionOutcome: REVISION_OUTCOME
    };
    outcomeOptions = [
        { label: REVISION_CONTINUED, value: 'Continued' },
        { label: REVISION_CHANGED, value: 'Changed' }
    ];

    actions;
    message;
    loadError;
    dialog;
    opener;
    target;
    caseHandlerOptions = [];
    selectedCaseHandler;
    selectedOutcome = 'Continued';
    busy = false;
    connected = false;
    version = 0;
    _applicationId;

    @api
    get applicationId() {
        return this._applicationId;
    }

    set applicationId(value) {
        if (value !== this._applicationId) {
            this._applicationId = value;
            this.actions = undefined;
            this.message = undefined;
            this.loadError = undefined;
            if (this.connected) {
                this.load();
            }
        }
    }

    connectedCallback() {
        this.connected = true;
        this.load();
    }

    async load() {
        this.version += 1;
        const version = this.version;
        if (!this._applicationId) {
            this.actions = undefined;
            return;
        }
        try {
            const actions = await getApplicationActions({ applicationId: this._applicationId });
            if (version === this.version) {
                this.actions = actions;
                this.loadError = undefined;
            }
        } catch (error) {
            if (version === this.version) {
                this.actions = undefined;
                this.loadError = describeError(error);
            }
        }
    }

    get context() {
        return this.actions?.context ?? {};
    }

    get visible() {
        const context = this.context;
        return Boolean(
            context.enabled && (context.canChangeCaseHandler || context.canReleaseDecisions || context.canEndRevision)
        );
    }

    get caseHandlerName() {
        return this.actions?.caseHandlerName ?? this.labels.noCaseHandler;
    }

    get decisions() {
        return this.actions?.decisions ?? [];
    }

    get hasDecisions() {
        return this.context.canReleaseDecisions && this.decisions.length > 0;
    }

    get agreements() {
        return this.actions?.agreementsUnderRevision ?? [];
    }

    get hasAgreements() {
        return this.context.canEndRevision && this.agreements.length > 0;
    }

    get messageClass() {
        const variant = this.message?.variant;
        return `slds-m-bottom_small ${variant === 'success' ? 'slds-text-color_success' : 'slds-text-color_error'}`;
    }

    get isCaseHandlerDialog() {
        return this.dialog === DIALOG_CASE_HANDLER;
    }

    get isReleaseDialog() {
        return this.dialog === DIALOG_RELEASE;
    }

    get isRevisionDialog() {
        return this.dialog === DIALOG_REVISION;
    }

    get dialogHeading() {
        if (this.isCaseHandlerDialog) {
            return CHANGE_CASE_HANDLER;
        }
        if (this.isReleaseDialog) {
            return `${RELEASE_DECISION}: ${this.target?.name ?? ''}`;
        }
        return `${END_REVISION}: ${this.target?.name ?? ''}`;
    }

    get dialogHelp() {
        if (this.isCaseHandlerDialog) {
            return CASE_HANDLER_HELP;
        }
        return this.isReleaseDialog ? RELEASE_HELP : REVISION_HELP;
    }

    get dialogDisabled() {
        return this.isCaseHandlerDialog && !this.selectedCaseHandler;
    }

    async handleChangeCaseHandler(event) {
        this.openDialog(event, DIALOG_CASE_HANDLER);
        this.selectedCaseHandler = undefined;
        try {
            this.caseHandlerOptions = await getCaseHandlers();
        } catch (error) {
            this.caseHandlerOptions = [];
            this.message = describeError(error);
        }
    }

    handleCaseHandlerSelect(event) {
        this.selectedCaseHandler = event.detail.value;
    }

    handleRelease(event) {
        this.openDialog(
            event,
            DIALOG_RELEASE,
            this.decisions.find((decision) => decision.id === event.currentTarget.dataset.id)
        );
    }

    handleEndRevision(event) {
        this.selectedOutcome = 'Continued';
        this.openDialog(
            event,
            DIALOG_REVISION,
            this.agreements.find((agreement) => agreement.id === event.currentTarget.dataset.id)
        );
    }

    handleOutcomeSelect(event) {
        this.selectedOutcome = event.detail.value;
    }

    async handleCancel() {
        const opener = this.opener;
        this.opener = undefined;
        this.dialog = undefined;
        this.target = undefined;
        await Promise.resolve();
        if (opener?.isConnected && !opener.disabled) {
            opener.focus();
        } else {
            this.template.querySelector('[data-id="message"]')?.focus();
        }
    }

    async handleConfirm(event) {
        const justification = event.detail.justification;
        this.busy = true;
        try {
            let results;
            if (this.isCaseHandlerDialog) {
                results = await changeCaseHandler({
                    applicationId: this._applicationId,
                    caseHandlerId: this.selectedCaseHandler,
                    justification
                });
            } else if (this.isReleaseDialog) {
                results = await releaseDecisions({ decisionIds: [this.target.id], justification });
            } else {
                results = await endAgreementRevision({
                    agreementId: this.target.id,
                    outcome: this.selectedOutcome,
                    expectedLastModified: this.target.lastModified,
                    justification
                });
            }
            this.message = summarize(results);
            this.dispatchEvent(new CustomEvent('actioncomplete'));
        } catch (error) {
            this.message = describeError(error);
        } finally {
            await this.load();
            this.busy = false;
            await this.handleCancel();
        }
    }

    openDialog(event, dialog, target) {
        this.message = undefined;
        this.opener = event.currentTarget;
        this.target = target;
        this.dialog = dialog;
    }
}
