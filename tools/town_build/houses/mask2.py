from kit import *
import sys
from concurrent.futures import ThreadPoolExecutor as T
z=np.load(WORK+'ref.npz'); wood=z['wood'].astype(np.float32); 
A={c:cells(c) for c in WOOD+GREY+['GB','SB']}
yy,xx=np.mgrid[0:1024,0:1024]; dx=xx-512; dy=yy-485; R=(dx+2*dy)/2; L=(2*dy-dx)/2; fl=(R>0)&(L>0)
def patch(dst,src,x0,x1,y0,y1): dst[y0:y1,x0:x1]=src[y0:y1,x0:x1]
patch(wood,A['NS'][1].astype(np.float32),262,372,385,500); patch(wood,A['NS'][1].astype(np.float32),372,392,385,410)
patch(wood,A['GH'][1].astype(np.float32),560,700,340,470)
patch(wood,A['GH'][1].astype(np.float32),470,556,478,560)
if __name__=='__main__': np.save(WORK+'refwood.npy',wood.astype(np.uint8))
wood_f=nd.uniform_filter(wood,(3,3,0))
old=np.load(WORK+'masks.npz')
def post(m,a,mn=350):
    pink=(np.minimum(a[...,0],a[...,2])-a[...,1]>90)&(a[...,1]<110); m=m&~pink
    m=nd.binary_closing(np.pad(m,8),iterations=4)[8:-8,8:-8]; m=nd.binary_opening(m,iterations=2)
    lb,n=nd.label(~m); sz=nd.sum(~m,lb,range(1,n+1)); m|=np.isin(lb,1+np.where(sz<900)[0])
    lb,n=nd.label(m); sz=nd.sum(m,lb,range(1,n+1)); return np.isin(lb,1+np.where(sz>mn)[0])
def job(c,s):
    a=A[c][s]; me=nd.uniform_filter(a.astype(np.float32),(3,3,0)); q=me-wood_f; m=q.mean(-1,keepdims=True)
    d=np.abs(q-m*.5).sum(-1); k=d>np.where(fl,40,36)
    if c not in WOOD: k=np.where(fl,old[f'{c}{s}'],k)
    return c,s,post(k,a)
if __name__=='__main__':
    ALL=WOOD+GREY+['GB','SB']
    with T(4) as t: res=list(t.map(lambda a:job(*a),[(c,s) for c in ALL for s in (1,2,3)]))
    np.savez_compressed(WORK+'masks2.npz',**{f'{c}{s}':m for c,s,m in res}); M={(c,s):m for c,s,m in res}
    for g in range(3):
        rows=[]
        for s in (1,2,3):
            row=[]
            for c in ALL[g*6:g*6+6]:
                m=M[c,s]; im=A[c][s].astype(np.uint8).copy(); im[~m]=(im[~m]*.18+np.array([120,150,205])).astype(np.uint8); row.append(im[90:980:2,30:994:2])
            rows.append(np.concatenate(row,1))
        o=np.concatenate(rows,0); Image.fromarray(o).resize((o.shape[1]*2//3,o.shape[0]*2//3)).save(WORK+f'n{g}.png')
