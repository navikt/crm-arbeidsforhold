import { createHash } from 'node:crypto';
import type { DependencyGraph, DependencyGraphNode } from './dependency-preflight.js';
import { escapeHtml } from './html-escaping.js';

const script = String.raw`
for (const section of document.querySelectorAll('.graph')) {
    const svg = section.querySelector('svg');
    const nodes = [...section.querySelectorAll('.node')];
    const edges = [...section.querySelectorAll('.edge')];
    const details = section.querySelector('.details');
    const select = section.querySelector('select');
    const initial = svg.getAttribute('viewBox').split(' ').map(Number);
    let view = [...initial], pinned = null, hovered = null, focused = null, drag = null;
    const find = (key) => nodes.find((node) => node.dataset.key === key);
    const label = (node) => node.getAttribute('aria-label');
    const render = () => {
        const active = pinned ?? hovered ?? focused;
        const related = new Set(active ? [active] : []);
        for (const edge of edges) {
            const outgoing = edge.dataset.from === active, incoming = edge.dataset.to === active;
            if (outgoing || incoming) { related.add(edge.dataset.from); related.add(edge.dataset.to); }
            edge.classList.toggle('outgoing', outgoing);
            edge.classList.toggle('incoming', incoming);
            edge.classList.toggle('dimmed', active !== null && !outgoing && !incoming);
            edge.setAttribute('marker-end', 'url(#' + section.id + '-' + (outgoing ? 'outgoing' : incoming ? 'incoming' : 'base') + ')');
        }
        for (const node of nodes) {
            node.classList.toggle('active', node.dataset.key === active);
            node.classList.toggle('dimmed', active !== null && !related.has(node.dataset.key));
            node.setAttribute('aria-pressed', String(node.dataset.key === pinned));
        }
        select.value = pinned ?? '';
        details.replaceChildren();
        const title = document.createElement('h3');
        title.textContent = active ? label(find(active)) : 'Connections';
        details.append(title);
        const state = document.createElement('p');
        state.textContent = pinned ? 'Selection locked. Click again or Clear selection to unlock.' : active ? 'Preview. Click or press Enter to lock.' : 'Hover or focus a node to trace direct connections.';
        details.append(state);
        if (!active) return;
        const id = document.createElement('p');
        id.textContent = 'Subscriber version ID: ' + find(active).dataset.versionId;
        details.append(id);
        for (const [direction, heading] of [['outgoing', 'Requires (outgoing)'], ['incoming', 'Required by (incoming)']]) {
            const title = document.createElement('h4');
            title.textContent = heading;
            details.append(title);
            const links = edges.filter((edge) => direction === 'outgoing' ? edge.dataset.from === active : edge.dataset.to === active);
            if (!links.length) {
                const empty = document.createElement('p');
                empty.textContent = direction === 'outgoing' && find(active).dataset.status === 'VERSION DIFF' ? 'Not expanded: descendants are unchecked.' : 'None in the inspected graph.';
                details.append(empty);
            }
            const list = document.createElement('ul');
            for (const edge of links) {
                const key = direction === 'outgoing' ? edge.dataset.to : edge.dataset.from;
                const item = document.createElement('li'), button = document.createElement('button');
                button.type = 'button';
                button.textContent = label(find(key));
                button.addEventListener('click', () => { pinned = key; render(); });
                item.append(button);
                list.append(item);
            }
            details.append(list);
        }
    };
    const clear = () => { pinned = null; hovered = null; focused = null; render(); };
    const update = () => svg.setAttribute('viewBox', view.join(' '));
    const zoom = (factor) => {
        const width = Math.max(initial[2] / 12, Math.min(initial[2] * 3, view[2] * factor));
        const ratio = width / view[2];
        view = [view[0] + (view[2] - width) / 2, view[1] + (view[3] - view[3] * ratio) / 2, width, view[3] * ratio];
        update();
    };
    for (const node of nodes) {
        const key = node.dataset.key;
        node.addEventListener('pointerenter', () => { hovered = key; render(); });
        node.addEventListener('pointerleave', () => { hovered = null; render(); });
        node.addEventListener('focus', () => { focused = key; render(); });
        node.addEventListener('blur', () => { focused = null; render(); });
        const toggle = () => { pinned = pinned === key ? null : key; render(); };
        node.addEventListener('click', toggle);
        node.addEventListener('keydown', (event) => {
            if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); toggle(); }
        });
    }
    select.addEventListener('change', () => { pinned = select.value || null; render(); });
    section.querySelector('[data-action="clear"]').addEventListener('click', clear);
    section.querySelector('[data-action="in"]').addEventListener('click', () => zoom(0.8));
    section.querySelector('[data-action="out"]').addEventListener('click', () => zoom(1.25));
    section.querySelector('[data-action="fit"]').addEventListener('click', () => { view = [...initial]; update(); });
    section.addEventListener('keydown', (event) => {
        if (event.key === 'Escape') clear();
        if (event.target !== svg) return;
        const moves = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] };
        if (moves[event.key]) {
            event.preventDefault();
            view[0] += moves[event.key][0] * view[2] / 10;
            view[1] += moves[event.key][1] * view[3] / 10;
            update();
        }
    });
    svg.addEventListener('wheel', (event) => { event.preventDefault(); zoom(event.deltaY > 0 ? 1.1 : 0.9); }, { passive: false });
    svg.addEventListener('pointerdown', (event) => {
        if (event.target.closest('.node') || event.button !== 0) return;
        const matrix = svg.getScreenCTM();
        if (!matrix) return;
        drag = { x: event.clientX, y: event.clientY, view: [...view], scale: matrix.a };
        svg.setPointerCapture(event.pointerId);
    });
    svg.addEventListener('pointermove', (event) => {
        if (!drag) return;
        view = [drag.view[0] - (event.clientX - drag.x) / drag.scale, drag.view[1] - (event.clientY - drag.y) / drag.scale, drag.view[2], drag.view[3]];
        update();
    });
    svg.addEventListener('pointerup', () => { drag = null; });
    svg.addEventListener('pointercancel', () => { drag = null; });
    render();
}
`;

const graphStyle = `
.graph{border:1px solid #94a3b8;padding:1rem;margin:1.5rem 0}.toolbar{display:flex;gap:.5rem;flex-wrap:wrap;align-items:end}
.toolbar label{display:grid}.explorer{display:grid;grid-template-columns:minmax(0,1fr) minmax(14rem,20rem);gap:1rem}
.explorer svg{width:100%;height:65vh;min-height:20rem;border:1px solid #94a3b8;touch-action:none}
.details{overflow-wrap:anywhere;max-height:65vh;overflow:auto}.node{cursor:pointer}.node rect{fill:#dcfce7;stroke:#166534}
.node.missing rect{fill:#fee2e2;stroke:#991b1b}.node.conflict rect{fill:#fef3c7;stroke:#92400e}
.node.active rect,.node:focus-visible rect{stroke:#1d4ed8;stroke-width:4}.node text{font:14px system-ui,sans-serif;fill:#0f172a}
.edge{fill:none;stroke:#64748b;stroke-width:2}.edge.outgoing{stroke:#1d4ed8;stroke-width:3}
.edge.incoming{stroke:#b45309;stroke-width:3;stroke-dasharray:8 4}.dimmed{opacity:.15}
marker .base{fill:#64748b}marker .outgoing{fill:#1d4ed8}marker .incoming{fill:#b45309}
button,select{font:inherit;padding:.35rem} :focus-visible{outline:3px solid #1d4ed8;outline-offset:3px}
@media(max-width:800px){.explorer{grid-template-columns:1fr}.details{max-height:none}}`;

export function dependencyGraphContent(graphs: DependencyGraph[]): {
    sections: string;
    script: string;
    csp: string;
    style: string;
} {
    const sections = graphs
        .map((graph, index) => {
            const id = `graph${index}`;
            const entries = [...graph.nodes];
            const keys = new Map(entries.map(([versionId], nodeIndex) => [versionId, `n${nodeIndex}`]));
            const ranks = new Map<string, number>();
            const visiting = new Set<string>();
            const rank = (versionId: string): number => {
                const known = ranks.get(versionId);
                if (known !== undefined) return known;
                if (visiting.has(versionId)) return 0;
                visiting.add(versionId);
                const children = graph.nodes.get(versionId)?.children.filter((child) => graph.nodes.has(child)) ?? [];
                const value = children.length ? 1 + Math.max(...children.map(rank)) : 0;
                visiting.delete(versionId);
                ranks.set(versionId, value);
                return value;
            };
            const maximum = Math.max(0, ...entries.map(([versionId]) => rank(versionId)));
            const rows = new Map<number, number>();
            const positions = new Map(
                entries.map(([versionId]) => {
                    const column = maximum - rank(versionId);
                    const row = rows.get(column) ?? 0;
                    rows.set(column, row + 1);
                    return [versionId, { x: 30 + column * 520, y: 30 + row * 140 }];
                })
            );
            const width = 420 + maximum * 520;
            const height = 70 + Math.max(1, ...rows.values()) * 140;
            const markers = ['base', 'outgoing', 'incoming']
                .map(
                    (tone) =>
                        `<marker id="${id}-${tone}" markerWidth="10" markerHeight="10" refX="9" refY="5" orient="auto"><path d="M0 0 L10 5 L0 10 Z" class="${tone}"/></marker>`
                )
                .join('');
            const edges = entries
                .flatMap(([versionId, node]) =>
                    node.children.flatMap((child) => {
                        const from = positions.get(versionId),
                            to = positions.get(child);
                        if (from === undefined || to === undefined) return [];
                        const middle = (from.x + 360 + to.x) / 2;
                        return [
                            `<path class="edge" data-from="${keys.get(versionId)}" data-to="${keys.get(child)}" d="M${from.x + 360} ${from.y + 50} C${middle} ${from.y + 50} ${middle} ${to.y + 50} ${to.x} ${to.y + 50}" marker-end="url(#${id}-base)"/>`
                        ];
                    })
                )
                .join('');
            const name = (node: DependencyGraphNode): string =>
                `${node.name} ${node.version} [${node.status}${node.selected ? `; selected ${node.selected}` : ''}]${node.review ? ' PASS; review recommended' : ''}`;
            const nodes = entries
                .map(([versionId, node]) => {
                    const position = positions.get(versionId)!;
                    const state =
                        node.status === 'MISSING'
                            ? 'missing'
                            : node.status === 'OK' && !node.review
                              ? 'ok'
                              : 'conflict';
                    const chunks = node.name.match(/.{1,40}/g) ?? [''];
                    const lines = chunks
                        .slice(0, 2)
                        .map((part, line) => `<tspan x="14" y="${24 + line * 19}">${escapeHtml(part)}</tspan>`)
                        .join('');
                    return `<g class="node ${state}" data-key="${keys.get(versionId)}" data-status="${node.status}" data-version-id="${escapeHtml(versionId)}" transform="translate(${position.x} ${position.y})" role="button" tabindex="0" aria-pressed="false" aria-label="${escapeHtml(name(node))}"><title>${escapeHtml(name(node))}</title><rect width="360" height="100" rx="8"/><text>${lines}</text><text x="14" y="67">${escapeHtml(node.version)} | ${escapeHtml(node.status)}</text>${node.selected ? `<text x="14" y="87">selected ${escapeHtml(node.selected)}</text>` : ''}</g>`;
                })
                .join('');
            const options = entries
                .map(([versionId, node]) => `<option value="${keys.get(versionId)}">${escapeHtml(name(node))}</option>`)
                .join('');
            return `<section class="graph" id="${id}" aria-labelledby="${id}-title"><h3 id="${id}-title">${escapeHtml(graph.directory)}</h3><div class="toolbar"><label>Lock a node<select><option value="">No locked selection</option>${options}</select></label><button type="button" data-action="clear">Clear selection</button><button type="button" data-action="in">Zoom in</button><button type="button" data-action="out">Zoom out</button><button type="button" data-action="fit">Fit graph</button></div><div class="explorer"><svg viewBox="0 0 ${width} ${height}" tabindex="0" role="group" aria-label="${escapeHtml(graph.directory)} dependency graph; arrow keys pan"><defs>${markers}</defs>${edges}${nodes}</svg><aside class="details" aria-label="Selected node connections" aria-live="polite"><h3>Connections</h3><p>Enable JavaScript for interactive tracing.</p></aside></div></section>`;
        })
        .join('\n');
    const hash = createHash('sha256').update(script).digest('base64');
    return {
        sections: sections || '<p>No package dependencies declared.</p>',
        script,
        csp: `default-src 'none'; script-src 'sha256-${hash}'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'`,
        style: graphStyle
    };
}
