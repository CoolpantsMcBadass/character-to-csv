#!/usr/bin/env python3
"""Turn the CharacterToCSV saved variables into CSVs in ~/Desktop/Macbook main folder/projectsFF/Characters/<Name>/.

Run by launchd whenever WoW rewrites the saved variables file. Each table
key is "<Name>/<file name>.csv"; a file that already exists is left alone,
so every scan stays on disk as its own dated file.
"""
import os
import re
import sys

SAVED_VARS = ("/Applications/World of Warcraft/_forever_/WTF/Account/815898615#1/"
              "SavedVariables/CharacterToCSV.lua")
OUT_DIR = os.path.expanduser("~/Desktop/Macbook main folder/projectsFF/Characters")

KEY_RE = re.compile(r'^\s*\["((?:[^"\\]|\\.)*)"\]\s*=\s*\{\s*$')
STRING_RE = re.compile(r'"((?:[^"\\]|\\.)*)"')


def unescape(s):
    def repl(m):
        e = m.group(1)
        if e.isdigit():
            return chr(int(e))
        return {"n": "\n", "t": "\t", "r": "\r"}.get(e, e)
    return re.sub(r'\\(\d{1,3}|.)', repl, s, flags=re.S)


def safe_part(s):
    s = s.replace(os.sep, "_").strip()
    return "" if s in ("", ".", "..") else s


def main():
    try:
        with open(SAVED_VARS, encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
    except FileNotFoundError:
        return 0

    files = {}
    current = None
    for line in lines:
        if current is None:
            m = KEY_RE.match(line)
            if m:
                current = unescape(m.group(1))
                files[current] = []
        elif line.strip().startswith("}"):
            current = None
        else:
            sm = STRING_RE.search(line)
            if sm:
                files[current].append(unescape(sm.group(1)))

    for key, rows in files.items():
        folder, _, name = key.partition("/")
        folder, name = safe_part(folder), safe_part(name)
        if not folder or not name.endswith(".csv") or len(rows) < 2:
            continue
        out_dir = os.path.join(OUT_DIR, folder)
        out_file = os.path.join(out_dir, name)
        if os.path.exists(out_file):
            continue
        os.makedirs(out_dir, exist_ok=True)
        tmp = out_file + ".tmp"
        with open(tmp, "w", encoding="utf-8", newline="") as f:
            f.write("\n".join(rows) + "\n")
        os.replace(tmp, out_file)
        print(f"wrote {len(rows) - 1} rows to {out_file}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
