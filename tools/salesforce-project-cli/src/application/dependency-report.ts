import { lstat, writeFile } from 'node:fs/promises';
import path from 'node:path';
import type { DependencyPreflightResult } from './dependency-preflight.js';
import { dependencyGraphContent } from './dependency-graph.js';
import { escapeHtml } from './html-escaping.js';

export interface DependencyPreflightReportPaths {
    markdownPath: string;
    htmlPath: string;
}

export interface WriteDependencyPreflightReportsOptions {
    result: DependencyPreflightResult;
    projectFilePath: string;
    reportFilePath?: string;
}

function graphLines(result: DependencyPreflightResult): string[] {
    const lines: string[] = [];
    for (const graph of result.graphs) {
        lines.push(`### ${graph.directory}`, '', '```mermaid', 'flowchart TD');
        const nodeIds = new Map([...graph.nodes.keys()].map((id, index) => [id, `node${index}`]));
        for (const [id, node] of graph.nodes) {
            const nodeId = nodeIds.get(id)!;
            const label = `${node.name} ${node.version} [${node.status}]`.replace(/["\n\r]/g, "'");
            lines.push(`  ${nodeId}["${label}"]`);
            for (const child of node.children) {
                const childId = nodeIds.get(child);
                if (childId !== undefined) lines.push(`  ${nodeId} --> ${childId}`);
            }
        }
        lines.push('```', '');
    }
    return lines;
}

function createMarkdown(result: DependencyPreflightResult, projectName: string, htmlName: string): string {
    const lines = [
        '# Package dependency check',
        '',
        `Project: \`${projectName}\``,
        `Result: **${result.valid ? 'PASSED' : 'ACTION REQUIRED'}**`,
        '',
        `Missing dependencies: ${result.issues.filter((issue) => issue.type === 'missing').length}`,
        `Version conflicts: ${result.issues.filter((issue) => issue.type === 'conflict').length}`,
        `Installation-order issues: ${result.issues.filter((issue) => issue.type === 'order').length}`,
        '',
        '## Findings',
        ''
    ];

    if (result.issues.length === 0) lines.push('No dependency issues were found.', '');
    for (const issue of result.issues) {
        if (issue.type === 'order') {
            lines.push(`- **Installation order:** \`${issue.directory}\` must list dependencies before dependants.`);
        } else if (issue.type === 'missing') {
            lines.push(
                `- **Missing dependency declaration:** \`${issue.package}\` ${issue.required} is required by ${issue.parent} in \`${issue.directory}\`.`
            );
        } else {
            lines.push(
                `- **Version conflict:** \`${issue.package}\` ${issue.required} is required by ${issue.parent}, but ${issue.selected} is selected in \`${issue.directory}\`.`
            );
        }
    }
    if (result.reviews.length > 0) {
        lines.push('', 'Higher selected versions (informational):', '');
        for (const review of result.reviews) {
            lines.push(
                `- \`${review.package}\`: ${review.selected} selected; ${review.required} required by ${review.parent} in \`${review.directory}\`.`
            );
        }
    }
    lines.push('', '## Dependency graphs', '', ...graphLines(result), `HTML report: \`${htmlName}\``, '');
    return `${lines.join('\n')}\n`;
}

function createHtml(result: DependencyPreflightResult, projectName: string): string {
    const status = result.valid ? 'Passed' : 'Action required';
    const graph = dependencyGraphContent(result.graphs);
    const rows = result.graphs.flatMap((graph) =>
        [...graph.nodes.values()].map((node) => {
            const requirements =
                node.children.length > 0
                    ? node.children.map((child) => graph.nodes.get(child)?.name ?? child).join(', ')
                    : node.status === 'VERSION DIFF'
                      ? 'Not expanded'
                      : 'None in the inspected graph';
            return `<tr><td>${escapeHtml(graph.directory)}</td><td>${escapeHtml(node.name)}</td><td>${escapeHtml(node.version)}</td><td>${escapeHtml(node.status)}</td><td>${escapeHtml(requirements)}</td></tr>`;
        })
    );
    const findings = result.issues.map((issue) => {
        if (issue.type === 'order') return `Installation order issue in ${issue.directory}.`;
        if (issue.type === 'missing')
            return `${issue.package} ${issue.required} is required by ${issue.parent} in ${issue.directory}.`;
        return `${issue.package} ${issue.required} is required by ${issue.parent}; ${issue.selected} is selected in ${issue.directory}.`;
    });
    const body = [
        '<!doctype html>',
        '<html lang="en">',
        '<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">',
        `<meta http-equiv="Content-Security-Policy" content="${graph.csp}">`,
        `<title>Package dependency check: ${escapeHtml(projectName)}</title>`,
        '<style>body{font:1rem/1.5 system-ui,sans-serif;margin:2rem auto;max-width:72rem;padding:0 1rem;color:#172b4d}table{border-collapse:collapse;width:100%}th,td{border:1px solid #9aa8b8;padding:.5rem;text-align:left}th{background:#edf2f7}.status{font-weight:700}</style>',
        `<style>${graph.style}</style>`,
        '</head><body>',
        `<h1>Package dependency check</h1><p>Project: <code>${escapeHtml(projectName)}</code></p>`,
        `<p class="status">Result: ${status}</p>`,
        '<h2>Findings</h2>',
        findings.length
            ? `<ul>${findings.map((finding) => `<li>${escapeHtml(finding)}</li>`).join('')}</ul>`
            : '<p>No dependency issues were found.</p>',
        '<h2>Dependency graph</h2>',
        '<p>Focus or hover a node to preview connections; click, Enter or Space locks it. Escape clears the selection. Arrow keys pan the focused graph.</p>',
        '<p>Outgoing dependencies are solid blue; incoming dependants are dashed orange. Version-difference branches are not expanded.</p>',
        graph.sections,
        '<h2>Dependency inventory</h2>',
        '<table><thead><tr><th>Package directory</th><th>Package</th><th>Version</th><th>Status</th><th>Requirements</th></tr></thead>',
        `<tbody>${rows.length ? rows.join('') : '<tr><td colspan="5">No package dependencies found.</td></tr>'}</tbody></table>`,
        `<script>${graph.script}</script>`,
        '</body></html>',
        ''
    ];
    return body.join('\n');
}

async function assertNotSymlink(filePath: string): Promise<void> {
    try {
        if ((await lstat(filePath)).isSymbolicLink()) {
            throw new Error(`Dependency report path must not be a symbolic link: ${filePath}`);
        }
    } catch (error) {
        if (error instanceof Error && 'code' in error && error.code === 'ENOENT') return;
        throw error;
    }
}

/**
 * Writes a Markdown dependency summary and a standalone HTML graph report.
 *
 * @param options - The validated dependency result and report destination paths.
 * @returns The absolute paths of both generated reports.
 * @throws `Error` When a destination could overwrite the project manifest or is unsafe.
 */
export async function writeDependencyPreflightReports(
    options: WriteDependencyPreflightReportsOptions
): Promise<DependencyPreflightReportPaths> {
    const projectFilePath = path.resolve(options.projectFilePath);
    const markdownPath = path.resolve(
        options.reportFilePath ?? path.join(path.dirname(projectFilePath), 'package-dependencies-report.md')
    );
    if (path.extname(markdownPath).toLowerCase() !== '.md' || markdownPath === projectFilePath) {
        throw new Error('Report must be a separate .md file, not the project file.');
    }
    const htmlPath = `${markdownPath.slice(0, -3)}.html`;
    if (htmlPath === projectFilePath) {
        throw new Error('Report must be a separate .md file, not the project file.');
    }
    await assertNotSymlink(markdownPath);
    await assertNotSymlink(htmlPath);
    await writeFile(
        markdownPath,
        createMarkdown(options.result, path.basename(projectFilePath), path.basename(htmlPath)),
        'utf8'
    );
    await writeFile(htmlPath, createHtml(options.result, path.basename(projectFilePath)), 'utf8');
    return { markdownPath, htmlPath };
}
