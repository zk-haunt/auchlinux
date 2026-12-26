.pragma library

// Helpers of the Files tab (PhoneFiles.qml): file icon and tone, sizes, sort key, breadcrumbs.

// extension -> [tone, icon]; Nerd Font Material Design glyphs
const known = {
    jpg: ["image", "\u{F02E9}"], jpeg: ["image", "\u{F02E9}"], png: ["image", "\u{F02E9}"], webp: ["image", "\u{F02E9}"],
    heic: ["image", "\u{F02E9}"], heif: ["image", "\u{F02E9}"], avif: ["image", "\u{F02E9}"], gif: ["image", "\u{F02E9}"],
    bmp: ["image", "\u{F02E9}"], svg: ["image", "\u{F02E9}"], dng: ["image", "\u{F02E9}"], raw: ["image", "\u{F02E9}"],
    mp4: ["video", "\u{F0567}"], mkv: ["video", "\u{F0567}"], mov: ["video", "\u{F0567}"], webm: ["video", "\u{F0567}"],
    avi: ["video", "\u{F0567}"], "3gp": ["video", "\u{F0567}"], m4v: ["video", "\u{F0567}"], mpg: ["video", "\u{F0567}"],
    mp3: ["audio", "\u{F0388}"], m4a: ["audio", "\u{F0388}"], flac: ["audio", "\u{F0388}"], ogg: ["audio", "\u{F0388}"],
    opus: ["audio", "\u{F0388}"], wav: ["audio", "\u{F0388}"], aac: ["audio", "\u{F0388}"], amr: ["audio", "\u{F0388}"],
    pdf: ["pdf", "\u{F0226}"],
    doc: ["doc", "\u{F022C}"], docx: ["doc", "\u{F022C}"], odt: ["doc", "\u{F022C}"], rtf: ["doc", "\u{F0219}"],
    txt: ["doc", "\u{F0219}"], md: ["doc", "\u{F0219}"], epub: ["doc", "\u{F0219}"],
    xls: ["doc", "\u{F021B}"], xlsx: ["doc", "\u{F021B}"], ods: ["doc", "\u{F021B}"], csv: ["doc", "\u{F021B}"],
    ppt: ["doc", "\u{F0227}"], pptx: ["doc", "\u{F0227}"], odp: ["doc", "\u{F0227}"],
    zip: ["archive", "\u{F05C4}"], rar: ["archive", "\u{F05C4}"], "7z": ["archive", "\u{F05C4}"], tar: ["archive", "\u{F05C4}"],
    gz: ["archive", "\u{F05C4}"], xz: ["archive", "\u{F05C4}"], bz2: ["archive", "\u{F05C4}"], zst: ["archive", "\u{F05C4}"],
    apk: ["app", "\u{F0032}"], xapk: ["app", "\u{F0032}"], apks: ["app", "\u{F0032}"],
    json: ["code", "\u{F022E}"], xml: ["code", "\u{F022E}"], html: ["code", "\u{F022E}"], js: ["code", "\u{F022E}"],
    py: ["code", "\u{F022E}"], sh: ["code", "\u{F022E}"], yml: ["code", "\u{F022E}"], yaml: ["code", "\u{F022E}"]
};

// { tone, icon } for a name; a folder is a folder
function kind(name, isDir) {
    if (isDir)
        return { tone: "folder", icon: "\u{F024B}" };
    const dot = name.lastIndexOf(".");
    const ext = dot > 0 ? name.slice(dot + 1).toLowerCase() : "";
    // (an own property only: "x.constructor" is not an icon)
    const k = Object.prototype.hasOwnProperty.call(known, ext) ? known[ext] : undefined;
    return k ? { tone: k[0], icon: k[1] } : { tone: "other", icon: "\u{F0214}" };
}

// Bytes as "340 KB" or "1.2 GB", in 1024s (as the Phone page writes them).
function size(bytes) {
    const units = ["B", "KB", "MB", "GB", "TB"];
    let v = Math.max(0, bytes), i = 0;
    while (v >= 1024 && i < units.length - 1) {
        v /= 1024;
        i++;
    }
    return (i > 0 && v < 10 ? v.toFixed(1) : Math.round(v)) + " " + units[i];
}

// 1790 -> "1,790"
function count(n) {
    return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
}

function items(n) {
    return count(n) + (n === 1 ? " item" : " items");
}

// The key names sort by: lower case, and numbers padded so that "IMG_2" comes
// before "IMG_10".
function sortKey(lower) {
    return lower.replace(/\d+/g, m => m.length < 12 ? "0".repeat(12 - m.length) + m : m);
}

// The folder above a path, never above the root.
function parent(path, root) {
    if (path === root)
        return root;
    const i = path.lastIndexOf("/");
    const up = i > 0 ? path.slice(0, i) : "/";
    return up.length < root.length ? root : up;
}

// A path under `root` as [{ label, path }]: the root (named `rootLabel`), then
// each folder below it.
function crumbs(path, root, rootLabel) {
    const out = [{ label: rootLabel, path: root }];
    if (!path || path === root || !path.startsWith(root + "/"))
        return out;
    let at = root;
    for (const part of path.slice(root.length + 1).split("/")) {
        if (part === "")
            continue;
        at += "/" + part;
        out.push({ label: part, path: at });
    }
    return out;
}

// A path for words: "~/Downloads", "Phone storage", "DCIM/Camera".
function shown(path, root, home, isPhone) {
    if (isPhone)
        return path === root ? "the phone's storage" : path.slice(root.length + 1);
    return path === home ? "~" : path.startsWith(home + "/") ? "~" + path.slice(home.length) : path;
}

// Where a folder sorts newest first by default: where files arrive.
function newestFirst(path) {
    const last = path.slice(path.lastIndexOf("/") + 1);
    return last === "Camera" || last === "Download" || last === "Downloads" || last === "Screenshots" || last === "Phone" || last === "Recordings";
}

// Phone folders that are neither deleted nor renamed (the script refuses too), lower case, below /sdcard.
const phoneKeep = ["", "alarms", "android", "audiobooks", "dcim", "documents", "download", "movies", "music", "notifications",
    "pictures", "podcasts", "recordings", "ringtones", "android/data", "android/obb", "android/media", "dcim/camera",
    "dcim/screenshots", "pictures/screenshots"];
function phoneProtected(path, root) {
    return phoneKeep.indexOf((path === root ? "" : path.slice(root.length + 1)).toLowerCase()) >= 0;
}
