import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import type { DependencyPreflightResult } from '../../src/application/dependency-preflight.js';
import { writeDependencyPreflightReports } from '../../src/application/dependency-report.js';

const temporaryDirectories: string[] = [];

afterEach(async () => {
    await Promise.all(
        temporaryDirectories.splice(0).map((directory) => rm(directory, { force: true, recursive: true }))
    );
});

async function createProjectFile(): Promise<{ directory: string; projectFile: string }> {
    const directory = await mkdtemp(path.join(tmpdir(), 'sf-project-dependency-report-'));
    temporaryDirectories.push(directory);
    const projectFile = path.join(directory, 'sfdx-project.json');
    await writeFile(projectFile, '{}\n');
    return { directory, projectFile };
}

function preflightResult(): DependencyPreflightResult {
    return {
        valid: false,
        fixable: true,
        errors: ['force-app requires missing child 1.0.0.1.'],
        issues: [
            {
                type: 'missing',
                directory: 'force-app',
                package: 'Child <Package>',
                parent: 'Parent 2.0.0.1',
                required: '1.0.0.1',
                requiredId: '04t000000000001'
            }
        ],
        reviews: [],
        graphs: [
            {
                directory: 'force-app',
                roots: ['04t000000000002'],
                nodes: new Map([
                    [
                        '04t000000000002',
                        {
                            name: 'Parent',
                            version: '2.0.0.1',
                            status: 'OK',
                            selected: null,
                            review: false,
                            children: ['04t000000000001']
                        }
                    ],
                    [
                        '04t000000000001',
                        {
                            name: 'Child <Package>',
                            version: '1.0.0.1',
                            status: 'MISSING',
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
}

describe('dependency preflight reports', () => {
    it('writes readable Markdown and standalone HTML reports beside the manifest', async () => {
        const { directory, projectFile } = await createProjectFile();

        const paths = await writeDependencyPreflightReports({
            result: preflightResult(),
            projectFilePath: projectFile
        });

        expect(paths.markdownPath).toBe(path.join(directory, 'package-dependencies-report.md'));
        expect(paths.htmlPath).toBe(path.join(directory, 'package-dependencies-report.html'));
        const markdown = await readFile(paths.markdownPath, 'utf8');
        const html = await readFile(paths.htmlPath, 'utf8');
        expect(markdown).toContain('Missing dependency declaration');
        expect(markdown).toContain('node0 --> node1');
        expect(html).toContain('Dependency graph');
        expect(html).toContain('Child &lt;Package&gt;');
        expect(await readFile(projectFile, 'utf8')).toBe('{}\n');
    });

    it('rejects report destinations that overwrite the manifest or use a non-Markdown extension', async () => {
        const { projectFile } = await createProjectFile();

        await expect(
            writeDependencyPreflightReports({
                result: preflightResult(),
                projectFilePath: projectFile,
                reportFilePath: projectFile
            })
        ).rejects.toThrow('separate .md file');
        await expect(
            writeDependencyPreflightReports({
                result: preflightResult(),
                projectFilePath: projectFile,
                reportFilePath: path.join(path.dirname(projectFile), 'report.txt')
            })
        ).rejects.toThrow('separate .md file');
    });
});
