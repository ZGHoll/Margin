#!/usr/bin/env python3
"""Margin's shared colours (design/tokens.json) -> the addon's MarginUI.THEMES and the site's CSS variables.

  python3 tools/tokens.py --check   exits 1 and lists what differs (tests/data/test_tokens.py runs this)
  python3 tools/tokens.py --write   rewrites both from the tokens

The addon keeps colours as 0-1 numbers ({ r, g, b }) plus a few chat colour codes (S.gold = "|cffd6b26a"); the site as
#hex CSS variables in :root (Margin) and :root[data-theme="graphite"]. The light site theme has no addon twin and is
left alone."""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOKENS = os.path.join(ROOT, "design", "tokens.json")
LUA = os.path.join(ROOT, "addon", "MarginScanner", "MarginUI.lua")
CSS = os.path.join(ROOT, "site", "style.css")
CSS_C = os.path.join(ROOT, "site", "c.css")   # the 1.9 look's own variables (buttons, labels, money button)
C_VARS = {"--label", "--gold-fill", "--gold-fill-hot", "--btn", "--btn-hot", "--btn-on",
          "--arrow", "--arrow-main", "--arrow-main-hot", "--arrow-hot"}
S_CODES = {"gold": "gold", "goldHi": "goldHi", "grey": "grey", "text": "text"}   # token -> the addon's S.<key>


def load():
    with open(TOKENS, encoding="utf-8") as f:
        return json.load(f)


def rgb(hexv):
    h = hexv.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def lua_triple(hexv):
    return "{ %s }" % ", ".join(("%.3f" % (c / 255)).rstrip("0").rstrip(".") if c not in (0, 255) else ("0" if c == 0 else "1")
                                for c in rgb(hexv))


def lua_block(src, theme):
    m = re.search(r"\n  %s = \{\n" % theme, src)
    if not m:
        raise SystemExit("no %s theme in MarginUI.lua" % theme)
    end = src.index("\n  },", m.end())
    return m.end(), end


def lua_read(src, theme, key):
    a, b = lua_block(src, theme)
    m = re.search(r"\b%s = \{ *([\d.]+), *([\d.]+), *([\d.]+) *\}" % key, src[a:b])
    return tuple(round(float(x) * 255) for x in m.groups()) if m else None


def lua_code(src, theme, key):
    a, b = lua_block(src, theme)
    m = re.search(r"\b%s = \"\|cff([0-9a-fA-F]{6})\"" % key, src[a:b])
    return m.group(1).lower() if m else None


def css_block(src, theme):
    sel = ":root {" if theme == "margin" else ':root[data-theme="graphite"] {'
    a = src.index(sel) + len(sel)
    return a, src.index("}", a)


def css_read(src, theme, var):
    a, b = css_block(src, theme)
    m = re.search(r"%s: *(#[0-9a-fA-F]{6})" % re.escape(var), src[a:b])
    return m.group(1).lower() if m else None


def diffs(t):
    with open(LUA, encoding="utf-8") as f:
        lua = f.read()
    with open(CSS, encoding="utf-8") as f:
        css = f.read()
    with open(CSS_C, encoding="utf-8") as f:
        cssc = f.read()
    out = []
    for theme in ("margin", "graphite"):
        # a colour named twice in one theme: Lua quietly keeps the last (12/21/2026: every button was too dark)
        a, b = lua_block(lua, theme)
        names = re.findall(r"\b(\w+) = \{ *[\d.]+,", lua[a:b])
        for n in sorted({n for n in names if names.count(n) > 1}):
            out.append("addon %s.%s is set %d times: only the last one counts" % (theme, n, names.count(n)))
        for tok, (akey, cvar) in t["_map"].items():
            want = t[theme][tok].lower()
            if tok != "text":
                got = lua_read(lua, theme, akey)
                if got is None or any(abs(x - y) > 1 for x, y in zip(got, rgb(want))):
                    out.append("addon %s.%s is %s, tokens say %s" % (theme, akey, got, want))
            if tok in S_CODES:
                code = lua_code(lua, theme, S_CODES[tok])
                if code != want.lstrip("#"):
                    out.append("addon %s.S.%s is %s, tokens say %s" % (theme, S_CODES[tok], code, want))
            got = css_read(cssc if cvar in C_VARS else css, theme, cvar)
            if got != want:
                out.append("site %s %s is %s, tokens say %s" % (theme, cvar, got, want))
    return out


def write(t):
    with open(LUA, encoding="utf-8") as f:
        lua = f.read()
    with open(CSS, encoding="utf-8") as f:
        css = f.read()
    with open(CSS_C, encoding="utf-8") as f:
        cssc = f.read()
    for theme in ("margin", "graphite"):
        for tok, (akey, cvar) in t["_map"].items():
            want = t[theme][tok].lower()
            if tok != "text":
                a, b = lua_block(lua, theme)
                block = lua[a:b]
                pat = re.compile(r"\b%s = \{[^}]*\}" % akey)
                if pat.search(block):
                    block = pat.sub("%s = %s" % (akey, lua_triple(want)), block, count=1)
                else:
                    block = re.sub(r'(name = "[^"]*",\n)', r"\1    %s = %s,\n" % (akey, lua_triple(want)), block, count=1)
                lua = lua[:a] + block + lua[b:]
            if tok in S_CODES:
                a, b = lua_block(lua, theme)
                block = re.sub(r'\b(%s = "\|cff)[0-9a-fA-F]{6}(")' % S_CODES[tok], r"\g<1>%s\2" % want.lstrip("#"), lua[a:b], count=1)
                lua = lua[:a] + block + lua[b:]
            src = cssc if cvar in C_VARS else css
            a, b = css_block(src, theme)
            block = src[a:b]
            pat = re.compile(r"(%s: *)#[0-9a-fA-F]{6}" % re.escape(cvar))
            if pat.search(block):
                block = pat.sub(r"\g<1>%s" % want, block, count=1)
            else:
                block = block.rstrip() + " %s: %s; " % (cvar, want)
            src = src[:a] + block + src[b:]
            if cvar in C_VARS:
                cssc = src
            else:
                css = src
        # the rgb forms the site uses for see-through gold
        a, b = css_block(css, theme)
        block = css[a:b]
        for var, tok in (("--gold-rgb", "gold"), ("--gold-hi-rgb", "goldHi")):
            block = re.sub(r"(%s: *)[\d, ]+" % re.escape(var), lambda m: m.group(1) + ", ".join(str(c) for c in rgb(t[theme][tok])), block, count=1)
        css = css[:a] + block + css[b:]
    with open(LUA, "w", encoding="utf-8") as f:
        f.write(lua)
    with open(CSS, "w", encoding="utf-8") as f:
        f.write(css)
    with open(CSS_C, "w", encoding="utf-8") as f:
        f.write(cssc)


if __name__ == "__main__":
    t = load()
    if "--write" in sys.argv:
        write(t)
    d = diffs(t)
    for line in d:
        print(line)
    if "--check" in sys.argv or "--write" in sys.argv:
        print("tokens: %d difference%s" % (len(d), "" if len(d) == 1 else "s"))
        sys.exit(1 if d else 0)
