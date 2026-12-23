"""Raid section: every spec, the length slider, ticks, counts, search, lower ranks, the shopping list, the spec menu,
the missing-item form (with the server answering ok / 429 / 500 / not at all), and remembering your choices.
Four runs: desktop, phone, light theme and reduced motion."""
# parts: desk phone light desk-rm
import json, re, sys, time
from playwright.sync_api import sync_playwright
from common import serve_site, fixture, say_yes, Results
rj = fixture("raid.json")
RJ = json.loads(rj)
R = Results("raid")
ok = R.ok
def run(pw, w, h, theme, label, suggest_mode):
    b=pw.chromium.launch()
    ctx=b.new_context(viewport={'width':w,'height':h}, reduced_motion='reduce' if label.endswith('rm') else 'no-preference')
    pg=ctx.new_page()
    errs=[]; pg.on('pageerror',lambda e: errs.append(str(e)))
    sent=[]
    def sug(r):
        sent.append(r.request.post_data)
        mode=suggest_mode[0]
        if mode=='ok': r.fulfill(status=200, body='{"ok":true}', content_type='application/json', headers={'Access-Control-Allow-Origin':'*'})
        elif mode=='429': r.fulfill(status=429, body='{"ok":false,"error":"That\'s plenty for today, thank you."}', content_type='application/json', headers={'Access-Control-Allow-Origin':'*'})
        elif mode=='500': r.fulfill(status=500, body='oops', headers={'Access-Control-Allow-Origin':'*'})
        else: r.abort()
    serve_site(pg)
    pg.route('**/raid.json*',lambda r: r.fulfill(body=rj,content_type='application/json'))
    pg.route('**/suggest',sug)
    t0=time.time()
    pg.goto('https://margintools.app/',wait_until='domcontentloaded'); pg.wait_for_load_state('networkidle')
    if theme=='light': pg.evaluate("()=>document.documentElement.setAttribute('data-theme','light')")
    pg.locator('.grp[data-group="raid"]').click()
    pg.wait_for_selector('.rc-row', timeout=10000)
    ok(f'{label}: tab loads with rows', pg.locator('.rc-row').count()>0, f'{time.time()-t0:.1f}s')
    say_yes(pg)
    body=lambda: pg.locator('#consBody').inner_text()
    est=lambda: pg.locator('.rc-big').inner_text()
    # every spec
    bad=[]
    t1=time.time()
    for sp in RJ['specs']:
        c, s_ = sp['class'], sp['spec']
        chip=pg.locator('#consBody .rc-chip', has_text=re.compile(r'\b'+c+r'\b')).first
        chip.click(); pg.wait_for_timeout(60)
        if pg.locator('.rc-menu').count():
            pg.locator('.rc-mi', has=pg.locator('span', has_text=re.compile('^'+s_+'$'))).first.click(); pg.wait_for_timeout(60)
        title=pg.locator('.rc-title').inner_text().lower()
        txt=body()
        rows=pg.locator('.rc-row').count()
        counts=pg.locator('.rc-qty').evaluate_all("els=>els.map(e=>e.value)")
        if s_.lower() not in title and c.lower() not in title: bad.append(f'{c}/{s_}: title {title}')
        if rows!=len(sp['items']): bad.append(f'{c}/{s_}: {rows} rows vs {len(sp["items"])}')
        if re.search(r'undefined|NaN|null|\[object', txt): bad.append(f'{c}/{s_}: bad text')
        if any((not re.fullmatch(r'\d+',v)) or int(v)<1 for v in counts): bad.append(f'{c}/{s_}: counts {counts}')
        if 'Use:' in txt: bad.append(f'{c}/{s_}: Use: in text')
    ok(f'{label}: all {len(RJ["specs"])} specs render right', not bad, '; '.join(bad[:4]) + f' ({time.time()-t1:.1f}s)')
    # Fury warrior for detailed checks
    pg.locator('#consBody .rc-chip', has_text='Warrior').first.click(); pg.locator('.rc-mi', has_text='Fury').click(); pg.wait_for_timeout(100)
    def qty(name): return pg.locator('.rc-row', has=pg.locator('.rname', has_text=name)).first.locator('.rc-qty').input_value()
    def hours(v):
        pg.evaluate("v=>{const i=document.getElementById('rcHours'); i.value=v; i.dispatchEvent(new Event('input')); i.dispatchEvent(new Event('change'));}", str(v)); pg.wait_for_timeout(80)
        return pg.locator('#rcHours').input_value()
    ok(f'{label}: 4h counts (flask 2, Grizzly 8, Firewater 12, stone 16, rage 6)', [qty('Flask of the Titans'),qty('Elixir of the Grizzly'),qty('Distilled Firewater'),qty('Elemental Sharpening Stone'),qty('Mighty Rage Potion')]==['2','8','12','16','6'])
    ok(f'{label}: slider shows 4 hours on the right', pg.locator('.rc-len-v').inner_text()=='4 hours')
    hours(0.5); ok(f'{label}: 0.5h: flask 1, potion 1, reads half hour', qty('Flask of the Titans')=='1' and qty('Mighty Rage Potion')=='1' and pg.locator('.rc-len-v').inner_text()=='\u00bd hour', [qty('Flask of the Titans'),qty('Mighty Rage Potion'),pg.locator('.rc-len-v').inner_text()])
    hours(12); ok(f'{label}: 12h: flask 6, Grizzly 24, rage 18', [qty('Flask of the Titans'),qty('Elixir of the Grizzly'),qty('Mighty Rage Potion')]==['6','24','18'])
    v=hours(100); ok(f'{label}: past the end stays 12', v=='12', v)
    v=hours(0); ok(f'{label}: 0 stays 0.5', v=='0.5', v)
    v=hours(3.3); ok(f'{label}: 3.3h snaps to 3.5', v=='3.5' and pg.locator('.rc-len-v').inner_text()=='3\u00bd hours', [v,pg.locator('.rc-len-v').inner_text()])
    hours(1); ok(f'{label}: 1 hour singular, read out too', pg.locator('.rc-len-v').inner_text()=='1 hour' and pg.locator('#rcHours').get_attribute('aria-valuetext')=='1 hour')
    # the slider stays where it is, however long the cost gets
    at=lambda: pg.evaluate("()=>{const r=document.getElementById('rcHours').getBoundingClientRect();return [Math.round(r.left),Math.round(r.width)]}")
    hours(0.5); a0=at(); hours(12); ok(f'{label}: the slider keeps its place and width', at()==a0, [a0, at()])
    # one line an item (two on phones), nothing cut that matters: names whole, the effect whole on hover
    tall=pg.locator('.rc-row').evaluate_all("els=>Math.max(...els.map(e=>e.offsetHeight))")
    ok(f'{label}: slim rows', tall<=(44 if w>760 else 92), tall)
    cut=pg.locator('.rc-row').evaluate_all("els=>els.filter(e=>{const n=e.querySelector('.rname'),f=e.querySelector('.rc-eff');return n.scrollWidth>n.clientWidth+1||(f&&f.title!==f.textContent)}).map(e=>e.innerText)")
    ok(f'{label}: names whole, effects whole on hover', not cut, cut)
    if w<=760:   # a phone with a wide font: long names wrap, nothing runs off or into the count
        pg.evaluate("()=>{const s=document.createElement('style');s.id='wide';s.textContent='.rc-row *{font-family:Verdana,\"DejaVu Sans\",sans-serif!important}';document.head.append(s)}")
        off=pg.locator('.rc-row').evaluate_all("els=>els.filter(e=>{const b=e.getBoundingClientRect(),n=e.querySelector('.rname'),R=x=>x.getBoundingClientRect();return n.scrollWidth>n.clientWidth+1||R(n).bottom>R(e.querySelector('.rc-qty')).top+2||[...e.querySelectorAll('.rc-pr,.rc-ranks,.rc-qty')].some(x=>R(x).right>b.right+1)}).map(e=>e.innerText)")
        ok(f'{label}: fits with a wide font too', not off and pg.evaluate('document.documentElement.scrollWidth-innerWidth')<=0, off)
        pg.evaluate("()=>document.getElementById('wide').remove()")
    first=pg.locator('.rc-row').first
    ok(f'{label}: x beside the item on a computer, More on a phone', first.locator('.rc-x').is_visible()==(w>760) and first.locator('.rc-ranks').is_visible()==(w<=760))
    hours(4); pg.locator('#rcHours').focus(); pg.keyboard.press('ArrowRight'); pg.wait_for_timeout(100)
    ok(f'{label}: arrow key: +half hour, recounts, keeps focus', pg.locator('#rcHours').input_value()=='4.5' and pg.evaluate("document.activeElement.id")=='rcHours' and qty('Elixir of the Grizzly')=='9', [pg.locator('#rcHours').input_value(), qty('Elixir of the Grizzly')])
    sl=pg.locator('#rcHours'); sl.scroll_into_view_if_needed(); bb=sl.bounding_box()
    pg.mouse.click(bb['x']+bb['width']-2, bb['y']+bb['height']/2); pg.wait_for_timeout(120)
    ok(f'{label}: click at the right end: 12 hours', pg.locator('#rcHours').input_value()=='12' and qty('Flask of the Titans')=='6', pg.locator('#rcHours').input_value())
    pg.mouse.move(bb['x']+bb['width']-6, bb['y']+bb['height']/2); pg.mouse.down(); pg.mouse.move(bb['x']+bb['width']*0.3, bb['y']+bb['height']/2, steps=6)
    # counts and costs follow the drag, without letting go; letting go changes nothing more
    SNAP="()=>JSON.stringify([document.querySelector('.rc-len-v').textContent,document.querySelector('.rc-big').textContent,document.querySelector('.rc-mid').textContent,[...document.querySelectorAll('.rc-row')].map(r=>[r.querySelector('.rc-qty').value,r.querySelector('.rc-pr').textContent])])"
    seen=[]
    pg.evaluate("()=>{window.__sl=document.getElementById('rcHours')}")
    for f in (0.7,0.5,0.3):
        pg.mouse.move(bb['x']+bb['width']*f, bb['y']+bb['height']/2, steps=3); seen.append(est())
    mid=pg.locator('.rc-len-v').inner_text(); midF=qty('Flask of the Titans'); held=pg.evaluate(SNAP); pg.mouse.up(); pg.wait_for_timeout(120)
    ok(f'{label}: letting go changes nothing more', pg.evaluate(SNAP)==held)
    ok(f'{label}: the cost follows the drag', len(set(seen))==3, seen)
    ok(f'{label}: still the same slider, focused', pg.evaluate("window.__sl===document.getElementById('rcHours') && document.activeElement===window.__sl"))
    # what a full redraw at that length shows is what the drag showed
    ck0=pg.locator('.rc-row .rc-ckw').first; ck0.click(); pg.wait_for_timeout(60); pg.locator('.rc-row .rc-ckw').first.click(); pg.wait_for_timeout(80)
    ok(f'{label}: the same as a full redraw', pg.evaluate(SNAP)==held, [held[:200], pg.evaluate(SNAP)[:200]])
    ms=pg.evaluate("()=>{const i=document.getElementById('rcHours'),v=i.value,t=performance.now();for(let k=0;k<100;k++){i.value=k%2?2:9;i.dispatchEvent(new Event('input'))}i.value=v;i.dispatchEvent(new Event('input'));return (performance.now()-t)/101}")
    ok(f'{label}: a step takes well under a frame', ms<8, round(ms,2))
    ok(f'{label}: drag: label and counts follow', mid!='12 hours' and midF!='6', [mid, midF])
    hours(4)
    e0=est()
    ck=pg.locator('.rc-row', has=pg.locator('.rname', has_text='Flask of the Titans')).first.locator('.rc-ck')
    pg.locator('.rc-row', has=pg.locator('.rname', has_text='Flask of the Titans')).first.locator('.rc-ckw').click(); pg.wait_for_timeout(80); e1=est()
    pg.locator('.rc-row', has=pg.locator('.rname', has_text='Flask of the Titans')).first.locator('.rc-ckw').click(); pg.wait_for_timeout(80); e2=est()
    ok(f'{label}: untick lowers the estimate, tick restores', e1!=e0 and e2==e0, (e0,e1,e2))
    nb=pg.locator('.rc-actions .navbtn').inner_text()
    pg.locator('.rc-row', has=pg.locator('.rname', has_text='Flask of the Titans')).first.locator('.rc-ckw').click(); pg.wait_for_timeout(80)
    nb2=pg.locator('.rc-actions .navbtn').inner_text()
    ok(f'{label}: unticked item not counted in Add N', nb!=nb2, (nb,nb2))
    pg.locator('.rc-row', has=pg.locator('.rname', has_text='Flask of the Titans')).first.locator('.rc-ckw').click(); pg.wait_for_timeout(80)
    # custom count survives hours change? (by design kept)
    q=pg.locator('.rc-row', has=pg.locator('.rname', has_text='Distilled Firewater')).first.locator('.rc-qty'); q.fill('5'); q.dispatch_event('change'); pg.wait_for_timeout(80)
    hours(6); ok(f'{label}: a count you set is kept when the length changes', qty('Distilled Firewater')=='5')
    q=pg.locator('.rc-row', has=pg.locator('.rname', has_text='Distilled Firewater')).first.locator('.rc-qty'); q.fill('0'); q.dispatch_event('change'); pg.wait_for_timeout(80)
    ok(f'{label}: count 0 goes back to the worked-out count', qty('Distilled Firewater')=='18', qty('Distilled Firewater'))
    hours(4)
    # remove all, reset
    n=pg.locator('.rc-row').count()
    while pg.locator('.rc-row').count():
        if w>760: pg.locator('.rc-row .rc-x').first.click()
        else: pg.locator('.rc-row .rc-ranks').first.click(); pg.wait_for_timeout(40); pg.locator('.rc-rm').first.click()   # phones: open it, Remove
        pg.wait_for_timeout(40)
    ok(f'{label}: all removed: estimate ~0, button disabled', est().startswith('~0') and pg.locator('.rc-actions .navbtn').is_disabled(), est())
    pg.locator('.rc-reset').click(); pg.wait_for_timeout(100)
    ok(f'{label}: Reset brings the list back', pg.locator('.rc-row').count()==n)
    # search add
    a=pg.locator('.rc-add'); a.click(); a.type('zzzz'); pg.wait_for_timeout(100)
    ok(f'{label}: unknown name says so', 'No item called' in pg.locator('.rc-sug').inner_text())
    a.fill(''); a.type('superior mana'); pg.wait_for_timeout(100)
    ok(f'{label}: suggestions are consumables with a price', 'Superior Mana Potion' in pg.locator('.rc-sug').inner_text() and 'each' in pg.locator('.rc-sug').inner_text())
    a.press('Enter'); pg.wait_for_timeout(100)
    ok(f'{label}: Enter adds the top one', pg.locator('.rc-row .rname', has_text='Superior Mana Potion').count()==1)
    a=pg.locator('.rc-add'); a.click(); a.type('superior mana'); pg.wait_for_timeout(100)
    ok(f'{label}: an added item shows "on the list"', 'on the list' in pg.locator('.rc-sug').inner_text())
    a.press('Enter'); pg.wait_for_timeout(100)
    ok(f'{label}: adding it again does not duplicate', pg.locator('.rc-row .rname', has_text='Superior Mana Potion').count()==1)
    a=pg.locator('.rc-add'); a.click(); a.type('flask of the ti'); pg.wait_for_timeout(100); a.press('Enter'); pg.wait_for_timeout(100)
    ok(f'{label}: adding a spec item already listed does not duplicate', pg.locator('.rc-row .rname', has_text='Flask of the Titans').count()==1)
    a=pg.locator('.rc-add'); a.click(); a.type('mana pot'); pg.wait_for_timeout(100); a.press('ArrowDown'); a.press('ArrowDown'); a.press('ArrowUp'); pg.wait_for_timeout(50)
    on=pg.locator('.rc-opt.on .rc-on').inner_text(); a.press('Enter'); pg.wait_for_timeout(100)
    ok(f'{label}: arrow keys pick, Enter adds that one', pg.locator('.rc-row .rname', has_text=on).count()>=1, on)
    a=pg.locator('.rc-add'); a.click(); a.type('mana'); pg.wait_for_timeout(80); a.press('Escape'); pg.wait_for_timeout(50)
    ok(f'{label}: Esc closes suggestions', not pg.locator('.rc-sug').is_visible())
    # ranks
    r=pg.locator('.rc-row', has=pg.locator('.rname', has_text='Elixir of the Grizzly')).first
    r.locator('.rc-ranks').click(); pg.wait_for_timeout(80)
    subs=pg.locator('.rc-sub .rname').all_inner_texts()
    ok(f'{label}: Grizzly lower ranks listed, most effective first', subs[:2]==['Elixir of Greater Strength','Elixir of Strength'], subs)
    pg.locator('.rc-sub', has_text='Elixir of Greater Strength').locator('.rc-use').click(); pg.wait_for_timeout(100)
    ok(f'{label}: Use instead swaps it in, counted by its own duration (1h -> 4)', qty('Elixir of Greater Strength')=='4' and pg.locator('.rc-row .rname', has_text='Elixir of the Grizzly').count()==0)
    r=pg.locator('.rc-row', has=pg.locator('.rname', has_text='Elixir of Greater Strength')).first
    ok(f'{label}: swapped row says Instead of', 'Instead of Elixir of the Grizzly' in r.inner_text())
    hours(2); ok(f'{label}: swapped item recounts with length', qty('Elixir of Greater Strength')=='2'); hours(4)
    r.locator('.rc-ranks').click(); pg.wait_for_timeout(80)
    pg.locator('.rc-sub', has_text='Elixir of the Grizzly').locator('.rc-use').click(); pg.wait_for_timeout(100)
    ok(f'{label}: Back to this restores the original', qty('Elixir of the Grizzly')=='8')
    # shopping list
    before=int(pg.locator('#listCount').inner_text() or 0)
    nbtn=pg.locator('.rc-actions .navbtn'); n_on=int(re.search(r'\d+', nbtn.inner_text()).group())
    nbtn.click(); pg.wait_for_timeout(150)
    after=int(pg.locator('#listCount').inner_text() or 0)
    ok(f'{label}: Add N adds N items to the shopping list', after-before==n_on, (before,after,n_on))
    # caster with farmed rune twin
    pg.locator('#consBody .rc-chip', has_text='Warlock').first.click(); pg.wait_for_timeout(100)
    pg.locator('.rc-mi', has_text='Affliction').first.click(); pg.wait_for_timeout(100)
    rr=pg.locator('.rc-row', has=pg.locator('.rname', has_text='Dark Rune')).first
    rr.locator('.rc-ranks').click(); pg.wait_for_timeout(80)
    pg.locator('.rc-sub', has_text='Demonic Rune').locator('.rc-use').click(); pg.wait_for_timeout(100)
    drow=pg.locator('.rc-row', has=pg.locator('.rname', has_text='Demonic Rune')).first.inner_text()
    nb=pg.locator('.rc-actions .navbtn').inner_text()
    ok(f'{label}: farmed Demonic Rune: says it can\'t be traded, left out of Add N', "can't be traded" in drow and str(pg.locator('.rc-row').count()-1) in nb, (drow[-40:], nb))
    # dropdown behaviour
    pg.locator('#consBody .rc-chip', has_text='Paladin').first.click(); pg.wait_for_timeout(80)
    mb=pg.locator('.rc-menu').bounding_box(); vw=pg.evaluate('innerWidth')
    ok(f'{label}: Paladin menu stays on screen', mb and mb['x']>=0 and mb['x']+mb['width']<=vw+1, mb)
    pg.keyboard.press('Escape'); pg.wait_for_timeout(80)
    ok(f'{label}: Esc closes the menu', pg.locator('.rc-menu').count()==0)
    pg.locator('#consBody .rc-chip', has_text='Paladin').first.click(); pg.wait_for_timeout(80)
    pg.mouse.click(5, h-5); pg.wait_for_timeout(80)
    ok(f'{label}: a click elsewhere closes the menu', pg.locator('.rc-menu').count()==0)
    # layout
    ov=pg.evaluate('document.documentElement.scrollWidth > innerWidth + 1')
    ok(f'{label}: no sideways scroll', not ov)
    # light theme name colour
    if theme=='light':
        col=pg.locator('.rc-row .rname.q1').first.evaluate('e=>getComputedStyle(e).color')
        ok(f'{label}: light theme names not white', col!='rgb(255, 255, 255)', col)
    # suggestion form
    pg.locator('#consBody .rc-chip', has_text='Mage').first.click(); pg.locator('.rc-mi', has_text='Fire').click(); pg.wait_for_timeout(80)
    pg.locator('.rc-misslink').click(); pg.wait_for_timeout(80)
    send=pg.locator('.rc-mform button[type=submit]')
    send.click(); pg.wait_for_timeout(80)
    ok(f'{label}: empty item asks which item', 'Which item' in pg.locator('.rc-mstatus').inner_text())
    ok(f'{label}: form starts on the spec you are viewing', pg.locator('.rc-mf select').nth(0).input_value()=='Mage' and pg.locator('.rc-mf select').nth(1).input_value()=='Fire')
    pg.locator('.rc-mf select').nth(0).select_option('Priest'); pg.wait_for_timeout(50)
    opts=pg.locator('.rc-mf select').nth(1).evaluate("s=>[...s.options].map(o=>o.textContent)")
    ok(f'{label}: spec list follows the class (+ All specs)', opts==['Discipline','Holy','Shadow','All Priest specs'], opts)
    pg.locator('.rc-mf select').nth(1).select_option('*')
    pg.locator('.rc-mf input').first.fill('Juju Power'); 
    for mode,expect in (('429','plenty'),('500',"didn't send"),('fail',"didn't send")):
        suggest_mode[0]=mode; send.click(); pg.wait_for_timeout(250)
        ok(f'{label}: server {mode}: says so, button usable', expect in pg.locator('.rc-mstatus').inner_text() and send.is_enabled(), pg.locator('.rc-mstatus').inner_text())
    suggest_mode[0]='ok'; send.click(); pg.wait_for_timeout(300)
    ok(f'{label}: success: thanks overlay', pg.locator('.rc-thx').count()==1 and 'Got it, thanks!' in pg.locator('.rc-thx').inner_text())
    last=json.loads(sent[-1]) if sent else {}
    ok(f'{label}: sent item, "all Priest specs", note', last.get('item')=='Juju Power' and last.get('spec')=='all Priest specs', last)
    ok(f'{label}: form cleared after success', pg.locator('.rc-mf input').first.input_value()=='')
    pg.keyboard.press('Escape'); pg.wait_for_timeout(400)
    ok(f'{label}: Esc closes the overlay', pg.locator('.rc-thx').count()==0)
    pg.locator('.rc-mf input').first.fill('Thing'); send.click(); pg.wait_for_timeout(300)
    pg.locator('.rc-thx').click(); pg.wait_for_timeout(400)
    ok(f'{label}: a click closes the overlay', pg.locator('.rc-thx').count()==0)
    pg.locator('.rc-mf input').first.fill('Thing two'); send.click(); pg.wait_for_timeout(4800)
    ok(f'{label}: the overlay closes on its own', pg.locator('.rc-thx').count()==0)
    # persistence
    pg.locator('#consBody .rc-chip', has_text='Druid').first.click(); pg.locator('.rc-mi', has_text='Guardian').click(); pg.wait_for_timeout(80)
    hours(5)
    pg.reload(); pg.wait_for_load_state('networkidle')
    if theme=='light': pg.evaluate("()=>document.documentElement.setAttribute('data-theme','light')")
    pg.locator('.grp[data-group="raid"]').click(); pg.wait_for_selector('.rc-row')
    ok(f'{label}: spec and length kept after reload', 'guardian' in pg.locator('.rc-title').inner_text().lower() and pg.locator('#rcHours').input_value()=='5')
    # old links to the Crafting tab open the Raid section; its own address
    pg.goto('https://margintools.app/#t=cons', wait_until='networkidle'); pg.wait_for_selector('.rc-row', timeout=10000)
    ok(f'{label}: old #t=cons link opens Raid', pg.locator('#sec-raid').is_visible() and pg.locator('.grp[data-group="raid"]').get_attribute('aria-pressed')=='true')
    ok(f'{label}: Raid has its own address', pg.evaluate('location.pathname').endswith('/raid'), pg.evaluate('location.pathname'))
    ok(f'{label}: Crafting no longer has a Raid consumables tab', pg.locator('[data-ctab="cons"]').count()==0)
    ok(f'{label}: no page errors', not errs, errs[:3])
    b.close()
with sync_playwright() as pw:
    for w,h,theme,label in ((1280,900,'dark','desk'),(390,844,'dark','phone'),(1280,900,'light','light'),(1280,900,'dark','desk-rm')):
        if not sys.argv[1:] or label in sys.argv[1:]: run(pw,w,h,theme,label,['ok'])
R.done()
