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
        const frame = document.createElement('div');
        frame.className = 'diagram-frame';
        diagram.before(frame);
        frame.append(controls, viewport);
        viewport.append(diagram);

        const status = document.createElement('span');
        status.setAttribute('aria-live', 'polite');
        const errorMessage = document.createElement('span');
        errorMessage.setAttribute('role', 'alert');
        let scale = 1;
        let drag;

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
        const fullscreen = button('Fullskjerm', async () => {
            errorMessage.textContent = '';
            try {
                if (document.fullscreenElement === frame) {
                    await document.exitFullscreen();
                } else {
                    await frame.requestFullscreen();
                }
            } catch (error) {
                console.error('Kunne ikkje endre fullskjermvising for diagram', error);
                errorMessage.textContent = 'Kunne ikkje endre fullskjermvising for diagrammet.';
            }
        });
        document.addEventListener('fullscreenchange', () => {
            fullscreen.textContent = document.fullscreenElement === frame ? 'Avslutt fullskjerm' : 'Fullskjerm';
            drag = undefined;
            viewport.classList.remove('diagram-dragging');
        });
        document.addEventListener('keydown', (event) => {
            if (event.key === 'Escape' && document.fullscreenElement === frame) {
                event.preventDefault();
                fullscreen.click();
            }
        });
        viewport.addEventListener('pointerdown', (event) => {
            if (
                document.fullscreenElement !== frame ||
                !event.isPrimary ||
                (event.pointerType === 'mouse' && event.button !== 0) ||
                event.target.closest('a')
            ) {
                return;
            }
            drag = {
                pointerId: event.pointerId,
                x: event.clientX,
                y: event.clientY,
                left: viewport.scrollLeft,
                top: viewport.scrollTop
            };
            viewport.setPointerCapture(event.pointerId);
            viewport.classList.add('diagram-dragging');
        });
        viewport.addEventListener('pointermove', (event) => {
            if (!drag || drag.pointerId !== event.pointerId) return;
            viewport.scrollLeft = drag.left - (event.clientX - drag.x);
            viewport.scrollTop = drag.top - (event.clientY - drag.y);
        });
        viewport.addEventListener('lostpointercapture', () => {
            drag = undefined;
            viewport.classList.remove('diagram-dragging');
        });
        controls.append(status, errorMessage);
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
