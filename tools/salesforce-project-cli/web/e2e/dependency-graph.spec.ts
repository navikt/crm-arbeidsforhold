import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { expect, test } from '@playwright/test';
import { writeDependencyPreflightReports } from '../../src/application/dependency-report.js';
import type { DependencyPreflightResult } from '../../src/application/dependency-preflight.js';

test('dependency report works offline with keyboard selection and a static fallback', async ({ page, browser }) => {
    const directory = await mkdtemp(path.join(tmpdir(), 'sf-project-graph-browser-'));
    try {
        const projectFile = path.join(directory, 'sfdx-project.json');
        await writeFile(projectFile, '{}');
        const result: DependencyPreflightResult = {
            valid: true,
            fixable: false,
            errors: [],
            issues: [],
            reviews: [],
            graphs: [
                {
                    directory: 'fixture-app',
                    roots: ['parent'],
                    nodes: new Map([
                        [
                            'parent',
                            {
                                name: 'Parent',
                                version: '1.0.0.1',
                                status: 'OK',
                                selected: null,
                                review: false,
                                children: ['child']
                            }
                        ],
                        [
                            'child',
                            {
                                name: 'Child',
                                version: '1.0.0.1',
                                status: 'OK',
                                selected: null,
                                review: false,
                                children: []
                            }
                        ]
                    ])
                }
            ],
            project: { packageDirectories: [] },
            versions: {}
        };
        const { htmlPath } = await writeDependencyPreflightReports({ result, projectFilePath: projectFile });
        const url = pathToFileURL(htmlPath).href;
        await page.goto(url);
        const parent = page.getByRole('button', { name: 'Parent 1.0.0.1 [OK]' });
        await parent.focus();
        await page.keyboard.press('Enter');
        await expect(parent).toHaveAttribute('aria-pressed', 'true');
        await expect(page.locator('.edge.outgoing')).toHaveCount(1);
        await expect(page.locator('.details')).toContainText('Child');
        await page.keyboard.press('Escape');
        await expect(parent).toHaveAttribute('aria-pressed', 'false');

        const context = await browser.newContext({ javaScriptEnabled: false });
        try {
            const staticPage = await context.newPage();
            await staticPage.goto(url);
            await expect(staticPage.getByRole('table')).toContainText('Child');
        } finally {
            await context.close();
        }
    } finally {
        await rm(directory, { recursive: true, force: true });
    }
});
