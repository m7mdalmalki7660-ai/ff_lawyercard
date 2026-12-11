/* ============================================================
   ff_lawyercard - NUI logic
   All card content is supplied by the server. Nothing here
   produces, guesses or persists authoritative data.
   ============================================================ */
(() => {
    'use strict';

    const DESIGN_WIDTH = 900;
    const DESIGN_HEIGHT = 568;
    const HEX_COLOR = /^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/;
    const SAFE_IMAGE = /^(?:https?:\/\/|data:image\/)/i;

    const app = document.getElementById('app');
    const stage = document.getElementById('stage');
    const scaler = document.getElementById('scaler');
    const tilt = document.getElementById('tilt');
    const card = document.getElementById('card');
    const closeBtn = document.getElementById('closeBtn');
    const flipHint = document.getElementById('flipHint');
    const holderPhoto = document.getElementById('holderPhoto');
    const holderInitials = document.getElementById('holderInitials');
    const microtext = document.getElementById('microtext');
    const termsBody = document.getElementById('termsBody');
    const termsBodyEn = document.getElementById('termsBodyEn');
    const frontFace = card.querySelector('.face--front');
    const backFace = card.querySelector('.face--back');

    let isOpen = false;
    let isFlipped = false;
    let cardName = '';

    /* ------------------------------------------------------------
       FiveM bridge
       ------------------------------------------------------------ */
    function parentResource() {
        try {
            return typeof GetParentResourceName === 'function'
                ? GetParentResourceName()
                : null;
        } catch (error) {
            return null;
        }
    }

    function post(name, data) {
        const resource = parentResource();
        if (!resource) {
            return;
        }
        fetch(`https://${resource}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {}),
        }).catch(() => {});
    }

    /* ------------------------------------------------------------
       Data binding
       ------------------------------------------------------------ */
    function localized(labels, key, lang) {
        const entry = labels ? labels[key] : null;
        if (!entry) {
            return '';
        }
        if (typeof entry === 'string') {
            return entry;
        }
        return entry[lang] || entry.en || entry.ar || '';
    }

    function applyTheme(theme) {
        if (!theme || typeof theme !== 'object') {
            return;
        }
        const map = {
            accent: '--accent',
            accentSoft: '--accent-soft',
            cardFrom: '--card-from',
            cardTo: '--card-to',
            ink: '--ink',
        };
        const root = document.documentElement;
        Object.keys(map).forEach((key) => {
            const value = theme[key];
            if (typeof value === 'string' && HEX_COLOR.test(value)) {
                root.style.setProperty(map[key], value);
            }
        });
    }

    function applyLabels(labels) {
        document.querySelectorAll('[data-label]').forEach((element) => {
            element.textContent = localized(labels, element.dataset.label, 'ar');
        });
        document.querySelectorAll('[data-label-en]').forEach((element) => {
            element.textContent = localized(labels, element.dataset.labelEn, 'en');
        });

        if (termsBody) {
            termsBody.textContent = localized(labels, 'termsBody', 'ar');
        }
        if (termsBodyEn) {
            termsBodyEn.textContent = localized(labels, 'termsBody', 'en');
        }

        const hintAr = localized(labels, 'flipHint', 'ar');
        const hintEn = localized(labels, 'flipHint', 'en');
        if (flipHint) {
            flipHint.textContent = hintAr && hintEn ? `${hintAr}  ·  ${hintEn}` : (hintAr || hintEn);
        }

        if (closeBtn) {
            closeBtn.setAttribute('aria-label', localized(labels, 'close', 'ar') || 'Close');
            closeBtn.title = localized(labels, 'close', 'ar') || 'Close';
        }
    }

    function applyCard(data) {
        document.querySelectorAll('[data-value]').forEach((element) => {
            const value = data[element.dataset.value];
            element.textContent = value === null || value === undefined ? '' : String(value);
        });

        cardName = typeof data.name === 'string' ? data.name : '';
        card.setAttribute('aria-label', cardName);

        if (holderPhoto && holderInitials) {
            const photo = data.photo;
            if (typeof photo === 'string' && SAFE_IMAGE.test(photo)) {
                holderPhoto.onerror = () => {
                    holderPhoto.hidden = true;
                    holderInitials.hidden = false;
                    holderInitials.textContent = data.initials || '?';
                };
                holderPhoto.onload = () => {
                    holderPhoto.hidden = false;
                    holderInitials.hidden = true;
                };
                holderPhoto.alt = cardName;
                holderPhoto.src = photo;
                holderPhoto.hidden = false;
                holderInitials.hidden = true;
            } else {
                holderPhoto.onerror = null;
                holderPhoto.onload = null;
                holderPhoto.removeAttribute('src');
                holderPhoto.hidden = true;
                holderInitials.hidden = false;
                holderInitials.textContent = data.initials || '?';
            }
        }

        if (microtext) {
            const bar = String(data.barLatin || 'BAR ASSOCIATION');
            const license = String(data.licenseNo || '');
            const line = `${bar} • MEMBERSHIP • ${license} • `;
            microtext.textContent = line.repeat(9);
        }

        renderBarcode(
            document.querySelector('[data-barcode="mini"]'),
            `${data.licenseNo || ''}|${data.serial || ''}`,
            1
        );
        renderBarcode(
            document.querySelector('[data-barcode="full"]'),
            `${data.licenseNo || ''}|${data.securityCode || ''}`,
            2
        );
    }

    function renderBarcode(container, seed, density) {
        if (!container) {
            return;
        }
        container.textContent = '';
        const data = String(seed || 'LAW').replace(/\s+/g, '') || 'LAW';

        for (let index = 0; index < 80; index += 1) {
            const code = data.charCodeAt(index % data.length) || 65;
            const bar = document.createElement('span');
            const width = ((code >> (index % 5)) & 3) + density;
            const gap = ((code >> ((index + 2) % 5)) & 1) === 0 ? 1 : 2;
            const height = density === 1
                ? 62 + ((code >> 1) % 4) * 9
                : 70 + ((code >> 1) % 4) * 10;

            bar.style.flex = `0 0 ${width}px`;
            bar.style.marginInlineStart = `${gap}px`;
            bar.style.height = `${height}%`;
            bar.style.opacity = index % 11 === 0 ? '0.55' : '1';
            container.appendChild(bar);
        }
    }

    /* ------------------------------------------------------------
       Layout
       ------------------------------------------------------------ */
    function fitCard() {
        const availableWidth = window.innerWidth * 0.94;
        const availableHeight = window.innerHeight * 0.84;
        const scale = Math.min(
            availableWidth / DESIGN_WIDTH,
            availableHeight / DESIGN_HEIGHT,
            1.3
        );
        scaler.style.transform = `scale(${Math.max(scale, 0.25)})`;
    }

    function resetTilt() {
        tilt.style.transform = 'rotateX(0deg) rotateY(0deg)';
    }

    function setFlipped(next) {
        isFlipped = Boolean(next);
        card.classList.toggle('is-flipped', isFlipped);
        flipHint.classList.toggle('is-hidden', isFlipped);
        frontFace.setAttribute('aria-hidden', isFlipped ? 'true' : 'false');
        backFace.setAttribute('aria-hidden', isFlipped ? 'false' : 'true');
    }

    /* ------------------------------------------------------------
       Open / close
       ------------------------------------------------------------ */
    function openCard(payload) {
        if (!payload || typeof payload !== 'object' || !payload.card || typeof payload.card !== 'object') {
            return;
        }

        applyTheme(payload.theme);
        applyLabels(payload.labels || {});
        applyCard(payload.card);

        app.classList.toggle('is-verified', payload.mode === 'verify');
        app.classList.toggle('is-expired', payload.card.status === 'expired');

        setFlipped(false);
        resetTilt();
        app.hidden = false;
        fitCard();
        void app.offsetWidth;
        app.classList.add('is-open');
        isOpen = true;
    }

    function closeCard(notifyClient) {
        if (!isOpen) {
            return;
        }
        isOpen = false;
        app.classList.remove('is-open');
        resetTilt();
        setFlipped(false);

        window.setTimeout(() => {
            if (!isOpen) {
                app.hidden = true;
            }
        }, 260);

        if (notifyClient) {
            post('close', {});
        }
    }

    /* ------------------------------------------------------------
       Events
       ------------------------------------------------------------ */
    window.addEventListener('message', (event) => {
        const data = event.data;
        if (!data || typeof data !== 'object') {
            return;
        }
        if (data.action === 'open') {
            openCard(data.payload);
        } else if (data.action === 'close') {
            closeCard(false);
        }
    });

    card.addEventListener('click', (event) => {
        event.stopPropagation();
        if (isOpen) {
            setFlipped(!isFlipped);
        }
    });

    closeBtn.addEventListener('click', (event) => {
        event.stopPropagation();
        closeCard(true);
    });

    app.addEventListener('mousedown', (event) => {
        if (!isOpen) {
            return;
        }
        if (card.contains(event.target) || closeBtn.contains(event.target)) {
            return;
        }
        closeCard(true);
    });

    document.addEventListener('keydown', (event) => {
        if (!isOpen) {
            return;
        }
        if (event.key === 'Escape') {
            event.preventDefault();
            closeCard(true);
        } else if (event.key === 'f' || event.key === 'F' || event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
            event.preventDefault();
            setFlipped(!isFlipped);
        }
    });

    document.addEventListener('contextmenu', (event) => {
        event.preventDefault();
    });

    stage.addEventListener('pointermove', (event) => {
        if (!isOpen) {
            return;
        }
        const rect = card.getBoundingClientRect();
        if (!rect.width || !rect.height) {
            return;
        }
        const x = (event.clientX - rect.left) / rect.width;
        const y = (event.clientY - rect.top) / rect.height;

        if (x < -0.25 || x > 1.25 || y < -0.3 || y > 1.3) {
            resetTilt();
            return;
        }

        const rotateX = (0.5 - y) * 7;
        const rotateY = (x - 0.5) * 9;
        tilt.style.transform = `rotateX(${rotateX.toFixed(2)}deg) rotateY(${rotateY.toFixed(2)}deg)`;
        app.style.setProperty('--gx', `${(x * 100).toFixed(1)}%`);
        app.style.setProperty('--gy', `${(y * 100).toFixed(1)}%`);
    });

    stage.addEventListener('pointerleave', resetTilt);

    window.addEventListener('resize', () => {
        if (isOpen) {
            fitCard();
        }
    });

    post('loaded', {});
})();
