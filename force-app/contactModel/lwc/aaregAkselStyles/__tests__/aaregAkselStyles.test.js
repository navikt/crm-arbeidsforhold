import { loadStyle } from 'lightning/platformResourceLoader';

jest.mock('lightning/platformResourceLoader', () => ({ loadStyle: jest.fn(() => Promise.resolve()) }));

const loadModule = () => {
    let module;
    jest.isolateModules(() => {
        module = require('c/aaregAkselStyles');
    });
    return module;
};

describe('c/aaregAkselStyles', () => {
    afterEach(() => {
        jest.clearAllMocks();
    });

    it('loads Aksel and the site fixes once for every portal component on the page', async () => {
        const { loadAkselStyles } = loadModule();

        await Promise.all([loadAkselStyles({}), loadAkselStyles({})]);

        expect(loadStyle).toHaveBeenCalledTimes(2);
        expect(loadStyle.mock.calls.map(([, url]) => url)).toEqual([
            expect.stringContaining('AAREG_AkselCss'),
            expect.stringContaining('AAREG_AkselPortal')
        ]);
    });

    it('tries again after a failed load', async () => {
        const { loadAkselStyles } = loadModule();
        loadStyle.mockRejectedValueOnce(new Error('offline'));

        await loadAkselStyles({});
        await loadAkselStyles({});

        expect(loadStyle).toHaveBeenCalledTimes(4);
    });
});
