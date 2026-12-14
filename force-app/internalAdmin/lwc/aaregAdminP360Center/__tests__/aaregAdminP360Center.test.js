import { createElement } from 'lwc';
import Center from 'c/aaregAdminP360Center';
import getCenter from '@salesforce/apex/AAREG_AdminP360CenterController.getCenter';
import getArchiveJobs from '@salesforce/apex/AAREG_AdminP360CenterController.getArchiveJobs';
import ping from '@salesforce/apex/AAREG_AdminP360CenterController.ping';
import startMigration from '@salesforce/apex/AAREG_AdminP360CenterController.startMigration';

jest.mock('@salesforce/apex/AAREG_AdminP360CenterController.getCenter', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminP360CenterController.getArchiveJobs', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminP360CenterController.ping', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AAREG_AdminP360CenterController.startMigration', () => ({ default: jest.fn() }), {
    virtual: true
});

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount(data) {
    getCenter.mockResolvedValue(data);
    const element = createElement('c-aareg-admin-p360-center', { is: Center });
    document.body.appendChild(element);
    return element.shadowRoot;
}

describe('P360 centre', () => {
    afterEach(() => {
        document.body.replaceChildren();
        jest.resetAllMocks();
    });

    it('shows nothing and requests no jobs with the centre off', async () => {
        const root = mount({ enabled: false, canPing: true });
        await flush();
        expect(root.querySelector('lightning-card')).toBeNull();
        expect(getArchiveJobs).not.toHaveBeenCalled();
    });

    it('shows support the overview and filters jobs without offering operations', async () => {
        const root = mount({
            enabled: true,
            jobsAvailable: true,
            codeTableAvailable: true,
            settings: [{ key: 'mock', label: 'Mock-transport', value: 'På', explanation: 'Simulerer svar.' }],
            jobs: [],
            statusCounts: [{ status: 'Failed', live: 3, migration: 1 }],
            stoppedChains: [{ id: 'stop', name: 'Jobb 1', lastErrorCode: 'P360_ContractException' }],
            codeTableRows: [{ key: 'one', tableName: 'CaseType', code: 'ABC' }],
            nextSequenceKey: '2026-01-01|chain|1'
        });
        await flush();
        expect(root.textContent).toContain('Simulerer svar.');
        expect(root.textContent).toContain('P360_ContractException');
        expect(root.textContent).toContain('2026-01-01|chain|1');
        expect(root.textContent).toContain('CaseType');
        expect(root.querySelector('lightning-button')).toBeNull();

        getArchiveJobs.mockResolvedValue([{ id: 'failed', name: 'Jobb 2', status: 'Failed' }]);
        root.querySelector('lightning-combobox').dispatchEvent(
            new CustomEvent('change', { detail: { value: 'Failed' } })
        );
        await flush();
        expect(getArchiveJobs).toHaveBeenCalledWith({ status: 'Failed' });
        expect(root.textContent).toContain('Jobb 2');
    });

    it('lets an authorised viewer request Ping and reports only the outcome', async () => {
        const root = mount({ enabled: true, canPing: true });
        ping.mockResolvedValue({ successful: false, outcome: 'HTTP_ERROR', statusCode: 503 });
        await flush();
        root.querySelector('lightning-button').click();
        await flush();
        expect(ping).toHaveBeenCalledTimes(1);
        expect(root.querySelector('[role="status"]').textContent).toContain('HTTP_ERROR');
        expect(root.querySelector('[role="status"]').textContent).toContain('503');
    });

    it('does not let an old filter response replace jobs loaded by refresh', async () => {
        const root = mount({
            enabled: true,
            jobsAvailable: true,
            statusCounts: [{ status: 'Failed', live: 1, migration: 0 }]
        });
        const center = document.body.firstElementChild;
        let finishOldRequest;
        getArchiveJobs
            .mockImplementationOnce(() => new Promise((resolve) => (finishOldRequest = resolve)))
            .mockResolvedValueOnce([{ id: 'new', name: 'Ny jobb', status: 'Failed' }]);
        await flush();
        root.querySelector('lightning-combobox').dispatchEvent(
            new CustomEvent('change', { detail: { value: 'Failed' } })
        );

        await center.refresh();
        finishOldRequest([{ id: 'old', name: 'Gammal jobb', status: 'Failed' }]);
        await flush();

        expect(root.textContent).toContain('Ny jobb');
        expect(root.textContent).not.toContain('Gammal jobb');
    });

    it('shows the cutoff before sending a single confirmed start request', async () => {
        const root = mount({ enabled: true, canStartMigration: true, migrationCutoff: '2026-01-01' });
        startMigration.mockResolvedValue('synthetic-job');
        await flush();
        root.querySelector('[data-action="prepare-migration"]').click();
        await flush();
        expect(root.querySelector('[data-confirmation]').textContent).toContain('2026-01-01');
        expect(startMigration).not.toHaveBeenCalled();

        root.querySelector('[data-action="cancel-migration"]').click();
        await flush();
        expect(startMigration).not.toHaveBeenCalled();
        expect(root.querySelector('[data-confirmation]')).toBeNull();

        root.querySelector('[data-action="prepare-migration"]').click();
        await flush();
        const confirm = root.querySelector('[data-action="confirm-migration"]');
        confirm.click();
        confirm.click();
        await flush();
        expect(startMigration).toHaveBeenCalledTimes(1);
        expect(startMigration).toHaveBeenCalledWith({ confirmedCutoff: '2026-01-01' });
        expect(root.querySelector('[data-migration-result]').textContent).toContain('synthetic-job');
    });

    it('keeps the migration trigger available and announces the confirmation', async () => {
        const root = mount({ enabled: true, canStartMigration: true, migrationCutoff: '2026-01-01' });
        await flush();
        const trigger = root.querySelector('[data-action="prepare-migration"]');
        const focusTrigger = jest.spyOn(trigger, 'focus');

        trigger.click();
        await flush();

        expect(root.querySelector('[data-action="prepare-migration"]')).toBe(trigger);
        expect(trigger.getAttribute('aria-expanded')).toBe('true');
        expect(root.querySelector('[data-migration-confirmation-announcement]').textContent).toContain('2026-01-01');

        root.querySelector('[data-action="cancel-migration"]').click();
        await flush();

        expect(focusTrigger).toHaveBeenCalled();
        expect(trigger.getAttribute('aria-expanded')).toBe('false');
    });

    it('moves focus to the migration result after confirmation succeeds', async () => {
        const root = mount({ enabled: true, canStartMigration: true, migrationCutoff: '2026-01-01' });
        startMigration.mockResolvedValue('synthetic-job');
        await flush();

        root.querySelector('[data-action="prepare-migration"]').click();
        await flush();
        root.querySelector('[data-action="confirm-migration"]').click();
        await flush();

        const result = root.querySelector('[data-migration-result]');
        expect(result).not.toBeNull();
        expect(result.getAttribute('tabindex')).toBe('-1');
        expect(root.activeElement).toBe(result);
    });

    it('moves focus to the migration error after confirmation fails', async () => {
        const root = mount({ enabled: true, canStartMigration: true, migrationCutoff: '2026-01-01' });
        startMigration.mockRejectedValue({ body: { message: 'Kunne ikkje leggje migreringa i kø.' } });
        await flush();

        root.querySelector('[data-action="prepare-migration"]').click();
        await flush();
        root.querySelector('[data-action="confirm-migration"]').click();
        await flush();

        const error = root.querySelector('[role="alert"]');
        expect(error).not.toBeNull();
        expect(error.getAttribute('tabindex')).toBe('-1');
        expect(root.activeElement).toBe(error);
    });

    it('allows another migration request after refreshing a completed enqueue', async () => {
        const root = mount({ enabled: true, canStartMigration: true, migrationCutoff: '2026-01-01' });
        const center = document.body.firstElementChild;
        startMigration.mockResolvedValue('synthetic-job');
        await flush();

        root.querySelector('[data-action="prepare-migration"]').click();
        await flush();
        root.querySelector('[data-action="confirm-migration"]').click();
        await flush();
        expect(root.querySelector('[data-action="prepare-migration"]').disabled).toBe(true);

        getCenter.mockResolvedValueOnce({ enabled: true, canStartMigration: true, migrationCutoff: '2026-01-01' });
        await center.refresh();

        expect(root.querySelector('[data-action="prepare-migration"]').disabled).toBe(false);
        expect(root.querySelector('[data-migration-result]')).toBeNull();
    });
});
