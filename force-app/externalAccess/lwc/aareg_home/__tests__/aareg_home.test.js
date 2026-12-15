import { createElement } from 'lwc';
import Aareg_home from 'c/aareg_home';
import getOrganizationsWithRoles from '@salesforce/apex/AAREG_HomeController.getOrganizationsWithRoles';
import refreshOrganizationsWithRoles from '@salesforce/apex/AAREG_HomeController.refreshOrganizationsWithRoles';
import getLastUsersLastUsedOrganization from '@salesforce/apex/AAREG_HomeController.getLastUsersLastUsedOrganization';
import checkAndShareIfAuthorized from '@salesforce/apex/AAREG_HomeController.checkAndShareIfAuthorized';
import updateLastUsedOrganization from '@salesforce/apex/AAREG_HomeController.updateLastUsedOrganization';
import getUsersThreads from '@salesforce/apex/AAREG_MyThreadsController.getUsersThreads';
import { refreshApex } from '@salesforce/apex';
import getContactModelSettings from '@salesforce/apex/AAREG_ContactModelPortalController.getSettings';

jest.mock('@salesforce/user/Id', () => ({ default: 'test-user' }), { virtual: true });
jest.mock('@salesforce/apex/AAREG_HomeController.refreshOrganizationsWithRoles', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock(
    '@salesforce/label/c.AAREG_No_Organizations_Title',
    () => ({ default: 'Ingen virksomheter er tilgjengelige' }),
    { virtual: true }
);
jest.mock(
    '@salesforce/label/c.AAREG_No_Organizations_Description',
    () => ({
        default:
            'Vi finner ingen virksomheter du kan representere på denne siden. Du må velge en virksomhet før du kan bruke søknader, avtaler og brukerstøtte.'
    }),
    { virtual: true }
);
jest.mock(
    '@salesforce/label/c.AAREG_No_Organizations_Guidance',
    () => ({
        default:
            'Prøv «Oppdater organisasjoner» for å hente listen på nytt. Hvis du forventer å se en virksomhet, be den som administrerer tilganger i virksomheten om å kontrollere tilgangen din i Altinn.'
    }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/AAREG_HomeController.getOrganizationsWithRoles',
    () => {
        const { createApexTestWireAdapter } = jest.requireActual('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/AAREG_HomeController.getLastUsersLastUsedOrganization', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_HomeController.updateLastUsedOrganization', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_HomeController.checkAndShareIfAuthorized', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock(
    '@salesforce/apex/AAREG_MyThreadsController.getUsersThreads',
    () => {
        const { createApexTestWireAdapter } = jest.requireActual('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/AAREG_ContactModelPortalController.getSettings', () => ({ default: jest.fn() }), {
    virtual: true
});
const organizationsAdapter = getOrganizationsWithRoles;
const threadsAdapter = getUsersThreads;

const initialOrganizations = {
    success: true,
    altinnVersion: 'v3',
    organizations: [{ type: 'Organization', unitType: 'AS', organizationNumber: '111111111', name: 'Organization A' }]
};

const refreshedOrganizations = {
    ...initialOrganizations,
    organizations: [
        ...initialOrganizations.organizations,
        { type: 'Organization', unitType: 'AS', organizationNumber: '222222222', name: 'Organization B' }
    ]
};

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

async function createHome() {
    const element = createElement('c-aareg_home', { is: Aareg_home });
    document.body.appendChild(element);
    await flushPromises();
    threadsAdapter.emit([]);
    return element;
}

async function initializeHome() {
    const element = await createHome();
    organizationsAdapter.emit(initialOrganizations);
    await flushPromises();
    await flushPromises();
    return element;
}

describe('c-aareg-home', () => {
    afterEach(() => {
        document.body.innerHTML = '';
        jest.clearAllMocks();
        jest.restoreAllMocks();
    });

    it.each(['111111111', '222222222'])(
        'keeps the selected organization first and the rest alphabetical after changing from %s',
        async (savedOrganization) => {
            getLastUsersLastUsedOrganization.mockResolvedValue(savedOrganization);
            updateLastUsedOrganization.mockResolvedValue();
            checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });
            const organizations = {
                ...initialOrganizations,
                organizations: [
                    {
                        type: 'Organization',
                        unitType: 'AS',
                        organizationNumber: '333333333',
                        name: 'Organization C'
                    },
                    ...refreshedOrganizations.organizations.slice().reverse()
                ]
            };
            const element = await createHome();
            organizationsAdapter.emit(organizations);
            await flushPromises();
            await flushPromises();

            const optionValues = () =>
                Array.from(element.shadowRoot.querySelectorAll('.organization-select option')).map(
                    (option) => option.value
                );
            expect(optionValues()).toEqual([
                '',
                savedOrganization,
                ...['111111111', '222222222', '333333333'].filter((value) => value !== savedOrganization)
            ]);

            for (const selectedOrganization of ['333333333', '111111111', '222222222', '333333333']) {
                const select = element.shadowRoot.querySelector('.organization-select');
                select.value = selectedOrganization;
                select.dispatchEvent(new CustomEvent('change'));
                await flushPromises();
                await flushPromises();

                expect(optionValues()).toEqual([
                    '',
                    selectedOrganization,
                    ...['111111111', '222222222', '333333333'].filter((value) => value !== selectedOrganization)
                ]);
                expect(element.shadowRoot.querySelector('.organization-select').value).toBe(selectedOrganization);
                expect(checkAndShareIfAuthorized).toHaveBeenLastCalledWith({
                    userId: 'test-user',
                    orgNumber: selectedOrganization
                });
            }

            getLastUsersLastUsedOrganization.mockResolvedValue('333333333');
            refreshOrganizationsWithRoles.mockResolvedValueOnce(organizations);
            element.shadowRoot.querySelector('[data-id="refresh-organizations"]').click();
            await flushPromises();
            await flushPromises();
            expect(optionValues()).toEqual(['', '333333333', '111111111', '222222222']);
            expect(element.shadowRoot.querySelector('.organization-select').value).toBe('333333333');
        }
    );

    it('refreshes organizations and rechecks the selected organization', async () => {
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized
            .mockResolvedValueOnce({ hasAccess: true, hasApplicationAccess: true })
            .mockResolvedValueOnce({ hasAccess: false, hasApplicationAccess: false });
        refreshOrganizationsWithRoles.mockResolvedValue(refreshedOrganizations);
        const element = await initializeHome();

        const refreshButton = element.shadowRoot.querySelector('[data-id="refresh-organizations"]');
        expect(refreshButton).not.toBeNull();
        expect(element.shadowRoot.querySelector('.inner-container')).not.toBeNull();
        expect(element.shadowRoot.querySelector('.organization-select').value).toBe('111111111');

        refreshButton.dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        await flushPromises();
        await flushPromises();

        expect(refreshOrganizationsWithRoles).toHaveBeenCalledTimes(1);
        expect(refreshOrganizationsWithRoles).toHaveBeenCalledWith({ userId: 'test-user' });
        expect(refreshApex).not.toHaveBeenCalled();
        expect(getLastUsersLastUsedOrganization).toHaveBeenCalledTimes(2);
        expect(checkAndShareIfAuthorized).toHaveBeenCalledTimes(2);
        expect(
            Array.from(element.shadowRoot.querySelectorAll('.organization-select option')).some(
                (option) => option.value === '222222222'
            )
        ).toBe(true);
        expect(element.shadowRoot.querySelector('c-aareg_missing-access')).not.toBeNull();
    });

    it('clears access and does not recheck when the selected organization is no longer available', async () => {
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });
        refreshOrganizationsWithRoles.mockResolvedValue({
            ...initialOrganizations,
            organizations: [{ ...initialOrganizations.organizations[0], unitType: 'BEDR' }]
        });
        const element = await initializeHome();

        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        await flushPromises();

        expect(checkAndShareIfAuthorized).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('c-aareg_missing-access')).toBeNull();
    });

    it('clears access and displays an error when refreshing organizations fails', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });
        refreshOrganizationsWithRoles.mockRejectedValue(new Error('refresh failed'));
        const element = await initializeHome();

        const refreshButton = element.shadowRoot.querySelector('[data-id="refresh-organizations"]');
        expect(refreshButton.variant).toBe('neutral');
        expect(refreshButton.iconName).toBe('utility:refresh');
        refreshButton.dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        await flushPromises();

        expect(checkAndShareIfAuthorized).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('.error-message')).not.toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="refresh-organizations"]')).not.toBeNull();
        expect(element.shadowRoot.querySelector('.organization-select')).toBeNull();
        expect(element.shadowRoot.querySelector('c-aareg_missing-access')).toBeNull();
    });

    it('shows an explicit empty state when refresh succeeds without organizations', async () => {
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });
        refreshOrganizationsWithRoles.mockResolvedValue({ ...initialOrganizations, organizations: [] });
        const element = await initializeHome();

        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        await flushPromises();

        const emptyState = element.shadowRoot.querySelector('[data-id="organization-empty-state"]');
        expect(emptyState).not.toBeNull();
        expect(emptyState.getAttribute('role')).toBe('status');
        expect(emptyState.querySelector('h2').textContent).toBe('Ingen virksomheter er tilgjengelige');
        expect(emptyState.querySelector('.mangler-tilgang-bakgrunn')).not.toBeNull();
        expect(emptyState.querySelector('h2').classList.contains('typo-innholdstittel')).toBe(true);
        expect(emptyState.querySelectorAll('.missing-access-subtitle')).toHaveLength(2);
        expect(emptyState.textContent).toContain('Du må velge en virksomhet før du kan bruke søknader');
        expect(emptyState.textContent).toContain('Prøv «Oppdater organisasjoner»');
        expect(emptyState.textContent).toContain('Hvis du forventer å se en virksomhet');
        expect(element.shadowRoot.querySelector('.organization-select')).toBeNull();
        expect(element.shadowRoot.querySelector('.inner-container')).toBeNull();
        expect(element.shadowRoot.querySelector('.error-message')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="refresh-organizations"]')).not.toBeNull();
        expect(element.shadowRoot.querySelector('c-aareg_missing-access')).toBeNull();

        refreshOrganizationsWithRoles.mockResolvedValueOnce(initialOrganizations);
        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').click();
        await flushPromises();
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-id="organization-empty-state"]')).toBeNull();
        expect(element.shadowRoot.querySelector('.organization-select').value).toBe('111111111');
        expect(element.shadowRoot.querySelector('.inner-container')).not.toBeNull();
    });

    it('requires an explicit selection when the saved organization disappears, then grants support for B', async () => {
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized
            .mockResolvedValueOnce({ hasAccess: true, hasApplicationAccess: true })
            .mockResolvedValueOnce({ hasAccess: true, hasApplicationAccess: false });
        updateLastUsedOrganization.mockResolvedValue();
        refreshOrganizationsWithRoles.mockResolvedValue({
            ...initialOrganizations,
            organizations: [refreshedOrganizations.organizations[1]]
        });
        const element = await initializeHome();
        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').click();
        await flushPromises();
        await flushPromises();

        const select = element.shadowRoot.querySelector('.organization-select');
        expect(select.value).toBe('');
        expect(element.shadowRoot.querySelector('.inner-container')).toBeNull();
        expect(checkAndShareIfAuthorized).toHaveBeenCalledTimes(1);
        select.value = '222222222';
        select.dispatchEvent(new CustomEvent('change'));
        await flushPromises();
        await flushPromises();

        expect(element.shadowRoot.querySelector('.organization-select').value).toBe('222222222');
        expect(updateLastUsedOrganization).toHaveBeenCalledWith({
            userId: 'test-user',
            organizationNumber: '222222222'
        });
        expect(checkAndShareIfAuthorized).toHaveBeenLastCalledWith({
            userId: 'test-user',
            orgNumber: '222222222'
        });
        const panels = Array.from(element.shadowRoot.querySelectorAll('c-link-panel'));
        expect(panels.some((panel) => panel.title === 'Brukerstøtte vedrørende Aa-registeret')).toBe(true);
        expect(panels.some((panel) => panel.title === 'Ny søknad')).toBe(false);
    });

    it('keeps response-level refresh failures visible until a fresh request succeeds', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });
        const element = await initializeHome();
        refreshOrganizationsWithRoles.mockResolvedValue({
            success: false,
            altinnVersion: 'v3',
            errorMessage: 'Synthetic failure'
        });
        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').click();
        await flushPromises();
        await flushPromises();
        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').click();
        await flushPromises();
        await flushPromises();

        expect(element.shadowRoot.querySelector('.error-message')).not.toBeNull();
        expect(element.shadowRoot.querySelector('.organization-select')).toBeNull();
        expect(element.shadowRoot.querySelector('c-aareg_missing-access')).toBeNull();
        expect(checkAndShareIfAuthorized).toHaveBeenCalledTimes(1);

        refreshOrganizationsWithRoles.mockResolvedValueOnce(initialOrganizations);
        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').click();
        await flushPromises();
        await flushPromises();
        expect(element.shadowRoot.querySelector('.error-message')).toBeNull();
        expect(element.shadowRoot.querySelector('.organization-select').value).toBe('111111111');
        expect(element.shadowRoot.querySelector('.inner-container')).not.toBeNull();
    });

    it('recovers from repeated refresh exceptions when a fresh request returns the original organizations', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });
        const element = await initializeHome();
        refreshOrganizationsWithRoles.mockRejectedValue(new Error('Synthetic refresh rejection'));
        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').click();
        await flushPromises();
        await flushPromises();
        expect(element.shadowRoot.querySelector('.error-message')).not.toBeNull();
        expect(element.shadowRoot.querySelector('.organization-select')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="organization-empty-state"]')).toBeNull();
        expect(element.shadowRoot.querySelector('c-aareg_missing-access')).toBeNull();

        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').click();
        await flushPromises();
        await flushPromises();
        expect(element.shadowRoot.querySelector('.error-message')).not.toBeNull();
        expect(element.shadowRoot.querySelector('.organization-select')).toBeNull();
        expect(checkAndShareIfAuthorized).toHaveBeenCalledTimes(1);

        refreshOrganizationsWithRoles.mockResolvedValueOnce(initialOrganizations);
        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').click();
        await flushPromises();
        await flushPromises();
        expect(element.shadowRoot.querySelector('.error-message')).toBeNull();
        expect(element.shadowRoot.querySelector('.organization-select').value).toBe('111111111');
        expect(element.shadowRoot.querySelector('.inner-container')).not.toBeNull();
        organizationsAdapter.error({ message: 'Late cached wire exception' }, 500);
        await flushPromises();
        expect(element.shadowRoot.querySelector('.organization-select').value).toBe('111111111');
        expect(element.shadowRoot.querySelector('.error-message')).toBeNull();
        expect(checkAndShareIfAuthorized).toHaveBeenLastCalledWith({
            userId: 'test-user',
            orgNumber: '111111111'
        });
    });

    it('requests fresh organizations after an initial wire exception without refreshing the failed wire', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });
        refreshApex.mockRejectedValueOnce(new Error('Cached wire exception'));
        refreshOrganizationsWithRoles.mockResolvedValueOnce(refreshedOrganizations);
        const element = await createHome();
        organizationsAdapter.error({ message: 'Synthetic organization exception' }, 500);
        await flushPromises();
        await flushPromises();
        expect(element.shadowRoot.querySelector('.organization-select')).toBeNull();

        element.shadowRoot.querySelector('[data-id="refresh-organizations"]').click();
        await flushPromises();
        await flushPromises();
        expect(refreshOrganizationsWithRoles).toHaveBeenCalledWith({ userId: 'test-user' });
        expect(refreshApex).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('.error-message')).toBeNull();
        expect(element.shadowRoot.querySelector('.organization-select').value).toBe('111111111');
        expect(element.shadowRoot.querySelector('.inner-container')).not.toBeNull();
    });

    it('shows a selection failure without granting access or calling the rights endpoint', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });
        updateLastUsedOrganization.mockRejectedValueOnce(new Error('Synthetic selection failure'));
        const element = await initializeHome();
        const select = element.shadowRoot.querySelector('.organization-select');
        select.value = '111111111';
        select.dispatchEvent(new CustomEvent('change'));
        await flushPromises();
        await flushPromises();
        expect(element.shadowRoot.querySelector('.error-message')).not.toBeNull();
        expect(element.shadowRoot.querySelector('.inner-container')).toBeNull();
        expect(element.shadowRoot.querySelector('c-aareg_missing-access')).toBeNull();
        expect(checkAndShareIfAuthorized).toHaveBeenCalledTimes(1);
    });

    it('does not call Apex with the placeholder selection or show a rights denial for a lookup failure', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });
        updateLastUsedOrganization.mockResolvedValue();
        const element = await initializeHome();
        let select = element.shadowRoot.querySelector('.organization-select');
        select.value = '';
        select.dispatchEvent(new CustomEvent('change'));
        await flushPromises();
        await flushPromises();
        expect(updateLastUsedOrganization).not.toHaveBeenCalled();
        expect(checkAndShareIfAuthorized).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('.error-message')).toBeNull();

        checkAndShareIfAuthorized.mockRejectedValueOnce(new Error('Synthetic rights failure'));
        select = element.shadowRoot.querySelector('.organization-select');
        select.value = '111111111';
        select.dispatchEvent(new CustomEvent('change'));
        await flushPromises();
        await flushPromises();
        expect(element.shadowRoot.querySelector('.error-message')).not.toBeNull();
        expect(element.shadowRoot.querySelector('c-aareg_missing-access')).toBeNull();
    });

    it('does not start a second refresh while the first refresh is pending', async () => {
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });
        let completeRefresh;
        refreshOrganizationsWithRoles.mockImplementation(
            () =>
                new Promise((resolve) => {
                    completeRefresh = resolve;
                })
        );
        const element = await initializeHome();
        const refreshButton = element.shadowRoot.querySelector('[data-id="refresh-organizations"]');

        refreshButton.dispatchEvent(new CustomEvent('click'));
        refreshButton.dispatchEvent(new CustomEvent('click'));
        expect(refreshOrganizationsWithRoles).toHaveBeenCalledTimes(1);

        completeRefresh(initialOrganizations);
        await flushPromises();
        await flushPromises();

        expect(getLastUsersLastUsedOrganization).toHaveBeenCalledTimes(2);
    });

    it('does not check a saved organization when the initial organization fetch fails', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
        const element = await createHome();

        organizationsAdapter.error({ message: 'organization fetch failed' }, 500);
        await flushPromises();
        await flushPromises();

        expect(getLastUsersLastUsedOrganization).not.toHaveBeenCalled();
        expect(checkAndShareIfAuthorized).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('.error-message')).not.toBeNull();
    });

    describe('Min profil', () => {
        const profilePanel = (element) =>
            [...element.shadowRoot.querySelectorAll('c-link-panel')].find(
                (panel) => panel.relativePath === 'Min_Profil__c'
            );

        it('links to the profile before any organization is selected when the profile is on', async () => {
            getContactModelSettings.mockResolvedValue({ profile: true });
            getLastUsersLastUsedOrganization.mockResolvedValue(null);

            const element = await initializeHome();

            const panel = profilePanel(element);
            expect(panel).toBeTruthy();
            expect(panel.title).toBe('Min profil');
        });

        it.each([
            ['the profile is off', () => getContactModelSettings.mockResolvedValue({ profile: false })],
            ['the settings cannot be read', () => getContactModelSettings.mockRejectedValue(new Error('offline'))]
        ])('hides the profile link when %s', async (_, arrange) => {
            arrange();
            getLastUsersLastUsedOrganization.mockResolvedValue(null);

            const element = await initializeHome();

            expect(profilePanel(element)).toBeUndefined();
        });

        it('keeps the production organization selector when all contact-model settings are off', async () => {
            getContactModelSettings.mockResolvedValue({
                orgSelector: false,
                profile: false,
                contextAddress: false
            });
            getLastUsersLastUsedOrganization.mockResolvedValue('111111111');
            checkAndShareIfAuthorized.mockResolvedValue({ hasAccess: true, hasApplicationAccess: true });

            const element = await initializeHome();

            expect(element.shadowRoot.querySelector('.organization-select')).not.toBeNull();
            expect(profilePanel(element)).toBeUndefined();
        });
    });
});
