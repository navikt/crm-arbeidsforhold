import { LightningElement, api } from 'lwc';

const VARIANTS = {
    info: { icon: 'InformationSquareFill', title: 'Informasjon', color: 'info' },
    warning: { icon: 'ExclamationmarkTriangleFill', title: 'Advarsel', color: 'warning' },
    error: { icon: 'XMarkOctagonFill', title: 'Feil', color: 'danger' },
    success: { icon: 'CheckmarkCircleFill', title: 'Suksess', color: 'success' }
};

export default class AaregAlert extends LightningElement {
    @api variant = 'info';
    @api size;

    get config() {
        return VARIANTS[this.variant] ?? VARIANTS.info;
    }

    get alertClass() {
        const variant = VARIANTS[this.variant] ? this.variant : 'info';
        const size = this.size === 'small' ? 'small' : 'medium';
        return `aksel-alert aksel-alert--${variant} aksel-alert--${size}`;
    }

    get color() {
        return this.config.color;
    }

    get iconName() {
        return this.config.icon;
    }

    get iconTitle() {
        return this.config.title;
    }
}
