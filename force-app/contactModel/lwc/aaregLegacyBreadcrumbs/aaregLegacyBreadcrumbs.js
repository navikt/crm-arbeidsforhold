import { LightningElement, api, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { getPortalEnabled } from 'c/aaregPortalFlag';

/**
 * Shows the legacy c-breadcrumbs trail only while the new entry portal is off.
 * When AAREG_ContactModel_EntryPortal is on, c-aareg-portal-nav draws the single trail for the page.
 */
export default class AaregLegacyBreadcrumbs extends LightningElement {
    @api urlList = [];
    @api numPops = 1;

    showLegacy = false;
    pageUrl;
    pageReferenceKey;
    requestVersion = 0;

    connectedCallback() {
        this.pageUrl = window.location.href;
        this.pageReferenceKey = undefined;
        this.loadPortal();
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
            this.loadPortal();
        }
    }

    async loadPortal() {
        const requestVersion = ++this.requestVersion;
        this.showLegacy = false;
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
            this.loadPortal();
            return;
        }
        this.showLegacy = !enabled;
    }
}
