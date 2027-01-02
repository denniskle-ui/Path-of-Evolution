from flat import *
from plans import RUG
RED,BLUE,GOLD,CREAM,GREEN=(156,44,44),(48,74,122),(214,166,74),(226,210,176),(84,120,70)
GUILD=dict(plaster=(228,206,168),timber=(.66,.6,.58),wains=(112,(122,48,42)))
PUB=dict(plaster=(232,196,138),timber=(.74,.68,.66),wains=(92,(122,66,40)),garland=[RED,GOLD,GREEN,CREAM])
KIT=dict(plaster=(236,226,200),wains=(120,(150,168,160)))
SLEEP=dict(plaster=(214,222,206),timber=(.8,.76,.74),wains=(96,(120,150,140)))
OUTW=dict(plaster=(226,204,164),timber=(.62,.56,.54))
def inn(s):
    D=2+3*s; U=390; h=House(-D,26,-7,18.3,(D)*32+2*390+40)
    # ---- upper floor: bedrooms
    h.floor(-D,0,0,12,U,'wood',tint=(.96,.9,.84)); h.floor(-D,-3,12,15,U,'wood',tint=(.96,.9,.84)); h.wall('L',-D,0,15,U,st=SLEEP); h.wall('R',0,-D,0,U,st=SLEEP)
    L=[]
    figs=iter(['brawler','monk','thief'])
    for i in range(s):
        r=-D+1.5+3*i
        for j in range(3):
            l=2.3+4*j; L+=[('bed',r-.1,l+.1),('nightstand',r+1.2,l-1.25)]
    L+=[('vase',-.7,.7),(RUG(100,620,(120,160,150),CREAM,'stripe'),-1.1,6.5)] if s else []
    L+=[('towels',-D+.9,13.6)] if s>1 else []
    L+=[('fern',-D+.8,14.3)]
    h.things([(t[0],t[1],t[2],U) for t in L])
    h.box(-.25,0,0,12,U-40,U+2); h.rail('L',0,0,12,U)
    # ---- outer wall under the upper floor, then the stairs in front of it
    h.base(-D,-3,0,15,0,'l'); h.wall('R',15,-D,-3,0,st=OUTW); h.box(-D,-3,14.75,15,U-40,U+2); h.rail('R',15,-D,-3,U)
    h.wall('R',12,-3,0,0,st=GUILD); h.box(-3,0,11.8,12,U-40,U+2); h.rail('R',12,-3,0,U)
    # ---- guild hall
    h.floor(0,15,0,15,0,'wood',tint=(.9,.8,.72)); h.wall('L',0,0,12,0,st=GUILD); h.wall('R',0,0,15,0,st=dict(GUILD,banners=[('R',560,64,300,130,BLUE,GOLD),('R',820,64,300,130,RED,GOLD)]))
    h.base(-3,3,0,15,0,'l'); h.box(-3.2,-2.95,14.8,15,0,390)
    h.stairs(3,12.2,14.9,0,390)
    h.things([h.cut('GH',3,BOARD,0,1.2),h.cut('GH',3,BOARD,0,4.9)]+([h.cut('GH',3,BOARD,0,-2.2)] if s>2 else [])+[h.cut('GH',3,GOBLETS,0,0),h.cut('GH',3,COUNTER,3.2,0),
      (RUG(300,560,(122,36,38),GOLD,'plain'),9.7,10),('table2',5.2,5.2),('table2',12.8,11.4),('round',5.6,9.4),('maptable',10.4,5),('board',.9,11),('weaponrack',12.8,.9),('standard',.8,1.1),
      ('fig:knight:0:1',7.5,8.2),('fig:summoner:3:1:m',8.8,8.9),('fig:axeman:0:1',2.2,6.8),('fig:fluffling_mage:0:0',1.9,4.1),('fig:guardian:0:1:m',13.2,9.3),('fig:arcane_archer:2:1',4.4,13.2),('fig:scholar:0:1:m',7.6,1.3),('fern',14.3,14.2)])
    # ---- kitchen, four steps up behind the pub
    Z=96; h.floor(16,26,-7,0,Z,tile=2); h.wall('L',16,-7,0,Z,st=KIT); h.wall('R',-7,16,26,Z,st=KIT); h.base(16,26,-7,0,Z,'r')
    h.things([h.cut('KU',3,HEARTH,16,-7,Z),h.cut('TA',3,BOTTLES,17.5,-7,Z),('vegtable',21,-3.3,Z),('mugshelf',23.3,-6.3,Z),('spices',25,-5.8,Z),('fig:cook:0:1',19,-4.6,Z),('cheese',25,-3,Z),('barrels',17.2,-1.2,Z)])
    # ---- pub: low wall with a wide gate to the guild, kitchen passage at the side of the back wall
    h.floor(15,26,0,15,0,tile=1)
    h.wall('R',0,15.3,22.6,0,h=Z+96,st=PUB); h.wall('R',0,25.4,26,0,h=Z+96,st=PUB)
    for i in range(4): h.box(22.6,25.4,-.0+i*.4-.4,i*.4,0,Z-i*24,col=WOOD*1.05)
    h.portal('R',0,22.9,25.1,Z,250)
    h.wall('L',15,0,5,0,h=120,st=PUB); h.portal('L',15,5.3,8.7,0,280); h.wall('L',15,9,15,0,h=120,st=PUB)
    h.things([h.cut('TA',3,BAR,16.2,0),('fig:cook:0:1:m',20.9,1.6),('caskrack',15.8,2.2),('round',18.6,7),('table2',22.4,5.4),('round',23.6,9.4),('flowertable',20,10.3),('table2',17.8,12.6),('stage',22.4,13),('fig:lanternling_warrior:0:1',20.5,7.6),('fig:monk:0:1:m',21.6,10.9),('fig:thief:3:1',16.5,6.8),('tubtree',25.3,14.3),('m:cushionbench' ,25.2,4.2)][:None if s>1 else 9])
    # ---- front edge with the main entrance
    h.base(3,26,0,15,0,'l'); h.base(15,26,0,15,0,'r')
    h.box(3,8,14.8,15,0,26); h.box(11.4,26,14.8,15,0,26); h.box(25.8,26,0,15,0,26)
    h.floor(6.6,12.8,15,18,-44,'grey'); h.base(6.6,12.8,15,18,-44,'rl',depth=64)
    for i in range(2): h.box(8.1,11.3,15+.45*i,15.9-.0,-44,-22 if i else -2) if 0 else None
    h.box(8,11.4,15,15.45,-44,-2,col=STONE); h.box(8,11.4,15.45,15.9,-44,-24,col=STONE)
    h.portal('R',15,8.3,11.1,0,290); h.box(8.15,8.3,15,16.1,0,262,planks=24); h.box(11.1,11.25,15,16.1,0,262,planks=24)
    h.things([('tubtree',7.3,16.6,-44),('tubtree',12.2,16.6,-44)])
    return h
if __name__=='__main__':
    from house2 import lib,craft
    G=dict(inn=inn,lib=lib,craft=craft); ims=[]
    for n in sys.argv[1].split(','):
        for s in map(int,sys.argv[2]): im=G[n](s).image(); im.save(WORK+f'flat_{n}_{s}.png'); print(n,s,im.size); ims.append(im)
    b=Image.new('RGB',(max(i.width for i in ims),sum(i.height for i in ims))); y=0
    for i in ims: b.paste(i,(0,y)); y+=i.height
    b.resize((b.width*2,b.height*2),0).resize((int(b.width*1.5),int(b.height*1.5)),1).save(WORK+'preview.png')
