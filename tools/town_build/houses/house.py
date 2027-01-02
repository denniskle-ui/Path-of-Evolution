"""Builds whole houses (main hall + wings, growing per stage) out of Den's room sheets."""
from kit import *
import mask2, deco, sys, json, os
from PIL import ImageDraw
T=64; F=4; ON=384
Z=np.load(WORK+'empty.npz'); M2=np.load(WORK+'masks2.npz'); REFW=np.load(WORK+'refwood.npy')
CELL={}
def cell(c,s):
    if c not in CELL: CELL[c]=[x.astype(np.uint8) for x in cells(c)]
    return CELL[c][s]
yy,xx=np.mgrid[0:1024,0:1024]; DX=xx-512; DY=yy-485; Rr=(DX+2*DY)/2; Ll=(2*DY-DX)/2
def pinkish(a): a=a.astype(int); return (np.minimum(a[...,0],a[...,2])-a[...,1]>70)&(a[...,1]<130)&(a[...,0]>120)
# ---------------------------------------------------------------- floors
def rl(img):  # floor picture in floor coordinates
    r,l=np.mgrid[0:440,0:440]; return img[485+(r+l)//2,512+r-l]
FLOORS={}
def floor_src(kind):
    if kind=='wood': 
        v=np.ones((440,440),bool); v[:225,:225]=0; v[:, :105][150:330]=0
        return [(rl(REFW),v)]
    cs={'grey':[('AR',1),('AR',2),('SI',1),('SF',1)],'brown':[('GB',2),('GB',3)],'earth':[('SB',1),('SB',2)],'old':[('GK',0),('HR',0),('NS',0)],'oldgrey':[('AR',0),('SF',0)],'oldearth':[('SB',0)],'oldbrown':[('GB',0)]}[kind]
    out=[]
    for c,s in cs[:1] if kind in('grey','earth','brown') else cs:
        im=cell(c,s); 
        if s: m=nd.binary_dilation(M2[f'{c}{s}'],iterations=14)
        else: m=nd.binary_dilation(old_mask(c),iterations=10)
        v=~rl(m[...,None])[...,0]; v[:14]=0; v[:,:14]=0
        out.append((rl(im),v))
    return out
def grass_src():
    im=Image.open(OUTD+'ground_blocks.jpg').convert('RGB'); out=[]
    for i,(cx,cy) in enumerate(((2,2),(3,2))):
        c=im.crop((cx*512,cy*512,cx*512+512,cy*512+512)); c=np.asarray(c.resize((410,410),Image.LANCZOS)); ys,xs=np.nonzero(~pinkish(c)); top=ys.min(); mid=(xs.min()+xs.max())//2; n=(xs.max()-xs.min())//2
        r,l=np.mgrid[0:n,0:n]; t=c[np.clip(top+(r+l)//2,0,409),np.clip(mid+r-l,0,409)]; v=np.ones((n,n),bool); v[:22]=0; v[:,:22]=0; v[-20:]=0; v[:,-20:]=0; out.append((t,v))
    return [out[0],out[0],out[1]]
def tile_floor(n,N=1000):
    """one of the 16 floor tiles of IN-CF, in floor coordinates and repeated"""
    im=np.asarray(Image.open(room('IN-CF')).convert('RGB')); c=im[n//4*512:n//4*512+512,n%4*512:n%4*512+512]; q=~pinkish(c); q=nd.binary_opening(q,iterations=2)
    ys,xs=np.nonzero(q); x0,x1=xs.min(),xs.max()+1; top=ys[xs==x0].min(); y0=ys.min(); S=(x1-x0)//2; cx=(x0+x1)//2; k=2*(top-y0+3)/S
    a,b=np.mgrid[0:S,0:S]; t=c[np.clip((y0+(a+b)*k/2).astype(int),0,511),np.clip(cx+a-b,0,511)].astype(np.float32); e=TRIM.get(n,7); t=t[e:S-e,e:S-e]
    p=np.concatenate([np.concatenate([t,t],1)]*2,0); m=len(t); reps=N//m+2
    return np.tile(t,(reps,reps,1))[:N,:N]
TRIM={}
def quilt(kind,N=1000,seed=3):
    if kind in FLOORS: return FLOORS[kind]
    if kind[:2]=='cf': FLOORS[kind]=tile_floor(int(kind[2:])); return FLOORS[kind]
    rng=np.random.RandomState(seed); src=grass_src() if kind=='grass' else floor_src(kind); B=112 if kind!='grass' else 84; O=28 if kind in('wood','grass') else 32; St=B-O
    if kind=='wood': B=140; O=28; St=112
    v0=[]
    for i,(im,v) in enumerate(src):
        I=np.pad(np.cumsum(np.cumsum(v,0),1),((1,0),(1,0)))
        q=I[B:-1,B:-1]-I[:-B-1,B:-1]-I[B:-1,:-B-1]+I[:-B-1,:-B-1]
        lim=B*B*(.995 if kind in('wood',) else .9)
        for t in range(6):
            c=np.argwhere(q>=lim)
            if len(c)>30: break
            lim*=.93
        c=c[c.max(1)+B<428] if kind!='grass' and (c.max(1)+B<428).sum()>20 else c
        v0+=[(i,a,b) for a,b in c]
    out=np.zeros((N+B,N+B,3),np.float32)
    for y in range(0,N,St):
        for x in range(0,N,St):
            best=None
            for _ in range(60):
                i,a,b=v0[rng.randint(len(v0))]
                if kind=='wood': # planks: keep the 28 px rhythm
                    a=a-(a-y)%28
                    if a<0: continue
                p=src[i][0][a:a+B,b:b+B].astype(np.float32); e=(0 if i<2 else 6) if kind=='grass' else 0
                if p.shape[:2]!=(B,B): continue
                if y: e+=np.abs(p[:O]-out[y:y+O,x:x+B]).mean()
                if x: e+=np.abs(p[:,:O]-out[y:y+B,x:x+O]).mean()
                if best is None or e<best[0]: best=(e,p)
            p=best[1]; m=np.ones((B,B),bool)
            def cut(e):
                C=e.copy()
                for k in range(1,len(C)):
                    q=np.pad(C[k-1],1,constant_values=1e9); C[k]+=np.minimum(np.minimum(q[:-2],q[1:-1]),q[2:])
                j=int(C[-1].argmin()); o=[j]
                for k in range(len(C)-2,-1,-1):
                    lo=max(0,j-1); j=lo+int(C[k][lo:j+2].argmin()); o.append(j)
                return o[::-1]
            if x:
                for k,j in enumerate(cut(((p[:,:O]-out[y:y+B,x:x+O])**2).sum(-1))): m[k,:j]=0
            if y:
                for k,j in enumerate(cut(((p[:O]-out[y:y+O,x:x+B])**2).sum(-1).T)): m[:j,k]=0
            out[y:y+B,x:x+B][m]=p[m]
    FLOORS[kind]=out[:N,:N]; return FLOORS[kind]
# ---------------------------------------------------------------- walls: texture [height, along], height 0 = 390 above the floor
H0,H1=390,10
def wall_tex(img,side):
    h,a=np.mgrid[-H0:H1,0:460]; x=512+a*(1 if side=='R' else -1)-(side=='L'); y=485+a//2+h
    t=img[np.clip(y,0,1023),np.clip(x,0,1023)].astype(np.float32); return t,~pinkish(t)
def wall_strip(img,side,n,door=True,late=False):
    t,ok=wall_tex(img,side); I=lambda *s: np.concatenate([np.arange(a,b) for a,b in s])
    if side=='R':
        first=I((0,418)); post=I((211,222)); W=I((222,418),(211,222)); Q=I((222,276),(110,222))
    else:
        first=I((0,418)) if door else I((0,262),(262,288),(105,235)); post=I((250,262)); W=Q=I((262,288),(88,262))
    idx=list(first); k=0
    if n>470:
        idx+=list(post)
        while len(idx)<n-34: idx+=list(I((262,418),(250,262)) if late and not k else W if k%2==0 else Q); k+=1
        idx=idx[:n-34] if False else idx
    end=list(range(418,458))
    idx=np.array(idx[:max(n-30,0)]+end) if n>470 else np.array(idx[:418]+end)
    return t[:,idx],ok[:,idx]
# ---------------------------------------------------------------- furniture
def old_mask(c):
    a=cell(c,0); ref=Z['old'] ; base=np.where(((Rr>0)&(Ll>0))[...,None],Z['oldgrey'] if c in GREY else (Z['old'] if c in WOOD else a),ref)
    q=nd.uniform_filter(a.astype(np.float32),(3,3,0))-nd.uniform_filter(base.astype(np.float32),(3,3,0)); m=q.mean(-1,keepdims=True)
    return mask2.post(np.abs(q-m*.5).sum(-1)>44,a,700)
ITEMS={}
LATE={('TA',3),('GH',3),('LS',3),('LD',3),('HR',3),('GB',2),('GB',3)}
from plans import CUT,WIPE
def polym(p):
    im=Image.new('L',(1024,1024)); ImageDraw.Draw(im).polygon([tuple(q) for q in p],fill=1); return np.asarray(im)>0
def items(c,s):
    """[(kind wall/flat/floor, side, mask bbox image, footprint r0,r1,l0,l1)]"""
    if (c,s) in ITEMS: return ITEMS[c,s]
    m=M2[f'{c}{s}'].copy() if s else old_mask(c)
    # lamp light on the plaster is not furniture, the game lights it itself
    a=cell(c,s).astype(int)
    for p in WIPE.get((c,s),[]): m&=~polym(p)
    cuts=[polym(p)&~pinkish(a) for p in CUT.get((c,s),[])]
    for p in cuts: m&=~nd.binary_dilation(p,iterations=5)
    lb,n=nd.label(m,np.ones((3,3))); out=[]
    for p in cuts: n+=1; lb[p]=n
    # join what overlaps or nearly touches on the floor (chairs at their table)
    for i,sl in enumerate(nd.find_objects(lb)):
        q=lb[sl]==i+1; y0,x0=sl[0].start,sl[1].start
        ys,xs=np.nonzero(q); ys=ys+y0; xs=xs+x0; r=xs-512; 
        low=(2*(ys-485)-np.abs(xs-512)); k=low.max()  # how far in front of the back walls
        area=len(ys)
        if area<260: continue
        if not s and a[ys,xs].max(-1).mean()<62: continue
        if k<34:
            if s and area<700 and (a[ys,xs].max(-1).mean()<130): continue
            out.append(dict(kind='wall',side='R' if xs.mean()>512 else 'L',m=(y0,x0,q),fp=None,at=abs(xs.mean()-512),x=(xs.min(),xs.max()),top=ys.min())); continue
        # footprint from the outline: lowest, leftmost and rightmost point near the floor
        R_=(r+2*(ys-485))/2; L_=(2*(ys-485)-r)/2
        S=R_+L_; j=S.argmax(); r1=R_[S>S.max()-14].mean(); l1=L_[S>S.max()-14].mean()
        dmin,dmax=r.min(),r.max(); r0=dmin+l1; l0=r1-dmax
        r0=max(min(r0,r1-20),0); l0=max(min(l0,l1-20),0)
        topy=ys.min(); flat=topy>485+(r0+l0)/2-14 and (l1-l0)*(r1-r0)>9000
        out.append(dict(kind='flat' if flat else 'floor',side='',m=(y0,x0,q),fp=(r0,r1,l0,l1),top=topy))
    # fill holes of floor pieces: what looks like the floor inside a table is table
    for o in out:
        y0,x0,q=o['m']
        if o['kind']!='wall':
            it=16 if c in WOOD else 7
            p=np.pad(q,it+2); p=nd.binary_closing(p,nd.generate_binary_structure(2,1),iterations=it); p=nd.binary_fill_holes(p)[it+2:-it-2,it+2:-it-2]
            sub=a[y0:y0+q.shape[0],x0:x0+q.shape[1]]; p&=~pinkish(sub); o['m']=(y0,x0,p|q)
    ITEMS[c,s]=out; return out
OUTD=SRC+'town_'; PCACHE={}
from plans import PIECES,OUTSIDE,NEW
def new_piece(name):
    """Piece of the sheets IN-*: footprint and front corner are read off the picture. "m:" = mirrored."""
    mir=name[:2]=='m:'; f,i,k,*fp=NEW[name[2:] if mir else name]; im=Image.open(room(f)).convert('RGB'); cw=im.width//4
    im=im.crop((i%4*cw,i//4*cw,i%4*cw+cw,i//4*cw+cw)); a=np.asarray(im).astype(int); q=~((a[...,0]>125)&(a[...,2]>125)&(np.minimum(a[...,0],a[...,2])-a[...,1]>70)&((a[...,1]<60)|(np.minimum(a[...,0],a[...,2])>200))); q=nd.binary_opening(q,iterations=2)
    if name.split(':')[-1] in('brasslamp','nook','longtable','armchair'): q&=~((np.minimum(a[...,0],a[...,2])-a[...,1]>60)&(a[...,0]>190))
    lb,n=nd.label(nd.binary_dilation(q,iterations=8)); sz=nd.sum(q,lb,range(1,n+1)); q&=np.isin(lb,1+np.where(sz>sz.max()*.01)[0]); 
    # what the background throws on the edge
    e=q&~nd.binary_erosion(q,iterations=5); sp=np.where(e,np.clip(np.minimum(a[...,0],a[...,2])-a[...,1],0,None),0); a=a.copy(); a[...,0]-=sp; a[...,2]-=sp
    ai=(a*q[...,None]).clip(0,255); w=int(cw*k); al=np.asarray(Image.fromarray(q.astype(np.float32)).resize((w,w),Image.LANCZOS)); c=np.stack([np.asarray(Image.fromarray(ai[...,j].astype(np.float32)).resize((w,w),Image.LANCZOS)) for j in range(3)],-1)/np.maximum(al,.05)[...,None]; q=al>.5; c=c.clip(0,255).astype(np.uint8)
    if mir: q=q[:,::-1]; c=c[:,::-1]
    ys,xs=np.nonzero(q); y1=ys.max(); xc=xs[ys>=y1-3].mean(); fr,fl=xc-xs.min(),xs.max()-xc
    kind='floor'; fp=list(fp)
    if fp and fp[-1] in('gate','flat'): kind=fp.pop()
    if fp:
        if mir: fp=fp[::-1]
        fr,fl=fp; xc=(xs.max()+xs.min())/2+(fr-fl)/2
    fr=max(fr,12); fl=max(fl,12); full=np.zeros((1100,1100,3),np.uint8); oy=485+int(fr+fl)//2-y1; ox=int(512+fr-fl-xc)
    o0=max(0,-oy); full=np.zeros((max(1100,oy+w+1),max(1100,ox+w+1),3),np.uint8); x_=max(0,-ox); full[oy+o0:oy+w,ox+x_:ox+w]=c[o0:,x_:]
    return full,dict(kind=kind,side='',m=(oy+o0,ox+x_,q[o0:,x_:]),fp=(0,fr,0,fl),top=0)
def piece(name):
    if name in PCACHE: return PCACHE[name]
    if isinstance(name,str) and name.split(':')[-1] in NEW: PCACHE[name]=new_piece(name); return PCACHE[name]
    if isinstance(name,tuple): PCACHE[name]=deco.make(name); return PCACHE[name]
    if name in PIECES:
        if PIECES[name][2]=='poly':
            c,st,_,pts=PIECES[name]; q=polym(pts); a=cell(c,st).astype(int)
            if name in('plant','plants'): q&=~((a[...,0]>165)&(a[...,1]>130)&(a[...,2]>90)&(a[...,0]-a[...,2]>18)) # no wall between the leaves
            PCACHE[name]=((c,st),measure(c,st,q)); return PCACHE[name]
        c,st,x0_,x1_,y0_,y1_=PIECES[name]; best=None
        for o in items(c,st):
            y,x,q=o['m']
            if o['kind']!='wall' and x>=x0_-25 and x+q.shape[1]<=x1_+25 and y>=y0_-25 and y+q.shape[0]<=y1_+25 and (best is None or q.sum()>best['m'][2].sum()): best=o
        if best is None: # cut out of a bigger group
            m=np.zeros((1024,1024),bool); m[y0_:y1_,x0_:x1_]=M2[f'{c}{st}'][y0_:y1_,x0_:x1_]; best=measure(c,st,m)
        PCACHE[name]=((c,st),best); return PCACHE[name]
    f,n,i,k,fr,fl=OUTSIDE[name]; im=Image.open(OUTD+f+'.jpg').convert('RGB'); cw=im.width//4; ch=cw
    im=im.crop((i%4*cw,i//4*ch,i%4*cw+cw,i//4*ch+ch)); im=np.asarray(im.resize((int(cw*k),int(ch*k)),Image.LANCZOS)); q=~nd.binary_dilation(pinkish(im),iterations=1)
    lb,nn=nd.label(q); 
    ys,xs=np.nonzero(q); y1=ys.max(); cx=(xs.min()+xs.max())//2
    full=np.zeros((1024,1024,3),np.uint8); oy=485+(fr+fl)//2-y1; ox=512-cx+(fr-fl)//2  # lowest point = front corner
    H_,W_=q.shape; a=max(0,-oy); full[oy+a:oy+H_,ox:ox+W_]=im[a:]
    o=dict(kind='floor',side='',m=(oy+a,ox,q[a:]),fp=(0,fr,0,fl),top=0); PCACHE[name]=(full,o); return PCACHE[name]
def measure(c,st,m):
    a=cell(c,st).astype(int); m=nd.binary_opening(m,iterations=1); lb,n=nd.label(m); sz=nd.sum(m,lb,range(1,n+1)); m=np.isin(lb,1+np.where(sz>max(300,sz.max()*.12))[0])
    ys,xs=np.nonzero(m); y0,x0=ys.min(),xs.min(); q=m[y0:ys.max()+1,x0:xs.max()+1]; it=14
    p=np.pad(q,it+2); p=nd.binary_closing(p,iterations=it); p=nd.binary_fill_holes(p)[it+2:-it-2,it+2:-it-2]; p&=~pinkish(a[y0:y0+q.shape[0],x0:x0+q.shape[1]])
    r=xs-512; R_=(r+2*(ys-485))/2; L_=(2*(ys-485)-r)/2; S=R_+L_; r1=R_[S>S.max()-14].mean(); l1=L_[S>S.max()-14].mean()
    return dict(kind='floor',side='',m=(y0,x0,p|q),fp=(max(r.min()+l1,0),r1,max(r1-r.max(),0),l1),top=y0)
# ---------------------------------------------------------------- one house
def shade(cv,inside,R,L,todo,x0,y0):
    """Every piece darkens the floor under it and throws a soft shadow to the lower right, longer for tall pieces."""
    sh=np.zeros(inside.shape,np.float32)
    for z,o,mv,i in todo:
        if o['kind'] in('wall','flat'): continue
        r0,r1,l0,l1=o['fp']; r0,r1=sorted((r0+z['r']+mv[0],r1+z['r']+mv[0])); l0,l1=sorted((l0+z['l']+mv[1],l1+z['l']+mv[1]))
        if not isinstance(i,(str,tuple)) and (r1-r0)*(l1-l0)>26000: continue  # groups of the room pictures bring their own floor
        tall=max(o['m'][2].shape[0]-((r1-r0)+(l1-l0))/2,20); w,h=max(r1-r0,14),max(l1-l0,14); far=min(6+tall*.10,18) if o['kind']=='floor' else 8
        cr,cl=(r0+r1)/2,(l0+l1)/2; box=(R>cr-w)&(R<cr+w+far)&(L>cl-h)&(L<cl+h); a,b=R[box],L[box]; best=np.zeros(a.shape,np.float32); n=4 if min(w,h)>90 else 2.6
        for k in range(9):
            t=k/8; d=(np.abs(a-cr-far*t)/(w/2+3))**n+(np.abs(b-cl)/(h/2+3))**n; best=np.maximum(best,(d<1)*.34)
        sh[box]=np.maximum(sh[box],best)
    sh=nd.gaussian_filter(sh,2)*inside
    for z,o,mv,i in todo:  # gaps in the pieces of the room pictures show wood of their own colour, not floor
        if isinstance(i,(str,tuple)) or o['kind']!='floor': continue
        my,mx,q=o['m']; p=np.pad(q,12); p=nd.binary_fill_holes(nd.binary_closing(p,iterations=10))[12:-12,12:-12]; r,l=z['r']+mv[0],z['l']+mv[1]
        ys,xs=np.nonzero(p); ys=ys+my+(r+l)//2-485-y0; xs=xs+mx+r-l-512-x0; g=(ys>=0)&(ys<sh.shape[0])&(xs>=0)&(xs<sh.shape[1]); sh[ys[g],xs[g]]=0
    cv*=(1-sh)[...,None]
def build(plan,s):
    """plan: dict(main=(cell, floor), right=(cell, floor)|None, left=…, move={...}, copy={...}); returns picture, depth, grid, fires"""
    st=plan.get('style',{}); E,EH=[v*T for v in plan['size'][s]]; Wd=plan.get('wing',[8,8,9,9])[s]*T; ex=dict(r=E,l=EH,w=0,h=0)
    zones=[dict(k='main',c=plan['main'][0],f=plan['main'][1],r=0,l=0,w=E,h=EH)]
    # every zone in front ends on the same line, so the house has one straight front edge on each side
    if plan.get('right'): zones.append(dict(k='right',c=plan['right'][0],f=plan['right'][1],r=E,l=-ON,w=Wd,h=EH+ON))
    if plan.get('out'): zones.append(dict(k='out',c=None,f=plan['out'][0],r=E,l=-320,w=plan['out'][1][s]*T,h=EH+320))
    if plan.get('left'): zones.append(dict(k='left',c=plan['left'][0],f=plan['left'][1],r=-ON,l=EH,w=E+ON,h=Wd))
    if plan.get('left') and plan.get('right'): zones.append(dict(k='yard',c=None,f=plan['yard'],r=E,l=EH,w=Wd,h=Wd))
    x0=min(z['r']-(z['l']+z['h']) for z in zones)-24; x1=max(z['r']+z['w']-z['l'] for z in zones)+24
    y0=min((z['r']+z['l'])//2 for z in zones)-H0-6; y1=max((z['r']+z['w']+z['l']+z['h'])//2 for z in zones)+48
    x0-=x0%(2*F*4); y0-=y0%(F*4); W=int(-(-(x1-x0)//16)*16); H=int(-(-(y1-y0)//16)*16)
    cv=np.zeros((H,W,3),np.float32); al=np.zeros((H,W),bool); dep=np.zeros((H,W),np.float32)
    Y,X=np.mgrid[0:H,0:W]; X=X+x0; Y=Y+y0; R=np.floor(X/2+Y).astype(int); L=np.floor(Y-X/2).astype(int)
    fk=lambda f:(('old' if f=='wood' else 'old'+f) if s==0 and f not in('grass','earth') else f)
    inside=np.zeros((H,W),bool)
    for z in zones: inside|=(R>=z['r'])&(R<z['r']+z['w'])&(L>=z['l'])&(L<z['l']+z['h'])
    hs=lambda n:((np.sin(n*127.1)*43758.5)%1)
    for z in zones:
        for side in 'LR':
            if side=='L': a=X+z['l']+z['h']; base=np.floor(a/2)+(z['l']+z['h'])/2; rr=(a>=z['r'])&(a<z['r']+z['w'])
            else: a=z['r']+z['w']-X-1; base=np.floor(a/2)+(z['r']+z['w'])/2; rr=(a>=z['l'])&(a<z['l']+z['h'])
            h=np.floor(Y-base).astype(int); m=rr&(h>=0)&(h<44)&~inside
            if side=='L': nxt=[(o['r'],o['r']+o['w']) for o in zones if o is not z and o['l']==z['l']+z['h']]
            else: nxt=[(o['l'],o['l']+o['h']) for o in zones if o is not z and o['r']==z['r']+z['w']]
            for p,q in nxt: m&=~((a>=p)&(a<q))
            wild=z['f'] in('grass','earth'); row=(h-12)//16; col=np.floor((a+row*30)/60); joint=((h-12)%16<4)|((a+row*30)%60<4)
            k=(.86+.28*hs(col*7+row*3+1))*(1 if side=='L' else .82)
            stone=np.array([104,82,62] if wild else [132,126,120],np.float32)[None,None]*k[...,None]; stone[joint]=(58,46,40) if wild else (78,72,70)
            lip=np.array([96,128,58] if z['f']=='grass' else [128,96,66] if wild else st.get('sill',(150,94,52)),np.float32)*(1 if side=='L' else .85)
            t=np.where((h<12)[...,None],lip,stone); t[(h>=8)&(h<12)]*=.62; t[h<4]*=1.12; t[h>=40]*=.5
            z.setdefault('edge',[]).append((m,t))
    for z in zones:
        cf=plan.get('tiles',{}).get(z['k']) if s else None
        q=quilt('cf%d'%cf if cf is not None else fk(z['f'])); m=(R>=z['r'])&(R<z['r']+z['w'])&(L>=z['l'])&(L<z['l']+z['h'])
        a,b=(R[m]-z['r'])%1000,(L[m]-z['l'])%1000
        if z['f']=='wood' and s and cf is None:
            if st.get('parquet'):
                P=st['parquet']; odd=((a//P+b//P)%2).astype(bool); a,b=np.where(odd,b,a),np.where(odd,a,b)
            px=q[a,b]*np.array(st.get('floor',(1,1,1)))
            if st.get('parquet'): px[(a%P<4)|(b%P<4)]*=.72
        else: px=q[a,b]
        cv[m]=px; al|=m
    # thresholds where two floors meet
    for z in zones:
        for o in zones:
            for side in 'rl':
                n='w' if side=='r' else 'h'; t='l' if side=='r' else 'r'; tn='h' if side=='r' else 'w'
                if o is z or o[side]!=z[side]+z[n]: continue
                lo,hi=max(o[t],z[t]),min(o[t]+o[tn],z[t]+z[tn]); A,B=(R,L) if side=='r' else (L,R)
                d=A-o[side]+8; m=(B>=lo)&(B<hi)&(d>=0)&(d<16); cv[m]=np.array(st.get('sill',(150,94,52)),np.float32); cv[m&((d<4)|(d>=12))]*=.55; al|=m
    for z in zones:
        for m,t in z['edge']: cv[m]=t[m]; al|=m
    # back walls
    wallm=[]
    for z in sorted([z for z in zones if z['c']],key=lambda z:z['k']!='main'):
        src=(Z['old'] if s==0 else REFW)
        for side in 'RL':
            n=(z['w'] if side=='R' else z['h']) if z['k']=='main' else (ON if (z['k']=='right')==(side=='L') else z['w'] if side=='R' else z['h'])
            if z.get('open')==side: continue
            if n<100: continue
            t,ok=wall_strip(src,side,n+4,door=z['k']=='main' and plan['main'][0]!='SB' and (z['c'],s) not in LATE,late=(z['c'],s) in LATE and z['k']=='main')
            a=(X-(z['r']-z['l'])) if side=='R' else (z['r']-z['l']-X-1)
            base=(z['r']+z['l'])/2+np.floor(a/2.); h=np.floor(Y-base).astype(int)+H0
            m=(a>=0)&(a<t.shape[1])&(h>=0)&(h<H0+H1); mm=m.copy(); mm[m]=ok[h[m],a[m]]; cv[mm]=t[h[mm],a[mm]]; al|=mm; wallm=[(q_[0],q_[1],q_[2]&~mm,*q_[3:]) for q_ in wallm]; wallm.append((side,z['k'],mm,a,H0-h))
    # furniture
    todo=[]
    for z in zones:
        if not z['c']: continue
        gr,gl=[max(min((e-60)/390-1,.55),0) for e in(z['w'],min(z['h'],z['w']+160))]
        for i,o in enumerate(items(z['c'],s)):
            key=(z['c'],s,i); mv=plan.get('move',{}).get(key)
            if mv=='x': continue
            if o['kind']=='wall': sh=mv or (0,0)
            else:
                r0,r1,l0,l1=o['fp']; dr=0 if r0<46 else ((r0+r1)/2-40)*gr; dl=0 if l0<46 else ((l0+l1)/2-40)*gl
                sh=mv or (int(dr*.8),int(dl*.8))
            for s2 in [sh]+plan.get('copy',{}).get(key,[]): todo.append((z,o,s2,i))
    solid=[]; fires=[]; boxes=[]
    for name,r,l in plan['add'](s,E,EH,Wd):
        c,o=piece(name); f=o['fp']; todo.append((dict(r=0,l=0,c=c),o,(int(r-(f[0]+f[1])/2),int(l-(f[2]+f[3])/2)),name))
    def order(t):
        z,o,sh,i=t
        if o['kind']=='wall': return (0,0)
        r0,r1,l0,l1=o['fp']; return (1 if o['kind']=='flat' else 2, r0+r1+l0+l1+2*(sh[0]+sh[1]+z['r']+z['l']))
    lab=[]; tid=list(todo)
    todo=sorted(todo,key=order); painted=False; shaded=bool(os.environ.get('NOSHADE'))
    for z,o,sh,i in todo:
        if not painted and o['kind']!='wall': raw=cv.copy(); deco.paint(cv,wallm,st,s); painted=True
        if not shaded and o['kind']!='wall' and o['kind']!='flat': shade(cv,inside,R,L,todo,x0,y0); shaded=True
        r,l=z['r']+sh[0],z['l']+sh[1]; ox=r-l-512-x0; oy=(r+l)//2-485-y0; my,mx,q=o['m']; ys,xs=np.nonzero(q)
        c=z['c'] if isinstance(z['c'],np.ndarray) else cell(*z['c']) if isinstance(z['c'],tuple) else cell(z['c'],s); yy_,xx_=ys+my+oy,xs+mx+ox; g=(yy_>=0)&(yy_<H)&(xx_>=0)&(xx_<W); yy_,xx_=yy_[g],xx_[g]; px=c[ys[g]+my,xs[g]+mx]
        if painted and s and not isinstance(i,(str,tuple)): # wall seen through or around a piece takes the colour of the house, lamp light stays
            w0=raw[yy_,xx_]; p=px.astype(np.float32); pl=(p[:,0]>150)&(p[:,1]>118)&(p[:,2]>60)&(p[:,0]-p[:,2]>18)&(np.abs(p-w0).sum(1)<190)&(w0[:,0]>150)&(w0[:,1]>118)&(np.minimum(R[yy_,xx_]-z['r'],L[yy_,xx_]-z['l'])<-2)
            px=np.where(pl[:,None],np.clip(cv[yy_,xx_]*(p+1)/(w0+1),0,255),p)
        cv[yy_,xx_]=px; al[yy_,xx_]=True
        if o['kind'] in('floor','gate'):
            r0,r1,l0,l1=o['fp']; fp=(r0+r,r1+r,l0+l,l1+l)
            if o['kind']=='floor': solid.append(fp); boxes.append((str(i),fp))
            dep[yy_,xx_]=(sum(fp)/2+2*ON)/T
        lab.append((z['c'],i,xx_.mean(),yy_.mean(),o['kind']))
        b=px.astype(int); hot=(b[:,0]>240)&(b[:,1]>190)&(b[:,2]<190)&(b[:,0]-b[:,2]>70)
        if s and hot.sum()>40:
            t=np.zeros((q.shape[0]+2,q.shape[1]+2),bool); t[ys[g][hot]+1,xs[g][hot]+1]=1; t=nd.binary_dilation(t,iterations=7); lb,n=nd.label(t)
            for k,cc in enumerate(nd.center_of_mass(t,lb,range(1,n+1))):
                ar=(lb==k+1).sum()
                if ar>500: fires.append([(cc[1]+mx+ox)/F,(cc[0]+my+oy)/F,min(12+ar**.5*.32,46),.85 if ar>3500 else .55])
    N=(max(max(z['r']+z['w'],z['l']+z['h']) for z in zones)+ON)//32
    rows=np.zeros((N,N),bool)
    for z in zones:
        for y in range(N):
            for x in range(N):
                a,b=(x+.5)*32-ON,(y+.5)*32-ON
                # no margin where another room goes on behind the edge
                jr=any(o['r']+o['w']==z['r'] and o['l']<b<o['l']+o['h'] for o in zones); jl=any(o['l']+o['h']==z['l'] and o['r']<a<o['r']+o['w'] for o in zones)
                rows[y,x]|=z['r']+(0 if jr else 16)<a<z['r']+z['w'] and z['l']+(0 if jl else 16)<b<z['l']+z['h']
    r_=(np.arange(N)+.5)*32-ON
    outer=~nd.binary_erosion(np.pad(rows,1),np.ones((3,3)))[1:-1,1:-1]
    for a,b,c,d in solid: rows[np.ix_((r_>c-10)&(r_<d+10),(r_>a-10)&(r_<b+10))]=0
    front=np.zeros_like(rows)
    lb,n=nd.label(rows); 
    if n: rows=lb==1+np.argmax(nd.sum(rows,lb,range(1,n+1)))
    return dict(boxes=boxes,cv=cv,al=al,dep=dep,rows=rows,fires=fires,origin=(-x0,-y0),zones=zones,lab=lab,E=E,EH=EH)
def small(h):
    cv,al=h['cv'],h['al']; H,W=al.shape
    im=np.dstack([cv*al[...,None],al*255.]).astype(np.float32)
    s=np.stack([np.asarray(Image.fromarray(im[...,c]).resize((W//F,H//F),Image.LANCZOS)) for c in range(4)],-1)
    a=s[...,3]>127; o=np.dstack([np.where(s[...,3:]>1,s[...,:3]*255/np.maximum(s[...,3:],1),0),a*255]).clip(0,255).astype(np.uint8); o[~a]=0
    d=h['dep'][F//2::F,F//2::F]*a
    return Image.fromarray(o,'RGBA'),Image.fromarray(np.dstack([np.floor(d),(d%1)*250,d*0]).astype(np.uint8))
from plans import PLANS
if __name__=='__main__':
    for n in sys.argv[1].split(','):
        for s in map(int,sys.argv[2]):
            h=build(PLANS[n],s); im,d=small(h); bg=Image.new('RGBA',im.size,(20,19,28,255)); bg.alpha_composite(im); bg=bg.resize((im.width*2,im.height*2),0)
            dr=ImageDraw.Draw(bg)
            if len(sys.argv)>3:
                for c,i,x,y,k in h['lab']: dr.text((x/2-6,y/2-5),str(i),fill=(255,0,255) if k=='floor' else (0,255,255) if k=='flat' else (0,255,0),stroke_width=2,stroke_fill=(0,0,0))
            bg.convert('RGB').save(WORK+f'out_{n}_{s}.png'); print(n,s,im.size,len(h['lab']),h['rows'].sum(),len(h['fires']))
            B=h['boxes']
            for i in range(len(B)):
                for j in range(i):
                    a,b=B[i][1],B[j][1]; u=min(a[1],b[1])-max(a[0],b[0]); v=min(a[3],b[3])-max(a[2],b[2])
                    if u>24 and v>24 and not(B[i][0].isdigit() and B[j][0].isdigit()): print('  overlap',B[j][0],B[i][0],int(u),int(v),[int(q) for q in a])
