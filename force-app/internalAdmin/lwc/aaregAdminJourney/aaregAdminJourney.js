import { LightningElement, api } from 'lwc';
import getJourney from '@salesforce/apex/AAREG_AdminJourneyController.getJourney';
import getAccessRequestJourney from '@salesforce/apex/AAREG_AdminJourneyController.getAccessRequestJourney';
import getMoreAccessRequestJourneyEvents from '@salesforce/apex/AAREG_AdminJourneyController.getMoreAccessRequestJourneyEvents';
import isAccessRequestJourneyEnabled from '@salesforce/apex/AAREG_AdminJourneyController.isAccessRequestJourneyEnabled';
import loadMoreLabel from '@salesforce/label/c.AAREG_AdminJourney_LoadMore';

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
    Thread__c: 'Dialog',
    SMS__c: 'SMS'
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
    Thread__c: 'CASE_HANDLING',
    SMS__c: 'CASE_HANDLING'
};

const ALL_OPTION = { label: 'Alle', value: 'ALL' };
const PHASE_ORDER = ['DRAFT', 'SUBMISSION', 'CASE_HANDLING', 'DECISION', 'AGREEMENT', 'ARCHIVE', 'INTEGRATION'];
const PHASE_RANK = {
    DRAFT: 1,
    SUBMISSION: 2,
    CASE_HANDLING: 3,
    DECISION: 4,
    AGREEMENT: 5,
    ARCHIVE: 6,
    INTEGRATION: 7
};

function getPhase(entry) {
    if (entry.phase) {
        return entry.phase;
    }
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
    continuations = [];
    loadingSources = [];
    error;
    loading = false;
    accessRequestJourneyEnabled;
    selectedSource = 'ALL';
    selectedPhase = 'ALL';
    actionApplicationId;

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

    get isVisible() {
        return this.objectApiName !== 'Access_Request__c' || this.accessRequestJourneyEnabled === true;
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

    get continuationButtons() {
        return this.continuations.map((continuation) => ({
            ...continuation,
            label: loadMoreLabel.replace('{0}', SOURCE_LABEL[continuation.source] ?? continuation.source),
            loading: this.loadingSources.includes(continuation.source)
        }));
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

    handleActionComplete() {
        const applicationId = this.actionApplicationId;
        if (applicationId) {
            this.loadJourney(() => getJourney({ applicationId }), true);
        }
    }

    loadRecord() {
        if (this.objectApiName === 'Access_Request__c') {
            this.loadAccessRequest(this.recordId);
        } else {
            this.loadApplication(this.recordId);
        }
    }

    loadApplication(applicationId) {
        const request = this.loadJourney(() => getJourney({ applicationId }));
        this.actionApplicationId = applicationId;
        return request;
    }

    loadAccessRequest(accessRequestId) {
        this.accessRequestJourneyEnabled = undefined;
        return this.loadJourney(async (version) => {
            const enabled = await isAccessRequestJourneyEnabled().catch(() => false);
            if (version !== this.requestVersion) {
                return null;
            }
            this.accessRequestJourneyEnabled = enabled;
            return enabled ? getAccessRequestJourney({ accessRequestId }) : null;
        });
    }

    clearJourney() {
        this.requestVersion += 1;
        this.journey = undefined;
        this.actionApplicationId = undefined;
        this.entries = [];
        this.continuations = [];
        this.loadingSources = [];
        this.loading = false;
        this.error = undefined;
    }

    async loadJourney(fetchJourney, refresh = false) {
        if (refresh) {
            this.requestVersion += 1;
            this.error = undefined;
            this.loadingSources = [];
        } else {
            this.clearJourney();
            this.selectedSource = 'ALL';
            this.selectedPhase = 'ALL';
        }
        const version = this.requestVersion;
        this.loading = true;
        try {
            const journey = await fetchJourney(version);
            if (version !== this.requestVersion || journey === null) {
                return;
            }
            this.journey = journey;
            this.entries = this.mapEntries(journey.entries ?? []);
            this.continuations = journey.continuations ?? [];
        } catch (error) {
            if (version === this.requestVersion) {
                this.error = error?.body?.message ?? error?.message ?? 'Ukjend feil';
            }
        } finally {
            if (version === this.requestVersion) {
                this.loading = false;
            }
        }
    }

    mapEntries(entries) {
        return entries.map((entry) => {
            const phase = getPhase(entry);
            const eventId =
                entry.source === 'ContentDocument'
                    ? entry.recordId
                    : entry.title === 'Saksbehandlar endra'
                      ? `${entry.recordId}-${entry.timestamp}`
                      : (entry.sourceRecordId ?? `${entry.recordId}-${entry.title}-${entry.timestamp}`);
            return {
                ...entry,
                key: `${entry.source}-${eventId}`,
                eventKey: `${entry.source}-${eventId}`,
                sourceLabel: SOURCE_LABEL[entry.source] ?? entry.source,
                phase,
                phaseLabel: PHASE_LABEL[phase] ?? phase,
                url:
                    entry.source === 'ContentDocument'
                        ? `/lightning/r/ContentDocument/${entry.recordId}/view`
                        : `/lightning/r/${entry.recordId}/view`
            };
        });
    }

    async loadMore(event) {
        const source = event.currentTarget.dataset.source;
        const continuation = this.continuations.find((item) => item.source === source);
        const accessRequestId = this.journey?.accessRequestId;
        const version = this.requestVersion;
        if (!continuation || !accessRequestId || this.loadingSources.includes(source)) {
            return;
        }

        this.loadingSources = [...this.loadingSources, source];
        this.error = undefined;
        try {
            const page = await getMoreAccessRequestJourneyEvents({
                accessRequestId,
                source,
                afterTimestamp: continuation.afterTimestamp,
                afterRecordId: continuation.afterRecordId
            });
            if (version !== this.requestVersion) {
                return;
            }
            this.mergeEntries(page.entries ?? []);
            this.continuations = [
                ...this.continuations.filter((item) => item.source !== source),
                ...(page.continuations ?? [])
            ];
            this.journey = {
                ...this.journey,
                continuations: this.continuations,
                missingSteps: [...new Set([...(this.journey.missingSteps ?? []), ...(page.missingSteps ?? [])])],
                notes: [...new Set([...(this.journey.notes ?? []), ...(page.notes ?? [])])]
            };
        } catch (error) {
            if (version === this.requestVersion) {
                this.error = error?.body?.message ?? error?.message ?? 'Ukjend feil';
            }
        } finally {
            if (version === this.requestVersion) {
                this.loadingSources = this.loadingSources.filter((item) => item !== source);
            }
        }
    }

    mergeEntries(entries) {
        const merged = new Map(this.entries.map((entry) => [entry.eventKey, entry]));
        for (const entry of this.mapEntries(entries)) {
            const existing = merged.get(entry.eventKey);
            if (!existing || (PHASE_RANK[entry.phase] ?? 0) > (PHASE_RANK[existing.phase] ?? 0)) {
                merged.set(entry.eventKey, entry);
            }
        }
        this.entries = [...merged.values()].sort(
            (left, right) => new Date(left.timestamp).getTime() - new Date(right.timestamp).getTime()
        );
    }

    get hiddenText() {
        const count = this.journey?.hiddenCount ?? 0;
        return count > 0 ? `${count} postar er skjulte fordi du manglar tilgang.` : undefined;
    }

    get missingSteps() {
        return (this.journey?.missingSteps ?? []).map((step) => ({ step, text: `Ikkje registrert: ${step}` }));
    }
}
