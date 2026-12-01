# Contact sheet of a tools/headless/render.sh -R burst:
#   contact-sheet.py <frames-dir> <out.png> <every-nth> <x0,y0,x1,y1 crop> [columns]
import sys
from pathlib import Path
from PIL import Image, ImageDraw
d=Path(sys.argv[1]); out=sys.argv[2]; step=int(sys.argv[3]); box=tuple(map(int,sys.argv[4].split(',')))
files=sorted(d.glob('*.png'))[::step]
ims=[Image.open(f).crop(box) for f in files]
w,h=ims[0].size; cols=int(sys.argv[5]) if len(sys.argv)>5 else 8
rows=(len(ims)+cols-1)//cols
sheet=Image.new('RGB',(cols*w,rows*h),'magenta')
for i,(f,im) in enumerate(zip(files,ims)):
    sheet.paste(im,((i%cols)*w,(i//cols)*h)); ImageDraw.Draw(sheet).text(((i%cols)*w+4,(i//cols)*h+4),f.stem,fill='yellow')
sheet.save(out); print(out, sheet.size)
