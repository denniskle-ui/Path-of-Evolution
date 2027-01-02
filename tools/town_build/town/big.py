# cuts the four big houses: BIG[name][state] = picture at map size, origin of the cell kept in OFF
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
from paths import *
import numpy as np
from PIL import Image
from scipy import ndimage as nd
S=SRC; F=.35
def load():
    B={}
    for k in('inn','library_garden','market_hall','craft_yard'):
        I=np.asarray(Image.open(S+'town_%s.jpg'%k).convert('RGB')).astype(int); w=I.shape[1]//3; B[k]=[]
        r,g,b=I[...,0],I[...,1],I[...,2]; bg=(r>200)&(b>200)&(g<75)&(abs(r-b)<55); bg|=nd.binary_dilation(bg,iterations=3)&(np.minimum(r,b)-g>60)&(np.minimum(r,b)>105)&(abs(r-b)<70)
        lb,n=nd.label(~bg); z=nd.sum(~bg,lb,range(1,n+1)); keep=np.isin(lb,1+np.nonzero(z>250)[0])
        lx=nd.sum(np.broadcast_to(np.arange(I.shape[1]),lb.shape)*(lb>0),lb,range(1,n+1))/z   # middle of every piece: which cell it belongs to
        J=I.copy()
        if k=='library_garden':   # the pink ground shines through the glass: back to pale green
            p=(np.minimum(r,b)-g>8)&(b>r-6)&(b>120); J[p,0]=(g[p]*.90).astype(int); J[p,2]=np.minimum(b[p],(g[p]*1.02).astype(int))
        e=nd.binary_dilation(~keep,iterations=3)&(np.minimum(r,b)-g>25); J[e,0]=np.minimum(r[e],g[e]+22); J[e,2]=np.minimum(b[e],g[e]+12)
        for n_ in range(3):
            own=keep&np.isin(lb,1+np.nonzero((lx//w).astype(int)==n_)[0]); a=np.dstack([np.clip(J,0,255),own*255]).astype(np.uint8)
            ys,xs=np.nonzero(own); x0,y0,x1,y1=xs.min(),ys.min(),xs.max()+1,ys.max()+1; c=Image.fromarray(a[y0:y1,x0:x1])
            c=c.resize((round(c.width*F),round(c.height*F)),Image.BOX); q=np.asarray(c).copy(); q[...,3]=np.where(q[...,3]>127,255,0); B[k].append((Image.fromarray(q),(int(x0-n_*w),int(y0))))
    return B
if __name__=='__main__':
    B=load(); W=Image.new('RGBA',(1100,1320),(90,130,70,255))
    for r,k in enumerate(B):
        for n,(im,o) in enumerate(B[k]): print(k,n,im.size,o); W.alpha_composite(im,(n*366,r*330))
    W.save(WORK+'big.png')
