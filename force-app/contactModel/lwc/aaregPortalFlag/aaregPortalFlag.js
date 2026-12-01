import getPortal from '@salesforce/apex/AAREG_EntryPortalController.getPortal';

let pendingRequest;
let pendingPage;

export function getPortalEnabled(pageReferenceKey) {
    const page = JSON.stringify([window.location.href, pageReferenceKey ?? null]);
    if (pendingRequest && pendingPage === page) {
        return pendingRequest;
    }

    let request;
    request = getPortal()
        .then((portal) => Boolean(portal?.enabled))
        .finally(() => {
            if (pendingRequest === request) {
                pendingRequest = undefined;
                pendingPage = undefined;
            }
        });
    pendingPage = page;
    pendingRequest = request;
    return request;
}
