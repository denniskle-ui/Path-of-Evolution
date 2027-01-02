"""Cuts the sheets with pink background into single pieces and scales them."""
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
from paths import *
import numpy as np
from PIL import Image
from scipy import ndimage as nd
T=64
def cut(k,cols,rows):
    a=np.asarray(Image.open(sheet(k)).convert('RGB')).astype(int)
    r,g,b=a[...,0],a[...,1],a[...,2]
    bg=(r-g>60)&(b-g>60)&(abs(r-b)<70)
    bg=nd.binary_dilation(bg,iterations=2)&((np.minimum(r,b)-g)>18)|bg
    al=~bg; H,W=al.shape; out=[]
    lab,n=nd.label(nd.binary_dilation(al,iterations=6))
    com=nd.center_of_mass(np.ones_like(lab),lab,range(1,n+1)) if n else []
    cell=[(int(y*rows/H),int(x*cols/W)) for y,x in com]
    rgba=np.dstack([a,al*255]).astype(np.uint8)
    for i in range(rows):
        for j in range(cols):
            m=np.isin(lab,[q+1 for q,c in enumerate(cell) if c==(i,j)])&al
            z=rgba.copy(); z[~m]=0
            im=Image.fromarray(z); out.append(im.crop(im.getbbox()))
    return out
def sc(im,f):
    # premultiplied area resize, hard alpha
    a=np.asarray(im).astype(np.float32); a[...,:3]*=a[...,3:]/255
    w,h=max(1,round(im.width*f)),max(1,round(im.height*f))
    ch=[np.asarray(Image.fromarray(a[...,c]).resize((w,h),Image.BOX)) for c in range(4)]
    A=np.maximum(ch[3],1); o=np.dstack([np.clip(c*255/A,0,255) for c in ch[:3]]+[(ch[3]>127)*255]).astype(np.uint8)
    o[o[...,3]==0]=0; return Image.fromarray(o)
def tiles(k,c,r): 
    out=[]
    for im in cut(k,c,r):
        w=im.width; t=sc(im,(T+0.0)/w) ; out.append(t)
    return out
