# the open market: three shells (stage of the shop), in each of them the bays of tannery and tailor at their own stage 0..3
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
import numpy as np
from PIL import Image,ImageDraw
import court
CW,CH,BASE=390,312,310          # common canvas, the foremost post ends at row BASE, its middle is column 66
BAY=dict(tannery=(0,172,131,140),tailor=(131,172,65,140))   # rectangles in the canvas
def canvas():
    o=[]
    for im,_ in court.cut():
        q=np.asarray(im).copy(); t=q[...,:3].astype(int); z=(np.minimum(t[...,0],t[...,2])-t[...,1]>60)&(abs(t[...,0]-t[...,2])<45)&(q[...,3]>0); q[z,:3]=(58,44,38); im=Image.fromarray(q)
        a=q[...,3]>0; b=int(np.nonzero(a[:,50:85].any(1))[0].max()); c=Image.new('RGBA',(CW,CH)); c.alpha_composite(im.crop((0,max(0,b-BASE),im.width,im.height)),(0,max(0,BASE-b))); o.append(c)
    return o
S=None
OPENING=dict(tannery=[(0,176),(14,178),(60,222),(74,222),(124,198),(124,312),(0,312)],tailor=[(137,193),(185,171),(185,300),(137,300)])
AWN=dict(tannery=[(74,208),(127,182),(138,202),(138,213),(80,241),(72,236)],tailor=[(136,182),(192,155),(200,172),(200,186),(142,212),(136,206)])
def m(P):
    i=Image.new('L',(CW,CH)); ImageDraw.Draw(i).polygon(P,fill=255); return i
def variant(shell,tan,tai):
    global S
    S=S or canvas(); im=S[shell-1].copy()
    for n,v in(('tannery',tan),('tailor',tai)):
        src={0:1,1:2,2:2,3:3}[v]
        if src!=shell:
            k=m(OPENING[n])
            if shell==3: k=Image.fromarray(np.maximum(np.asarray(k),np.asarray(m(AWN[n]))))
            im.paste(S[src-1],(0,0),k)
        if v==2:
            a=S[2].copy(); q=np.asarray(a).copy(); k=np.asarray(m(AWN[n]))>0; rgb=q[...,:3].astype(int); k&=((rgb[...,2]>rgb[...,0]+12) if n=='tailor' else (rgb[...,0]>95)&(rgb[...,0]-rgb[...,2]>35)&(rgb[...,0]-rgb[...,2]<110)); q[~k]=0; im.alpha_composite(Image.fromarray(q))
    return im
if __name__=='__main__':
    O=Image.new('RGB',(CW*3,CH*3),(70,110,70))
    for r,(t) in enumerate(((0,1),(2,2),(3,3))):
        for s in(1,2,3): v=variant(s,*t); O.paste(v,((s-1)*CW,r*CH),v)
    O.resize((CW*9//2,CH*9//2),0).save('v.jpg',quality=90)
