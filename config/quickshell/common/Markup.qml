pragma Singleton
import QtQuick
import Quickshell

// Status scripts print Pango markup (Waybar's format); Qt's StyledText
// reads a small HTML subset. This converts what the scripts use (<span>
// colours, <b>, <i>; size tags dropped), newlines to <br>, and runs of
// spaces to no-break spaces so tooltip columns line up.
// Outside text (notifications, tray tooltips, file names) only reaches a
// StyledText through allow(), body() or esc(), so it can't load images or
// links.
Singleton {
    function pango(s) {
        if (!s)
            return "";
        return allow(String(s)
            .replace(/<span\b([^>]*)>/g, (m, attrs) => {
                const c = /(?:foreground|fgcolor|color)\s*=\s*['"]([^'"]+)['"]/.exec(attrs);
                return c ? `<font color="${c[1]}">` : "<font>";
            })
            .replace(/<\/span>/g, "</font>")
            .replace(/<\/?(?:small|big|sup|sub|tt)>/g, "")
            .replace(/\n/g, "<br>")
            .replace(/ (?= )/g, "\u00a0")
            .replace(/(^|<br>) /g, "$1\u00a0"));
    }

    // only b, i, u, line breaks and a plain colour pass (and https links with
    // `links`); everything else shows as text
    function allow(s, links) {
        return String(s ?? "").replace(/<[^>]*>?/g, t => {
            if (/^<(?:\/?[biu]|br\s*\/?|\/font|font(?: color="#?[0-9A-Za-z]+")?)>$/i.test(t))
                return t;
            if (links && (/^<a href="https:\/\/[^"<>\s]+">$/i.test(t) || /^<\/a>$/i.test(t)))
                return t;
            return esc(t);
        });
    }

    // a notification body: b, i, u, line breaks, https links; pictures dropped
    function body(s) {
        return allow(String(s ?? "")
            .replace(/<img\b[^>]*>?/gi, "")
            .replace(/<a\b[^>]*>/gi, t => {
                const m = /href\s*=\s*(["'])(https:\/\/[^"'<>\s]+)\1/i.exec(t);
                return m ? `<a href="${m[2]}">` : "";
            }), true);
    }

    // "example.com" for "https://example.com/page?x"
    function host(url) {
        return String(url ?? "").replace(/^[a-z]+:\/\//i, "").split(/[\/?#]/)[0];
    }

    function esc(s) {
        return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    function colour(c, s) {
        return `<font color="${c}">${s}</font>`;
    }

    // a script's "text" is an icon plus a value; the bar draws them apart
    function isIcon(ch) {
        const c = ch.codePointAt(0);
        return (c >= 0xE000 && c <= 0xF8FF) || c >= 0xF0000;
    }

    function plain(s) {
        return String(s ?? "").replace(/<[^>]*>/g, "");
    }

    // the characters of `s` (Array.from splits icons above U+FFFF)
    function chars(s) {
        const out = [];
        for (let i = 0; i < s.length;) {
            const n = s.codePointAt(i) > 0xFFFF ? 2 : 1;
            out.push(s.substr(i, n));
            i += n;
        }
        return out;
    }

    function iconOf(s) {
        return chars(plain(s)).filter(isIcon).join("");
    }

    function valueOf(s) {
        return chars(plain(s)).filter(ch => !isIcon(ch)).join("").trim();
    }
}
