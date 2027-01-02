from kit import *
z=np.load(WORK+'empty.npz'); wall=z['wall'].astype(np.float32); wood=z['wood'].astype(np.float32); grey=z['grey'].astype(np.float32)
A={c:cells(c) for c in ['HR','KH','HZ','KU','GK','NS','AR','SF','SI']}
yy,xx=np.mgrid[0:1024,0:1024]; dx=xx-512; dy=yy-485; R=(dx+2*dy)/2; L=(2*dy-dx)/2; fl=(R>0)&(L>0)
p=mode([A['HR'][1],A['KH'][1],A['HZ'][1],A['KU'][1],A['GK'][1],A['NS'][1]],1)
g=mode([A[c][s] for c in('AR','SF','SI') for s in(1,2,3)],1)
out=wall.copy(); out[fl]=p[fl]
og=wall.copy(); og[fl]=g[fl]
np.savez_compressed(WORK+'ref.npz',wood=out.astype(np.uint8),grey=og.astype(np.uint8))
Image.fromarray(np.concatenate([out,og],1).astype(np.uint8)).save(WORK+'ref.png')
