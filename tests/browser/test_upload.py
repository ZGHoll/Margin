"""Upload page: the thank-you animation after an upload (desktop, phone, reduced motion), closing it, one at a time,
light theme, and no thank-you when the upload fails. The upload service is answered by the check, never called."""
import os, re, json
from playwright.sync_api import sync_playwright
from common import site, block_extras, Results
html=site('upload.html'); js=site('upload.js'); syncjs=site('sync.js')
R=Results('upload'); ok=R.ok
code="MARGINUP1;h=1:113;n=1429,41.2,52.3,2447,1765400000"
with sync_playwright() as p:
  b=p.chromium.launch()
  for label,motion,w in [('desktop','no-preference',1280),('phone','no-preference',390),('reduced','reduce',1280)]:
    ctx=b.new_context(viewport={'width':w,'height':900},reduced_motion=motion); pg=ctx.new_page()
    errs=[]; pg.on('pageerror',lambda e: errs.append(str(e)))
    pg.route(re.compile(r'^https://margintools\.app/upload(\.html)?$'),lambda r:r.fulfill(body=html,content_type='text/html'))
    pg.route('**/upload.js*',lambda r:r.fulfill(body=js,content_type='application/javascript'))
    pg.route('**/sync.js*',lambda r:r.fulfill(body=syncjs,content_type='application/javascript'))
    pg.route('**/contributors.json*',lambda r:r.fulfill(body=json.dumps({'upload_url':'https://margin-upload.margintoolsapp.workers.dev','contributors':{}}),content_type='application/json'))
    hits=[]
    def up(r):
      hits.append(1); r.fulfill(body=json.dumps({'ok':True,'items':3}),content_type='application/json',headers={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*'})
    pg.route('https://margin-upload.margintoolsapp.workers.dev/**',up)
    block_extras(pg)
    pg.goto('https://margintools.app/upload'); pg.wait_for_timeout(400)
    pg.fill('#code',code); pg.locator('#code').dispatch_event('input'); pg.wait_for_timeout(100)
    en=pg.locator('#go').is_enabled()
    ok(f'{label}: upload button ready', en)
    pg.click('#go'); pg.wait_for_selector('.mt-hit',timeout=5000)
    ok(f'{label}: thank-you shows after an upload', pg.locator('.mt-hit-text').inner_text()=='Thanks for helping keep Margin accurate!' and len(hits)==1)
    ok(f'{label}: result box still says Uploaded', 'Uploaded' in pg.locator('#result').inner_text(), pg.locator('#result').inner_text())
    pg.wait_for_timeout(1600)
    box=pg.locator('.mt-logo').bounding_box(); tb=pg.locator('.mt-hit-text').bounding_box()
    # target center in svg: x=26 of viewBox -12..64 -> 0.5
    cx=box['x']+box['width']*(26+12)/76; tx=tb['x']+tb['width']/2
    ok(f'{label}: target centred over the text', abs(cx-tx)<2, (cx,tx))
    ok(f'{label}: logo on screen', box['x']>=0 and box['x']+box['width']<=w)
    lines=round(tb['height']/(1.1*16*1.45))
    # one line on Windows (any width) and on Mac fonts at desktop width; wider Linux fonts wrap it to two (balanced), which is fine
    ok(f'{label}: text lines ({lines})', 1 <= lines <= 2 and (lines==2 if w<500 and os.name!='nt' else True), tb)
    if motion=='reduce':
      ok(f'{label}: no animations running', len(pg.evaluate("document.getAnimations().filter(a=>a.playState==='running')"))==0)
    pg.keyboard.press('Escape'); pg.wait_for_timeout(400)
    ok(f'{label}: Esc closes', pg.locator('.mt-hit').count()==0)
    pg.fill('#code',code); pg.locator('#code').dispatch_event('input'); pg.click('#go'); pg.wait_for_selector('.mt-hit')
    pg.locator('.mt-hit').click(); pg.wait_for_timeout(400)
    ok(f'{label}: click closes', pg.locator('.mt-hit').count()==0)
    pg.fill('#code',code); pg.locator('#code').dispatch_event('input'); pg.click('#go'); pg.wait_for_selector('.mt-hit')
    pg.wait_for_timeout(4700)
    ok(f'{label}: closes itself after ~4 s', pg.locator('.mt-hit').count()==0)
    # two uploads back to back: only one overlay
    pg.fill('#code',code); pg.locator('#code').dispatch_event('input'); pg.click('#go'); pg.wait_for_selector('.mt-hit')
    pg.fill('#code',code); pg.locator('#code').dispatch_event('input'); pg.click('#go'); pg.wait_for_timeout(300)
    ok(f'{label}: one overlay at a time', pg.locator('.mt-hit').count()==1)
    pg.evaluate("document.documentElement.setAttribute('data-theme','light')"); pg.wait_for_timeout(50)
    ok(f'{label}: text stays light on the dim in light theme', pg.evaluate("getComputedStyle(document.querySelector('.mt-hit-text')).color")=='rgb(243, 234, 210)')
    ok(f'{label}: no page errors', not errs, errs)
    ctx.close()
  # failed upload: no celebration
  ctx=b.new_context(); pg=ctx.new_page()
  pg.route(re.compile(r'^https://margintools\.app/upload(\.html)?$'),lambda r:r.fulfill(body=html,content_type='text/html'))
  pg.route('**/upload.js*',lambda r:r.fulfill(body=js,content_type='application/javascript'))
  pg.route('**/sync.js*',lambda r:r.fulfill(body=syncjs,content_type='application/javascript'))
  pg.route('**/contributors.json*',lambda r:r.fulfill(body=json.dumps({'upload_url':'https://margin-upload.margintoolsapp.workers.dev','contributors':{}}),content_type='application/json'))
  pg.route('https://margin-upload.margintoolsapp.workers.dev/**',lambda r:r.fulfill(status=500,body=json.dumps({'ok':False,'error':'Nope.'}),content_type='application/json',headers={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*'}))
  block_extras(pg)
  pg.goto('https://margintools.app/upload'); pg.wait_for_timeout(400)
  pg.fill('#code',code); pg.locator('#code').dispatch_event('input'); pg.click('#go'); pg.wait_for_timeout(800)
  ok('failed upload: no thank-you, error shown', pg.locator('.mt-hit').count()==0 and 'Nope' in pg.locator('#result').inner_text())
  b.close()
R.done()
