"""flat.py plus the drawn stairs, doors and passages, and a check of every place: overlaps, free ways, hidden things"""
import flat, more
from flat import *
more.cuts()
def keyed(f,box):
    im=Image.open(room(f)).convert('RGB').crop(box); a=np.asarray(im).astype(int); q=~((a[...,0]>125)&(a[...,2]>125)&(np.minimum(a[...,0],a[...,2])-a[...,1]>70)); q=nd.binary_opening(q,iterations=2)
    lb,n=nd.label(nd.binary_dilation(q,iterations=8)); sz=nd.sum(q,lb,range(1,n+1)); q&=np.isin(lb,1+np.where(sz>sz.max()*.01)[0])
    e=q&~nd.binary_erosion(q,iterations=5); sp=np.where(e,np.clip(np.minimum(a[...,0],a[...,2])-a[...,1],0,None),0); a=a.copy(); a[...,0]-=sp; a[...,2]-=sp
    return a.clip(0,255).astype(np.float32),q
SOL={'bar':[(-2.1,2.1,0,1.),(1.0,2.1,-1,0)],'guildbar':[(-2.1,2.1,0,1.),(-2.1,-1.1,-1,0)]}
KEEP=ROOT+'assets/town/keepers/%s.png'
def sheet(a,q):
    """a dust sheet over a piece: its outline, smooth and filled, with the light and the folds that its shape gives"""
    p=40; a=np.pad(np.asarray(a,np.float32),((p,p),(p,p),(0,0))); q=np.pad(q,p); m=nd.binary_fill_holes(nd.binary_closing(q,iterations=26)); m=nd.gaussian_filter(m.astype(np.float32),5)>.5; m|=nd.binary_erosion(q,iterations=3)
    w=nd.gaussian_filter(q.astype(np.float32),9)+1e-3; g=nd.gaussian_filter(a.mean(-1)*q,9)/w; g=(g-g[q].mean())/(g[q].std()+1); X=np.arange(a.shape[1]); Y=np.arange(a.shape[0])[:,None]
    bot=np.where(m.any(0),a.shape[0]-1-m[::-1].argmax(0),0); hang=np.clip(1-(bot-Y)/90.,0,1); fold=np.sin(X/7.+np.sin(X/23.)*2)*hang; d=nd.distance_transform_edt(m); L=.84+.07*g.clip(-1.6,1.3)+.07*fold-.10*hang; L=np.round(L/.06)*.06; L=np.where(d<5,.45,L)
    k=4; c=L[...,None]*np.array([226,216,196],np.float32); c=np.kron(c[2::k,2::k],np.ones((k,k,1),np.float32))[:a.shape[0],:a.shape[1]]; c=np.pad(c,((0,a.shape[0]-c.shape[0]),(0,a.shape[1]-c.shape[1]),(0,0)),mode='edge')
    return c[p:-p,p:-p],m[p:-p,p:-p]
# places to sit, in game pixels from the middle of the piece on the floor: x, y of the seat, seen from behind, mirrored, and the
# line [x, y, ...] from left to right, from the seat, below which the chair or table hides the person
_L=[-40,8,-2,8,1,2.5,4,-3.4,10,-7.7,24,-10.5]; _R=[-24,-10.5,-10,-7.7,-4,-3.4,-1,2.5,2,8,40,8]
_CH=[(-24,-22,0,1,_L),(23,-22,0,0,_R),(-20,-1,1,0,[-16,-15,3,-7,10,-3,40,-3]),(21,-1,1,1,[-40,-3,-10,-3,-3,-7,16,-15])]
_up=lambda x0,y0:[-30,y0+15,30,y0-15]
_BE=[(-19,-18,0,1,_up(0,1.5)),(-2,-27,0,1,_up(0,1.5)),(10,2,1,1,_up(0,3)),(27,-6,1,1,_up(0,3))]
SEATS=dict(cardtable=_CH,dinetable=_CH,maptable2=_BE,feasttable=_BE,nook=[(-6,0,0,0,[-40,2,-10,5,0,6,10,4,40,0])],sitbench=[(-9,-4,0,1,[]),(9,-13,0,1,[])])
class House2(House):
    def __init__(s,*a):
        super().__init__(*a); s.obs=[]; s.free=[]; s.goals=[]; s.ids=np.zeros((s.H,s.W),np.int32); s.names=['']; s.tot=[0]; s.now=0; s.front=None; s.dep=np.zeros((s.H,s.W),np.float32); s.layers={}; s.game=False; s.staff=[]; s.seats=[]
    # ---- bookkeeping
    def put(s,sl,m,c): super().put(sl,m,c); s.ids[sl][m]=s.now; s.dep[sl][m]=s.fd(np.arange(sl[1].start,sl[1].stop)+s.x0)[np.nonzero(m)[1]]
    cloth=False
    def blit(s,a,q,x,y):
        if s.cloth: a,q=sheet(a,q)
        super().blit(a,q,x,y); ys,xs=np.nonzero(q); Y=ys+y-s.y0; X=xs+x-s.x0; g=(Y>=0)&(Y<s.H)&(X>=0)&(X<s.W); s.ids[Y[g],X[g]]=s.now; s.dep[Y[g],X[g]]=s.fd(X[g]+s.x0)
        if s.now: s.tot[s.now]+=int(g.sum())
    def fd(s,X):
        """depth of a pixel column: r + l of the front line of the thing that is drawn, a large negative number for floors"""
        if s.front is None: return np.full(len(X),-99.)
        r0,r1,l0,l1=s.front; x=np.clip(X/T,r0-l1,r1-l0); return np.where(x<r1-l1,x+2*l1,2*r1-x)
    def layer(s,name):
        """everything drawn since the last layer"""
        s.layers[name]=(s.cv.copy(),s.al.copy(),s.dep.copy()); s.done=s.al|getattr(s,'done',False); s.al=np.zeros_like(s.al); s.dep[:]=-99
    def box(s,r0,r1,l0,l1,*k,**kw):
        old=s.front; s.front=(r0,r1,l0,l1) if old is None else old; super().box(r0,r1,l0,l1,*k,**kw); s.front=old
    def floor(s,*k,**kw): s.front=None; super().floor(*k,**kw)
    def base(s,*k,**kw): s.front=None; super().base(*k,**kw)
    def tag(s,n): s.names.append(n); s.tot.append(0); s.now=len(s.names)-1
    def room(s,r0,r1,l0,l1): s.free.append((r0,r1,l0,l1))
    def block(s,n,*rect): s.obs.append((n,rect))
    def wall(s,side,at,a0,a1,*k,solid=True,**kw):
        s.now=0; s.front=(a0,a1,at,at) if side=='R' else (at,at,a0,a1); super().wall(side,at,a0,a1,*k,**kw); s.front=None
        if solid: s.block('wand',*((a0,a1,at-.15,at+.05) if side=='R' else (at-.15,at+.05,a0,a1)))
    def kerb(s,side,at,a0,a1,h=26): 
        b=(a0,a1,at-.2,at) if side=='R' else (at-.2,at,a0,a1); s.now=0; s.box(*b,0,h); s.block('kante',*b)
    def figure(s,n,r,l,z):
        if n[:4]=='key:':
            im=Image.open(KEEP%n[4:]).convert('RGBA'); im=im.crop((0,0,im.width//3,im.height)); a=np.kron(np.asarray(im),np.ones((4,4,1),np.uint8)); ys,xs=np.nonzero(a[...,3]>100); s.shadow(r*T,l*T,54,54,z,60); s.blit(a[...,:3],a[...,3]>100,int((r-l)*T-(xs.min()+xs.max())/2),int((r+l)*T/2-z-ys.max()+6))
        else: super().figure(n,r,l,z)
    def things(s,L,z=0):
        todo=[]
        for t in L:
            if isinstance(t,dict): s.tag('bild:'+t['c']); s.front=t.get('front'); s.blit_cut(t); s.front=None; continue
            n,r,l=t[:3]; Z=t[3] if len(t)>3 else z
            if isinstance(n,str) and n[:4] in('fig:','key:'): todo.append((n,r,l,Z,(r-.3,r+.3,l-.3,l+.3),'fig')); continue
            c,o=piece(n); f=[v/T for v in o['fp']]; w,h=f[1]-f[0],f[3]-f[2]; todo.append((n,r,l,Z,(r-w/2,r+w/2,l-h/2,l+h/2),o['kind']))
        flat_=[t for t in todo if t[5]=='flat']; todo=[t for t in todo if t[5]!='flat']
        for t in flat_: s.draw(t)
        # back to front: one thing is behind another if it ends before the other starts
        left=sorted(todo,key=lambda t:t[1]+t[2])
        while left:
            for i,a in enumerate(left):
                A=a[4]; 
                if not any((B[1]<=A[0]+.05 or B[3]<=A[2]+.05) and not(A[1]<=B[0]+.05 or A[3]<=B[2]+.05) for B in (b[4] for j,b in enumerate(left) if j!=i)): break
            else: i=0
            s.draw(left.pop(i))
    def draw(s,t):
        n,r,l,z,b,k=t; nm=n if isinstance(n,str) else n[0]; s.tag(nm)
        s.front=None if k=='flat' else b
        if isinstance(n,str) and n.split(':')[-1] in SEATS:
            for dx,dy,back,flip,clip in SEATS[n.split(':')[-1]]: s.seats.append(dict(x=(r-l)*T+dx*4,y=(r+l)*T/2-z+dy*4,depth=b[1]+b[3]+.05,back=back,flip=flip,clip=clip,at=(r,l)))
        if k=='fig' and s.game: s.staff.append((n,r,l)); s.now=0; s.front=None; return
        if k=='fig': s.figure(n,r,l,z); s.front=None; s.goals.append((nm,b,True)); s.now=0; return
        c,o=piece(n); c=c if isinstance(c,np.ndarray) else cell(*c); f=o['fp']; r_=r*T-(f[0]+f[1])/2; l_=l*T-(f[2]+f[3])/2
        if k=='floor': s.shadow(r*T,l*T,f[1]-f[0],f[3]-f[2],z,max(o['m'][2].shape[0]-((f[1]-f[0])+(f[3]-f[2]))/2,20))
        my,mx,q=o['m']; a=c[my:my+q.shape[0],mx:mx+q.shape[1]]; x,y=mx+int(r_-l_)-512,my+int((r_+l_)/2-z)-485
        if 'glasswall' in nm:
            i=a.astype(int); g=q&(np.minimum(i[...,0],i[...,2])-i[...,1]>14); a=a.copy(); Y0,X0=y-s.y0,x-s.x0; un=s.cv[Y0:Y0+q.shape[0],X0:X0+q.shape[1]]; lum=i.mean(-1,keepdims=True); a[g]=(un*.8+np.array([176,214,226.])*.2*(lum/170))[g].clip(0,255)
        old=s.ids.copy() if 'glasswall' in nm else None; s.blit(a,q,x,y); s.now=0; s.front=None
        if old is not None: s.ids[Y0:Y0+q.shape[0],X0:X0+q.shape[1]][g]=old[Y0:Y0+q.shape[0],X0:X0+q.shape[1]][g]; s.tot[len(s.names)-1]-=int(g.sum())
        if k=='flat': return
        if k=='gate':
            lo=(b[1]-b[0])>(b[3]-b[2]); e=.45
            for q_ in ([(b[0],b[0]+e,b[2],b[3]),(b[1]-e,b[1],b[2],b[3])] if lo else [(b[0],b[1],b[2],b[2]+e),(b[0],b[1],b[3]-e,b[3])]): s.block('pfosten',*q_)
            return
        rs=[(r+a0,r+a1,l+b0,l+b1) for a0,a1,b0,b1 in SOL[nm]] if nm in SOL else [b]
        for q_ in rs: s.block(nm,*q_)
        s.goals.append((nm,b,False))
    # ---- drawn parts
    def entrance(s,i,a0,at,z=-44,k=.7):
        """entrance i of IN-EG, its right post ends at r=a0+width, in the wall l=at"""
        a,q=keyed('IN-EG',(i%4*672,i//4*756,i%4*672+672,i//4*756+756)); w=int(672*k); h=int(756*k); al=np.asarray(Image.fromarray(q.astype(np.float32)).resize((w,h),1)); c=np.stack([np.asarray(Image.fromarray(a[...,j]*q).resize((w,h),1)) for j in range(3)],-1)/np.maximum(al,.05)[...,None]; q=al>.5; c=c.clip(0,255).astype(np.uint8)
        ys,xs=np.nonzero(q); x1=xs.max(); y1=ys[xs>x1-20].max(); wid=(x1-[140,150,125,130][i%4]*k)/T  # right post at the wall, left post without the sign
        r1=a0+wid; s.tag('eingang'); s.front=(a0,r1,at,at); s.blit(c,q,int((r1-at)*T-x1),int((r1+at)*T/2-z-y1)); s.now=0; s.front=None; return wid
    def stairs2(s,i,r0,rt,l0,l1,z1):
        """staircase i of IN-TR, every column stretched to the height of the wall"""
        a,q=keyed('IN-TR',(i%2*1024,i//2*1024,i%2*1024+1024,i//2*1024+1024)); ys,xs=np.nonzero(q); yb=ys.max(); xc=int(xs[ys>=yb-4].mean()); xl=xs.min(); xr=xs.max()
        run,wid=(r0-rt)*T,(l1-l0)*T; kx=run/(xc-xl); kw=wid/(xr-xc); col=lambda x:np.nonzero(q[:,x])[0]
        # slope of the stringer: the dark/light edge is regular, so take it from the top tread's back corner
        slope=STAIR[i]; zs=slope*(xc-xl)
        X0=int((rt-l1)*T); X1=int((r0-l0)*T); Y0=int((rt+l0)*T/2-z1)-200; Y1=int((r0+l1)*T/2)+4; out=np.zeros((Y1-Y0,X1-X0,3),np.uint8); M=np.zeros((Y1-Y0,X1-X0),bool); D=np.zeros(M.shape,np.float32); ya=np.arange(Y0,Y1)
        for x in range(X0,X1):
            d=x-(r0*T-l1*T)
            if d<0: sx=xc+d/kx; by=(r0+l1)*T/2+d/2; sb=yb+(sx-xc)*.487; g=-d/run*z1; sg=(xc-sx)*slope
            else: sx=xc+d/kw; by=(r0+l1)*T/2-d/2; sb=yb-(sx-xc)*.487; g=sg=0.
            h=by-ya; f=(1+z1/run)/(1/1.+slope)*kx*1. ; sh=np.where(h<g,h/max(g,1)*sg,sg+(h-g)/f); sy=np.round(sb-sh).astype(int); sxi=int(np.clip(round(sx),0,1023)); ok=(sy>=0)&(sy<1024)&(h>-3); m=np.zeros(len(ya),bool); m[ok]=q[sy[ok],sxi]; out[m,x-X0]=a[sy[m],sxi]; M[:,x-X0]=m; lp=np.where(h<g,l1,l1-(h-g)/(1+z1/run)/T) if d<0 else l1-d/T-h/(1+z1/run)/T; D[:,x-X0]=x/T+2*lp
        s.tag('treppe'); s.blit(out,M,X0,Y0); s.now=0; ys,xs=np.nonzero(M); s.dep[ys+Y0-s.y0,xs+X0-s.x0]=D[ys,xs]
        s.block('treppengeländer',rt,r0,l1-.3,l1); s.block('treppengeländer',rt,r0-.3,l0-.05,l0+.15)
    RT=None
    def gallery(s,side,at,a0,a1,z,h=96):
        """balustrade and floor beam of IN-TR, unrolled and repeated post by post"""
        if House2.RT is None:
            a,q=keyed('IN-TR',(1024,1024,2048,2048)); ys,xs=np.nonzero(q); yb=ys.max(); xc=int(xs[ys>=yb-4].mean()); xr=xs.max(); n=xr-xc; H_=360; t=np.zeros((H_,n,3),np.float32); m=np.zeros((H_,n),bool)
            for x in range(n):
                by=int(yb-x*.492); y=by-np.arange(H_); ok=(y>=0)&(y<1024); t[ok,x]=a[y[ok],xc+x]; m[ok,x]=q[y[ok],xc+x]
            k=.671; t=np.asarray([np.asarray(Image.fromarray(t[...,j]*m).resize((int(n*k),int(H_*k)),1)) for j in range(3)]).transpose(1,2,0); al=np.asarray(Image.fromarray(m.astype(np.float32)).resize((int(n*k),int(H_*k)),1)); House2.RT=(t/np.maximum(al,.05)[...,None],al>.5)
        t,m=House2.RT; N=t.shape[1]; n=int((a1-a0)*T); beam=46; at_=int(at*T); A0=int(a0*T); X,Y,sl=s.view(*((A0,A0+n,at_,at_) if side=='R' else (at_,at_,A0,A0+n)),z-beam,z+150); a=(X+at_ if side=='R' else at_-X-1)-A0; hh=np.floor((a+A0+at_)/2-z-Y+beam).astype(int)
        last=N-20; u=np.where(a<last,a,20+(a-20)%(last-20)); u=np.where(a>=n-16,np.clip(a-(n-16),0,15),u); I=(a>=0)&(a<n)&(hh>=0)&(hh<t.shape[0]); M=np.zeros(X.shape,bool); M[I]=m[hh[I],u[I]]; c=np.zeros(X.shape+(3,)); c[I]=t[hh[I],u[I]]*(1.16 if side=='R' else 1); s.now=0; s.front=(a0,a1,at,at) if side=='R' else (at,at,a0,a1); s.put(sl,M,c.clip(0,255)); s.front=None
        s.block('galerie',*((a0,a1,at-.2,at) if side=='R' else (at-.2,at,a0,a1)))
    # ---- check
    def check(s,name,start,rad=.42,dbg=None):
        g=8; r0=min(f[0] for f in s.free)-1; l0=min(f[2] for f in s.free)-1; r1=max(f[1] for f in s.free)+1; l1=max(f[3] for f in s.free)+1; R=(np.arange(int((r1-r0)*g))+.5)/g+r0; L=(np.arange(int((l1-l0)*g))+.5)/g+l0
        ins=lambda b,p=0:np.ix_((R>b[0]-p)&(R<b[1]+p),(L>b[2]-p)&(L<b[3]+p)); F=np.zeros((len(R),len(L)),bool)
        for b in s.free: F[ins(b)]=1
        room=F.copy(); bad=[]
        for n,b in s.obs: F[ins(b)]=0
        for i,(n,b) in enumerate(s.obs):
            for n2,b2 in s.obs[:i]:
                u=min(b[1],b2[1])-max(b[0],b2[0]); v=min(b[3],b2[3])-max(b[2],b2[2]); wl={'wand','kante','pfosten','galerie','treppengeländer'}
                if u>.12 and v>.12 and not(n in wl and n2 in wl) and not(n==n2 and (n in SOL or n=='kräuterregal')) and not('glasswall' in n+n2): bad.append(f'überlappt: {n} {n2} {u:.1f}x{v:.1f}')
            if n not in('wand','kante','pfosten','galerie','treppengeländer') and room[ins(b)].mean()<.9: bad.append(f'außerhalb: {n} {room[ins(b)].mean():.2f}')
        dt=nd.distance_transform_edt(np.pad(F,1))[1:-1,1:-1]/g; lb,_=nd.label(dt>=rad); i,j=int((start[0]-r0)*g),int((start[1]-l0)*g); w=lb==lb[i,j] if lb[i,j] else np.zeros_like(F)
        if not w.any(): bad.append('Start blockiert')
        for n,b,fig in s.goals:
            p=.45 if fig else .95
            if not w[ins(b,p)].any(): bad.append(f'nicht erreichbar: {n} {[round(v,1) for v in b]}')
            if fig and F[ins((b[0]+.05,b[1]-.05,b[2]+.05,b[3]-.05))].mean()<.97: bad.append(f'Figur steht in etwas: {n} {[round(v,1) for v in b]}')
        vis=np.bincount(s.ids.ravel(),minlength=len(s.names))
        for k in range(1,len(s.names)):
            v=vis[k]/max(s.tot[k],1)
            if v<(.5 if s.names[k][:4] in('key:','fig:') else .6) and s.names[k]!='rug': bad.append(f'verdeckt: {s.names[k]} {v:.2f} sichtbar')
        print(name,'frei begehbar %.0f Felder,'%(w.sum()/g/g),'Hinweise:',len(bad)); [print('   ',b) for b in bad]
        s.walk=(R,L,w)
        if dbg:
            im=np.zeros(F.shape+(3,),np.uint8); im[room]=(120,80,60); im[F]=(200,190,170); im[w]=(120,200,120); I=Image.fromarray(im.transpose(1,0,2)).resize((F.shape[0]*5,F.shape[1]*5),0); d=ImageDraw.Draw(I)
            for n,b in s.obs: 
                if n not in('wand','kante','pfosten','galerie'): d.text(((b[0]-r0)*g*5,(b[2]-l0)*g*5),n,fill=(0,0,0))
            I.save(dbg)
        return bad
STAIR={0:.68,1:.68,2:.68}
