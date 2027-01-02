"""Writes a house of several areas into the game: togame.py <repo> inn|lib|craft
Every area has its own picture per stage (layers, drawn one over the other), its own people, ways and fires."""
import sys,json,os
from flat2 import *
from inn3 import inn
G=sys.argv[1]; OUT=f'{G}/assets/town/houses'; os.makedirs(OUT,exist_ok=True); RO,LO=11,8; CELL=.5
def small2(cv,al,dep):
    H,W=al.shape; im=np.dstack([cv*al[...,None],al*255.]).astype(np.float32); s=np.stack([np.asarray(Image.fromarray(im[...,c]).resize((W//F,H//F),1)) for c in range(4)],-1); a=s[...,3]>90
    o=np.dstack([np.where(s[...,3:]>1,s[...,:3]*255/np.maximum(s[...,3:],1),0),a*255]).clip(0,255).astype(np.uint8); p=o.astype(int); e=a&~nd.binary_erosion(np.pad(a,2),iterations=2)[2:-2,2:-2]; m=e&(np.minimum(p[...,0],p[...,2])-p[...,1]>45); o[m,:3]=(58,38,26); o[~a]=0
    d=np.where(al,dep,-99); d=d[F//2::F,F//2::F][:H//F,:W//F]; d=np.clip(d+RO+LO,0,250)*a
    return o,np.dstack([np.floor(d),(d%1)*250,d*0]).astype(np.uint8),a
def fires(o):
    b=o.astype(int); hot=(b[...,3]>0)&(b[...,0]>240)&(b[...,1]>190)&(b[...,2]<190)&(b[...,0]-b[...,2]>70); t=nd.binary_dilation(hot,iterations=2); lb,n=nd.label(t); out=[]
    for k,(y,x) in enumerate(nd.center_of_mass(t,lb,range(1,n+1))):
        ar=(lb==k+1).sum()*16
        if ar>500: out.append([round(x),round(y),round(min(12+ar**.5*.32,46)),.85 if ar>3500 else .55])
    return sorted(out,key=lambda f:-f[2])[:14]
SIT=dict(inn=dict(guild=(0,2,3,3),tavern=(0,3,4,5)),library=dict(library=(0,0,0,1),herbalist=(0,0,0,1)),craft_yard={})
def export(name,build,stages,layers,regions,keepers,spots,levels,door,guests,views,staff,beds,extra):
    E=dict(id=name,tile=[32,16],lights=[],evening=dict(ambient=[1,1,1],warm=[0,0,0]),cell=CELL,**extra); E['areas']={}
    for s in stages:
        h,start=build(s,game=True); h.check(name+str(s),start); S_=[h.W//F,h.H//F]; E['size']=S_; E['origin']=[-h.x0/F-(RO-LO)*16,-h.y0/F-(RO+LO)*8]
        N=(26+RO,(22 if name=="craft_yard" else 19)+LO); g=8; R=(np.arange(N[0]*g)+.5)/g-RO; L=(np.arange(N[1]*g)+.5)/g-LO; Fr=np.zeros((len(R),len(L)),bool); ins=lambda b:np.ix_((R>b[0])&(R<b[1]),(L>b[2])&(L<b[3]))
        for b in h.free: Fr[ins(b)]=1
        people=[(n,r,l) for n,r,l in h.staff if n in keepers or n in staff]
        for _,b in h.obs+[(n,(r-.35,r+.35,l-.35,l+.35)) for n,r,l in people]: Fr[ins(b)]=0
        dt=nd.distance_transform_edt(np.pad(Fr,1))[1:-1,1:-1]/g; k=int(CELL*g); ok=dt[k//2::k,k//2::k]>=.3
        lb,n=nd.label(ok); sz=nd.sum(ok,lb,range(1,n+1)); ok=lb==1+int(np.argmax(sz)); print('   Wege',sz.astype(int)[:12])
        rc=(np.arange(ok.shape[0])+.5)*CELL-RO; lc=(np.arange(ok.shape[1])+.5)*CELL-LO
        for area,(files,reg) in layers.items():
            st=dict(layers=[],fires=[])
            for ly in files:
                o,d,a=small2(*h.layers[ly]); ys,xs=np.nonzero(a); y0,y1,x0,x1=ys.min(),ys.max()+1,xs.min(),xs.max()+1; f=f'{name}_{ly}_{s}'
                Image.fromarray(o[y0:y1,x0:x1]).save(f'{OUT}/{f}.png',optimize=True); Image.fromarray(np.dstack([d[y0:y1,x0:x1],a[y0:y1,x0:x1]*255]).astype(np.uint8)).save(f'{OUT}/{f}_depth.png',optimize=True)
                st['layers'].append(dict(name=ly,file=f,at=[int(x0),int(y0)])); st['fires']+=fires(o)
            q=np.array([[ok[i,j] and reg(rc[i],lc[j]) for i in range(len(rc))] for j in range(len(lc))]); rows=[''.join('#' if v else '.' for v in row) for row in q]
            st['grid']=rows; kp=[(n,r,l) for n,r,l in h.staff if keepers.get(n)==area]; st['keeper']=[round(kp[0][1]+RO,2),round(kp[0][2]+LO,2)] if kp else []
            st['staff']=[dict(**(dict(sheet=staff[n][1]) if staff[n][1] else dict(person=staff[n][2] if len(staff[n])>2 else n[4:])),at=[round(r+RO,2),round(l+LO,2)]) for n,r,l in h.staff if n in staff and staff[n][0]==area]
            st['spots']=[[round(r+RO,2),round(l+LO,2),b] for r,l,b in spots[area][s]]; st['guests']=guests[area][s]; v=views[area]; st['view']=[round(h_) for h_ in ((v[0]-v[1])*16-h.x0/F,(v[0]+v[1])*8-v[2]/F-h.y0/F)]
            st['seats']=[dict(at=[round((q['x']-h.x0)/F,1),round((q['y']-h.y0)/F,1)],back=bool(q['back']),flip=bool(q['flip']),depth=round(q['depth']+RO+LO,2),clip=q['clip']) for q in h.seats if reg(*q['at'])]; st['seated']=min(len(st['seats']),SIT[name].get(area,(0,)*4)[s])
            if area in beds: st['beds']=[[round(r+RO,2),round(l+LO,2)] for r,l in beds[area](s)]
            E['areas'].setdefault(area,[None] if stages[0] else []).append(st)
    E['levels']=[[a+RO,c+LO,b+RO,d+LO,round(u/F,1),round(v/F,1),x] for a,b,c,d,u,v,x in levels]; E['door']=[door[0]+RO,door[1]+LO]
    os.makedirs(f'{G}/data/houses',exist_ok=True); t=json.dumps(E,ensure_ascii=False).replace('"grid": [','"grid": [\n').replace('", "','",\n"') if 0 else None
    def w(x,ind=0):
        if isinstance(x,dict) and ind<3: return '{\n'+',\n'.join('\t'*(ind+2)+json.dumps(k)+': '+w(v,ind+1) for k,v in x.items())+'\n'+'\t'*(ind+1)+'}'
        if isinstance(x,list) and ind==2: return '[\n'+',\n'.join('\t'*(ind+2)+w(v,3) for v in x)+'\n'+'\t'*(ind+1)+']'
        if isinstance(x,dict) and 'grid' in x: return json.dumps({k:v for k,v in x.items() if k!='grid'},ensure_ascii=False)[:-1]+', "grid": [\n'+',\n'.join('\t'*(ind+3)+json.dumps(r) for r in x['grid'])+']}'
        return json.dumps(x,ensure_ascii=False)
    open(f'{G}/data/houses/{name}.json','w').write('[\n\t'+w(E)+'\n]\n')
bed=lambda s:[(-(3*s+1.6)+1+3*i,[1.5,5.4,9.3][j]-.75) for i in range(s) for j in range(3)]
if __name__=='__main__' and 'lib' in sys.argv[2:]:
    from house3 import lib
    ls=[(4.5,11.6,0),(1.75,7.7,1),(5.9,6.6,0),(4.6,-2.6,1),(9.3,11.3,1),(6.9,13.4,0)]
    export('library',lib,(0,1,2,3),dict(library=(['library'],lambda r,l:r<12),herbalist=(['herbalist'],lambda r,l:r>=12)),None,{'key:library':'library','key:herbalist':'herbalist'},
      dict(library=[[],ls[:4],ls,ls],herbalist=[[],[(16.6,5.2,1)],[(16.6,5.2,1),(21.9,7.6,0)],[(16.6,5.2,1),(21.0,9.6,0),(18.6,12.2,0)]]),[(0,-7,12,0,96,96,'x'),(4,0,8,1.6,96,0,'y'),(2.4,16.9,9.6,19.4,-44,-44,'x'),(2.4,16,9.6,16.9,0,-44,'y')],(6,18),
      dict(library=[0,2,4,5],herbalist=[0,1,1,2]),dict(library=(6,5,40),herbalist=(17.5,7.5,20)),{'fig:lanternling_spirit_seer:0:1':('library','ai_lanternling_spirit_seer_m'),'fig:naturalist:0:1':('herbalist','','gardener')},{},dict(order=['library','herbalist'],names=['library','herbalist']))
if __name__=='__main__' and 'craft' in sys.argv[2:]:
    from house3 import craft
    ss=[(7.6,4.9,0),(11,16.4,0),(13.9,17.2,0),(10.6,7.2,1)]; ws=[(1.6,18.9,0),(18.4,7.5,1),(5.2,16,1),(4.6,20.9,1)]; shop=lambda r,l:(r>=13 and l<9) or (r<9 and l>=13)
    export('craft_yard',craft,(0,1,2,3),dict(smithy=(['smithy','yard'],lambda r,l:not shop(r,l)),workshop=(['workshop'],shop)),None,{'key:smithy':'smithy','key:workshop':'workshop'},
      dict(smithy=[[],ss[:3],ss,ss],workshop=[[],ws[:3],ws,ws]),[(9,13.9,17,22,-44,-44,'x'),(9,13,17,13.9,0,-44,'y')],(16.5,17),
      dict(smithy=[0,2,3,4],workshop=[0,1,2,3]),dict(smithy=(8,8,30),workshop=(1.5,16.5,20)),{'fig:smith_apprentice:0:1':('smithy','','apprentice'),'fig:gem_cutter:0:1':('workshop','','gem_cutter')},{},dict(order=['smithy','workshop','yard'],names=['smithy','workshop']))
if __name__=='__main__' and 'inn' in sys.argv[2:]:
    sp=lambda *a:[None,*a]; gs=[(2.4,2.6,1),(2.0,5.2,1),(9.3,5.1,1),(10.8,7.4,0),(12.9,8.4,0)]; ts=[(18.6,5.0,1),(23.6,7.2,0),(17,10.3,0),(21,11.4,0),(16.2,8.6,0)]
    export('inn',inn,(1,2,3),dict(healer=(['healer','stairs'],lambda r,l:r<0 or(l>12 and r<3)),guild=(['guild'],lambda r,l:0<=r<15 and l>=0 and not(l>12 and r<3)),tavern=(['tavern'],lambda r,l:r>=15)),None,
      {'key:healer':'healer','key:guild':'guild','key:tavern':'tavern'},dict(healer=sp([(-.9,5,0)],[(-.9,5,0),(-5.1,6.4,0)],[(-.9,5,0),(-8.1,6.4,0),(-5.1,3.4,0)]),guild=sp(gs,gs+[(2.2,8.6,1)],gs+[(2.2,8.6,1),(4.8,1.6,1)]),tavern=sp(ts[:3],ts,ts+[(24.6,10.3,0),(22.6,4.4,0)])),
      [(-11,0,0,12,390,390,'x'),(-11,-3,12,15,390,390,'x'),(-3,3,12,15,390,0,'x'),(15.9,26,-7,0,96,96,'x'),(22.6,25.4,0,1.6,96,0,'y'),(6,13.3,15.9,18.3,-44,-44,'x'),(6,13.3,15,15.9,0,-44,'y')],
      (9.7,17),dict(healer=[0,0,1,1],guild=[0,3,4,5],tavern=[0,2,3,4]),dict(healer=(-2.6,4.6,390),guild=(7.5,7,60),tavern=(20,7,60)),{'fig:cook:0:1':('tavern','','cook'),'key:waitress':('tavern','')},dict(healer=bed),dict(order=['healer','guild','stairs','tavern'],names=['guild','tavern','healer']))
