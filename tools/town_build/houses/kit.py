"""Empty room + furniture cut-outs from all room sheets (same geometry in every cell)."""
from PIL import Image, ImageFilter
import numpy as np
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
from paths import *
from scipy import ndimage as nd
WOOD='TA KU HZ GH GK LD KH LS HR NS WB'.split(); GREY=['SI','SF','AR']
def cells(c):
    im=np.asarray(Image.open(room(c)).convert('RGB')).astype(np.int16)
    return [im[(i//2)*1024:(i//2)*1024+1024,(i%2)*1024:(i%2)*1024+1024] for i in range(4)]

def mode(cells,k):
    X=np.stack(cells).astype(np.float32); n=len(X); best=np.full(X.shape[1:3],1e9,np.float32); out=np.zeros(X.shape[1:],np.float32)
    B=np.stack([nd.uniform_filter(x,(5,5,0)) for x in X])
    for i in range(n):
        d=np.abs(B-B[i]).sum(-1); d.partition(k,axis=0); s=d[:k+1].sum(0)
        m=s<best; best[m]=s[m]; out[m]=X[i][m]
    return out
if __name__=='__main__':
    import sys
    A={c:cells(c) for c in WOOD+GREY+['GB','SB']}
    P=lambda cs,k,st=(1,2,3): mode([A[c][s] for c in cs for s in st],k)
    from concurrent.futures import ThreadPoolExecutor as T
    with T(4) as t:
        j={'wall':t.submit(P,list(A),12),'wood':t.submit(P,WOOD,9),'grey':t.submit(P,GREY,3),'brown':t.submit(P,['GB'],1),'earth':t.submit(P,['SB'],1),'old':t.submit(P,WOOD,4,(0,)),'oldgrey':t.submit(P,GREY,1,(0,))}
        out={k:v.result() for k,v in j.items()}
    np.savez_compressed(WORK+'empty.npz',**{k:v.astype(np.uint8) for k,v in out.items()})
    o=np.concatenate([out[k] for k in out],1).astype(np.uint8); Image.fromarray(o).resize((o.shape[1]//2,512)).save(WORK+'empty.png')
