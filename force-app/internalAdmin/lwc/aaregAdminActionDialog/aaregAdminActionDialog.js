import { LightningElement, api } from 'lwc';
import JUSTIFICATION from '@salesforce/label/c.AAREG_AdminAction_Justification';
import REASON_HELP from '@salesforce/label/c.AAREG_AdminAction_ReasonHelp';
import OPERATIONAL_FOLLOW_UP from '@salesforce/label/c.AAREG_AdminAction_Reason_OperationalFollowUp';
import TECHNICAL_CORRECTION from '@salesforce/label/c.AAREG_AdminAction_Reason_TechnicalCorrection';
import CASE_HANDLING from '@salesforce/label/c.AAREG_AdminAction_Reason_CaseHandling';
import NO_PERSONAL_DATA from '@salesforce/label/c.AAREG_AdminAction_NoPersonalData';
import AUDITED from '@salesforce/label/c.AAREG_AdminAction_Audited';
import CONFIRM from '@salesforce/label/c.AAREG_AdminAction_Confirm';
import CANCEL from '@salesforce/label/c.AAREG_AdminAction_Cancel';

export default class AaregAdminActionDialog extends LightningElement {
    @api heading;
    @api help;
    @api disabled = false;
    @api busy = false;

    labels = {
        justification: JUSTIFICATION,
        reasonHelp: REASON_HELP,
        noPersonalData: NO_PERSONAL_DATA,
        audited: AUDITED,
        confirm: CONFIRM,
        cancel: CANCEL
    };
    reasonOptions = [
        { label: OPERATIONAL_FOLLOW_UP, value: 'OPERATIONAL_FOLLOW_UP' },
        { label: TECHNICAL_CORRECTION, value: 'TECHNICAL_CORRECTION' },
        { label: CASE_HANDLING, value: 'CASE_HANDLING' }
    ];
    justification = '';
    focused = false;

    renderedCallback() {
        if (!this.focused) {
            this.focused = true;
            this.focusFirstControl();
        }
    }

    focusFirstControl() {
        this.template.querySelector('[data-id="justification"]')?.focus();
    }

    focusLastControl() {
        // The footer is a fallback tab anchor when both buttons are disabled during a request.
        const last = this.busy ? 'footer' : this.confirmDisabled ? 'cancel' : 'confirm';
        this.template.querySelector(`[data-id="${last}"]`)?.focus();
    }

    get confirmDisabled() {
        return this.busy || this.disabled || this.justification.trim().length === 0;
    }

    handleChange(event) {
        this.justification = event.detail.value ?? '';
    }

    handleKeyDown(event) {
        if (event.key === 'Escape') {
            event.preventDefault();
            event.stopPropagation();
            this.handleCancel();
        }
    }

    handleCancel() {
        if (!this.busy) {
            this.dispatchEvent(new CustomEvent('cancel'));
        }
    }

    handleConfirm() {
        if (!this.confirmDisabled) {
            this.focusFirstControl();
            this.dispatchEvent(new CustomEvent('confirm', { detail: { justification: this.justification.trim() } }));
        }
    }
}
