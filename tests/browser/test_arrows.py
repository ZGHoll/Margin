#!/usr/bin/env python3
"""The flat arrow buttons, the six section tabs and the picks (12/21/2026; the new look 12/28/2026), in all three themes, from
a wide screen to the smallest phone: words readable on whatever is behind them, nothing cut off, no sideways scrolling, the
tabs on one row, the gliding highlight under the pick it belongs to, and the keyboard's place visible."""
import sys
from playwright.sync_api import sync_playwright
from common import serve_site, say_yes, Results

R = Results("arrows"); ok = R.ok
BAD = """() => { const N = s => (s.match(/[\\d.]+/g) || []).map(Number), L = c => { const a = c.slice(0, 3).map(v => { v /= 255; return v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; }); return .2126 * a[0] + .7152 * a[1] + .0722 * a[2]; };
  const behind = e => { const g = e.closest('.k-seg,.groups'), h = g && e.matches('.on') && g.querySelector('.k-gl i,.gl i'); if (h) return N(getComputedStyle(h).backgroundColor);
    for (let x = e; x; x = x.parentElement) { const c = N(getComputedStyle(x).backgroundColor); if (c.length && (c.length < 4 || c[3] > .6)) return c; } return [0, 0, 0]; };
  return [...document.querySelectorAll('.k-btn,.k-lk,.k-seg button,.grp,.sec,.navbtn,.btn,.seg-b,.gchip,.more-btn,.housechip,.topbar a.nav-upload')].filter(e => e.offsetParent && !e.disabled && e.closest('main,header') && getComputedStyle(e).visibility === 'visible' && e.innerText.trim() && +getComputedStyle(e.closest('.k-ly') || e).opacity === 1)
    .map(e => { const x = L(N(getComputedStyle(e).color)), y = L(behind(e)); return [e.innerText.trim().slice(0, 24), +((Math.max(x, y) + .05) / (Math.min(x, y) + .05)).toFixed(2), e.scrollWidth > e.clientWidth + 1]; }).filter(a => a[1] < 4.5 || a[2]); }"""
# each row of picks: the highlight's flat part starts and ends with the pick that's on
GLIDE = """() => [...document.querySelectorAll('.k-seg,.groups')].filter(g => g.offsetParent && g.querySelector('.on')).map(g => { const b = g.querySelector('.on').getBoundingClientRect(), i = [...g.querySelectorAll('.k-gl i,.gl i')].map(x => x.getBoundingClientRect());
  return i.length ? [g.className + ' ' + g.querySelector('.on').innerText.trim(), Math.round(i[0].left - b.left), Math.round(i[1].right - b.right), Math.round(i[0].height - b.height)] : null; }).filter(x => x && (Math.abs(x[1]) > 1 || Math.abs(x[2]) > 9 || Math.abs(x[3]) > 1))"""

with sync_playwright() as p:
    b = p.chromium.launch()
    for w, th in [(1440, "dark"), (1024, "light"), (390, "graphite"), (700, "dark"), (320, "light")]:
        c = b.new_context(viewport={"width": w, "height": 900}, reduced_motion="reduce")
        c.add_init_script("try{localStorage.setItem('forever-theme','%s')}catch(e){}" % th)
        serve_site(c)
        g = c.new_page()
        g.goto("https://margintools.app/", wait_until="domcontentloaded")
        say_yes(g)
        g.wait_for_function("() => document.querySelectorAll('.k-page:not([hidden]) ul.a li').length > 2", timeout=30000)
        at = f"{w} {th}: "
        rows = g.evaluate("()=>new Set([...document.querySelectorAll('.grp')].map(e=>Math.round(e.getBoundingClientRect().top))).size")
        ok(at + "the six tabs on one row", rows == 1, rows)
        logo = g.evaluate("""() => { const d = document.querySelector('.topbar .brand circle').getBoundingClientRect(), t = document.querySelector('.topbar .brand b').getBoundingClientRect(); return t.height ? Math.round(10 * ((d.top + d.bottom) / 2 - (t.top + t.bottom) / 2)) / 10 : 0; }""")
        ok(at + "the logo's target level with the word (Zach, 12/28/2026)", abs(logo) <= 1.6, logo)
        for s in ("plan", "crafting", "prices", "call", "dungeons", "routes", "raid", "addon", "gathering", "flips"):
            g.evaluate("s => MarginApp.go(s)", s)
            g.wait_for_timeout(650)
            g.mouse.move(2, 890); g.wait_for_timeout(120)
            bad = g.evaluate(BAD)
            ok(at + s + ": every button readable and whole", not bad, bad[:5])
            over = g.evaluate("document.documentElement.scrollWidth-innerWidth")
            ok(at + s + ": no sideways scrolling", over <= 0, over)
            off = g.evaluate(GLIDE)
            ok(at + s + ": the highlight is under its pick", not off, off[:4])
        g.click("#houseChange"); g.wait_for_timeout(200)
        bad = g.evaluate(BAD.replace("'.k-btn,", "'#housePop button,.k-btn,"))
        ok(at + "the auction house panel: every pick readable and whole", not bad, bad[:5])
        g.keyboard.press("Escape")
        g.focus('.grp[data-group="prices"]'); g.keyboard.press("Shift+Tab")
        line = g.evaluate("()=>{const s=getComputedStyle(document.activeElement);return [s.textDecorationLine,s.outlineStyle,s.boxShadow.slice(0,30)]}")
        ok(at + "the keyboard's place is visible", line[0] == "underline" or line[1] not in ("none",) or line[2] != "none", line)
        c.close()
    # the header at every width, before a sync and after one: nothing cut off at its right end
    for synced in (False, True):
        c = b.new_context(viewport={"width": 1920, "height": 700}, reduced_motion="reduce")
        serve_site(c)
        g = c.new_page()
        g.goto("https://margintools.app/"); g.wait_for_timeout(1200); say_yes(g); g.wait_for_timeout(300)
        if synced:
            g.evaluate("""()=>{document.querySelector('#syncBtn').hidden=true;document.querySelector('.me').hidden=false;document.querySelector('.topbar').classList.add('synced');
              document.querySelector('#meProfs').innerHTML=['Tailoring 300','Enchanting 300'].map(t=>'<span class="me-p"><span class="me-ic"></span>'+t+'</span>').join('')}""")
        bad = []
        for w in (1920, 1600, 1461, 1460, 1366, 1280, 1251, 1250, 1181, 1180, 1024, 1001, 1000, 900, 861, 860, 760, 641, 390, 360, 320):
            g.set_viewport_size({"width": w, "height": 700}); g.wait_for_timeout(50)
            r = g.evaluate("""()=>{const v=[...document.querySelectorAll('.topbar .brand,.topbar .grp,#ssOpen,#houseChange,#getAddon,#syncBox')].filter(e=>e.offsetParent&&e.getBoundingClientRect().width).map(e=>[e.id||e.className,e.getBoundingClientRect()]);
              const end=Math.max(...v.map(x=>x[1].right)),hit=[];v.forEach((a,i)=>v.slice(i+1).forEach(b=>{if(Math.min(a[1].right,b[1].right)-Math.max(a[1].left,b[1].left)>1.5&&Math.min(a[1].bottom,b[1].bottom)-Math.max(a[1].top,b[1].top)>4&&!/grp/.test(a[0]))hit.push(a[0]+'/'+b[0])}));return [innerWidth-end,hit]}""")
            if r[0] < 5 or r[1]: bad.append((w, r))
        ok("the header at every width" + (", synced" if synced else ""), not bad, bad[:6])
        c.close()
    b.close()
R.done()
