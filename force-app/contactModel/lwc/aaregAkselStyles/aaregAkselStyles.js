import { loadStyle } from 'lightning/platformResourceLoader';
import AKSEL_CSS from '@salesforce/resourceUrl/AAREG_AkselCss';
import PORTAL_CSS from '@salesforce/resourceUrl/AAREG_AkselPortal';

let pending;

// The decorator only ships part of Aksel, so the portal loads its own copy once per page.
export function loadAkselStyles(component) {
    pending ??= Promise.all([loadStyle(component, AKSEL_CSS), loadStyle(component, PORTAL_CSS)]).catch(() => {
        pending = undefined;
    });
    return pending;
}
