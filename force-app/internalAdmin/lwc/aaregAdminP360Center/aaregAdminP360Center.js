import { LightningElement } from 'lwc';
import getCenter from '@salesforce/apex/AAREG_AdminP360CenterController.getCenter';
import getArchiveJobs from '@salesforce/apex/AAREG_AdminP360CenterController.getArchiveJobs';
import ping from '@salesforce/apex/AAREG_AdminP360CenterController.ping';
import startMigration from '@salesforce/apex/AAREG_AdminP360CenterController.startMigration';

export default class AaregAdminP360Center extends LightningElement {
    center;
    jobs = [];
    status = '';
    isFiltering = false;
    jobError = false;
    isPinging = false;
    pingResult;
    loadError = false;
    confirmedCutoff;
    isStartingMigration = false;
    migrationJobId;
    migrationError;

    async connectedCallback() {
        try {
            const center = await getCenter();
            if (center?.enabled === true) {
                this.center = {
                    settings: [],
                    statusCounts: [],
                    stoppedChains: [],
                    codeTableRows: [],
                    ...center
                };
                this.jobs = center.jobs ?? [];
            }
        } catch {
            this.loadError = true;
        }
    }

    get statusOptions() {
        return [
            { label: 'Alle statusar', value: '' },
            ...this.center.statusCounts.map(({ status }) => ({ label: status, value: status }))
        ];
    }

    get hasJobs() {
        return this.jobs.length > 0;
    }

    get migrationStartDisabled() {
        return this.isStartingMigration || !this.center?.migrationCutoff || Boolean(this.migrationJobId);
    }

    get migrationUnavailable() {
        return !this.center?.migrationCutoff;
    }

    prepareMigration() {
        if (this.center?.canStartMigration === true && !this.migrationStartDisabled) {
            this.migrationError = undefined;
            this.confirmedCutoff = this.center.migrationCutoff;
        }
    }

    cancelMigration() {
        this.confirmedCutoff = undefined;
    }

    async confirmMigration() {
        if (this.center?.canStartMigration !== true || !this.confirmedCutoff || this.migrationStartDisabled) {
            return;
        }
        const confirmedCutoff = this.confirmedCutoff;
        this.confirmedCutoff = undefined;
        this.isStartingMigration = true;
        try {
            this.migrationJobId = await startMigration({ confirmedCutoff });
        } catch (error) {
            this.migrationError = error?.body?.message ?? 'Kunne ikkje leggje P360-migreringa i kø.';
        } finally {
            this.isStartingMigration = false;
        }
    }

    async handleStatusChange(event) {
        if (this.isFiltering) {
            return;
        }
        this.status = event.detail.value;
        this.isFiltering = true;
        this.jobError = false;
        this.jobs = [];
        try {
            this.jobs = await getArchiveJobs({ status: this.status || null });
        } catch {
            this.jobError = true;
        } finally {
            this.isFiltering = false;
        }
    }

    async handlePing() {
        if (this.isPinging || this.center?.canPing !== true) {
            return;
        }
        this.isPinging = true;
        this.pingResult = undefined;
        try {
            const result = await ping();
            const outcome = result.successful ? 'Tilkoplinga verkar' : `Tilkoplinga feila: ${result.outcome}`;
            this.pingResult = result.statusCode == null ? outcome : `${outcome} (HTTP ${result.statusCode})`;
        } catch {
            this.pingResult = 'Kunne ikkje teste tilkoplinga.';
        } finally {
            this.isPinging = false;
        }
    }
}
