#!/usr/bin/env python3
"""The flat arrow buttons, the joined section tabs (12/21/2026) and the picks and small buttons (12/23/2026): words readable on every button and tab in all three
themes, nothing cut off, no sideways scrolling, the tabs in one row (two rows of three on the smallest phones), and the
keyboard's place still visible although the shape cuts outlines off."""
import sys
from playwright.sync_api import sync_playwright
from common import serve_site, say_yes

BAD = """()=>{const N=s=>(s.match(/[\\d.]+/g)||[]).map(Number);
const L=c=>{const a=c.slice(0,3).map(v=>{v/=255;return v<=.03928?v/12.92:((v+.055)/1.055)**2.4});return .2126*a[0]+.7152*a[1]+.0722*a[2]};
return [...document.querySelectorAll('.navbtn,.btn,a.nav-upload,.hm-btn,.bc-go,.bc-plan,.more-btn,.rc-addbtn,.rc-use,.grp,.seg-b,.gchip,.rc-chip,.housechip,.auto-sync,.gamecmd,details.adv>summary')]
 .filter(e=>e.offsetParent&&!e.disabled).map(e=>{const c=getComputedStyle(e),x=L(N(c.color)),y=L(N(c.backgroundColor));
 return [e.innerText.slice(0,24),+((Math.max(x,y)+.05)/(Math.min(x,y)+.05)).toFixed(2),e.scrollWidth>e.clientWidth+1,c.clipPath.startsWith('polygon')]})
 .filter(a=>a[1]<4.5||a[2]||!a[3])}"""
fails = 0


def ok(name, good, got=""):
    global fails
    print(("ok   " if good else "FAIL ") + name + ("" if good else "  " + str(got)))
    fails += 0 if good else 1


with sync_playwright() as p:
    b = p.chromium.launch()
    for w, th in [(1280, "dark"), (1280, "light"), (390, "graphite"), (700, "dark"), (320, "light")]:
        c = b.new_context(viewport={"width": w, "height": 900}, reduced_motion="reduce")
        c.add_init_script("try{localStorage.setItem('forever-theme','%s')}catch(e){}" % th)
        serve_site(c)
        g = c.new_page()
        g.goto("https://margintools.app/", wait_until="domcontentloaded")
        g.wait_for_selector(".bc-go", timeout=30000)
        say_yes(g)
        g.keyboard.press("Escape")
        at = f"{w} {th}: "
        rows = g.evaluate("()=>new Set([...document.querySelectorAll('.grp')].map(e=>Math.round(e.getBoundingClientRect().top))).size")
        ok(at + "tabs in the right number of rows", rows == (2 if w <= 350 else 1), rows)
        for s in ("plan", "raid", "dungeons", "gathering", "crafting"):
            g.click(f'.grp[data-group="{s}"]')
            g.wait_for_timeout(500)
            tab = {"dungeons": "Leaderboards", "gathering": "Materials"}.get(s)
            if tab:
                g.evaluate("q=>[...document.querySelectorAll('.sec')].filter(e=>e.offsetParent).find(e=>e.innerText.includes(q)).click()", tab)
                g.wait_for_selector(".seg-b" if s == "dungeons" else ".gtab", state="attached", timeout=15000)
                g.wait_for_timeout(300)
            g.mouse.move(2, 890)
            g.wait_for_timeout(250)
            bad = g.evaluate(BAD)
            ok(at + s + ": every button readable, whole and an arrow", not bad, bad)
            over = g.evaluate("document.documentElement.scrollWidth-innerWidth")
            ok(at + s + ": no sideways scrolling", over <= 0, over)
            # a chain: each pick starts right behind the one before it, and a row of raid classes starts straight at the edge
            gaps = g.evaluate("""()=>['.seg','.rc-chips'].flatMap(q=>[...document.querySelectorAll(q)]).filter(e=>e.offsetParent).flatMap(b=>{
              const r=[...b.querySelectorAll('.seg-b,.rc-chip')].map(e=>[e.getBoundingClientRect(),parseFloat(getComputedStyle(e).getPropertyValue('--pt'))]);
              return r.map(([a,p],i)=>{const o=i&&r[i-1][0];if(o&&Math.abs(o.top-a.top)<2)return a.left+p-o.right;
                return b.matches('.rc-chips')?a.left+p-b.getBoundingClientRect().left+4:4})}).filter(x=>Math.abs(x-4)>.6)""")
            ok(at + s + ": the picks slot into each other", not gaps, gaps)
            if s == "crafting":
                odd = g.evaluate("()=>[...document.querySelectorAll('.cq-t b.q1')].map(e=>getComputedStyle(e).color).filter(c=>c!==getComputedStyle(document.body).color)")
                ok(at + "the picks' names in the page's own colour", not odd, odd)
                g.click("#houseChange")
                g.wait_for_timeout(150)
                g.mouse.move(2, 890)
                bad = g.evaluate(BAD)
                ok(at + "the auction house panel: every pick readable, whole and an arrow", not bad, bad)
                gaps = g.evaluate("""()=>[...document.querySelectorAll('.hp-set')].flatMap(b=>{const r=[...b.children].map(e=>[e.getBoundingClientRect(),parseFloat(getComputedStyle(e).getPropertyValue('--pt'))]);
                  return r.slice(1).map(([a,p],i)=>a.left+p-r[i][0].right)}).filter(x=>Math.abs(x-4)>.6)""")
                ok(at + "the auction house panel: they slot into each other", not gaps, gaps)
                g.keyboard.press("Escape")
        g.focus('.grp[data-group="prices"]')
        g.keyboard.press("Shift+Tab")
        line = g.evaluate("()=>getComputedStyle(document.activeElement).textDecorationLine")
        ok(at + "the keyboard's place is underlined", line == "underline", line)
        c.close()
    # the header once you're synced, from a wide window to a phone: the market box keeps its name and its arrow inside
    c = b.new_context(viewport={"width": 1280, "height": 700}, reduced_motion="reduce")
    serve_site(c)
    g = c.new_page()
    g.goto("https://margintools.app/")
    g.wait_for_timeout(1500)
    say_yes(g)
    g.wait_for_timeout(500)
    g.evaluate("""()=>{document.querySelector('#syncBtn').hidden=true;document.querySelector('.me').hidden=false;
      document.querySelector('#meProfs').innerHTML=['Tailoring 300','Enchanting 300'].map(t=>'<span class="me-p"><span class="me-ic"></span>'+t+'</span>').join('')}""")
    bad = []
    for w in (1280, 1100, 1041, 1040, 940, 901, 900, 760, 700, 641, 600, 390, 320):
        g.set_viewport_size({"width": w, "height": 700})
        g.wait_for_timeout(60)
        r = g.evaluate("""()=>{const q=s=>document.querySelector(s).getBoundingClientRect(),h=document.querySelector('#houseBar');
          return [q('#houseChange').right-q('.hc-caret').right, h.scrollWidth-h.clientWidth, innerWidth-q('#syncBox').right]}""")
        if r[0] < 10 or r[1] > 1 or r[2] < 8:
            bad.append((w, r))
    ok("synced header: the market box's name and arrow fit at every width", not bad, bad)
    c.close()
    b.close()
sys.exit(1 if fails else 0)
