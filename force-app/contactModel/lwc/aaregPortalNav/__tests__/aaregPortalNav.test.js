import { createElement } from 'lwc';
import AaregPortalNav from 'c/aaregPortalNav';
import Aareg_mainBanner from 'c/aareg_mainBanner';
import Aareg_breadcrumbs from 'c/aareg_breadcrumbs';
import { CurrentPageReference, getNavigateCalls, resetNavigateCalls } from 'lightning/navigation';
import getPortal from '@salesforce/apex/AAREG_EntryPortalController.getPortal';
import { rememberContext } from 'c/aaregPortalContext';
import { loadAkselStyles } from 'c/aaregAkselStyles';

jest.mock('@salesforce/apex/AAREG_EntryPortalController.getPortal', () => ({ default: jest.fn() }), { virtual: true });

jest.mock('c/aaregAkselStyles', () => ({ loadAkselStyles: jest.fn() }));

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

async function render(path) {
    window.history.pushState({}, '', path);
    const element = createElement('c-aareg-portal-nav', { is: AaregPortalNav });
    document.body.appendChild(element);
    await flush();
    CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'x' }, state: {} });
    await flush();
    return element;
}

describe('c-aareg-portal-nav', () => {
    beforeEach(() => {
        window.sessionStorage.clear();
        resetNavigateCalls();
        getPortal.mockResolvedValue({ enabled: true, roles: [] });
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        getPortal.mockReset();
    });

    it('renders the breadcrumb trail with the current page marked', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '889640782' });
        const element = await render('/s/mine-soknader');

        const nav = element.shadowRoot.querySelector('nav');
        expect(nav.getAttribute('aria-label')).toBe('Brødsmulesti');
        const links = [...nav.querySelectorAll('ol a')].map((anchor) => anchor.textContent.trim());
        expect(links).toEqual(['Forside', 'Arbeidsgiver']);
        expect(nav.querySelector('[aria-current="page"]').textContent.trim()).toBe('Mine søknader');
        expect(element.shadowRoot.querySelector('[data-id="back"]').textContent).toContain('Tilbake til Arbeidsgiver');
    });

    it('navigates within the site and keeps the organization on the role page', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '889640782' });
        const element = await render('/s/mine-avtaler');

        element.shadowRoot.querySelector('[data-id="back"]').click();

        expect(getNavigateCalls()).toEqual([
            { type: 'comm__namedPage', attributes: { name: 'Arbeidsgiver__c' }, state: { org: '889640782' } }
        ]);
    });

    it('leads from a message back through Mine meldinger to the role page', async () => {
        rememberContext({ roleKey: 'Partner', organizationNumber: '889640782' });
        const element = await render('/s/thread/a0X000000000001AAA/melding');

        const nav = element.shadowRoot.querySelector('nav');
        const links = [...nav.querySelectorAll('ol a')].map((anchor) => anchor.textContent.trim());
        expect(links).toEqual(['Forside', 'Samarbeidspartner / fullmektig', 'Mine meldinger']);
        expect(nav.querySelector('[aria-current="page"]').textContent.trim()).toBe('Melding');
        expect(element.shadowRoot.querySelector('[data-id="back"]').textContent).toContain(
            'Tilbake til Mine meldinger'
        );
    });

    it('shows the active organization on every sub-page with a way to change it', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '889640782' });
        getPortal.mockResolvedValue({
            enabled: true,
            roles: [],
            organization: { organizationNumber: '910000001', name: 'Bedrift AS' }
        });
        const element = await render('/s/mine-soknader');

        const bar = element.shadowRoot.querySelector('[data-id="context"]');
        expect(bar.textContent).toContain('Arbeidsgiver');
        expect(bar.textContent).toContain('Bedrift AS');
        expect(bar.textContent).toContain('910 000 001');
        const change = element.shadowRoot.querySelector('[data-id="change-organization"]');
        expect(change.textContent).toContain('Bytt virksomhet');
        change.click();
        expect(getNavigateCalls()).toEqual([
            { type: 'comm__namedPage', attributes: { name: 'Arbeidsgiver__c' }, state: { org: '910000001' } }
        ]);
    });

    it('refreshes the organization on navigation and ignores the earlier page response', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '910000001' });
        const resolveRequests = [];
        getPortal.mockImplementation(() => new Promise((resolve) => resolveRequests.push(resolve)));
        window.history.pushState({}, '', '/s/mine-soknader');
        const element = createElement('c-aareg-portal-nav', { is: AaregPortalNav });
        document.body.appendChild(element);
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'Old' }, state: {} });
        await flush();

        window.history.pushState({}, '', '/s/mine-avtaler');
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'New' }, state: {} });
        await flush();
        const requestsAfterNavigation = getPortal.mock.calls.length;
        resolveRequests[2]({ enabled: true });
        resolveRequests[3]({
            enabled: true,
            organization: { organizationNumber: '910000002', name: 'Ny bedrift' }
        });
        await flush();
        resolveRequests[0]({ enabled: true });
        resolveRequests[1]({
            enabled: true,
            organization: { organizationNumber: '910000001', name: 'Gammal bedrift' }
        });
        await flush();

        expect(requestsAfterNavigation).toBe(4);
        expect(element.shadowRoot.querySelector('[data-id="context"]').textContent).toContain('Ny bedrift');
        expect(element.shadowRoot.querySelector('[data-id="context"]').textContent).not.toContain('Gammal bedrift');
    });

    it('does not show the old organization while the new page is loading', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '910000001' });
        let resolveNewPage;
        getPortal
            .mockResolvedValueOnce({ enabled: true })
            .mockResolvedValueOnce({ enabled: true, organization: { organizationNumber: '910000001', name: 'Førre' } })
            .mockResolvedValueOnce({ enabled: true })
            .mockImplementationOnce(() => new Promise((resolve) => (resolveNewPage = resolve)));
        const element = await render('/s/mine-soknader');
        expect(element.shadowRoot.querySelector('[data-id="context"]').textContent).toContain('Førre');

        window.history.pushState({}, '', '/s/mine-avtaler');
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'New' }, state: {} });
        await flush();
        const contextWhileWaiting = element.shadowRoot.querySelector('[data-id="context"]');
        resolveNewPage({ enabled: true, organization: { organizationNumber: '910000002', name: 'Ny' } });
        await flush();

        expect(contextWhileWaiting).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="context"]').textContent).toContain('Ny');
    });

    it('refreshes the organization when the page reference changes before the URL', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '910000001' });
        getPortal
            .mockResolvedValueOnce({ enabled: true })
            .mockResolvedValueOnce({ enabled: true, organization: { organizationNumber: '910000001', name: 'Førre' } })
            .mockResolvedValueOnce({ enabled: true })
            .mockResolvedValueOnce({ enabled: true, organization: { organizationNumber: '910000002', name: 'Ny' } });
        const element = await render('/s/mine-soknader');
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'New' }, state: {} });
        await flush();

        expect(getPortal).toHaveBeenCalledTimes(4);
        expect(element.shadowRoot.querySelector('[data-id="context"]').textContent).toContain('Ny');
    });

    it('reads organization separately from the shared flag-only request', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '910000001' });
        const resolveRequests = [];
        getPortal.mockImplementation(() => new Promise((resolve) => resolveRequests.push(resolve)));
        window.history.pushState({}, '', '/s/mine-soknader');
        const banner = createElement('c-aareg-main-banner', { is: Aareg_mainBanner });
        const element = createElement('c-aareg-portal-nav', { is: AaregPortalNav });
        document.body.appendChild(banner);
        document.body.appendChild(element);
        await flush();
        const callCount = getPortal.mock.calls.length;
        resolveRequests[0]({
            enabled: true,
            organization: { organizationNumber: '910000001', name: 'Flag response' }
        });
        if (resolveRequests[1]) {
            resolveRequests[1]({
                enabled: true,
                organization: { organizationNumber: '910000002', name: 'Fresh organization' }
            });
        }
        await flush();

        expect(callCount).toBe(2);
        expect(banner.shadowRoot.querySelector('.page-title')).not.toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="context"]').textContent).toContain('Fresh organization');
        expect(element.shadowRoot.querySelector('[data-id="context"]').textContent).not.toContain('Flag response');
    });

    it.each(['rejected', 'disabled'])(
        'shows an actionable error when the pilot is on but the separate navigation lookup is %s',
        async (failure) => {
            rememberContext({ roleKey: 'Employer', organizationNumber: '910000001' });
            getPortal.mockResolvedValueOnce({ enabled: true, roles: [] });
            if (failure === 'rejected') {
                getPortal.mockRejectedValueOnce(new Error('Navigation unavailable'));
            } else {
                getPortal.mockResolvedValueOnce({ enabled: false, roles: [] });
            }
            window.history.pushState({}, '', '/s/mine-soknader');
            const banner = createElement('c-aareg-main-banner', { is: Aareg_mainBanner });
            const legacy = createElement('c-aareg-breadcrumbs', { is: Aareg_breadcrumbs });
            const navigation = createElement('c-aareg-portal-nav', { is: AaregPortalNav });
            document.body.appendChild(banner);
            document.body.appendChild(legacy);
            document.body.appendChild(navigation);
            await flush();

            expect(legacy.shadowRoot.querySelector('nav')).toBeNull();
            expect(navigation.shadowRoot.querySelector('[data-id="context"]')).toBeNull();
            const error = navigation.shadowRoot.querySelector('[data-id="navigation-error"]');
            expect(error).not.toBeNull();
            expect(error.closest('[role="alert"]')).not.toBeNull();
            expect(error.textContent).toContain('Vi kunne ikke laste navigasjonen');
            const retry = error.querySelector('button');
            expect(retry.textContent.trim()).toBe('Prøv igjen');

            getPortal.mockResolvedValueOnce({ enabled: false });
            retry.click();
            await flush();
            const stillUnavailable = navigation.shadowRoot.querySelector('[data-id="navigation-error"]');
            expect(stillUnavailable).not.toBeNull();

            getPortal.mockResolvedValue({
                enabled: true,
                organization: { organizationNumber: '910000001', name: 'Bedrift' }
            });
            stillUnavailable.querySelector('button').click();
            await flush();
            expect(navigation.shadowRoot.querySelector('[data-id="navigation-error"]')).toBeNull();
            expect(navigation.shadowRoot.querySelector('nav')).not.toBeNull();
        }
    );

    it.each(['disabled', 'rejected'])(
        'keeps legacy navigation when the shared flag is %s and the separate lookup is on',
        async (flag) => {
            if (flag === 'disabled') {
                getPortal.mockResolvedValueOnce({ enabled: false });
            } else {
                getPortal.mockRejectedValueOnce(new Error('Flag unavailable'));
            }
            getPortal.mockResolvedValueOnce({ enabled: true });
            window.history.pushState({}, '', '/s/mine-soknader');
            const legacy = createElement('c-aareg-breadcrumbs', { is: Aareg_breadcrumbs });
            const navigation = createElement('c-aareg-portal-nav', { is: AaregPortalNav });
            document.body.appendChild(legacy);
            document.body.appendChild(navigation);
            await flush();

            expect(legacy.shadowRoot.querySelector('nav')).not.toBeNull();
            expect(navigation.shadowRoot.querySelector('nav')).toBeNull();
            expect(navigation.shadowRoot.querySelector('[data-id="navigation-error"]')).toBeNull();
        }
    );

    it('uses the name the user chose in the selector when it is for the same organization', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '910000001', organizationName: 'Bedrift' });
        getPortal.mockResolvedValue({
            enabled: true,
            roles: [],
            organization: { organizationNumber: '910000001', name: 'BEDRIFT AS AVD OSLO' }
        });
        const element = await render('/s/mine-soknader');

        const bar = element.shadowRoot.querySelector('[data-id="context"]');
        expect(bar.textContent).toContain('Bedrift');
        expect(bar.textContent).not.toContain('AVD OSLO');
    });

    it('tells a private person they act on their own behalf', async () => {
        rememberContext({ roleKey: 'Private' });
        getPortal.mockResolvedValue({
            enabled: true,
            roles: [],
            organization: { organizationNumber: '910000001', name: 'Bedrift AS' }
        });
        const element = await render('/s/min-profil');

        const bar = element.shadowRoot.querySelector('[data-id="context"]');
        expect(bar.textContent).toContain('egne vegne');
        expect(bar.textContent).not.toContain('Bedrift AS');
    });

    it('shows no context bar on the role page, which has its own selector', async () => {
        rememberContext({ roleKey: 'Employer', organizationNumber: '910000001' });
        getPortal.mockResolvedValue({
            enabled: true,
            roles: [],
            organization: { organizationNumber: '910000001', name: 'Bedrift AS' }
        });
        const element = await render('/s/arbeidsgiver');

        expect(element.shadowRoot.querySelector('[data-id="context"]')).toBeNull();
    });

    it('renders nothing when the new portal is switched off', async () => {
        getPortal.mockResolvedValue({ enabled: false, roles: [] });
        const element = await render('/s/mine-soknader');

        expect(element.shadowRoot.querySelector('nav')).toBeNull();
    });

    it('renders nothing on the home page', async () => {
        const element = await render('/s/');

        expect(element.shadowRoot.querySelector('nav')).toBeNull();
    });

    it('loads the Aksel styles only when the portal is on', async () => {
        loadAkselStyles.mockClear();
        getPortal.mockResolvedValue({ enabled: false, roles: [] });
        await render('/aaregisteret/s/off');
        await flush();
        expect(loadAkselStyles).not.toHaveBeenCalled();

        getPortal.mockResolvedValue({ enabled: true, roles: [] });
        await render('/aaregisteret/s/on');
        await flush();
        expect(loadAkselStyles).toHaveBeenCalled();
    });
});
