# cuts the market court: three states at map size
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
from paths import *
import numpy as np
from PIL import Image
from scipy import ndimage as nd
def fill(q):
    "the gaps between wall and counter show the shaded floor, not the meadow behind"
    lb,n=nd.label(q[...,3]==0); e=set(np.r_[lb[0],lb[-1],lb[:,0],lb[:,-1]]); m=(lb>0)&~np.isin(lb,list(e)); m=m&(np.bincount(lb.ravel())[lb]>20); Y,X=np.nonzero(m); v=(((X//2+Y)%8<1)*-10)[:,None]; q[Y,X,:3]=np.clip(np.array([88,68,52])+v,0,255); q[Y,X,3]=255; return q
def cut(F=.42):
    I=np.asarray(Image.open(SRC+'town_market_court.jpg').convert('RGB')).astype(int); w=I.shape[1]//3; r,g,b=I[...,0],I[...,1],I[...,2]
    bg=(r>200)&(b>200)&(g<75)&(abs(r-b)<55); bg|=nd.binary_dilation(bg,iterations=3)&(np.minimum(r,b)-g>60)&(np.minimum(r,b)>105)&(abs(r-b)<70)
    lb,n=nd.label(~bg); z=nd.sum(~bg,lb,range(1,n+1)); keep=np.isin(lb,1+np.nonzero(z>250)[0]); lx=nd.sum(np.broadcast_to(np.arange(I.shape[1]),lb.shape)*(lb>0),lb,range(1,n+1))/z
    J=I.copy(); e=nd.binary_dilation(~keep,iterations=3)&(np.minimum(r,b)-g>25); J[e,0]=np.minimum(r[e],g[e]+22); J[e,2]=np.minimum(b[e],g[e]+12); o=[]
    for k in range(3):
        own=keep&np.isin(lb,1+np.nonzero((lx//w).astype(int)==k)[0]); a=np.dstack([np.clip(J,0,255),own*255]).astype(np.uint8); ys,xs=np.nonzero(own); c=Image.fromarray(a[ys.min():ys.max()+1,xs.min():xs.max()+1])
        c=c.resize((round(c.width*F),round(c.height*F)),Image.BOX); q=np.asarray(c).copy(); q[...,3]=np.where(q[...,3]>127,255,0); q=fill(q); o.append((Image.fromarray(q),(0,0)))
    return o
if __name__=='__main__':
    B=cut(); im=B[1][0]; print([b[0].size for b in B]); from PIL import ImageDraw
    s=3.4; S=Image.new('RGB',(im.width,im.height),(90,130,70)); S.paste(im,(0,0),im); S=S.resize((int(im.width*s),int(im.height*s)),Image.NEAREST); d=ImageDraw.Draw(S)
    for v in range(0,im.width,20): d.line([(v*s,0),(v*s,S.height)],fill=(255,255,255) if v%100==0 else (150,180,140),width=1); d.text((v*s+2,0),str(v),fill='yellow')
    for v in range(0,im.height,20): d.line([(0,v*s),(S.width,v*s)],fill=(255,255,255) if v%100==0 else (150,180,140),width=1); d.text((0,v*s),str(v),fill='yellow')
    S.save(WORK+'court.png')
