"""Writes the pictures and numbers of the town into WORK/bake. PART = day | evening | market | map (SHELL_ = 1, 2, 3: depth of the
market at that stage). build.py calls all parts, togame.py puts the result into the game."""
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
import json
HERE=os.path.dirname(os.path.abspath(__file__))+os.sep
exec(open(HERE+'town.py',encoding='utf-8').read().split("if __name__=='__main__':")[0])
ARCH={sc(G['TB'][n],z/G['TB'][n].height).size:n for n,z in((0,134),(1,134),(2,150),(3,150))}
# the new stalls: what stands at the back (preview pixels) never hides anybody in front of it; tables and carpets below
# a roof have their own front line (two points at the ground)
FAR={k:[[(535,400),(585,400),(585,560),(535,560)]] for k in('MS','MV')}
LOW={('MZ',1):([[(1105-966,690),(1250-966,555),(1430-966,555),(1430-966,700),(1215-966,806),(1120-966,770)],[(1468-966,555),(1545-966,555),(1545-966,660),(1468-966,690)]],(246,802),(550,655)),
     ('MZ',3):([[(1105-966,730),(1190-966,590),(1430-966,560),(1430-966,760),(1270-966,820),(1150-966,790)],[(1467-966,580),(1600-966,630),(1600-966,650),(1467-966,730)]],(304,816),(630,642))}
SEAT=lambda q:(q['fc'][0]-(1.1 if q['m'] else .48),q['fc'][1]-(.48 if q['m'] else 1.1))   # where the seller stands
OUT=BAKE
what=os.environ['PART']
# the big houses. Points as seen in the picture of grid.py (Z = 1 px of the house = 2.34 there), px() turns them into house pixels
def px_(k,X,Y):
    if k=='market_court': return X,Y
    n=['inn','library_garden','market_hall','craft_yard'].index(k); return (X*1.28-15-1000*(n%2))/3,(Y*1.28-5-1280*(n//2))/3
# planes: what is seen inside or beside an open part belongs to the wall behind (x = depth in the house plan, or y)
_up=lambda P:[(u,v+47) for u,v in P]
_L=[('x',.5,_up([(14,128),(62,172),(62,232),(50,216),(14,205)])),('x',.5,_up([(72,172),(126,146),(126,203),(95,203),(72,216)])),('x',.5,_up([(136,146),(187,118),(187,172),(182,176),(182,140),(160,140),(160,180),(136,190)]))]
SHELL=int(os.environ.get('SHELL_','1'))
COURT=_L+([('x',.5,_up([(199,112),(233,92),(233,140),(220,140),(199,156)])),('y',.5,_up([(233,92),(256,106),(256,140),(233,138)])),('y',.5,_up([(265,112),(318,134),(318,178),(300,168),(265,150)])),('y',.5,_up([(328,134),(374,100),(374,166),(328,176)]))] if SHELL<3 else [('y',1.75,[(199,180),(254,205),(254,235),(199,208)]),('y',1.75,[(262,205),(318,235),(318,266),(262,238)]),('y',1.75,[(328,217),(376,173),(376,250),(340,261),(328,277)])])
PLANE=dict(market_court=COURT,
 inn=[('x',2.95,[(388,525),(452,590),(452,775),(388,775)]),('x',2.95,[(477,582),(596,522),(596,705),(477,760)]),('x',2.95,[(622,512),(735,455),(735,640),(622,690)])],
 library_garden=[('x',3.15,[(1290,560),(1480,440),(1480,770),(1410,835),(1290,845)])],
 market_hall=[('x',.9,[(75,1400),(170,1390),(300,1490),(305,1560),(185,1575),(130,1590),(130,1612),(80,1620)]),('x',.9,[(335,1480),(525,1395),(525,1440),(335,1530)])],
 craft_yard=[('x',1.45,[(985,1592),(1158,1682),(1158,1815),(985,1815)]),('x',1.45,[(1187,1668),(1410,1562),(1410,1650),(1187,1760)]),('x',1.45,[(1250,1290),(1545,1145),(1545,1600),(1437,1645),(1437,1530),(1250,1420)]),
   ('x',2.4,[(1068,1640),(1158,1682),(1158,1815),(1068,1770)]),('x',2.4,[(1187,1650),(1232,1650),(1232,1760),(1187,1812)]),('y',3.3,[(1248,1650),(1408,1690),(1408,1790),(1340,1790),(1248,1740)])])
# parts of a house that are places of their own: name, marker, door in the house plan, area in the picture (first match counts)
PARTS=dict(Gasthaus=[('Heilhaus',(135,470),(3.2,5.2),[(0,520),(270,415),(385,545),(385,900),(0,900)]),('Gilde',(400,130),(3.3,1.1),[(145,-20),(710,-20),(710,370),(385,515),(270,415),(150,450)]),('Taverne',(610,470),(3.3,2.1),None)],
 Bücherei=[('Kräuterhaus',(1000,600),(4.4,4.9),[(780,620),(965,525),(1285,680),(1290,935),(1110,1005),(780,870)]),('Bibliothek',(1230,330),(3.4,1.9),None)],
 Markthalle=[('Gerberei',(70,150),(2.7,6.3),[(0,0),(131,0),(131,312),(0,312)]),('Nähstube',(150,112),(2.7,5.0),[(131,0),(193,0),(193,312),(131,312)]),('Laden',(228,74),(3.5,3.7),[(193,0),(258,0),(258,312),(193,312)])],
 Handwerkerhof=[('Werkstatt',(1390,1110),(2.2,1.0),[(1070,985),(1555,985),(1555,1650),(1437,1645),(1437,1530),(1250,1420),(1180,1330)]),('Schmiede',(1000,1440),(3.2,5.4),None)])
def big_pic(q):
    "picture of a big house as it was cut, before it was centred and mirrored"
    return q['im'].transpose(FL) if q['m'] else q['im']
def big_mask(q,k,P_): m_=Image.new('L',q['im'].size); ImageDraw.Draw(m_).polygon([(u+q['shift'],v) for u,v in (px_(k,*p) for p in P_)],fill=1); return np.asarray(m_)>0
def big_key(q):
    "x + y of the ground line below every pixel"
    im=big_pic(q); k=q['big']; dx_,dy_=DIM.get(k,(4,6)); w,h=im.size; b,E=front(im); u=(np.arange(w)-w/2)/32+(dx_-dy_)   # x - y in the house plan
    front_=dx_+dy_+(E-(h-1))/16; K=np.broadcast_to(front_[None],(h,w)).astype(np.float32).copy()
    for ax,v,P_ in PLANE[k]: ln=2*v-u if ax=='x' else 2*v+u; K=np.where(big_mask(q,k,P_),np.broadcast_to(ln[None],(h,w)),K)
    if q['m']: K=K[:,::-1]
    return K-dx_-dy_+q['x']+q['y']
def big_at(q,X,Y,k):
    "map pixel of a point of the picture"
    u,v=px_(k,X,Y); u+=q['shift']; w=q['im'].width; px,py=pos(q['x'],q['y']); return px-w/2+(w-1-u if q['m'] else u),py-q['im'].height+2+v
BQ={n:next(q for q in objs if q['im'] is h['im']) for n,h in HS.items() if 'big' in h}
objs[:]=[q for q in objs if q['k']!='f']
IDS=dict(Taverne='tavern',Gilde='guild',Laden='shop',Kräuterhaus='herbalist',Schmiede='smithy',Bibliothek='library',Heilhaus='healer',Nähstube='tailor',Werkstatt='workshop',Gerberei='tannery',Stall='stable',Loch='hole')
burn=[(q,flame_of(q)) for q in objs if q.get('src') in(('FE',0),('FE',12),('FE',13),('FE',14),('AU',7))]
def depth_map():
    "x + y of the ground below every pixel and the place it belongs to, as picture"
    cover=np.zeros((H,W),bool)
    BRI_=[sc(G['KB'][n],118/G['KB'][n].width) for n in range(4)]; BRI=[None]*4
    key=np.zeros((H,W),np.float32); bid=np.zeros((H,W),np.uint8); own={id(h['im']):n for n,h in HS.items()}; names=list(IDS)
    for q in objs:
        im=q['im']; px,py=pos(q['x'],q['y']); py=q.get('yp',py); X,Y=round(px-im.width/2),round(py-im.height+2)
        a=np.asarray(im)[...,3]>0; xa,ya=max(0,-X),max(0,-Y); a=a[ya:,xa:][:H-max(0,Y),:W-max(0,X)]; X,Y=max(0,X),max(0,Y); h,w=a.shape; cover[Y:Y+h,X:X+w]|=a
        if q['k']=='b':
            n_=next(n for n in range(4) if np.array_equal(np.asarray(BRI_[n]),np.asarray(im))); f=im.width/370; m_=Image.new('L',im.size)
            P0=[(0,50),(22,52),(100,62),(150,90),(200,130),(240,163),(260,178),(258,246),(200,246),(60,150),(0,150)] if n_<2 else [(8,58),(24,58),(76,62),(132,82),(190,115),(243,158),(243,240),(228,256),(60,152),(0,150)]
            P0=[(370-u,v) if n_ in(1,3) else (u,v) for u,v in P0]; ImageDraw.Draw(m_).polygon([(u*f,v*f) for u,v in P0],fill=1); m_=np.asarray(m_)>0; _,E=front(im)
            y0=round(py-im.height+2); yy0=max(0,-y0); xx0=max(0,-round(px-im.width/2)); r_=m_[yy0:yy0+h,xx0:xx0+w]&a; K=np.broadcast_to(((y0+E-oy)/16)[None,xx0:xx0+w],(h,w)); key[Y:Y+h,X:X+w][r_]=K[r_]; continue
        K=np.full((h,w),q['x']+q['y'],np.float32); col=np.arange(w)[None]+X-px
        if 'z' in q: K[:]=q['z']+1
        elif solid(q) or q['k']=='z' or 'fc' in q:
            _,E=front(im); y0=round(py-im.height+2); K=np.broadcast_to(((y0+E-oy)/16)[None,max(0,-round(px-im.width/2)):][:,:w],(h,w)).astype(np.float32).copy()
            if 'fc' in q:
                X0_,Y0_=box_(q); cut_=lambda P_:[(u-X,v-Y) for u,v in (spot(q,*p) for p in P_)]; m_=Image.new('L',(w,h)); 
                if q['src'] in LOW:
                    P_,e1,e2=LOW[q['src']]; [ImageDraw.Draw(m_).polygon(cut_(p),fill=1) for p in P_]; (u1,v1),(u2,v2)=cut_([e1,e2]); ln=v1+(np.arange(w)-u1)*(v2-v1)/(u2-u1); low=np.broadcast_to(((Y+ln-oy)/16)[None],(h,w))
                else: [ImageDraw.Draw(m_).polygon(cut_(p),fill=1) for p in FAR.get(q['src'][0],[])]; low=np.zeros((h,w),np.float32)
                K=np.where(np.asarray(m_)>0,low,K)
            sp=OPEN.get(q.get('src'))
            if sp:
                f=q['h']/G[q['src'][0]][q['src'][1]].height; m_=Image.new('L',(w,h)); [ImageDraw.Draw(m_).polygon([(u*f,v*f) for u,v in P_],fill=1) for P_ in sp['see']]; m_=np.asarray(m_)>0
                low=np.zeros((h,w),np.float32)
                if 'back' in sp: bx,by=sp['back'][0]*f,sp['back'][1]*f; ln=by+np.abs(np.arange(w)-bx)*.5; low=np.where(np.arange(h)[:,None]<ln[None],((y0+ln-oy)/16)[None],0.)
                K=np.where(m_,low,K)
        elif 'big' in q: K=big_key(q)[max(0,-round(py-im.height+2)):,max(0,-round(px-im.width/2)):][:h,:w]
        elif q['k']=='h': K=K-np.abs(col)/32
        elif any(im.size==z for z in ARCH): s=1 if not any(im.size==sc(G['TB'][k],z/G['TB'][k].height).size and np.array_equal(np.asarray(sc(G['TB'][k],z/G['TB'][k].height)),np.asarray(im)) for k,z in((1,134),(3,150))) else -1; K=K-(im.width*.35-col*s)/32
        key[Y:Y+h,X:X+w][a]=np.broadcast_to(K,(h,w))[a]
        n=own.get(id(im)); bid[Y:Y+h,X:X+w][a]=names.index(n)+1 if n in names else 0
        if 'big' in q:
            for nm_,_,_,P_ in PARTS[n][::-1]:
                z_=np.ones(q['im'].size[::-1],bool) if P_ is None else big_mask(q,q['big'],P_)
                if q['m']: z_=z_[:,::-1]
                bid[Y:Y+h,X:X+w][a&z_[ya:,xa:][:h,:w]]=names.index(nm_)+1
    hx,hy=pos(*HC); e=((xx-hx)/170)**2+((yy-hy)/95)**2<1; bid[e&(bid==0)]=names.index('Loch')+1
    d=np.zeros((H,W,3),np.uint8); kx=np.where(key!=0,key+2*OFF,0); print('depth',kx[kx>0].min(),kx.max()); d[...,0]=np.floor(kx); d[...,1]=((kx%1)*255).astype(np.uint8); d[...,2]=bid*20
    return d,cover,key,bid,names
exec(open(HERE+'market.py',encoding='utf-8').read())
exec(open(HERE+'outside.py',encoding='utf-8').read())
if what in('day','evening'):
    for q,m in burn: a=np.asarray(q['im']).copy(); a[m]=0; q['im']=Image.fromarray(a)
    compose(what=='evening',OUT+what+'.png')
else:
    d,cover,key,bid,names=depth_map(); Image.fromarray(d[MB[1]:MB[3],MB[0]:MB[2]]).save(OUT+f'market_depth_{SHELL}.png',optimize=True)
    if SHELL>1: sys.exit()
    Image.fromarray(d).save(OUT+'depth.png',optimize=True)
    S_=Image.new('RGBA',(46*6,55*2))
    for n,q in enumerate(names): S_.alpha_composite(badge(q),(n%6*46,n//6*55))
    S_.save(OUT+'icons.png')
    # walk grid, half tiles
    FP=[(q,)+corner(q) for q in objs if solid(q) and 'fc' not in q]; RE=[(fx-(2.05 if q['m'] else 1.35),fx+(.12 if q['m'] else .5),fy-(1.35 if q['m'] else 2.05),fy+(.5 if q['m'] else .12)) for q in objs if 'fc' in q and q['src'][0]!='MZ' for fx,fy in[q['fc']]]+[(fx-ex-.12,fx+.12,fy-ey-.12,fy+.12) for q,X,Y,fx,fy,ex,ey in FP]
    # sellers: inside a stall, beside a cart or a pole
    VE=[]; BLK=[]
    def clear(x,y,q): return not inhouse(x,y,.1) and stream(x,y)>.7 and door(x,y)>.45 and all(not(a-.05<x<b+.05 and c-.05<y<d+.05) for a,b,c,d in RE) and all(math.hypot(x-p['x'],y-p['y'])>.5 for p in objs if p['k'] in 'ot' and p is not q)
    def seen(x,y):
        "how much of somebody standing here is not hidden"
        a,c=map(round,pos(x,y)); z=key[c-46:c,a-11:a+11]; return float((z<=x+y).mean()) if z.size else 0
    for q in objs:
        if q.get('src') not in SELL: continue
        X,Y,fx,fy,ex,ey=corner(q); k_,i_=q['src']; st='fc' in q
        if st: x,y=SEAT(q)
        else:
            c_=[z for z in ((fx-ex/2-r_*math.cos(t_),fy-ey/2+r_*math.sin(t_)) for r_ in(.85,1.0,1.15,1.3,1.5) for t_ in(.78,1.3,.2,-2.36,3.9-1.3,2.2,-.6)) if clear(*z,q)]
            if not c_: print('no room',q['src'],q['x'],q['y']); continue
            x,y=max(c_,key=lambda z:round(seen(*z),1)); 
            if seen(x,y)<.75: print('hidden',q['src'],q['x'],q['y']); continue
            BLK.append((x,y,.4))
        print(q['src'],round(seen(x,y),2)); VE.append(dict(at=[round(x,2),round(y,2)],stall=st,goods=SELL[q['src']],src=q['src']))
    print('sellers',[(v['src'],v['at']) for v in VE])
    # posts of the arches; trees and tubs beside the ways
    for q in objs:
        n=next((n for z,n in ARCH.items() if q['im'].size==z),None)
        if n is not None: n=next(k for k,z in((0,134),(1,134),(2,150),(3,150)) if sc(G['TB'][k],z/G['TB'][k].height).size==q['im'].size and np.array_equal(np.asarray(sc(G['TB'][k],z/G['TB'][k].height)),np.asarray(q['im'])))
        if q['k']=='t' and q['im'].height>=22: BLK.append((q['x'],q['y'],.34 if q['im'].height>70 else .26))
        if n is None: continue
        X,Y,*_=corner(q); f=q['im'].height/G['TB'][n].height*max(G['TB'][n].size)/500; mw=q['im'].width
        for u,v,r_ in (((80,340,.42),(335,460,.42)) if n<2 else ((82,345,.62),(315,468,.62))):
            u=u*f; u=mw-u if n%2 else u; BLK.append((*topx(X+u,Y+v*f),r_))
    ROOF=[]
    for q in objs:
        if q.get('src',('',0))[0]!='MZ': continue
        ROOF.append([round(q['fc'][0]-1,2),round(q['fc'][1]-1,2)])
        for p in((122,745),FC[q['src']],(843,745)): a,b=topx(*spot(q,*p)); BLK.append((a-.1,b-.1,.3))
        a,b=q['fc']; BLK.append((a-1.85,b-1.85,.3))
        if q['src'] in LOW:
            _,e1,e2=LOW[q['src']]; (a,b),(c,d)=topx(*spot(q,*e1)),topx(*spot(q,*e2)); BLK+=[(a+(c-a)*t_-.3,b+(d-b)*t_,.5) for t_ in(0,.25,.5,.75,1)]
    LIFT=[[round(p,2),round(q,2),.7,1.45] for p,q in BRV]+[[round(p,2),round(q,2),1.45,.7] for p,q in BRH]
    PORCH=[]
    for n,q in BQ.items():
        g2w=HS[n]['g2w']; W_=BD[q['big']].get('walk')
        if W_: a,b=g2w(W_[0],W_[2]),g2w(W_[1],W_[3]); PORCH.append((a[0],b[0]+.4,a[1],b[1]) if not q['m'] else (a[0],b[0],a[1],b[1]+.4))
        for p in BD[q['big']].get('posts',[]): BLK.append((*g2w(*p),.33))
    for (gx,gy),who in(): x,y=HS['Markthalle']['g2w'](gx,gy); VE.append(dict(at=[round(x,2),round(y,2)],stall=True,goods=None,src=[who,0])); print(who,round(seen(x,y),2))
    BLK+=[(20.9+a,20.9+b,.45) for a,b in((-.75,1.0),(-.45,1.6),(-.15,2.2),(.1,1.2))]
    print('porch',PORCH,[(p,q,inhouse(p,q,.05),stream(p,q),[z for z in RE if z[0]<p<z[1] and z[2]<q<z[3]],[z for z in BLK if math.hypot(p-z[0],q-z[1])<z[2]]) for p,q in((13.25,32.75),(12.75,31.75),(17.25,12.75))])
    boxes=BLK+[(q['x'],q['y'],.42) for q in objs if q['k']=='o' and 'fc' not in q and not solid(q) and not any(q['im'].size==z for z in ARCH)]
    T_SI=tab(SG["s"],.55)
    def ok(x,y):
        if max(abs(x-HC[0]),abs(y-HC[1]))<3.35: return False
        on=street(x,y)<-.12 or at(T_SI,x,y)<.3 or insq(x,y,-.1) or any(a<x<b and c<y<d for a,b,c,d in PORCH) or door(x,y)<.34 or any(math.hypot(x-p[1],y-p[2])<p[3]-.15 for p in PL) or any(abs(x-a)<1.3 and abs(y-b)<1.3 for a,b in ROOF)
        if not on or inhouse(x,y,.05): return False
        if stream(x,y)<.75 and not any(abs(x-p)<.62 and abs(y-q)<1.3 for p,q in BRV) and not any(abs(x-p)<1.3 and abs(y-q)<.62 for p,q in BRH): return False
        if any(math.hypot(x-p[1]-.0,y-p[2]-.0)<.95 for p in PL): return False
        if any(a<x<b and c<y<d for a,b,c,d in RE): return False
        return all(math.hypot(x-a,y-b)>r_ for a,b,r_ in boxes)
    GR=range(-2*OFF,120); G2=[[ok((x+.5)/2,(y+.5)/2) for x in GR] for y in GR]
    # only the largest connected part
    lb,n=nd.label(np.array(G2)); sz=nd.sum(np.array(G2),lb,range(1,n+1)); big=lb==1+int(np.argmax(sz)); print('parts',sorted(sz)[-5:],big.sum())
    B_=[]
    for n in names:
        if n=='Loch': x,y=pos(*HC); y-=70; dr=(HC[0],HC[1]+4.2)
        elif n not in HS:
            hn,(_,mk_,dg_,_)=next((a,p) for a,v in PARTS.items() for p in v if p[0]==n); x,y=big_at(BQ[hn],*mk_,BQ[hn]['big']); dr=HS[hn]['g2w'](*dg_)
        else: h=HS[n]; x,y=pos(h['x'],h['y']); y=y-h['im'].height*.80; dr=h['d']
        B_.append(dict(id=IDS[n],marker=[round(x),round(y)],door=[round(dr[0]+OFF,2),round(dr[1]+OFF,2)]))
    LBG=nd.label(np.array(G2))[0]
    for n,h in HS.items():
        a,b=h['d']; z=[math.hypot((x+.5)/2-OFF-a,(y+.5)/2-OFF-b) for y,x in zip(*np.nonzero(big))]
        if min(z)>1.2: print('FAR',n,(round(a,1),round(b,1)),round(min(z),2))
    doors=[[round(h['d'][0]+OFF,2),round(h['d'][1]+OFF,2)] for h in HS.values()]
    json.dump(dict(size=[W,H],origin=[ox,oy-32*OFF],buildings=B_,doors=doors,lights=[[round(pos(x,y)[0]),round(pos(x,y)[1]),r,round(p,2)] for x,y,z,r,p in lights],grid=[''.join('#' if v else '.' for v in r) for r in big]),open(OUT+'town.json','w'))
    # paddock: quarter tiles, sheds can be entered, dark holes have a gate
    CE=.25; PO=(40.0,-4.0); PADR=[]; GATE=[]; ROOM=[]
    for q,X,Y,fx,fy,ex,ey in FP:
        if q['src'][0] not in('GE','GR') or not(39.5<fx<48.6 and -4.2<fy<4.6): continue
        sp=OPEN.get(q['src'])
        if sp and 'back' in sp: ROOM.append((fx-ex+.38,fx+.3,fy-ey+.42,fy-.42))
        if sp and 'gate' in sp: f=q['h']/G[q['src'][0]][q['src'][1]].height; a,b=topx(X+sp['gate'][0]*f,Y+sp['gate'][1]*f); GATE.append([round(a+.55,2),round(b,2),round(a-.5,2),round(b,2)])
        PADR.append((fx-ex-.2,fx+.2,fy-ey-.2,fy+.2))
    def pk(x,y):
        if not(40.55<x<47.45 and -3.25<y<3.6) or stream(x,y)<.65: return False
        if any(a<x<b and c<y<d for a,b,c,d in ROOM): return True
        return not any(a<x<b and c<y<d for a,b,c,d in PADR)
    GP=np.array([[pk(PO[0]+(x+.5)*CE,PO[1]+(y+.5)*CE) for x in range(34)] for y in range(34)]); lb,n=nd.label(GP); sz=nd.sum(GP,lb,range(1,n+1)); GP=lb==1+int(np.argmax(sz)); print('paddock',sorted(sz)); print('\n'.join(''.join('#' if v else '.' for v in r) for r in GP)); print('gates',GATE,'rooms',ROOM)
    J=json.load(open(OUT+'town.json')); J['vendors']=[{**v,'at':[round(c+OFF,2) for c in v['at']]} for v in VE]; print('roofs',ROOF,[[bool(big[int(b*2)+j+2*OFF][int(a*2)+i+2*OFF]) for i in(-1,0,1) for j in(-1,0,1)] for a,b in ROOF]); J['bridges']=[[round(a+OFF,2),round(b+OFF,2),c,d] for a,b,c,d in LIFT]; J['paddock']=dict(origin=(PO[0]+OFF,PO[1]+OFF),cell=CE,gates=[[round(v+OFF,2) for v in g_] for g_ in GATE],rooms=[[round(v+OFF,2) for v in r] for r in ROOM],grid=[''.join('#' if v else '.' for v in r) for r in GP]); json.dump(J,open(OUT+'town.json','w'))
    # water map in half size: red = way along the water, green = across, blue = kind (85 river, 170 lake, 255 fall)
    # the fall into the hole
    for q in range(-13,14):
        y0=WF[1]-round(q*.5)+2
        for z in range(40): flow[y0+z,WF[0]+q]=(z*4%256,(WF[0]+q-ox)*3%256,255)
    flow[cover]=0
    px,py=pos(SPRING['x'],SPRING['y']); py=SPRING['yp']; X_,Y_=round(px-SPRING['im'].width/2),round(py-SPRING['im'].height+2)
    for r_,c_ in SPX: flow[Y_+r_,X_+c_]=(r_*4%256,(c_*9+60)%256,255)
    H2,W2=H//2*2,W//2*2; f=flow[:H2,:W2]; ok4=(f[0::2,0::2,2]>0)&(f[1::2,0::2,2]>0)&(f[0::2,1::2,2]>0)&(f[1::2,1::2,2]>0); fh=f[0::2,0::2].copy(); fh[~ok4]=0; Image.fromarray(fh).save(OUT+'flow.png',optimize=True)
    # flames: every size once, eight frames each, warped from the painted fire
    kinds=[]; cells=[]; NF=8; items=[]
    for q,m in burn:
        key_=(q['src'],q['im'].size)
        if key_ not in [k for k,_ in kinds]:
            a=np.asarray(q['im']).copy(); a[~m]=0; ys,xs=np.nonzero(m); y0,y1,x0,x1=ys.min(),ys.max()+1,xs.min(),xs.max()+1; c=a[y0:y1,x0:x1]; pad=4; h,w=c.shape[:2]; fr=[]
            multi=q['src'][1] in(12,13) and q['src'][0]=='FE'
            lab,n=nd.label(nd.binary_dilation(c[...,3]>0)) if multi else (np.ones((h,w),int),1)
            for k in range(NF):
                o_=np.zeros((h+pad,w+2*pad,4),np.uint8); u=k/NF*math.tau
                for l_ in range(1,n+1):
                    Y_,X_=np.nonzero(lab==l_); 
                    if not len(Y_): continue
                    b_,t_=Y_.max(),Y_.min(); hh=b_-t_+1; ph=l_*2.1
                    for y in range(max(-pad,t_-pad),b_+1):
                        v=(b_-y)/hh; sy=b_-(b_-y)/(1+.13*math.sin(u+ph)+.07*math.sin(2*u+ph*2)); dxx=round(v**1.2*min(3.2,1+hh*.05)*math.sin(u*1+ph-v*4.2)+v*.8*math.sin(2*u+v*6)); sy=int(round(sy))
                        if not t_<=sy<=b_: continue
                        for x in range(X_.min(),X_.max()+1):
                            if c[sy,x,3] and lab[sy,x]==l_: o_[y+pad,min(o_.shape[1]-1,max(0,x+pad+dxx))]=c[sy,x]
                fr.append(o_)
            kinds.append((key_,(x0-pad,y0-pad,w+2*pad,h+pad))); cells.append(fr)
        n=[k for k,_ in kinds].index(key_); off=kinds[n][1]; im=q['im']; px,py=pos(q['x'],q['y']); X,Y=round(px-im.width/2),round(py-im.height+2)
        items.append([n,int(X+off[0]),int(Y+off[1]),round(q['x']+q['y']+2*OFF,2)])
    FW=max(k[1][2] for k in kinds); FH=sum(k[1][3] for k in kinds); FS_=Image.new('RGBA',(FW*NF,FH)); y=0; rects=[]
    for (kk,(_,_,w,h)),fr in zip(kinds,cells):
        for k,o_ in enumerate(fr): FS_.paste(Image.fromarray(o_),(k*FW,y))
        rects.append([FW,y,int(w),int(h)]); y+=h
    FS_.save(OUT+'flames.png',optimize=True); print('flames',len(items),rects)
    CH={}
    J=json.load(open(OUT+'town.json')); J['flames']=dict(frames=NF,kinds=rects,at=items); J['smoke']=[]
    for n,h in HS.items():
        k=[z for z in range(1)]
    json.dump(J,open(OUT+'town.json','w'))
    if not os.path.exists(OUT+'day.png'): sys.exit()
    # check picture: where people can walk, doors, markers, sellers
    im=Image.open(OUT+'day.png').convert('RGB'); dr=ImageDraw.Draw(im)
    for y in range(140):
        for x in range(140):
            if big[y][x]: a,b=pos((x+.5)/2-OFF,(y+.5)/2-OFF); dr.ellipse((a-4,b-3,a+4,b+3),fill=(255,0,0))
    for b_ in B_: x,y=b_['marker']; dr.rectangle((x-23,y-55,x+23,y),outline=(255,255,0),width=3); dr.text((x-20,y-40),b_['id'],fill=(255,255,255)); x,y=pos(*(c-OFF for c in b_['door'])); dr.ellipse((x-6,y-5,x+6,y+5),fill=(0,60,255))
    for v in VE: x,y=pos(*v['at']); dr.ellipse((x-6,y-5,x+6,y+5),fill=(0,255,0))
    im.resize((W*6//10,H*6//10)).save(WORK+'ways.png')
