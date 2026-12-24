// Web search engines for the launcher, Settings > Services > Search and
// web-search.sh (Super+Alt+D). %s = the words.
.pragma library

var all = [
    { id: "google", label: "Google", url: "https://www.google.com/search?q=%s" },
    { id: "duckduckgo", label: "DuckDuckGo", url: "https://duckduckgo.com/?q=%s" },
    { id: "brave", label: "Brave Search", url: "https://search.brave.com/search?q=%s" },
    { id: "youtube", label: "YouTube", url: "https://www.youtube.com/results?search_query=%s" },
    { id: "github", label: "GitHub", url: "https://github.com/search?q=%s" },
    { id: "archwiki", label: "ArchWiki", url: "https://wiki.archlinux.org/index.php?search=%s" }
];

function byId(id) {
    return all.find(e => e.id === id) ?? all[0];
}

function url(id, words) {
    return byId(id).url.replace("%s", encodeURIComponent(words));
}
