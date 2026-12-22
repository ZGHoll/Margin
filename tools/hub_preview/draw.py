import json,re,sys,os,math
from PIL import Image,ImageDraw,ImageFont
from functools import lru_cache
K=2; M='C:/Users/zachd/Margin-2.0/addon/MarginScanner/'
D=json.load(open('ops.json',encoding='utf8'))
@lru_cache(None)
def font(c,z): return ImageFont.truetype(M+'Fonts/'+('Cinzel' if 'Cinzel' in c else 'Inter')+'-Margin.ttf',max(1,round(z*K)))
@lru_cache(None)
def media(n):
    try: return Image.open(M+'Media/'+n+'.tga').convert('RGBA')
    except Exception: return None
def tint(im,c):
    r,g,b,a=im.split(); f=lambda ch,k:ch.point(lambda v:int(v*max(0,min(1,k))))
    return Image.merge('RGBA',(f(r,c[0]),f(g,c[1]),f(b,c[2]),f(a,c[3])))
def nine(im,w,h,sl):
    l,t,r,b=[int(x) for x in (sl+[0]*4)[:4]]; W,H=im.size; o=Image.new('RGBA',(w,h))
    S=K/2 if False else 1
    dl,dt,dr,db=[min(int(x*K*0.5+0.5) if False else int(x),m) for x,m in((l,w//2),(t,h//2),(r,w//2),(b,h//2))]
    xs=[(0,l,0,dl),(l,W-r,dl,w-dr),(W-r,W,w-dr,w)]; ys=[(0,t,0,dt),(t,H-b,dt,h-db),(H-b,H,h-db,h)]
    for a,c,p,q in xs:
        for e,g,u,v in ys:
            if c>a and g>e and q>p and v>u: o.paste(im.crop((a,e,c,g)).resize((q-p,v-u)),(p,u))
    return o
warn=[]
def draw(name,ops):
    rs=ops[0]['r']; X0=min(o['r'][0] for o in ops if o['k']!='text'); Y0=min(o['r'][1] for o in ops if o['k']!='text')
    X0,Y0=380,168-40+40-0 if False else (380,0); Y0=round((900-564)/2-40)
    W,H=840*K,564*K
    im=Image.new('RGBA',(W,H),(10,13,24,255) if sys.argv[1:]!=['graphite'] else (20,20,20,255))
    for o in ops:
        x0,y0,x1,y1=[v for v in o['r']]; x0,x1=(x0-X0)*K,(x1-X0)*K; y0,y1=(y0-Y0)*K,(y1-Y0)*K; a=o['a']
        if o['k']=='line':
            ly=Image.new('RGBA',im.size); ImageDraw.Draw(ly).line((x0,y0,x1,y1),fill=tuple(int(v*255) for v in o['c'][:3])+(int(255*a),),width=int(o['w']*K)); im.alpha_composite(ly); continue
        if o['k']=='tex':
            w,h=round(x1-x0),round(y1-y0)
            if w<=0 or h<=0 or w>4000 or h>4000: continue
            if o.get('ct'): t=Image.new('RGBA',(w,h),tuple(int(max(0,min(1,v))*255) for v in o['ct'][:4]))
            else:
                n=re.split(r'[\\/]',o['tex'])[-1]; m=media(n)
                if m is None:
                    if 'WHITE' in o['tex'].upper(): t=Image.new('RGBA',(w,h),(255,)*4)
                    else: t=Image.new('RGBA',(w,h),(96,84,70,255))
                elif o.get('sl'): t=nine(m,w,h,o['sl'])
                else: t=m.resize((w,h),Image.LANCZOS)
                if (o.get('uv') or [0,1])[:2]==[1,0]: t=t.transpose(Image.FLIP_LEFT_RIGHT)
            if o.get('g'):
                d,c0,c1=o['g']; c0=c0+[1]*(4-len(c0)); c1=c1+[1]*(4-len(c1)); g=Image.new('RGBA',(w,1) if d=='HORIZONTAL' else (1,h)); n=max(g.size)
                for i in range(n):
                    k=i/max(1,n-1); k=k if d=='HORIZONTAL' else 1-k
                    g.putpixel((i,0) if d=='HORIZONTAL' else (0,i),tuple(int(255*max(0,min(1,c0[j]+(c1[j]-c0[j])*k))) for j in range(4)))
                g=g.resize((w,h)); from PIL import ImageChops; t=ImageChops.multiply(t,g)
            v=(o.get('vc') or [1,1,1,1])[:]; v[3]=v[3]*a; t=tint(t,v)
            px,py=round(x0),round(y0); sx,sy=max(0,-px),max(0,-py)
            if sx<w and sy<h and px<W and py<H: im.alpha_composite(t.crop((sx,sy,w,h)),(max(0,px),max(0,py)))
            continue
        # text
        f=font(o['f'],o['z']); s=o['t']; base=tuple(int(v*255) for v in o['c'][:3]); segs=[];col=base
        for part in re.split(r'(\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t)',s):
            if not part: continue
            if part.startswith('|c'): col=tuple(int(part[i:i+2],16) for i in (4,6,8))
            elif part=='|r': col=base
            elif part.startswith('|T'): segs.append(('icon',part,col))
            else: segs.append(('t',part,col))
        box=x1-x0; nat=o['nat']*K
        if x1<=x0+1 and nat>2: warn.append((name,'no room',s[:60]))
        lines=[segs]
        if nat>box+3:
            if o['wrap']:
                words=re.sub(r'\|c[0-9a-fA-F]{8}|\|r','',s).split(' ');lines=[];cur=''
                for q in words:
                    if f.getlength((cur+' '+q).strip())>box and cur: lines.append([('t',cur,base)]);cur=q
                    else: cur=(cur+' '+q).strip()
                lines.append([('t',cur,base)])
            else:
                warn.append((name,'cut',re.sub(r'\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t','',s)[:70]))
                left=box-f.getlength('...');ns=[]
                for kind,p,c in segs:
                    if kind=='icon': ns.append((kind,p,c));left-=12*K;continue
                    while p and f.getlength(p)>left: p=p[:-1]
                    ns.append((kind,p,c));left-=f.getlength(p)
                    if left<4: break
                ns.append(('t','...',base));lines=[ns]
        lh=o['z']*1.2*K
        d=ImageDraw.Draw(im); ty=y0
        for L in lines:
            wl=sum(f.getlength(p) if k=='t' else 12*K for k,p,_ in L)
            x=x0 if o['j']=='LEFT' else x1-wl if o['j']=='RIGHT' else (x0+x1-wl)/2
            for k,p,c in L:
                if k=='icon':
                    cc=(230,190,80) if 'old' in p else (190,195,205) if 'ilver' in p else (200,125,70); d.ellipse((x+2,ty+lh*.2,x+10*K,ty+lh*.2+9*K),fill=cc); x+=12*K
                else: d.text((x,ty+lh/2),p,font=f,fill=c+(int(255*a),),anchor='lm'); x+=f.getlength(p)
            ty+=lh
    return im.convert('RGB')
th=sys.argv[1] if len(sys.argv)>1 else 'navy'; os.makedirs('out_'+th,exist_ok=True)
for n,ops in D.items(): draw(n,ops).save(f'out_{th}/{n}.png')
for w in warn: print(w)
