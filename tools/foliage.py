"""Deterministic branch crowns. Transparent cutouts use coverage-tested depth."""
from PIL import Image, ImageDraw
from pathlib import Path
import math, random
out=Path('assets/canopy')
out.mkdir(parents=True,exist_ok=True)
for variant in range(4):
    rng=random.Random(366+variant)
    im=Image.new('RGBA',(1024,1024),(50,75,31,0))
    draw=ImageDraw.Draw(im)
    tips=[]
    def limb(x,y,angle,length,width,depth):
        ax,ay=x,y
        for n in range(3):
            angle+=rng.uniform(-0.15,0.15)
            x+=math.sin(angle)*length/3
            y-=math.cos(angle)*length/3
            draw.line((ax,ay,x,y),(63,52,40),max(1,int(width*(1-n*0.12))))
            draw.line((ax,ay,x,y),(102,88,67),max(1,int(width*0.32)))
            ax,ay=x,y
        if depth:
            for i in [-1,1]:
                limb(x,y,angle*0.77+i*rng.uniform(0.24,0.9),length*rng.uniform(.58,.8),width*.65,depth-1)
        else:
            tips.append((x,y))
    for k in range(10):
        angle=(k-4.5)/5
        limb(512,810-110*(1-abs(angle)),angle*1.3,147+58*(1-abs(angle)),15,5)
    rng.shuffle(tips)
    for x,y in tips:
        if not (62<x<962 and 68<y<858):
            continue
        base=rng.uniform(.54,1.15)*(1.23-y/1740)
        for i in range(315):
            dx,dy=rng.gauss(0,24),rng.gauss(0,19)
            a,b=x+dx,y+dy
            light=base*rng.uniform(.71,1.43)*(1-dy*.009)
            rgb=tuple(int(light*c) for c in [(48,147,29),(37,125,34),(68,153,29),(40,138,39)][variant])
            u,v=rng.uniform(-6,6),rng.uniform(1,6)
            draw.polygon([(a-u,b-v),(a+v*.54,b-u*.54),(a+u,b+v),(a-v*.54,b+u*.54)],rgb)
    im.save(out/f'leaves{variant}.png')

