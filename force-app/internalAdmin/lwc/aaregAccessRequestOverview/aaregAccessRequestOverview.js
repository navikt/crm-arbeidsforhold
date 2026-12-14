import { LightningElement, api } from 'lwc';
import getAvailability from '@salesforce/apex/AAREG_RequestOverviewController.getAvailability';
import getOverview from '@salesforce/apex/AAREG_RequestOverviewController.getOverview';
import canViewOverview from '@salesforce/customPermission/AAREG_Access_Request_Overview';
import account from '@salesforce/label/c.AAREG_RequestOverview_Organisation';
import organisationNumber from '@salesforce/label/c.AAREG_RequestOverview_OrganisationNumber';
import caseHandler from '@salesforce/label/c.AAREG_RequestOverview_CaseHandler';
import p360CaseNumber from '@salesforce/label/c.AAREG_RequestOverview_P360CaseNumber';
import application from '@salesforce/label/c.AAREG_RequestOverview_Application';
import decision from '@salesforce/label/c.AAREG_RequestOverview_Decision';
import agreement from '@salesforce/label/c.AAREG_RequestOverview_Agreement';
import noApplication from '@salesforce/label/c.AAREG_RequestOverview_NoApplication';
import noDecision from '@salesforce/label/c.AAREG_RequestOverview_NoDecision';
import noAgreement from '@salesforce/label/c.AAREG_RequestOverview_NoAgreement';
import status from '@salesforce/label/c.AAREG_RequestOverview_Status';
import submitted from '@salesforce/label/c.AAREG_RequestOverview_Submitted';
import deadline from '@salesforce/label/c.AAREG_RequestOverview_Deadline';
import legalBasis from '@salesforce/label/c.AAREG_RequestOverview_LegalBasis';
import result from '@salesforce/label/c.AAREG_RequestOverview_Result';
import decisionDate from '@salesforce/label/c.AAREG_RequestOverview_DecisionDate';
import released from '@salesforce/label/c.AAREG_RequestOverview_Released';
import accessTypes from '@salesforce/label/c.AAREG_RequestOverview_AccessTypes';
import apiAccess from '@salesforce/label/c.AAREG_RequestOverview_ApiAccess';
import extractionAccess from '@salesforce/label/c.AAREG_RequestOverview_ExtractionAccess';
import onlineAccess from '@salesforce/label/c.AAREG_RequestOverview_OnlineAccess';
import revision from '@salesforce/label/c.AAREG_RequestOverview_Revision';
import revisionStart from '@salesforce/label/c.AAREG_RequestOverview_RevisionStart';
import revisionEnd from '@salesforce/label/c.AAREG_RequestOverview_RevisionEnd';
import revisionOutcome from '@salesforce/label/c.AAREG_RequestOverview_RevisionOutcome';
import terminated from '@salesforce/label/c.AAREG_RequestOverview_Terminated';
import yes from '@salesforce/label/c.AAREG_RequestOverview_Yes';
import no from '@salesforce/label/c.AAREG_RequestOverview_No';
import unknown from '@salesforce/label/c.AAREG_RequestOverview_Unknown';
import hidden from '@salesforce/label/c.AAREG_RequestOverview_Hidden';
import disabled from '@salesforce/label/c.AAREG_RequestOverview_Disabled';
import loading from '@salesforce/label/c.AAREG_RequestOverview_Loading';
import unavailable from '@salesforce/label/c.AAREG_RequestOverview_Unavailable';

function text(label, value) {
    return { label, value: value || unknown };
}

function date(label, value) {
    return value ? { label, value, date: true } : text(label);
}

function booleanLabel(value) {
    return value === true ? yes : value === false ? no : unknown;
}

function agreementAccess(agreementRecord) {
    return [
        [apiAccess, agreementRecord.apiAccess],
        [extractionAccess, agreementRecord.extractionAccess],
        [onlineAccess, agreementRecord.onlineAccess]
    ]
        .map(([label, value]) => `${label}: ${booleanLabel(value)}`)
        .join(', ');
}

export default class AaregAccessRequestOverview extends LightningElement {
    @api section = 'overview';
    currentRecordId;
    requestVersion = 0;
    overview;
    state;
    labels = { disabled, hidden, loading, unavailable };

    @api
    get recordId() {
        return this.currentRecordId;
    }

    set recordId(value) {
        if (value === this.currentRecordId) {
            return;
        }
        this.currentRecordId = value;
        if (this.isConnected) {
            this.load();
        }
    }

    connectedCallback() {
        this.load();
    }

    disconnectedCallback() {
        this.requestVersion++;
    }

    async load() {
        const version = ++this.requestVersion;
        const accessRequestId = this.recordId;
        this.overview = undefined;
        this.state = accessRequestId ? 'loading' : undefined;
        if (!accessRequestId) {
            return;
        }
        if (!canViewOverview) {
            this.state = 'hidden';
            return;
        }
        try {
            const availability = await getAvailability();
            if (version !== this.requestVersion) {
                return;
            }
            if (availability?.enabled !== true) {
                this.state = 'disabled';
            } else if (this.section === 'p360') {
                this.state = availability.canViewP360 === true ? 'archive' : 'hidden';
            } else {
                const data = await getOverview({ accessRequestId });
                if (version === this.requestVersion) {
                    this.overview = data;
                    this.state = data ? 'overview' : 'unavailable';
                }
            }
        } catch {
            if (version === this.requestVersion) {
                this.state = 'unavailable';
            }
        }
    }

    get isLoading() {
        return this.state === 'loading';
    }

    get showArchive() {
        return this.state === 'archive';
    }

    get showError() {
        return this.state === 'unavailable';
    }

    get message() {
        return this.state === 'disabled' || this.state === 'hidden' ? this.labels[this.state] : undefined;
    }

    get header() {
        return [
            text(account, this.overview.organizationName),
            text(organisationNumber, this.overview.organizationNumber),
            text(caseHandler, this.overview.caseHandlerName),
            text(p360CaseNumber, this.overview.p360CaseNumber),
            text(application, this.overview.application?.status),
            text(decision, this.overview.decision?.result),
            text(agreement, this.overview.agreement?.status)
        ];
    }

    get cards() {
        const { application: applicationRecord, decision: decisionRecord, agreement: agreementRecord } = this.overview;
        return [
            {
                title: application,
                empty: this.overview.applicationHidden ? hidden : noApplication,
                rows: applicationRecord && [
                    text(status, applicationRecord.status),
                    date(submitted, applicationRecord.submittedDate),
                    date(deadline, applicationRecord.deadline),
                    text(legalBasis, applicationRecord.legalBasis?.join(', '))
                ]
            },
            {
                title: decision,
                empty: this.overview.decisionHidden ? hidden : noDecision,
                rows: decisionRecord && [
                    text(result, decisionRecord.result),
                    date(decisionDate, decisionRecord.decisionDate),
                    text(released, booleanLabel(decisionRecord.releasedToP360))
                ]
            },
            {
                title: agreement,
                empty: this.overview.agreementHidden ? hidden : noAgreement,
                rows: agreementRecord && [
                    text(status, agreementRecord.status),
                    text(accessTypes, agreementAccess(agreementRecord)),
                    text(revision, booleanLabel(agreementRecord.inRevision)),
                    date(revisionStart, agreementRecord.revisionStartDate),
                    date(revisionEnd, agreementRecord.lastRevisionDate),
                    text(revisionOutcome, agreementRecord.lastRevisionOutcome),
                    date(terminated, agreementRecord.terminatedDate)
                ]
            }
        ];
    }
}
