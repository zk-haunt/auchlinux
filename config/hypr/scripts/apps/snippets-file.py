#!/usr/bin/env python3
"""Snippets (Super+I) to and from a Markdown file, through GTK's file chooser.

  snippets-file.py export   write snippets.json as Markdown; prints the path
  snippets-file.py import   read a file; prints [{title, text, pinned}]

Format: a "##" heading per snippet, "*Pinned*" if pinned, the text in a code
fence. Other Markdown imports by its headings. Exit 1 on Cancel, 2 (with a
reason on stderr) on errors.
"""
import json
import os
import re
import sys
import time

STORE = os.path.expanduser("~/.local/state/auch/snippets.json")

# keep GTK's warnings off stderr (stderr is for the failure reason)
_err = os.fdopen(os.dup(2), "w")
_null = os.open(os.devnull, os.O_WRONLY)
os.dup2(_null, 2)


def fail(why):
    print(why, file=_err, flush=True)
    sys.exit(2)


def chooser(save):
    import gi
    from gi.repository import GLib
    # window class for Hyprland's floating rule
    GLib.set_prgname("auch-chooser")
    gi.require_version("Gtk", "3.0")
    from gi.repository import Gtk

    action = Gtk.FileChooserAction.SAVE if save else Gtk.FileChooserAction.OPEN
    dialog = Gtk.FileChooserDialog(title="Export snippets" if save else "Import snippets", action=action)
    dialog.add_buttons("Cancel", Gtk.ResponseType.CANCEL, "Export" if save else "Import", Gtk.ResponseType.ACCEPT)
    dialog.set_default_response(Gtk.ResponseType.ACCEPT)
    docs = os.path.expanduser("~/Documents")
    dialog.set_current_folder(docs if os.path.isdir(docs) else os.path.expanduser("~"))
    if save:
        dialog.set_do_overwrite_confirmation(True)
        dialog.set_current_name("snippets.md")
    else:
        md = Gtk.FileFilter()
        md.set_name("Markdown")
        for p in ("*.md", "*.MD", "*.markdown", "*.txt"):
            md.add_pattern(p)
        dialog.add_filter(md)
    ok = dialog.run() == Gtk.ResponseType.ACCEPT and dialog.get_filename()
    path = dialog.get_filename() if ok else None
    dialog.destroy()
    while Gtk.events_pending():
        Gtk.main_iteration()
    if not path:
        sys.exit(1)
    return path


def fence_for(text):
    longest = max((len(m) for m in re.findall(r"`+", text)), default=0)
    return "`" * max(3, longest + 1)


def export():
    try:
        with open(STORE, encoding="utf-8") as f:
            items = json.load(f)
    except FileNotFoundError:
        fail("There are no snippets to export yet")
    except (OSError, ValueError) as e:
        fail(f"The snippets file couldn't be read: {e}")
    if not isinstance(items, list) or not items:
        fail("There are no snippets to export yet")
    path = chooser(True)
    if not path.lower().endswith((".md", ".markdown", ".txt")):
        path += ".md"
    out = ["# Snippets", "",
           f"Exported from auchlinux on {time.strftime('%-d %B %Y')}: {len(items)} snippet{'s' if len(items) != 1 else ''}. "
           "Each is a heading (its title) and its text in a code fence, exactly as kept; "
           "Super+I → ⋮ → Import… reads this file back.", ""]
    for s in items:
        if not isinstance(s, dict) or not isinstance(s.get("text"), str):
            continue
        title = (s.get("title") or "").replace("\n", " ").strip() or "(untitled)"
        fence = fence_for(s["text"])
        out += [f"## {title}", ""]
        if s.get("pinned"):
            out += ["*Pinned*", ""]
        out += [fence, s["text"], fence, ""]
    try:
        with open(path, "w", encoding="utf-8") as f:
            f.write("\n".join(out))
    except OSError as e:
        fail(f"Couldn't write {path}: {e.strerror}")
    print(path)


def closes(line, mark):
    """the fence that opened with `mark` ends here: the same character only,
    at least as many"""
    t = line.strip()
    return len(t) >= len(mark) and set(t) == {mark[0]}


def parse(text, level=2):
    found, title, pinned, para = [], None, False, []
    lines = text.splitlines()
    i = 0

    def flush():
        nonlocal para
        body = "\n".join(para).strip("\n")
        if title is not None and body.strip():
            found.append({"title": title, "text": body, "pinned": pinned})
        para = []

    while i < len(lines):
        line = lines[i]
        head = re.match(r"^#{%d,6}\s+(.*?)\s*#*\s*$" % level, line)
        fence = re.match(r"^(`{3,}|~{3,})", line)
        if head:
            flush()
            title, pinned = head.group(1).strip(), False
            if title == "(untitled)":
                title = ""
        elif fence and title is not None:
            mark = fence.group(1)
            body, i = [], i + 1
            while i < len(lines) and not closes(lines[i], mark):
                body.append(lines[i])
                i += 1
            para = []
            found.append({"title": title, "text": "\n".join(body), "pinned": pinned})
            title = None
        elif title is not None and line.strip() == "*Pinned*":
            pinned = True
        elif title is not None:
            para.append(line)
        i += 1
    flush()
    return [s for s in found if s["text"].strip()]


def load():
    path = chooser(False)
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    except (OSError, UnicodeDecodeError) as e:
        fail(f"Couldn't read {path}: {e}")
    # "##" headings, else "#"
    found = parse(text) or parse(text, 1)
    if not found:
        fail("No snippets in that file: each needs a heading (## Title) and its text under it")
    print(json.dumps(found, ensure_ascii=False))


if __name__ == "__main__":
    what = sys.argv[1] if len(sys.argv) > 1 else ""
    if what == "export":
        export()
    elif what == "import":
        load()
    else:
        print(__doc__.strip(), file=_err)
        sys.exit(2)
