from flat import *
from plans import RUG
RED,BLUE,GOLD,CREAM,GREEN=(156,44,44),(48,74,122),(214,166,74),(226,210,176),(84,120,70)
off=lambda P,x,y:[(a-x,b-y) for a,b in P]
SHL=[(126,60),(240,40),(240,192),(211,196),(211,258),(126,300)]; SHR=[(240,40),(345,80),(345,95),(446,130),(446,328),(425,334),(240,250)]; SHR2=[(262,60),(345,80),(345,95),(446,130),(446,328),(425,334),(262,250)]
ARC=[(88,304),(88,250),(122,250),(122,140),(240,92),(352,145),(352,245),(330,285),(290,288),(236,288),(200,326)]
KHS=[(158,130),(240,108),(342,150),(342,278),(240,232),(158,268)]; KHT=[(203,275),(260,222),(347,280),(347,345),(310,366),(203,322)]; KHF=[(112,290),(112,200),(185,230),(185,268),(150,292)]
FORGE=[(110,300),(112,70),(184,70),(190,150),(215,165),(215,188),(266,188),(266,240),(205,314),(150,314)]; TOOLS=[(250,105),(342,160),(342,242),(250,195)]; TROUGH=[(264,245),(300,218),(336,245),(336,288),(264,272)]; ANVIL=[(200,258),(282,258),(282,352),(200,352)]
WSH=[(174,112),(256,90),(256,252),(190,268),(174,258)]; DUM=[(117,220),(117,138),(192,138),(192,270),(130,298)]; BEN=[(280,250),(300,212),(372,195),(452,250),(452,350),(400,362),(280,300)]; BLUE_=[(355,122),(432,155),(432,262),(355,225)]
VIT=[(26,250),(90,216),(142,235),(142,300),(70,348),(26,328)]; GRI=[(163,210),(230,198),(292,220),(292,300),(230,322),(163,302)]; WSL=[(130,165),(236,108),(236,182),(130,248)]; WSR=[(244,108),(337,160),(337,238),(244,186)]
BOOK=dict(plaster=(214,196,172),timber=(.56,.5,.5),wains=(112,(70,58,84)))
ARCH=dict(plaster=(190,186,182),timber=(.56,.52,.54),wains=(100,(92,92,104)))
HERB=dict(plaster=(222,226,194),timber=(.8,.76,.7),wains=(92,(96,130,84)))
FIRE_=dict(plaster=(206,186,162),timber=(.56,.5,.48),wains=(120,(104,98,96)))
WORK=dict(plaster=(226,210,172),timber=(.74,.7,.64),wains=(100,(92,112,128)))
GEM=dict(plaster=(206,214,222),timber=(.64,.62,.68),wains=(100,(78,92,136)))
def door(h,a0,a1,at,wild=False):
    c=(a0+a1)/2; h.floor(c-3,c+3,at,at+3,-44,'grey'); h.base(c-3,c+3,at,at+3,-44,'rl',depth=64)
    h.box(a0-.3,a1+.3,at,at+.45,-44,-2,col=STONE); h.box(a0-.3,a1+.3,at+.45,at+.9,-44,-24,col=STONE)
    h.portal('R',at,a0,a1,0,290); h.box(a0-.15,a0,at,at+1.1,0,262,planks=24); h.box(a1,a1+.15,at,at+1.1,0,262,planks=24)
def lib(s):
    h=House(0,24,-7,19.3,7*32+96+420); Z=96
    # ---- archive, behind the library and four steps up
    h.floor(0,12,-7,0,Z,'grey'); h.wall('L',0,-7,0,Z,st=ARCH); h.wall('R',-7,0,12,Z,st=ARCH); h.base(0,12,-7,0,Z,'r')
    h.things([h.cut('AR',3,ARC,0,-7,Z),('desk',8.4,-3.2,Z),('m:bookshelf',8.2,-6.5,Z),('vitrine',10.8,-5.6,Z),('ironchest',11,-3.4,Z),('fig:lanternling_spirit_seer:0:1',6.9,-2.9,Z),('ironchest',11,-2,Z)])
    # ---- library
    h.floor(0,12,0,16,0,'wood',tint=(.78,.68,.66)); h.wall('L',0,0,16,0,st=BOOK,late=True)
    h.wall('R',0,0,4,0,h=Z+84,st=BOOK); h.wall('R',0,8,12,0,h=Z+84,st=BOOK)
    for i in range(4): h.box(4,8,i*.4-.4,i*.4,0,Z-i*24,col=STONE)
    h.portal('R',0,4.3,7.7,Z,262)
    h.things([h.cut('LS',3,SHL,0,0),h.cut('LS',3,SHL,0,3.5),h.cut('LS',3,SHL,0,7),h.cut('LS',3,SHL,0,10.5),
      ('m:bookshelf',2.3,.6),('m:bookshelf',9.6,.6),(RUG(420,520,(58,52,92),GOLD,'plain'),6.6,8.3),('longtable',5.4,6),('longtable',5.4,10.2),('readtable',9,8),('nook',9.9,13.3),('globe' if 0 else 'telescope',11,2.4),
      ('bookshelf',3.2,13),('vitrine',1.1,14.8),('cart',8.2,4.2),('fern',11.3,14.9),('fig:scholar:0:1',6.6,7.3),('fig:elementalist:0:0',2.3,7.4),('fig:fluffling_mage:2:1:m',7.5,11.6)])
    # ---- herb house, beside the library, wide frame as the passage
    h.floor(12,20,0,9,0,'wood',tint=(1.08,1.04,.92)); h.wall('R',0,12,20,0,st=HERB); h.base(12,20,0,9,0,'rl')
    h.wall('L',12,0,2.4,0,h=116,st=HERB); h.portal('L',12,2.7,7.0,0,280); h.wall('L',12,7.3,16,0,h=116,st=HERB)
    h.things([h.cut('KH',3,[p for p in KHS],12.,0),h.cut('KH',3,KHT,13.3,.9,0,20.5),('plantstair',18.9,1.2),('terrarium',18.6,3.7),('herbrack',13.3,8) if 0 else ('tubtree',13,8.2),('still',14.6,6.9),('fig:fluffling_herbalist:0:1',15.3,1.9),('lemon',16.9,7.9)])
    # ---- herb garden in the open, wraps around the corner
    h.base(20,24,0,16,0,'r',wild=True); h.floor(20,24,0,16,0,'grass'); h.floor(12,20,9,16,0,'grass'); h.base(12,24,9,16,0,'l',wild=True); h.floor(13,23,11.6,12.8,0,'earth'); h.floor(20.3,21.5,4.2,12.8,0,'earth'); 
    h.box(19.85,20,0,3.9,0,100,planks=26); h.box(19.85,20,7,9,0,100,planks=26); h.portal('L',20,4.2,6.7,0,262); h.box(12,20,8.85,9,0,100,planks=26)
    h.things([('hedge_r',21.5,.5),('hedge_r',23,.5)]+[('hedge_l',23.5,2+3.2*i) for i in range(5)]+[('cherry',22.5,2),('herbbed',14.6,10.4),('lavender',18.1,10.4),('seedbed',14.6,14.2),('herbbed',18.1,14.2),('lavender',21.4,14.6),('fountain',22.2,9),('sunflowers',12.8,15.2),('fig:naturalist:0:1',16.4,12.6),('roses',20.9,7.9),('waterbarrel',20.7,3)])
    for i in range(4): h.things([('hedge_r',13.5+3*i,15.6)])
    h.base(0,12,0,16,0,'l'); h.box(0,4.3,15.8,16,0,26); h.box(7.7,12,15.8,16,0,26); door(h,4.6,7.4,16); h.things([('fern',3.5,17.6,-44),('fern',8.5,17.6,-44)])
    return h
def craft(s):
    h=House(-4,22,0,23,420)
    # ---- smithy in the middle
    h.floor(0,13,0,13,0,'grey'); h.wall('L',0,0,13,0,st=FIRE_); h.wall('R',0,0,13,0,st=FIRE_); h.base(0,13,0,13,0,'rl')
    h.things([h.cut('SI',3,FORGE,0,1),h.cut('SI',3,TOOLS,1.4,0),h.cut('SI',3,TROUGH,2,1.5,0,9),h.cut('SI',3,ANVIL,2.6,2.2,0,12.4),('wood',1.2,8.6),('bellows',1.5,2),('axerack',8.6,.8),('swords',10.6,1),('armor',12,1),('coalrail',1.4,10.9),('worktable',8.6,8.2),('ingots',5.2,10.6),('ironchest',10.8,4.2),
      ('fig:smith_apprentice:0:1',5.6,5.9),('fig:axeman:0:1:m',9.6,5.8)])
    # ---- grinding room to the right, wide frame
    h.floor(13,21,0,9,0,tile=5); h.wall('R',0,13,21,0,st=GEM); h.base(13,21,0,9,0,'rl')
    h.wall('L',13,0,1.4,0,h=116,st=GEM); h.portal('L',13,1.7,7.3,0,290); h.wall('L',13,7.6,9,0,h=116,st=GEM)
    h.things([h.cut('SF',3,WSR,14,0),h.cut('SF',3,GRI,14.5,.3,0,20),('crystal',20,1.2),('jewels',18.4,1),('gemtable',18.3,5.9),('fig:gem_cutter:0:1',16.9,3.9),('treasure',20,8.2),(RUG(200,200,(64,72,126),GOLD,'plain'),16.3,7)])
    # ---- workshop in front on the left, wide frame
    h.floor(-4,9,13,22,0,'wood'); h.wall('L',-4,13,22,0,st=WORK); h.wall('R',13,-4,0,0,st=WORK); h.base(-4,9,13,22,0,'rl')
    h.wall('R',13,0,1.2,0,h=116,st=WORK); h.portal('R',13,1.5,7.5,0,290); h.wall('R',13,7.8,9,0,h=116,st=WORK)
    h.things([h.cut('WB',3,WSH,-4,13),h.cut('WB',3,DUM,-4,13.3),h.cut('WB',3,BEN,-3.4,13.9,0,15.5) if 0 else ('gearshelf',-1.2,13.7),('worktable',-2.4,18.6),('toolwall',-3.5,20.6),('drafting',1.4,18.4),('flyer',5,18.6),('carousel',7.4,15.6),('planks',1.2,21),('plankbarrel',8.2,20.9),('brasslamp',8.2,14),('fig:mechanic:0:1',2.9,16.6),('m:drill' if 0 else 'drill',-.6,16.4)])
    # ---- yard in the corner with the entrance
    h.floor(9,17,13,20,-44,'grey'); h.base(9,17,13,20,-44,'rl',depth=64)
    h.box(9,9.5,12.8,13,0,26); h.box(12.6,13,12.8,13,0,26); h.box(12.8,13,9,13,0,26); h.box(20.8,21,0,9,0,26); h.box(13,21,8.8,9,0,26); h.box(8.8,9,13,22,0,26); h.box(-4,9,21.8,22,0,26)
    h.box(9.5,12.5,13,13.45,-44,-2,col=STONE); h.box(9.5,12.5,13.45,13.9,-44,-24,col=STONE); h.portal('R',13,9.75,12.3,0,290); h.box(9.6,9.75,13,14.1,0,262,planks=24); h.box(12.3,12.45,13,14.1,0,262,planks=24)
    h.things([('haycart',14.8,15,-44),('wood',15.9,18.3,-44),('crates',10.6,18.6,-44),('sunflowers',13.6,13.8,-44),('waterbarrel',13.2,18.9,-44)])
    return h
