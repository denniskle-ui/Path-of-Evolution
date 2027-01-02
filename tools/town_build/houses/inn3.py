from flat2 import *
from plans import RUG
from inn2 import GUILD,PUB,KIT,SLEEP,OUTW,RED,BLUE,GOLD,CREAM,GREEN
def porch(h,c,at,i,w=7):
    h.now=0; h.floor(c-w/2,c+w/2,at,at+3,-44,'grey'); h.base(c-w/2,c+w/2,at,at+3,-44,'rl',depth=64); h.room(c-w/2,c+w/2,at,at+3)
def inn(s,g=None,t=None,game=False):
    """s, g, t: stages of the bedrooms, the guild and the tavern; game: fixed size and no people"""
    g=g or s; t=t or s; D=3*s+1.6; U=390; h=House2(-(10.6 if game else D),26,-7,18.3,(10.6 if game else D)*32+2*390+40); h.game=game
    # ---- bedrooms
    h.floor(-D,0,0,12,U,'wood',tint=(.96,.9,.84)); h.floor(-D,-3,12,15,U,'wood',tint=(.96,.9,.84)); h.room(-D,0,0,12); h.room(-D,0,12,15); h.wall('L',-D,0,15,U,st=SLEEP); h.wall('R',0,-D,0,U,st=SLEEP)
    L=[(RUG(70,640,(120,160,150),CREAM,'stripe'),-.9,6.3)]
    for i in range(s):
        for j in range(3):
            r=-D+1+3*i; l=[1.5,5.4,9.3][j]; L.append((['bedblue','bedgreen','bedred'][(i+j)%3],r,l))
            L.append(('nightstand',r+1.17,l-.9))
    if s>1: L+=[('washstand',-D+1,13)]
    if s>2: L+=[('towels',-D+3.6,12.4),('fern',-D+.7,14.3)]
    L+=[('key:healer',-.9,1.1)]+([('fig:fluffling_warrior:0:1',-D+2.5,6.4)] if s>1 else [])
    h.things(L,U); h.gallery('L',0,0,12,U)
    h.now=0; h.base(-D,3,0,15,0,'l'); h.wall('R',15,-D,-3,0,st=OUTW); h.gallery('R',15,-D,-3,U); h.wall('R',12,-3,0,0,st=GUILD); h.gallery('R',12,-3,0,U); h.layer('healer')
    # ---- guild
    h.floor(0,15,0,15,0,'wood',tint=(.9,.8,.72)); h.room(0,15,0,15); h.wall('L',0,0,12,0,st=GUILD); h.wall('R',0,0,15,0,st=dict(GUILD,banners=[('R',350,64,300,130,BLUE,GOLD),('R',720,64,300,130,RED,GOLD)]))
    L=[(RUG(150,620,(122,36,38),GOLD,'plain'),9.7,9.8),('bigboard',.75,2.2),('redboard',.6,5.3),('guildbar',9.3,2.9),('key:guild',9.8,1.9),('trophies',6.1,.45),('maptable2',5.3,6.6),('cardtable',13,10.3),('cloakrack',13.2,.75),
       ('fig:axeman:0:1',2.4,2.6),('fig:fluffling_mage:0:0',2.0,5.2),('fig:knight:0:1',9.6,8.3),('fig:summoner:3:1:m',11.1,7.9)]
    if g>1: L+=[('mapboard',.7,8.4),('cardtable',5.3,10.4),('gear',1.3,10.9),('standard',12,.6) if 0 else ('fig:arcane_archer:2:1',2.2,8.6)]
    if g>2: L+=[('pillarboard',3.7,.8),('maptable2',13.2,13.4),('fig:guardian:0:1:m',8.2,5.4)]
    h.things(L)
    # ---- door of the guild
    h.now=0; h.base(3,15,0,15,0,'l'); porch(h,9.7,15,0)
    w=h.entrance(0,7.6,15); h.block('kante',3,8.2,14.8,15); h.block('kante',11.2,15,14.8,15); h.box(3,7.6,14.8,15,0,26); h.box(7.6+w,15,14.8,15,0,26)
    h.things([('tubtree',6.9,16.6),('tubtree',12.5,16.6)],-44); h.layer('guild')
    h.stairs2(s-1,3,-3,12,15,390); h.layer('stairs')
    # ---- kitchen
    Z=96; h.now=0; h.floor(16,26,-7,0,Z,tile=2); h.room(16,26,-7,0); h.wall('L',16,-7,0,Z,st=KIT); h.wall('R',-7,16,26,Z,st=KIT); h.base(16,26,-7,0,Z,'r'); h.kerb('L',26,-7,0,0) if 0 else h.block('kante',25.8,26,-7,0)
    h.things([dict(h.cut('KU',3,HEARTH,16,-7,Z),front=(16,17.9,-7,-3.6)),h.cut('TA',3,BOTTLES,17.2,-7,Z)]); h.block('herd',16,17.9,-7,-3.6)
    h.things([('vegtable',20.3,-3.1),('key:cook' if 0 else 'fig:cook:0:1',19.9,-4.6),('spices',25,-6),('barrels',16.6,-1)]+([('mugshelf',22.8,-6.6)] if t>1 else [])+([('kegs2',20.2,-6) if 0 else ('ironchest',25.3,-3.4)] if t>2 else []),Z)
    # ---- tavern
    h.now=0; h.floor(15,26,0,15,0,tile=1); h.room(15,26,0,15)
    h.wall('R',0,15.1,22.5,0,h=Z+96,st=PUB); h.wall('R',0,25.5,26,0,h=Z+96,st=PUB)
    for i in range(4): h.box(22.6,25.4,i*.4-.4,i*.4,0,Z-i*24,col=WOOD*1.05)
    h.things([('m:beadpass',24,.0)],Z)
    h.wall('L',15,0,4.2,0,h=116,st=PUB); h.things([('redpass',15,6.2)]); h.wall('L',15,8.2,15,0,h=116,st=PUB)
    L=[('mugshelf',16.5,.45),('mugshelf',18.3,.45),('bar',18.7,3.2),('key:tavern',18.1,2.4),('key:waitress',21.7,5.3),('feasttable',19,8.4),('dinetable',23,8.4),('dinetable',19,12.3),('tubtree',25.2,14.2),('fig:monk:0:1:m',21,7.1)]
    if t>1: L+=[('feasttable',23.2,12.3),('barreltable',25.2,5),('fig:lanternling_warrior:0:1',21.2,10.4)]
    if t>2: L+=[('stage',16.35,13.6),('fig:thief:3:1',16.5,7.4),('fig:fencer:0:1:m',25.2,10.3)]
    h.things(L)
    h.now=0; h.base(15,26,0,15,0,'rl'); h.kerb('L',26,0,15); h.kerb('R',15,15,26); h.layer('tavern')
    return h,(9.7,17)
if __name__=='__main__':
    import house3
    G=dict(inn=inn,lib=house3.lib,craft=house3.craft); ims=[]
    for n in sys.argv[1].split(','):
        for s in map(int,sys.argv[2]):
            h,p=G[n](s); h.check(n+str(s),p,dbg=WORK+f'chk_{n}_{s}.png'); im=h.image(); im.save(WORK+f'flat_{n}_{s}.png'); ims.append(im)
    b=Image.new('RGB',(max(i.width for i in ims),sum(i.height for i in ims))); y=0
    for i in ims: b.paste(i,(0,y)); y+=i.height
    b.resize((b.width*2,b.height*2),0).save(WORK+'preview.png')
