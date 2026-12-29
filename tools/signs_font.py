"""Signs missing in Jersey 15 (arrows, tick), drawn as pixels: python3 tools/signs_font.py writes assets/fonts/signs.ttf (needs fonttools)."""
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
# pixel drawings, 1 cell = 90 units, bottom row on the baseline (the pixel size of Jersey 15)
G={'▲':["....#....","...###...","..#####..",".#######.","#########"],
'▼':["#########",".#######.","..#####..","...###...","....#...."],
'✓':["........#",".......##","#.....##.","##...##..",".##.##...","..###....","...#....."],
'≥':["##.....","..##...","....##.","..##...","##.....",".......","#######"],
'→':["....#...","....##..","########","....##..","....#..."]}
U=90; fb=FontBuilder(1350,isTTF=True); names=['.notdef']+['u%04X'%ord(c) for c in G]; fb.setupGlyphOrder(names); fb.setupCharacterMap({ord(c):'u%04X'%ord(c) for c in G})
gl={'.notdef':TTGlyphPen(None).glyph()}; m={'.notdef':(600,0)}
for c,r in G.items():
    p=TTGlyphPen(None); lift=1 if c in '▲▼→' else 0
    for y,l in enumerate(reversed(r)):
        x=0
        while x<len(l):
            if l[x]=='#':
                e=x
                while e<len(l) and l[e]=='#': e+=1
                a,b,d,h=x*U+45,(y+lift)*U,e*U+45,(y+1+lift)*U
                p.moveTo((a,b));p.lineTo((a,h));p.lineTo((d,h));p.lineTo((d,b));p.closePath(); x=e
            else: x+=1
    gl['u%04X'%ord(c)]=p.glyph(); m['u%04X'%ord(c)]=(len(r[0])*U+90,45)
fb.setupGlyf(gl); fb.setupHorizontalMetrics(m); fb.setupHorizontalHeader(ascent=1000,descent=-350); fb.setupNameTable(dict(familyName='Evolution Signs',styleName='Regular')); fb.setupOS2(sTypoAscender=1000,sTypoDescender=-350); fb.setupPost(); fb.save('assets/fonts/signs.ttf')
