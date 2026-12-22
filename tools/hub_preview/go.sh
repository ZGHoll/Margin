export PATH="$PATH:/c/Users/zachd/AppData/Local/Programs/Lua/bin" HERE=C:/Users/zachd/AppData/Local/Temp/claude/s/440695583724/scratchpad/hubview PRICES=C:/Users/zachd/AppData/Local/Temp/claude/s/440695583724/scratchpad/live/Prices.lua
(cd /c/Users/zachd/Margin-2.0 && timeout 60 lua $HERE/view.lua $1 2>&1 | tail -15) && timeout 200 python3 draw.py $1 | sort | uniq -c | head -${2:-90}
python3 - $1 <<'P'
from PIL import Image
import glob,os,sys
fs=sorted(glob.glob('out_%s/*.png'%sys.argv[1])); print(len(fs))
for k in range(0,len(fs),4):
    o=Image.new('RGB',(2*860,2*584),(60,60,60))
    for i,f in enumerate(fs[k:k+4]): o.paste(Image.open(f).resize((840,564),Image.LANCZOS),((i%2)*860+8,(i//2)*584+8))
    o.save(f'sheet{k//4}.png'); print(k//4,[os.path.basename(f) for f in fs[k:k+4]])
P
