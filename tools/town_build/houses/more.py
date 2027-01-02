"""Pieces of the sheets IN-SG, IN-RT, IN-EG, IN-TR and counters cut out of the room pictures"""
import plans, house
from plans import sheet,NEW,PIECES
sheet('IN-SG',.66,'bigboard redboard mapboard pillarboard maptable2 cardtable gear cloakrack bedblue bedgreen bedred washstand feasttable dinetable barreltable highbench',gear=(.56,),washstand=(.56,),pillarboard=(.6,74,74))
sheet('IN-RT',.6,'brickwall redpass beadpass hatch bookdivider starpass glasswall ivypass stonewall hoistpass tooldivider pillarlamp',redpass=(.75,16,270,'gate'),starpass=(.75,16,270,'gate'),ivypass=(.75,16,270,'gate'),hoistpass=(.85,16,320,'gate'),beadpass=(.85,16,200,'gate'),pillarlamp=(.7,60,60),hatch=(.75,),glasswall=(.5,16,170))
K=lambda x,y,s,P:[(int(x+a/s),int(y+b/s)) for a,b in P]
CUTS={
 'bar':('TA',[(548,505),(565,498),(600,495),(640,505),(680,540),(682,576),(725,592),(782,618),(850,626),(880,585),(945,585),(945,715),(820,778),(548,642)]),
 'guildbar':('GH',[(548,552),(575,522),(625,508),(708,512),(712,596),(750,615),(840,630),(862,606),(944,622),(944,685),(815,775),(548,628)]),
 'herbtable':('KH',K(400,400,.867,[(38,188),(52,145),(75,125),(95,98),(125,98),(150,120),(178,130),(197,178),(228,172),(260,200),(276,230),(276,305),(205,338),(38,250)])),
 'anvil':('SI',[(434,640),(440,620),(560,572),(584,572),(584,592),(556,640),(588,655),(588,722),(515,770),(438,738),(445,660)]),
 'trough2':('SI',[(558,555),(610,505),(712,556),(712,602),(655,634),(558,588)]),
 'grinder':('SF',[(360,520),(380,470),(440,455),(520,480),(620,510),(610,600),(480,690),(360,640)])}
def cuts():
    from house import M2,cell,polym,pinkish,PCACHE,measure,nd,np
    for n,(c,p) in CUTS.items():
        P=polym(p); m=M2[c+'3']&P; m=nd.binary_opening(m,iterations=1); it=5 if n=='grinder' else 10; m=nd.binary_fill_holes(nd.binary_closing(np.pad(m,it+2),iterations=it))[it+2:-it-2,it+2:-it-2]&P&~pinkish(cell(c,3)) if n!='grinder' else m
        o=measure(c,3,m); ys,xs=np.nonzero(m); y,x=ys.min(),xs.min(); o['m']=(y,x,m[y:ys.max()+1,x:xs.max()+1]); PCACHE[n]=((c,3),o)
if __name__=='__main__':
    from flat import *
    L='table2 round maptable board weaponrack standard armor bar guildbar feastbar herbtable anvil trough2 grinder gemtable worktable bench2 mugshelf caskrack spices cheese barrels kegs2 stove vegtable tubtree fern stage flowertable cushionbench bed nightstand towels vase bookshelf longtable readtable vitrine desk nook telescope cart ironchest scrolls plantstair terrarium herbrack still lemon potting hangbasket herbbed lavender seedbed fountain sunflowers waterbarrel cherry hedge_r hedge_l roses sitbench toolwall flyer gearshelf drafting carousel plankbarrel planks drill brasslamp wood coalrail bellows axerack bath swords ingots crystal jewels treasure horseshoes haycart crates armchair trophies reception lowshelf ladder gear'.split()+[n for n in NEW if NEW[n][0] in('IN-SG','IN-RT')]
    S=Image.new('RGB',(13*150,10*150),(90,90,110)); d=ImageDraw.Draw(S); out=[]
    for i,n in enumerate(L):
        c,o=piece(n); f=o['fp']; w,h=(f[1]-f[0])/64,(f[3]-f[2])/64; my,mx,q=o['m']; src=c if isinstance(c,np.ndarray) else cell(*c); a=src[my:my+q.shape[0],mx:mx+q.shape[1]]; im=Image.fromarray(np.dstack([a,(q*255).astype(np.uint8)]),'RGBA'); k=3
        im=im.resize((max(1,im.width//k),max(1,im.height//k))); x,y=i%13*150+10,i//13*150+14
        # ground outline
        P=lambda r,l:(x+(r-l+512-mx)/k,y+((r+l)/2+485-my)/k)
        S.paste(im,(x,y),im); d.polygon([P(f[0],f[2]),P(f[1],f[2]),P(f[1],f[3]),P(f[0],f[3])],outline=(0,255,255)); d.text((x-8,y-14),f'{n} {w:.1f}x{h:.1f}',fill='yellow')
    S.save(WORK+'pieces.png')
