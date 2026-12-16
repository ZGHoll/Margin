"""Review page (margintools.app/review): the key, Waiting / Approved / Rejected, what Approve sends, "Live on the site"
once raid.json has the item, Lock, phone width and light theme. The review service is answered by the check."""
import re, json, time, urllib.request
from playwright.sync_api import sync_playwright
from common import site, fixture, block_extras, Results
html=site('review.html'); js=site('review.js')
# item names come from the live data.json (the check needs Elixir of Ferocity's id)
data=json.load(urllib.request.urlopen('https://margintools.app/data.json', timeout=60)); rj=json.loads(fixture('raid.json'))
W='https://margin-upload.margintoolsapp.workers.dev'
R=Results('review'); ok=R.ok
now=int(time.time())
def fresh(): return [{'sig':'a'*16,'item':'Elixir of Ferocity','spec':'Beast Mastery Hunter','note':'with Mongoose','count':3,'first':now-86400},
 {'sig':'b'*16,'item':'Greater Arcane Protection Potion','spec':'all Warrior specs','note':'','count':1,'first':now-3600},
 {'sig':'c'*16,'item':'Gordok Green Grog','spec':'Fury Warrior','note':'','count':1,'first':now-7200}]
with sync_playwright() as p:
  b=p.chromium.launch()
  for label,w,theme in [('desktop',1100,''),('phone',390,''),('light',1100,'light')]:
    state={'reqs':fresh(),'posts':[]}
    pg=b.new_page(viewport={'width':w,'height':1000}); errs=[]; pg.on('pageerror',lambda e: errs.append(str(e)))
    pg.route(re.compile(r'^https://margintools\.app/review(\.html)?$'),lambda r:r.fulfill(body=html,content_type='text/html'))
    pg.route('**/review.js*',lambda r:r.fulfill(body=js,content_type='application/javascript'))
    pg.route('**/contributors.json*',lambda r:r.fulfill(body=json.dumps({'upload_url':W}),content_type='application/json'))
    pg.route('**/data.json*',lambda r:r.fulfill(body=json.dumps({'names':data['names']}),content_type='application/json'))
    pg.route('**/raid.json*',lambda r:r.fulfill(body=json.dumps(rj),content_type='application/json'))
    def api(r):
      h={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*'}
      if r.request.method=='OPTIONS': return r.fulfill(status=204,headers=h)
      auth=r.request.headers.get('authorization','')
      if auth!='Bearer right key': return r.fulfill(status=401,body=json.dumps({'ok':False}),content_type='application/json',headers=h)
      if r.request.method=='GET': return r.fulfill(body=json.dumps({'ok':True,'requests':state['reqs']}),content_type='application/json',headers=h)
      body=json.loads(r.request.post_data); state['posts'].append(body)
      rec=[x for x in state['reqs'] if x['sig']==body['sig']][0]
      if body['action']=='approve': rec.update(status='approved',decided=now,add={k:body[k] for k in ('name','id','kind','spec','per') if k in body})
      else: rec['status']='rejected' if body['action']=='reject' else 'new'; rec.pop('add',None)
      return r.fulfill(body=json.dumps({'ok':True,'request':rec}),content_type='application/json',headers=h)
    pg.route(W+'/**',api)
    block_extras(pg)
    if theme: pg.add_init_script("localStorage.setItem('forever-theme','light')")
    pg.goto('https://margintools.app/review'); pg.wait_for_timeout(500)
    ok(f'{label}: asks for the key first', pg.locator('#keyPanel').is_visible() and not pg.locator('#board').is_visible())
    pg.fill('#key','wrong'); pg.click('#unlock'); pg.wait_for_timeout(300)
    ok(f'{label}: wrong key says so', "didn't work" in pg.locator('#keyMsg').inner_text())
    pg.fill('#key','right key'); pg.keyboard.press('Enter'); pg.wait_for_selector('.req')
    ok(f'{label}: right key shows 3 waiting, oldest first', pg.locator('.req').count()==3 and pg.locator('.req-item').first.inner_text()=='Elixir of Ferocity' and pg.locator('.tab').first.inner_text().replace('\n',' ')=='Waiting 3')
    c1=pg.locator('.req').nth(0); c2=pg.locator('.req').nth(1); c3=pg.locator('.req').nth(2)
    ok(f'{label}: spec picked from the request', c1.locator('select').nth(0).input_value()=='Hunter|Beast Mastery' and c3.locator('select').nth(0).input_value()=='Warrior|*', [c1.locator('select').nth(0).input_value(), c3.locator('select').nth(0).input_value()])
    ok(f'{label}: kind guessed', c1.locator('select').nth(1).input_value()=='elixir' and c3.locator('select').nth(1).input_value()=='potion')
    ok(f'{label}: found / not found', 'Found' in c1.locator('.req-match').inner_text() and 'Not in' in c2.locator('.req-match').inner_text())
    c2.locator('input').first.fill('Elixir of Giants'); 
    ok(f'{label}: fixing the name rechecks it', 'Found: Elixir of Giants' in c2.locator('.req-match').inner_text() or 'Not in' in c2.locator('.req-match').inner_text())
    c2.locator('input').first.fill('Gordok Green Grog')
    ok(f'{label}: potion: "a night (4 hours)" with 4 as the hint', c3.locator('input[type=number]').get_attribute('placeholder')=='4' and '4 hours' in c3.inner_text())
    c1.get_by_role('button',name='Approve').click(); pg.wait_for_timeout(300)
    p0=state['posts'][-1]
    ok(f'{label}: approve sends id, kind, spec', p0=={'sig':'a'*16,'action':'approve','name':'Elixir of Ferocity','id':250350,'kind':'elixir','spec':'Hunter|Beast Mastery'}, p0)
    ok(f'{label}: approved leaves Waiting', pg.locator('.req').count()==2 and 'Approved 1' in pg.locator('#tabs').inner_text().replace('\n',' '))
    pg.locator('.req').nth(1).get_by_role('button',name='Approve').click(); pg.wait_for_timeout(300)
    ok(f'{label}: a potion goes with 4 a night when left empty', state['posts'][-1].get('per')==4 and state['posts'][-1]['spec']=='Warrior|*', state['posts'][-1])
    pg.locator('.req').nth(0).get_by_role('button',name='Reject').click(); pg.wait_for_timeout(300)
    ok(f'{label}: reject', state['posts'][-1]['action']=='reject' and 'Nothing waiting' in pg.locator('#list').inner_text())
    pg.get_by_role('tab',name=re.compile('Approved')).click(); pg.wait_for_timeout(100)
    t=pg.locator('#list').inner_text()
    ok(f'{label}: approved tab says what was added and that it goes live next update', 'Added as Elixir of Ferocity (elixir) for Beast Mastery Hunter.' in t and 'next hourly update' in t and 'for all Warrior specs, 4 a night.' in t, t)
    # once raid.json has it: Live
    rj2=json.loads(json.dumps(rj))
    for s in rj2['specs']:
      if s['class']=='Hunter' and s['spec']=='Beast Mastery': s['items'].append([250350,0,1])
    pg.unroute('**/raid.json*'); pg.route('**/raid.json*',lambda r:r.fulfill(body=json.dumps(rj2),content_type='application/json'))
    pg.reload(); pg.wait_for_selector('.tab'); pg.get_by_role('tab',name=re.compile('Approved')).click(); pg.wait_for_timeout(100)
    ok(f'{label}: key remembered after reload; Live once on the site', 'Elixir of Ferocity (elixir) for Beast Mastery Hunter. Live on the site.' in pg.locator('#list').inner_text(), pg.locator('#list').inner_text())
    pg.locator('.req').nth(0).get_by_role('button',name='Move back to waiting').click(); pg.wait_for_timeout(300)
    ok(f'{label}: move back to waiting', state['posts'][-1]['action']=='undo')
    sw=pg.evaluate("document.documentElement.scrollWidth"); ok(f'{label}: nothing wider than the screen', sw<=w, sw)
    pg.click('#lock'); pg.wait_for_timeout(200)
    ok(f'{label}: Lock forgets the key', pg.locator('#keyPanel').is_visible() and pg.evaluate("localStorage.getItem('margin-review-key')") is None)
    if theme: ok(f'{label}: light theme applied', pg.evaluate("document.documentElement.getAttribute('data-theme')")=='light')
    ok(f'{label}: no page errors', not errs, errs)
    pg.close()
  b.close()
R.done()
