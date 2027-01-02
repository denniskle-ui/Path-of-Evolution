"""Hand-made wood dividers, rugs, banners and wall colours for the houses (drawn at 4x, shrunk later)."""
import numpy as np
yy,xx=np.mgrid[0:1024,0:1024]; DX=xx-512; DY=yy-485
WOODC=np.array([158,98,54.]); DARK=np.array([58,36,28.])
hs=lambda n:((np.sin(n*127.1)*43758.5)%1)
def shade(c,k): return np.clip(np.array(c,float)*k,0,255)
def tex(style,a,h,H,n,col):
    """colour and mask of a divider's front face; a along it, h height"""
    c=np.zeros(a.shape+(3,)); c[:]=0 if isinstance(col,str) else col; m=(a>=0)&(a<n)&(h>=0)&(h<H)
    grain=.94+.1*hs(np.floor(h/4)*3.1+np.floor(a/36))
    def line(q): c[q&m]=DARK
    def wood(q,k=1.): c[q&m]=(WOODC*k*np.ones(a.shape+(1,))*grain[...,None])[q&m]
    post=(a<16); top=(h>=H-14); foot=(h<14)
    if style=='panel':     # closed boards with a rail
        b=np.floor(a/24); c[:]=(np.array(col)*np.ones(a.shape+(1,)))*(.9+.16*hs(b+3))[...,None]*grain[...,None]; line((a%24)<4)
        wood(top|foot,1.08); wood(post,1.12); line((h>=H-18)&(h<H-14)); line((h>=14)&(h<18)); line((a>=16)&(a<20)&(h<H-14))
    elif style=='timber':  # half timbered: plaster with a brace
        c[:]=(np.array(col)*np.ones(a.shape+(1,)))*(.97+.05*hs(np.floor(a/8)+np.floor(h/8)*9))[...,None]
        d=np.abs((a-16)/(n-16)-(h-14)/(H-28))*(H-28)
        wood(d<9,.95); line((d>=9)&(d<13)); wood(top|foot,1.05); wood(post,1.12); line((h>=H-18)&(h<H-14)); line((h>=14)&(h<18)); line((a>=16)&(a<20)&(h<H-14))
    elif style=='rail':    # open railing
        r2=(h>=H*.45)&(h<H*.45+14); m&=post|top|r2|foot&False; wood(m,1.05); line((h%200>=0)&((h>=H-14)&(h<H-10)|(h>=H*.45)&(h<H*.45+4))&~post); line(post&(a>=12)); line(post&(a<4))
    elif style=='baluster':
        ba=(a%22<12); m&=post|top|foot|ba; wood(m,1.05); line(ba&(a%22>=8)&~post&~top&~foot); line((h>=H-14)&(h<H-10)); line((h>=10)&(h<14)); line(post&(a>=12))
    elif style=='lattice': # lattice with leaves and blossoms
        u=(a+h)%36; v=(a-h)%36; fr=post|top|foot; q=(u<8)|(v<8); leaf=hs(np.floor(a/12)*1.7+np.floor(h/12)*5.3); L=leaf>.62-.2*(h/H)
        m&=fr|q|L; wood(m,1.0); line((q&~fr)&((u>=5)&(u<8)|(v>=5)&(v<8))); line((h>=H-14)&(h<H-10)); line(post&(a>=12))
        g=.75+.5*hs(np.floor(a/4)+np.floor(h/4)*3.3); gc=np.array([84,140,62.])*g[...,None]; c[L&m]=gc[L&m]
        f=(hs(np.floor(a/12)*3.9+np.floor(h/12)*2.1)>.8)&L; fc=np.array(col); inn=((a%12>=2)&(a%12<10)&(h%12>=2)&(h%12<10)); c[f&inn&m]=fc
    elif style=='curtain': # cloth on a rail
        w=np.sin(a/7.); c[:]=np.array(col)*(.86+.15*w)[...,None]; hem=(h>=8)&(h<14); c[hem]*=.8; m&=(h>=8+4*(w>0))|post; line((w<-.93)); wood(top,1.1); line((h>=H-18)&(h<H-14)); wood(post,1.1); line(post&(a>=12))
    elif style=='screen':  # folding screen with paper fields
        f=((a-8)%44>8)&(h>24)&(h<H-20)&(np.abs((h-24)%46-4)>5); wood(np.ones_like(m),1.0); c[f]=np.array(col)*(.96+.05*hs(np.floor(a/8)+np.floor(h/8)*7))[...,None][f]
        e=((a-8)%44<4); line(e&(h<H-8)); line(h>=H-4)
    elif style=='shelf':   # low open shelf with coloured goods
        fr=(a%64<8)|(h%46<8)|top; b=np.floor((a%64)/10)+np.floor(a/64)*9+np.floor(h/46)*31; hi=20+12*hs(b*2.3); g=(h%46>=8)&(h%46<8+hi)&~fr
        c[:]=DARK*.9; P=np.array(PAL.get(str(col),PAL['books'])); c[g&m]=(P[(hs(b)*len(P)).astype(int)]*(.85+.2*((a%10)<4))[...,None])[g&m]; wood(fr,1.02); line((h%46>=8)&(h%46<11)&False)
    c[(a>=n-4)&m]=c[(a>=n-4)&m]*.7
    return c,m
PAL={'books':[(150,52,44),(46,86,120),(70,112,62),(176,132,58),(110,62,110)],'jars':[(206,220,214),(120,176,190),(196,96,72),(222,186,96),(116,150,84)],'cloth':[(186,70,92),(90,96,170),(222,180,90),(100,150,120),(226,214,196)],'wares':[(170,90,60),(210,190,150),(90,120,140),(140,110,70),(196,150,70)]}
def divider(style,side,n,H,col):
    th=40 if style=='shelf' else 14; X=DX if side=='r' else -DX-1; k=1. if side=='r' else .84
    img=np.zeros((1024,1024,3)); mask=np.zeros((1024,1024),bool); base=np.array(col if not isinstance(col,str) else (0,0,0),float) if not isinstance(col,str) else col
    a=X+th; h=np.floor((a+th)/2).astype(int)-DY; c,m=tex(style,a.astype(float),h.astype(float),H,n,base)
    t2=DY+H; r=(X+2*t2)/2; l=(2*t2-X)/2; top=(r>=0)&(r<n)&(l>=0)&(l<th)
    l2=n-X; e=(l2>0)&(l2<=th); he=np.floor((n+l2)/2)-DY; em=e&(he>=0)&(he<H)
    if style in('rail','baluster','lattice','curtain'): em&=(he>=H-14)|((he<14)&(style!='rail')&(style!='curtain'))
    img[em]=WOODC*.72; mask|=em
    img[m]=c[m]*k; mask|=m
    img[top]=WOODC*1.28; img[top&((l<4)|(l>=th-3))]=WOODC*.95; mask|=top
    return img,mask,(0,n,0,th) if side=='r' else (0,th,0,n)
def rug(w,h,c1,c2,kind):
    r=(DX+2*DY)/2.; l=(2*DY-DX)/2.; m=(r>=0)&(r<w)&(l>=0)&(l<h); img=np.zeros((1024,1024,3)); d=np.minimum(np.minimum(r,w-1-r),np.minimum(l,h-1-l))
    img[:]=c1; img[(d>=14)&(d<24)]=c2; img[d<6]=shade(c1,.7)
    if kind=='dia': q=(np.abs((r-w/2)/44%2-1)+np.abs((l-h/2)/44%2-1)); img[(d>=32)&(q<.55)]=c2; img[(d>=32)&(q<.25)]=c1
    if kind=='stripe': img[(d>=24)&((r//18)%3==0)]=c2
    if kind=='round':
        q=np.hypot((r-w/2)/(w/2),(l-h/2)/(h/2)); m=q<1; img[:]=c1; img[(q>.78)&(q<.88)]=c2; img[(q<.45)&(q>.35)]=c2; img[q>.95]=shade(c1,.7)
    if kind=='star': q=np.hypot(r-w/2,l-h/2); an=np.arctan2(l-h/2,r-w/2); img[(d>=32)&(q<min(w,h)*.36*(.62+.38*np.cos(an*8)))]=c2
    if kind=='fur': img[:]=c1; m&=(d>14+12*np.sin(np.arctan2(l-h/2,r-w/2)*5)); img*= (.85+.25*hs(np.floor(r/6)+np.floor(l/14)*5))[...,None]
    img*=(.95+.08*hs(np.floor(r/4)+np.floor(l/4)*13))[...,None]
    return img,m,(0,w,0,h)
def make(name):
    if name[0]=='rug': img,m,fp=rug(*name[1:]); kind='flat'
    else: img,m,fp=divider(*name[1:]); kind='floor'
    ys,xs=np.nonzero(m); y0,x0=ys.min(),xs.min()
    return img.clip(0,255).astype(np.uint8),dict(kind=kind,side='',m=(y0,x0,m[y0:ys.max()+1,x0:xs.max()+1]),fp=fp,top=y0)
def run(style,side,at,frm,to,H,col,step=96):
    """a divider along r (side 'r', at = l) or along l (side 'l', at = r), as (name, middle r, middle l) entries"""
    n=max(round((to-frm)/step),1); q=int((to-frm)/n); out=[]; th=40 if style=='shelf' else 14
    for i in range(n):
        m=frm+q*i+q/2; nm=('div',style,side,q,H,col); out.append((nm,m,at) if side=='r' else (nm,at,m))
    return out
def paint(cv,walls,st,s):
    """house colours for plaster and timber, a wainscot, banners and garlands"""
    for side,k,m,a,h in walls:
        z=st.get('rooms',{}).get(k,st); p=cv[m]; r,g,b=p.T; A=a[m].astype(float); Hh=h[m].astype(float); lit=1. if side=='R' else .93
        pl=(r>150)&(g>118)&(b>78)&(r-b>18)&(r-b<125)&(r-g<62)&~((b>g)); tb=(r-b>28)&(r<205)&(g<150)&~pl
        old=.82 if s==0 else 1.
        if 'plaster' in z:
            lum=(p[pl].mean(1)/205.)[:,None]; q=np.array(z['plaster'],float)*lum; pat=z.get('pattern'); Ap,Hp=A[pl],Hh[pl]
            if s and pat=='stripe': q[(Ap//22)%2==0]*=.93
            if s and pat=='dots':
                u=(Ap+((Hp//40)%2)*24)%48; v=Hp%40; q[(np.abs(u-24)+np.abs(v-20))<7]=np.array(z.get('pat2',(200,150,80)))*.95
            if pat=='brick':
                row=np.floor(Hp/22); u=(Ap+row*26)%52; q*=(.84+.3*hs(np.floor((Ap+row*26)/52)*3+row*7))[:,None]; q[(u<4)|(Hp%22<4)]=np.array(z['plaster'])*.55
            if pat=='board':
                q*=(.88+.2*hs(np.floor(Ap/28)))[:,None]; q[Ap%28<4]=np.array(z['plaster'])*.55
            p[pl]=q*(1 if s else .9)
        if 'timber' in z: p[tb]*=np.array(z['timber'])
        if s and z.get('wains'):
            w,col=z['wains']; q=(Hh>=6)&(Hh<w)&pl; c=np.array(col,float)[None]*np.ones((q.sum(),1)); u=A[q]%44; c*=(.94+.1*hs(np.floor(A[q]/44)))[:,None]; c[u<4]*=.6; c[(u>=10)&(u<13)]*=1.15; c[Hh[q]>=w-10]=np.array(col)*1.3; c[(Hh[q]>=w-14)&(Hh[q]<w-10)]*=.55; p[q]=c*lit
        cv[m]=p
        if not s: continue
        n=a[m].max()
        for (sd,at,wd,top,bot,c1,c2) in z.get('banners',[]):
            if sd!=side: continue
            u=a-at; q=m&(np.abs(u)<=wd/2)&(h<top)&(h>=bot+np.maximum(0,14-np.abs(u)*.6)); cv[q]=np.array(c1)*lit; e=q&((np.abs(u)>wd/2-8)&(np.abs(u)<=wd/2-4)|((h-bot)%200<0)); cv[e]=c2
            y=(top+bot)/2; d=np.abs(u)+np.abs(h-y); cv[q&(d<wd*.3)]=c2; cv[q&(d<wd*.16)]=np.array(c1)*lit; cv[m&(np.abs(u)<=wd/2+6)&(h>=top)&(h<top+7)]=DARK
        if z.get('garland'):
            cols=z['garland']; per=150; u=a%per; sag=300-26*(1-((u-per/2)/(per/2.))**2); f=a%25; i=(a//25)%len(cols); q=m&(h<sag)&(h>=sag-30+np.abs(f-12)*2.2)&(f>2)&(f<23)
            C=np.array(cols,float)*lit; cv[q]=C[i[q].astype(int)]; cv[m&(np.abs(h-sag)<2.5)]=DARK
