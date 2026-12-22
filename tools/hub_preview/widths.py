import sys
from PIL import ImageFont
F='C:/Users/zachd/Margin-2.0/addon/MarginScanner/Fonts/'
o='WID={}\n'
for k,f in (('I','Inter-Margin.ttf'),('C','Cinzel-Margin.ttf')):
    t=ImageFont.truetype(F+f,100); cs=[chr(i) for i in range(32,384)]+['\u2019','\u2026','\u2013']
    o+='WID.%s={'%k+','.join('["%s"]=%.3f'%(c.replace('\\','\\\\').replace('"','\\"'),t.getlength(c)/100) for c in cs if c.isprintable())+'}\n'
open('widths.lua','w',encoding='utf8').write(o)
