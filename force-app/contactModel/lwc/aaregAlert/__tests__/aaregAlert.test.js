import { createElement } from 'lwc';
import AaregAlert from 'c/aaregAlert';

async function mount(props) {
    const element = createElement('c-aareg-alert', { is: AaregAlert });
    Object.assign(element, props);
    document.body.appendChild(element);
    await Promise.resolve();
    return element.shadowRoot.querySelector('div');
}

describe('c-aareg-alert', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('colours an error alert with the Aksel danger colour', async () => {
        const alert = await mount({ variant: 'error', size: 'small' });

        expect(alert.dataset.color).toBe('danger');
        expect([...alert.classList]).toEqual(['aksel-alert', 'aksel-alert--error', 'aksel-alert--small']);
    });

    it('falls back to an info alert for an unknown variant', async () => {
        const alert = await mount({ variant: 'unknown' });

        expect(alert.dataset.color).toBe('info');
        expect([...alert.classList]).toEqual(['aksel-alert', 'aksel-alert--info', 'aksel-alert--medium']);
    });
});
