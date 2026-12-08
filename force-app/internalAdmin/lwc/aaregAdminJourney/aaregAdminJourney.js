import { LightningElement, api } from 'lwc';
import getJourney from '@salesforce/apex/AAREG_AdminJourneyController.getJourney';
import getAccessRequestJourney from '@salesforce/apex/AAREG_AdminJourneyController.getAccessRequestJourney';

const SOURCE_LABEL = {
    Access_Request__c: 'Tilgangsførespurnad',
    Access_Request__History: 'Feltendring',
    Application__c: 'Søknad',
    Application__History: 'Feltendring',
    Application_Decision__c: 'Vedtak',
    Application_Decision__History: 'Feltendring',
    Agreement__c: 'Avtale',
    Agreement__History: 'Feltendring',
    ContentDocument: 'Vedlegg',
    ContentDocumentLink: 'Vedlegg',
    P360_Archive_Job__c: 'P360-jobb',
    Application_Log__c: 'Integrasjon',
    EmailMessage: 'E-post',
    Task: 'Oppgåve',
    Thread__c: 'Dialog'
};

const PHASE_LABEL = {
    DRAFT: 'Utkast',
    SUBMISSION: 'Innsending',
    CASE_HANDLING: 'Saksbehandling',
    DECISION: 'Vedtak',
    AGREEMENT: 'Avtale',
    ARCHIVE: 'Arkiv',
    INTEGRATION: 'Integrasjon'
};

const PHASE_BY_SOURCE = {
    Access_Request__c: 'DRAFT',
    Access_Request__History: 'ARCHIVE',
    Application__c: 'DRAFT',
    Application__History: 'CASE_HANDLING',
    Application_Decision__c: 'DECISION',
    Application_Decision__History: 'DECISION',
    Agreement__c: 'AGREEMENT',
    Agreement__History: 'AGREEMENT',
    ContentDocument: 'DRAFT',
    ContentDocumentLink: 'DRAFT',
    P360_Archive_Job__c: 'ARCHIVE',
    Application_Log__c: 'INTEGRATION',
    EmailMessage: 'SUBMISSION',
    Task: 'CASE_HANDLING',
    Thread__c: 'CASE_HANDLING'
};

const ALL_OPTION = { label: 'Alle', value: 'ALL' };
const PHASE_ORDER = ['DRAFT', 'SUBMISSION', 'CASE_HANDLING', 'DECISION', 'AGREEMENT', 'ARCHIVE', 'INTEGRATION'];

function getPhase(entry) {
    if (entry.source === 'Application__c') {
        if (entry.title === 'Sendt inn') {
            return 'SUBMISSION';
        }
        if (entry.title === 'Vedtaksdato') {
            return 'DECISION';
        }
        if (entry.title?.includes('arkivert i P360')) {
            return 'ARCHIVE';
        }
    }
    return PHASE_BY_SOURCE[entry.source] ?? 'CASE_HANDLING';
}

export default class AaregAdminJourney extends LightningElement {
    currentRecordId;
    currentObjectApiName;
    recordLoadScheduled = false;
    requestVersion = 0;
    journey;
    entries = [];
    error;
    loading = false;
    selectedSource = 'ALL';
    selectedPhase = 'ALL';

    @api
    get recordId() {
        return this.currentRecordId;
    }

    set recordId(value) {
        if (value !== this.currentRecordId) {
            this.currentRecordId = value;
            this.scheduleRecordLoad();
        }
    }

    @api
    get objectApiName() {
        return this.currentObjectApiName;
    }

    set objectApiName(value) {
        if (value !== this.currentObjectApiName) {
            this.currentObjectApiName = value;
            this.scheduleRecordLoad();
        }
    }

    connectedCallback() {
        this.scheduleRecordLoad();
    }

    disconnectedCallback() {
        this.clearJourney();
    }

    scheduleRecordLoad() {
        this.clearJourney();
        if (!this.isConnected || this.recordLoadScheduled) {
            return;
        }
        this.recordLoadScheduled = true;
        Promise.resolve().then(() => {
            this.recordLoadScheduled = false;
            if (this.isConnected && this.recordId) {
                this.loadRecord();
            }
        });
    }

    get isAppPage() {
        return !this.recordId;
    }

    get journeyTitle() {
        return this.journey?.accessRequestName || this.journey?.applicationName;
    }

    get journeyDescription() {
        return this.journey?.accessRequestId
            ? 'Tilgjengelege hendingar for søknadene under tilgangsførespurnaden, frå utkast til avslutta avtale. Eldste hending står øvst.'
            : 'Alt som har skjedd med éin søknad, frå oppretting til arkiv, i tidsrekkjefølgje. Eldste hending står øvst.';
    }

    get hasTimelineEntries() {
        return this.timelineEntries.length > 0;
    }

    get timelineEntries() {
        return this.entries.filter(
            (entry) =>
                (this.selectedSource === 'ALL' || entry.source === this.selectedSource) &&
                (this.selectedPhase === 'ALL' || entry.phase === this.selectedPhase)
        );
    }

    get sourceOptions() {
        const sourceValues = [...new Set(this.entries.map((entry) => entry.source))];
        const options = sourceValues
            .map((source) => ({
                label: SOURCE_LABEL[source] ?? source,
                value: source
            }))
            .sort((left, right) => left.label.localeCompare(right.label, 'nb'));
        return [ALL_OPTION, ...options];
    }

    get phaseOptions() {
        return [
            ALL_OPTION,
            ...PHASE_ORDER.map((phase) => ({
                label: PHASE_LABEL[phase],
                value: phase
            }))
        ];
    }

    handlePick(event) {
        const applicationId = event.detail?.recordId;
        if (applicationId) {
            this.loadApplication(applicationId);
        } else {
            this.clearJourney();
        }
    }

    handleSourceFilter(event) {
        this.selectedSource = event.detail.value;
    }

    handlePhaseFilter(event) {
        this.selectedPhase = event.detail.value;
    }

    loadRecord() {
        if (this.objectApiName === 'Access_Request__c') {
            this.loadAccessRequest(this.recordId);
        } else {
            this.loadApplication(this.recordId);
        }
    }

    loadApplication(applicationId) {
        return this.loadJourney(() => getJourney({ applicationId }));
    }

    loadAccessRequest(accessRequestId) {
        return this.loadJourney(() => getAccessRequestJourney({ accessRequestId }));
    }

    clearJourney() {
        this.requestVersion += 1;
        this.journey = undefined;
        this.entries = [];
        this.loading = false;
        this.error = undefined;
    }

    async loadJourney(fetchJourney) {
        this.clearJourney();
        const version = this.requestVersion;
        this.loading = true;
        this.selectedSource = 'ALL';
        this.selectedPhase = 'ALL';
        try {
            const journey = await fetchJourney();
            if (version !== this.requestVersion) {
                return;
            }
            this.journey = journey;
            this.entries = (journey.entries ?? []).map((entry, index) => {
                const phase = getPhase(entry);
                return {
                    ...entry,
                    key: `${index}-${entry.recordId}`,
                    sourceLabel: SOURCE_LABEL[entry.source] ?? entry.source,
                    phase,
                    phaseLabel: PHASE_LABEL[phase],
                    url:
                        entry.source === 'ContentDocument'
                            ? `/lightning/r/ContentDocument/${entry.recordId}/view`
                            : `/lightning/r/${entry.recordId}/view`
                };
            });
        } catch (error) {
            if (version === this.requestVersion) {
                this.journey = undefined;
                this.entries = [];
                this.error = error?.body?.message ?? error?.message ?? 'Ukjend feil';
            }
        } finally {
            if (version === this.requestVersion) {
                this.loading = false;
            }
        }
    }

    get hiddenText() {
        const count = this.journey?.hiddenCount ?? 0;
        return count > 0 ? `${count} postar er skjulte fordi du manglar tilgang.` : undefined;
    }

    get missingSteps() {
        return (this.journey?.missingSteps ?? []).map((step) => ({ step, text: `Ikkje registrert: ${step}` }));
    }
}
