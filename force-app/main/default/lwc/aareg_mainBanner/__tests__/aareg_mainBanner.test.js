import { createElement } from 'lwc';
import Aareg_mainBanner from 'c/aareg_mainBanner';
import AaregLegacyBreadcrumbs from 'c/aaregLegacyBreadcrumbs';
import AaregBreadcrumbs from 'c/aareg_breadcrumbs';
import { CurrentPageReference } from 'lightning/navigation';
import getPortal from '@salesforce/apex/AAREG_EntryPortalController.getPortal';
import { loadAkselStyles } from 'c/aaregAkselStyles';

jest.mock('@salesforce/apex/AAREG_EntryPortalController.getPortal', () => ({ default: jest.fn() }), { virtual: true });

jest.mock('c/aaregAkselStyles', () => ({ loadAkselStyles: jest.fn() }));

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

async function render() {
    const element = createElement('c-aareg-main-banner', { is: Aareg_mainBanner });
    element.title = 'Aa-registeret - Mine Søknader';
    document.body.appendChild(element);
    await flush();
    return element;
}

describe('c-aareg-main-banner', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        getPortal.mockReset();
    });

    it('shares a pending flag request with legacy breadcrumbs without showing either while waiting', async () => {
        let resolvePortal;
        getPortal.mockReturnValue(new Promise((resolve) => (resolvePortal = resolve)));
        const banner = createElement('c-aareg-main-banner', { is: Aareg_mainBanner });
        const breadcrumbs = createElement('c-aareg-legacy-breadcrumbs', { is: AaregLegacyBreadcrumbs });
        const messageBreadcrumbs = createElement('c-aareg-breadcrumbs', { is: AaregBreadcrumbs });
        document.body.appendChild(banner);
        document.body.appendChild(breadcrumbs);
        document.body.appendChild(messageBreadcrumbs);
        await flush();
        const bannerWhileWaiting = banner.shadowRoot.querySelector('.pending');
        const breadcrumbsWhileWaiting = breadcrumbs.shadowRoot.querySelector('c-breadcrumbs');

        resolvePortal({ enabled: true, roles: [] });
        await flush();

        expect(getPortal).toHaveBeenCalledTimes(1);
        expect(bannerWhileWaiting).not.toBeNull();
        expect(breadcrumbsWhileWaiting).toBeNull();
        expect(banner.shadowRoot.querySelector('.page-title')).not.toBeNull();
        expect(breadcrumbs.shadowRoot.querySelector('c-breadcrumbs')).toBeNull();
        expect(messageBreadcrumbs.shadowRoot.querySelector('nav')).toBeNull();
    });

    it('does not reuse a completed flag request for a later component', async () => {
        getPortal.mockResolvedValueOnce({ enabled: false }).mockResolvedValueOnce({ enabled: true });
        const banner = await render();
        const breadcrumbs = createElement('c-aareg-legacy-breadcrumbs', { is: AaregLegacyBreadcrumbs });
        document.body.appendChild(breadcrumbs);
        await flush();

        expect(getPortal).toHaveBeenCalledTimes(2);
        expect(banner.shadowRoot.querySelector('.mainbanner')).not.toBeNull();
        expect(breadcrumbs.shadowRoot.querySelector('c-breadcrumbs')).toBeNull();
    });

    it('retries the flag request after a shared failure', async () => {
        let rejectPortal;
        getPortal
            .mockImplementationOnce(() => new Promise((resolve, reject) => (rejectPortal = reject)))
            .mockResolvedValueOnce({ enabled: true });
        const banner = createElement('c-aareg-main-banner', { is: Aareg_mainBanner });
        const legacy = createElement('c-aareg-legacy-breadcrumbs', { is: AaregLegacyBreadcrumbs });
        document.body.appendChild(banner);
        document.body.appendChild(legacy);
        await flush();
        rejectPortal(new Error('offline'));
        await flush();
        const breadcrumbs = createElement('c-aareg-breadcrumbs', { is: AaregBreadcrumbs });
        document.body.appendChild(breadcrumbs);
        await flush();

        expect(getPortal).toHaveBeenCalledTimes(2);
        expect(banner.shadowRoot.querySelector('.mainbanner')).not.toBeNull();
        expect(legacy.shadowRoot.querySelector('c-breadcrumbs')).not.toBeNull();
        expect(breadcrumbs.shadowRoot.querySelector('nav')).toBeNull();
    });

    it('starts a new request on navigation and keeps it while the previous page finishes', async () => {
        const resolveRequests = [];
        getPortal.mockImplementation(() => new Promise((resolve) => resolveRequests.push(resolve)));
        window.history.pushState({}, '', '/s/old-page');
        const oldBanner = createElement('c-aareg-main-banner', { is: Aareg_mainBanner });
        document.body.appendChild(oldBanner);
        await flush();

        window.history.pushState({}, '', '/s/new-page');
        const newBanner = createElement('c-aareg-main-banner', { is: Aareg_mainBanner });
        document.body.appendChild(newBanner);
        await flush();
        resolveRequests[0]({ enabled: false });
        await flush();
        const breadcrumbs = createElement('c-aareg-legacy-breadcrumbs', { is: AaregLegacyBreadcrumbs });
        document.body.appendChild(breadcrumbs);
        await flush();
        const requestsWhileWaiting = getPortal.mock.calls.length;
        resolveRequests[1]({ enabled: true });
        await flush();

        expect(requestsWhileWaiting).toBe(2);
        expect(oldBanner.shadowRoot.querySelector('.page-title')).not.toBeNull();
        expect(newBanner.shadowRoot.querySelector('.page-title')).not.toBeNull();
        expect(breadcrumbs.shadowRoot.querySelector('c-breadcrumbs')).toBeNull();
    });

    it('refreshes a mounted banner on navigation and ignores the earlier page response', async () => {
        const resolveRequests = [];
        getPortal.mockImplementation(() => new Promise((resolve) => resolveRequests.push(resolve)));
        window.history.pushState({}, '', '/s/old-page');
        const banner = createElement('c-aareg-main-banner', { is: Aareg_mainBanner });
        document.body.appendChild(banner);
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'Old' }, state: {} });
        await flush();

        window.history.pushState({}, '', '/s/new-page');
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'New' }, state: {} });
        await flush();
        const requestsAfterNavigation = getPortal.mock.calls.length;
        if (resolveRequests[1]) {
            resolveRequests[1]({ enabled: true });
            await flush();
        }
        resolveRequests[0]({ enabled: false });
        await flush();

        expect(requestsAfterNavigation).toBe(2);
        expect(banner.shadowRoot.querySelector('.page-title')).not.toBeNull();
        expect(banner.shadowRoot.querySelector('.mainbanner')).toBeNull();
    });

    it('refreshes when the page reference changes before the browser URL', async () => {
        const resolveRequests = [];
        getPortal.mockImplementation(() => new Promise((resolve) => resolveRequests.push(resolve)));
        window.history.pushState({}, '', '/s/old-page');
        const banner = createElement('c-aareg-main-banner', { is: Aareg_mainBanner });
        document.body.appendChild(banner);
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'Old' }, state: {} });
        await flush();
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'New' }, state: {} });
        await flush();
        const requestsAfterNavigation = getPortal.mock.calls.length;
        if (resolveRequests[1]) {
            resolveRequests[1]({ enabled: true });
            await flush();
        }
        resolveRequests[0]({ enabled: false });
        await flush();

        expect(requestsAfterNavigation).toBe(2);
        expect(banner.shadowRoot.querySelector('.page-title')).not.toBeNull();
    });

    it('hides and refreshes both legacy trails while navigating', async () => {
        let resolveNewPage;
        getPortal
            .mockResolvedValueOnce({ enabled: false })
            .mockImplementationOnce(() => new Promise((resolve) => (resolveNewPage = resolve)));
        window.history.pushState({}, '', '/s/old-page');
        const breadcrumbs = createElement('c-aareg-legacy-breadcrumbs', { is: AaregLegacyBreadcrumbs });
        const messageBreadcrumbs = createElement('c-aareg-breadcrumbs', { is: AaregBreadcrumbs });
        document.body.appendChild(breadcrumbs);
        document.body.appendChild(messageBreadcrumbs);
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'Old' }, state: {} });
        await flush();
        const previousLegacy = breadcrumbs.shadowRoot.querySelector('c-breadcrumbs');
        const previousMessage = messageBreadcrumbs.shadowRoot.querySelector('nav');

        window.history.pushState({}, '', '/s/new-page');
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'New' }, state: {} });
        await flush();
        const legacyWhileWaiting = breadcrumbs.shadowRoot.querySelector('c-breadcrumbs');
        const messageWhileWaiting = messageBreadcrumbs.shadowRoot.querySelector('nav');
        if (resolveNewPage) {
            resolveNewPage({ enabled: true });
            await flush();
        }

        expect(previousLegacy).not.toBeNull();
        expect(previousMessage).not.toBeNull();
        expect(getPortal).toHaveBeenCalledTimes(2);
        expect(legacyWhileWaiting).toBeNull();
        expect(messageWhileWaiting).toBeNull();
        expect(breadcrumbs.shadowRoot.querySelector('c-breadcrumbs')).toBeNull();
        expect(messageBreadcrumbs.shadowRoot.querySelector('nav')).toBeNull();
    });

    it('ignores an earlier page response in both legacy trails', async () => {
        const resolveRequests = [];
        getPortal.mockImplementation(() => new Promise((resolve) => resolveRequests.push(resolve)));
        window.history.pushState({}, '', '/s/old-page');
        const breadcrumbs = createElement('c-aareg-legacy-breadcrumbs', { is: AaregLegacyBreadcrumbs });
        const messageBreadcrumbs = createElement('c-aareg-breadcrumbs', { is: AaregBreadcrumbs });
        document.body.appendChild(breadcrumbs);
        document.body.appendChild(messageBreadcrumbs);
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'Old' }, state: {} });
        await flush();

        window.history.pushState({}, '', '/s/new-page');
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'New' }, state: {} });
        await flush();
        const requestsAfterNavigation = getPortal.mock.calls.length;
        if (resolveRequests[1]) {
            resolveRequests[1]({ enabled: true });
            await flush();
        }
        resolveRequests[0]({ enabled: false });
        await flush();

        expect(requestsAfterNavigation).toBe(2);
        expect(breadcrumbs.shadowRoot.querySelector('c-breadcrumbs')).toBeNull();
        expect(messageBreadcrumbs.shadowRoot.querySelector('nav')).toBeNull();
    });

    it('refreshes both trails when the page reference changes before the browser URL', async () => {
        const resolveRequests = [];
        getPortal.mockImplementation(() => new Promise((resolve) => resolveRequests.push(resolve)));
        window.history.pushState({}, '', '/s/old-page');
        const breadcrumbs = createElement('c-aareg-legacy-breadcrumbs', { is: AaregLegacyBreadcrumbs });
        const messageBreadcrumbs = createElement('c-aareg-breadcrumbs', { is: AaregBreadcrumbs });
        document.body.appendChild(breadcrumbs);
        document.body.appendChild(messageBreadcrumbs);
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'Old' }, state: {} });
        await flush();
        CurrentPageReference.emit({ type: 'comm__namedPage', attributes: { name: 'New' }, state: {} });
        await flush();
        const requestsAfterNavigation = getPortal.mock.calls.length;
        if (resolveRequests[1]) {
            resolveRequests[1]({ enabled: true });
            await flush();
        }
        resolveRequests[0]({ enabled: false });
        await flush();

        expect(requestsAfterNavigation).toBe(2);
        expect(breadcrumbs.shadowRoot.querySelector('c-breadcrumbs')).toBeNull();
        expect(messageBreadcrumbs.shadowRoot.querySelector('nav')).toBeNull();
    });

    it('shows the title as a page heading under the portal trail when the new portal is on', async () => {
        getPortal.mockResolvedValue({ enabled: true, roles: [] });
        const element = await render();

        const heading = element.shadowRoot.querySelector('h1');
        expect(heading.textContent).toContain('Mine Søknader');
        expect(heading.classList).toContain('aksel-heading');
        expect(element.shadowRoot.querySelector('.mainbanner')).toBeNull();
    });

    it('keeps the blue banner when the new portal is off', async () => {
        getPortal.mockResolvedValue({ enabled: false, roles: [] });
        const element = await render();

        expect(element.shadowRoot.querySelector('.mainbanner h1').textContent).toContain('Mine Søknader');
    });

    it('keeps the blue banner when the portal cannot be read', async () => {
        getPortal.mockRejectedValue(new Error('offline'));
        const element = await render();

        expect(element.shadowRoot.querySelector('.mainbanner')).not.toBeNull();
    });

    it('loads the Aksel styles only when the new portal is on', async () => {
        loadAkselStyles.mockClear();
        getPortal.mockResolvedValue({ enabled: false, roles: [] });
        await render();
        expect(loadAkselStyles).not.toHaveBeenCalled();

        getPortal.mockResolvedValue({ enabled: true, roles: [] });
        window.history.pushState({}, '', '/aaregisteret/s/aksel');
        await render();
        expect(loadAkselStyles).toHaveBeenCalled();
    });
});
