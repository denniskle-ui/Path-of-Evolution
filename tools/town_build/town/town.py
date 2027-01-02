"""Lays out the whole town (coordinates in lay.py): ground, houses, pieces, light. Run it for a preview: town.py tag|abend"""
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
from paths import *; from scene import *; from lay import *
import pickle,random,math,colorsys
from PIL import ImageDraw,ImageFilter
FL=Image.FLIP_LEFT_RIGHT; cuts=lambda name,**q:cached(name,lambda:{k:cut(k,*v) for k,v in q.items()})
G=cuts('ground',BB=(4,4),UE=(4,4),WA=(4,3),FE=(4,4),LO=(4,3),SD=(4,4),MA=(4,2),HA=(2,2),SW=(3,1),GB=(3,1),NA=(3,1),KH=(3,1),WK=(3,1),ST=(3,1),BI=(3,1))
F=cached('forest',lambda:{'a':cut('deco',6,4),'d':cut('deco4',6,2),'b':cut('deco2',8,3),'c':cut('deco3',8,3)})
G.update(cuts('homes',LO2=(1,1),AU=(4,2),UC=(4,2),WH=(2,2),WI=(2,2),MK=(4,4),SF=(4,4),GR=(4,4)))
G.update(cuts('ways',SI=(4,3),KB=(4,2),LE=(4,4),TB=(2,2),PF=(4,4))); G.update(cuts('paddock',GE=(4,3)))
EX=cached('stones',lambda:{'st':cut('gst',8,3),'sh':cut('shd',6,4),'lo':cut('glo',4,2)})
t={k:[sc(i,65/(478 if k in('BB','UE') else i.width)) for i in G[k]] for k in('BB','UE','WA','UC')}
for i in G['PF']:  # paving blocks behind the ground blocks: index 100 + n
    q=sc(i,65/i.width); t['BB']+=[None]*(100-len(t['BB']) if len(t['BB'])<100 else 0); t['BB'].append(q.crop((0,q.height-51,65,q.height-2)))
t['BB'].append(t['BB'][102].transpose(FL))
def flat(i):
    im=t['WA'][i]; a=im.crop((0,0,65,33)).resize((77,39),Image.NEAREST).crop((6,3,71,36))
    m=Image.new('L',(65,33),0); ImageDraw.Draw(m).polygon([(32,0),(64,16),(32,32),(0,16)],fill=255)
    o=Image.new('RGBA',im.size); o.paste(a,(0,0),m); return o
wat=[flat(0),flat(9)]
SURF=np.asarray(wat[0])
def clean(im):
    # water surface = flat water, lowered 4 px; glass walls behind the surface are dropped
    a=np.asarray(im).copy(); top=im.height-49; c=a.astype(int); w=(c[...,2]>c[...,0]+35)&(a[...,3]>0)
    f=np.zeros_like(a); sh=SURF[:33]; y0=max(0,top+4); f[y0:y0+33]=sh[:max(0,a.shape[0]-y0)][:33]
    yy=np.arange(a.shape[0])[:,None]; xx=np.arange(a.shape[1])[None]
    ins=(np.abs(xx-32)/32.5+np.abs(yy-(top+4+16))/16.5)<=1
    a[w&ins]=f[w&ins]; a[w&ins&(f[...,3]==0)]=SURF[16,32]; a[w&~ins&(yy<top+20)]=0
    return Image.fromarray(a)
for k in('WA','UC'): t[k]=[clean(i) if (k,n) not in(('WA',0),('WA',9)) else i for n,i in enumerate(t[k])]
def smooth(P,k=14):
    o=[]
    for i in range(len(P)-1):
        a,b,c,d=P[max(0,i-1)],P[i],P[i+1],P[min(len(P)-1,i+2)]
        for q in range(k):
            u=q/k; o.append(tuple(.5*((2*b[z])+(-a[z]+c[z])*u+(2*a[z]-5*b[z]+4*c[z]-d[z])*u*u+(-a[z]+3*b[z]-3*c[z]+d[z])*u**3) for z in(0,1)))
    return o+[P[-1]]
N,M=48,48; ox,oy=2010,330; W,H=4096,2160
pos=lambda x,y:(ox+(x-y)*32,oy+(x+y)*16)
random.seed(4)
C0=(22,22); HC=(25,25); LA,LB,LD,LE=6,14.6,36.8,44.6; MID=24.9
objs=[]; lights=[]
def add(im,x,y,kind='o',em=True): objs.append(dict(im=im,x=x,y=y,k=kind,em=em))
def tint(im,h,s=.8,v=1.0):
    a=np.asarray(im).copy(); hsv=np.asarray(Image.fromarray(a[...,:3]).convert('HSV')).copy()
    m=((hsv[...,0]<16)|(hsv[...,0]>245))&(hsv[...,1]>110); hsv[...,0][m]=h; hsv[...,1][m]=(hsv[...,1][m]*s).astype(np.uint8); hsv[...,2][m]=np.clip(hsv[...,2][m]*v,0,255).astype(np.uint8)
    a[...,:3]=np.asarray(Image.fromarray(hsv,'HSV').convert('RGB')); return Image.fromarray(a)
def house(k,i,x,y,m=False,f=.25,h=None):
    im=sc(G[k][i],f); im=im.transpose(FL) if m else im
    if h: im=tint(im,*h)
    add(im,x+12*f,y+12*f,'h',em=k!='HA' or i!=2)
def o(k,i,x,y,h,m=False,em=True):
    im=sc(G[k][i],h/G[k][i].height); add(im.transpose(FL) if m else im,x,y,em=em); objs[-1]['src']=(k,i); objs[-1]['h']=h
def tr(k,i,x,y,h):
    im=F[k][i]; add(sc(im,h/im.height),x,y,'t',em=False)
L=lambda x,y,z,r=150,p=1.: lights.append((x,y,z,r,p))
def seal(x,y,lit,n):
    f=122/G['SI'][0].height
    if n==7:
        add(sc(G['SI'][8],f),x,y,'o',False); add(sc(G['SI'][9],f).transpose(FL),x-.6,y+1.35,'o',False); add(sc(G['SI'][10],f*.8),x+1.25,y+.3,'o',True); add(sc(G['SI'][11],f*.6),x+.5,y-1.0,'o',False); return
    im=sc(G['SI'][n],f)
    if lit:
        d=ImageDraw.Draw(im); w,h=im.size; a,b=w*.66,h*.455
        d.ellipse((a-10,b-13,a+10,b+13),fill=(34,50,96,255)); d.ellipse((a-9,b-12,a+9,b+12),outline=(130,206,255,255),width=2); d.line([(a,b-7),(a-4,b+1),(a+4,b+1),(a,b+8)],fill=(170,226,255,255),width=2)
    add(im,x,y,'o','blue' if lit else False)
def bridge(x,y,k=1,B=118):
    im=sc(G['KB'][k],B/G['KB'][k].width); add(im,x+.95,y+.95,'b',False)
bal=G['SF'][2]; pass
def hue(im,h):
    a=np.asarray(im).copy(); z=np.asarray(Image.fromarray(a[...,:3]).convert('HSV')).copy(); z[...,0]=h; a[...,:3]=np.asarray(Image.fromarray(z,'HSV').convert('RGB')); return Image.fromarray(a)
mut=lambda im:Image.fromarray(np.dstack([np.clip(np.asarray(im)[...,:3]*.82+np.array([18,16,14]),0,255).astype(np.uint8),np.asarray(im)[...,3]]))
BAL=[sc(b,24/b.height) for b in G['LE'][:4]]; LAN=[sc(b,22/b.height) for b in G['LE'][4:7]]; PEN=[sc(b,16/b.height) for b in G['LE'][8:12]]
gar=G['SF'][4]; lan=[]; 
lab,n=nd.label(np.asarray(gar)[...,3]>0)

def mon(f,x,y,c,rw,h=64):
    im=Image.open(ROOT+f'assets/sprites/monsters/ai_{f}.png').convert('RGBA').crop((c*96,rw*64,c*96+96,rw*64+64)); im=im.crop(im.getbbox()); add(im,x,y,'f',False)
# ---------- houses: footprint corner, door point, automatic path to the street
OUT={('HA',0):(90,-30),('HA',1):(90,-25),('HA',2):(-90,-30),('HA',3):(70,-30),('BI',2):(85,-25),('SW',2):(105,-60),('KH',1):(50,-35),('ST',1):(105,-70),('NA',1):(100,-35),('WK',1):(85,-35),('GB',1):(95,-65),
('WH',0):(35,-15),('WH',1):(-85,-40),('WH',2):(40,-20),('WH',3):(75,-30),('WI',0):(-80,-15),('WI',1):(-55,-18),('WI',2):(70,-35),('WI',3):(48,-36)}
HS={}; DP=[]
LINES=[('m',[a,b]) for a,b in S_MAIN]+[('m',smooth(P,10)) for P in MAIN_P]+[('l',smooth(P,10)) for P in LANE_P]+[('s',smooth(P,10)) for P in SIDE_P]
WPT=[p for _,P in LINES[4:] for a,b in zip(P,P[1:]) for p in ((a[0]+(b[0]-a[0])*k/4,a[1]+(b[1]-a[1])*k/4) for k in range(4))]
def near(d,right):
    "point of the nearest way in front of a door"
    c=[(math.hypot(p[0]-d[0],p[1]-d[1]),p) for p in WPT if (p[0]>d[0]+.3 and abs(p[1]-d[1])<1.6 if right else p[1]>d[1]+.3 and abs(p[0]-d[0])<1.6)]
    if right and 12<d[0]<14: c.append((1.0,(14.2,d[1])))
    if not c: c=[(math.hypot(p[0]-d[0],p[1]-d[1]),p) for p in WPT]
    return min(c)[1]
def B(name,k,i,x,y,m=False,to=None,tone=None):
    f=.25 if k not in('WH','WI') else .23; im=sc(G[k][i],f); im=im.transpose(FL) if m else im
    if tone: im=tint(im,*tone)
    w=12*f; bx,by=x+w,y+w; add(im,bx,by,'h',em=(k,i) not in(('HA',2),('WI',2),('WH',1)))
    sx,sy=OUT[k,i]; sx=(-sx if m else sx)/1.35; sy=sy/1.35+0
    dx,dy=(sx/32+sy/16)/2,(sy/16-sx/32)/2; right=sx>0
    d=(bx+dx,by+dy)
    q=(d[0]-.55,d[1]) if right else (d[0],d[1]-.55)
    e=near(d,right); DP.append((q,e)); HS[name]=dict(x=bx,y=by,im=im,right=right,d=d)
Rf=(8,.75,.8)
# the big houses: picture, pixel of a known point, that point in the plan of the house (4 deep x 6 wide, front corner = 4,6)
import big
BIG=cached('big',big.load); BD=dict(
 market_court=dict(at=((66,311),(1.8,7.1)),solid=[(0,1.85,0,7.1),(0,4.5,0,1.85),(0,5.85,1.25,3.1)],walk=(1.68,6.2,1.68,7.2),door=(3.2,4.6)),
 inn=dict(at=((94,341),(2.8,6)),solid=[(0,2.8,0,6),(2.8,3.35,3.55,4.6)],walk=(2.95,4.05,.1,3.5),posts=[(3.85,.15),(3.85,2.05),(3.85,3.95)],door=(3.0,2.1)),
 library_garden=dict(at=((131,424),(4,6)),solid=[(0,3.0,0,4),(0,4,3.9,6)],door=(3.3,1.9)),
 market_hall=dict(at=((129,314),(4,6)),solid=[(0,4,0,6)],door=(4,3)),
 craft_yard=dict(at=((158,385),(3.95,6)),solid=[(-.6,1.45,0,6),(1.4,2.5,3.7,5.2),(2.2,3.55,2.85,3.35)],walk=(2.6,4.05,2.7,5.95),posts=[(3.9,5.9),(3.9,2.68),(3.65,4.7),(1.9,5.6)],door=(1.9,1.0)))
FLOOR=[]
import variants; BIG['market_court']=[None,(variants.variant(1,0,0),0)]; DIM={'market_court':(4.5,7.1)}
def BB(name,k,fx,fy,m=False,state=1):
    dx_,dy_=DIM.get(k,(4,6)); im=BIG[k][state][0]; (px,py),(gx,gy)=BD[k]['at']; px+=((dx_-gx)-(dy_-gy))*32; py+=((dx_-gx)+(dy_-gy))*16; w=math.ceil(max(px,im.width-px)); c=Image.new('RGBA',(2*w,round(py)+1)); c.paste(im,(round(w-px),0)); shift=round(w-px)
    if m: c=c.transpose(FL)
    add(c,fx,fy,'h'); g2w=lambda x,y:(fx-dy_+y,fy-dx_+x) if m else (fx-dx_+x,fy-dy_+y)
    bx=[]; W_=BD[k].get('walk') or ((.2,3.9,.2,5.8) if k=='market_hall' else None)
    if W_: p,q=g2w(W_[0]-(0 if k!='craft_yard' else 1.2),W_[2]),g2w(W_[1],W_[3]); FLOOR.append((p[0],q[0]+.1,p[1],q[1]+.1) if m else (p[0],q[0]+.1,p[1],q[1]))
    for a,b,c_,d in BD[k]['solid']:
        p,q=g2w(a,c_),g2w(b,d); bx.append((p[0],q[0],p[1],q[1]))
    objs[-1].update(big=k,m=m,shift=shift); d=g2w(*BD[k]['door']); HS[name]=dict(x=fx,y=fy,im=c,right=not m,d=d,box=bx,big=k,g2w=g2w,shift=shift)
    e=(d[0],fy+1.4) if m else (fx+1.4,d[1]); DP.append((d,e))
BB('Gasthaus','inn',22.6,13.4,True);BB('Markthalle','market_court',34.1,13.6,True);BB('Bücherei','library_garden',23.4,5.3,True);BB('Handwerkerhof','craft_yard',5.5,29.6)
for x,y,z,r_,p in((28.0,13.0,26,150,.9),(32.0,12.6,26,150,.9),(4.4,28.3,24,170,1.15),(19.5,13.6,40,130,.7),(21.6,5.4,40,130,.6)): L(x,y,z,r_,p)
for n,(kk_,x,y,to) in enumerate(HOME):
    k,i=kk_[:2],int(kk_[2]); nat=OUT[k,i][0]>0; B(f'h{n}',k,i,x,y,nat!=(to=='x'))
B('Stall','ST',1,35.7,1.0,True);B('mill','WH',3,1.7,32.9)
# the eight seal pillars, each on its own place: name, x, y, radius, floor
PL=PL_
# ---------- ground: every surface is a full layer, soft masks cut them out
yy,xx=np.mgrid[0:H,0:W].astype(np.float32); u=(xx-ox)/32; v=(yy-oy)/16; TX,TY=(u+v)/2,(v-u)/2
WX=TX+.22*np.sin(TY*.55)+.12*np.sin(TY*1.3+1); WY=TY+.22*np.sin(TX*.5+2)+.12*np.sin(TX*1.2)
nz=.07*np.sin(TX*9+3*np.sin(TY*5))+.06*np.sin(TY*11+2*np.sin(TX*7))
def layer(fn):
    I=Image.new('RGBA',(W,H))
    for y in range(-17,64):
        for x in range(-17,64):
            im=t['BB'][fn(x,y)]; px,py=pos(x,y); top=im.height-49; I.alpha_composite(im.crop((0,top,im.width,top+34)),(round(px-32),round(py)))
    a=np.asarray(I).copy(); h=a[...,3]==0; a[1:][h[1:]]=a[:-1][h[1:]]; return a[...,:3].astype(np.float32)
def dseg(a,b,X=None,Y=None):
    X=TX if X is None else X; Y=TY if Y is None else Y
    dx,dy=b[0]-a[0],b[1]-a[1]; l=dx*dx+dy*dy or 1e-6; q=np.clip(((X-a[0])*dx+(Y-a[1])*dy)/l,0,1); return np.hypot(X-a[0]-q*dx,Y-a[1]-q*dy)
S=Image.new('RGBA',(W,H),(38,52,44,255))
FN=.5*np.sin(TX*1.3)+.35*np.sin(TX*2.9+1)+.12*np.sin(TX*7); SN=.5*np.sin(TY*1.2)+.3*np.sin(TY*3.1)
def hl(cx,cy,rx,ry,amp=.07):
    a=np.arctan2((TY-cy)/ry,(TX-cx)/rx); return (np.abs((TX-cx)/rx)**2.6+np.abs((TY-cy)/ry)**2.6)**(1/2.6)*(1+amp*np.sin(a*5+1)+amp*.6*np.sin(a*11)+amp*.35*np.sin(a*23+2))
HILL=[(62,hl(-5.4,30.6,5.4,8.2)),(118,hl(-6.7,30.2,4.4,6.2)),(196,hl(-9.5,26.6,2.2,2.7,.08))]
nz0=.5*np.sin(TX*1.3)+.35*np.sin(TY*2.1+1)+.3*np.sin(TX*.7-TY*.9)
rr_=lambda x0,y0,x1,y1,q:np.hypot(np.maximum(0,np.maximum(x0+q-TX,TX-x1+q)),np.maximum(0,np.maximum(y0+q-TY,TY-y1+q)))-q
land=(rr_(-9,-9,58.5,58.5,13)+nz0*.6<0)|((TX<=0)&(hl(-5,30.6,7.0,9.8)<1))
FOREST=np.clip((-2.6-TY+.6*np.sin(TX*.9))/1.6,0,1)*(TX<41.5)*np.clip((TX+7)/2,0,1); g=np.asarray(S)[...,:3].astype(np.float32).copy()
rl=random.Random(8)
grs=layer(lambda x,y:rl.choice([10,10,10,11])); pat=np.sin(TX*.45+1)*np.sin(TY*.38)+.6*np.sin(TX*.9+TY*.7); grs*=(1+.05*pat)[...,None]*np.array([1,1,1],np.float32)
grs*=(1-FOREST*np.array([.34,.26,.30])[:,None,None]).transpose(1,2,0) if FOREST.ndim==3 else (1-FOREST[...,None]*np.array([.36,.27,.32],np.float32))
g[land]=grs[land]
# the edge of the land: faces of earth below the grass
def faces(im,top):
    a=np.asarray(im).astype(np.float32); w=a.shape[1]; o=[]
    for half in (0,1):
        f=[]
        for c in range(32):
            x=max(1,c) if half==0 else min(63,64-c); ys=np.nonzero(a[:,x,3])[0]; y0=ys[0]; y0=a.shape[0]-49+17+c//2 if top is None else top+c//2; f.append(a[y0:y0+60,x])
        n_=16 if top is None else 28; cols=[]
        for q in f:
            q=q[q[:,3]>0][:n_,:3]; cols.append(np.concatenate([q,np.repeat(q[-1:],n_-len(q),0)]))
        o.append(np.stack(cols,1)[:, ::(1 if half==0 else -1)])
    return o
ef=faces(t['BB'][10],None)
def extrude(mask,depth,tex,grad,out,src=None,shade=(1.0,.80)):
    "faces below a mask: depth rows down, picture by the direction the edge looks to"
    m=mask.copy(); right=grad
    for k in range(1,depth+1):
        d=np.zeros_like(mask); d[k:]=mask[:-k]; new=d&~m; m|=d
        if not new.any(): continue
        yy_,xx_=np.nonzero(new); rt=right[yy_-k,xx_]
        for side in(0,1):
            z=rt==side; y_,x_=yy_[z],xx_[z]
            if not len(y_): continue
            col=((x_-ox)%32); b=((x_-ox)//32); T=[q[side] for q in tex]; hv=(np.sin(b*12.9)*437.5)%1
            for n,tq in enumerate(T):
                u=(hv*len(T)).astype(int)==n; out[y_[u],x_[u]]=tq[(k-1 if k<=16 else 7+(k-17)%9) if len(tq)==16 else (k-1+(b[u]*7)%5)%len(tq),col[u]]*shade[side]
    return m
gy,gx=np.gradient(nd.gaussian_filter(land.astype(np.float32),3)); extrude(land,26,[ef],(gx<0).astype(int)*0+(gx<0),g)
def surface(mask,tex,rim=None,edge=(52,74,38)):
    """rim: colour of the border stones"""
    m=mask&land; g[m]=tex[m]
    e=nd.binary_dilation(m,iterations=2)&~m&land; g[e]=g[e]*.55+np.array(edge)*.45
    if rim is not None:
        r=m&~nd.binary_erosion(m,iterations=5); st=(np.floor(TX*3.1)*7+np.floor(TY*3.1)*13)%5; jn=((TX*3.1)%1<.13)|((TY*3.1)%1<.13)
        g[r]=(np.array(rim)*(.84+.07*st[...,None]))[r]; g[r&jn]=np.array(rim)*.55; i=nd.binary_erosion(m,iterations=5)&~nd.binary_erosion(m,iterations=6); g[i]*=.6
# outer lanes: packed earth with wheel tracks, gravel patches
rl.seed(2); earth=layer(lambda x,y:rl.choice([8,8,108,9,108,8])); grav=layer(lambda x,y:109); 
gm=(np.sin(TX*1.1+2)*np.sin(TY*.9)+.4*np.sin(TX*3)*np.sin(TY*2.7))>.42; mix=np.where(gm[...,None],grav,earth*.96+6)
def dlines(ks):
    o=np.full(TX.shape,99.,np.float32)
    for k,P in LINES:
        if k not in ks: continue
        for a,b in zip(P,P[1:]):
            A,B_=pos(*a),pos(*b); q_=130; s_=np.s_[max(0,int(min(A[1],B_[1])-q_*.5)):max(0,int(max(A[1],B_[1])+q_*.5)),max(0,int(min(A[0],B_[0])-q_)):max(0,int(max(A[0],B_[0])+q_))]
            if o[s_].size: o[s_]=np.minimum(o[s_],dseg(a,b,WX[s_],WY[s_]))
    return o
al=dlines('l'); surface(al<.74+nz,mix); al2=dlines('s'); surface(al2<.50+nz,earth*.96+6)
# foot paths to every door: pale stepping slabs in gravel
slab=layer(lambda x,y:4); wood=layer(lambda x,y:13); PV={k:layer(lambda x,y,q=q:q) for k,q in dict(petal=115,brick=110,pale=100,slate=114,mosaic=113).items()}; ringt=layer(lambda x,y:3)
dp=np.full(TX.shape,99.,np.float32)
for a,b in DP[4:]: dp=np.minimum(dp,dseg(a,b)); 
# main streets: cobbles in three kinds, lighter middle, patches of moss and straw
rl.seed(5); cob=layer(lambda x,y:rl.choice([0,0,0,101,101,101,2,1,104,106,107 if x in(14,36) else 0,105 if rl.random()<.35 else 101])); tone=1+.07*np.sin(TX*.8+TY*.5)+.05*np.sin(TX*2.1-TY*1.7)
cob=cob*tone[...,None]; warm=np.array([1.06,1.0,.90],np.float32)
ms=dlines('m')
surface((ms<.98+nz*.5),cob,(150,143,130))
mid=np.abs(ms)<.30; g[mid&land]=(cob*warm*1.07)[mid&land]
surface(dp<.36+nz*.6,grav); st=(dp<.27)&(((TX*2.2)%1>.16)&((TY*2.2)%1>.16)); g[st&land]=(slab*(.92+.08*np.sin(np.floor(TX*2.2)*5+np.floor(TY*2.2)*3))[...,None])[st&land]
# festival square: rings of different paving around the hole, eight pale rays
r=np.hypot(TX-HC[0],TY-HC[1]); an=np.arctan2(TY-HC[1],TX-HC[0]); SQ0,SQ1=13.35,35.95; sq=np.maximum(np.maximum(SQ0-TX,TX-SQ1),np.maximum(SQ0-TY,TY-SQ1))
surface(sq<0+nz*.5,cob*.98,(168,158,140))
sm=sq<-.15; conf=layer(lambda x,y:7 if rl.random()<.6 else 3); ps=sm&(np.minimum(TX,TY)<16.7); g[ps]=(cob*warm*1.10)[ps]        # the free way along the big houses
z=sm&(np.minimum(TX,TY)>16.7)&(np.minimum(TX,TY)<16.95); g[z]=(slab*.80)[z]
z=(r>3.0)&(r<5.4); g[z]=(ringt*warm)[z]
z=((r>5.4)&(r<5.75))|((r>8.3)&(r<8.55)); g[z]=(slab*.80)[z]
z=(r>5.75)&(r<8.3); g[z]=(conf)[z]
ray=(np.abs(((an/math.pi*4+.5)%1)-.5)*r*math.pi/4<.17)&(r>5.75)&(r<8.3); g[ray]=(slab*.80)[ray]
for a,b,c,d in FLOOR: z=(TX>a)&(TX<b)&(TY>c)&(TY<d); g[z]=(slab*.93)[z]
# places of the pillars
for n,(nm,x,y,R,fl,lit) in enumerate(PL):
    if not R: continue
    q=np.hypot(TX-x,TY-y); T_=dict(slab=slab*.88,ring=ringt*warm,wood=wood,gravel=grav*1.05,**PV)[fl]; surface(q<R+nz*.3,T_,(172,162,146))
    z=(q>R*.62)&(q<R*.62+.09); g[z]*=.72; z=q<.78; g[z]=(slab*.95)[z]; z=(q>.78)&(q<.86); g[z]*=.5
# puddles of light and wear, small stones, leaves
S=Image.fromarray(np.clip(g,0,255).astype(np.uint8)).convert('RGBA')
hole=sc(G['LO2'][0].resize((G['LO2'][0].width,int(G['LO2'][0].height*.932)),Image.NEAREST),386/G['LO2'][0].width); hp=pos(*C0)
ha=np.asarray(hole).copy(); hy,hx=np.mgrid[0:ha.shape[0],0:ha.shape[1]]; ha[(hy>ha.shape[1]/4+ (ha.shape[1]/4-np.abs(hx-ha.shape[1]/2)/2)+1)]=0
S.alpha_composite(Image.fromarray(ha),(round(hp[0]-192),round(hp[1])))
# stream
RIV=[(-9.4,26.6),(-8.4,28.2),(-6.8,30.6),(-4.4,31.3),(-2,31.7),(0,31.5),(2,31.5),(5,31.1),(7.2,31),(8.5,32),(8.9,34.5),(9.3,37),(10.6,39),(13,39.4),(17,39.0),(21,39.3),(25,38.9),(29,39.4),(33,38.8),(37,39),(41,38.6),(45,39.0),(49,38.8),(53,39.3),(57,38.9),(60,38.6)]
RP=smooth(RIV); ARM=smooth([(8.75,33.6),(10.2,34.7),(12.5,35.05),(15,34.95),(17.4,34.3),(19.6,32.7),(20.8,30.4),(20.9,28.4),(21.6,26.6),(23.05,25.45)])
NOR=smooth([(6.6,31.1),(8.1,29.6),(8.3,26.5),(8.2,22),(8.4,18),(8.1,14),(8.2,10.6),(9.4,8.3),(12,7.9),(16,8.1),(20,7.8),(24.9,8.0),(29,7.9),(33,7.6),(36.8,7.8),(39.4,7.6),(41.2,6.8),(41.9,5.6),(42.2,4),(43.4,2.0),(45.2,2.9),(46.5,4.6),(47.05,7.5),(46.85,12),(47.1,17),(46.8,22),(47.1,27),(46.85,32),(47.05,36),(46.9,38.8)])
PON=smooth([(9.0,36.4),(8.2,38.4),(6.6,40.0),(5.2,41.4)])
LAKES=[(-9.55,26.35,.95,1.0),(-6.3,30.7,2.7,3.1),(4.3,42.6,2.5,2.3),(43.8,1.5,1.5,1.25)]            # x, y, radii
WAYS=[(RP,.56),(ARM,.42),(NOR,.47),(PON,.36)]
best=np.full((H,W),99.,np.float32); side_=np.zeros((H,W),np.float32); kind_=np.zeros((H,W),np.uint8); arc=np.zeros((H,W),np.float32); acc=0
for a,b,w_ in [(a,b,w_) for P_,w_ in WAYS for a,b in zip(P_[:-1],P_[1:])]:
    dx,dy=b[0]-a[0],b[1]-a[1]; l=math.hypot(dx,dy) or 1e-6
    X0=max(0,int(min(pos(*a)[0],pos(*b)[0])-70)); X1=int(max(pos(*a)[0],pos(*b)[0])+70); Y0=max(0,int(min(pos(*a)[1],pos(*b)[1])-40)); Y1=int(max(pos(*a)[1],pos(*b)[1])+40)
    if X1<=0 or X0>=W: acc+=l; continue
    s_=np.s_[Y0:Y1,X0:X1]; q=np.clip(((TX[s_]-a[0])*dx+(TY[s_]-a[1])*dy)/(l*l),0,1)
    e=np.hypot(TX[s_]-a[0]-q*dx,TY[s_]-a[1]-q*dy)-(w_-.40); m=e<best[s_]; best[s_][m]=e[m]; arc[s_][m]=(acc+q*l)[m]; side_[s_][m]=((TX[s_]-a[0])*dy-(TY[s_]-a[1])*dx)[m]/l; kind_[s_][m]=1; acc+=l
for cx,cy,rx,ry in LAKES:
    an_=np.arctan2(TY-cy,TX-cx); q=np.hypot((TX-cx)/rx,(TY-cy)/ry)*(1+.05*np.sin(an_*3+cx)+.035*np.sin(an_*7)); e=(q-1)*min(rx,ry)+.40; m=(e<best); m2_=(q<1.0)
    arc[m&~m2_]=(an_*rx)[m&~m2_]; best=np.minimum(best,e); kind_[m2_]=2
HW=.40; wob=.03*np.sin(arc*5)+.02*np.sin(arc*11.3)
chan=(best<HW+wob)&land; rim=(best<HW+.17+wob)&land&~chan; g=np.asarray(S).copy()
Wt=Image.new('RGBA',(W,H),(60,163,196,255))
for y in range(-17,64):
    for x in range(-17,64): Wt.alpha_composite(wat[0],(round(pos(x,y)[0]-32),round(pos(x,y)[1])))
Wt=np.asarray(Wt); stone=np.floor(arc/.27).astype(int); sh=(np.sin(stone*12.9898)*43758.5)%1; joint=(arc/.27%1<.13)|(best>HW+.145+wob)
c=np.array([158,150,136])*(.86+.24*sh[...,None]); c[joint]=(84,76,72); g[rim,:3]=c[rim]; g[chan]=Wt[chan]; g[chan&(kind_==2)&(best<-.6),:3]=(g[chan&(kind_==2)&(best<-.6),:3]*.92).astype(np.uint8)
for k in range(1,7):
    up=np.zeros_like(chan); up[k:]=chan[:-k]; edge=chan&~up; g[edge,:3]=(92,82,78) if k<5 else (44,110,142)
# --- the hill: the finished ground is lifted level by level, rock faces and waterfalls below
flow=np.zeros((H,W,3),np.uint8)
def put_flow(m,k,A,B_): flow[m,0]=np.clip((A[m]/8%1)*256,0,255).astype(np.uint8); flow[m,1]=np.clip(B_[m]*80+128,0,255).astype(np.uint8); flow[m,2]=k
put_flow(chan&(kind_==1),85,arc,side_); put_flow(chan&(kind_==2),170,TX,TY*.3)
LANDV=land.copy(); ROCK=[faces(sc(EX['st'][i],65/EX['st'][i].width),25) for i in(16,17)]; ROCK=[[f[0][:29],f[1][:29]] for f in ROCK]; print('rock',[len(q) for f in ROCK for q in f],[len(q) for q in ef])
g=g.astype(np.float32); G0=g.copy(); f0=flow.copy(); wfall=[]
rk=(np.sin(TX*2.1)*np.sin(TY*1.7+1)+.5*np.sin(TX*5+TY*3)); 
low_h=0; HM=np.zeros((H,W),bool)
for hi,fn in HILL:
    M_=(fn<1); top_=G0[...,:3].copy(); edge_=(fn>.90-.05*rk)&~(best<HW+.2); st_=layer(lambda x,y:14) if low_h==0 else st_; top_[edge_]=(st_*.96)[edge_]
    if hi>150: top_=np.where(((rk>.35)&~(best<HW+.2))[...,None],st_*1.02,top_)
    up=np.zeros_like(M_); up[:-hi]=M_[hi:]; src=np.zeros_like(top_); src[:-hi]=top_[hi:]; fsrc=np.zeros_like(flow); fsrc[:-hi]=f0[hi:]
    wat_=np.zeros_like(M_); wat_[:-hi]=(chan&M_)[hi:]
    gxT,gyT=np.gradient(nd.gaussian_filter(fn,2),axis=1),np.gradient(nd.gaussian_filter(fn,2),axis=0); gxu=np.zeros_like(gxT); gxu[:-hi]=gxT[hi:]
    LANDV|=up; F3=g[...,:3].copy(); D=hi-low_h; before=up.copy(); al_=extrude(up,D,ROCK,(gxu>0).astype(int),F3,shade=(1.0,.74)); fc=al_&~up; HM|=al_|up
    # darker foot, grass hanging over the edge, falling water
    dep=np.zeros((H,W),np.int32); cur=up.copy(); lastw=wat_.copy(); fall=np.zeros_like(up)
    for k in range(1,D+1):
        dd=np.zeros_like(up); dd[k:]=up[:-k]; n_=dd&~cur; cur|=dd; dep[n_]=k; ws=np.zeros_like(up); ws[k:]=wat_[:-k]; fall|=n_&ws
    F3[fc]*=(1.06-.34*(dep[fc]/D)**1.5)[:,None]
    hang=fc&(dep<=2+((xx*7919).astype(int)%5)); F3[hang]=np.array([74,118,44])*(.9+.25*((xx[hang]*31)%7/7))[:,None]
    q=((xx*13).astype(int)%7)*9+dep; c=np.stack([np.where((q//7)%4==0,196,np.where((q//9)%3==0,96,72)),np.where((q//7)%4==0,232,np.where((q//9)%3==0,186,164)),np.where((q//7)%4==0,244,np.where((q//9)%3==0,220,204))],-1).astype(np.float32); F3[fall]=c[fall]
    fl_=fall.copy(); flow[fc]=0; flow[fall]=np.stack([(dep*4%256),np.clip((xx-ox)*3%256,0,255),np.full_like(dep,255)],-1).astype(np.uint8)[fall]
    foam=nd.binary_dilation(fall&(dep>D-3),iterations=3)&(dep==0)&~up; F3[up]=src[up]; flow[up]=fsrc[up]
    rimw=nd.binary_dilation(up,iterations=1)&~up&fc; F3[rimw&~fall]*=.7
    g[...,:3]=F3; g[(foam)&(((xx+yy*2).astype(int))%3>0),:3]=(222,242,248)
    lip=fall&(dep<=2); g[lip,:3]=(206,236,246); low_h=hi
LANDV|=up; g[...,3]=255; S=Image.fromarray(np.clip(g,0,255).astype(np.uint8))
# cracks around the hole
cr=ImageDraw.Draw(S); rc=random.Random(11)
def crack(a,r0,r1,w=2):
    p=[(HC[0]+r0*math.cos(a),HC[1]+r0*math.sin(a))]; q=r0
    while q<r1:
        q+=rc.uniform(.22,.4); a+=rc.uniform(-.13,.13); p.append((HC[0]+q*math.cos(a),HC[1]+q*math.sin(a)))
        if w==2 and rc.random()<.3: b=a+rc.choice((-1,1))*.35; z=p[-1]; cr.line([pos(*z),pos(z[0]+.45*math.cos(b+.6),z[1]+.45*math.sin(b+.6)),pos(z[0]+.8*math.cos(b),z[1]+.8*math.sin(b))],fill=(66,57,56,255),width=1)
    P=[pos(*z) for z in p]; n=len(P)
    cr.line([(x,y+1) for x,y in P],fill=(186,177,160,255),width=1)
    for z in range(n-1): cr.line([P[z],P[z+1]],fill=(70,60,57,255),width=2 if w==2 and z<n*.5 else 1)
for k in range(13):
    a=k/13*math.tau+rc.uniform(-.14,.14); m=max(abs(math.cos(a)),abs(math.sin(a))); crack(a,2.35/m*.92,rc.uniform(3.5,5.0),2 if k%3 else 1)
for a0,q0 in((-2.36,4.9),(-2.2,4.6),(-2.52,4.6),(-2.05,3.9),(-2.7,3.9)): crack(a0,2.3,q0+.4,2)
# waterfall into the hole: the arm of the stream falls over the far rim
wf=pos(23.05,25.45); WF=(round(wf[0]),round(wf[1]))
fd=ImageDraw.Draw(S); rr=random.Random(3)
for q in range(-13,14):
    y0=WF[1]-round(q*.5)+ (2 if abs(q)<11 else 4); ln=58+rr.randint(-5,5)-abs(q)//2
    for z in range(ln):
        f=z/ln; b=(150,214,232) if (q*7+z//6)%5==0 else (74,168,204) if (q+z//9)%3 else (110,192,220)
        fade=max(0,1-max(0,f-.45)/.55); 
        if rr.random()<fade+.05: S.putpixel((WF[0]+q,y0+z),tuple(int(c*(.35+.65*fade)) for c in b)+(255,))
    if q%2==0: S.putpixel((WF[0]+q,y0-1),(226,244,250,255))
# ---------- things
SG=dict(m=[],l=[],s=[])
for k_,P_ in LINES: SG[k_]+=list(zip(P_,P_[1:]))
T0,TS=-14.,.05; TN=1520; gy_,gx_=np.mgrid[0:TN,0:TN].astype(np.float32)*TS+T0
def tab(segs,w):
    o_=np.full((TN,TN),99.,np.float32)
    for a,b in segs:
        m_=5; x0_,x1_,y0_,y1_=[int(max(0,min(TN,(v-T0)/TS))) for v in(min(a[0],b[0])-m_,max(a[0],b[0])+m_,min(a[1],b[1])-m_,max(a[1],b[1])+m_)]; q_=np.s_[y0_:y1_,x0_:x1_]
        o_[q_]=np.minimum(o_[q_],dseg(a,b,gx_[q_],gy_[q_])-w)
    return o_
at=lambda T_,x,y:float(T_[min(TN-1,max(0,round((y-T0)/TS))),min(TN-1,max(0,round((x-T0)/TS)))])
T_ST=np.minimum(np.minimum(tab(SG['m'],1.0),tab(SG['l'],.78)),tab(SG['s'],.55)); T_DP=tab(DP,0)
def street(x,y): return at(T_ST,x,y)
def door(x,y): return at(T_DP,x,y)
def hillq(x,y):
    a=math.atan2((y-30.6)/8.2,(x+5.4)/5.4); return math.hypot((x+5.4)/5.4,(y-30.6)/8.2)
def inhill(x,y,h=0):
    "hidden by, or drawn over, the raised hill"
    a,b=pos(x,y); a=int(a); return hillq(x,y)<1.18 or any(0<=b-z<H and 0<=a+e<W and HM[int(b-z),a+e] for z in(0,h/2,h) for e in(-24,0,24)) and x+y<24
def dry(x,y):
    a,b=pos(x,y); return 8<a<W-8 and 0<b<H-40 and all(land[int(b+e),int(a+f)] for e in(-10,0,14) for f in(-20,0,20))
WP=[(p,q,w_-.40) for P_,w_ in WAYS for p,q in P_]
def stream_(x,y): return min(min(math.hypot(x-p,y-q)-w_ for p,q,w_ in WP),min((math.hypot((x-a)/c,(y-b)/d)-1)*min(c,d)+.4 for a,b,c,d in LAKES))
T_WA=np.full((TN,TN),99.,np.float32)
for P_,w_ in WAYS: T_WA=np.minimum(T_WA,tab(list(zip(P_,P_[1:])),w_-.40))
for a,b,c,d in LAKES: T_WA=np.minimum(T_WA,(np.hypot((gx_-a)/c,(gy_-b)/d)-1)*min(c,d)+.4)
def stream(x,y): return at(T_WA,x,y)
# bridges: where a way crosses the water
BRV=[];BRH=[]
for k_,P_ in LINES:
    for a,b in zip(P_,P_[1:]):
        for W_,w_ in WAYS:
            for c,d in zip(W_,W_[1:]):
                den=(b[0]-a[0])*(d[1]-c[1])-(b[1]-a[1])*(d[0]-c[0])
                if abs(den)<1e-9: continue
                t_=((c[0]-a[0])*(d[1]-c[1])-(c[1]-a[1])*(d[0]-c[0]))/den; u_=((c[0]-a[0])*(b[1]-a[1])-(c[1]-a[1])*(b[0]-a[0]))/den
                if 0<=t_<1 and 0<=u_<1:
                    p_=(round(a[0]+t_*(b[0]-a[0]),2),round(a[1]+t_*(b[1]-a[1]),2)); (BRV if abs(b[1]-a[1])>abs(b[0]-a[0]) else BRH).append(p_)
BRH.append((20.85,29.4)); print('bridges',BRV,BRH)
for h_ in HS.values(): h_.setdefault('box',[(h_['x']-3.0,h_['x'],h_['y']-3.0,h_['y'])])
def inhouse(x,y,pad=.2): return any(a-pad<x<b+pad and c-pad<y<d+pad for h in HS.values() for a,b,c,d in h['box'])
def porch(x,y): return any(a-.9<x<b+.2 and c-.9<y<d+.2 for a,b,c,d in FLOOR)
insq=lambda x,y,p=0:SQ0-p<x<SQ1+p and SQ0-p<y<SQ1+p
def hides(x,y,h):
    "does something of this height stand in front of a door"
    for h_ in HS.values():
        a,b=h_['d']; d=((x-a)+(y-b))/2; lat=abs((x-y)-(a-b))
        if 0<d<h/16/2*1.0 and lat<1.5: return True
    for q_ in PL:
        d=((x-q_[1])+(y-q_[2]))/2
        if 0<d<h/16/2*1.0 and abs((x-y)-(q_[1]-q_[2]))<1.9: return True
    return False
PUT=[]
warn=[]
_o=o
# four stalls or roofs per sheet, 2 x 2 cells of 1024 px. SHEET(k,i) = picture and its corner in the cell
STALL={}
for k_,f_ in(('MS','town_stalls_a'),('MV','town_stalls_b'),('MZ','town_market_tents')):
    A_=np.asarray(Image.open(SRC+f_+'.jpg').convert('RGB')).astype(int); G[k_]=[]
    for i_ in range(4):
        a_=A_[i_//2*1024+(-6 if i_>1 else 0):i_//2*1024+1018,i_%2*1024:i_%2*1024+1024]; r_,g_,b_=a_[...,0],a_[...,1],a_[...,2]
        bg_=(r_>200)&(b_>200)&(g_<70)&(abs(r_-b_)<50); bg_=bg_|(nd.binary_dilation(bg_,iterations=3)&(np.minimum(r_,b_)-g_>70)&(np.minimum(r_,b_)>110)); al_=~bg_
        lb_,n_l=nd.label(al_); z_=nd.sum(al_,lb_,range(1,n_l+1)); al_=np.isin(lb_,1+np.nonzero(z_>400)[0])
        ys_,xs_=np.nonzero(al_); y0_,y1_,x0_,x1_=ys_.min(),ys_.max()+1,xs_.min(),xs_.max()+1
        G[k_].append(Image.fromarray(np.dstack([a_,al_*255]).astype(np.uint8)[y0_:y1_,x0_:x1_])); STALL[(k_,i_)]=(x0_,y0_-(6 if i_>1 else 0))
SF_={'MS':.145,'MV':.145,'MZ':.155}
# front corner post at the ground, in pixels of the 1932 px preview, relative to the cell of 966 px
FC={('MS',0):(393,930),('MS',1):(393,930),('MS',2):(393,932),('MS',3):(393,932),('MV',0):(403,905),('MV',1):(403,905),('MV',2):(403,904),('MV',3):(403,904),('MZ',0):(482,928),('MZ',1):(482,928),('MZ',2):(477,926),('MZ',3):(482,926)}
def spot(q,u,v):
    "tile at the preview pixel u,v of a stall that stands on the map"
    k_=q['src']; f=q['h']/G[k_[0]][k_[1]].height; a,b=u*1.06-STALL[k_][0],v*1.06-STALL[k_][1]; w=q['im'].width
    px,py=pos(q['x'],q['y']); return round(px-w/2)+(w-a*f if q['m'] else a*f),round(py-q['im'].height+2)+b*f
def stall(k,i,fx,fy,m=False):
    "stall with its front corner on the tile fx,fy; the counter looks down-right, mirrored down-left"
    im=G[k][i]; h=round(im.height*SF_[k]); f=h/im.height; u,v=FC[(k,i)]; a,b=(u*1.06-STALL[(k,i)][0])*f,(v*1.06-STALL[(k,i)][1])*f; w=round(im.width*f); a=w-a if m else a
    px,py=pos(fx,fy); cx,by=px-a+w/2,py-b+h-2; x=((cx-ox)/32+(by-oy)/16)/2; y=((by-oy)/16-(cx-ox)/32)/2
    o(k,i,x,y,h,m,False); objs[-1].update(m=m,fc=(fx,fy)); ex_,ey_=(2,2) if k=='MZ' else (2,1.2) if m else (1.2,2); PUT.append((fx-ex_/2,fy-ey_/2,1.4))
def o(k,i,x,y,h,m=False,em=True,chk=True):
    if chk and (door(x,y)<.62 or inhouse(x,y,0) or stream(x,y)<.6): warn.append((k,i,x,y,round(door(x,y),2),inhouse(x,y,0),round(stream(x,y),2)))
    PUT.append((x,y,.8)); _o(k,i,x,y,h,m,em)
# seal pillars
for n_,(nm,x,y,R,fl,lit) in enumerate(PL): seal(x+.35,y+.35,lit,n_); PUT.append((x,y,max(R,1)))
# dressing of the places, every one has its own theme
def near_(n,items):
    x0,y0=PL[n][1:3]
    for k,i,dx_,dy_,h,*q_ in items:
        x,y=x0+dx_,y0+dy_
        if street(x,y)>-.1 and door(x,y)>.5 and not inhouse(x,y,.1) and stream(x,y)>.7: o(k,i,x,y,h,bool(q_ and q_[0]),chk=False)
near_(0,(('GR',1,-1.9,-.6,128),('GR',1,1.0,-2.1,120),('SD',3,-1.1,1.7,40),('GR',8,1.9,-.6,36)))
near_(1,(('GR',9,-1.7,-1.5,40),('GR',9,1.7,-1.5,40),('GR',9,-1.7,1.6,40),('GR',8,1.7,1.6,40)))
near_(2,(('SD',14,-2.4,-2.2,100),('SD',3,1.6,2.3,40),('SD',4,1.9,-1.9,28),('SD',14,-2.3,2.5,100)))
near_(3,(('GR',3,-2.4,-.6,146),('SD',3,-.9,1.9,40,True),('SD',4,1.6,1.5,28),('SD',4,-1.8,1.5,28)))
near_(4,(('SD',3,-1.3,1.6,40),('GR',2,-2.1,-.6,100),('SD',4,1.5,1.5,28),('SD',4,-1.4,-1.5,28)))
near_(5,(('GR',4,-.2,-2.0,40),('GR',9,-1.5,1.5,40),('SD',4,1.5,-1.3,28)))
near_(6,(('GR',2,-1.6,-1.0,120),('GR',2,1.9,-1.0,120),('SD',3,1.7,1.6,40),('GR',8,-1.5,1.7,36)))
# herb garden between the library and the wood
for x,y,i in((14.3,1.3,8),(16.0,1.3,9),(14.3,2.9,9),(16.0,2.9,8),(14.3,4.5,8),(18.2,.4,9),(20.0,.4,8),(21.8,.4,9)): o('GR',i,x,y,40,chk=False); PUT.append((x,y,1.1))
o('SD',11,16.0,4.5,40,chk=False); o('GR',11,13.9,-.5,44,chk=False); PUT.append((16,4.5,1.1)); o('GR',7,15.2,5.7,70,chk=False)
# vegetable beds at the pond and behind the yard, hay at the east meadow
for x,y,k,i,h in((-6.4,43.4,'SD',11,40),(-6.4,45.0,'GR',8,40),(-4.8,46.3,'SD',11,40),(54.2,4.0,'GR',14,42),(55.3,5.4,'GR',14,42),(1.0,53.0,'SD',11,40),(2.6,53.0,'GR',9,40),(1.0,54.6,'GR',8,40),(2.6,54.6,'SD',11,40),(47.8,54.6,'SD',11,40),(49.4,54.6,'GR',9,40),(56.2,31.0,'SD',11,40),(56.2,32.6,'GR',8,40)):
    if dry(x,y): o(k,i,x,y,h,chk=False); PUT.append((x,y,1.1))
for nm,x,y,R,fl,lit in PL:
    L(x+1.2,y-1.0,30,190,.55); q_=(x+(R+.1)*.7,y-(R+.1)*.7); q_=q_ if not inhouse(*q_,.1) else (x+(R+.1)*.7,y+(R+.1)*.7); o('FE',14,*q_,62,chk=False)
# festival square: four stalls on the far sides look to the middle, four on the near sides to the lanes
TP=[(23.7,18.9),(30.9,19.4),(34.0,27.9),(27.9,34.0),(18.9,32.0),(18.9,23.7)]
for q,(x,y) in enumerate(TP): o('FE',12 if q%2 else 13,x,y,104); L(x,y,82,165,.5)
for k,i,fx,fy,m in(('MS',0,18.6,20.9,0),('MS',1,18.6,29.8,0),('MS',3,20.9,18.6,1),('MV',0,29.8,18.6,1),('MS',2,35.2,22.0,0),('MV',2,35.2,31.0,0),('MV',1,22.0,35.2,1),('MV',3,31.0,35.2,1)): stall(k,i,fx,fy,bool(m))
stall('MZ',2,35.95,25.95);stall('MZ',0,26.0,35.95);stall('MZ',1,16.1,16.1);stall('MZ',3,35.0,35.0)
o('FE',0,29.5,29.5,72); L(29.3,29.3,34,300,1.5)
o('FE',7,28.2,30.8,24,True);o('FE',7,30.9,28.3,24)
o('FE',4,31.9,26.0,46);o('FE',5,26.2,31.9,46);o('SF',13,32.3,30.4,42)
o('SF',7,31.6,23.2,136);o('FE',10,28.3,20.6,52);o('SF',10,31.7,20.9,74);o('SF',14,32.5,21.6,28)
o('SF',9,21.9,31.2,48);o('SF',8,24.9,31.2,30);o('SF',11,23.2,31.6,32);o('FE',11,33.2,32.2,44)
o('SF',0,26.2,20.0,92);o('SF',3,24.4,33.9,80)
# benches with a flower tub at each end, at the way along the near sides; pairs of tubs where the streets enter
for y in(17.6,27.6,32.6): o('SD',3,35.45,y,40);[o('SD',4,35.5,y+e,26,em=False) for e in(-.95,.95)]
for x in(17.6,27.9,32.6): o('SD',3,x,35.45,40,True);[o('SD',4,x+e,35.5,26,em=False) for e in(-.95,.95)]
for a in(23.4,26.4): o('SD',4,14.0,a,28,em=False,chk=False);o('SD',4,a,14.0,28,em=False,chk=False)
# lamps on both sides of the free way
for a in(17.1,23.2,26.6,32.2): 
    for x,y in((16.8,a),(a,16.8)):
        if all(math.hypot(x-p,y-q)>r_*.8 for p,q,r_ in PUT) and stream(x,y)>.8: o('SD',1,x,y,74); L(x+.25,y,56,165,.95)
o('AU',7,24,29.0,50);L(24,29,42,120,.6);o('AU',7,28.9,25.4,50);L(28.9,25.4,42,120,.6);o('AU',2,27.3,21.7,30)
for q in objs:
    if 'fc' in q: print('stall',q['src'],q['fc'],'door' if hides(*q['fc'],100) else '',round(door(*q['fc']),2),round(street(*q['fc']),2),round(stream(*q['fc']),2))
from crane import crane
CF=.2; ci,cdx,tip,rp=crane(G['AU'][1],150); ci=sc(ci,CF); CX,CY=25.0,22.75; bx=(cdx+(578-400)*652/440)*CF; by=352*652/440*CF
qx,qy=pos(CX,CY); X0,Y0=qx-bx,qy-by                                   # top left corner of the crane on the map
def place(im,left,top,key,kind,em=False):
    "puts a picture at a map pixel, sorted like something at depth key (x + y)"
    cx,b=left+im.width/2,top+im.height-2; d=(cx-ox)/32; objs.append(dict(im=im,x=(key+d)/2,y=(key-d)/2,k=kind,em=em,yp=b))
place(ci,X0,Y0,CX+CY,'l')
pf=sc(G['AU'][0],62/G['AU'][0].width); tx,ty=X0+tip[0]*CF,Y0+tip[1]*CF; pb=pos(HC[0],HC[1])[1]+30; pt=pb-pf.height; r1=sc(rp,CF); ln=int(pt-ty)+4
ri=Image.new('RGBA',(pf.width,pf.height+ln)); ri.alpha_composite(pf,(0,ln))
for z in range(0,ln,r1.height): ri.alpha_composite(r1.crop((0,0,r1.width,min(r1.height,ln-z))),(pf.width//2-r1.width//2,z))
place(ri,tx-pf.width/2,ty-1,CX+CY+.01,'l')
fs=.112
def ring(x0,y0,n,gap=()):
    st=1.33
    for q in range(n):
        for side in range(4):
            if (side,q) in gap: continue
            a,b=q*st,(q+1)*st; e=n*st
            k,x,y={0:(4,x0+(a+b)/2,y0),1:(4,x0+(a+b)/2,y0+e),2:(5,x0,y0+(a+b)/2),3:(5,x0+e,y0+(a+b)/2)}[side]
            im=sc(G['AU'][k],fs); objs.append(dict(im=im,x=x+.72,y=y+.72,k='z',em=False))
ring(HC[0]-2.68,HC[1]-2.68,4,gap=((2,2),(1,2),(0,1),(0,2)))
# arches where streets reach the square and the lanes
for x,y,m in((25.2,13.9,True),(13.9,27.3,False),(25.15,55.4,True),(55.4,25.35,False)): gate=abs(x-23.5)>13 or abs(y-23.5)>13; o('TB',(2 if gate else 0)+(0 if m else 1),x,y,150 if gate else 134,chk=False)
for x,y in BRV: bridge(x,y,1)
[bridge(x,y,0) for x,y in BRH]
o('KB',5,31.2,38.6,104,chk=False,em=False);o('KB',7,19.6,38.5,44,chk=False,em=False)
for x,y in((3.4,30.6),(9.9,36.6),(18.6,39.9),(27.4,38.3),(41.6,39.5),(12.6,31.3)): o('KB',6,x,y,44,chk=False,em=False)
# lamps along the streets
def along(ks,step,start=2.2):
    "points along every way: x, y, direction"
    for k_,P_ in LINES:
        if k_ not in ks: continue
        q_=start; acc=0; tot=sum(math.hypot(b[0]-a[0],b[1]-a[1]) for a,b in zip(P_,P_[1:]))
        for a,b in zip(P_,P_[1:]):
            l=math.hypot(b[0]-a[0],b[1]-a[1])
            while l>0 and q_<acc+l and q_<tot-.8:
                t_=(q_-acc)/l; yield a[0]+(b[0]-a[0])*t_,a[1]+(b[1]-a[1])*t_,(b[0]-a[0])/l,(b[1]-a[1])/l,k_; q_+=step
            acc+=l
side=1
for x0,y0,ux,uy,_ in along('m',4.4):
    for sd in(side,-side):
        x,y=x0-uy*1.3*sd,y0+ux*1.3*sd
        if street(x,y)>.12 and door(x,y)>.8 and stream(x,y)>.9 and not hides(x,y,74) and not inhouse(x,y,.1) and not porch(x,y) and not insq(x,y,.2) and dry(x,y) and all(math.hypot(x-p,y-q)>r_ for p,q,r_ in PUT):
            o('SD',1,x,y,74); L(x+.25,y,56,165,.95); break
    side=-side
# light at doors
for h in HS.values(): a,b=h['d']; L(a-.1,b-.1,34,120,.8)
# paddock at the stable
def fence(k,x,y,n,st=1.14):
    for q in range(n):
        a=x+(q*st if k==12 else 0); b=y+(q*st if k==13 else 0); im=sc(G['GR'][k],.116); objs.append(dict(im=im,x=a+(.57 if k==12 else 0)+.6,y=b+(.57 if k==13 else 0)+.6,k='z',em=False))
GF=65/G['GE'][0].width
def gfence(k,x,y):
    im=sc(G['GE'][k],GF*(1.18 if k in(2,3) else 1)); objs.append(dict(im=im,x=x+(1 if k==0 else 0)+.1,y=y+(1 if k else 0)+.1,k='z',em=False))
PX,PY,PS=40.0,-3.8,8
for q in range(0,PS,2): gfence(0,PX+q,PY); gfence(0,PX+q,PY+PS); gfence(1,PX+PS,PY+q); gfence(3 if q==6 else 1,PX,PY+q)
o('GE',4,46.7,-1.3,140,False,False,chk=False);o('GE',5,42.8,-1.8,88,chk=False);o('GE',6,46.5,1.7,44,chk=False);o('GE',7,41.95,.45,72,chk=False);o('GE',8,44.85,-.95,40,False,False,chk=False);o('GE',10,44.1,-3.0,50,chk=False);o('GE',11,41.5,2.5,66,chk=False);o('GR',14,47.45,.75,38,False,False,chk=False)
mon('wolf',44.4,-1.0,0,0);mon('wolf',43,3.4,1,0);mon('slime_blue',45.9,.9,0,0);mon('slime',42.2,-.9,0,0);mon('mushroom',47.0,-.6,0,0)
L(44,-1.2,40,170,.35);L(43,2.5,40,170,.35)
o('SD',7,39.4,3.0,44,chk=False);o('SD',6,38.9,4.9,34,chk=False)
PUT.append((44,0,5.4))
# pond garden in the left corner, mill at the river
o('F',0,0,0,1) if 0 else None
def ex(k,i,x,y,h,m=False,em=False,hh=0,r_=.8):
    im=(EX[k] if k in EX else F[k])[i]; im=sc(im,h/im.height); im=im.transpose(FL) if m else im
    d=dict(im=im,x=x,y=y,k='t',em=em)
    if hh: d['yp']=pos(x,y)[1]-hh
    objs.append(d); PUT.append((x,y,r_))
o('KB',5,4.5,31.8,96,chk=False,em=False)
o('GR',3,1.5,40.6,140);ex('d',1,1.3,45.3,140);o('KB',7,46.3,19.6,40,chk=False,em=False);o('KB',7,46.35,34.2,40,chk=False,em=False)
for y_ in(9.6,14.6,24.2,29.4,37.3): o('KB',6,46.5+(y_*7%1)*.4,y_,40,chk=False,em=False)
o('GR',1,46.1,41.6,112);o('GR',1,7.6,44.6-1.6,118) if 0 else None;o('SD',3,5.2,39.5-.9,38);o('SD',3,7.3,44.2,38,True);o('SF',13,8.3,46.0,42);o('SF',1,8.9,44.9,66);o('GR',9,3.4,46.6,38);o('GR',8,6.3,46.2,36);o('SF',5,2.4,39.0,88);o('FE',14,7.7,40.9,62);L(7.7,40.9,30,190,.55);o('SF',5,5.4,46.9,88)
for x,y,h in((2.2,41.4,40),(6.5,43.9,44),(3.0,44.8,38)): o('KB',6,x,y,h,chk=False,em=False)

# hill: rocks at the foot, pines on the terraces
for k,i,x,y,h,hh in(('st',9,-10.3,28.6,60,0),('st',11,.7,37.2,36,0),('st',15,1.0,34.9,26,0),('st',5,-.9,39.2,34,0),('sh',12,-3.4,39.8,42,0),('sh',7,-5.6,40.2,96,0),('a',12,-1.2,40.0,30,0)): ex(k,i,x,y,h,hh=hh)
for k,i,x,y,h in(('sh',7,-1.5,26.4,92),('sh',6,-1.6,28.3,76),('sh',7,-1.2,35.4,88),('sh',6,-3.2,37.3,84),('b',10,-1.4,33.6,24),('a',2,-.9,29.9,24),('sh',5,-1.4,34.6,18),('st',2,-5.2,37.6,22),('sh',4,-1.9,36.4,22),('sh',7,-7.0,37.4,80)): ex(k,i,x,y,h,hh=62)
for k,i,x,y,h in(('sh',7,-3.4,26.6,90),('sh',6,-3.1,28.0,70),('sh',7,-9.9,33.4,86),('sh',6,-4.0,34.6,74),('sh',12,-3.2,33.4,26),('c',12,-4.4,33.2,30),('c',12,-8.6,32.6,30),('sh',5,-5.6,35.0,18),('sh',3,-9.6,30.4,22),('a',2,-6.6,35.3,24)): ex(k,i,x,y,h,hh=118)
for k,i,x,y,h in(('st',11,-9.95,25.95,78),('st',9,-10.8,26.75,60),('st',15,-9.35,24.95,44),('sh',6,-10.7,28.0,58),('sh',7,-8.1,25.2,66),('sh',5,-8.0,26.0,16)):
    if (k,i)==('st',11): SPRING=len(objs)
    ex(k,i,x,y,h,hh=196)
SPRING=objs[SPRING]
# --- festival on the lanes away from the centre
BOW=sc(G['LE'][12],15/G['LE'][12].height); WRE=sc(G['LE'][13],18/G['LE'][13].height)
def deco_lamp(n,x,y,h):
    im=objs[-1]['im'].copy(); q=(WRE,BOW)[n%2]; c=int(im.width*.17); im2=Image.new('RGBA',(im.width+16,im.height)); im2.alpha_composite(im,(8,0)); im2.alpha_composite(q,(max(0,8+c-q.width//2),int(im.height*.40))); objs[-1]['im']=im2
fn_=0; LAMPS=[]
sd_=1
for x0,y0,ux,uy,_ in along('ls',5.4,1.8):
    for sd in(sd_,-sd_):
        x,y=x0-uy*1.12*sd,y0+ux*1.12*sd
        if street(x,y)>.1 and door(x,y)>.75 and stream(x,y)>.8 and not hides(x,y,74) and not inhouse(x,y,.1) and not porch(x,y) and not insq(x,y,.2) and dry(x,y) and not inhill(x,y,74) and all(math.hypot(x-p,y-q)>max(r_,.9) for p,q,r_ in PUT):
            o('SD',1,x,y,74); deco_lamp(fn_,x,y,74); fn_+=1; LAMPS.append((x,y)); L(x+.25,y,56,165,.95); break
    sd_=-sd_
FEST=[('SF',5,84),('SF',1,64),('FE',15,84),('SF',4,84),('SF',1,64)]
nf=0; nb=0
def fits(x,y,h,r_=.8): return dry(x,y) and not inhill(x,y,h) and not porch(x,y) and street(x,y)>.12 and door(x,y)>.8 and stream(x,y)>1.0 and not hides(x,y,h*.7) and not inhouse(x,y,.25) and not insq(x,y,.6) and all(math.hypot(x-p,y-q)>max(q_,.8)+r_*.55 for p,q,q_ in PUT)
def bench(x,y,ax): o('SD',3,x,y,40,ax,chk=False); [o('SD',4,x+(e if ax else 0),y+(0 if ax else e),26,em=False,chk=False) for e in(-.95,.95)]
lastb=-9
for n_,(x0,y0,ux,uy,_) in enumerate(along('ml',.8,3)):
    if n_-lastb<11: continue
    ax=abs(ux)>.5; x,y=(x0,y0-1.35) if ax else (x0-1.35,y0)
    if fits(x,y,40,1.0) and street(x+(.95 if ax else 0),y+(0 if ax else .95))>.05 and street(x-(.95 if ax else 0),y-(0 if ax else .95))>.05: bench(x,y,ax); nb+=1; lastb=n_
sd=1
for x0,y0,ux,uy,_ in along('ml',4.6,2.6):
    for s_ in(sd,-sd):
        x,y=x0-uy*1.42*s_,y0+ux*1.42*s_; kk,i,h=FEST[nf%len(FEST)]
        if fits(x,y,h) and all(street(x+e*(abs(ux)>.5),y+e*(abs(ux)<=.5))>.05 for e in(-1.2,-.6,.6,1.2)): o(kk,i,x,y,h,abs(ux)>.5 and (kk,i)!=('SF',1),(kk,i)==('SF',4),chk=False); nf+=1; break
    sd=-sd
print('benches',nb)
print('festival pieces',nf,'lane lamps',fn_)
# flower tubs beside the doors
rd=random.Random(3)
for n_,h in HS.items():
    if 'big' in h: continue
    a,b=h['d']; e=(.75,-.15) if not h['right'] else (-.15,.75)
    for sg_ in (1,-1):
        x,y=a+(e[0] if not h['right'] else -.1)*sg_*(1 if not h['right'] else 0)+(.18 if h['right'] else 0),b+(e[1] if h['right'] else 0)*sg_+(.18 if not h['right'] else 0)
        if inhouse(x,y,.02) or stream(x,y)<.7 or any(math.hypot(x-p,y-q)<.6 for p,q,r_ in PUT) or n_=='mill': continue
        q=('SD',4,24)
        if q[0]=='SD': o(*q[:2],x,y,q[2],False,False,chk=False)
        else: ex(*q[:2],x,y,q[2],r_=.4)

# gardens: trees and small green fill the free grass, never on a path and never in front of a door
rg=random.Random(21); F['g']=G['GR']; TREES=[('g',0,124),('g',1,122),('g',3,146),('d',4,140),('d',5,140),('d',1,146),('g',2,130),('a',7,130),('d',0,140),('b',16,130)]
SMALL=[('b',8,32),('a',2,30),('c',16,34),('b',13,30),('b',7,18),('c',14,24),('c',9,24),('b',10,26),('b',0,20),('c',6,20),('c',4,18),('a',19-9,28),('b',1,16)]
def free(x,y,pad): return dry(x,y) and not inhill(x,y,110) and y>-2.4-.3*pad and street(x,y)>pad and door(x,y)>.55+pad and stream(x,y)>.75+pad*.4 and not inhouse(x,y,.25+pad*.3) and not insq(x,y,.2+pad) and not porch(x,y) and not(38<x<48.8 and y<5.2) and not(pad>.3 and 5<x<10.5 and 26.5<y<33)
nT=0; TRP=[]
def atwall(x,y): return any(a-.9<x<b+.9 and c-.9<y<d+.9 for h in HS.values() for a,b,c,d in h['box'])
def home_(x,y): return atwall(x,y) or stream(x,y)<1.5 or any(math.hypot(x-a,y-b)<1.25 for a,b in TRP) or x<-4.5 or y<-1 or x>53.6 or y>53.6
for _ in range(9000):
    x,y=rg.uniform(-9,58),rg.uniform(-3,58); k,i,h=rg.choice(TREES); h*=rg.uniform(.88,1.05)
    if free(x,y,.45) and not hides(x,y,h*.93) and all(math.hypot(x-p,y-q)>max(r_,1.0)+1.0 for p,q,r_ in PUT):
        im=F[k][i]; add(sc(im,h/im.height),x,y,'t',em=False); PUT.append((x,y,1.35)); TRP.append((x,y)); nT+=1
nS=0
for _ in range(10000):
    x,y=rg.uniform(-9,58),rg.uniform(-3,58); k,i,h=rg.choice(SMALL)
    if free(x,y,.18) and home_(x,y) and all(math.hypot(x-p,y-q)>min(r_,1.35)*.62+.35 for p,q,r_ in PUT):
        im=F[k][i]; add(sc(im,h/im.height),x,y,'t',em=False); PUT.append((x,y,.6)); nS+=1
# more flowers in the free grass, then the forest
FLO=[('c',16,28),('c',16,24),('a',17,26),('sh',5,20),('c',14,24),('b',7,18),('c',6,18)]
for _ in range(7000):
    x,y=rg.uniform(-9,58),rg.uniform(-3,58); k,i,h=rg.choice(FLO)
    if free(x,y,.12) and home_(x,y) and all(math.hypot(x-p,y-q)>min(r_,1.2)*.5+.3 for p,q,r_ in PUT):
        im=(EX[k] if k in EX else F[k])[i]; add(sc(im,h/im.height),x,y,'t',em=False); PUT.append((x,y,.5)); nS+=1
FT=[('sh',6,128),('sh',7,138),('sh',7,150),('d',4,140),('d',5,144),('b',23,120),('c',17,122),('a',9,132),('sh',6,140),('d',0,130)]
FS=[('b',2,20),('b',9,24),('c',4,18),('a',3,22),('lo',3,34),('lo',0,30),('st',4,26),('a',10,30),('b',6,18),('b',8,28),('sh',3,22),('lo',7,34),('a',2,24)]
def fland(x,y):
    if street(x,y)<.3 or door(x,y)<.6 or inhouse(x,y,.3) or hides(x,y,110): return False
    a,b=pos(x,y); a,b=int(a),int(b); return 6<a<W-6 and 0<b<H and land[b,a] and land[min(H-1,b+8),a] and FOREST[b,a]>.35
fT=0
for _ in range(9000):
    x,y=rg.uniform(-9,46),rg.uniform(-12,-1); k,i,h=rg.choice(FT); h*=rg.uniform(.85,1.12)
    if fland(x,y) and stream(x,y)>.95 and not(39.2<x<48.9 and -4.6<y<5.2) and all(math.hypot(x-p,y-q)>(.95 if r_==.95 else r_+.5) for p,q,r_ in PUT) and not (x>38.5 and -5.2<y<5.5) and not (abs((x-y)-(pos(44,0)[0]-ox)/32)<8.5 and x+y>44 and x+y-h*.93/16<51.5):
        im=(EX[k] if k in EX else F[k])[i]; add(sc(im,h/im.height),x,y,'t',em=False); PUT.append((x,y,.95)); fT+=1
for _ in range(2500):
    x,y=rg.uniform(-9,46),rg.uniform(-12,-1); k,i,h=rg.choice(FS)
    if fland(x,y) and stream(x,y)>.8 and all(math.hypot(x-p,y-q)>.62 if r_<1 else math.hypot(x-p,y-q)>r_+.2 for p,q,r_ in PUT):
        im=(EX[k] if k in EX else F[k])[i]; add(sc(im,h/im.height),x,y,'t',em=False); PUT.append((x,y,.5))
print('forest',fT); print('trees',nT,'small',nS,'warn',warn)
# people
A_=Image.open(ROOT+'assets/sprites/custom/ai_warrior_aron_battle.png').convert('RGBA').crop((0,0,96,64)); A_=A_.crop(A_.getbbox())
for x,y in((29,28),(16.0,21.0),(28,16.0),(24.8,37.4),(36.8,20.4),(14.8,19),(13.0,29.6),(19.6,12.8),(6.2,18),(25,7.8),(40.6,LB),(LD,30.6),(30,LD),(LE,26),(12,LD)): add(A_,x,y,'f',False)
def rope(A,B_,kind,n,sag,z):
    (x0,y0),(x1,y1)=sorted((A,B_)); X=min(x0,x1)-14; Y=min(y0,y1)-26; w=int(abs(x1-x0)+28); h=int(abs(y1-y0)+sag+46); im=Image.new('RGBA',(w,h)); d=ImageDraw.Draw(im)
    f=lambda u:(x0+(x1-x0)*u-X,y0+(y1-y0)*u+sag*4*u*(1-u)-Y)
    if kind=='w':
        for k in range(61):
            a,b=map(round,f(k/60)); d.rectangle((a-2,b-1,a+1,b+2),fill=(62,116,48,255) if k%2 else (92,150,60,255))
            if k%3==1: d.rectangle((a-1,b,a+1,b+2),fill=[(236,92,92,255),(250,214,90,255),(244,244,250,255),(120,150,240,255)][k//3%4])
    else: d.line([f(k/30) for k in range(31)],fill=(74,56,44,255),width=1)
    for k in range(n):
        a,b=map(round,f((k+.7)/(n+.4)))
        if kind=='b' or kind=='m' and k%2==0: q=BAL[k%4 if kind=='b' else k//2%4]; im.alpha_composite(q,(max(0,a-q.width//2),max(0,b-q.height+1)))
        elif kind in'pm': q=PEN[k%4]; im.alpha_composite(q,(max(0,a-q.width//2),max(0,b-2)))
        elif kind=='w':
            q=WRE if k%2==0 else BOW; im.alpha_composite(q,(max(0,a-q.width//2),max(0,b-3)))
        else: q=LAN[k%3]; im.alpha_composite(q,(max(0,a-q.width//2),max(0,b-2)))
    u=(X+w/2-ox)/32; v=(Y+h-2-oy)/16; objs.append(dict(im=im,x=(u+v)/2,y=(v-u)/2,k='s',em=kind=='l',z=z))
    if kind=='l': u=((x0+x1)/2-ox)/32; v=((y0+y1)/2+70-oy)/16; L((u+v)/2,(v-u)/2,60,130,.6)
def eave(n,side):
    h=HS[n]; bx,by=pos(h['x'],h['y']); im=h['im']; al=np.asarray(im)[...,3]>0; xs_=np.nonzero(al.any(0))[0]; col=int(xs_[0]+(xs_[-1]-xs_[0])*(.05 if side<0 else .95)); ys=np.nonzero(al[:,col])[0]; return (bx-im.width/2+col, by-im.height+2+ys.min()+6)
LR=[]
for a_,b_ in zip(range(len(HOME)),range(1,len(HOME))):
    (_,x,y,t),(_,u,v,w_)=HOME[a_],HOME[b_]
    if t==w_ and ((t=='x' and abs(x-u)<1.8 and 3<abs(y-v)<5.4) or (t=='y' and abs(y-v)<1.8 and 3<abs(x-u)<5.4)): LR.append((f'h{a_}',f'h{b_}') if pos(x,y)[0]<pos(u,v)[0] else (f'h{b_}',f'h{a_}'))
for n_,(a,b,kind,n) in enumerate([('h1','h0','w',5)]+[(a,b,'bwplwp'[q%6],[9,5,7,6,5,8][q%6]) for q,(a,b) in enumerate(LR) if a!='h1']):
    A,B_=(eave(a,1),eave(b,-1)); d_=abs(A[0]-B_[0])
    if d_>12: rope(A,B_,kind,max(3,min(n,int(d_/19))),8+d_*.07,max(HS[a]['x']+HS[a]['y'],HS[b]['x']+HS[b]['y'])+.3)
print('ropes between houses',len(LR))
# garlands along the front of the big houses (pixels of the uncut picture)
for n_,p,q,kind,n in(('Gasthaus',(194,247),(322,186),'w',5),('Bücherei',(3,207),(131,274),'w',5),('Handwerkerhof',(160,263),(262,212),'p',6)):
    h=HS[n_]; X_=pos(h['x'],h['y'])[0]-h['im'].width/2; Y_=pos(h['x'],h['y'])[1]-h['im'].height+2; e=[(X_+(h['im'].width-1-(u+h['shift']) if h['im'] is not None and not h['right'] else u+h['shift']),Y_+v) for u,v in(p,q)]
    rope(e[0],e[1],kind,n,7,h['x']+h['y']+.05)
# lines across the outer lanes: from a house to a post on the other side
post=G['FE'][15].crop((0,0,int(G['FE'][15].width*.085),G['FE'][15].height)); post=post.crop(post.getbbox()); post=sc(post,82/post.height)
KI=['b','w','p','l','w','b','p']; nl=0
for n_,h in HS.items():
    if n_[0]!='h' or not n_[1:].isdigit() or int(n_[1:])%5 in(1,3): continue
    a,b=h['d']; e=near((a,b),h['right']); v_=(1.25*(1 if h['right'] else 0),1.25*(0 if h['right'] else 1))
    for dl in(1.5,-1.5,2.1,-2.1):
        x,y=e[0]+v_[0]+(0 if h['right'] else dl),e[1]+v_[1]+(dl if h['right'] else 0)
        if not dry(x,y) or insq(x,y,.2) or street(x,y)<.1 or door(x,y)<.7 or stream(x,y)<.75 or inhouse(x,y,.1) or porch(x,y) or any(math.hypot(x-p,y-q)<.55 for p,q,r_ in PUT if r_<3): continue
        sd=1 if (pos(x,y)[0]>pos(h['x'],h['y'])[0]) else -1; E=eave(n_,sd); P_=(pos(x,y)[0],pos(x,y)[1]-78)
        if abs(E[0]-P_[0])<30: continue
        add(post,x,y,'o',False); PUT.append((x,y,.6)); k_=KI[nl%7]; rope(E,P_,k_,max(3,int(abs(E[0]-P_[0])/(20 if k_!='w' else 34))),9,max(h['x']+h['y'],x+y)+.3); nl+=1; break
nz_=0
for p,q in zip(LAMPS[:-1],LAMPS[1:]):
    d_=math.hypot(p[0]-q[0],p[1]-q[1])
    if d_>7 or inhouse((p[0]+q[0])/2,(p[1]+q[1])/2,.1) or stream((p[0]+q[0])/2,(p[1]+q[1])/2)<.2: continue
    k_=['b','w','p','b','l','p'][nz_%6]; P1,P2=[(pos(z[0],z[1])[0],pos(z[0],z[1])[1]-70) for z in(p,q)]; ln_=abs(P1[0]-P2[0]); rope(P1,P2,k_,max(3,int(ln_/(22 if k_!='w' else 36))),14,max(p[0]+p[1],q[0]+q[1])+.3); nz_+=1
print('lines across',nl,'lamp to lamp',nz_)
top=lambda x,y:(pos(x,y)[0],pos(x,y)[1]-92)
for a,b,kind,n in((TP[0],TP[1],'m',13),(TP[1],TP[2],'b',11),(TP[3],TP[4],'b',11)): rope(top(*a),top(*b),kind,n,20,max(sum(a),sum(b))+.3)
# small things that ended up on the picture of a house, or are mostly hidden, go away
def box_(q): px,py=pos(q['x'],q['y']); py=q.get('yp',py); return round(px-q['im'].width/2),round(py-q['im'].height+2)
_h=[(h,)+box_(h)+(np.asarray(h['im'])[...,3]>0,) for h in objs if h['k']=='h']; gone=[]; FEST_={(k,i) for k,i,h in FEST}
for q in list(objs):
    if q['k'] not in 'ot' or q.get('yp') is not None or (q.get('src') or ('',0))[0] in('TB','SI','MS','MV','MZ'): continue
    X,Y=box_(q); a=np.asarray(q['im'])[...,3]>0; w=a.shape[1]; foot=a[-8:]; bad=0; cov=0; hid=np.zeros_like(a)
    for h,hx,hy,ha in _h:
        x0,x1,y0,y1=max(X,hx),min(X+w,hx+ha.shape[1]),max(Y,hy),min(Y+a.shape[0],hy+ha.shape[0])
        if x1<=x0 or y1<=y0: continue
        c=ha[y0-hy:y1-hy,x0-hx:x1-hx]; m=np.zeros_like(a); m[y0-Y:y1-Y,x0-X:x1-X]=c
        fr_=q['x']>=h['x']-.15 or q['y']>=h['y']-.15   # beside or in front of the wall, even if the corner of the house reaches further
        if not fr_: hid|=m; continue
        cov=max(cov,(m&a).sum()/a.sum()); q['zs']=max(q.get('zs',0),h['x']+h['y']+.01); bad=max(bad,(m[-8:]&foot).sum()/max(foot.sum(),1))
    tub=q['im'].height<=26
    if (bad>.15 and not tub) or (hid&a).sum()/a.sum()>.72 or (q.get('src')==('SF',14) and cov>.05) or (cov>.3 and (q['k']=='t' and a.shape[0]>70 or a.shape[0]>26 and (q.get('src') or ('',0)) in FEST_)): gone.append((q.get('src'),q['k'],round(q['x'],1),round(q['y'],1),q['im'].height,round(float(bad),2),round(float((hid&a).sum()/a.sum()),2))); objs.remove(q)
print('gone',len(gone),[g for g in gone if g[5]>0])
objs.sort(key=lambda q:q.get('z',max(q['x']+q['y'],q.get('zs',0))))
def paste_affine(im,bx,by,kx,ky,sh,box):
    """silhouette laid on the ground: a pixel v above the base goes to base + v*(kx,ky)"""
    x0,y0,w,h=box; a=im.split()[3].point(lambda v:255 if v else 0)
    if abs(ky)<.12: ky=.12 if ky>=0 else -.12
    cx=im.width/2; bh=im.height
    # out(x,y): v=(y+y0-by)/ky ; u=(x+x0-bx)-v*kx
    return a.transform((w,h),Image.AFFINE,(1,-kx/ky,(x0-bx)+cx-(y0-by)*kx/ky, 0,-1/ky,bh-(y0-by)/ky-1),Image.BILINEAR)
# --- what stands on the ground: front line, footprint, open rooms and sellers
topx=lambda px,py:((((px-ox)/32)+((py-oy)/16))/2,(((py-oy)/16)-((px-ox)/32))/2)
SLIM={('SF',0),('SF',1),('SF',6),('SF',7),('SD',1),('SD',14),('GR',0),('GR',1),('GR',2),('GR',3),('FE',12),('FE',13),('FE',14)}   # a post or trunk with something wide on top
# open rooms in pixels of the source picture: what can be seen inside, the line where the back wall stands (None = dark, one fades out)
OPEN={('GE',4):dict(see=[[(240,304),(350,244),(458,188),(458,402),(470,425),(240,528)],[(60,232),(200,304),(200,412),(60,342)]],back=(295,312)),
 ('GE',5):dict(see=[[(296,168),(330,150),(355,155),(362,180),(360,232),(386,258),(386,270),(278,322),(272,300),(272,205)]],gate=(332,293)),
 ('GE',7):dict(see=[[(330,200),(365,165),(420,160),(452,195),(455,250),(430,290),(385,318),(345,300),(325,250)]],gate=(392,318))}
def front(im):
    "row of the ground below every column: the lowest pixels, joined by lines along the tile edges"
    a=np.asarray(im)[...,3]>0; h,w=a.shape; b=np.where(a.any(0),h-1-np.argmax(a[::-1],0),-999).astype(np.float32); c=np.arange(w)
    return b,np.max(b[None]-.5*np.abs(c[:,None]-c[None]),1)
def corner(q):
    "upper left pixel on the map, front corner and size of the footprint in tiles"
    im=q['im']; px,py=pos(q['x'],q['y']); X,Y=round(px-im.width/2),round(py-im.height+2); b,E=front(im); t_=np.nonzero(b>=E-4)[0]; c=int(np.median(np.nonzero(E==E.max())[0]))
    fx,fy=topx(X+c,Y+float(E.max())); return X,Y,fx,fy,(c-t_.min())/32,(t_.max()-c)/32
def solid(q): return q['k'] in('o','z') and q.get('src') and q['src'] not in SLIM and q['src'][0] in('MK','MS','MV','GE','SF','SD','FE','GR')
SELL={(k,n):None for k in('MS','MV') for n in range(4)}; SELL|={('MK',n):None for n in(0,1,2,3,4,5,6,7)}; SELL.update({('SF',0):'balloons',('SF',3):'balloons',('SF',12):None})
ground=np.asarray(S.convert('RGB')).astype(np.float32)
def base(o): px,py=pos(o['x'],o['y']); py=o.get('yp',py); return px,py-(24 if o['k']=='h' else 3)
def sunshadow(st=.36):
    """The sun stands in the upper left, every shadow falls the same way (down the x axis). It starts at the line where a
    thing touches the ground and is short: house 28 px, others by their height up to 15 px. Trees add a round one below the crown."""
    sh=np.zeros((H,W),np.float32)
    def sweep(q,lift,far):
        X,Y=round(q['px']-q['im'].width/2),round(q['py']-q['im'].height+2); a=np.asarray(q['im'])[...,3]>0; h,w=a.shape; b,E=front(q['im'])
        rows=np.arange(h)[:,None]; band=a&(rows>b[None]-7)&(b>=E-lift)[None]; ys,xs=np.nonzero(band)
        for t in range(0,far+1): 
            y_,x_=ys+Y+t//2,xs+X+t; ok_=(y_>=0)&(y_<H)&(x_>=0)&(x_<W); sh[y_[ok_],x_[ok_]]=1
    for o in objs:
        if o['k'] in 'lsb': continue
        px,py=pos(o['x'],o['y']); py=o.get('yp',py); im=o['im']; q=dict(im=im,px=px,py=py); h=im.height
        if o['k']=='h': sweep(q,46,28); continue
        tree=(o['k']=='t' and h>70) or o.get('src') in TREE_; far=int(min(15,3+h*.12)); sweep(q,4 if tree or o.get('src') in SLIM else 12,far)
        if tree:
            rx=min(im.width*.40,46); ry=rx/2; cx,cy=px+rx*.28,py-1; y0,y1,x0,x1=max(0,int(cy-ry-1)),min(H,int(cy+ry+2)),max(0,int(cx-rx-1)),min(W,int(cx+rx+2))
            if y1>y0 and x1>x0: e=((xx[y0:y1,x0:x1]-cx)/rx)**2+((yy[y0:y1,x0:x1]-cy)/ry)**2<1; sh[y0:y1,x0:x1][e]=np.maximum(sh[y0:y1,x0:x1][e],.72)
    sh=np.asarray(Image.fromarray((sh*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.1)),np.float32)/255
    sh*=nd.binary_dilation(LANDV,iterations=1); return 1-sh[...,None]*st*np.array([1,.94,.78],np.float32)
TREE_={('GR',0),('GR',1),('GR',2),('GR',3),('SD',14)}
FLM={}; FLAMES=[]
def flame_of(o_):
    "mask of the burning pixels of a fire, torch or torch pole"
    k=o_.get('src'); 
    if k not in(('FE',0),('FE',12),('FE',13),('FE',14),('AU',7)): return None
    a=np.asarray(o_['im']).astype(int); h,w=a.shape[:2]; r_,g_,b_=a[...,0],a[...,1],a[...,2]
    lim={('FE',0):.60,('FE',14):.33,('AU',7):.34,('FE',12):.30,('FE',13):.30}[k]
    m=(a[...,3]>0)&(r_>190)&(g_>62)&(r_-b_>84)&(np.arange(h)[:,None]<h*lim); lb_,n_l=nd.label(m,np.ones((3,3)))
    for q_ in range(1,n_l+1):
        z_=lb_==q_
        if (r_[z_].max()<236) or (r_-b_)[z_].max()<130: m[z_]=False
    if k!=('FE',0): return nd.binary_dilation(m,iterations=1)&(a[...,3]>0)&(r_>90)&(r_-b_>30)&(np.arange(h)[:,None]<h*lim)
    return m
a_=np.asarray(SPRING['im']).copy(); sw=a_.shape[1]//2-16; SPX=[]
for c_ in range(-3,4):
    for r_ in range(int(a_.shape[0]*.56)+abs(c_)//2,a_.shape[0]-3+(4-abs(c_))//2):
        if r_<a_.shape[0] and a_[r_,sw+c_,3]:
            z_=(c_*7+r_)%9; a_[r_,sw+c_,:3]=(196,232,244) if z_<2 else (72,164,204) if abs(c_)<3 else (52,120,160); SPX.append((r_,sw+c_))
SPRING['im']=Image.fromarray(a_)
def compose(night,name,fl=None):
    yy,xx=np.mgrid[0:H,0:W].astype(np.float32)
    amb=np.array([.33,.37,.60],np.float32) if night else np.array([1,1,1],np.float32)
    warm=np.array([1.0,.66,.34],np.float32)
    if not night: base_img=ground*sunshadow()
    else:
        lm=np.zeros((H,W,1),np.float32)
        for n,(lx,ly,z,r,p) in enumerate(lights):
            cx,cy=pos(lx,ly); x0,x1,y0,y1=int(max(0,cx-r)),int(min(W,cx+r)),int(max(0,cy-r/2)),int(min(H,cy+r/2))
            q=np.hypot((xx[y0:y1,x0:x1]-cx)/r,(yy[y0:y1,x0:x1]-cy)/r*2); f=np.clip(1-q,0,1)**1.5*p*(fl[n] if fl else 1)
            lm[y0:y1,x0:x1,0]+=f
        base_img=ground*(amb+np.minimum(lm,1.5)*warm*1.05)*sunshadow(.42)
    out=base_img; glow=np.zeros((H,W,3),np.float32)
    for o in objs:
        im=o['im']; px,py=pos(o['x'],o['y']); py=o.get('yp',py); X,Y=round(px-im.width/2),round(py-im.height+2)
        a=np.asarray(im); xa,ya=max(0,-X),max(0,-Y); a=a[ya:,xa:][:H-max(0,Y),:W-max(0,X)]; X,Y=max(0,X),max(0,Y); h,w=a.shape[:2]
        c=a[...,:3].astype(np.float32); m=a[...,3]>0
        if night:
            l=np.zeros((h,w,1),np.float32); X2,Y2=xx[Y:Y+h,X:X+w],yy[Y:Y+h,X:X+w]
            for n,(lx,ly,z,r,p) in enumerate(lights):
                cx,cy=pos(lx,ly); cy-=z*.6
                if X-r>cx or X+w+r<cx or Y-r>cy or Y+h+r<cy: continue
                f=np.clip(1-np.hypot(X2-cx,(Y2-cy)*1.1)/r,0,1)**1.5*p*(fl[n] if fl else 1)
                front=(o['x']+o['y'])-(lx+ly) if o['k']!='s' else 0; l[...,0]+=f*(1 if front<.3 else .4)
            c2=c*(amb+np.minimum(l,1.4)*warm*1.1)
            if o['em']:
                e=((c[...,2]>235)&(c[...,0]<160))&m if o['em']=='blue' else (c[...,0]>225)&(c[...,1]>135)&(c[...,2]<170)&(c[...,0]-c[...,2]>90)&m; c2[e]=c[e]*1.05; g=glow[Y:Y+h,X:X+w]; g[e]=c[e]
                hid=m&~e; g[hid]=0
            else: glow[Y:Y+h,X:X+w][m]=0
            c=c2
        out[Y:Y+h,X:X+w][m]=c[m]
    if night:
        g=Image.fromarray(np.clip(glow,0,255).astype(np.uint8)); b=np.asarray(g.filter(ImageFilter.GaussianBlur(9)),np.float32)*.9+np.asarray(g.resize((W//4,H//4)).filter(ImageFilter.GaussianBlur(7)).resize((W,H)),np.float32)*.7
        out=out+b*np.array([1,.8,.5],np.float32)
    r=Image.fromarray(np.clip(out,0,255).astype(np.uint8)); 
    if name: r.save(name)
    return r

# ---------- yellow markers and the quick list (draft of the interface)
SYM=dict(
Taverne=["..........",".######...",".#....###.",".#.##.#.#.",".#.##.#.#.",".#.##.###.",".#....#...",".######...","..........",".........."],
Gilde=["..#.......","..######..","..#######.","..######..","..####....","..#.......","..#.......","..#.......",".###......",".........."],
Laden=["...####...","....##....","...####...","..######..",".###..###.",".##.####..",".###..###.",".####.##..","..######..",".........."],
Kräuterhaus=["......###.","...######.","..#####.#.",".####.###.",".###.####.",".##.####..",".#.####...",".#........","#.........",".........."],
Schmiede=["...####...","..#######.","..#######.","...####...","....##....","....##....","....##....","....##....","....##....",".........."],
Bibliothek=[".###..###.","#...##...#","#.#.##.#.#","#...##...#","#.#.##.#.#","#...##...#",".###..###.","....##....","..........",".........."],
Heilhaus=["...####...","...####...","...####...","##########","##########","##########","...####...","...####...","...####...",".........."],
Nähstube=[".........#","........#.",".......##.","......##..",".....##...","..#.##....",".#.##.....",".#..#.....","..##......",".........."],
Werkstatt=["....##....",".#.####.#.","..######..",".###..###.","###....###","###....###",".###..###.","..######..",".#.####.#.","....##...."],
Gerberei=["##..##..##",".########.","..######..","..######..",".########.",".########.","..######..",".###..###.","##......##",".........."],
Stall=["..##..##..","..##..##..","##......##","##.####.##","..######..",".########.",".########.","..##..##..","..........",".........."],
Loch=["....##....","....##....","....##....","....##....",".########.","..######..","...####...","....##....","..........",".........."])
def badge(n,s=3):
    z=10*s+16; im=Image.new('RGBA',(z,z+9)); d=ImageDraw.Draw(im); d.polygon([(z//2-8,z-4),(z//2+8,z-4),(z//2,z+8)],fill=(92,58,18,255)); d.ellipse((0,0,z-1,z-1),fill=(92,58,18,255)); d.ellipse((3,3,z-4,z-4),fill=(255,206,58,255)); d.arc((5,5,z-6,z-6),180,320,fill=(255,240,160,255),width=3); d.polygon([(z//2-5,z-5),(z//2+5,z-5),(z//2,z+4)],fill=(255,206,58,255))
    for r_,row in enumerate(SYM[n]):
        for c_,q in enumerate(row):
            if q=='#': d.rectangle((8+c_*s,8+r_*s,8+c_*s+s-1,8+r_*s+s-1),fill=(74,44,14,255))
    return im
def markers(r):
    r=r.convert('RGBA')
    for n in SYM:
        if n=='Loch': x,y=pos(23,23); y-=70
        else: h=HS[n]; x,y=pos(h['x'],h['y']); y=y-h['im'].height*.80
        b=badge(n); r.alpha_composite(b,(round(x-b.width/2),round(y-b.height)))
    return r.convert('RGB')

if __name__=='__main__':
    a=sys.argv[1]
    if a in('tag','abend'): compose(a!='tag',WORK+f'{a}.png')
    else:
        K=16; w=[o for o in objs if o['k']=='f'][1]
        w=min((o for o in objs if o['k']=='f'),key=lambda o:abs(o['x']-12.6)+abs(o['y']-18.2))
        for k in range(K):
            if k%4!=int(a): continue
            u=k/K*math.tau
            fl=[1+.10*math.sin(u*(2+n%3)+n*1.7)+.07*math.sin(u*(5+n%2)+n) for n in range(len(lights))]
            v=(1-math.cos(u))/2; w['x'],w['y']=11.2+3.2*v,17.9+.9*v
            objs.sort(key=lambda q:q['x']+q['y'])
            cx,cy=pos(11.8,19.6); compose(True,None,fl).crop((int(cx-300),int(cy-190),int(cx+300),int(cy+190))).save(WORK+f'fr{k:02d}.png')
