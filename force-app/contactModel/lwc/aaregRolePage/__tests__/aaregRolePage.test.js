import { createElement } from 'lwc';
import AaregRolePage from 'c/aaregRolePage';
import decide from '@salesforce/apex/AAREG_EntryPortalController.decide';
import getOrganizations from '@salesforce/apex/AAREG_EntryPortalController.getOrganizations';
import { CurrentPageReference, getNavigateCalls, resetNavigateCalls } from 'lightning/navigation';
import { readContext, rememberContext } from 'c/aaregPortalContext';
import { loadAkselStyles } from 'c/aaregAkselStyles';
import { getPortalEnabled } from 'c/aaregPortalFlag';

jest.mock('@salesforce/apex/AAREG_EntryPortalController.decide', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AAREG_EntryPortalController.getOrganizations', () => ({ default: jest.fn() }), {
    virtual: true
});

jest.mock('c/aaregAkselStyles', () => ({ loadAkselStyles: jest.fn() }));
jest.mock('c/aaregPortalFlag', () => ({ getPortalEnabled: jest.fn(() => Promise.resolve(true)) }));

const ORGANIZATIONS = [{ organizationNumber: '910000001', name: 'Bedrift AS' }];
const granted = (capabilities, organizationNumber = '910000001') => ({
    outcome: 'GRANTED',
    roleKey: 'Employer',
    contextType: 'Organization',
    organizationNumber,
    capabilities
});
const denied = (reason, contextType = 'Organization') => ({ outcome: 'DENIED', reason, contextType });
const flush = () => new Promise((resolve) => setTimeout(resolve, 0));
const byId = (element, id) => element.shadowRoot.querySelector(`[data-id="${id}"]`);
const panelKeys = (element) =>
    [...element.shadowRoot.querySelectorAll('[data-panel]')].map((node) => node.dataset.panel);

async function settle() {
    for (let i = 0; i < 4; i++) {
        await flush();
    }
}

async function mount(roleKey = 'Employer', state = {}) {
    const element = createElement('c-aareg-role-page', { is: AaregRolePage });
    element.roleKey = roleKey;
    document.body.appendChild(element);
    CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'Arbeidsgiver__c' }, state });
    await settle();
    return element;
}

async function choose(element, organizationNumber) {
    element.shadowRoot
        .querySelector('c-aareg-org-selector')
        .dispatchEvent(new CustomEvent('select', { detail: { organizationNumber, isSelf: false } }));
    await settle();
}

describe('c-aareg-role-page', () => {
    beforeEach(() => {
        window.sessionStorage.clear();
        getOrganizations.mockResolvedValue(ORGANIZATIONS);
        resetNavigateCalls();
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('asks for an organization without choosing one automatically', async () => {
        decide.mockResolvedValueOnce(denied('invalid-context'));
        const element = await mount();

        expect(decide).toHaveBeenCalledWith({ roleKey: 'Employer', organizationNumber: undefined });
        const selector = element.shadowRoot.querySelector('c-aareg-org-selector');
        expect(selector.selected).toBeUndefined();
        expect(selector.label).toBe('Velg virksomhet');
        expect(byId(element, 'select-hint')).not.toBeNull();
        expect(byId(element, 'role-bar').textContent).toContain('Rolle: Arbeidsgiver');
        expect(byId(element, 'panels')).toBeNull();
    });

    it('announces an organization lookup failure after loading', async () => {
        decide.mockResolvedValueOnce(denied('invalid-context'));
        let rejectOrganizations;
        getOrganizations.mockReturnValueOnce(
            new Promise((resolve, reject) => {
                rejectOrganizations = reject;
            })
        );
        const element = await mount();
        const status = byId(element, 'organization-selector').querySelector('[role="status"]');
        expect(status).not.toBeNull();
        expect(status.textContent).toBe('');

        rejectOrganizations({ body: { message: 'Altinn svarar ikkje.' } });
        await settle();

        const warning = byId(element, 'organizations-error');
        expect(warning.textContent).toBe('Altinn svarar ikkje.');
        expect(warning.closest('[role="status"]')).toBe(status);
        expect(byId(element, 'refresh')).not.toBeNull();
    });

    it('checks access as soon as an organization is chosen and keeps the selector visible', async () => {
        decide.mockResolvedValueOnce(denied('invalid-context')).mockResolvedValueOnce(granted(['SUPPORT', 'MESSAGES']));
        const element = await mount();
        await choose(element, '910000001');

        expect(decide).toHaveBeenLastCalledWith({ roleKey: 'Employer', organizationNumber: '910000001' });
        expect(panelKeys(element)).toEqual(['support', 'messages']);
        const selector = element.shadowRoot.querySelector('c-aareg-org-selector');
        expect(selector).not.toBeNull();
        expect(selector.selected).toBe('910000001');
        await expect(element).toBeAccessible();
    });

    it('shows every panel for full access in a fixed order', async () => {
        decide.mockResolvedValueOnce(granted(['SUPPORT', 'MESSAGES', 'APPLICATION', 'AGREEMENTS']));
        const element = await mount('Employer', { org: '910000001' });

        expect(decide).toHaveBeenCalledWith({ roleKey: 'Employer', organizationNumber: '910000001' });
        expect(panelKeys(element)).toEqual(['new-application', 'my-applications', 'agreements', 'support', 'messages']);
    });

    it('ignores an organization number that is not nine digits', async () => {
        decide.mockResolvedValueOnce(denied('invalid-context'));
        await mount('Employer', { org: '91000000x' });

        expect(decide).toHaveBeenCalledWith({ roleKey: 'Employer', organizationNumber: undefined });
    });

    it('stays on the selector with a message when the chosen organization is denied', async () => {
        decide.mockResolvedValueOnce(denied('invalid-context')).mockResolvedValueOnce(denied('no-access'));
        const element = await mount();
        const statusRegions = [...element.shadowRoot.querySelectorAll('[role="status"]')];
        await choose(element, '910000001');

        const warning = byId(element, 'message');
        expect(warning.textContent).toContain('Du har ikke tilgang');
        expect(statusRegions).toContain(warning.closest('[role="status"]'));
        expect(getNavigateCalls()).toEqual([]);
    });

    it('sends a denied direct link home with a fixed message', async () => {
        decide.mockResolvedValueOnce(denied('no-access'));
        await mount('Employer', { org: '910000002' });

        expect(getNavigateCalls()).toEqual([
            { type: 'comm__namedPage', attributes: { name: 'Home' }, state: { c__message: 'no-access' } }
        ]);
    });

    it('asks a partner which organization they act for', async () => {
        decide.mockResolvedValueOnce(denied('invalid-context'));
        const element = await mount('Partner');

        expect(element.shadowRoot.querySelector('c-aareg-org-selector').label).toBe(
            'Hvilken virksomhet handler du for?'
        );
        expect(byId(element, 'role-bar').textContent).toContain('Rolle: Samarbeidspartner / fullmektig');
    });

    it('sends an inactive role home', async () => {
        decide.mockResolvedValueOnce(denied('role-not-active'));
        await mount('Partner');

        expect(getNavigateCalls()[0].state).toEqual({ c__message: 'role-not-active' });
    });

    it('announces an access-check failure after loading', async () => {
        let rejectDecision;
        decide.mockReturnValueOnce(
            new Promise((resolve, reject) => {
                rejectDecision = reject;
            })
        );
        const element = await mount('Employer', { org: '910000001' });
        const alert = element.shadowRoot.querySelector('[role="alert"]');
        expect(alert).not.toBeNull();
        expect(alert.textContent).toBe('');

        rejectDecision(new Error('network'));
        await settle();

        const error = byId(element, 'technical-error');
        expect(error.textContent).toContain('Vi får ikke kontakt med Altinn');
        expect(error.closest('[role="alert"]')).toBe(alert);
        expect(byId(element, 'retry')).not.toBeNull();
    });

    it('offers a retry after a technical error', async () => {
        decide.mockRejectedValueOnce(new Error('network')).mockResolvedValueOnce(granted(['SUPPORT']));
        const element = await mount('Employer', { org: '910000001' });
        expect(byId(element, 'technical-error')).not.toBeNull();

        byId(element, 'retry').click();
        await settle();

        expect(decide).toHaveBeenLastCalledWith({ roleKey: 'Employer', organizationNumber: '910000001' });
        expect(panelKeys(element)).toEqual(['support']);
    });

    it('shows the profile and an outlook for a private person without services', async () => {
        decide.mockResolvedValueOnce({ outcome: 'GRANTED', contextType: 'Person', capabilities: [] });
        const element = await mount('Private');

        expect(panelKeys(element)).toEqual(['profile']);
        expect(byId(element, 'private-coming')).not.toBeNull();
        expect(byId(element, 'private-info')).not.toBeNull();
        expect(byId(element, 'organization-selector')).toBeNull();
        expect(getOrganizations).not.toHaveBeenCalled();
    });

    it.each(['Employer', 'Partner'])('does not carry a %s organization into a private role decision', async (role) => {
        rememberContext({ roleKey: role, organizationNumber: '910000001' });
        decide.mockResolvedValueOnce({ outcome: 'GRANTED', contextType: 'Person', capabilities: [] });

        const element = await mount('Private');

        expect(decide).toHaveBeenCalledWith({ roleKey: 'Private', organizationNumber: undefined });
        expect(readContext()).toEqual({ roleKey: 'Private' });
        expect(panelKeys(element)).toEqual(['profile']);
        expect(getOrganizations).not.toHaveBeenCalled();
    });

    it('does not offer private services when the access check fails', async () => {
        decide.mockResolvedValueOnce({ outcome: 'TECHNICAL_ERROR', contextType: 'Person' });

        const element = await mount('Private');

        expect(decide).toHaveBeenCalledWith({ roleKey: 'Private', organizationNumber: undefined });
        expect(byId(element, 'technical-error')).not.toBeNull();
        expect(byId(element, 'panels')).toBeNull();
        expect(getOrganizations).not.toHaveBeenCalled();
    });

    it('does not offer partner services when the access check fails', async () => {
        decide.mockResolvedValueOnce({ outcome: 'TECHNICAL_ERROR', contextType: 'Organization' });

        const element = await mount('Partner', { org: '910000001' });

        expect(decide).toHaveBeenCalledWith({ roleKey: 'Partner', organizationNumber: '910000001' });
        expect(byId(element, 'technical-error')).not.toBeNull();
        expect(byId(element, 'panels')).toBeNull();
        expect(getOrganizations).not.toHaveBeenCalled();
    });

    it('offers the support and messages entries when partner capabilities are granted', async () => {
        decide.mockResolvedValueOnce({
            outcome: 'GRANTED',
            roleKey: 'Partner',
            contextType: 'Organization',
            organizationNumber: '910000001',
            capabilities: ['SUPPORT', 'MESSAGES']
        });

        const element = await mount('Partner', { org: '910000001' });

        expect(decide).toHaveBeenCalledWith({ roleKey: 'Partner', organizationNumber: '910000001' });
        expect(panelKeys(element)).toEqual(['support', 'messages']);
        expect(readContext()).toEqual({
            roleKey: 'Partner',
            organizationNumber: '910000001',
            organizationName: 'Bedrift AS'
        });
    });

    it('does not offer new support when a partner has only the messages capability', async () => {
        decide.mockResolvedValueOnce({
            outcome: 'GRANTED',
            roleKey: 'Partner',
            contextType: 'Organization',
            organizationNumber: '910000001',
            capabilities: ['MESSAGES']
        });

        const element = await mount('Partner', { org: '910000001' });

        expect(panelKeys(element)).toEqual(['messages']);
    });

    it('removes partner services when access to the newly selected organization is denied', async () => {
        decide
            .mockResolvedValueOnce({
                outcome: 'GRANTED',
                roleKey: 'Partner',
                contextType: 'Organization',
                organizationNumber: '910000001',
                capabilities: ['SUPPORT', 'MESSAGES']
            })
            .mockResolvedValueOnce(denied('no-access'));
        const element = await mount('Partner', { org: '910000001' });
        expect(panelKeys(element)).toEqual(['support', 'messages']);

        await choose(element, '920000002');

        expect(decide).toHaveBeenLastCalledWith({ roleKey: 'Partner', organizationNumber: '920000002' });
        expect(byId(element, 'message').textContent).toContain('Du har ikke tilgang');
        expect(byId(element, 'panels')).toBeNull();
    });

    it('retries the newly selected partner organization after a technical error', async () => {
        decide
            .mockResolvedValueOnce({ ...granted(['SUPPORT']), roleKey: 'Partner' })
            .mockResolvedValueOnce({ outcome: 'TECHNICAL_ERROR', contextType: 'Organization' })
            .mockResolvedValueOnce({ ...granted(['MESSAGES'], '920000002'), roleKey: 'Partner' });
        const element = await mount('Partner', { org: '910000001' });

        await choose(element, '920000002');
        expect(byId(element, 'technical-error')).not.toBeNull();
        byId(element, 'retry').click();
        await settle();

        expect(decide).toHaveBeenLastCalledWith({ roleKey: 'Partner', organizationNumber: '920000002' });
        expect(panelKeys(element)).toEqual(['messages']);
        expect(readContext().organizationNumber).toBe('920000002');
    });

    it('does not restore partner services when an older organization check finishes after a denial', async () => {
        let resolveEarlierDecision;
        decide
            .mockResolvedValueOnce({
                ...granted(['SUPPORT', 'MESSAGES']),
                roleKey: 'Partner'
            })
            .mockReturnValueOnce(new Promise((resolve) => (resolveEarlierDecision = resolve)))
            .mockResolvedValueOnce(denied('no-access'));
        const element = await mount('Partner', { org: '910000001' });

        await choose(element, '920000002');
        await choose(element, '930000003');
        expect(byId(element, 'message')).not.toBeNull();

        resolveEarlierDecision({
            ...granted(['SUPPORT', 'MESSAGES'], '920000002'),
            roleKey: 'Partner'
        });
        await settle();

        expect(byId(element, 'message')).not.toBeNull();
        expect(byId(element, 'panels')).toBeNull();
        expect(readContext().organizationNumber).not.toBe('920000002');
    });

    it('keeps the private context after changing role during a partner access check', async () => {
        let resolveDecision;
        decide
            .mockResolvedValueOnce({ ...granted(['SUPPORT']), roleKey: 'Partner' })
            .mockReturnValueOnce(new Promise((resolve) => (resolveDecision = resolve)));
        const element = await mount('Partner', { org: '910000001' });

        await choose(element, '920000002');
        byId(element, 'change-role').click();
        rememberContext({ roleKey: 'Private' });
        resolveDecision({ ...granted(['SUPPORT'], '920000002'), roleKey: 'Partner' });
        await settle();

        expect(readContext()).toEqual({ roleKey: 'Private' });
    });

    it('keeps the private context when an earlier partner organization list finishes loading', async () => {
        let resolveOrganizations;
        decide.mockResolvedValueOnce({ ...granted(['SUPPORT']), roleKey: 'Partner' });
        getOrganizations.mockReturnValueOnce(new Promise((resolve) => (resolveOrganizations = resolve)));
        const element = await mount('Partner', { org: '910000001' });

        byId(element, 'change-role').click();
        rememberContext({ roleKey: 'Private' });
        resolveOrganizations(ORGANIZATIONS);
        await settle();

        expect(readContext()).toEqual({ roleKey: 'Private' });
    });

    it('rechecks the selected organization if the page reconnects during an access check', async () => {
        let resolveEarlierDecision;
        decide
            .mockResolvedValueOnce({ ...granted(['SUPPORT']), roleKey: 'Partner' })
            .mockReturnValueOnce(new Promise((resolve) => (resolveEarlierDecision = resolve)))
            .mockResolvedValueOnce({ ...granted(['MESSAGES'], '920000002'), roleKey: 'Partner' });
        const element = await mount('Partner', { org: '910000001' });

        await choose(element, '920000002');
        document.body.removeChild(element);
        document.body.appendChild(element);
        await settle();
        resolveEarlierDecision({ ...granted(['SUPPORT'], '920000002'), roleKey: 'Partner' });
        await settle();

        expect(decide).toHaveBeenLastCalledWith({ roleKey: 'Partner', organizationNumber: '920000002' });
        expect(panelKeys(element)).toEqual(['messages']);
    });

    it('preserves direct-link denial behavior after reconnecting during the initial check', async () => {
        let resolveEarlierDecision;
        decide
            .mockReturnValueOnce(new Promise((resolve) => (resolveEarlierDecision = resolve)))
            .mockResolvedValueOnce(denied('no-access'));
        const element = await mount('Partner', { org: '910000001' });

        document.body.removeChild(element);
        document.body.appendChild(element);
        await settle();
        resolveEarlierDecision({ ...granted(['SUPPORT']), roleKey: 'Partner' });
        await settle();

        expect(getNavigateCalls()).toEqual([
            { type: 'comm__namedPage', attributes: { name: 'Home' }, state: { c__message: 'no-access' } }
        ]);
        expect(byId(element, 'panels')).toBeNull();
    });

    it('remembers the role and the granted organization for the breadcrumb trail', async () => {
        decide.mockResolvedValueOnce(denied('invalid-context')).mockResolvedValueOnce(granted(['SUPPORT']));
        const element = await mount();
        expect(readContext()).toEqual({ roleKey: 'Employer' });

        await choose(element, '910000001');

        expect(readContext()).toEqual({
            roleKey: 'Employer',
            organizationNumber: '910000001',
            organizationName: 'Bedrift AS'
        });
    });

    it('keeps the organization chosen earlier in the session until the user changes it', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '910000001' });
        decide.mockResolvedValue(granted(['APPLICATION']));
        const element = await mount('Employer');

        expect(decide).toHaveBeenCalledWith({ roleKey: 'Employer', organizationNumber: '910000001' });
        expect(element.shadowRoot.querySelector('c-aareg-org-selector').selected).toBe('910000001');
    });

    it('does not reuse an organization remembered for another role', async () => {
        rememberContext({ roleKey: 'Partner', organizationNumber: '910000001' });
        decide.mockResolvedValue(denied('invalid-context'));
        await mount('Employer');

        expect(decide).toHaveBeenCalledWith({ roleKey: 'Employer', organizationNumber: undefined });
    });

    it('forgets the context when the user changes role', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '910000001' });
        decide.mockResolvedValueOnce(granted(['SUPPORT']));
        const element = await mount('Employer', { org: '910000001' });

        byId(element, 'change-role').click();

        expect(readContext()).toEqual({});
        expect(getNavigateCalls()).toEqual([{ type: 'comm__namedPage', attributes: { name: 'Home' }, state: {} }]);
    });

    it('loads the Aksel styles for the portal page', async () => {
        loadAkselStyles.mockClear();
        decide.mockResolvedValue(granted(['APPLICATION']));
        getOrganizations.mockResolvedValue(ORGANIZATIONS);
        await mount();

        expect(loadAkselStyles).toHaveBeenCalled();
    });

    it.each([
        ['is off', () => Promise.resolve(false)],
        ['cannot be read', () => Promise.reject(new Error('offline'))]
    ])('does not load the Aksel styles when the portal flag %s', async (_case, portal) => {
        loadAkselStyles.mockClear();
        getPortalEnabled.mockImplementationOnce(portal);
        decide.mockResolvedValue(granted(['APPLICATION']));
        getOrganizations.mockResolvedValue(ORGANIZATIONS);
        await mount();

        expect(loadAkselStyles).not.toHaveBeenCalled();
    });
});
