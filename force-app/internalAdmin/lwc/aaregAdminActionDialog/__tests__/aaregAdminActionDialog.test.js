import { createElement } from 'lwc';
import AaregAdminActionDialog from 'c/aaregAdminActionDialog';

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount(props = {}) {
    const element = createElement('c-aareg-admin-action-dialog', { is: AaregAdminActionDialog });
    Object.assign(element, { heading: 'Retry', ...props });
    document.body.appendChild(element);
    return element;
}

function selectReason(element, value) {
    const reason = element.shadowRoot.querySelector('lightning-combobox[data-id="justification"]');
    reason.dispatchEvent(new CustomEvent('change', { detail: { value } }));
}

const confirmButton = (element) => element.shadowRoot.querySelector('lightning-button[data-id="confirm"]');

describe('c-aareg-admin-action-dialog', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('requires a predefined reason and sends its code without free text', async () => {
        const element = mount();
        const handler = jest.fn();
        element.addEventListener('confirm', handler);
        await flush();

        const reason = element.shadowRoot.querySelector('lightning-combobox[data-id="justification"]');
        expect(element.shadowRoot.querySelector('lightning-textarea')).toBeNull();
        expect(reason.options.map((option) => option.value)).toEqual([
            'OPERATIONAL_FOLLOW_UP',
            'TECHNICAL_CORRECTION',
            'CASE_HANDLING'
        ]);
        expect(confirmButton(element).disabled).toBe(true);

        reason.dispatchEvent(new CustomEvent('change', { detail: { value: 'CASE_HANDLING' } }));
        await flush();
        expect(confirmButton(element).disabled).toBe(false);
        confirmButton(element).click();

        expect(handler).toHaveBeenCalledTimes(1);
        expect(handler.mock.calls[0][0].detail).toEqual({ justification: 'CASE_HANDLING' });
    });

    it('shows the personal data warning next to the justification', async () => {
        const element = mount();
        await flush();
        const warning = element.shadowRoot.querySelector('[data-id="no-personal-data"]');
        expect(warning.textContent).toBe('c.AAREG_AdminAction_NoPersonalData');
    });

    it('stays disabled when the parent blocks the action or is busy', async () => {
        const element = mount({ disabled: true });
        selectReason(element, 'CASE_HANDLING');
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

    it('wraps focus at both boundaries while including slotted controls between them', async () => {
        const element = mount();
        await flush();
        const root = element.shadowRoot;
        const start = root.querySelector('[data-id="focus-start"]');
        const end = root.querySelector('[data-id="focus-end"]');
        const slot = root.querySelector('slot');
        expect(start.compareDocumentPosition(slot) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
        expect(slot.compareDocumentPosition(end) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
        const reasonFocus = jest.spyOn(root.querySelector('[data-id="justification"]'), 'focus');
        const cancelFocus = jest.spyOn(root.querySelector('[data-id="cancel"]'), 'focus');
        const confirmFocus = jest.spyOn(confirmButton(element), 'focus');
        end.focus();
        expect(reasonFocus).toHaveBeenCalledTimes(1);
        start.focus();
        expect(cancelFocus).toHaveBeenCalledTimes(1);

        selectReason(element, 'CASE_HANDLING');
        await flush();
        end.focus();
        start.focus();
        expect(confirmFocus).toHaveBeenCalledTimes(1);

        element.busy = true;
        await flush();
        end.focus();
        start.focus();
        expect(root.activeElement).toBe(root.querySelector('[data-id="footer"]'));
    });
});
