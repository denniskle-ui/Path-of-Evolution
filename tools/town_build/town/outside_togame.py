"""Puts the houses' stages from outside into the game: "outside" in data/town/town.json and assets/town/outside. outside_togame.py [repo]"""
import os, sys; sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')]
from paths import *
import json, re
from PIL import Image
R=os.path.join(sys.argv[1],'') if len(sys.argv)>1 else ROOT; F=R+'data/town/town.json'; rows=[]
os.makedirs(R+'assets/town/outside',exist_ok=True)
for k in('library_garden','inn','craft_yard'):          # back to front: a later picture lies over an earlier one
    for p,v in json.load(open(BAKE+f'outside_{k}.json')).items():
        rows.append('\t\t\t'+json.dumps(dict(id=p,**v)))
        for l in('day','evening'): Image.open(BAKE+f'outside_{p}_{l}.png').save(R+f'assets/town/outside/{p}_{l}.webp',lossless=True,quality=80,method=4)
        Image.open(BAKE+f'outside_{p}_depth.png').save(R+f'assets/town/outside/{p}_depth.png',optimize=True)
s=re.sub(r'\t\t"outside": \[\n.*?\n\t\t\],\n','',open(F).read(),flags=re.S)
s=s.replace('\t\t"evening": {','\t\t"outside": [\n'+',\n'.join(rows)+'\n\t\t],\n\t\t"evening": {',1); json.loads(s); open(F,'w').write(s)
