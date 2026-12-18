// "Hash your files": drop or pick files and folders, hashed in the browser with
// public/oshash.js. Nothing is uploaded: only the first and last 64 KB of each
// file are read, locally.
(function () {
    'use strict';

    const VIDEO = new Set(('3g2 3gp 3gp2 asf avi divx dv f4v flv h264 m1v m2t m2ts m2v m4v mk3d mkv ' +
        'mov mp2 mp4 mpe mpeg mpg mpv mts mxf nsv ogm ogv qt rm rmvb ts vob webm wm wmv xvid').split(' '));
    const PARALLEL = 8;

    const $ = id => document.getElementById(id);
    const zone = $('demo-drop');
    const rowsEl = $('demo-rows');
    const statusEl = $('demo-status');
    const videoOnly = $('demo-video-only');
    const results = [];      // { path, size, hash, error }
    let skipped = 0;         // files left out by the video filter
    let queue = [];
    let running = 0;
    let pendingRows = [];
    let generation = 0;      // bumped by Clear, so work started before it is dropped

    const isVideo = name => VIDEO.has(name.slice(name.lastIndexOf('.') + 1).toLowerCase());

    function formatSize(n) {
        const units = ['B', 'KB', 'MB', 'GB', 'TB'];
        let i = 0;
        while (n >= 1024 && i < units.length - 1) { n /= 1024; i++; }
        return `${i ? n.toFixed(n < 10 ? 2 : 1) : n} ${units[i]}`;
    }

    // ── Collecting files ──────────────────────────────────────────────────────
    function add(file, path, gen) {
        if (gen !== generation) return;
        if (videoOnly.checked && !isVideo(file.name)) { skipped++; return; }
        queue.push({ file, path: path || file.name });
        pump();      // start hashing while the folders are still being read
    }

    function readAllEntries(reader) {
        return new Promise((resolve, reject) => {
            const all = [];
            const next = () => reader.readEntries(batch => {
                if (!batch.length) return resolve(all);
                all.push(...batch);
                next();      // readEntries returns at most ~100 entries per call
            }, reject);
            next();
        });
    }

    async function walk(entry, gen) {
        if (entry.isFile) {
            const file = await new Promise((resolve, reject) => entry.file(resolve, reject));
            add(file, entry.fullPath.replace(/^\//, ''), gen);
        } else if (entry.isDirectory) {
            const children = await readAllEntries(entry.createReader());
            if (gen !== generation) return;
            // Files of one folder are opened in parallel, subfolders one by one.
            await Promise.all(children.filter(c => c.isFile).map(c => walk(c, gen).catch(() => {})));
            for (const child of children) if (child.isDirectory) await walk(child, gen).catch(() => {});
        }
    }

    async function collectDrop(dataTransfer, gen) {
        // Entries must be taken before the first await: the list empties afterwards.
        const entries = [...dataTransfer.items]
            .map(item => (item.webkitGetAsEntry ? item.webkitGetAsEntry() : null));
        if (entries.some(Boolean)) {
            for (const entry of entries) if (entry) await walk(entry, gen).catch(() => {});
        } else {
            for (const file of dataTransfer.files) add(file, file.name, gen);
        }
    }

    // ── Hashing ───────────────────────────────────────────────────────────────
    function pump() {
        while (running < PARALLEL && queue.length) {
            const { file, path } = queue.shift();
            const gen = generation;
            running++;
            OSHash.hashBlob(file)
                .then(hash => ({ path, size: file.size, hash }))
                .catch(e => ({ path, size: file.size, error: e.message || String(e) }))
                .then(result => {
                    running--;
                    if (gen !== generation) return pump();
                    results.push(result);
                    pendingRows.push(result);
                    scheduleRender();
                    pump();
                });
        }
        scheduleRender();
    }

    let renderScheduled = false;
    function scheduleRender() {
        if (renderScheduled) return;
        renderScheduled = true;
        requestAnimationFrame(render);
    }

    function render() {
        renderScheduled = false;
        const fragment = document.createDocumentFragment();
        for (const r of pendingRows) {
            const tr = document.createElement('tr');
            tr.className = r.error ? 'refused' : '';
            const name = document.createElement('td');
            name.className = 'demo-name';
            // Cut long paths at the start (direction: rtl in CSS) but keep the
            // text itself left to right, so brackets at the end stay in place.
            const bdi = document.createElement('bdi');
            bdi.textContent = r.path;
            name.appendChild(bdi);
            name.title = r.path;
            const size = document.createElement('td');
            size.className = 'demo-size';
            size.textContent = formatSize(r.size);
            size.title = `${r.size.toLocaleString('en-US')} bytes`;
            const hash = document.createElement('td');
            if (r.error) {
                hash.className = 'demo-error';
                hash.textContent = r.error;
            } else {
                const button = document.createElement('button');
                button.className = 'demo-hash';
                button.textContent = r.hash;
                button.title = 'Copy';
                hash.appendChild(button);
            }
            tr.append(name, size, hash);
            fragment.appendChild(tr);
        }
        pendingRows = [];
        rowsEl.appendChild(fragment);

        const ok = results.filter(r => !r.error).length;
        const parts = [`${ok.toLocaleString('en-US')} hashed`];
        if (results.length > ok) parts.push(`${(results.length - ok).toLocaleString('en-US')} refused`);
        if (skipped) parts.push(`${skipped.toLocaleString('en-US')} non-video skipped`);
        if (queue.length || running) parts.push(`${(queue.length + running).toLocaleString('en-US')} to go`);
        statusEl.textContent = parts.join(' · ');
        $('demo-results').hidden = results.length === 0 && !skipped;
        $('demo-table').hidden = results.length === 0;
    }

    async function start(collect) {
        zone.classList.add('busy');
        try { await collect(generation); } finally { zone.classList.remove('busy'); }
        pump();
    }

    // ── Exporting ─────────────────────────────────────────────────────────────
    function table(separator, quote) {
        // A leading = + - @ would make a spreadsheet run the cell as a formula.
        const safe = v => String(v).replace(/^[=+\-@\t\r]/, "'$&");
        const cell = quote ? v => `"${safe(v).replace(/"/g, '""')}"` : v => safe(v).replace(/[\t\n]/g, ' ');
        const lines = [['file', 'size', 'hash', 'error'].join(separator)];
        for (const r of results) {
            lines.push([r.path, r.size, r.hash || '', r.error || ''].map(cell).join(separator));
        }
        return lines.join('\n') + '\n';
    }

    async function copyText(text, button) {
        try {
            await navigator.clipboard.writeText(text);
        } catch (e) {
            const area = document.createElement('textarea');
            area.value = text;
            document.body.appendChild(area);
            area.select();
            document.execCommand('copy');
            area.remove();
        }
        const label = button.textContent;
        button.classList.add('copied');
        button.textContent = 'Copied';
        setTimeout(() => { button.textContent = label; button.classList.remove('copied'); }, 1200);
    }

    // ── Events ────────────────────────────────────────────────────────────────
    ['dragenter', 'dragover'].forEach(type => zone.addEventListener(type, e => {
        e.preventDefault();
        zone.classList.add('over');
    }));
    ['dragleave', 'dragend'].forEach(type => zone.addEventListener(type, () => zone.classList.remove('over')));
    zone.addEventListener('drop', e => {
        e.preventDefault();
        zone.classList.remove('over');
        const transfer = e.dataTransfer;
        start(gen => collectDrop(transfer, gen));
    });
    // A file dropped beside the zone would otherwise replace the page.
    window.addEventListener('dragover', e => e.preventDefault());
    window.addEventListener('drop', e => e.preventDefault());

    for (const id of ['demo-files', 'demo-folder']) {
        $(id).addEventListener('change', e => {
            const files = [...e.target.files];
            e.target.value = '';
            start(async gen => files.forEach(f => add(f, f.webkitRelativePath || f.name, gen)));
        });
    }

    rowsEl.addEventListener('click', e => {
        if (e.target.classList.contains('demo-hash')) copyText(e.target.textContent, e.target);
    });
    $('demo-copy').addEventListener('click', e => copyText(table('\t', false), e.target));
    $('demo-csv').addEventListener('click', () => {
        const link = document.createElement('a');
        link.href = URL.createObjectURL(new Blob([table(',', true)], { type: 'text/csv' }));
        link.download = 'oshash.csv';
        link.click();
        setTimeout(() => URL.revokeObjectURL(link.href), 1000);
    });
    $('demo-clear').addEventListener('click', () => {
        generation++;
        queue = [];
        results.length = 0;
        pendingRows = [];
        skipped = 0;
        rowsEl.textContent = '';
        render();
    });
})();
