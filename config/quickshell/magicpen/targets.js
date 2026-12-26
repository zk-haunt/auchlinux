.pragma library

// Where the magic pen (magicpen/Pen.qml) can send what was picked. Each has a
// label, a group (the card's rows: "search", "ask", "look up"), and:
//   text   an https address with %s where the words go (URI-encoded), or
//          null when the site can't take words in its address, then the
//          words are copied and `page` opens, to paste them in
//   page   the page to open for a picture (copied first, to paste with
//          Ctrl+V), or for words when `text` is null; null: no pictures
// %l in either is the language Translate turns things into
// (Prefs.magicTranslateTo).
//
// The pen sends nothing itself: it opens a page (words in its address,
// the picture on your clipboard).
var list = [
    { id: "google", label: "Google", group: "search", text: "https://www.google.com/search?q=%s", page: "https://images.google.com/" },
    { id: "youtube", label: "YouTube", group: "search", text: "https://www.youtube.com/results?search_query=%s", page: null },
    { id: "brave", label: "Brave Search", group: "search", text: "https://search.brave.com/search?q=%s", page: null },
    { id: "wikipedia", label: "Wikipedia", group: "search", text: "https://en.wikipedia.org/w/index.php?search=%s", page: null },
    { id: "gemini", label: "Gemini", group: "ask", text: null, page: "https://gemini.google.com/app" },
    { id: "chatgpt", label: "ChatGPT", group: "ask", text: "https://chatgpt.com/?q=%s", page: "https://chatgpt.com/" },
    { id: "perplexity", label: "Perplexity", group: "ask", text: "https://www.perplexity.ai/search?q=%s", page: null },
    { id: "translate", label: "Google Translate", group: "look up", text: "https://translate.google.com/?sl=auto&tl=%l&text=%s&op=translate", page: "https://translate.google.com/?sl=auto&tl=%l&op=images" },
    { id: "archwiki", label: "Arch Wiki", group: "look up", text: "https://wiki.archlinux.org/index.php?search=%s", page: null },
    { id: "aur", label: "AUR", group: "look up", text: "https://aur.archlinux.org/packages?K=%s", page: null },
    { id: "github", label: "GitHub code", group: "look up", text: "https://github.com/search?q=%s&type=code", page: null }
];

var groups = ["search", "ask", "look up"];

// What Translate can turn things into (Settings → Services → Magic pen):
// [code, name], Google Translate's codes.
var languages = [
    ["en", "English"], ["hi", "Hindi"], ["es", "Spanish"], ["fr", "French"], ["de", "German"],
    ["ja", "Japanese"], ["ko", "Korean"], ["zh-CN", "Chinese"], ["ar", "Arabic"], ["ru", "Russian"], ["pt", "Portuguese"]
];

function languageName(code) {
    const l = languages.find(l => l[0] === code);
    return l ? l[1] : code;
}

// Where a target's page opens (Settings → Services → Magic pen → Targets):
// "" as "Open pages in" says, or a browser of its own. Zen and Firefox have
// no app windows, so no popups; Brave and Chromium open a normal window.
var openers = [["", "As set"], ["browser", "Browser"], ["popup", "Popup"], ["zen", "Zen"], ["brave", "Brave"], ["chromium", "Chromium"], ["firefox", "Firefox"]];

// Your own list (Prefs.magicTargets), once you change it in Settings: the
// same fields as above, plus `opener`; an empty list means the one above.
// Anything that isn't https (and %s for words) is left out.
function valid(t) {
    const https = u => u === null || (typeof u === "string" && /^https:\/\/[^\s"'<>]+$/.test(u));
    return t && typeof t.id === "string" && typeof t.label === "string" && t.label.trim() !== ""
        && groups.includes(t.group) && https(t.text) && https(t.page) && (t.text === null || t.text.includes("%s"))
        && (t.text !== null || t.page !== null);
}

// A new one from Settings: a name, an https address (with %s it takes the
// words; without, it's a page to paste words or a picture into), a group.
function make(label, url, group) {
    url = (url ?? "").trim();
    if (!/^https:\/\/[^\s"'<>]+$/.test(url))
        return null;
    const host = url.replace(/^https:\/\/(www\.)?/, "").split(/[\/?#]/)[0];
    const words = url.includes("%s");
    return { id: "own-" + Date.now().toString(36), label: (label ?? "").trim() || host, group: groups.includes(group) ? group : "search",
             text: words ? url : null, page: words ? null : url, opener: "" };
}

// a list from settings.json fails Array.isArray since Qt 6.12.1 (see
// services/QuickTiles.qml), so it's checked by length
function isList(v) {
    return v !== null && v !== undefined && typeof v === "object" && typeof v.length === "number";
}

// The list to start editing from: yours, or the built-in one
function editable(edited) {
    return isList(edited) && edited.length ? Array.from(edited).filter(valid) : list.map(t => Object.assign({ opener: "" }, t));
}

// Your own, from Settings: an https address with %s in it, or nothing.
function custom(url) {
    if (!/^https:\/\/[^\s"'<>]+%s[^\s"'<>]*$/.test(url ?? ""))
        return null;
    const host = url.replace(/^https:\/\/(www\.)?/, "").split(/[\/?#]/)[0];
    return { id: "custom", label: host, group: "search", text: url, page: null };
}

function all(customUrl, edited) {
    const base = isList(edited) && edited.length ? Array.from(edited).filter(valid) : list;
    const c = custom(customUrl);
    return c ? base.concat([c]) : base;
}

// What the words (and any QR or barcode in the picture) hold that can be
// acted on directly: links, e-mail addresses, phone numbers, colour codes.
// Shown first on the card, as the "found" row: { id, label, group, action,
// value }, action "open" (an http(s) address), "mail" or "copy". At most six.
function found(words, codes) {
    const out = [];
    const seen = {};
    const add = (action, label, value) => {
        const key = action + " " + value;
        if (out.length < 6 && !seen[key]) {
            seen[key] = true;
            out.push({ id: "found:" + out.length, label: label, group: "found", action: action, value: value, text: null, page: null });
        }
    };
    const host = url => url.replace(/^https?:\/\/(www\.)?/, "").split(/[\/?#]/)[0];
    const link = s => {
        const m = /^(https?:\/\/|www\.)[^\s<>"'`]+$/.exec(s.replace(/[.,;:!?)\]]+$/, ""));
        return m ? (m[1] === "www." ? "https://" : "") + m[0] : "";
    };
    for (const c of codes ?? []) {
        const url = link(c.trim());
        if (url)
            add("open", "Open " + host(url) + " (QR)", url);
        else if (c.trim() !== "")
            add("copy", "Copy the code's text", c.trim());
    }
    const text = words ?? "";
    for (const w of text.match(/(?:https?:\/\/|www\.)[^\s<>"'`]+/g) ?? []) {
        const url = link(w);
        if (url) {
            add("open", "Open " + host(url), url);
            add("copy", "Copy the link", url);
        }
    }
    for (const m of text.match(/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/g) ?? []) {
        add("mail", "Mail " + m, m);
        add("copy", "Copy " + m, m);
    }
    for (const m of text.match(/\+?\d[\d ().-]{7,}\d/g) ?? []) {
        const digits = m.replace(/[^\d+]/g, "");
        if (digits.replace("+", "").length >= 8 && digits.replace("+", "").length <= 15 && !/^\d{4}-\d{2}-\d{2}$/.test(m.trim()))
            add("copy", "Copy " + m.trim(), digits);
    }
    for (const m of text.match(/#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{3})\b|rgba?\([^)]*\)/g) ?? [])
        add("copy", "Copy " + m, m);
    return out;
}

function inGroup(group, customUrl, edited) {
    return all(customUrl, edited).filter(t => t.group === group);
}

function byId(id, customUrl, edited) {
    const a = all(customUrl, edited);
    return a.find(t => t.id === id) ?? a[0] ?? list[0];
}

function lang(code) {
    return /^[a-z]{2,3}(-[A-Za-z]{2,4})?$/.test(code ?? "") ? code : "en";
}

// The address for these words, or "" when the words must be pasted.
function addressFor(target, words, language) {
    return target.text ? target.text.replace("%l", lang(language)).replace("%s", encodeURIComponent(words.trim())) : "";
}

// The page a picture (or words that can't go in an address) is pasted into.
function pageFor(target, language) {
    return target.page ? target.page.replace("%l", lang(language)) : "";
}
