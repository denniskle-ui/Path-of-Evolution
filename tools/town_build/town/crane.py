# Crane with a longer arm: the arm is lengthened by repeating a strip of itself, the hook gives way to the rope of the platform.
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
from paths import *
import numpy as np
from PIL import Image
def crane(src,ext):
    a=np.asarray(src).copy(); h,w=a.shape[:2]; k=652/440          # k: preview px (cell origin 400,0) to source px
    X=lambda v:int((v-400)*k); Y=lambda v:int(v*k)
    yy,xx=np.mgrid[0:h,0:w]
    head=(xx<X(474))&(yy<Y(168)); rope=(xx<X(440))&(yy>Y(150))&(yy<Y(312)); 
    strut=yy>198-(xx-X(474))*.45
    R=a[Y(170):Y(225),X(408):X(428)].copy()                         # a piece of rope to repeat
    H=a.copy(); H[~head]=0; H[(yy>Y(150))]=0
    B=a.copy(); B[head|rope]=0
    s0,s1=X(474),X(495); st=a[:,s0:s1].copy(); st[strut[:,s0:s1]|(yy[:,s0:s1]>Y(160))]=0; sl=.45; W=s1-s0
    dx=ext; dy=int(ext*sl); O=np.zeros((h+dy,w+dx,4),np.uint8)
    def put(img,x,y):
        img=img[:max(0,O.shape[0]-y)]; q=img.shape; m=img[...,3]>0; O[y:y+q[0],x:x+q[1]][m]=img[m]
    x=s0+dx; n=0
    while x>s0-W:
        n+=1; x-=W; put(st,max(x,0),int(n*W*sl)) if x>=0 else None
        if n*W>=ext: break
    put(B,dx,0); put(H,0,dy)
    return Image.fromarray(O),dx,(X(418),Y(150)+dy),Image.fromarray(R)
if __name__=='__main__':
    G=cached('homes',None)['AU']; im,dx,tip,R=crane(G[1],150); print(im.size,dx,tip,R.size)
    b=Image.new('RGBA',im.size,(80,100,90,255)); b.alpha_composite(im); b.save(WORK+'crane.png')
