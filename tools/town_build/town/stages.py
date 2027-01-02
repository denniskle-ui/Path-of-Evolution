"""The three open houses from outside at every stage of their parts. stage(house, n) = picture for stage n (0 = not open yet), aligned
to the middle state of the original; POLY / OVER say which pixels belong to which part. Run it for a contact sheet in WORK/stages.png"""
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
from paths import *
import numpy as np
from PIL import Image,ImageDraw
import big
PAD=14                                     # more room on both sides than the middle state needs
SHIFT=dict(inn=((0,23),(-6,0)),library_garden=((-9,4),(0,9)),craft_yard=((0,0),(0,0)))     # first and last state against the middle one
NAME=dict(Gasthaus='inn',Bücherei='library_garden',Handwerkerhof='craft_yard')
# parts: the first one takes what no other part claims
PART_=dict(inn=('tavern','healer','guild'),library_garden=('library','herbalist'),craft_yard=('smithy','workshop'))
BENCH=[(196,266),(262,236),(262,337),(218,337),(216,318),(196,316)]
POLY=dict(healer=[[(-60,80),(52,80),(52,131),(67,140),(68,170),(70,190),(108,170),(157,240),(141,250),(141,312),(100,360),(-60,360)]],
 guild=[[(52,-60),(360,-60),(360,150),(287,156),(159,222),(157,240),(108,170),(70,190),(68,170),(67,140),(52,131)]],
 herbalist=[[(-60,240),(-15,240),(75,221),(212,289),(216,300),(214,345),(222,360),(225,460),(-60,460)]],
 workshop=[[(192,-60),(360,-60),(360,262),(278,262),(278,224),(197,183),(192,125)],BENCH])
OVER=dict(guild={2:[(209,140),(236,140),(236,196),(209,196)],3:[(197,165),(262,158),(262,196),(236,209),(215,211),(197,200)]})   # hangs in front of another part at this stage
# stage 2 of the houses that start as a ruin: the middle state with these pieces of the last one
SECOND=dict(library_garden=[[(89,147),(101,129),(126,117),(137,128),(137,156),(119,164),(116,188),(95,178),(95,153)],[(140,175),(154,156),(185,142),(195,153),(194,184),(177,192),(175,206),(148,195),(149,175)],[(2,262),(128,325),(134,426),(0,366)]],
 craft_yard=[[(10,240),(78,272),(78,346),(55,346),(10,318)],[(111,349),(151,349),(151,383),(111,383)],BENCH])
B=None
def clean(im,k,n):
    "the pink ground shines through smoke and blades of grass"
    a=np.asarray(im).copy(); r,g,b=(a[...,i].astype(int) for i in range(3)); p=(np.minimum(r,b)-g>14)&(a[...,3]>0); yy,xx=np.mgrid[0:a.shape[0],0:a.shape[1]]; v=(r+2*g+b)/4
    if k=='library_garden' and n==2: p&=(xx>255)&(yy>300)
    c=np.dstack([v*1.02,v,v*1.04]) if (k,n)==('craft_yard',2) else np.dstack([v*.80,v*.86,v*.46]); a[p,:3]=np.clip(c[p],0,255); return Image.fromarray(a)
def state(k,n):
    global B
    if B is None:
        B=cached('big',big.load)
    im=B[k][n][0]; w,h=B[k][1][0].size; c=Image.new('RGBA',(w+2*PAD,h+2*PAD)); dx,dy=(0,0) if n==1 else SHIFT[k][n//2]; c.paste(im if n==1 else clean(im,k,n),(PAD+dx,PAD+dy)); return c
def poly(k,P):
    w,h=B[k][1][0].size; m=Image.new('L',(w+2*PAD,h+2*PAD)); [ImageDraw.Draw(m).polygon([(x+PAD,y+PAD) for x,y in p],fill=255) for p in P]; return m
def stages(k): return (1,2,3) if k=='inn' else (0,1,2,3)
def stage(k,n):
    if k=='inn': return state(k,n-1)
    im=state(k,(0,1,1,2)[n])
    if n==2: im.paste(state(k,2),(0,0),poly(k,SECOND[k]))
    return im
def mix(k,st):
    "the whole house with every part at its own stage, {part: stage}"
    first=PART_[k][0]; im=stage(k,st[first])
    for p in PART_[k][1:]: im.paste(stage(k,st[p]),(0,0),poly(k,POLY[p]+([OVER[p][st[p]]] if st[p] in OVER.get(p,{}) else [])))
    return im
if __name__=='__main__':
    R=[[mix('inn',dict(tavern=a,healer=b,guild=c)) for a,b,c in((1,1,1),(1,3,2),(3,1,2),(2,2,3),(3,3,1))],
       [mix('library_garden',dict(library=a,herbalist=b)) for a,b in((0,0),(1,0),(2,0),(0,2),(3,1))],
       [mix('craft_yard',dict(smithy=a,workshop=b)) for a,b in((0,0),(1,0),(0,1),(2,2),(1,3))]]
    S=Image.new('RGB',(5*350,1250),(90,130,70))
    for r,l in enumerate(R):
        for c,im in enumerate(l): S.paste(im,(c*350,r*400),im)
    S.save(WORK+'stages.png')
