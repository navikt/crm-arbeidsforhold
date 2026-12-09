import { api, LightningElement } from 'lwc';
import getCenter from '@salesforce/apex/AAREG_AdminP360CenterController.getCenter';
import getArchiveJobs from '@salesforce/apex/AAREG_AdminP360CenterController.getArchiveJobs';
import ping from '@salesforce/apex/AAREG_AdminP360CenterController.ping';
import startMigration from '@salesforce/apex/AAREG_AdminP360CenterController.startMigration';

export default class AaregAdminP360Center extends LightningElement {
    center;
    jobs = [];
    status = '';
    isFiltering = false;
    isRefreshing = false;
    jobRequest;
    jobError = false;
    isPinging = false;
    pingResult;
    loadError = false;
    confirmedCutoff;
    isStartingMigration = false;
    migrationJobId;
    migrationError;

    connectedCallback() {
        this.refresh();
    }

    @api
    async refresh() {
        if (this.isRefreshing) {
            return;
        }
        this.isRefreshing = true;
        this.loadError = false;
        this.jobError = false;
        if (!this.isStartingMigration) {
            this.migrationJobId = undefined;
        }
        this.jobRequest = undefined;
        this.isFiltering = false;
        this.confirmedCutoff = undefined;
        try {
            const center = await getCenter();
            if (center?.enabled !== true) {
                this.center = undefined;
                this.status = '';
                this.jobs = [];
                return;
            }
            this.center = {
                settings: [],
                statusCounts: [],
                stoppedChains: [],
                codeTableRows: [],
                ...center
            };
            if (!center.jobsAvailable || !this.center.statusCounts.some(({ status }) => status === this.status)) {
                this.status = '';
            }
            if (this.status) {
                await this.loadFilteredJobs();
            } else {
                this.jobs = center.jobs ?? [];
            }
        } catch {
            this.center = undefined;
            this.loadError = true;
        } finally {
            this.isRefreshing = false;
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

    get jobFilterDisabled() {
        return this.isRefreshing || this.isFiltering;
    }

    get migrationStartDisabled() {
        return (
            this.isRefreshing ||
            this.isStartingMigration ||
            !this.center?.migrationCutoff ||
            Boolean(this.migrationJobId)
        );
    }

    get migrationUnavailable() {
        return !this.center?.migrationCutoff;
    }

    get migrationConfirmationExpanded() {
        return Boolean(this.confirmedCutoff);
    }

    get migrationPreparationLabel() {
        return this.confirmedCutoff ? 'Skjul stadfesting' : 'Legg P360-migrering i kø';
    }

    get migrationConfirmationAnnouncement() {
        return this.confirmedCutoff
            ? `Stadfesting for P360-migrering. Grense ${this.confirmedCutoff}. Stadfest eller avbryt.`
            : '';
    }

    prepareMigration() {
        if (this.confirmedCutoff) {
            this.cancelMigration();
            return;
        }
        if (this.center?.canStartMigration === true && !this.migrationStartDisabled) {
            this.migrationError = undefined;
            this.confirmedCutoff = this.center.migrationCutoff;
        }
    }

    cancelMigration() {
        this.confirmedCutoff = undefined;
        this.template.querySelector('[data-action="prepare-migration"]')?.focus();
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
            await Promise.resolve();
            this.template.querySelector('[data-migration-result], [data-migration-error]')?.focus();
        }
    }

    async handleStatusChange(event) {
        if (this.jobFilterDisabled) {
            return;
        }
        this.status = event.detail.value;
        await this.loadFilteredJobs();
    }

    async loadFilteredJobs() {
        const request = Symbol();
        this.jobRequest = request;
        this.isFiltering = true;
        this.jobError = false;
        this.jobs = [];
        try {
            const jobs = await getArchiveJobs({ status: this.status || null });
            if (this.jobRequest === request) {
                this.jobs = jobs;
            }
        } catch {
            if (this.jobRequest === request) {
                this.jobError = true;
            }
        } finally {
            if (this.jobRequest === request) {
                this.isFiltering = false;
            }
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
