from flat2 import *
from plans import RUG
from house2 import SHL,ARC,KHS,FORGE,TOOLS,WSH,DUM,WSR,BOOK,ARCH,HERB,FIRE_,WORK,GEM,RED,BLUE,GOLD,CREAM,GREEN
def porch(h,c,at,w=7):
    h.now=0; h.floor(c-w/2,c+w/2,at,at+3,-44,'grey'); h.base(c-w/2,c+w/2,at,at+3,-44,'rl',depth=64); h.room(c-w/2,c+w/2,at,at+3)
def lib(s,b=None,game=False):
    """s, b: stages of the library and the herb house, 0 = closed, furniture under dust sheets"""
    b=s if b is None else b; h=House2(0,24,-7,19.3,7*32+96+420); h.game=game; Z=96; ppl=lambda st,L:[t for t in L if st or not(isinstance(t,tuple) and str(t[0])[:4] in('fig:','key:'))]
    def put(st,L,z=0): h.cloth=st==0; h.things(ppl(st,L),z); h.cloth=False
    # ---- archive
    h.floor(0,12,-7,0,Z,'grey'); h.room(0,12,-7,0); h.wall('L',0,-7,0,Z,st=ARCH); h.wall('R',-7,0,12,Z,st=ARCH); h.base(0,12,-7,0,Z,'r'); h.block('kante',11.8,12,-7,0)
    h.things([h.cut('AR',3,ARC,0,-7,Z)]); h.block('archivschrank',0,3.4,-7,-2.8)
    put(s,[('m:bookshelf',5.6,-6.6),('desk',9.3,-3.6),('fig:lanternling_spirit_seer:0:1',7.9,-3.9)]+([('m:bookshelf',8.4,-6.6),('ironchest',11.2,-3.4)] if s>1 else [])+([('vitrine',11.1,-5.9)] if s>2 else []),Z)
    # ---- library
    h.now=0; h.floor(0,12,0,16,0,'wood',tint=(.78,.68,.66)); h.room(0,12,0,16); h.wall('L',0,0,16,0,st=BOOK,late=True)
    h.wall('R',0,0,4,0,h=Z+84,st=BOOK); h.wall('R',0,8,12,0,h=Z+84,st=BOOK)
    for i in range(4): h.box(4,8,i*.4-.4,i*.4,0,Z-i*24,col=STONE)
    h.things([('m:starpass',6,0)],Z)
    n=[1,2,3,4][s]; h.things([h.cut('LS',3,SHL,0,3.5*k) for k in range(n)]); h.block('regal',0,1.05,0,3.5*n+.1)
    if s: h.things([(RUG(150,760,(58,52,92),GOLD,'plain'),6,9.2)])
    L=[('m:bookshelf',2.9,.4),('m:reception',3.5,4.7),('key:library',2.35,4.6),('longtable',3.3,9.8),('fig:scholar:0:1',4.5,11.6),('fig:elementalist:0:0',1.75,7.7)]
    if s: L+=[('fern',8.75,.75)]
    if s>1: L+=[('readtable',9.3,9.6),('cart',8.4,12.4),('fig:fluffling_mage:2:1:m',5.8,6.2)]
    if s>2: L+=[('nook',10.4,14.4),('vitrine',.95,14.95),('telescope',11.2,11.9)]
    put(s,L)
    h.now=0; h.base(0,12,0,16,0,'l'); porch(h,6,16); w=h.entrance(1,3.8,16); h.box(0,3.8,15.8,16,0,26); h.box(3.8+w,12,15.8,16,0,26); h.block('kante',0,4.5,15.8,16); h.block('kante',7.5,12,15.8,16)
    h.things([('fern',3.2,17.7),('fern',8.9,17.7)],-44); h.layer('library')
    # ---- herb house
    h.now=0; h.floor(12,20,0,9,0,'wood',tint=(1.08,1.04,.92)); h.room(12,20,0,9); h.wall('R',0,12,20,0,st=HERB)
    h.wall('L',12,0,3.5,0,h=116,st=HERB); h.things([('starpass',12,5.6)]); h.wall('L',12,7.7,16,0,h=116,st=HERB)
    h.things([h.cut('KH',3,[(244,108),(342,150),(342,278),(244,234)],13.2,0)]); h.block('kräuterregal',13.2,16.9,0,.75)
    put(b,[('herbtable',16.1,3.1),('key:herbalist',15.9,1.75),('still',18.2,.65)]+([('m:terrarium',12.75,1.9),('lemon',15.2,8.1)] if b>1 else [])+([('fig:poisoner:0:1:m',17.3,5.6)] if b>2 else []))
    h.now=0; h.base(12,24,0,16,0,'l',wild=True); h.base(20,24,0,16,0,'r',wild=True); h.floor(20,24,0,16,0,'grass'); h.floor(12,20,9,16,0,'grass'); h.room(20,24,0,16); h.room(12,20,9,16); h.floor(12.3,22.8,11.55,12.75,0,'earth'); h.floor(20.2,21.4,4.6,12.75,0,'earth')
    h.things([('m:glasswall',13.35+2.66*k,9) for k in range(3)]); h.block('wand',12,20,8.85,9.05)
    h.wall('L',20,0,3.5,0,h=116,st=HERB); h.things([('ivypass',20,5.6)]); h.wall('L',20,7.7,9,0,h=116,st=HERB)
    beds=[('herbbed',14.1,10.45),('lavender',17.6,10.45),('seedbed',14.1,13.85),('herbbed',17.6,13.85),('fig:naturalist:0:1',16,12.2)] if b else [('seedbed',14.1,10.45),('seedbed',17.6,10.45),('seedbed',14.1,13.85),('seedbed',17.6,13.85)]
    h.things([('hedge_r',22,.55),('hedge_l',23.45,4.45),('hedge_l',23.45,7.75),('hedge_l',23.45,11.05),('hedge_l',23.45,14.35),('hedge_r',14.6,15.45),('hedge_r',17.9,15.45),('hedge_r',21.2,15.45),('tubtree',12.5,15.4),('waterbarrel',23.35,2)]
      +beds+([('cherry',22.2,1.8)] if b>1 else [])+([('fountain',21,13.9),('sitbench',22.3,9)] if b>2 else []))
    h.layer('herbalist')
    return h,(6,18)
def craft(s,b=None,game=False):
    """s, b: stages of the smithy with the yard and the workshop with the grinding room, 0 = closed"""
    b=s if b is None else b; h=House2(-4,22,0,23,420); h.game=game; ppl=lambda st,L:[t for t in L if st or not(isinstance(t,tuple) and str(t[0])[:4] in('fig:','key:'))]
    def put(st,L,z=0): h.cloth=st==0; h.things(ppl(st,L),z); h.cloth=False
    # ---- smithy
    h.floor(0,13,0,13,0,'grey'); h.room(0,13,0,13); h.wall('L',0,0,13,0,st=FIRE_); h.wall('R',0,0,13,0,st=FIRE_); h.base(0,13,0,13,0,'rl')
    h.things([h.cut('SI',3,FORGE,0,.5),h.cut('SI',3,TOOLS,2.2,0)]); h.block('esse',0,2.5,1,5.4)
    if not s:  # the fire is out
        c=h.cv; hot=h.al.astype(bool)&(c[...,0]>190)&(c[...,0]-c[...,2]>95)&(c[...,1]>70); hot[:,:int(-4.6*T-h.x0)]=0; hot[:,int(-1.2*T-h.x0):]=0; hot=nd.binary_dilation(hot,iterations=3); Y=np.nonzero(hot.sum(1)>0)[0]; c[hot]=c[hot].mean(-1,keepdims=True)*np.array([.3,.27,.27])
    L=[('anvil',5.4,4.4),('key:smithy',4.3,3.5),('trough2',5,.9),('ingots',.75,6.9),('worktable',8.3,9) ,('fig:axeman:0:1:m',7.2,5)]
    if s>1: L+=[('axerack',8.6,.75),('wood',1.25,9.4),('fig:smith_apprentice:0:1',7,8.9)]
    if s>2: L+=[('armor',12.4,11) if 0 else ('standard',6.9,.7)]
    put(s,L); h.layer('smithy')
    # ---- grinding room
    h.now=0; h.floor(13,21,0,9,0,tile=5); h.room(13,21,0,9); h.wall('R',0,13,21,0,st=GEM); h.base(13,21,0,9,0,'rl')
    h.wall('L',13,0,2,0,h=116,st=GEM); h.things([('hoistpass',13,4.5)]); h.wall('L',13,7,9,0,h=116,st=GEM)
    L=[h.cut('SF',3,WSR,14.3,0)]; h.things(L)
    put(b,[('grinder',16.2,2),('gemtable',18,5.6),('fig:gem_cutter:0:1',16.7,5.1)]+([('crystal',20.1,.9)] if b>1 else [])+([('jewels',20.2,3.4),('treasure',14.3,8.1)] if b>2 else []))
    # ---- workshop
    h.now=0; h.floor(-4,9,13,22,0,'wood'); h.room(-4,9,13,22); h.wall('L',-4,13,22,0,st=WORK); h.wall('R',13,-4,0,0,st=WORK); h.base(-4,9,13,22,0,'rl')
    h.wall('R',13,0,2,0,h=116,st=WORK); h.things([('m:hoistpass',4.5,13)]); h.wall('R',13,7,9,0,h=116,st=WORK)
    h.things([h.cut('WB',3,WSH,-4,13),h.cut('WB',3,DUM,-4,13)]); h.block('werkregal',-4,-2.4,13,17.5)
    L=[('worktable',-.4,18.8),('key:workshop',-1.7,18.6),('m:gearshelf',-.9,13.45),('planks',-3.2,20.6) if b<2 else ('toolwall',-3.5,19.9),('plankbarrel',8.3,21.2)]
    if b>1: L+=[('drafting',3.1,18.8),('drill',1,14.2) if 0 else ('planks',1.4,20.6) ,('brasslamp',8.4,13.7)]
    if b>2: L+=[('flyer',6,18.6),('carousel',8,16)]
    put(b,L); h.layer('workshop')
    # ---- yard
    h.now=0; h.floor(9,17,13,20,-44,'grey'); h.room(9,17,13,20); h.base(9,17,13,20,-44,'rl',depth=64); h.kerb('L',13,7.0,13) if 0 else h.kerb('L',13,9,13); h.kerb('L',21,0,9); h.kerb('R',9,13,21); h.kerb('L',9,13,22); h.kerb('R',22,-4,9); h.block('kante',9,9.9,12.8,13); h.block('kante',12.1,13,12.8,13)
    h.entrance(2,8.9,13)
    h.things([('haycart',15.6,15.4),('wood',15.6,18.6),('waterbarrel',9.9,19.2)]+([('crates',12.6,18.8)] if s>1 else []),-44)
    h.layer('yard')
    return h,(11,16.3)
