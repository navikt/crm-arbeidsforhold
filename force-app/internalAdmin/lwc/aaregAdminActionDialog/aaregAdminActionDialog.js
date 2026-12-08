import { LightningElement, api } from 'lwc';
import JUSTIFICATION from '@salesforce/label/c.AAREG_AdminAction_Justification';
import JUSTIFICATION_HELP from '@salesforce/label/c.AAREG_AdminAction_JustificationHelp';
import NO_PERSONAL_DATA from '@salesforce/label/c.AAREG_AdminAction_NoPersonalData';
import AUDITED from '@salesforce/label/c.AAREG_AdminAction_Audited';
import CONFIRM from '@salesforce/label/c.AAREG_AdminAction_Confirm';
import CANCEL from '@salesforce/label/c.AAREG_AdminAction_Cancel';

export const MAX_JUSTIFICATION_LENGTH = 500;

export default class AaregAdminActionDialog extends LightningElement {
    @api heading;
    @api help;
    @api disabled = false;
    @api busy = false;

    labels = {
        justification: JUSTIFICATION,
        justificationHelp: JUSTIFICATION_HELP,
        noPersonalData: NO_PERSONAL_DATA,
        audited: AUDITED,
        confirm: CONFIRM,
        cancel: CANCEL
    };
    maxLength = MAX_JUSTIFICATION_LENGTH;
    justification = '';
    focused = false;

    renderedCallback() {
        if (!this.focused) {
            this.focused = true;
            this.template.querySelector('[data-id="justification"]')?.focus();
        }
    }

    get confirmDisabled() {
        return this.busy || this.disabled || this.justification.trim().length === 0;
    }

    handleChange(event) {
        this.justification = event.detail.value ?? '';
    }

    handleKeyDown(event) {
        if (event.key === 'Escape') {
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
            this.dispatchEvent(new CustomEvent('confirm', { detail: { justification: this.justification.trim() } }));
        }
    }
}
