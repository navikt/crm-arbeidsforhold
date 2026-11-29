import { LightningElement, api, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { getPortalEnabled } from 'c/aaregPortalFlag';

export default class Aareg_breadcrumbs extends LightningElement {
    @api firstHref;
    @api secondHref;
    @api thirdHref;
    urlListToShow = [];
    replacedByPortalNav = true;
    numPops = 3;
    pageUrl;
    pageReferenceKey;
    requestVersion = 0;

    connectedCallback() {
        this.pageUrl = window.location.href;
        this.pageReferenceKey = undefined;
        this.checkPortalNav();
        this.buildBreadcrumbs();
    }

    disconnectedCallback() {
        this.requestVersion++;
    }

    @wire(CurrentPageReference)
    setPageReference(pageReference) {
        if (!pageReference || !this.isConnected) {
            return;
        }
        const key = JSON.stringify(pageReference);
        const changed = this.pageReferenceKey !== undefined && this.pageReferenceKey !== key;
        this.pageReferenceKey = key;
        if (changed || this.pageUrl !== window.location.href) {
            this.pageUrl = window.location.href;
            this.checkPortalNav();
            this.buildBreadcrumbs();
        }
    }

    buildBreadcrumbs() {
        const urlList = [];
        urlList.push({ label: this.firstHref, href: '' });
        urlList.push({ label: this.secondHref, href: 'mine-meldinger' });
        urlList.push({ label: this.thirdHref, href: 'henvendelse' });

        let baseURLArray = window.location.pathname.split('/');
        for (let i = 0; i < this.numPops; i++) {
            baseURLArray.pop();
        }
        let baseURL = baseURLArray.join('/');
        this.urlListToShow = urlList.map((x) => ({ ...x, href: baseURL + '/' + x.href }));
        this.removeElementsAfterIndex();
    }

    // c/aaregPortalNav draws the trail while the new entry portal is on; this legacy trail is the rollback view.
    async checkPortalNav() {
        const requestVersion = ++this.requestVersion;
        this.replacedByPortalNav = true;
        let enabled;
        try {
            enabled = await getPortalEnabled(this.pageReferenceKey);
        } catch (error) {
            enabled = false;
        }
        if (requestVersion !== this.requestVersion || !this.isConnected) {
            return;
        }
        if (this.pageUrl !== window.location.href) {
            this.pageUrl = window.location.href;
            this.checkPortalNav();
            this.buildBreadcrumbs();
            return;
        }
        this.replacedByPortalNav = enabled;
    }

    removeElementsAfterIndex() {
        let indexToSet = this.urlListToShow.length;
        this.urlListToShow.forEach((element, index) => {
            if (element.href === window.location.pathname) {
                indexToSet = index + 1;
            }
        });
        this.urlListToShow.length = indexToSet;
    }
}
