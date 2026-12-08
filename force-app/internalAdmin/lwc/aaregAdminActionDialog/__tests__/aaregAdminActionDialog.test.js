import { createElement } from 'lwc';
import AaregAdminActionDialog from 'c/aaregAdminActionDialog';

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount(props = {}) {
    const element = createElement('c-aareg-admin-action-dialog', { is: AaregAdminActionDialog });
    Object.assign(element, { heading: 'Retry', ...props });
    document.body.appendChild(element);
    return element;
}

function typeJustification(element, value) {
    const textarea = element.shadowRoot.querySelector('lightning-textarea[data-id="justification"]');
    textarea.dispatchEvent(new CustomEvent('change', { detail: { value } }));
}

const confirmButton = (element) => element.shadowRoot.querySelector('lightning-button[data-id="confirm"]');

describe('c-aareg-admin-action-dialog', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('keeps confirm disabled until a justification is written and sends it trimmed', async () => {
        const element = mount();
        const handler = jest.fn();
        element.addEventListener('confirm', handler);
        await flush();
        expect(confirmButton(element).disabled).toBe(true);
        expect(element.shadowRoot.querySelector('lightning-textarea').maxLength).toBe(500);

        typeJustification(element, '   ');
        await flush();
        expect(confirmButton(element).disabled).toBe(true);

        typeJustification(element, '  Ticket 42  ');
        await flush();
        expect(confirmButton(element).disabled).toBe(false);
        confirmButton(element).click();
        expect(handler).toHaveBeenCalledTimes(1);
        expect(handler.mock.calls[0][0].detail).toEqual({ justification: 'Ticket 42' });
    });

    it('shows the personal data warning next to the justification', async () => {
        const element = mount();
        await flush();
        const warning = element.shadowRoot.querySelector('[data-id="no-personal-data"]');
        expect(warning.textContent).toBe('c.AAREG_AdminAction_NoPersonalData');
    });

    it('stays disabled when the parent blocks the action or is busy', async () => {
        const element = mount({ disabled: true });
        typeJustification(element, 'Reason');
        await flush();
        expect(confirmButton(element).disabled).toBe(true);

        element.disabled = false;
        element.busy = true;
        await flush();
        expect(confirmButton(element).disabled).toBe(true);
        expect(element.shadowRoot.querySelector('lightning-button[data-id="cancel"]').disabled).toBe(true);
    });

    it('cancels on the cancel button and on Escape', async () => {
        const element = mount();
        const handler = jest.fn();
        element.addEventListener('cancel', handler);
        await flush();
        element.shadowRoot.querySelector('lightning-button[data-id="cancel"]').click();
        element.shadowRoot
            .querySelector('section[role="dialog"]')
            .dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
        expect(handler).toHaveBeenCalledTimes(2);
    });
});
