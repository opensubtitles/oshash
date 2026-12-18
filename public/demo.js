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
    const statsEl = $('demo-stats');
    const skippedEl = $('demo-skipped');
    const results = [];      // { path, size, ms, hash, error }
    let skipped = 0;         // files left out by the video filter
    let skippedTypes = {};   // their extensions, with counts
    let found = 0;           // files found, including skipped ones
    let scanning = 0;        // folder reads in progress
    let scanMs = 0;          // time spent reading folders
    let activeMs = 0;        // time spent busy, over all runs since Clear
    let activeSince = 0;     // start of the current busy period, 0 when idle
    let ticker = 0;
    let queue = [];
    let running = 0;
    let pendingRows = [];
    let generation = 0;      // bumped by Clear, so work started before it is dropped

    const isVideo = name => VIDEO.has(name.slice(name.lastIndexOf('.') + 1).toLowerCase());

    const count = n => n.toLocaleString('en-US');
    const formatMs = ms => (ms < 1000 ? `${ms < 10 ? ms.toFixed(1) : Math.round(ms)} ms` : `${(ms / 1000).toFixed(2)} s`);

    function reason(error) {
        if (/could not open/i.test(error)) return 'could not open';
        if (/too small/i.test(error)) return 'too small';
        if (/placeholder/i.test(error)) return 'placeholder';
        if (/short read/i.test(error)) return 'short read';
        return 'unreadable';
    }

    // ── Timing ────────────────────────────────────────────────────────────────
    const busy = () => scanning > 0 || queue.length > 0 || running > 0;
    const elapsed = () => activeMs + (activeSince ? performance.now() - activeSince : 0);

    function markBusy() {
        if (activeSince) return;
        activeSince = performance.now();
        ticker = setInterval(scheduleRender, 250);   // keep the clock moving
    }

    function markIdleIfDone() {
        if (!activeSince || busy()) return;
        activeMs += performance.now() - activeSince;
        activeSince = 0;
        clearInterval(ticker);
        scheduleRender();
    }

    function formatSize(n) {
        const units = ['B', 'KB', 'MB', 'GB', 'TB'];
        let i = 0;
        while (n >= 1024 && i < units.length - 1) { n /= 1024; i++; }
        return `${i ? n.toFixed(n < 10 ? 2 : 1) : n} ${units[i]}`;
    }

    // ── Collecting files ──────────────────────────────────────────────────────
    const OPEN_AT_ONCE = 16;   // browsers can fail when many files are opened at once
    let opening = 0;
    const openWaiters = [];

    async function limitOpening(fn) {
        while (opening >= OPEN_AT_ONCE) await new Promise(resolve => openWaiters.push(resolve));
        opening++;
        try {
            return await fn();
        } finally {
            opening--;
            const next = openWaiters.shift();
            if (next) next();
        }
    }

    // Counts a file; false if the video filter leaves it out. Uses only the name,
    // so a dropped file that is skipped is never opened.
    function accept(name, gen) {
        if (gen !== generation) return false;
        found++;
        if (videoOnly.checked && !isVideo(name)) {
            skipped++;
            const dot = name.lastIndexOf('.');
            const type = dot > 0 ? name.slice(dot).toLowerCase() : '(no extension)';
            skippedTypes[type] = (skippedTypes[type] || 0) + 1;
            scheduleRender();
            return false;
        }
        return true;
    }

    function enqueue(file, path) {
        queue.push({ file, path: path || file.name });
        pump();      // start hashing while the folders are still being read
    }

    // A file or folder that could not be read is listed, not silently dropped.
    function failed(path, error, gen) {
        if (gen !== generation) return;
        const why = (error && (error.message || error.name)) || String(error);
        const result = { path, size: 0, ms: 0, error: `Could not open: ${why}` };
        results.push(result);
        pendingRows.push(result);
        scheduleRender();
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
        if (gen !== generation) return;
        const path = entry.fullPath.replace(/^\//, '');
        if (entry.isFile) {
            if (!accept(entry.name, gen)) return;
            try {
                const file = await limitOpening(() => new Promise((resolve, reject) => entry.file(resolve, reject)));
                if (gen === generation) enqueue(file, path);
            } catch (e) {
                failed(path, e, gen);
            }
        } else if (entry.isDirectory) {
            let children;
            try {
                children = await readAllEntries(entry.createReader());
            } catch (e) {
                return failed(`${path}/`, e, gen);
            }
            // Files of one folder are opened in parallel (OPEN_AT_ONCE at a time),
            // subfolders one by one.
            await Promise.all(children.filter(c => c.isFile).map(c => walk(c, gen)));
            for (const child of children) if (child.isDirectory) await walk(child, gen);
        }
    }

    async function collectDrop(dataTransfer, gen) {
        // Entries must be taken before the first await: the list empties afterwards.
        const entries = [...dataTransfer.items]
            .map(item => (item.webkitGetAsEntry ? item.webkitGetAsEntry() : null));
        if (entries.some(Boolean)) {
            for (const entry of entries) if (entry) await walk(entry, gen);
        } else {
            for (const file of dataTransfer.files) if (accept(file.name, gen)) enqueue(file, file.name);
        }
    }

    // ── Hashing ───────────────────────────────────────────────────────────────
    function pump() {
        while (running < PARALLEL && queue.length) {
            const { file, path } = queue.shift();
            const gen = generation;
            const t0 = performance.now();
            running++;
            OSHash.hashBlob(file)
                .then(hash => ({ path, size: file.size, hash }))
                .catch(e => ({ path, size: file.size, error: e.message || String(e) }))
                .then(result => {
                    running--;
                    if (gen !== generation) return pump();
                    result.ms = performance.now() - t0;
                    results.push(result);
                    pendingRows.push(result);
                    scheduleRender();
                    pump();
                    markIdleIfDone();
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
            const time = document.createElement('td');
            time.className = 'demo-time';
            time.textContent = formatMs(r.ms);
            tr.append(name, size, time, hash);
            fragment.appendChild(tr);
        }
        pendingRows = [];
        rowsEl.appendChild(fragment);

        let ok = 0, slowest = null, hashMs = 0, totalSize = 0;
        const reasons = {};
        for (const r of results) {
            if (r.error) {
                const why = reason(r.error);
                reasons[why] = (reasons[why] || 0) + 1;
            } else {
                ok++;
                hashMs += r.ms;
                totalSize += r.size;
            }
            if (!slowest || r.ms > slowest.ms) slowest = r;
        }
        const refused = results.length - ok;
        const parts = [`${count(ok)} hashed`];
        if (refused) {
            const detail = Object.entries(reasons).sort((a, b) => b[1] - a[1])
                .map(([why, n]) => `${count(n)} ${why}`).join(', ');
            parts.push(`${count(refused)} refused (${detail})`);
        }
        if (skipped) parts.push(`${count(skipped)} non-video skipped`);
        if (busy()) parts.push(scanning ? `${count(found)} files found so far…` : `${count(queue.length + running)} to go`);
        statusEl.textContent = parts.join(' · ');

        const time = elapsed();
        const stats = [`Total ${formatMs(time)}`];
        if (scanMs >= 1) stats.push(`folder scan ${formatMs(scanMs)} (${count(found)} files)`);
        if (results.length) {
            if (ok) stats.push(`${formatMs(hashMs / ok)} per file on average (up to ${PARALLEL} at once)`);
            stats.push(`slowest ${formatMs(slowest.ms)}`);
            if (time >= 1) stats.push(`${count(Math.round(results.length / (time / 1000)))} files/s`);
            const read = results.length * 2 * 65536;
            stats.push(`read ${formatSize(read)}` + (ok ? ` of ${formatSize(totalSize)}` : ''));
        }
        statsEl.textContent = stats.join(' · ');
        const types = Object.entries(skippedTypes).sort((a, b) => b[1] - a[1]);
        skippedEl.hidden = types.length === 0;
        skippedEl.textContent = 'Skipped as non-video: ' + types.slice(0, 12)
            .map(([type, n]) => `${type} ${count(n)}`).join(', ') +
            (types.length > 12 ? `, and ${types.length - 12} more types` : '') +
            '. Untick "Only video files" to hash them too.';
        statsEl.title = slowest ? `Slowest file: ${slowest.path}\n` +
            `Times include waiting for the disk; up to ${PARALLEL} files are read at once.` : '';
        $('demo-results').hidden = results.length === 0 && !skipped && !busy();
        $('demo-table').hidden = results.length === 0;
    }

    async function start(collect) {
        const gen = generation;
        const t0 = performance.now();
        markBusy();
        scanning++;
        zone.classList.add('busy');
        try {
            await collect(gen);
        } finally {
            if (gen === generation) {
                scanning--;
                scanMs += performance.now() - t0;
            }
            zone.classList.toggle('busy', scanning > 0);
        }
        pump();
        markIdleIfDone();
    }

    // ── Exporting ─────────────────────────────────────────────────────────────
    function table(separator, quote) {
        // A leading = + - @ would make a spreadsheet run the cell as a formula.
        const safe = v => String(v).replace(/^[=+\-@\t\r]/, "'$&");
        const cell = quote ? v => `"${safe(v).replace(/"/g, '""')}"` : v => safe(v).replace(/[\t\n]/g, ' ');
        const lines = [['file', 'size', 'hash', 'error', 'ms'].join(separator)];
        for (const r of results) {
            lines.push([r.path, r.size, r.hash || '', r.error || '', r.ms.toFixed(1)].map(cell).join(separator));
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
            start(async gen => files.forEach(f => {
                if (accept(f.name, gen)) enqueue(f, f.webkitRelativePath || f.name);
            }));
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
        skippedTypes = {};
        found = 0;
        scanning = 0;
        scanMs = 0;
        activeMs = 0;
        activeSince = 0;
        clearInterval(ticker);
        zone.classList.remove('busy');
        rowsEl.textContent = '';
        render();
    });
})();
