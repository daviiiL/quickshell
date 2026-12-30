var cache = null;

function rx() {
    if (!cache)
        cache = {
            fence: /^(\s*)(`{3,}|~{3,})(.*)$/,
            scheme: /^([a-z][a-z0-9+.-]*):/i,
            headingMark: /^ {0,3}(#{1,6})(?:[ \t]|$)/,
            item: /^( *)([-*+]|\d{1,9}[.)])(?:[ \t]+(?![ \t])(.*))?$/,
            quote: /^ {0,3}>[ \t]?(.*)$/,
            sepCell: /^:?-+:?$/,
            lineBreak: /<br[ \t]*\/?>/i,
            wordChar: /[A-Za-z0-9]/,
            entity: /^&(#[xX][0-9a-fA-F]{1,6}|#[0-9]{1,7}|[A-Za-z][A-Za-z0-9]{1,31});/,
            hidden: /[\u0000-\u001f\u007f-\u00a0\u00ad\u034f\u0600-\u0605\u061c\u06dd\u070f\u08e2\u115f\u1160\u1680\u17b4\u17b5\u180b-\u180f\u2000-\u200f\u2028-\u202f\u205f-\u206f\u3000\u3164\ufe00-\ufe0f\ufeff\uffa0\ufff0-\uffff\ud800-\udfff]/,
            hiddenAll: /[\u0000-\u001f\u007f-\u00a0\u00ad\u034f\u0600-\u0605\u061c\u06dd\u070f\u08e2\u115f\u1160\u1680\u17b4\u17b5\u180b-\u180f\u2000-\u200f\u2028-\u202f\u205f-\u206f\u3000\u3164\ufe00-\ufe0f\ufeff\uffa0\ufff0-\uffff\ud800-\udfff]/g,
            unsafe: /[ \\\u0000-\u001f\u007f-\u00a0\u00ad\u034f\u0600-\u0605\u061c\u06dd\u070f\u08e2\u115f\u1160\u1680\u17b4\u17b5\u180b-\u180f\u2000-\u200f\u2028-\u202f\u205f-\u206f\u3000\u3164\ufe00-\ufe0f\ufeff\uffa0\ufff0-\uffff\ud800-\udfff]/,
            authority: /^https?:\/\/([^\/?#]*)/i,
            host: /^(?:\[[0-9A-Fa-f:.]{2,45}\]|[^\s:@\[\]%\\\/?#]+)(?::[0-9]{1,5})?$/,
            address: /^[^\s@,;:<>()\[\]"'\\?&#%\/]+@[^\s@,;:<>()\[\]"'\\?&#%\/]+$/,
            escapable: "\\`*_{}[]()#+-.!|<>~",
            entities: {
                amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: "\u00a0", copy: "\u00a9", reg: "\u00ae", trade: "\u2122",
                hellip: "\u2026", mdash: "\u2014", ndash: "\u2013", lsquo: "\u2018", rsquo: "\u2019", ldquo: "\u201c", rdquo: "\u201d",
                sbquo: "\u201a", bdquo: "\u201e", bull: "\u2022", middot: "\u00b7", times: "\u00d7", divide: "\u00f7", deg: "\u00b0",
                plusmn: "\u00b1", larr: "\u2190", rarr: "\u2192", uarr: "\u2191", darr: "\u2193", harr: "\u2194", lArr: "\u21d0",
                rArr: "\u21d2", hArr: "\u21d4", le: "\u2264", ge: "\u2265", ne: "\u2260", asymp: "\u2248", equiv: "\u2261",
                infin: "\u221e", micro: "\u00b5", para: "\u00b6", sect: "\u00a7", cent: "\u00a2", pound: "\u00a3", yen: "\u00a5",
                euro: "\u20ac", laquo: "\u00ab", raquo: "\u00bb", frac12: "\u00bd", frac14: "\u00bc", frac34: "\u00be",
                sup1: "\u00b9", sup2: "\u00b2", sup3: "\u00b3", iexcl: "\u00a1", iquest: "\u00bf", check: "\u2713", cross: "\u2717",
                alpha: "\u03b1", beta: "\u03b2", gamma: "\u03b3", delta: "\u03b4", epsilon: "\u03b5", theta: "\u03b8",
                lambda: "\u03bb", mu: "\u03bc", pi: "\u03c0", sigma: "\u03c3", tau: "\u03c4", phi: "\u03c6", omega: "\u03c9",
                Delta: "\u0394", Sigma: "\u03a3", Pi: "\u03a0", Omega: "\u03a9",
            },
        };
    return cache;
}

var MAX_FORMAT_CHARS = 49152;
var MAX_BLOCK_CHARS = 2048;
var MAX_LINES = 64;
var MAX_SCAN_LINES = 1024;
var MAX_SYMBOLS = 96;
var MAX_PRIOR_SYMBOLS = 64;
var MAX_PARTS = 384;
var BASE_PARTS = 64;
var CHARS_PER_PART = 112;
var MAX_DEFS = 64;
var MAX_LANG = 64;
var PAGE_CHARS = 1200;
var SYMBOL_PAGE = 320;
var TABLE_MAX_COLS = 12;
var TABLE_MAX_ROWS = 28;
var TABLE_MAX_CELLS = 168;
var TABLE_MAX_CHARS = 2048;
var TABLE_BUDGET_CELLS = 512;
var TABLE_LABEL = "Table shown as plain text";
var OVERFLOW_NOTE = "Large content shown as plain text";
var MAX_OUT_FACTOR = 32;
var MAX_OUT_BASE = 512;
var MAX_TAGS = 320;
var STEP_FACTOR = 12;
var MAX_DEPTH = 8;
var CURSOR = " \u258d";

function limits() {
    return { maxFormatChars: MAX_FORMAT_CHARS, maxBlockChars: MAX_BLOCK_CHARS, maxLines: MAX_LINES, maxParts: MAX_PARTS,
        maxScanLines: MAX_SCAN_LINES, maxSymbols: MAX_SYMBOLS, maxPriorSymbols: MAX_PRIOR_SYMBOLS,
        maxDefs: MAX_DEFS, maxLang: MAX_LANG, pageChars: PAGE_CHARS, symbolPage: SYMBOL_PAGE, tableMaxCols: TABLE_MAX_COLS, tableMaxRows: TABLE_MAX_ROWS,
        tableMaxCells: TABLE_MAX_CELLS, tableMaxChars: TABLE_MAX_CHARS, tableBudgetCells: TABLE_BUDGET_CELLS,
        maxOutFactor: MAX_OUT_FACTOR, maxOutBase: MAX_OUT_BASE, maxTags: MAX_TAGS, stepFactor: STEP_FACTOR };
}

function normalize(text) {
    return String(text === undefined || text === null ? "" : text).replace(/\r\n?/g, "\n");
}

function isSpace(code) {
    return code === 32 || (code >= 9 && code <= 13);
}

function trimEnd(text) {
    let end = text.length;
    while (end > 0 && isSpace(text.charCodeAt(end - 1))) end--;
    return end === text.length ? text : text.slice(0, end);
}

function trimBlank(text) {
    let start = 0;
    for (;;) {
        const nl = text.indexOf("\n", start);
        if (nl < 0 || text.slice(start, nl).trim()) break;
        start = nl + 1;
    }
    return trimEnd(start ? text.slice(start) : text);
}

function spend(ctx, steps) {
    ctx.budget.left -= steps;
    if (ctx.budget.left < 0) throw new Error("markdown budget");
}

function blocks(text, streaming) {
    const raw = String(text ?? ""), out = [];
    let from = 0;
    function prose(to) {
        const body = trimBlank(normalize(raw.slice(from, to)));
        if (body) out.push({ kind: "prose", text: body });
    }
    for (const p of plan(raw, { streaming: streaming, fencesOnly: true }).parts) {
        if (p.kind !== "code") continue;
        prose(p.start);
        out.push({ kind: "code", lang: p.lang, text: payload(p), closed: p.closed });
        from = p.after;
    }
    prose(raw.length);
    return out;
}

function definition(line) {
    let i = 0;
    while (i < 3 && line.charCodeAt(i) === 32) i++;
    if (line.charCodeAt(i) !== 91) return null;
    const close = line.indexOf("]", i + 1);
    if (close <= i + 1 || line.charCodeAt(close + 1) !== 58) return null;
    const rest = line.slice(close + 2).trim();
    let end = 0;
    while (end < rest.length && !isSpace(rest.charCodeAt(end))) end++;
    let url = rest.slice(0, end);
    const title = rest.slice(end).trim(), q = title.charAt(0), last = title.charAt(title.length - 1);
    if (title && !(title.length > 1 && ((q === '"' && last === '"') || (q === "'" && last === "'") || (q === "(" && last === ")")))) return null;
    if (url.charAt(0) === "<" && url.charAt(url.length - 1) === ">") url = url.slice(1, -1);
    if (!url || url.indexOf("<") >= 0 || url.indexOf(">") >= 0) return null;
    return { key: line.slice(i + 1, close).toLowerCase(), url: url };
}

function heading(line) {
    const m = rx().headingMark.exec(line);
    if (!m) return null;
    let body = line.slice(m[0].length).trim(), end = body.length;
    while (end > 0 && body.charCodeAt(end - 1) === 35) end--;
    if (end < body.length && (end === 0 || isSpace(body.charCodeAt(end - 1)))) body = trimEnd(body.slice(0, end));
    return { level: m[1].length, body: body };
}

function isRule(line) {
    let mark = 0, count = 0;
    for (let i = 0; i < line.length; ++i) {
        const c = line.charCodeAt(i);
        if (c === 32 || c === 9) {
            if (!count && (c === 9 || i > 2)) return false;
            continue;
        }
        if ((c !== 45 && c !== 42 && c !== 95) || (mark && c !== mark)) return false;
        mark = c;
        count++;
    }
    return count >= 3;
}

function cells(line) {
    let row = line.trim();
    if (row.charAt(0) === "|") row = row.slice(1);
    if (row.charAt(row.length - 1) === "|" && row.charAt(row.length - 2) !== "\\") row = row.slice(0, -1);
    const out = [];
    let cell = "", ticks = false;
    for (let i = 0; i < row.length; ++i) {
        const ch = row.charAt(i);
        if (ch === "\\" && row.charAt(i + 1) === "|") {
            cell += "|";
            i++;
        } else if (ch === "|" && !ticks) {
            out.push(cell.trim());
            cell = "";
        } else {
            if (ch === "`") ticks = !ticks;
            cell += ch;
        }
    }
    out.push(cell.trim());
    return out;
}

function tableAt(lines, i) {
    if (i + 1 >= lines.length || lines[i].indexOf("|") < 0 || lines[i + 1].indexOf("-") < 0) return false;
    const marks = cells(lines[i + 1]), re = rx().sepCell;
    for (let k = 0; k < marks.length; ++k)
        if (!re.test(marks[k])) return false;
    return marks.length === cells(lines[i]).length;
}

function edge(text, at) {
    const ch = text.charCodeAt(at - 1);
    return (ch >= 0xd800 && ch <= 0xdbff && at < text.length) || (ch === 13 && text.charCodeAt(at) === 10) ? at - 1 : at;
}

function page(text, index, from, size) {
    const step = size || PAGE_CHARS, at = (from || 0) + index * step;
    return text.slice(edge(text, at), edge(text, at + step));
}

function fitsTable(cols, rows, size, used) {
    return cols <= TABLE_MAX_COLS && rows <= TABLE_MAX_ROWS && size <= TABLE_MAX_CHARS
        && cols * rows <= TABLE_MAX_CELLS && used + cols * rows <= TABLE_BUDGET_CELLS;
}

function tableCells(text) {
    if (text.length > TABLE_MAX_CHARS) return [];
    const lines = trimEnd(text).split("\n");
    if (!tableAt(lines, 0)) return [];
    const cols = cells(lines[0]).length, out = [];
    if (!fitsTable(cols, lines.length - 1, text.length, 0)) return [];
    for (let i = 0; i < lines.length; ++i) {
        if (i === 1) continue;
        const row = cells(lines[i]);
        if (row.length > cols) return [];
        for (let j = 0; j < row.length; ++j)
            out.push({ row: i ? i - 1 : 0, col: j, text: row[j] });
    }
    return out;
}

function columnDocuments(block) {
    const rows = [], heights = [], columns = [];
    for (const c of tableCells(block.text)) {
        const lines = c.text.split(rx().lineBreak).map(line => line.trim());
        if (!rows[c.row]) rows[c.row] = [];
        rows[c.row][c.col] = lines;
        heights[c.row] = Math.max(heights[c.row] || 1, lines.length);
    }
    if (!rows.length) return columns;
    const align = cells(trimEnd(block.text).split("\n", 2)[1]).map(mark => {
        const right = mark.endsWith(":");
        if (mark.startsWith(":")) return right ? "center" : "left";
        return right ? "right" : "";
    });
    const breaks = [];
    for (let i = 1, line = 0; i < heights.length - 1; ++i)
        breaks.push(line += heights[i]);
    Object.defineProperty(columns, "breaks", { value: breaks });
    for (let group = 0; group < Math.min(2, rows.length); ++group) {
        for (let col = 0; col < rows[0].length; ++col) {
            const lines = [];
            for (let row = group; row < (group ? rows.length : 1); ++row) {
                const cell = rows[row][col] || [];
                for (let i = 0; i < heights[row]; ++i) lines.push(cell[i] || "");
            }
            const text = lines.join("\n");
            if (lines.length > MAX_LINES || text.length > MAX_BLOCK_CHARS) return [];
            columns.push({ row: group, col: col, cell: true, align: align[col], lines: lines, text: text, refs: block.refs });
        }
    }
    return columns;
}

function tableColumns(block, style) {
    if (!block.columns) Object.defineProperty(block, "columns", { value: columnDocuments(block) });
    for (const doc of block.columns) {
        renderPart(doc, style || (doc.memo && doc.memo.style));
        if (doc.memo.overflow) return [];
    }
    return block.columns;
}

function tableView(block, style) {
    const columns = tableColumns(block, style);
    return columns.length ? Object.assign({}, block, { columns: columns, breaks: columns.breaks })
        : part("literal", block.source, false, block.start, null, TABLE_LABEL);
}

function codeText(raw, indent) {
    const text = normalize(raw);
    if (!indent) return text;
    return text.replace(/(^|\n)([ \t]+)/g, function (_, br, space) { return br + space.slice(indent); });
}

function payload(p) {
    return p.kind === "code" ? codeText(p.text, p.indent) : p.text;
}

function windowText(p, offset, size) {
    const raw = p.raw || p.text, from = p.from || 0;
    const at = edge(raw, from + offset), end = Math.min(p.end ?? raw.length, edge(raw, from + offset + size));
    const slice = raw.slice(at, end);
    if (!p.indent || at === from) return codeText(slice, p.indent);
    let i = at;
    while (i > from && at - i < p.indent && /[ \t]/.test(raw.charAt(i - 1))) --i;
    const cut = i === from || /[\r\n]/.test(raw.charAt(i - 1)) ? p.indent - (at - i) : 0;
    return codeText("_" + slice.replace(/^[ \t]+/, spaces => spaces.slice(cut)), p.indent).slice(1);
}

function symbols(text) {
    return (text.match(/[\ud800-\udbff\u2600-\u27bf\ufe0f]|&#/g) || []).length;
}

function part(kind, text, open, start, refs, lang) {
    return { kind: kind, start: start, text: text, open: open, refs: refs || {}, lang: lang || "", indent: 0,
        pageSize: /[\ud800-\udbff\u2600-\u27bf\ufe0f]/.test(text) ? SYMBOL_PAGE : PAGE_CHARS };
}

function commit(s, p) {
    if (!s.fencesOnly) s.symbols += p.kind === "code" ? s.codeSymbols : symbols(p.text.slice(0, MAX_BLOCK_CHARS));
    s.parts[s.count++] = p;
    s.kind = "";
    s.lines = [];
    s.size = 0;
}

function recordDefinition(s, def) {
    s.definitions++;
    if (def.key === "__proto__" || Object.prototype.hasOwnProperty.call(s.refs, def.key)) return;
    s.refs = Object.assign({}, s.refs);
    s.refs[def.key] = decodeEntities(def.url);
}

function closeBlock(s) {
    if (!s.kind) return;
    const text = trimEnd(s.lines.join("\n"));
    const table = s.kind === "table", rows = s.lines.length - 1;
    const defs = s.kind === "list" && text.indexOf("]:") >= 0 ? s.lines.map(definition).filter(Boolean) : [];
    if (text.length > MAX_BLOCK_CHARS || symbols(text) > MAX_SYMBOLS || s.definitions + defs.length > MAX_DEFS ||
            (table && (s.ragged || !fitsTable(s.cols, rows, s.size, s.cells) || /[\u2028\u2029]/.test(text) ||
                text.split(rx().lineBreak).length + rows > MAX_LINES))) {
        commit(s, part("literal", s.raw.slice(s.start, s.end), false, s.start, null, table ? TABLE_LABEL : OVERFLOW_NOTE));
        return;
    }
    for (const def of defs) recordDefinition(s, def);
    if (table) s.cells += s.cols * rows;
    const p = part(table ? "table" : "prose", text, false, s.start, s.refs);
    if (table) p.source = s.raw.slice(s.start, s.end);
    if (text.indexOf("][") >= 0) s.candidates.push(p);
    p.heading = s.kind === "prose" && !!heading(text.split("\n", 1)[0]);
    p.paragraph = s.kind === "prose" && !p.heading && !isRule(text);
    if (!table && !p.paragraph) p.sourceEnd = s.end;
    p.lineCount = s.lines.length;
    commit(s, p);
}

function literalRest(s, start) {
    s.kind = "literal";
    s.start = start;
    s.lines = [];
}

function full(s, at) {
    return !s.fencesOnly && (at >= MAX_FORMAT_CHARS || s.count >= MAX_PARTS ||
        s.count >= BASE_PARTS + Math.floor(at / CHARS_PER_PART) || s.symbols >= MAX_PRIOR_SYMBOLS);
}

function pushLine(s, line, at, formatted) {
    const size = s.size + line.length + (s.lines.length ? 1 : 0);
    if (size > MAX_BLOCK_CHARS || s.lines.length >= MAX_LINES) return literalRest(s, s.start);
    s.size = size;
    s.previousEnd = s.end;
    s.end = at + line.length;
    s.lines.push(formatted ?? line);
    s.last = at;
}

function opener(line) {
    const mark = rx().fence.exec(line);
    return mark && (mark[2].charAt(0) === "~" || mark[3].indexOf("`") < 0) ? mark : null;
}

function readLine(s, line, at, next) {
    const R = rx();
    const mark = opener(line);
    if (s.fencesOnly && !mark) return;
    if (s.kind === "table") {
        if (!mark && line.indexOf("|") >= 0) {
            if (s.lines.length > TABLE_MAX_ROWS) return literalRest(s, s.start);
            s.ragged = s.ragged || cells(line).length > s.cols;
            return pushLine(s, line, at);
        }
        closeBlock(s);
    }
    const blank = !line.trim();
    const item = R.item.exec(line), quote = R.quote.test(line), head = R.headingMark.test(line);
    const indent = line.charAt(0) === " " || line.charAt(0) === "\t";
    const prev = s.lines[s.lines.length - 1];
    if (s.kind === "list" && !mark && (blank || indent || item || (prev && !quote && !head && !isRule(line))))
        return pushLine(s, line, at, blank ? "" : line);
    if (s.kind === "quote" && !blank && !mark && (quote || (!head && !item && !isRule(line))))
        return pushLine(s, line, at, quote ? line : "> " + line);
    if (s.kind === "prose" && prev && !mark && tableAt([prev, line], 0)) {
        s.lines.pop();
        s.end = s.previousEnd;
        if (s.lines.length) closeBlock(s);
        if (full(s, s.last)) return literalRest(s, s.last);
        s.start = s.last;
        s.kind = "table";
        s.lines = [prev];
        s.size = prev.length;
        s.cols = cells(prev).length;
        s.ragged = false;
        return pushLine(s, line, at);
    }
    if (s.kind === "prose" && /^ {0,3}(?:=+|-+)[ \t]*$/.test(line)) {
        s.end = at + line.length;
        s.lines = [(line.trim().charAt(0) === "=" ? "# " : "## ") + s.lines.join(" ")];
        return closeBlock(s);
    }
    const def = !mark && line.indexOf("]:") > 0 ? definition(line) : null;
    const list = item && item[1].length <= 3 && item[3] !== undefined && (s.kind !== "prose" || item[2].length === 1 || item[2].slice(0, -1) === "1");
    const single = head || isRule(line);
    if (s.kind !== "prose" || blank || mark || quote || list || single || def) closeBlock(s);
    if (blank) return;
    if (full(s, at)) return literalRest(s, at);
    if (def) {
        if (s.definitions >= MAX_DEFS) return literalRest(s, at);
        return recordDefinition(s, def);
    }
    if (mark) {
        s.kind = "code";
        s.openAt = at;
        s.start = next;
        s.mark = mark[2];
        s.closer = new RegExp("[\\r\\n][^\\S\\r\\n]*" + s.mark.charAt(0) + "{" + s.mark.length + ",}[^\\S\\r\\n]*(?=[\\r\\n]|$)", "g");
        s.run = 0;
        s.trailing = false;
        s.indent = mark[1].length;
        s.lang = mark[3].trim().split(/\s+/)[0].slice(0, s.fencesOnly ? line.length : MAX_LANG);
        return;
    }
    if (!s.kind) {
        s.start = at;
        s.kind = quote ? "quote" : list && !single ? "list" : "prose";
    }
    pushLine(s, line, at);
    if (single) closeBlock(s);
}

function rangeText() {
    return this.raw.slice(this.from, this.end);
}

function rangePart(s, end, open) {
    const code = s.kind === "code", start = code ? s.openAt : s.start;
    const p = part(s.kind, "", open, start, null, code ? s.lang : OVERFLOW_NOTE);
    if (code) p.indent = s.indent;
    let pos = Math.max(s.start, s.offset);
    if (s.compactAt !== s.start) {
        pos = s.start;
        s.compactAt = s.start;
        s.compact = false;
        s.codeSymbols = 0;
    }
    if (code && pos < s.start + MAX_BLOCK_CHARS && !s.fencesOnly)
        s.codeSymbols += (s.raw.slice(pos, Math.min(s.start + MAX_BLOCK_CHARS, end)).match(/[\ud800-\udbff\u2600-\u27bf\ufe0f]/g) || []).length;
    if (!s.compact) s.compact = /[\ud800-\udbff\u2600-\u27bf\ufe0f]/.test(s.raw.slice(pos, end));
    if (s.compact) p.pageSize = SYMBOL_PAGE;
    if (!open) {
        p.text = s.raw.slice(s.start, end);
        return p;
    }
    p.raw = s.raw;
    p.from = s.start;
    p.end = end;
    Object.defineProperty(p, "text", { enumerable: true, get: rangeText });
    return p;
}

function beforeCloser(s) {
    let end = s.line;
    if (end > s.start && s.raw.charAt(end - 1) === "\n") end--;
    if (end > s.start && s.raw.charAt(end - 1) === "\r") end--;
    return end;
}

function afterLine(raw, end) {
    if (end === raw.length) return end;
    return end + (raw.charAt(end) === "\r" && raw.charAt(end + 1) === "\n" ? 2 : 1);
}

function markerFragment(s, fragment) {
    if (s.run < 0) return;
    const m = /^(\s*)(?:(`+|~+)(\s*))?$/.exec(fragment);
    if (!m || (m[2] && (m[2][0] !== s.mark[0] || s.trailing || (s.run && m[1])))) {
        s.run = -1;
        return;
    }
    if (m[2]) s.run += m[2].length;
    if (s.run && (m[3] || !m[2] && m[1])) s.trailing = true;
}

function scanCode(s, pos, n, streaming, newline) {
    const raw = s.raw;
    if (pos > s.line) {
        newline.lastIndex = pos;
        const match = newline.exec(raw), end = match ? match.index : n;
        if (s.run >= 0) markerFragment(s, raw.slice(pos, end));
        if (end === n && streaming) return -1;
        if (s.run >= s.mark.length) return end;
        if (end === n) return -1;
        s.line = pos = afterLine(raw, end);
    }
    s.closer.lastIndex = pos - 1;
    const close = s.closer.exec(raw);
    if (close) {
        s.line = close.index + 1;
        if (!streaming || s.closer.lastIndex < n) return s.closer.lastIndex;
    } else {
        const added = raw.slice(pos, n);
        s.line = pos + Math.max(added.lastIndexOf("\n"), added.lastIndexOf("\r")) + 1;
    }
    s.run = 0;
    s.trailing = false;
    markerFragment(s, raw.slice(s.line, n));
    return -1;
}

function preview(s, n) {
    const at = s.kind ? s.start : s.line;
    const line = s.raw.slice(s.line, n), mark = opener(line);
    const body = normalize(s.raw.slice(at, mark ? s.line : n));
    if (!s.fencesOnly && (body || !mark && !s.count)) {
        const wait = s.kind === "table" || s.kind === "list" || s.kind === "quote" || rx().quote.test(line) || rx().item.test(line)
            || (body.indexOf("|") >= 0 && body.indexOf("\n") >= 0);
        const large = body.length > MAX_BLOCK_CHARS || symbols(body) > MAX_SYMBOLS;
        s.parts.push(part(large ? "literal" : wait ? "source" : "prose", large || wait ? s.raw.slice(at, mark ? s.line : n) : body,
            true, at, s.refs, large ? OVERFLOW_NOTE : s.kind === "table" ? "table" : "markdown"));
    }
    if (mark) {
        const p = part("code", "", true, s.line, null, mark[3].trim().split(/\s+/)[0].slice(0, s.fencesOnly ? line.length : MAX_LANG));
        p.after = n;
        p.closed = false;
        s.parts.push(p);
    }
}

function resolved(missing, refs) {
    return missing.some(key => Object.prototype.hasOwnProperty.call(refs, key));
}

function bindRefs(doc, refs) {
    doc.refs = refs;
    if (!doc.memo) return false;
    if (resolved(doc.memo.missing, refs)) return true;
    doc.memo.refs = refs;
    return false;
}

function finishRefs(s) {
    if (!s.definitions) return;
    for (const p of s.candidates) {
        if (p.refs === s.refs) continue;
        if (bindRefs(p, s.refs)) s.changed[p.start] = true;
        if (!p.columns) continue;
        for (let i = 0; i < p.columns.length; ++i) {
            const doc = p.columns[i];
            if (!bindRefs(doc, s.refs)) continue;
            const updated = Object.assign({}, doc);
            Object.defineProperty(updated, "memo", { configurable: true, value: doc.memo });
            p.columns[i] = updated;
            s.changed[p.start] = true;
        }
    }
}

function plan(text, options, previous) {
    const raw = String(text ?? ""), opts = options || {}, streaming = !!opts.streaming;
    const n = streaming && raw.endsWith("\r") ? raw.length - 1 : raw.length;
    const generation = opts.owner && typeof opts.appendGeneration === "string" ? opts.appendGeneration : "";
    const reuse = previous && previous.live && previous.owner === opts.owner && previous.plain === !!opts.plain &&
        previous.fencesOnly === !!opts.fencesOnly && previous.generation === generation && raw.length >= previous.offset &&
        (generation || raw.startsWith(previous.raw));
    const s = reuse ? previous : { parts: [], refs: {}, candidates: [], count: 0, lines: [], scanned: 0, symbols: 0, kind: "", line: 0, size: 0,
        offset: 0, start: 0, cells: 0, definitions: 0, owner: opts.owner, generation: generation,
        plain: !!opts.plain, fencesOnly: !!opts.fencesOnly, changed: {} };
    s.live = streaming;
    s.raw = raw;
    s.first = s.count;
    s.parts.length = s.count;
    let pos = s.next ?? 0;
    if (s.plain) {
        if (n > MAX_BLOCK_CHARS || symbols(raw) > MAX_SYMBOLS || (raw.match(/\r\n?|\n/g) || []).length + 2 > MAX_TAGS) literalRest(s, 0);
        else {
            s.parts.push(part("plain", raw, streaming, 0));
            s.count = streaming ? 0 : 1;
            s.offset = raw.length;
            return s;
        }
    }
    const newline = /[\r\n]/g;
    while (s.kind !== "literal" && (pos < n || (!streaming && s.line < n))) {
        if (s.kind === "code") {
            const end = scanCode(s, pos, n, streaming, newline);
            if (end < 0) break;
            const p = rangePart(s, beforeCloser(s), false);
            p.closed = true;
            p.after = pos = afterLine(raw, end);
            commit(s, p);
            s.line = pos;
            continue;
        }
        if (!s.fencesOnly && (full(s, s.line) || s.scanned >= MAX_SCAN_LINES)) {
            literalRest(s, s.kind ? s.start : s.line);
            break;
        }
        newline.lastIndex = pos;
        const match = newline.exec(raw), end = match ? match.index : n;
        if (!s.fencesOnly && (end - s.line > MAX_BLOCK_CHARS || end > MAX_FORMAT_CHARS)) {
            literalRest(s, s.kind ? s.start : s.line);
            break;
        }
        if (end === n && streaming) break;
        pos = afterLine(raw, end);
        s.scanned++;
        readLine(s, raw.slice(s.line, end), s.line, pos);
        s.line = pos;
    }
    if (s.kind === "literal" || s.kind === "code") {
        const code = s.kind === "code";
        const p = rangePart(s, code && s.run >= s.mark.length ? beforeCloser(s) : raw.length, streaming);
        if (code) {
            p.closed = false;
            p.after = raw.length;
        }
        s.parts.push(p);
        if (!streaming) s.count++;
    } else if (!streaming) {
        closeBlock(s);
    } else if (s.kind || s.line < n || !s.count) {
        preview(s, n);
    }
    if (!streaming) finishRefs(s);
    s.next = n;
    s.offset = raw.length;
    return s;
}

function reconcile(text, prior, options) {
    return plan(text, options, prior);
}

function documents(state) {
    if (state.live) return state.parts;
    const rows = [];
    for (const p of state.parts) {
        const last = rows[rows.length - 1];
        if (p.paragraph && last && last.paragraph && last.lineCount + p.lineCount + 1 <= MAX_LINES &&
                last.text.length + p.text.length + 2 <= MAX_BLOCK_CHARS &&
                (!last.group || last.group.length < 16)) {
            const merged = part("prose", last.text + "\n\n" + p.text, false, last.start);
            merged.paragraph = true;
            merged.lineCount = last.lineCount + p.lineCount + 1;
            merged.group = (last.group || [last]).concat([p]);
            rows[rows.length - 1] = merged;
        } else rows.push(p);
    }
    return rows;
}

function segments(text, streaming) {
    const s = plan(text, { streaming: streaming });
    return { parts: s.parts, refs: s.refs };
}

function trimUrl(url) {
    let depth = 0, end = url.length;
    for (let i = 0; i < end; ++i) {
        const c = url.charCodeAt(i);
        if (c === 40) depth++;
        else if (c === 41) depth--;
    }
    while (end > 0) {
        const last = url.charAt(end - 1);
        if (last === ";") {
            const start = Math.max(0, end - 36), at = start + url.slice(start, end).lastIndexOf("&");
            const entity = at >= start ? entityAt(url, at) : null;
            if (entity && at + entity.size === end) break;
            end--;
        } else if (".,:!?'\"*_~".indexOf(last) >= 0) {
            end--;
        } else if (last === ")" && depth < 0) {
            depth++;
            end--;
        } else {
            break;
        }
    }
    return url.slice(0, end);
}

function structure(text) {
    const n = text.length, tick = [], sq = [], par = [], ws = [], runs = [], prevClose = [];
    let paragraph = 0, sqOpen = [], parOpen = [], lastClose = -1;
    for (let i = 0; i < n; ++i) {
        const c = text.charCodeAt(i);
        if (c === 93) {
            prevClose[i] = lastClose;
            lastClose = i;
        } else if (c === 96) {
            let end = i + 1;
            while (end < n && text.charCodeAt(end) === 96) end++;
            runs.push({ at: i, size: end - i, paragraph: paragraph });
            i = end - 1;
        } else if (c === 10) {
            let end = i + 1;
            while (end < n && (text.charCodeAt(end) === 32 || text.charCodeAt(end) === 9)) end++;
            if (end >= n || text.charCodeAt(end) === 10) paragraph++;
        }
    }
    const later = {};
    for (let k = runs.length - 1; k >= 0; --k) {
        const run = runs[k], next = later[run.size];
        if (next && next.paragraph === run.paragraph) tick[run.at] = next.at;
        later[run.size] = run;
    }
    for (let i = 0; i < n; ++i) {
        const c = text.charCodeAt(i);
        if (c === 92 && !isSpace(text.charCodeAt(i + 1))) {
            i++;
        } else if (c === 96) {
            let end = i + 1;
            while (end < n && text.charCodeAt(end) === 96) end++;
            i = (tick[i] !== undefined ? tick[i] + end - i : end) - 1;
        } else if (c === 91) {
            sqOpen.push(i);
        } else if (c === 93) {
            if (sqOpen.length) sq[sqOpen.pop()] = i;
        } else if (c === 40) {
            parOpen.push(i);
        } else if (c === 41) {
            if (parOpen.length) par[parOpen.pop()] = i;
        } else if (isSpace(c)) {
            const last = ws[ws.length - 1];
            if (last && last.end === i) last.end++;
            else ws.push({ start: i, end: i + 1 });
            if (c === 10) {
                let end = i + 1;
                while (end < n && (text.charCodeAt(end) === 32 || text.charCodeAt(end) === 9)) end++;
                if (end >= n || text.charCodeAt(end) === 10) {
                    sqOpen = [];
                    parOpen = [];
                }
            }
        }
    }
    return { tick: tick, sq: sq, par: par, ws: ws, prevClose: prevClose };
}

function spaceFrom(S, at, limit) {
    const ws = S.ws;
    let lo = 0, hi = ws.length;
    while (lo < hi) {
        const mid = (lo + hi) >> 1;
        if (ws[mid].start < at) lo = mid + 1;
        else hi = mid;
    }
    return lo < ws.length && ws[lo].start < limit ? ws[lo] : null;
}

function urlPrefixLength(text, i) {
    const c = text.charCodeAt(i);
    if (c === 104 || c === 72) {
        const head = text.substr(i, 8).toLowerCase();
        return head === "https://" ? 8 : head.slice(0, 7) === "http://" ? 7 : 0;
    }
    return (c === 119 || c === 87) && text.substr(i, 4).toLowerCase() === "www." ? 4 : 0;
}

function angleClose(text, at, to) {
    const head = text.substr(at + 1, 8).toLowerCase();
    const lead = head === "https://" ? 8 : head.slice(0, 7) === "http://" || head.slice(0, 7) === "mailto:" ? 7 : 0;
    if (!lead) return -1;
    for (let end = at + 1 + lead; end < to; ++end) {
        const c = text.charCodeAt(end);
        if (c === 62) return end > at + 1 + lead ? end : -1;
        if (isSpace(c) || c === 60) break;
    }
    return -1;
}

function linkBounds(text, at, to, S, rejectedKey) {
    const close = S.sq[at];
    if (close === undefined || close >= to) return { end: to };
    const next = close + 1, after = next < to ? text.charCodeAt(next) : 0;
    if (after !== 40 && after !== 91) return at === rejectedKey ? { end: close } : null;
    const end = after === 40 ? S.par[next] : S.sq[next];
    if (end === undefined || end >= to) return { end: to };
    if (after === 40) return { close: close, end: end, inline: true };

    const collapsed = end === next + 1;
    const keyFrom = collapsed ? at + 1 : next + 1, keyTo = collapsed ? close : end;
    if (S.prevClose[keyTo] >= keyFrom)
        return collapsed ? { end: end } : { end: close, rejectedKey: next };
    if (close === at + 1) return { end: end };
    return { close: close, end: end, keyFrom: keyFrom, keyTo: keyTo };
}

function urlBracketEnd(text, at, S, inName) {
    const before = text.charAt(at - 1);
    if (before === "!") return at;
    const field = inName || before === "=";
    if (S.sq[at] === undefined) return field ? at + 1 : at;
    let end = at, arrayEnd = at;
    while (S.sq[end] !== undefined) {
        const last = S.sq[end], next = last + 1;
        if (S.prevClose[last] >= end) {
            if (arrayEnd === at) return at;
            break;
        }
        if (text.charAt(next) === "(") break;
        if (last === end + 1 && end > at && arrayEnd === at && S.sq[next] > next + 1) {
            arrayEnd = next;
            if (next <= S.unassignedUntil) break;
        }
        end = next;
    }
    if (end === at) return at;
    if (text.charAt(end) !== "=") {
        if (!field && !/^\d*$/.test(text.slice(at + 1, S.sq[at]))) return at;
        if (arrayEnd > at) {
            S.unassignedUntil = Math.max(S.unassignedUntil || 0, end);
            end = arrayEnd;
        }
    }
    return /[\s<>]/.test(text.slice(at, end)) ? at : end;
}

function bareLinks(text, S) {
    const n = text.length, wordChar = rx().wordChar, urls = [];
    let i = 0, gt = -2, nl = -2, angleEnd = -1, rejectedKey = -1;
    function lineEnd(at) {
        if (nl !== -1 && nl < at) nl = text.indexOf("\n", at);
        return nl < 0 ? n : nl;
    }
    while (i < n) {
        const c = text.charCodeAt(i);
        if (c === 92) {
            i += 2;
        } else if (c === 96) {
            let end = i + 1;
            while (end < n && text.charCodeAt(end) === 96) end++;
            i = S.tick[i] !== undefined ? S.tick[i] + end - i : end;
        } else if (c === 60) {
            const close = angleClose(text, i, n);
            if (close >= 0) {
                i = close + 1;
                continue;
            }
            if (gt !== -1 && gt < i) gt = text.indexOf(">", i);
            if (gt >= 0 && gt < lineEnd(i)) angleEnd = gt;
            i++;
        } else if (c === 91) {
            const bounds = linkBounds(text, i, n, S, rejectedKey);
            rejectedKey = bounds && bounds.rejectedKey;
            if (!bounds) i++;
            else i = bounds.end < n ? bounds.end + 1 : lineEnd(i);
        } else {
            const prefix = i > angleEnd ? urlPrefixLength(text, i) : 0;
            if (!prefix) {
                i++;
                continue;
            }
            let end = i + prefix, host = true, inName = false;
            const ipEnd = S.sq[end];
            if (prefix !== 4 && ipEnd !== undefined && S.prevClose[ipEnd] < end && rx().host.test(text.slice(end, ipEnd + 1)))
                end = ipEnd + 1;
            while (end < n) {
                const e = text.charCodeAt(end);
                if (isSpace(e) || e === 60 || e === 62) break;
                if (e === 47 || e === 63 || e === 35) host = false;
                if (e === 63 || e === 38) inName = true;
                else if (e === 61 || e === 35) inName = false;
                if (e === 91 && linkBounds(text, end, n, S)) {
                    if (host) break;
                    const after = urlBracketEnd(text, end, S, inName);
                    if (after === end) break;
                    end = after;
                    inName = false;
                    continue;
                }
                end++;
            }
            const url = trimUrl(text.slice(i, end));
            if (!(i > 0 && wordChar.test(text.charAt(i - 1))) && url.replace(/^https?:\/\//i, "").replace(/^www\./i, ""))
                urls[i] = { url: /^www\./i.test(url) ? "https://" + url : url, end: i + url.length };
            i = end;
        }
    }
    return urls;
}

function linkify(prose) {
    const text = String(prose === undefined || prose === null ? "" : prose);
    const lines = [], offsets = [];
    let raw = 0, out = "", kept = 0;
    for (const line of text.split(/\r\n?|\n/)) {
        const def = definition(line);
        if (!def || def.key === "__proto__") {
            offsets.push(raw);
            lines.push(line);
        }
        raw = afterLine(text, raw + line.length);
    }
    function scan(body, row) {
        const urls = bareLinks(body, structure(body));
        let at = 0;
        for (const line of body.split("\n")) {
            if (at >= urls.length) break;
            const offset = offsets[row] + lines[row].indexOf(line) - at;
            const end = at + line.length;
            for (; at < end; ++at) {
                const link = urls[at];
                if (!link) continue;
                out += text.slice(kept, at + offset) + "<" + link.url + ">";
                kept = link.end + offset;
            }
            at++;
            row++;
        }
        return "";
    }
    if (lines.length === 1) scan(lines[0], 0);
    else if (lines.length) convert(lines.join("\n"), {}, { preview: true }, false, scan);
    return out + text.slice(kept);
}

function schemeOf(url) {
    const m = rx().scheme.exec(String(url === undefined || url === null ? "" : url).trim());
    return m ? m[1].toLowerCase() : "";
}

function mailto(url) {
    let rest = url.slice(7);
    const hash = rest.indexOf("#");
    if (hash >= 0) rest = rest.slice(0, hash);
    const query = rest.indexOf("?"), address = query < 0 ? rest : rest.slice(0, query);
    if (!rx().address.test(address)) return "";
    const kept = [], seen = {};
    (query < 0 ? [] : rest.slice(query + 1).split("&")).forEach(function (pair) {
        const eq = pair.indexOf("="), key = (eq < 0 ? pair : pair.slice(0, eq)).toLowerCase();
        if ((key !== "subject" && key !== "body") || seen[key]) return;
        seen[key] = true;
        kept.push(key + "=" + (eq < 0 ? "" : pair.slice(eq + 1)));
    });
    return "mailto:" + address + (kept.length ? "?" + kept.join("&") : "");
}

function safeUrl(url) {
    let u = String(url === undefined || url === null ? "" : url).trim();
    if (!u || rx().unsafe.test(u)) return "";
    if (/^www\./i.test(u)) u = "https://" + u;
    const scheme = schemeOf(u);
    if (scheme === "mailto") return mailto(u);
    if (scheme !== "http" && scheme !== "https") return "";
    const m = rx().authority.exec(u);
    if (!m || !rx().host.test(m[1]) || !/[^.\-:]/.test(m[1])) return "";
    const port = /:(\d+)$/.exec(m[1]);
    return port && +port[1] > 65535 ? "" : u;
}

function blockReason(url) {
    const u = String(url === undefined || url === null ? "" : url).trim();
    if (safeUrl(u)) return "";
    if (rx().unsafe.test(u) || /^www\./i.test(u)) return "unsafe address";
    const scheme = schemeOf(u);
    if (scheme === "http" || scheme === "https" || scheme === "mailto") return "unsafe address";
    return scheme ? scheme.slice(0, 24) : "unknown";
}

function visible(text) {
    return String(text).replace(rx().hiddenAll, function (ch) {
        return "\\u" + ("000" + ch.charCodeAt(0).toString(16).toUpperCase()).slice(-4);
    });
}

function urlParts(url) {
    const safe = safeUrl(url);
    if (!safe) return { safe: "", scheme: "", host: "", port: "", head: "Blocked link: " + blockReason(url), rest: visible(url) };
    if (schemeOf(safe) === "mailto") {
        const query = safe.indexOf("?"), head = query < 0 ? safe : safe.slice(0, query);
        return { safe: safe, scheme: "mailto", host: head.slice(head.indexOf("@") + 1), port: "", head: head, rest: query < 0 ? "" : safe.slice(query) };
    }
    const head = rx().authority.exec(safe)[0], authority = head.slice(head.indexOf("//") + 2);
    const colon = authority.charAt(0) === "[" ? authority.indexOf("]:") + 1 : authority.lastIndexOf(":");
    return {
        safe: safe, scheme: schemeOf(safe), host: colon > 0 ? authority.slice(0, colon) : authority, port: colon > 0 ? authority.slice(colon) : "",
        head: head, rest: safe.slice(head.length),
    };
}

function escapeHtml(text) {
    return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

function css(value) {
    return String(value === undefined || value === null ? "" : value).replace(/[^A-Za-z0-9 #.,%-]/g, "");
}

function entityAt(text, i) {
    const m = rx().entity.exec(text.substr(i, 36));
    if (!m) return null;
    const name = m[1];
    let ch = null;
    if (name.charAt(0) !== "#") {
        const table = rx().entities;
        if (Object.prototype.hasOwnProperty.call(table, name)) ch = table[name];
    } else {
        const hex = name.charAt(1) === "x" || name.charAt(1) === "X";
        const code = parseInt(name.slice(hex ? 2 : 1), hex ? 16 : 10);
        if (code === 9 || code === 10 || (code >= 32 && code < 0xd800) || (code >= 0xe000 && code <= 0xffff)) ch = String.fromCharCode(code);
        else if (code >= 0x10000 && code <= 0x10ffff) ch = String.fromCharCode(0xd800 + ((code - 0x10000) >> 10), 0xdc00 + ((code - 0x10000) & 0x3ff));
        if (ch !== null && code < 0x10000 && code !== 0xa0 && rx().hidden.test(ch)) ch = null;
        if (code >= 0xe0000 && code <= 0xe0fff) ch = null;
    }
    return ch === null ? null : { text: ch, size: m[0].length };
}

function decodeEntities(text, source, start) {
    if (text.indexOf("&") < 0) return text;
    let out = "", kept = 0, i = text.indexOf("&");
    while (i >= 0) {
        const entity = entityAt(text, i);
        if (entity) {
            if (source) source.fill("", start + i, start + i + entity.size)[start + i] = entity.text;
            out += text.slice(kept, i) + entity.text;
            kept = i + entity.size;
        }
        i = text.indexOf("&", entity ? kept : i + 1);
    }
    return out + text.slice(kept);
}

function expandTabs(text) {
    return text.replace(/\t/g, "    ");
}

function hardBreakAt(line) {
    if (line.endsWith("\\")) return line.length - 1;
    return line.endsWith("  ") ? trimEnd(line).length : -1;
}

function textHtml(text) {
    if (text.indexOf("\n") < 0) return escapeHtml(text);
    const lines = text.split("\n");
    let out = "";
    for (let k = 0; k < lines.length - 1; ++k) {
        const line = lines[k], cut = hardBreakAt(line);
        out += cut < 0 ? escapeHtml(line) + " " : escapeHtml(line.slice(0, cut)) + "<br/>";
    }
    return out + escapeHtml(lines[lines.length - 1]);
}

function linkTarget(text, start, bounds, S, source) {
    let from = bounds.close + 2, to = bounds.end;
    while (from < to && isSpace(text.charCodeAt(from))) from++;
    while (to > from && isSpace(text.charCodeAt(to - 1))) to--;
    const space = spaceFrom(S, from, to);
    let end = space ? space.start : to;
    if (space) {
        const title = space.end, q = text.charCodeAt(title);
        if ((q !== 34 && q !== 39) || to - 1 <= title || text.charCodeAt(to - 1) !== q) return "";
    }
    if (text.charCodeAt(from) === 60 && text.charCodeAt(end - 1) === 62) {
        from++;
        end--;
    }
    if (source && from < end) source.fill("", start, from).fill("", end, bounds.end + 1);
    return decodeEntities(text.slice(from, end), source, from);
}

function span(text, from, endOfSpan, S, ctx, depth, bare) {
    if (depth > MAX_DEPTH) return escapeHtml(text.slice(from, endOfSpan));
    const R = rx(), toks = [], open = { 42: [], 95: [], 126: [] };
    let buf = "", i = from, pendingUntil = from, rejectedKey = -1;
    function flush() {
        if (buf) toks.push(textHtml(ctx.cell ? buf : expandTabs(buf)));
        buf = "";
    }
    function anchor(url, label) {
        if (bare) return label;
        spend(ctx, url.length);
        if (ctx.preview || i < pendingUntil) return label;
        return '<a href="' + escapeHtml(url) + '" style="color:' + ctx.link + ';text-decoration:' + ctx.decoration + (ctx.reading ? ";font-weight:500" : "") + '">' + label + "</a>";
    }
    function link(target, labelFrom, labelTo, next) {
        const label = labelTo > labelFrom ? span(text, labelFrom, labelTo, S, ctx, depth + 1, true) : escapeHtml(target);
        flush();
        if (ctx.source && labelTo > labelFrom)
            ctx.source.fill("", i, labelFrom).fill("", labelTo, next);
        toks.push(anchor(target, label));
        i = next;
    }
    while (i < endOfSpan) {
        spend(ctx, 1);
        const to = i < pendingUntil ? pendingUntil : endOfSpan, c = text.charCodeAt(i);
        if (c === 92 && i + 1 < to && R.escapable.indexOf(text.charAt(i + 1)) >= 0) {
            if (ctx.source) ctx.source[i] = "";
            buf += text.charAt(i + 1);
            i += 2;
        } else if (c === 38) {
            const entity = entityAt(text, i);
            if (entity && i + entity.size <= to) {
                if (ctx.source) ctx.source.fill("", i, i + entity.size)[i] = entity.text;
                buf += entity.text;
                i += entity.size;
            } else {
                buf += "&";
                i++;
            }
        } else if (c === 96) {
            let end = i + 1;
            while (end < to && text.charCodeAt(end) === 96) end++;
            const close = S.tick[i], size = end - i;
            if (close !== undefined && close + size <= to) {
                if (ctx.source) ctx.source.fill("", i, end).fill("", close, close + size);
                let body = text.slice(end, close).replace(/\n/g, " ");
                if (!ctx.cell) body = expandTabs(body);
                if (body.length > 2 && body.charAt(0) === " " && body.charAt(body.length - 1) === " ") body = body.slice(1, -1);
                flush();
                toks.push('<span style="font-family:\'' + ctx.mono + "';background-color:" + ctx.codeBg + (ctx.reading ? ";color:" + ctx.link : "") + '">' + escapeHtml(body) + "</span>");
                i = close + size;
            } else {
                buf += text.slice(i, end);
                i = end;
            }
        } else if (S.urls && S.urls[i] && S.urls[i].end <= to) {
            const bareUrl = S.urls[i], added = bareUrl.url.length - (bareUrl.end - i);
            const url = decodeEntities(bareUrl.url, ctx.source, i - added);
            if (ctx.source && added) ctx.source[i] = { text: url.slice(0, added) + ctx.source[i], added };
            flush();
            toks.push(anchor(url, escapeHtml(url)));
            i = bareUrl.end;
        } else if (c === 60) {
            const end = angleClose(text, i, to);
            if (end >= 0) {
                const url = decodeEntities(text.slice(i + 1, end), ctx.source, i + 1), label = escapeHtml(url.replace(/^mailto:/, ""));
                if (ctx.source) {
                    ctx.source.fill("", i, i + (url.startsWith("mailto:") ? 8 : 1));
                    ctx.source[end] = "";
                }
                flush();
                toks.push(anchor(url, label));
                i = end + 1;
            } else {
                buf += "<";
                i++;
            }
        } else if (c === 91 || (c === 33 && text.charCodeAt(i + 1) === 91)) {
            const at = c === 33 ? i + 1 : i, bounds = linkBounds(text, at, to, S, rejectedKey);
            let target = "";
            if (bounds && bounds.inline) {
                const targetIsLabel = bounds.close === at + 1;
                target = linkTarget(text, i, bounds, S, targetIsLabel ? ctx.source : null);
            } else if (bounds && bounds.keyFrom !== undefined) {
                spend(ctx, bounds.keyTo - bounds.keyFrom);
                const key = text.slice(bounds.keyFrom, bounds.keyTo).toLowerCase();
                if (Object.prototype.hasOwnProperty.call(ctx.refs, key)) target = ctx.refs[key];
                else if (ctx.missing) ctx.missing.push(key);
            }
            if (target) {
                link(target, at + 1, bounds.close, bounds.end + 1);
                continue;
            }
            if (bounds && !bare && i >= pendingUntil) {
                pendingUntil = bounds.end;
                rejectedKey = bounds.rejectedKey;
            }
            buf += text.charAt(i);
            i++;
        } else if (c === 42 || c === 95 || c === 126) {
            let end = i + 1;
            while (end < to && text.charCodeAt(end) === c) end++;
            const size = end - i, before = i > from ? text.charAt(i - 1) : "", after = end < to ? text.charAt(end) : "";
            if (c === 126 ? size !== 2 : size > 3) {
                buf += text.slice(i, end);
            } else {
                const word = c === 95;
                const tok = {
                    ch: text.charAt(i), left: size, at: toks.length + (buf ? 1 : 0), opens: [], closes: [],
                    canOpen: after !== "" && !isSpace(after.charCodeAt(0)) && !(word && R.wordChar.test(before)),
                    canClose: before !== "" && !isSpace(before.charCodeAt(0)) && !(word && R.wordChar.test(after)),
                };
                if (ctx.source) tok.end = end;
                const stack = open[c];
                while (tok.canClose && tok.left > 0 && stack.length) {
                    const mate = stack[stack.length - 1], least = Math.min(mate.left, tok.left);
                    const use = c === 126 ? 2 : least === 2 ? 2 : 1;
                    mate.opens.unshift(c === 126 ? "<s>" : use === 2 ? (bare ? ctx.linkStrong : ctx.strong) : "<i>");
                    tok.closes.push(c === 126 ? "</s>" : use === 2 ? "</span>" : "</i>");
                    if (ctx.source) {
                        ctx.source.fill("", mate.end - use, mate.end).fill("", end - tok.left, end - tok.left + use);
                        mate.end -= use;
                    }
                    mate.left -= use;
                    tok.left -= use;
                    for (const other in open) {
                        const list = open[other];
                        while (list !== stack && list.length && list[list.length - 1].at > mate.at) list.pop();
                    }
                    if (!mate.left) stack.pop();
                }
                if (tok.left > 0 && tok.canOpen) stack.push(tok);
                flush();
                toks.push(tok);
            }
            i = end;
        } else {
            let end = i + 1;
            while (end < to) {
                const e = text.charCodeAt(end);
                if (e === 92 || e === 38 || e === 96 || e === 60 || e === 91 || e === 33 || e === 42 || e === 95 || e === 126 || (S.urls && S.urls[end])) break;
                end++;
            }
            buf += text.slice(i, end);
            i = end;
        }
    }
    flush();
    let out = "";
    for (let k = 0; k < toks.length; ++k) {
        const tok = toks[k];
        if (typeof tok === "string") {
            out += tok;
            continue;
        }
        out += tok.closes.join("");
        for (let r = 0; r < tok.left; ++r) out += tok.ch;
        out += tok.opens.join("");
    }
    return out;
}

function inline(text, ctx, row) {
    if (ctx.scanLinks) return ctx.scanLinks(text, row);
    spend(ctx, text.length);
    const S = structure(text);
    if (ctx.links) S.urls = bareLinks(text, S);
    return span(text, 0, text.length, S, ctx, 0, false);
}

function tracedText(part) {
    const source = part.text;
    const lines = [], starts = [], trace = source.split("").map(ch => ch === "\n" ? ch : "");
    let start = 0;
    for (const line of source.split("\n")) {
        const def = definition(line);
        if (!def || def.key === "__proto__") {
            lines.push(line);
            starts.push(start);
        }
        start += line.length + 1;
    }
    const ctx = context({}, {refs: part.refs}, part.text.length, true);
    function scan(body, row) {
        ctx.source = body.split("");
        inline(body, ctx);
        let at = 0;
        for (const line of body.split("\n")) {
            const raw = lines[row];
            const col = raw.endsWith(line) ? raw.length - line.length : raw.indexOf(line);
            if (col < 0 || col !== raw.lastIndexOf(line)) throw new Error("unmapped inline region");
            for (let i = 0; i < line.length; ++i) trace[starts[row] + col + i] = ctx.source[at + i];
            at += line.length + 1;
            ++row;
        }
        return "";
    }
    convert(part.text, {}, {refs: part.refs}, true, scan);
    return trace;
}

function plannedOffset(part, raw, at) {
    const limit = part.sourceEnd ?? part.start + 2 * part.text.length;
    const prefix = normalize(raw.slice(part.start, Math.min(at, limit)));
    if (part.sourceEnd === undefined) return prefix.length;
    const source = normalize(raw.slice(part.start, limit));
    if (source === part.text) return prefix.length;
    const head = rx().headingMark.exec(part.text);
    if (head && source.includes("\n")) return head[0].length + prefix.length;
    const lines = part.text.split("\n"), row = prefix.split("\n").length - 1;
    if (row >= lines.length) return part.text.length;
    let pos = 0;
    for (let i = 0; i < row; ++i) pos += lines[i].length + 1;
    if (rx().quote.test(lines[row]) && !rx().quote.test(source.split("\n")[row])) pos += 2;
    return pos + prefix.length - prefix.lastIndexOf("\n") - 1;
}

function readerRange(block, raw, content, at, end) {
    const parts = block.group || [block], plain = block.kind === "plain" || block.memo?.plain;
    let pos = 0;
    for (let i = 0; i < parts.length; ++i) {
        const part = parts[i], base = pos;
        const literal = plain || part.memo?.plain;
        let trace;
        try {
            trace = literal ? normalize(part.text).split("") : tracedText(part);
        } catch (e) {
            return {at: base, end: base};
        }
        const offsets = [pos];
        for (const token of trace) {
            const ch = typeof token === "string" ? token : token.text;
            if (/^\s$/.test(ch)) {
                if (/\s/.test(content.charAt(pos))) ++pos;
            } else if (ch !== "\\" || content.charAt(pos) !== "\u2028" || literal) {
                if (!content.startsWith(ch, pos)) return {at: base, end: base};
                pos += ch.length;
            }
            offsets.push(pos);
        }
        if (i + 1 === parts.length || parts[i + 1].start > at) {
            const from = plannedOffset(part, raw, at), to = plannedOffset(part, raw, end);
            return {at: (offsets[from] ?? pos) + (trace[from]?.added || 0), end: offsets[to] ?? pos};
        }
        if (plain) pos += 2;
        else if (content.charAt(pos) === "\u2029") ++pos;
    }
    return {at: pos, end: pos};
}

function plainHtml(text, style) {
    const lineHeight = +((style || {}).body || {}).lineHeight || 20;
    return '<p style="margin:0px;white-space:pre-wrap;line-height:' + lineHeight + 'px">' + escapeHtml(normalize(text)).replace(/\n/g, "<br/>") + "</p>";
}

function gap(ctx) {
    const top = ctx.first ? 0 : ctx.gap;
    ctx.first = false;
    return top;
}

function para(lines, ctx, row) {
    return '<p style="margin-top:' + gap(ctx) + "px;margin-bottom:0px;line-height:" + ctx.lineHeight + 'px">' + inline(lines.join("\n"), ctx, row) + "</p>";
}

function listHtml(lines, start, ctx, depth) {
    const re = rx().item, first = re.exec(lines[start]), deep = depth + 1 >= MAX_DEPTH;
    const indent = first[1].length, number = first[2].slice(0, -1);
    const style = 'style="margin-top:' + (depth ? 0 : gap(ctx)) + "px;margin-bottom:0px;margin-left:" + (depth ? 0 : -ctx.listOutdent) + "px;-qt-list-indent:" + (depth + 1) + '"';
    let out = number ? "<ol " + (number !== "1" ? 'start="' + number + '" ' : "") + style + ">" : "<ul " + style + ">";
    let i = start, open = false;
    while (i < lines.length) {
        spend(ctx, 1);
        const line = lines[i];
        if (!line.trim()) {
            let next = i + 1;
            while (next < lines.length && !lines[next].trim()) next++;
            const m = next < lines.length ? re.exec(lines[next]) : null;
            const deeper = next < lines.length && /^ */.exec(lines[next])[0].length > indent;
            if (!(m && m[1].length >= indent) && !deeper) break;
            i = next;
            continue;
        }
        const m = re.exec(line);
        if (m && m[1].length > indent + 1 && !deep) {
            const sub = listHtml(lines, i, ctx, depth + 1);
            out += sub.html;
            i = sub.next;
        } else if (m && m[1].length >= indent - 1 && (deep || m[1].length <= indent + 1)) {
            if ((m[2].length > 1) !== !!number) break;
            if (open) out += "</li>";
            out += '<li style="line-height:' + (ctx.listHeight || ctx.lineHeight) + 'px">' + inline(m[3] || "", ctx, i);
            open = true;
            i++;
        } else if (m || (/^ */.exec(line)[0].length <= indent && (heading(line) || rx().quote.test(line) || isRule(line)))) {
            break;
        } else {
            out += " " + inline(line.trim(), ctx, i);
            i++;
        }
    }
    return { html: out + (open ? "</li>" : "") + (number ? "</ol>" : "</ul>"), next: i };
}

function withCursor(out, ctx) {
    const line = '<p style="margin-top:' + (out ? ctx.gap : 0) + "px;margin-bottom:0px;line-height:" + ctx.lineHeight + 'px">' + CURSOR + "</p>";
    if (!out || out.slice(-10) === "&nbsp;</p>") return out + line;
    let end = out.length;
    while (end > 0 && out.charCodeAt(end - 1) === 62) {
        const lt = out.lastIndexOf("<", end - 1);
        if (lt < 0 || out.charCodeAt(lt + 1) !== 47) break;
        end = lt;
    }
    return out.slice(0, end) + CURSOR + out.slice(end);
}

function context(s, opts, length, links) {
    const ink = css(s.ink), foreground = ink ? ";color:" + ink : "";
    const weight = '<span style="font-weight:' + (+s.strongWeight || 500);
    const ctx = {
        link: css(s.link) || "#0000ff", codeBg: css(s.codeBg) || "transparent", mono: css(s.mono) || "monospace",
        decoration: opts.cell || s.hoverLinks ? "none" : "underline",
        reading: !!s.reading, listHeight: +s.listHeight,
        foreground: foreground, strong: weight + foreground + '">', linkStrong: weight + '">',
        hair: css(s.hair) || "#808080", quote: css(s.quote) || "#808080", lineHeight: +(s.body || {}).lineHeight || 20, gap: +s.gap || 0,
        listOutdent: +s.listOutdent || 0, headings: s.headings || [], refs: {}, first: true,
        links: links, cell: opts.cell, preview: opts.preview, missing: opts.missing,
        budget: { left: opts.budget > 0 ? opts.budget : MAX_OUT_BASE + STEP_FACTOR * length },
    };
    if (opts.refs)
        for (const key in opts.refs)
            if (typeof opts.refs[key] === "string" && key !== "__proto__") ctx.refs[key] = opts.refs[key];
    return ctx;
}

function convert(text, s, opts, links, scanLinks) {
    const re = rx(), ctx = context(s, opts, text.length, links);
    if (scanLinks) ctx.scanLinks = scanLinks;
    if (opts.cell) {
        const content = text.split(re.lineBreak).map(function (cell) { return inline(cell.trim(), ctx); });
        return '<p style="margin:0px;line-height:' + ctx.lineHeight + 'px">' + content.join("<br/>") + "</p>";
    }
    const lines = [], collect = !opts.preview && text.indexOf("]:") >= 0;
    text.split("\n").forEach(function (line) {
        const def = collect && definition(line);
        if (def && def.key !== "__proto__") {
            if (!Object.prototype.hasOwnProperty.call(ctx.refs, def.key)) ctx.refs[def.key] = decodeEntities(def.url);
        } else lines.push(line.replace(/^[ \t]+/, expandTabs));
    });
    let out = "", buffer = [], i = 0;
    function flush() {
        if (buffer.length) out += para(buffer, ctx, i - buffer.length);
        buffer = [];
    }
    while (i < lines.length) {
        spend(ctx, 1);
        const line = lines[i];
        let m;
        if (!line.trim()) {
            flush();
            i++;
        } else if ((m = heading(line))) {
            flush();
            const h = ctx.headings[m.level - 1] || ctx.headings[ctx.headings.length - 1] || { px: 14, lineHeight: ctx.lineHeight, weight: 500 };
            out += '<p style="margin-top:' + gap(ctx) + "px;margin-bottom:0px;font-size:" + (+h.px) + "px;font-weight:" + (+h.weight) + ctx.foreground + ";line-height:" + (+h.lineHeight) + 'px">' + inline(m.body, ctx, i) + "</p>";
            i++;
        } else if (isRule(line)) {
            flush();
            out += '<p style="margin-top:' + gap(ctx) + "px;margin-bottom:0px;font-size:1px;line-height:1px;background-color:" + ctx.hair + '">&nbsp;</p>';
            i++;
        } else if (!scanLinks && tableAt(lines, i)) {
            throw new Error("table requires grid");

        } else if ((m = re.quote.exec(line))) {
            flush();
            const quoted = [], start = i;
            while (i < lines.length && (m = re.quote.exec(lines[i]))) {
                quoted.push(m[1]);
                i++;
            }
            const inner = Object.assign({}, ctx, { first: true });
            out += '<blockquote style="margin-top:' + gap(ctx) + "px;margin-bottom:0px;margin-left:12px;margin-right:0px;color:" + ctx.quote + '">';
            let chunk = [];
            quoted.concat([""]).forEach(function (q, j) {
                if (q.trim()) chunk.push(q);
                else if (chunk.length) {
                    out += para(chunk, inner, start + j - chunk.length);
                    chunk = [];
                }
            });
            out += "</blockquote>";
        } else if ((m = re.item.exec(line)) && m[1].length <= 3 && (!buffer.length || m[2].length === 1 || m[2].slice(0, -1) === "1") && m[3] !== undefined) {
            flush();
            const list = listHtml(lines, i, ctx, 0);
            out += list.html;
            i = list.next;
        } else {
            buffer.push(line.replace(/^ {1,}/, ""));
            i++;
        }
    }
    flush();
    return opts.cursor ? withCursor(out, ctx) : out;
}

function fitsOutput(out, length) {
    return out.length <= MAX_OUT_FACTOR * length + MAX_OUT_BASE && (out.match(/</g) || []).length <= MAX_TAGS;
}

function bounded(prose, style, options, links, memo) {
    const text = normalize(prose), opts = options || {};
    if (text.length <= MAX_BLOCK_CHARS) {
        try {
            const out = convert(text, style || {}, opts, links);
            if (fitsOutput(out, text.length)) return out;
        } catch (e) {
        }
    }
    if (memo) memo.plain = true;
    return plainHtml(text + (opts.cursor ? CURSOR : ""), style);
}

function html(prose, style, options) {
    return bounded(prose, style, options, false);
}

function render(prose, style, options) {
    return bounded(prose, style, options, true);
}

function renderColumn(block, style) {
    const ctx = context(style || {}, block, block.text.length, true);
    const weight = block.row ? 0 : +style?.body?.headerWeight || 0;
    const key = JSON.stringify([ctx.link, ctx.codeBg, ctx.mono, ctx.lineHeight, weight]);
    const before = block.memo && block.memo.key === key ? block.memo : null;
    if (before && before.refs === block.refs && (!before.emphasis ||
            (before.strong === ctx.strong && before.linkStrong === ctx.linkStrong))) return before.out;
    const head = '<p style="margin:0px;line-height:' + ctx.lineHeight + "px" + (weight ? ";font-weight:" + weight : "") + '">';
    const memo = { key: key, style: style, refs: block.refs, lines: [], missing: [], overflow: false,
        strong: ctx.strong, linkStrong: ctx.linkStrong };
    ctx.strong = "<span>";
    ctx.linkStrong = '<span class="link">';
    let remaining = ctx.budget.left;
    for (let i = 0; i < block.lines.length; ++i) {
        const text = block.lines[i];
        let line = before && before.lines[i];
        if (!line || resolved(line.missing, block.refs)) {
            const limit = MAX_OUT_BASE + STEP_FACTOR * text.length;
            const budget = Math.min(limit, remaining);
            ctx.budget.left = budget;
            ctx.missing = [];
            let body;
            try {
                body = inline(text, ctx);
                if (!fitsOutput(head + body + "</p>", text.length)) body = escapeHtml(text);
            } catch (e) {
                if (budget < limit) {
                    memo.missing.push(...ctx.missing);
                    memo.overflow = true;
                    break;
                }
                ctx.budget.left = 0;
                body = escapeHtml(text);
            }
            line = { body: body, missing: ctx.missing, cost: budget - ctx.budget.left };
        }
        memo.missing.push(...line.missing);
        remaining -= line.cost;
        if (remaining < 0) {
            memo.overflow = true;
            break;
        }
        memo.lines.push(line);
    }
    const out = head + memo.lines.map((line, i) => {
        if (!line.body.includes(ctx.strong) && !line.body.includes(ctx.linkStrong)) return line.body;
        memo.emphasis = true;
        const body = line.body.replace(/<span>/g, memo.strong).replace(/<span class="link">/g, memo.linkStrong);
        return fitsOutput(head + body + "</p>", block.lines[i].length) ? body : escapeHtml(block.lines[i]);
    }).join("<br/>") + "</p>";
    memo.overflow = memo.overflow || !fitsOutput(out, block.text.length);
    memo.out = memo.overflow ? plainHtml(block.text, style) : out;
    Object.defineProperty(block, "memo", { configurable: true, value: memo });
    return memo.out;
}

function renderPart(block, style) {
    if (block.lines && block.cell) return renderColumn(block, style);
    if (block.open || block.kind === "plain")
        return block.kind === "plain" ? plainHtml(block.text, style) : render(block.text, style, { refs: block.refs, preview: true });
    const key = JSON.stringify(style);
    if (block.memo && block.memo.key === key && block.memo.refs === block.refs) return block.memo.out;
    const memo = {key, refs: block.refs, missing: [], plain: false};
    if (block.group) {
        const gap = +(style || {}).gap || 0;
        memo.out = block.group.map(function(p, i) {
            const markup = renderPart(p, style);
            return i ? markup.replace(/^<p style="margin-top:0px/, '<p style="margin-top:' + gap + "px") : markup;
        }).join("");
        if (!fitsOutput(memo.out, block.text.length)) {
            memo.plain = true;
            memo.out = plainHtml(block.text, style);
        }
    } else memo.out = bounded(block.text, style, { refs: block.refs, cell: block.cell, missing: memo.missing }, true, memo);
    Object.defineProperty(block, "memo", { configurable: true, value: memo });
    return memo.out;
}

if (typeof module !== "undefined")
    module.exports = { renderPart, blocks, segments, plan, reconcile, documents, limits, page, codeText, windowText, payload, tableCells, tableColumns, tableView, linkify, safeUrl, schemeOf, blockReason, urlParts, escapeHtml, html, render, plainHtml };
