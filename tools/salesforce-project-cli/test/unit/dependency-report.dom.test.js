import { createHash } from 'node:crypto';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { JSDOM } from 'jsdom';
import { afterEach, describe, expect, it } from 'vitest';
import { writeDependencyPreflightReports } from '../../src/application/dependency-report.js';

const directories = [];

afterEach(async () => {
    await Promise.all(directories.splice(0).map((directory) => rm(directory, { recursive: true, force: true })));
});

async function openReport() {
    const directory = await mkdtemp(path.join(tmpdir(), 'dependency-graph-'));
    directories.push(directory);
    const projectFile = path.join(directory, 'sfdx-project.json');
    await writeFile(projectFile, '{}');
    const node = (name, children = [], status = 'OK') => ({
        name,
        version: '1.0.0.1',
        status,
        selected: null,
        review: false,
        children
    });
    const graph = (name) => ({
        directory: name,
        roots: ['parent'],
        nodes: new Map([
            ['parent', node('Parent', ['child', 'older'])],
            ['child', node('</script><img src=x onerror=alert(1)>')],
            ['older', node('Older', [], 'VERSION DIFF')],
            ['unrelated', node('Unrelated')]
        ])
    });
    const { htmlPath } = await writeDependencyPreflightReports({
        projectFilePath: projectFile,
        result: {
            valid: false,
            fixable: false,
            errors: [],
            issues: [],
            reviews: [],
            graphs: [graph('first'), graph('second')],
            project: { packageDirectories: [] },
            versions: {}
        }
    });
    const html = await readFile(htmlPath, 'utf8');
    return { html, window: new JSDOM(html, { runScripts: 'dangerously' }).window };
}

describe('interactive dependency reports', () => {
    it('traces keyboard selections independently and explains unexpanded branches', async () => {
        const { window } = await openReport();
        const [first, second] = window.document.querySelectorAll('.graph');
        const parent = first.querySelector('.node');
        parent.dispatchEvent(new window.KeyboardEvent('keydown', { key: 'Enter', bubbles: true }));
        expect(parent.getAttribute('aria-pressed')).toBe('true');
        expect(first.querySelectorAll('.edge.outgoing')).toHaveLength(2);
        expect(second.querySelectorAll('.active')).toHaveLength(0);
        const older = first.querySelector('[data-status="VERSION DIFF"]');
        older.dispatchEvent(new window.MouseEvent('click', { bubbles: true }));
        expect(first.querySelector('.details').textContent).toContain('Not expanded');
        first.dispatchEvent(new window.KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
        expect(first.querySelectorAll('.active')).toHaveLength(0);
        window.close();
    });

    it('zooms, pans and fits while keeping hostile labels inert under the hashed offline CSP', async () => {
        const { html, window } = await openReport();
        const first = window.document.querySelector('.graph');
        const svg = first.querySelector('svg');
        const initial = svg.getAttribute('viewBox');
        first.querySelector('[data-action="in"]').click();
        expect(svg.getAttribute('viewBox')).not.toBe(initial);
        svg.dispatchEvent(new window.KeyboardEvent('keydown', { key: 'ArrowRight', bubbles: true }));
        first.querySelector('[data-action="fit"]').click();
        expect(svg.getAttribute('viewBox')).toBe(initial);
        expect(window.document.querySelectorAll('img, script[src], link[href]')).toHaveLength(0);
        expect(window.document.querySelectorAll('script')).toHaveLength(1);
        const script = window.document.querySelector('script').textContent;
        const hash = createHash('sha256').update(script).digest('base64');
        expect(html).toContain(`script-src 'sha256-${hash}'`);
        expect(html).toContain("default-src 'none'");
        expect(window.document.body.textContent).toContain('</script><img src=x onerror=alert(1)>');
        expect(window.document.querySelector('table').textContent).toContain('Not expanded');
        expect(window.document.querySelector('table').textContent).toContain('</script><img src=x onerror=alert(1)>');
        window.close();
    });

    it('previews direct connections on focus and hover without locking them', async () => {
        const { window } = await openReport();
        const first = window.document.querySelector('.graph');
        const [parent, child, , unrelated] = first.querySelectorAll('.node');
        child.dispatchEvent(new window.Event('focus'));
        expect(first.querySelectorAll('.edge.incoming')).toHaveLength(1);
        expect(unrelated.classList.contains('dimmed')).toBe(true);
        expect(child.getAttribute('aria-pressed')).toBe('false');
        child.dispatchEvent(new window.Event('blur'));
        parent.dispatchEvent(new window.Event('pointerenter'));
        expect(first.querySelectorAll('.edge.outgoing')).toHaveLength(2);
        parent.dispatchEvent(new window.Event('pointerleave'));
        expect(first.querySelectorAll('.dimmed')).toHaveLength(0);
        window.close();
    });
});
