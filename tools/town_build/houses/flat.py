"""Houses as one cut-open building over several levels. r = down-right, l = down-left, z = height; all in tiles for plans, 64 units each."""
import sys
from house import *
import deco
SKY=(20,19,28); WOOD=np.array([150,92,50.]); DK=np.array([60,37,28.]); STONE=np.array([134,128,122.])
SP=ROOT+'assets/sprites/custom/ai_%s_m.png'
hs=lambda n:((np.sin(n*127.1)*43758.5)%1)
class House:
    def __init__(s,r0,r1,l0,l1,zt,plain=False):  # everything that gets drawn lies inside
        s.x0=int((r0-l1)*T)-40; s.x1=int((r1-l0)*T)+40; s.y0=int(-zt); s.y1=int((r1+l1)*T/2)+130
        s.x0-=s.x0%16; s.y0-=s.y0%16
        s.W=(s.x1-s.x0)//16*16; s.H=(s.y1-s.y0)//16*16; s.cv=np.zeros((s.H,s.W,3),np.float32); s.al=np.zeros((s.H,s.W),bool); s.lab=[]; s.hot=[]
    def view(s,r0,r1,l0,l1,z0,z1):  # pixels that a box can touch
        xa,xb=int(r0-l1)-2,int(r1-l0)+3; ya,yb=int((r0+l0)/2-z1)-2,int((r1+l1)/2-z0)+3
        xa,xb=max(xa,s.x0),min(xb,s.x0+s.W); ya,yb=max(ya,s.y0),min(yb,s.y0+s.H); Y,X=np.mgrid[ya:yb,xa:xb]
        return X,Y,(slice(ya-s.y0,yb-s.y0),slice(xa-s.x0,xb-s.x0))
    def put(s,sl,m,c): s.cv[sl][m]=(c[m] if getattr(c,'ndim',1)==3 else c); s.al[sl][m]=1
    def floor(s,r0,r1,l0,l1,z=0,kind='wood',tile=None,tint=None):
        r0,r1,l0,l1=[int(v*T) for v in(r0,r1,l0,l1)]; X,Y,sl=s.view(r0,r1,l0,l1,z,z); R=np.floor(X/2+Y+z).astype(int); L=np.floor(Y+z-X/2).astype(int)
        m=(R>=r0)&(R<r1)&(L>=l0)&(L<l1); q=quilt('cf%d'%tile if tile is not None else kind); c=q[R%1000,L%1000]
        if tint: c=c*np.array(tint)
        s.put(sl,m,c)
    def base(s,r0,r1,l0,l1,z=0,sides='rl',depth=44,wild=False):  # foundation under the front edges
        r0,r1,l0,l1=[int(v*T) for v in(r0,r1,l0,l1)]
        for side in sides:
            X,Y,sl=s.view(r0,r1,l0,l1,-depth,z)
            a=X+l1 if side=='l' else r1-X; lo,hi=(r0,r1) if side=='l' else (l0,l1); h=(a+(l1 if side=='l' else r1))/2-Y; m=(a>=lo)&(a<hi)&(h>=-depth)&(h<z)
            k=z-h; row=np.floor((k-12)/18); col=np.floor((a+row*31)/62); j=((k-12)%18<4)|((a+row*31)%62<4); g=(.86+.26*hs(col*7+row*3))*(1 if side=='l' else .82)
            c=np.where(j[...,None],STONE*.56,(np.array([112,90,68.]) if wild else STONE)*g[...,None]); lip=(np.array([96,128,58.]) if wild else WOOD)*(1 if side=='l' else .84); c=np.where((k<12)[...,None],lip,c); c[(k>=8)&(k<12)]*=.6
            s.put(sl,m,c)
    def wall(s,side,at,a0,a1,z=0,h=None,st={},door=False,cap=True,stage=2,late=False):
        """side R: plane l=at along r; side L: plane r=at along l. h below 390 = cut low, with a beam on top"""
        at,a0,a1=int(at*T),int(a0*T),int(a1*T); full=h is None; h=H0 if full else h; n=a1-a0
        box=(a0,a1,at,at) if side=='R' else (at,at,a0,a1); X,Y,sl=s.view(*box,z-10,z+h); a=(X+at if side=='R' else at-X-1)-a0; k=np.floor((a+a0+at)/2).astype(int)-z-Y
        t,ok=wall_strip(REFW,side,max(n,480)+4,door=door,late=late); m=(a>=0)&(a<min(n,t.shape[1]))&(k<h)&(k>-10); rows=np.clip(H0-k,0,t.shape[0]-1)
        if not full and h<200: rows=np.clip(H0-k-26*(k>20),0,t.shape[0]-1)
        mm=m.copy(); mm[m]=ok[rows[m],a[m]]; C=s.cv[sl]; C[mm]=t[rows[mm],a[mm]]; s.al[sl][mm]=1
        deco.paint(C,[(side,'x',mm,a,k)],st,stage)
        if not full and cap:
            d=20; b=(a0,a1,at-d,at) if side=='R' else (at-d,at,a0,a1); s.box(b[0]/T,b[1]/T,b[2]/T,b[3]/T,z+h-20,z+h,thin=True)
    def box(s,r0,r1,l0,l1,z0,z1,col=WOOD,grain=True,thin=False,line=True,planks=0):
        r0,r1,l0,l1=[v*T for v in(r0,r1,l0,l1)]; X,Y,sl=s.view(r0,r1,l0,l1,z0,z1); col=np.array(col,float); c=np.zeros(X.shape+(3,)); M=np.zeros(X.shape,bool)
        R=X/2+Y+z1; L=Y+z1-X/2; top=(R>=r0)&(R<r1)&(L>=l0)&(L<l1); c[top]=col*1.22
        if line: e=top&((R<r0+3)|(L<l0+3)|(R>=r1-4)|(L>=l1-4)); c[e]=col*1.42
        M|=top
        for a,lo,hi,o,k in((X+l1,r0,r1,l1,1.),(r1-X,l0,l1,r1,.78)):
            h=(a+o)/2-Y; m=(a>=lo)&(a<hi)&(h>=z0)&(h<z1)&~top; g=(.93+.12*hs(np.floor(h/5)*3.1+np.floor(a/40))) if grain else np.ones(X.shape); c[m]=(col*k*g[...,None])[m]
            if planks: c[m&((a-lo)%planks<4)]=DK
            if line: e=m&((a<lo+3)|(a>=hi-3)|(h<z0+3)); c[e]=DK; c[m&(h>=z1-4)]=col*k*.62
            M|=m
        s.put(sl,M,c)
    def portal(s,side,at,a0,a1,z=0,h=270,col=WOOD,w=.34,sign=None):  # door frame of beams: posts and lintel with braces
        d=w
        def b(x0,x1,y0,y1,*k): s.box(*((x0,x1,y0,y1) if side=='R' else (y0,y1,x0,x1)),*k,col=col)
        b(a0-d,a0,at-d,at,z,z+h)
        X,Y,sl=s.view(*((a0*T,a1*T,at*T,at*T) if side=='R' else (at*T,at*T,a0*T,a1*T)),z,z+h); a=(X+at*T if side=='R' else at*T-X)-a0*T; k=(a+(a0+at)*T)/2-z-Y; n=(a1-a0)*T
        e=np.minimum(a,n-a); u=e+(h-k); m=(a>=0)&(a<n)&(k<h)&(e+ (h-k) >34)&(np.abs(e+(h-k)*1.-66)<11)&(e>=0); s.put(sl,m,col*(.9 if side=='R' else .74)); q=m&((np.abs(u-66)>7)); s.put(sl,q,DK)
        b(a1,a1+d,at-d,at,z,z+h); b(a0-d-.12,a1+d+.12,at-d-.03,at+.03,z+h,z+h+30)
    def rail(s,side,at,a0,a1,z,h=84,step=2.,col=WOOD,f=None):
        """balustrade; f(a) = extra height along it (stairs)"""
        at_=at*T; A0,A1=a0*T,a1*T; zz=[f(A0),f(A1)] if f else [0,0]; X,Y,sl=s.view(*((A0,A1,at_,at_) if side=='R' else (at_,at_,A0,A1)),z+min(zz),z+max(zz)+h+20); a=(X+at_ if side=='R' else at_-X); k=(a+at_)/2-z-Y
        if f: k=k-f(a)
        b=a-A0; n=A1-A0; St=n/max(round(n/(step*T)),1); p=(b%St<14)|(b>=n-14); I=(b>=0)&(b<n); top=(k>=h-13)&(k<h); foot=(k>=8)&(k<18); bal=(b%26<11)&(k>=0)&(k<h); g=1. if side=='R' else .82
        m=I&(top|foot|bal|(p&(k>=0)&(k<h+12))); c=np.zeros(X.shape+(3,)); c[:]=col*g; c[bal&(b%26>=7)]=DK; c[top]=col*1.2*g; c[(k>=h-16)&(k<h-10)]=DK; c[foot&(k<11)]=DK; q=p&(k<h+12); c[q]=col*1.1*g; c[q&(((b%St)>=10)|(b>=n-4)|(k>=h+9))]=DK; s.put(sl,m,c)
    def stairs(s,r0,l0,l1,z0,z1,n=13,tread=.46,panel=(214,182,132)):
        """goes up towards -r from r0; the top step is flush with the upper floor"""
        rise=(z1-z0)/n
        for k in range(n-1,-1,-1):
            a,b=r0-(k+1)*tread,r0-k*tread; s.box(a,b,l0,l1,z0,z0+(k+1)*rise,col=WOOD*1.06,line=False)
            # riser darker, edge light
            X,Y,sl=s.view(b*T,b*T,l0*T,l1*T,z0,z0+(k+1)*rise); aa=b*T-X; h=(aa+b*T)/2-Y-z0-k*rise; m=(aa>=l0*T)&(aa<l1*T)&(h>=0)&(h<rise); s.put(sl,m,np.array([118,70,40.])); s.put(sl,m&(h>=rise-5),WOOD*1.35); s.put(sl,m&(h<4),DK)
            # carpet runner
            w=.28; q=(aa>=(l0+w)*T)&(aa<(l1-w)*T)&(h>=0)&(h<rise-4); s.put(sl,q,np.array([138,38,40.])); X,Y,sl=s.view(a*T,b*T,l0*T,l1*T,z0+(k+1)*rise,z0+(k+1)*rise); zz=z0+(k+1)*rise; R=X/2+Y+zz; L=Y+zz-X/2; q=(R>=a*T)&(R<b*T)&(L>=(l0+w)*T)&(L<(l1-w)*T); s.put(sl,q,np.array([172,50,48.])); s.put(sl,q&((L<(l0+w)*T+7)|(L>=(l1-w)*T-7)),np.array([214,166,74.]))
        # closed side: plaster between beams
        rb=r0-n*tread; f=lambda a:(r0*T-a)/(n*tread*T)*(z1-z0)
        X,Y,sl=s.view(rb*T,r0*T,l1*T,l1*T,z0,z1); a=X+l1*T; h=(a+l1*T)/2-Y-z0; I=(a>=rb*T)&(a<r0*T)&(h>=0); g=f(a); m=I&(h<g); c=np.zeros(X.shape+(3,)); c[:]=np.array(panel,float); c*=(.95+.07*hs(np.floor(a/9)+np.floor(h/9)*7))[...,None]
        beam=(h<20)|(g-h<34)|((a-rb*T)%150<20); c[beam]=WOOD; ln=(np.abs(h-20)<3)|(np.abs(g-h-34)<3)|(np.abs((a-rb*T)%150-20)<3); c[ln]=DK; s.put(sl,m,c)
        s.rail('R',l1,rb,r0,z0,h=92,step=.92,f=f)
    def cut(s,c,st,pts,dr=0,dl=0,z=0,key=0):  # part of a room picture, moved by dr, dl tiles from its place at the corner
        return dict(k='cut',c=c,st=st,p=pts,r=dr,l=dl,z=z,key=key)
    def things(s,L):
        """(name, r, l[, z]) pieces, figures 'fig:name:cell[:m]', cuts; painted from back to front"""
        todo=[]
        for t in L:
            if isinstance(t,dict): todo.append((t['r']*2*0+t['key'] if t['key'] else -1e6+t['r']+t['l'],t)); continue
            n,r,l=t[:3]; z=t[3] if len(t)>3 else 0
            if isinstance(n,str) and n[:4]=='fig:': todo.append((r+l,t)); continue
            c,o=piece(n); flat=o['kind']=='flat'; todo.append(((-1e5 if flat else 0)+r+l,t))
        for key,t in sorted(todo,key=lambda q:q[0]):
            if isinstance(t,dict): s.blit_cut(t); continue
            n,r,l=t[:3]; z=t[3] if len(t)>3 else 0
            if isinstance(n,str) and n[:4]=='fig:': s.figure(n,r,l,z); continue
            c,o=piece(n); c=c if isinstance(c,np.ndarray) else cell(*c); f=o['fp']; r_=r*T-(f[0]+f[1])/2; l_=l*T-(f[2]+f[3])/2
            if o['kind']!='flat': s.shadow(r*T,l*T,f[1]-f[0],f[3]-f[2],z,max(o['m'][2].shape[0]-((f[1]-f[0])+(f[3]-f[2]))/2,20))
            my,mx,q=o['m']; s.blit(c[my:my+q.shape[0],mx:mx+q.shape[1]],q,mx+int(r_-l_)-512,my+int((r_+l_)/2-z)-485)
    def blit(s,a,q,x,y):
        ys,xs=np.nonzero(q); Y=ys+y-s.y0; X=xs+x-s.x0; g=(Y>=0)&(Y<s.H)&(X>=0)&(X<s.W); s.cv[Y[g],X[g]]=a[ys[g],xs[g]]; s.al[Y[g],X[g]]=1
    def shadow(s,r,l,w,h,z,tall):
        w,h=max(w,14),max(h,14); far=min(6+tall*.1,22); X,Y,sl=s.view(r-w,r+w+far,l-h,l+h,z,z); R=X/2+Y+z; L=Y+z-X/2; b=np.zeros(X.shape,np.float32)
        for k in range(5): b=np.maximum(b,((np.abs(R-r-far*k/4)/(w/2+4))**3.+(np.abs(L-l)/(h/2+4))**3.<1)*.34)
        s.cv[sl]*=(1-nd.gaussian_filter(b,3)*s.al[sl])[...,None]
    def figure(s,n,r,l,z):
        p=n.split(':'); f=int(p[2]) if len(p)>2 and p[2] else 0; row=int(p[3]) if len(p)>3 and p[3] else 1; im=Image.open(SP%p[1]).convert('RGBA').crop((f*64,row*64,f*64+64,row*64+64)); a=np.asarray(im)
        if p[-1]=='m': a=a[:,::-1]
        a=np.kron(a,np.ones((4,4,1),np.uint8)); ys,xs=np.nonzero(a[...,3]>100); s.shadow(r*T,l*T,54,54,z,60); s.blit(a[...,:3],a[...,3]>100,int((r-l)*T-(xs.min()+xs.max())/2),int((r+l)*T/2-z-ys.max()+6))
    def blit_cut(s,t):
        a=cell(t['c'],t['st']); m=M2[f"{t['c']}{t['st']}"]&polym([(x*2+32,y*2+60) for x,y in t['p']]) ; m=nd.binary_opening(m,iterations=1); m=nd.binary_fill_holes(nd.binary_closing(np.pad(m,12),iterations=8))[12:-12,12:-12]&polym([(x*2+32,y*2+60) for x,y in t['p']])&~pinkish(a)
        r,l=t['r']*T,t['l']*T; s.blit(a,m,int(r-l)-512,int((r+l)/2-t['z'])-485)
    def image(s,k=F):
        im=np.dstack([s.cv.clip(0,255),(s.al|getattr(s,'done',False))*255.]).astype(np.uint8); i=Image.fromarray(im,'RGBA').resize((s.W//k,s.H//k),Image.LANCZOS); b=Image.new('RGB',i.size,SKY); b.paste(i,(0,0),i.getchannel('A').point(lambda v:255 if v>127 else 0)); return b
# cuts out of the room pictures, points as in the labelled overview (lab.py)
HEARTH=[(112,290),(118,60),(185,60),(185,105),(215,130),(238,150),(238,200),(264,206),(264,255),(190,295),(150,300)]
BAR=[(258,240),(300,205),(312,188),(375,205),(376,232),(460,275),(460,350),(395,362),(258,292)]
BOTTLES=[(255,120),(334,150),(334,218),(255,195)]
BOARD=[(124,160),(195,115),(222,128),(222,205),(130,252)]
COUNTER=[(255,262),(300,222),(345,240),(345,262),(460,300),(460,345),(400,360),(255,300)]
GOBLETS=[(242,130),(332,150),(332,238),(300,232),(262,246),(242,246)]
FIRE=[(36,110),(92,110),(122,290),(122,310),(70,330),(36,310)]
