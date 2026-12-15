(() => {
    function enhance(diagram) {
        const svg = diagram.querySelector('svg');
        if (!svg || diagram.closest('.diagram-viewport')) return;

        const naturalWidth = svg.viewBox.baseVal.width || svg.getBoundingClientRect().width;
        if (!naturalWidth) return;

        const controls = document.createElement('div');
        controls.className = 'diagram-controls';
        controls.setAttribute('role', 'group');
        controls.setAttribute('aria-label', 'Diagramkontrollar');

        const viewport = document.createElement('div');
        viewport.className = 'diagram-viewport';
        viewport.setAttribute('role', 'region');
        viewport.setAttribute('aria-label', 'Diagram, rull med piltastane for å sjå meir');
        viewport.tabIndex = 0;
        diagram.before(controls, viewport);
        viewport.append(diagram);

        const status = document.createElement('span');
        status.setAttribute('aria-live', 'polite');
        let scale = 1;

        function maximumScale() {
            const fitWidth = Math.min(naturalWidth, viewport.clientWidth) || naturalWidth;
            return Math.max(4, (naturalWidth * 2) / fitWidth);
        }

        function update() {
            const fitWidth = Math.min(naturalWidth, viewport.clientWidth);
            svg.style.maxWidth = 'none';
            svg.style.width = `${fitWidth * scale}px`;
            svg.style.height = 'auto';
            status.textContent = `${Math.round(scale * 100)} %`;
            zoomOut.disabled = scale <= 0.5;
            zoomIn.disabled = scale >= maximumScale();
        }

        function button(label, action) {
            const element = document.createElement('button');
            element.type = 'button';
            element.textContent = label;
            element.addEventListener('click', action);
            controls.append(element);
            return element;
        }

        const zoomOut = button('Zoom ut', () => {
            scale = Math.max(0.5, scale / 1.25);
            update();
        });
        const zoomIn = button('Zoom inn', () => {
            scale = Math.min(maximumScale(), scale * 1.25);
            update();
        });
        button('Nullstill zoom', () => {
            scale = 1;
            viewport.scrollTo(0, 0);
            update();
        });
        controls.append(status);
        new ResizeObserver(update).observe(viewport);
        update();
    }

    function start() {
        let scheduled = false;
        const scan = () => {
            scheduled = false;
            document.querySelectorAll('.mermaid').forEach(enhance);
        };
        new MutationObserver(() => {
            if (!scheduled) {
                scheduled = true;
                requestAnimationFrame(scan);
            }
        }).observe(document.body, { childList: true, subtree: true });
        scan();
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', start, { once: true });
    } else {
        start();
    }
})();
