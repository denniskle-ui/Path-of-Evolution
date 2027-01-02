# part of bake13.py: PART=market LIGHT=day|evening -> the three shells and the bays of tannery and tailor
mq=BQ['Markthalle']
def put_variant(*t):
    v=variants.variant(*t); c=Image.new('RGBA',mq['im'].size); c.paste(v,(mq['shift'],0)); mq['im']=c.transpose(FL) if mq['m'] else c; HS['Markthalle']['im']=mq['im']
mx,my=pos(mq['x'],mq['y']); MB=[round(mx-mq['im'].width/2)-40,round(my-mq['im'].height+2)-20,0,0]; MB[2]=MB[0]+mq['im'].width+120; MB[3]=round(my)+60; MB=[v//2*2 for v in MB]
def bay(n):
    "the bay in the picture of the market, mirrored like the house"
    x,y,w,h=variants.BAY[n]; x+=mq['shift']; x=mq['im'].width-x-w if mq['m'] else x
    return [round(mx-mq['im'].width/2)+x-MB[0],round(my-mq['im'].height+2)+y-MB[1],w,h]
if what=='market':
    for q,m in burn: a=np.asarray(q['im']).copy(); a[m]=0; q['im']=Image.fromarray(a)
    P=70; X0,Y0=MB[0]-P,MB[1]-P; W1,H1=MB[2]-MB[0]+2*P,MB[3]-MB[1]+2*P
    objs[:]=[q for q in objs if (lambda a,b:a+q['im'].width/2-3>X0 and a-q['im'].width/2+3<X0+W1 and b-1>Y0 and b-q['im'].height+5<Y0+H1)(pos(q['x'],q['y'])[0],q.get('yp',pos(q['x'],q['y'])[1]))]
    for q in objs:
        if q.get('yp') is not None: q['yp']-=Y0
    ground=ground[Y0:Y0+H1,X0:X0+W1]; LANDV=LANDV[Y0:Y0+H1,X0:X0+W1]; ox-=X0; oy-=Y0; W,H=W1,H1; yy,xx=np.mgrid[0:H,0:W].astype(np.float32)
    from variants import BAY
    for night in(False,True):
        for sh in(1,2,3):
            o=None; B=[bay('tannery'),bay('tailor')]; bw=[0]*2
            for v in range(4):
                put_variant(sh,v,v); im=compose(night,None).crop((P,P,W-P,H-P))
                if o is None: o=Image.new('RGB',(max(im.width,4*B[0][2]),im.height+B[0][3]+B[1][3])); o.paste(im,(0,0))
                y=im.height
                for x,y_,w,h in B: o.paste(im.crop((x,y_,x+w,y_+h)),(v*w,y)); y+=h
            o.save(OUT+f'market_{"evening" if night else "day"}_{sh}.png')
    json.dump(dict(at=MB,tannery=B[0],tailor=B[1]),open(OUT+'market.json','w')); sys.exit()
put_variant(SHELL,0,0)
