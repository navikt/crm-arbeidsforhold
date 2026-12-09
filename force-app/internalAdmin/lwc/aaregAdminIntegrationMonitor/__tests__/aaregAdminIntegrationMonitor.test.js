import { createElement } from 'lwc';
import AaregAdminIntegrationMonitor from 'c/aaregAdminIntegrationMonitor';
import getMonitor from '@salesforce/apex/AAREG_AdminMonitorController.getMonitor';
import getActionContext from '@salesforce/apex/AAREG_AdminActionController.getActionContext';
import retryP360Jobs from '@salesforce/apex/AAREG_AdminActionController.retryP360Jobs';

jest.mock('@salesforce/apex/AAREG_AdminMonitorController.getMonitor', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminActionController.getActionContext', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminActionController.retryP360Jobs', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/label/c.AAREG_AdminAction_Summary', () => ({ default: '{0} ok, {1} failed, {2} denied.' }), {
    virtual: true
});

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount() {
    const element = createElement('c-aareg-admin-integration-monitor', { is: AaregAdminIntegrationMonitor });
    document.body.appendChild(element);
    return element;
}

describe('c-aareg-admin-integration-monitor', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows jobs with expired lease highlighted and log sources', async () => {
        getMonitor.mockResolvedValue({
            jobsAvailable: true,
            jobs: [
                {
                    id: 'a01',
                    name: 'JOB-1',
                    status: 'In Progress',
                    attempts: 2,
                    leaseExpired: true,
                    correlationId: 'c1'
                },
                { id: 'a02', name: 'JOB-2', status: 'Failed', attempts: 3, leaseExpired: false, lastErrorCode: 'E1' }
            ],
            logsAvailable: true,
            sources: [{ sourceClass: 'AAREG_AltinnService', total: 2, errors: 1, lastErrorMessage: 'Altinn 500' }],
            scratchCaptureAvailable: false
        });
        const element = mount();
        await flush();

        const datatable = element.shadowRoot.querySelector('lightning-datatable[data-id="jobs"]');
        expect(datatable.data).toHaveLength(2);
        expect(datatable.data[0].leaseText).toBe('Utgått');
        const sources = element.shadowRoot.querySelector('lightning-datatable[data-id="sources"]');
        expect(sources.data[0].sourceClass).toBe('AAREG_AltinnService');
        expect(sources.data[0].errorClass).toBe('slds-text-color_error');
    });

    it('shows lease only for jobs in progress and gives every column a readable width', async () => {
        getMonitor.mockResolvedValue({
            jobsAvailable: true,
            jobs: [
                { id: 'a03', name: 'JOB-3', status: 'Succeeded', leaseExpires: '2026-11-15T12:00:00Z' },
                { id: 'a04', name: 'JOB-4', status: 'In Progress', leaseExpires: '2099-01-01T00:00:00Z' }
            ],
            logsAvailable: true,
            sources: []
        });
        const element = mount();
        await flush();

        const datatable = element.shadowRoot.querySelector('lightning-datatable[data-id="jobs"]');
        expect(datatable.data[0].leaseText).toBe('');
        expect(datatable.data[1].leaseText).toBe('Aktiv');
        expect(datatable.columns.every((column) => column.initialWidth > 0)).toBe(true);
    });

    it('explains unavailable data sources', async () => {
        getMonitor.mockResolvedValue({
            jobsAvailable: false,
            jobsMessage: 'Du har ikkje lesetilgang til P360_Archive_Job__c.',
            jobs: [],
            logsAvailable: false,
            logsMessage: 'Du har ikkje lesetilgang til Application_Log__c.',
            sources: []
        });
        const element = mount();
        await flush();

        expect(element.shadowRoot.textContent).toContain('lesetilgang til P360_Archive_Job__c');
        expect(element.shadowRoot.textContent).toContain('lesetilgang til Application_Log__c');
    });

    describe('retry of P360 jobs', () => {
        const monitor = {
            jobsAvailable: true,
            jobs: [{ id: 'a02', name: 'JOB-2', status: 'Failed', attempts: 3 }],
            logsAvailable: false,
            sources: []
        };

        it('keeps the table read-only and shows no button when the actions are off', async () => {
            getMonitor.mockResolvedValue(monitor);
            getActionContext.mockResolvedValue({ enabled: false, canRetryJobs: false, maxRecords: 200 });
            const element = mount();
            await flush();
            expect(element.shadowRoot.querySelector('lightning-datatable[data-id="jobs"]').hideCheckboxColumn).toBe(
                true
            );
            expect(element.shadowRoot.querySelector('[data-id="retry-jobs"]')).toBeNull();
        });

        it('keeps the table read-only when the action context cannot be loaded', async () => {
            getMonitor.mockResolvedValue(monitor);
            getActionContext.mockRejectedValue(new Error('denied'));
            const element = mount();
            await flush();
            expect(element.shadowRoot.querySelector('lightning-datatable[data-id="jobs"]').hideCheckboxColumn).toBe(
                true
            );
            expect(element.shadowRoot.querySelector('[data-id="retry-jobs"]')).toBeNull();
        });

        it('returns focus to the retry button after cancellation', async () => {
            getMonitor.mockResolvedValue(monitor);
            getActionContext.mockResolvedValue({ enabled: true, canRetryJobs: true, maxRecords: 200 });
            const element = mount();
            await flush();
            const button = element.shadowRoot.querySelector('[data-id="retry-jobs"]');
            const focus = jest.spyOn(button, 'focus');
            element.shadowRoot
                .querySelector('[data-id="jobs"]')
                .dispatchEvent(new CustomEvent('rowselection', { detail: { selectedRows: [{ id: 'a02' }] } }));
            await flush();
            button.click();
            await flush();
            element.shadowRoot.querySelector('c-aareg-admin-action-dialog').dispatchEvent(new CustomEvent('cancel'));
            await flush();
            expect(focus).toHaveBeenCalledTimes(1);
        });

        it('retries the selected jobs with a justification and reloads', async () => {
            getMonitor.mockResolvedValue(monitor);
            getActionContext.mockResolvedValue({ enabled: true, canRetryJobs: true, maxRecords: 200 });
            retryP360Jobs.mockResolvedValue([{ targetId: 'a02', outcome: 'Succeeded' }]);
            const element = mount();
            await flush();
            const table = element.shadowRoot.querySelector('lightning-datatable[data-id="jobs"]');
            expect(table.hideCheckboxColumn).toBe(false);
            expect(table.maxRowSelection).toBe(200);
            const button = element.shadowRoot.querySelector('[data-id="retry-jobs"]');
            expect(button.disabled).toBe(true);

            table.dispatchEvent(new CustomEvent('rowselection', { detail: { selectedRows: [{ id: 'a02' }] } }));
            await flush();
            expect(button.disabled).toBe(false);
            button.click();
            await flush();
            element.shadowRoot
                .querySelector('c-aareg-admin-action-dialog')
                .dispatchEvent(new CustomEvent('confirm', { detail: { justification: 'OPERATIONAL_FOLLOW_UP' } }));
            await flush();

            expect(retryP360Jobs).toHaveBeenCalledWith({
                jobIds: ['a02'],
                justification: 'OPERATIONAL_FOLLOW_UP'
            });
            expect(element.shadowRoot.querySelector('[data-id="action-message"]').textContent).toBe(
                '1 ok, 0 failed, 0 denied.'
            );
            expect(element.shadowRoot.querySelector('c-aareg-admin-action-dialog')).toBeNull();
            expect(element.shadowRoot.activeElement).toBe(
                element.shadowRoot.querySelector('[data-id="action-message"]')
            );
            expect(getMonitor).toHaveBeenCalledTimes(2);
        });
    });
});
