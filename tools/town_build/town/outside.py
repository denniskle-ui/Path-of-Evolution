# part of bake.py: PART=outside HOUSE=Gasthaus|Bücherei|Handwerkerhof -> every part of the house at every stage, only the pixels that
# differ from the town picture (see stages.py). The pictures of a part stand next to each other, outside_<house>.json says where they belong.
if what=='outside':
    import stages
    hn=os.environ['HOUSE']; q=BQ[hn]; k=stages.NAME[hn]; PAD=stages.PAD
    for o,m in burn: a=np.asarray(o['im']).copy(); a[m]=0; o['im']=Image.fromarray(a)
    base_w,base_h=q['im'].size; cx,cy=pos(q['x'],q['y']); left=round(cx-base_w/2)-PAD; top=round(cy-base_h+2)
    def house(im):
        "a picture of stages.py on the canvas of the house (mirrored like it)"
        c=Image.new(im.mode,(base_w+2*PAD,base_h)); c.paste(im,(q['shift'],-PAD)); return c.transpose(FL) if q['m'] else c
    P=70; X0,Y0=max(0,left-P),max(0,top-P); W1,H1=base_w+2*PAD+2*P,base_h+2*P
    objs[:]=[o for o in objs if (lambda a,b:a+o['im'].width/2-3>X0 and a-o['im'].width/2+3<X0+W1 and b-1>Y0 and b-o['im'].height+5<Y0+H1)(pos(o['x'],o['y'])[0],o.get('yp',pos(o['x'],o['y'])[1]))]
    for o in objs:
        if o.get('yp') is not None: o['yp']-=Y0
    ground=ground[Y0:Y0+H1,X0:X0+W1]; LANDV=LANDV[Y0:Y0+H1,X0:X0+W1]; ox-=X0; oy-=Y0; W,H=W1,H1; yy,xx=np.mgrid[0:H,0:W].astype(np.float32)
    def shots():
        o=[np.asarray(compose(n,None)) for n in(False,True)]; return o+[depth_map()[0]]
    base=shots(); q['shift']+=PAD; x,y=left-X0,top-Y0; S_={}
    for n in stages.stages(k): q['im']=house(stages.stage(k,n)); HS[hn]['im']=q['im']; S_[n]=shots()
    def area(P_):
        m=Image.new('L',(W,H)); m.paste(house(stages.poly(k,P_)),(x,y)); return np.asarray(m)>0
    own=Image.new('L',(W,H)); own.paste(255,(x,y,x+base_w+2*PAD,y+base_h+12)); own=np.asarray(own)>0
    parts=stages.PART_[k]; free=own.copy(); R={}
    for p in parts[1:]: R[p]=area(stages.POLY[p])&own; free&=~R[p]
    R[parts[0]]=free; out={}; far=lambda a,b,t:np.abs(a.astype(int)-b.astype(int)).max(2)>t
    for p in parts:
        M={}
        for n,s in S_.items():
            over=area([stages.OVER[p][n]]) if n in stages.OVER.get(p,{}) else np.zeros((H,W),bool)
            M[n]=[(R[p]&far(a,b,t))|over for a,b,t in zip(s,base,(0,2,0))]
        ys,xs=np.nonzero(np.any([m for l in M.values() for m in l],0)); x0,x1,y0,y1=int(xs.min()),int(xs.max())+1,int(ys.min()),int(ys.max())+1; w,h=x1-x0,y1-y0
        for i,l in enumerate(('day','evening','depth')):
            O=np.zeros((h,w*len(S_),4),np.uint8)
            for c,(n,s) in enumerate(S_.items()):
                a=np.dstack([s[i],np.full((H,W),255,np.uint8)]); a[~M[n][i]]=0; O[:,c*w:(c+1)*w]=a[y0:y1,x0:x1]
            Image.fromarray(O).save(OUT+f'outside_{p}_{l}.png')
        out[p]=dict(at=[x0+X0,y0+Y0],size=[w,h],first=min(S_))
    json.dump(out,open(OUT+f'outside_{k}.json','w')); sys.exit()
