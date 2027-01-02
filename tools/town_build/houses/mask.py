from kit import *
from concurrent.futures import ThreadPoolExecutor as T
ALL=WOOD+GREY+['GB','SB']
def main():
    A={c:cells(c) for c in ALL}
    F={c:[nd.uniform_filter(x.astype(np.float32),(3,3,0)) for x in A[c]] for c in ALL}
    yy,xx=np.mgrid[0:1024,0:1024]; dx=xx-512; dy=yy-485; R=(dx+2*dy)/2; L=(2*dy-dx)/2; fl=(R>0)&(L>0)
    same={**{c:WOOD for c in WOOD},**{c:GREY for c in GREY},'GB':['GB'],'SB':['SB']}
    def job(c,s):
        me=F[c][s]; D=[]; Dw=[]
        for o in ALL:
            for t in (1,2,3):
                if o==c and t==s: continue
                q=me-F[o][t]; m=q.mean(-1,keepdims=True); d=np.abs(q-m*.6).sum(-1)
                if o!=c: Dw.append(d)
                if o in same[c]: D.append(d)
        Dw=np.stack(Dw); Dw.partition(4,axis=0); w=Dw[4]
        D=np.stack(D); k=2 if len(D)>5 else 0; D.partition(k,axis=0); f=D[k]
        d=np.where(fl,f,w); m=d>34
        a=A[c][s]; pink=(np.minimum(a[...,0],a[...,2])-a[...,1]>90)&(a[...,1]<110)
        m&=~pink; m=nd.binary_closing(m,iterations=3); m=nd.binary_opening(m,iterations=2); m=nd.binary_fill_holes(m)
        lb,n=nd.label(m); sz=nd.sum(m,lb,range(1,n+1)); m=np.isin(lb,1+np.where(sz>500)[0])
        return c,s,m
    with T(3) as t: res=list(t.map(lambda a:job(*a),[(c,s) for c in ALL for s in (1,2,3)]))
    np.savez_compressed(WORK+'masks.npz',**{f'{c}{s}':m for c,s,m in res})
    for g in range(3):
        cs=ALL[g*6:g*6+6]
        rows=[]
        for s in (1,2,3):
            row=[]
            for c in cs:
                m=[r[2] for r in res if r[0]==c and r[1]==s][0]; im=A[c][s].astype(np.uint8).copy(); im[~m]=(im[~m]*.18+np.array([120,150,205])).astype(np.uint8); row.append(im[::2,::2])
            rows.append(np.concatenate(row,1))
        o=np.concatenate(rows,0); Image.fromarray(o).resize((o.shape[1]*2//3,o.shape[0]*2//3)).save(WORK+f'm{g}.png')
main()
