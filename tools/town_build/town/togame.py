"""Puts the baked town into the game: data/town/town.json and assets/town. togame.py [repo]"""
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
from paths import *
import json
from PIL import Image
R=os.path.join(sys.argv[1],'') if len(sys.argv)>1 else ROOT; B=BAKE
J=json.load(open(B+'town.json')); old=json.load(open(R+'data/town/town.json'))[0]
opens={b['id']:b['opens'] for b in old['buildings'] if 'opens' in b}
q=lambda v:json.dumps(v,ensure_ascii=False)
def wrap(items,n,ind): return ',\n'.join('\t'*ind+', '.join(q(i) for i in items[k:k+n]) for k in range(0,len(items),n))
blds=[]
for n,b in enumerate(J['buildings']):
    d=dict(id=b['id'],icon=n); 
    if b['id'] in opens: d['opens']=opens[b['id']]
    d.update(marker=b['marker'],door=b['door']); blds.append('\t\t\t'+q(d))
WHO={('Händler',0):'ai_lanternling_spirit_seer_m',('Laden',0):'ai_warrior_aron_f',('Nähstube',0):'standin_tailor',('Gerberei',0):'standin_trapper',('MS',0):'standin_herbalist',('MS',1):'ai_fluffling_herbalist_m',('MS',2):'standin_axeman',('MS',3):'standin_acrobat',('MV',0):'ai_mage_edrin_f',('MV',1):'standin_scholar',('MV',2):'standin_fencer',('MV',3):'ai_lanternling_spirit_seer_m',('MK',7):'standin_brawler',('SF',12):'ai_archer_fenn_f'}
FUN=['ai_lanternling_spirit_seer_m','ai_fluffling_herbalist_m','standin_acrobat','ai_mage_edrin_f','ai_archer_fenn_f','standin_brawler']; vend=[]
for v in J['vendors']:
    k=tuple(v['src']); d=dict(sheet=WHO.get(k) or FUN.pop(0),at=v['at']); 
    if v['goods']: d['goods']=v['goods']
    vend.append(d)
F=J['flames']; big=max(range(len(F['kinds'])),key=lambda i:F['kinds'][i][2]*F['kinds'][i][3] if F['kinds'][i][3]>40 else 0)
rows=[('id','home'),('tile',[64,32]),('size',J['size']),('origin',J['origin']),('background','#26342c'),('way_home',old['way_home']),('start_focus','hole')]
s='[\n\t{\n'+''.join(f'\t\t"{k}": {q(v)},\n' for k,v in rows)
s+='\t\t"buildings": [\n'+',\n'.join(blds)+'\n\t\t],\n'
s+=f'\t\t"walkers": {q(old["walkers"])},\n\t\t"square": [35, 35, 10],\n\t\t"animals": {q(old["animals"])},\n'
s+='\t\t"vendors": [\n'+',\n'.join('\t\t\t'+q(v) for v in vend)+'\n\t\t],\n'
s+='\t\t"bridges": [\n'+wrap(J['bridges'],5,3)+'\n\t\t],\n'
P=J['paddock']; s+='\t\t"paddock": {"origin": %s, "cell": %s, "rooms": %s, "gates": %s, "grid": [\n%s\n\t\t]},\n'%(q(P['origin']),P['cell'],q(P['rooms']),q(P['gates']),',\n'.join('\t\t\t'+q(g) for g in P['grid']))

M=json.load(open(B+'market.json')); x0,y0,x1,y1=M['at']; g=lambda x,y:[round(27+y+10,2),round(9.1+x+10,2)]; A=lambda p,p3:[g(*p),g(*p),g(*p3)]
mk=dict(at=[x0,y0],size=[x1-x0,y1-y0],bays=dict(tannery=M['tannery'],tailor=M['tailor']),keepers=dict(shop=A((1.05,1.67),(2.0,2.3)),tailor=A((1.05,3.9),(1.05,3.9)),tannery=A((1.05,5.55),(1.05,5.55))),trader=dict(sheet='ai_lanternling_spirit_seer_m',at=A((2.8,1.05),(4.3,2.3))))
s+='\t\t"market": {\n'+',\n'.join(f'\t\t\t"{k}": {q(v)}' for k,v in mk.items())+'\n\t\t},\n'
s+=f'\t\t"evening": {q(old["evening"])},\n'
s+='\t\t"flames": {"frames": %d, "campfire": %d, "kinds": %s, "at": [\n%s\n\t\t]},\n'%(F['frames'],big,q(F['kinds']),wrap(F['at'],8,3))
s+='\t\t"doors": [\n'+wrap(J['doors'],8,3)+'\n\t\t],\n\t\t"lights": [\n'+wrap(J['lights'],8,3)+'\n\t\t],\n'
s+='\t\t"grid": [\n'+',\n'.join('\t\t\t'+q(g) for g in J['grid'])+'\n\t\t]\n\t}\n]\n'
json.loads(s); open(R+'data/town/town.json','w').write(s)
for a,b in(('day','town_day.webp'),('evening','town_evening.webp')): Image.open(B+a+'.png').convert('RGB').save(R+'assets/town/'+b,lossless=True,quality=80,method=4)
os.makedirs(R+'assets/town/market',exist_ok=True)
for n in(1,2,3):
    for l in('day','evening'): Image.open(B+f'market_{l}_{n}.png').convert('RGB').save(R+f'assets/town/market/{l}_{n}.webp',lossless=True,quality=80,method=4)
    Image.open(B+f'market_depth_{n}.png').save(R+f'assets/town/market/depth_{n}.png',optimize=True)
for a,b in(('depth','town_depth'),('icons','town_icons'),('flow','town_water'),('flames','town_flames')): Image.open(B+a+'.png').save(R+f'assets/town/{b}.png',optimize=True)
print(big,F['kinds'])
