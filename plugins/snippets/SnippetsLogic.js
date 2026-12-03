// Pure plugin logic shared between the QML launcher and the nix test
// harness (tests/plugin-logic). No Qt imports in here: everything is
// plain JavaScript over its arguments so it also runs under node.
// .pragma library keeps QML from leaking document scope into this file.
.pragma library

/**
 * Turn a display name into a snippet filename (sans extension).
 * Falls back to a timestamped slug when nothing name-like remains.
 *
 * @param {string} name - display name typed in the `:s > name` save flow
 * @returns {string} filename-safe slug, e.g. "Standup update" -> "standup-update"
 */
function slugify(name) {
    let slug = name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
    if (slug.length === 0)
        slug = "snippet-" + Date.now();
    return slug;
}

/**
 * Relevance score for one snippet against a query: name prefix 100 >
 * name substring 70 > content substring 40; every query token must also
 * appear in name or content, or the snippet is vetoed (0).
 *
 * @param {{name: string, content: string}} snippet - candidate snippet
 * @param {string} lowerQuery - the query, already lowercased
 * @param {string[]} tokens - lowercased query tokens for the veto check
 * @returns {number} 0 when the snippet does not match, else its tier score
 */
function score(snippet, lowerQuery, tokens) {
    const lowerName = snippet.name.toLowerCase();
    let score = 0;
    if (lowerName.startsWith(lowerQuery))
        score = 100;
    else if (lowerName.includes(lowerQuery))
        score = 70;
    else if (snippet.content.toLowerCase().includes(lowerQuery))
        score = 40;
    else
        return 0;
    for (let i = 0; i < tokens.length; i++) {
        if (!lowerName.includes(tokens[i]) && !snippet.content.toLowerCase().includes(tokens[i]))
            return 0;
    }
    return score;
}

/**
 * Parse the framed directory-scan stream: records separated by \x1e,
 * filename split from content by \x1f, so arbitrary multiline content
 * round-trips safely. Oversized files arrive as "\x01TOO_LARGE\x01<size>"
 * instead of content and are listed as inert hints (content never loaded
 * into QML).
 *
 * @param {string} text - raw framed stream from the Quickshell.Io scan
 * @returns {{fileName: string, name: string, content: string, oversized: boolean, preview: string}[]} parsed records, scan order
 */
function parseScanRecords(text) {
    const parsed = [];
    const records = text.split("\x1e");
    for (let i = 0; i < records.length; i++) {
        const record = records[i];
        if (!record || record.length === 0)
            continue;
        const sep = record.indexOf("\x1f");
        if (sep < 0)
            continue;
        const fileName = record.slice(0, sep);
        const content = record.slice(sep + 1);
        const oversized = content.startsWith("\x01TOO_LARGE\x01");
        const oversizeBytes = oversized ? (parseInt(content.slice(11), 10) || 0) : 0;
        const name = fileName.replace(/\.txt$/i, "");
        const lineCount = oversized ? 1 : content.replace(/\n+$/, "").split("\n").length;
        let preview;
        if (!oversized) {
            let pv = content.split("\n")[0] || "";
            pv = pv.trim();
            if (pv.length > 80)
                pv = pv.slice(0, 80) + "…";
            if (pv.length === 0)
                pv = content.trim().length > 0 ? "(multiline)" : "(empty)";
            preview = pv;
        } else {
            preview = "(too large: " + Math.round(oversizeBytes / 1024) + " KB — not listed; open the file directly)";
        }
        if (lineCount > 1)
            preview = preview + "  ·  " + lineCount + " lines";
        parsed.push({
            fileName: fileName,
            name: name,
            content: oversized ? "" : content,
            oversized: oversized,
            preview: preview
        });
    }
    return parsed;
}

/**
 * Recency-first ordering comparator; alphabetical among the never-used.
 *
 * @param {{fileName: string, name: string}} a - left snippet
 * @param {{fileName: string, name: string}} b - right snippet
 * @param {string[]} recentFiles - most-recent-first filenames
 * @returns {number} comparator result (<0 sorts a first)
 */
function recencyCompare(a, b, recentFiles) {
    const ra = recentFiles.indexOf(a.fileName);
    const rb = recentFiles.indexOf(b.fileName);
    if (ra !== -1 || rb !== -1)
        return (ra === -1 ? 1 : 0) - (rb === -1 ? 1 : 0) || ra - rb;
    return a.name.localeCompare(b.name);
}

/**
 * Most-recent-first, deduped recents list, capped at 10.
 *
 * @param {string[]} recentFiles - current recents (not mutated)
 * @param {string} fileName - snippet just used
 * @returns {string[]} updated recents, `fileName` at the front
 */
function updatedRecents(recentFiles, fileName) {
    const next = recentFiles.filter(function (f) { return f !== fileName; });
    next.unshift(fileName);
    if (next.length > 10)
        next.length = 10;
    return next;
}

/**
 * Normalize recents loaded from plugin state: keep only non-empty strings,
 * drop duplicates (first occurrence wins), cap at 10. Anything that is not
 * an array — a corrupt or older state file — becomes an empty list.
 *
 * @param {*} value - raw value read from `loadPluginState`
 * @returns {string[]} safe most-recent-first filename list
 */
function sanitizeRecents(value) {
    if (!Array.isArray(value))
        return [];
    const out = [];
    for (let i = 0; i < value.length; i++) {
        const name = value[i];
        if (typeof name !== "string" || name.trim().length === 0)
            continue;
        if (out.indexOf(name) !== -1)
            continue;
        out.push(name);
        if (out.length === 10)
            break;
    }
    return out;
}

/**
 * Recency-first copy of parsed scan records.
 *
 * @param {Array<{fileName: string, name: string}>} records - parsed snippets
 * @param {string[]} recentFiles - most-recent-first filenames
 * @returns {Array} new array (input untouched), recents first, then alphabetical
 */
function sortByRecency(records, recentFiles) {
    return records.slice().sort(function (a, b) {
        return recencyCompare(a, b, recentFiles);
    });
}
