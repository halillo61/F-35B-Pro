from parts import *
from ckpath import SCR,KEYS
X=(1,0,0); U3=(0,0,1); Y=(0,1,0)
ANI={}                              # moving controls: animation data, read by genxml.py
RIDE={'throttle':[],'stick':[]}     # switches that travel with a grip
# ---------- main instrument panel: one shell from the thin frame of the display out to the wings and up to the lip ----------
SH_IN=(SCR[0]+.0115,-.1275,SCR[2]+.0092,.016)      # half width, bottom, top, corner radius: under the display frame
SH_OUT=(.3860,-.1500,.1950,.050)     # the same for the edge that meets the wings and forms the lip
def rrect(c,crown=0,n=9,side=9,top=17):
    """outline of a rounded frame, open at the bottom: up the right side, over the top, down the left side. (y,u)"""
    w,b,t,r=c; R=[(w,b+(t-r-b)*k/(side-1)) for k in range(side)]+[(w-r+r*math.cos(a),t-r+r*math.sin(a)) for a in [math.pi/2*k/n for k in range(1,n)]]
    T=[((w-r)*(1-2*k/(top-1)),t) for k in range(top)]; P=R+T+[(-y,u) for y,u in R[::-1]]
    return [(y,u+crown*max(0,1-(y/w)**2)*max(0,min(1,(u-.1)/.05))) for y,u in P]
def sheet(name,rows,m,mx,to):
    """open surface through rows of points, one material, smooth, facing the point 'to'"""
    bm=bmesh.new(); G=[[bm.verts.new(p) for p in r] for r in rows]
    for a,b in zip(G,G[1:]):
        for k in range(len(a)-1): bm.faces.new((a[k],a[k+1],b[k+1],b[k]))
    o=obj(name,bm,fpair(m),mx); d=sum((Vector(to)-p.center).dot(p.normal)*p.area for p in o.data.polygons)
    if d<0: o.data.flip_normals()
    for p in o.data.polygons: p.use_smooth=True
    return o
def lip_x(u): return .0865+.0095*max(0,min(1,(u-.10)/.08))
def hood(mx):
    """the shell. A single open sheet: in the EO-DAS look-through every further surface behind another one would darken the outside view."""
    I,O=rrect(SH_IN),rrect(SH_OUT,.004); R=[[] for _ in range(12)]
    for (y0,u0),(y1,u1) in zip(I,O):
        x1=lip_x(u1); d=Vector((y1-y0,u1-u0)); d.normalize(); up=max(0,min(1,(u1-.10)/.03))   # up: 0 beside the wings, 1 at the free lip
        for k,(a,b) in enumerate(((0,0),(.05,0),(.10,.025),(.22,.12),(.45,.36),(.70,.65),(.90,.90),(1,1))): R[k].append((.004+(x1-.004)*b,y0+(y1-y0)*a,u0+(u1-u0)*a))
        for k,(o,b) in enumerate(((.0030,.0012),(.0060,-.0015),(.0074,-.0070),(.0074,-.0170))): R[8+k].append((x1+b*up-.004*(1-up)*(k+1),y1+d.x*o*up,u1+d.y*o*up))
    L=[sheet('hood',R,'hood',mx,(.9,0,.17))]
    for e in (0,-1): L.append(sheet('ret',[[r[e] for r in R[:8]],[(r[e][0]-.014,r[e][1],r[e][2]-.003) for r in R[:8]]],'hood',mx,(.3,0,-.9)))   # turned edge at the lower ends
    for s in (-1,1):                              # flush fasteners on the cheeks
        for u in (.075,-.010,-.095): L.append(screw((.004+.0825*.47+.0004,s*(SH_IN[0]+(SH_OUT[0]-SH_IN[0])*.555),u-.012*(u<-.05)),(SH_OUT[0]-SH_IN[0],-s*.0790,0),.0034,mx))
    return L
def deck(mx):
    """upper side of the panel, from the lip to the windscreen arch (cockpit frame)"""
    ip=lambda x,xs,ys:float(__import__('numpy').interp(x,xs,ys)); A,B=[],[]
    for y,u in rrect(SH_OUT,.004):
        if u<.085: continue
        q=mx@Vector((lip_x(u)-.013,y+math.copysign(.0060,y)*(1 if abs(y)>.34 else 0),u+(.0060 if abs(y)<.38 else 0))); a=abs(y)/.386; A.append(q)
        if a<.999: yy=a*.425; B.append(Vector((ip(yy,(0,.19,.28,.36,.39,.43),(-5.918,-5.900,-5.875,-5.845,-5.825,-5.760)),math.copysign(yy,y),ip(yy,(0,.19,.28,.36,.39,.43),(.904,.878,.849,.814,.789,.775)))))
        else: t=(.14-u)/.055; B.append(Vector((-5.765+.135*t,math.copysign(.425+.040*t,y),.777-.067*t)))
    return sheet('deck',[A]+[[a.lerp(b,t)+Vector((0,0,.006*math.sin(math.pi*t))) for a,b in zip(A,B)] for t in (.25,.5,.75)]+[B],'glare',I4,(-5.6,0,3))
def frame(mx):
    """thin frame round the display, screen slightly recessed; four objects that meet in the corners"""
    w,b,t,r=SCR[0]+.012,-.1290,SCR[2]+.0098,.018; n=8; W,Bt,Tp,ri=SCR[0]+.0003,SCR[1]-.0002,SCR[2]+.0002,.006; C=[]
    for (sy,su,a0) in ((1,-1,-90),(1,1,0),(-1,1,90),(-1,-1,180)):
        for k in range(n+1):
            a=math.radians(a0+90*k/n); c,s_=math.cos(a),math.sin(a)
            C.append(((sy*(W-ri)+ri*c,(Tp-ri if su>0 else Bt+ri)+ri*s_),(sy*(w-r)+r*c,(t-r if su>0 else b+r)+r*s_)))
    h=n//2; N=len(C); out={}
    for nm,i,j in (('pcd_bezel_right',h,n+1+h),('pcd_bezel_top',n+1+h,2*(n+1)+h),('pcd_bezel_left',2*(n+1)+h,3*(n+1)+h),('pcd_bezel',3*(n+1)+h,N+h)):
        R=[[] for _ in range(6)]
        for k in range(i,j+1):
            (y0,u0),(y1,u1)=C[k%N]; f=.0095+.0030*max(0,min(1,(u0+.100)/.03)); m=lambda q:(y0+(y1-y0)*q,u0+(u1-u0)*q)
            for g,(x,q) in enumerate(((.0071,0),(f-.0008,.10),(f,.24),(f,.80),(f-.0018,.97),(-.008,1))): R[g].append((x,*m(q)))
        out[nm]=sheet(nm,R,'black',mx,(.9,0,0))
    return out
def build(sc):
    G={}   # name -> (object, file, tex, moving)
    def put(name,objs,f,tex,mov=False,mx=None): G[name]=(join(name,objs,mx),f,tex,mov)
    ck={o['name']:o for o in aclib.load(M+'Cockpit.ac')[1]}; pc={o['name']:o for o in aclib.load(M+'Instruments/PCD/pcd_3d.ac')[1]}
    P=PCD
    def old(d,n,m,mx=None,b=0,sel=None):
        o,_=mk(d[n],mx); me=o.data; bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5)
        if sel: bmesh.ops.delete(bm,geom=[f for f in bm.faces if not sel(f)],context='FACES')
        if b: bev(bm,b,1,40)
        bm.to_mesh(me); bm.free(); me.materials.clear()
        for q in (fpair(m) if isinstance(m,str) else m): me.materials.append(q)
        return o
    # ================= tub =================
    t=old(ck,'cockpit',[MT('struct'),MT('struct',True),MT('glare'),MT('dark')],b=.0025,sel=lambda f:not (f.calc_center_median().z>.755 and f.calc_center_median().x<-5.45 and abs(f.calc_center_median().y)<.395))   # without the old coaming
    for p in t.data.polygons:
        c=p.center
        if c.z>.79 and c.x<-5.36: p.material_index=2
        elif abs(c.y)<.36 and c.z<.6: p.material_index=3
    T=[t,deck(P)]
    ys=[(-5.86,.40),(-5.62,.462),(-5.5,.505),(-5.4,.532),(-5.3,.552),(-5.1,.583),(-4.9,.594),(-4.7,.603),(-4.5,.606),(-4.26,.606)]
    yt=[(-5.86,.37),(-5.62,.455),(-5.5,.50),(-5.4,.53),(-5.3,.553),(-5.1,.592),(-4.9,.622),(-4.7,.648),(-4.5,.672),(-4.26,.70)]
    up=lambda x:.020*min(1,max(0,(x+4.78)/.2))   # the fuselage structure behind rises aft
    for s in (-1,1):
        # side wall liner: lower wall, sill shelf, rubber seal
        bm=bmesh.new(); rows=[]
        for (x,y),(_,y2) in zip(ys,yt): rows.append([bm.verts.new((x,s*q,z)) for q,z in ((y,.40),(y,.57),(y-.004,.60),(y-.004,.735+up(x)),(y2,.752+up(x)),(y2+.004,.79))])
        for a,b in zip(rows,rows[1:]):
            for i in range(5): f=bm.faces.new((a[i],b[i],b[i+1],a[i+1])); f.material_index={0:0,1:0,2:0,3:0,4:2}[i]
        w=obj('liner',bm,[MT('struct'),MT('struct',True),MT('rubber')])
        w.data.update(); c=w.data.polygons[2]
        if c.normal.y*s>0: w.data.flip_normals()
        T.append(w)
        wall=lambda x:float(__import__('numpy').interp(x,[a for a,_ in ys],[b for _,b in ys]))-.004
        T.append(tube([(x,s*(float(__import__('numpy').interp(x,[a for a,_ in yt],[b for _,b in yt]))-.004),.756+up(x)) for x in [-5.5+k*.06 for k in range(21)]],.006,'rubber',8))
        # plain skin with panel joints; left and right are not alike
        for x in ((-5.02,-4.60) if s<0 else (-4.74,)): T.append(box(x-.0007,x+.0007,s*(wall(x)-.0004),s*(wall(x)+.004),.425,.733,'dark',0))
        for x,z in (((-5.24,.70),(-5.12,.716),(-4.92,.712),(-4.72,.716),(-5.04,.50),(-4.62,.60)) if s<0 else ((-5.26,.71),(-5.05,.718),(-4.83,.715),(-4.76,.52),(-4.70,.64),(-4.60,.70))): T.append(screw((x,s*(wall(x)-.0005),z),(0,-s,0),.0036))
        if s>0:
            T.append(box(-4.71,-4.56,s*(wall(-4.65)-.003),s*(wall(-4.65)+.006),.50,.66,'dark',.002)); T.append(tube([(-4.705,s*(wall(-4.7)-.004),.655),(-4.565,s*(wall(-4.6)-.004),.655)],.003,'struct',8))
            T.append(box(-5.235,-5.075,s*(wall(-5.16)-.030),s*(wall(-5.16)+.01),.420,.445,'struct',.004))
        # console inner side: screws and a stiffener
        for x in [-5.24+k*.105 for k in range(9)]: T.append(screw((x,s*.380,.385),(0,-s,0),.0035))
        T.append(box(-5.30,-4.32,s*.372,s*.381,.335,.350,'struct',.0015))
    # floor, front bulkhead, heel plates
    T.append(box(-5.90,-4.30,-.38,.38,.176,.188,'floor',0)); T.append(box(-5.90,-5.885,-.40,.40,.18,.62,'dark',0))
    for y in (-.22,.22):
        T.append(box(-5.50,-5.25,y-.085,y+.085,.188,.193,'dmetal',.0015))
        for k in range(7): T.append(box(-5.48+k*.034,-5.472+k*.034,y-.075,y+.075,.193,.1955,'rubber',.0008))
        for a in (-.078,.078):
            for x in (-5.492,-5.258): T.append(screw((x,y+a,.193),U3,.004))
    lw=lambda s:sorted((s*.3625-.0087,s*.3845-(.0087 if s<0 else 0)))   # lower side walls: centred on the display, which sits 8.7 mm off the middle; they end below its frame
    for s in (-1,1): T+=[prism([(-5.89,.362),(-5.43,.362),(-5.43,.592),(-5.487,.5855),(-5.89,.4620)],*lw(s),'struct',.001,axis='y'),box(-5.44,-5.290,*lw(s),.362,.4165,'struct',.001),box(-5.44,-5.374,*lw(s),.40,.452,'struct',.001)]
    put('cockpit',T,'C','tub')
    # corrugated footwell walls (as in the reference photograph)
    F=[]
    for s in (-1,1):
        prof=[]; n=13
        for k in range(n):
            z=.200+k*.0162; prof+=[(s*.376,z),(s*.368,z+.004),(s*.368,z+.0098),(s*.376,z+.0138)]
        bm=bmesh.new(); A=[bm.verts.new((-5.86,y,z)) for y,z in prof]; B=[bm.verts.new((-5.385,y,z)) for y,z in prof]
        for i in range(len(prof)-1): bm.faces.new((A[i],B[i],B[i+1],A[i+1]))
        o=obj('cor',bm,fpair('dark')); 
        if sum(p.normal.y*p.area for p in o.data.polygons)*s>0: o.data.flip_normals()
        F.append(o); F.append(box(-5.388,-5.372,s*.360,s*.381,.19,.412,'struct',.002))
    put('footwell_ribs',F,'C','tub')
    put('pedal_deck',[old(ck,'pedal_deck','floor')],'C','tub')
    # ================= seat =================
    seat=old(ck,'seat',[MT('fabric'),MT('leather'),MT('dark')]); bpy.context.view_layer.update()
    for p in seat.data.polygons:
        c=p.center
        if c.z<.30 or (c.x>-4.45 and c.z<.55): p.material_index=2
        elif c.z>1.12: p.material_index=1
    from mathutils.bvhtree import BVHTree
    bv=BVHTree.FromPolygons([v.co for v in seat.data.vertices],[p.vertices for p in seat.data.polygons])
    def down(x,y): h=bv.ray_cast(Vector((x,y,.80)),Vector((0,0,-1))); return h[0].z if h[0] else .32
    def fwd(y,z): h=bv.ray_cast(Vector((-5.2,y,z)),Vector((1,0,0))); return h[0].x if h[0] else -4.6
    def ribbon(pts,w,wid,m='web',th=.0028):
        bm=bmesh.new(); R=[]; P_=[Vector(p) for p in pts]
        for i,p in enumerate(P_):
            t=(P_[min(i+1,len(P_)-1)]-P_[max(i-1,0)]).normalized(); wv=Vector(wid(i) if callable(wid) else wid); wv=(wv-t*wv.dot(t)).normalized(); n=t.cross(wv); n=n if n.dot(Vector((-.35,0,1)))>0 else -n
            R.append([bm.verts.new(p+wv*a*w/2+n*b*th) for a,b in ((-1,0),(-1,1),(-.93,1.25),(.93,1.25),(1,1),(1,0))])
        for a,b in zip(R,R[1:]):
            for i in range(6): bm.faces.new((a[i],b[i],b[(i+1)%6],a[(i+1)%6]))
        bm.faces.new(R[0]); bm.faces.new(R[-1]); return obj('rib',bm,fpair(m))
    H=[]; BX,BY=-5.02,0
    zb=max(down(BX+a,b) for a in (-.03,0,.03) for b in (-.03,0,.03))+.020
    lp=lambda a,b,n:[a+(b-a)*k/(n-1) for k in range(n)]
    for s in (-1,1):
        # crotch straps, lap straps, shoulder straps
        H.append(ribbon([(x,y,down(x,y)+.0035+(.012 if i>8 else 0)) for i,(x,y) in enumerate(zip(lp(-5.27,BX-.02,11),lp(s*.075,s*.042,11)))],.040,(0,1,0)))
        xs=lp(BX,-4.90,12); yy=lp(s*.035,s*.235,12); H.append(ribbon([(x,y,max(down(x,y)+.004,(zb-.004) if i<2 else 0)) for i,(x,y) in enumerate(zip(xs,yy))],.044,(1,0,0)))
        pts=[]
        for k in range(8): x=BX+.02+k*.016; y=s*(.035+k*.006); pts.append((x,y,max(zb-.004 if k<2 else 0,down(x,y)+.005)))
        for z in lp(.56,1.10,14): y=s*(.080+(z-.5)*.07); pts.append((fwd(y,z)-.006,y,z))
        H.append(ribbon(pts,.046,(0,1,0)))
        q=pts[14]; H.append(box(q[0]-.012,q[0]+.004,q[1]-.029,q[1]+.029,q[2]-.018,q[2]+.018,'dmetal',.002)); H.append(box(q[0]-.015,q[0]-.010,q[1]-.020,q[1]+.020,q[2]-.004,q[2]+.004,'steel',.001))
        # piping seams on the cushion
        H.append(tube([(x,s*(.150+.030*math.sin((x+5.35)*7)),down(x,s*(.150+.030*math.sin((x+5.35)*7)))+.0006) for x in lp(-5.36,-4.93,26)],.0017,'leather',6))
        H.append(tube([(fwd(s*.15,z)-.0004,s*.15,z) for z in lp(.62,1.05,18)],.0017,'leather',6))
        # restraint and hose bundle beside the cushion
        if s>0: H.append(tube([(-5.24+.05*k,s*(.318+.012*math.sin(k*1.3)),.335+.05*math.sin(k*.55+.4)) for k in range(12)],.011,'rubber',10))
        if s>0: H.append(tube([(-5.20+.05*k,s*(.342+.008*math.sin(k*1.1+1)),.325+.035*math.sin(k*.5)) for k in range(12)],.006,'dmetal',8))
        H.append(box(-5.24,-4.62,s*.300,s*.352,.255,.300,'dark',.003))
    H.append(tube([(down and x,0,down(x,0)+.0005) for x in lp(-5.10,-5.07,3)],.0015,'leather',6))
    put('seat',[seat],'C','seat')
    bz=zb; b0=[lathe([(-.016,.036),(-.002,.041),(.006,.041),(.0085,.038),(.0085,.012),(.0125,.0115),(.0135,.010),(.0135,0)],(BX,BY,bz),(-.12,0,1),'dmetal',36)]
    w,h=.09,.09; n=Vector((-.12,0,1)).normalized(); V=Vector((-1,0,-.12)).normalized(); O=Vector((BX,BY,bz))+n*.0092-Vector((0,1,0))*.045-V*.045
    bm=bmesh.new(); r=[bm.verts.new(O+Vector((0,1,0))*(.045+a*math.cos(q))+V*(.045+a*math.sin(q))) for a in (.0375,.0130) for q in [2*math.pi*k/32 for k in range(32)]]
    for k in range(32): bm.faces.new((r[k],r[(k+1)%32],r[32+(k+1)%32],r[32+k]))
    im=bpy.data.images.load(S+'dec/buckle.png'); m=mat('dec:buckle'); nodes_for(m,(*MATS['dmetal'][:1],.1,.12,.2,(150,150,140),.6,'metal'),dec=(im,O,Vector((0,1,0)),V,w,h))
    o=obj('bk',bm,[m,m]); 
    if o.data.polygons[0].normal.z<0: o.data.flip_normals()
    H+=b0+[o]; put('harness',H,'C','seat')
    # ejection loop
    zc=down(-5.27,0); C=Vector((-5.262,0,max(zc,.355)+.010)); E=[]
    m=mat('loopy'); nodes_for(m,MATS['loopy'],stripe=(None,None,82)); rg=[]
    for k in range(41):
        a=math.radians(-62+k*(304/40)); r=.040*(1+.12*math.cos(a-math.pi/2)); rg.append(C+Vector((-.42,0,.907))*(.040+r*math.sin(a))+Vector((0,1,0))*r*math.cos(a)*1.05)
    L_=tube(rg,.0062,'yellow',12); L_.data.materials.clear(); L_.data.materials.append(m); E+=[L_,box(C.x-.018,C.x+.020,-.034,.034,C.z-.030,C.z+.012,'black',.003),box(C.x-.012,C.x+.030,-.055,.055,C.z-.034,C.z-.018,'dmetal',.002)]
    E+=[screw((C.x+.012,s*.044,C.z-.018),U3,.004) for s in (-1,1)]
    put('eject_loop',E,'C','ctl')
    # ================= consoles =================
    zf=.4175; UP=(0,0,1); FW=(-1,0,0); AFT=(1,0,0)
    def ctl(name,objs,f,**a):
        """a control that moves: own object, animation data for genxml.py"""
        put(name,objs,f,'pnl' if f=='P' else 'ctl',True,mx=P if f=='P' else None); ANI[name]=dict(file=f,**a)
    def sw(name,p,n,up,f,prop,span=48,off=-24,L=.021,big=False,m='steel',store=None,mx=I4,inv=False):
        """two-position bat switch, drawn upright and tilted by its animation"""
        a,b=toggle(p,n,up,mx,L=L,tilt=0,big=big,m=m); put(name+'_base',[a],f,'pnl' if f=='P' else 'ctl',mx=P if f=='P' else None); ax=Vector(n).cross(Vector(up)).normalized()
        ctl(name,[b],f,kind='rotate',center=tuple(Vector(p)+Vector(n)*.004),axis=tuple(ax),factor=span*(-1 if inv else 1),offset=off*(-1 if inv else 1),prop=prop)
    def rot(name,objs,p,n,f,prop,factor,offset=0): ctl(name,objs,f,kind='rotate',center=tuple(p),axis=tuple(-Vector(n)),factor=factor,offset=offset,prop=prop)
    def key(name,objs,n,f,depth=.0016): ctl(name,objs,f,kind='translate',axis=tuple(-Vector(n)),factor=depth,offset=0,prop='f35/cockpit/press/'+name)
    def guard(c,n,up,side,mx=I4,w=.013,l=.036,h=.014,open_=0):
        """red switch guard: a rounded channel lying along 'up'"""
        c,n,up,side=map(Vector,(c,n,up,side)); prof=[(-l/2,0),(l/2,0),(l/2,h*.55),(l*.36,h),(-l*.30,h*.92),(-l/2,h*.5)]; bm=bmesh.new()
        A=[bm.verts.new(c+up*a+n*b-side*w/2) for a,b in prof]; B=[bm.verts.new(c+up*a+n*b+side*w/2) for a,b in prof]; bm.faces.new(A); bm.faces.new(B[::-1])
        for i in range(len(prof)): bm.faces.new((A[i],B[i],B[(i+1)%len(prof)],A[(i+1)%len(prof)]))
        bev(bm,.0014,2); return obj('g',bm,fpair('red'),mx)
    # left: throttle quadrant plate with the slide track, reaching to the end of the console
    TX,TY=-4.620,-.512; ct=lambda u,v,z=zf:(TX-v/1000,TY+u/1000,z)
    put('throttle base',[plate('C_thr',(TX,TY,zf),Y,FW,UP,t=.008)],'C','ctl')
    R=[box(ct(0,585)[0],ct(0,239)[0],ct(42+s*5.6,0)[1]-.0005,ct(42+s*5.6,0)[1]+.0005,zf-.006,zf+.0010,'dmetal',.0003) for s in (-1,1)]
    R+=knob(ct(14,96),UP,.0062,.013,m='black',ptr=(-1,-.4,0),flutes=9); put('throttle_rail',R,'C','ctl')
    put('deco_incep_thr',[guard(ct(14,166),UP,FW,Y,w=.013,l=.048)],'C','ctl')
    # raised inboard box: rudder trim, FCS/engine reset, canopy switch on its aft face
    x0,x1=-5.288,-5.050; y0,y1=-.4215,-.3815; zt=zf+.012
    A=[prism([(x0,.395),(x0,zt),(x1,zt),(x1+.030,.395)],y0,y1,'struct',.0022,axis='y'),plate('C_rud',(x1-.012,y0+.001,zt+.0012),Y,FW,UP,t=.0030)]
    cr=lambda u,v:(x1-.012-v/1000,y0+.001+u/1000,zt+.0012)
    def hoop(u,v,along,w=.022):       # finger guards beside the switches
        c=Vector(cr(u,v)); d=Vector(along); return tube([c-d*w/2,c-d*w/2+Vector((0,0,.006)),c-d*w*.33+Vector((0,0,.0095)),c+d*w*.33+Vector((0,0,.0095)),c+d*w/2+Vector((0,0,.006)),c+d*w/2],.0021,'knob',8)
    A+=[hoop(19,184,Y),hoop(19,144,Y),hoop(5.5,96,FW),hoop(32.5,96,FW)]
    sw('sw_rud_trim',cr(19,160),UP,Y,'C','f35/cockpit/trim-lever',span=24,off=0,L=.014,store=A)
    sw('sw_fcs_reset',cr(19,96),UP,FW,'C','f35/cockpit/press/sw_fcs_reset',span=26,off=0,L=.014,store=A)
    nf=Vector((zt-.395,0,.030)).normalized(); uf=Vector((-.030,0,zt-.395)).normalized(); lo=Vector((x1+.030,y0+.002,.395))+nf*.0008+uf*.0005
    A.append(plate('C_cnp',lo,Y,uf,nf,t=.0015,extra='struct')); sw('sw_canopy',lo+Vector(Y)*.018+uf*.016,nf,uf,'C','f35/cockpit/canopy-switch',L=.016,m='steel',store=A)
    put('console_strip_L',A,'C','ctl'); A=[]
    # outboard panels
    y0=-.615; A.append(box(-5.260,-4.600,y0,y0+.100,.411,.4155,'struct',.0004)); A.append(plate('C_L',(-4.602,y0+.002,.4185),Y,FW,UP,t=.004,extra='struct')); cl=lambda u,v,z=.4185:(-4.602-v/1000,y0+.002+u/1000,z)
    A.append(plate('C_eng',cl(20,48,.4205),Y,FW,UP,t=.003)); ce=lambda u,v:cl(20+u,48+v,.4205)
    # DEFOG lever, VS BIT, ENGINE switch under its guard
    ctl('defog_lever',[tube([cl(43,440,.412),cl(43,440,.436),cl(40,443,.446)],.0022,'dmetal',8),lathe([(-.004,.0062),(-.002,.0078),(.014,.0078),(.0165,.0062),(.0165,0)],cl(48,444,.447),(0,-1,0),'black',18)],'C',kind='translate',axis=FW,factor=.075,offset=0,prop='f35/cockpit/defog')
    A.append(lathe([(0,.0095),(.002,.0095),(.002,.0078)],ce(28,146),UP,'black',24)); key('sw_vs_bit',[lathe([(0,.0076),(.0040,.0076),(.0050,.0066),(.0050,0)],ce(28,146),UP,'white',24)],UP,'C')
    sw('sw_engine',ce(32,72),UP,(0,-1,0),'C','f35/cockpit/engine-switch',L=.020,big=True,store=A)
    for s in (-1,1): A.append(box(ce(32+s*17,44)[0]-.003,ce(0,44)[0]+.003,ce(32+s*17,0)[1]-.0013,ce(32+s*17,0)[1]+.0013,.4205,.4300,'dmetal',.0006))
    ctl('sw_engine_guard',[guard(ce(32,58),UP,Y,FW,w=.017,l=.032,h=.017)],'C',kind='rotate',center=ce(32,44),axis=(0,1,0),factor=-105,offset=0,prop='f35/cockpit/engine-guard')
    put('console_panel_L',A,'C','ctl')
    # seat side, left: back-up oxygen panel and kit release
    A=[box(-5.075,-4.885,-.372,-.322,.300,.3655,'dark',.003),plate('C_bos',(-4.905,-.3685,.3675),Y,FW,UP,t=.002)]; cb=lambda u,v:(-4.905-v/1000,-.3685+u/1000,.3675)
    A+=knob(cb(21,124),UP,.0085,.010,m='black',ptr=(-1,0,0),flutes=8)+knob(cb(23,56),UP,.0095,.011,m='black',ptr=(-1,.5,0),flutes=8)+[tube([cb(38,20),cb(44,40)[:2]+(.382,),cb(44,130)[:2]+(.390,)],.0035,'dmetal',8)]
    A+=[plate('C_kit',(-4.915,-.3215,.3900),Y,FW,UP,t=.010),lathe([(0,.0055),(.006,.0055),(.007,.004),(.007,0)],(-5.052,-.314,.390),UP,'steel',14)]
    put('deco_bos',A,'C','ctl')
    # throttle grip: a broad smooth palm rest with an upright head at its front, as in the reference video
    g=Vector((-4.905,TY+.042,zf)); e=lambda c,r,q=(0,0,0):(g+Vector(c),r,q)
    TH=[blob([e((.040,0,.062),(.046,.041,.024),(0,12,0)),e((.022,0,.071),(.052,.0425,.028),(0,15,0)),e((.002,0,.080),(.048,.040,.030),(0,19,0)),e((-.018,.001,.090),(.040,.035,.029),(0,24,0)),e((-.034,.001,.099),(.032,.029,.027),(0,30,0)),e((-.046,.002,.110),(.024,.024,.025),(0,38,0)),e((-.054,.002,.122),(.019,.021,.022),(0,20,0)),e((-.060,.002,.134),(.0165,.0190,.018),(0,-4,0)),
        e((-.064,0,.104),(.014,.017,.020),(0,20,0))],faces=5600,vox=.0022,smooth=22)]
    TH.append(box(g.x-.012,g.x+.026,g.y-.0045,g.y+.0045,zf-.004,zf+.052,'dmetal',.001)); TH.append(box(g.x-.030,g.x+.034,g.y-.0060,g.y+.0060,zf+.0004,zf+.0040,'black',.001))
    tree=lambda o:BVHTree.FromPolygons([v.co for v in o.data.vertices],[p.vertices for p in o.data.polygons])
    tt=tree(TH[0]); bp=lambda c,d:(lambda h:(h[0],h[1]))(tt.ray_cast(g+Vector(c)+Vector(d).normalized()*.2,-Vector(d).normalized()))
    def stud(c,d,parts,store,bv=bp):
        p,n=bv(c,d)
        if p is None: print('MISS',c,d); return
        for f in parts: store.append(f(p-n*.001,n))
    def hat(r=.0068,m='key',cross=True):
        return [lambda p,n:lathe([(0,r*1.35),(.0022,r*1.35),(.0028,r*1.05),(.0028,r*.62),(.0062,r*.55),(.0068,r*.95),(.0092,r*1.0),(.0104,r*.85),(.0098,r*.3),(.0098,0)],p,n,m,20,flutes=4,fd=.10)]
    def btn(r=.0052,m='key',h=.005): return [lambda p,n:lathe([(0,r*1.4),(.0016,r*1.4),(.0016,r*1.08),(.0008,r*1.05)],p,n,'black',20),lambda p,n:lathe([(0,r),(h*.8,r),(h,r*.85),(h*.94,0)],p,n,m,20)]
    TS=[]      # clickable switches ride on the grip: same slide animation, own names
    def tstud(name,c,d,parts): L_=[]; stud(c,d,parts,L_); put(name,L_,'C','ctl',True); RIDE['throttle'].append(name)
    tstud('thr_range',(-.062,.002,.14),(0,0,1),[lambda p,n:lathe([(0,.0085),(.003,.0085),(.004,.0105),(.012,.0105),(.0135,.009),(.0135,0)],p,n,'black',24,flutes=6,fd=.08)])
    tstud('thr_spdbrk',(-.046,.024,.108),(-.1,1,.35),[lambda p,n:lathe([(0,.0085),(.0015,.0085),(.0015,.007),(.004,.0062),(.008,.0072),(.0105,.0066),(.0105,0)],p,n,'black',20,flutes=5,fd=.10)])
    tstud('thr_radar',(-.022,.036,.090),(0,1,.35),hat(.0066,'black'))
    for c,d,k in (((-.075,-.012,.106),(-1,0,.3),btn(.0050)),((-.075,.010,.104),(-1,0,.3),hat(.0052)),((-.066,-.012,.128),(-.6,-1,.2),btn(.0046))): stud(c,d,k,TH)
    # aft end: small lever and knob
    stud((.070,-.018,.050),(1,-.1,.25),[lambda p,n:lathe([(0,.0052),(.004,.0052),(.004,.0024),(.020,.0024),(.021,.0016),(.021,0)],p,n,'steel',12)],TH); stud((.070,.004,.050),(1,.1,.2),[lambda p,n:lathe([(0,.0058),(.008,.0058),(.0095,.0045),(.0095,0)],p,n,'black',16,flutes=6)],TH)
    put('throttle',TH,'C','ctl',True)
    # right: side stick on its black pedestal
    st=[plate('C_stk',(-4.865,.388,zf),Y,FW,UP,t=.008),box(-5.300,-4.862,.3795,.3885,.300,zf-.0004,'black',.0012)]
    st+=[box(-5.180,-4.985,.396,.506,zf,zf+.0085,'black',.003),lathe([(0,.043),(.004,.043),(.006,.038),(.009,.038)],(-5.10,.452,zf+.0085),UP,'black',36)]+[screw((x,y,zf+.0085),UP,.0028,m='black') for x in (-5.172,-4.993) for y in (.403,.499)]
    st+=[box(-5.095,-4.995,.508,.546,zf-.002,.4395,'black',.004),plate('C_act',(-4.998,.510,.4402),Y,FW,UP,t=.001)]; put('stick_base',st,'C','ctl')
    put('deco_incep_stk',[guard((-5.046,.527,.4402),UP,FW,Y,w=.015,l=.044,h=.016)],'C','ctl')
    q=Vector((-5.10,.452,.428)); K=[lathe([(0,.027),(.003,.027),(.004,.0245),(.009,.0245),(.010,.0225),(.012,.0225),(.013,.0245),(.018,.0245),(.019,.0225),(.021,.0225),(.022,.0240),(.030,.0240),(.031,.021),(.040,.0205)],q,UP,'dmetal',32)]
    e=lambda c,r,k=(0,0,0):(q+Vector(c),r,k)
    K.append(blob([e((.003,0,.044),(.0235,.0210,.014)),e((.002,0,.062),(.0215,.0185,.026),(0,-6,0)),e((-.002,0,.090),(.0230,.0185,.028),(0,-10,0)),e((-.007,0,.116),(.0210,.0180,.026),(0,-14,0)),e((-.015,-.002,.142),(.0225,.0210,.022),(0,-18,0)),e((-.020,-.004,.160),(.0280,.0260,.0185),(0,24,8)),e((-.030,0,.128),(.010,.010,.016)),e((.018,.012,.050),(.018,.020,.010),(0,-10,20)),e((.000,.012,.082),(.020,.012,.030),(0,-8,0))],vox=.0024,smooth=8,faces=5400))
    vt=tree(K[1]); sp=lambda c,d:(lambda h:(h[0],h[1]))(vt.ray_cast(q+Vector(c)+Vector(d).normalized()*.15,-Vector(d).normalized()))
    def sstud(name,c,d,parts): L_=[]; stud(c,d,parts,L_,sp); put(name,L_,'C','ctl',True); RIDE['stick'].append(name)
    sstud('stk_pickle',(-.012,-.019,.158),(.55,-.15,1),btn(.0062,'red')); sstud('stk_wpn',(-.024,-.004,.164),(.45,0,1),hat(.0062,'black')); sstud('stk_das',(-.010,.010,.158),(.55,.15,1),hat(.0070,'black'))
    for c,d,k in (((-.028,.014,.162),(.4,.2,1),hat(.0055,'black')),((-.012,-.02,.112),(.25,-1,.15),hat(.0060,'black')),((.002,-.02,.088),(.15,-1,0),btn(.0048))): stud(c,d,k,K,sp)
    sstud('stk_trigger',(-.030,-.002,.128),(-1,0,0),[lambda p,n:box(p.x-.006,p.x+.005,p.y-.0055,p.y+.0055,p.z-.017,p.z+.015,'red',.0030,seg=2)])
    K.append(box(q.x-.034,q.x-.026,q.y-.011,q.y+.011,q.z+.036,q.z+.060,'black',.002)); put('stick',K,'C','ctl',True)
    y0=.515; cq=lambda u,v,z=.4185:(-4.602-v/1000,y0+.002+u/1000,z)
    A=[box(-5.260,-4.600,y0,y0+.100,.411,.4155,'struct',.0004),plate('C_R',(-4.602,y0+.002,.4185),Y,FW,UP,t=.004,extra='struct'),plate('C_int',cq(14,26,.4205),Y,FW,UP,t=.003)]; ci=lambda u,v:cq(14+u,26+v,.4205)
    rot('kn_int_lights',knob(ci(35,92),UP,.0105,.015,m='black',ptr=FW,flutes=10),ci(35,92),UP,'C','f35/lighting/cockpit-mode',60,-120)
    sw('sw_hud_ir',ci(35,24),UP,FW,'C','f35/hmds/ir-mode',L=.017,store=A,inv=True); put('console_panel_R',A,'C','ctl')
    # data transfer unit behind the stick, arm rest on its bracket
    put('deco_edtc',[box(-4.935,-4.815,.526,.606,.420,.446,'black',.004),plate('C_edt',(-4.816,.527,.4475),Y,FW,UP,t=.0015)],'C','ctl')
    A=[box(-4.930,-4.735,.428,.478,.489,.516,'leather',.008,seg=2),box(-4.925,-4.740,.434,.472,.480,.490,'dmetal',.002),box(-4.960,-4.925,.440,.466,.474,.500,'steel',.004),lathe([(0,.0075),(.045,.0075),(.047,.006),(.047,0)],(-4.952,.453,.498),(-.35,.05,1),'steel',18),box(-4.985,-4.960,.436,.470,.538,.548,'steel',.004),lathe([(0,.004),(.018,.004),(.018,.0085),(.028,.0085),(.028,0)],(-4.942,.466,.487),Y,'steel',18,flutes=9),
       tube([(-4.90,.453,.482),(-4.90,.480,.462),(-4.90,.520,.448),(-4.90,.534,.420)],.0085,'steel',12)]
    put('armrest_R',A,'C','ctl')
    # rudder pedals
    for n in ('pedal left','pedal right'): put(n,[old(ck,n,'dmetal',b=.0012)],'C','ctl',True)
    # ejection seat safety lever on the right of the cushion
    ys=.352; cam=[(-5.350,.330),(-5.215,.300),(-5.185,.330),(-5.178,.440),(-5.205,.474),(-5.262,.478),(-5.330,.420)]
    put('seat_safe',[prism(cam,ys,ys+.012,'black',.0025,axis='y'),plate('S_safe',(-5.232,ys-.0006,.402),FW,UP,(0,-1,0),t=.001,extra='white'),lathe([(0,.0062),(.002,.0062),(.002,.0035),(.0005,.003),(.0005,0)],(-5.225,ys,.350),(0,-1,0),'dmetal',14),lathe([(0,.0050),(.002,.005),(.002,0)],(-5.300,ys,.380),(0,-1,0),'dmetal',14)]
        +[tube([(-5.318+.0095*math.cos(a),ys-.0008,.418+.016*math.sin(a)) for a in [2*math.pi*k/20 for k in range(20)]],.0026,'white',8,closed=True)],'C','ctl')
    ctl('seat_safe_lever',[box(-5.207,-5.190,ys-.013,ys-.001,.345,.462,'dmetal',.003),box(-5.216,-5.182,ys-.018,ys+.010,.456,.482,'knob',.003)]+[box(-5.216+.0045*k,-5.2142+.0045*k,ys-.0195,ys-.017,.459,.479,'dmetal',.0003) for k in range(8)],'C',kind='rotate',center=(-5.1985,ys,.350),axis=(0,1,0),factor=-34,offset=0,prop='f35/cockpit/seat-armed')
    # landing gear lever: pivot (-5.44,-.43,.63), neutral position drawn along the panel normal
    pv=Vector((-5.44,-.4285,.63)); nn=(P.to_3x3()@Vector((1,0,0))); dn=nn; sd=Vector((0,1,0))
    HL=[tube([pv,pv+dn*.045,pv+dn*.086],.0050,'black',12)]; c=pv+dn*.104
    HL.append(lathe([(-.0095,.0),(-.0095,.0125),(-.0090,.0185),(-.0065,.0212),(.0065,.0212),(.0090,.0185),(.0095,.0125),(.0095,0)],c,sd,'black',36))
    HL+=[lathe([(s*.0094,.0),(s*.0094,.0120),(s*.0106,.0110),(s*.0106,0)],c,sd,'knob',28) for s in (-1,1)]+[lathe([(s*.0100,.0165),(s*.0112,.0160),(s*.0112,.0140),(s*.0100,.0135)],c,sd,'clear',36) for s in (-1,1)]
    HL.append(box(-.012,.006,-.0065,.0065,-.0055,.0055,'black',.0015,mx=Matrix.Translation(pv+dn*.082)@P.to_3x3().to_4x4())); put('handle',HL,'C','ctl',True)
    # ================= instrument panel wings and pedestal (PCD frame) =================
    XF=.085
    for s,nm in ((-1,'left_aux_base'),(1,'right_aux_base')):
        # hollow curve from the shell into the shoulder
        poly=[(.385,-.338),(.385,.158),(.3885,.140),(.396,.126),(.408,.116),(.424,.110),(.455,.105),(.556,-.035),(.546,-.338)]; poly=[(s*a,b) for a,b in poly]
        W_=[prism(poly,.0,XF,'struct',.0012,P)]
        W_.append(prism([(s*a,b) for a,b in ((.3870,.160),(.3915,.142),(.3985,.1290),(.4100,.1192),(.4250,.1134),(.4570,.1084),(.560,-.033),(.556,-.040),(.4535,.1015),(.4235,.1066),(.4060,.1128),(.3935,.1230),(.3855,.1380),(.3835,.158))],-.01,XF+.006,'rubber',.0010,P))
        put(nm,W_,'P','pnl',mx=P)
    pl=lambda n,y,u,x=XF+.003:(plate(n,(x,y,u),Y,U3,X,P,t=.004))
    put('left_aux_face',[pl('L_in',-.4665,-.325),pl('L_out',-.5385,-.325)],'P','pnl',mx=P); put('right_aux_face',[pl('R_in',.3905,-.325),pl('R_out',.4765,-.325)],'P','pnl',mx=P)
    xf=XF+.003
    def at(y0,u,v): return (xf,y0+u/1000,-.325+v/1000)
    def cap(y0,u,v,w,h,m='key',d=.006,x=None): c=at(y0,u,v); x=x or xf; return [box(x-.001,x+d,c[1]-w/2,c[1]+w/2,c[2]-h/2,c[2]+h/2,m,.0012,P)]
    LI,LO,RI,RO=-.4665,-.5385,.3905,.4765; D=[]
    # HOOK/STOVL key: two halves (left STOVL, right hover landing)
    key('sw_left_stovl',cap(LI,39.5,362,.021,.031,'key',.0045),X,'P'); key('sw_left_hover',cap(LI,62.5,362,.021,.031,'key',.0045),X,'P')
    # gear position lamps left of the lever slot
    for n,u,v in (('gear_light_N',15,226),('gear_light_L',10,214),('gear_light_R',20,214)):
        c=at(LI,u,v); put(n,[lathe([(.0010,.0030),(.0024,.0030),(.0032,.0022),(.0035,0)],c,X,'white',18,P)],'P',None,mx=P); D.append(lathe([(0,.0040),(.0016,.0040),(.0016,.0031),(.0006,.0030),(.0006,0)],c,X,'black',18,P))
    c=at(LI,15,202); put('gear_caution_led',[box(xf-.001,xf+.002,c[1]-.0055,c[1]+.0055,c[2]-.0022,c[2]+.0022,'white',.0006,P)],'P',None,mx=P)
    # alternate gear extension: red lattice guard over a push switch
    c=at(LI,38,108); w,h=.0125,.0150; G_=[box(xf,xf+.012,c[1]+a-.0012,c[1]+a+.0012,c[2]-h,c[2]+h,'red',.0006,P) for a in (-w,w)]+[box(xf+.010,xf+.013,c[1]+a-.0011,c[1]+a+.0011,c[2]-h,c[2]+h,'red',.0005,P) for a in (-.0042,.0042)]+[box(xf+.010,xf+.013,c[1]-w,c[1]+w,c[2]+a-.0012,c[2]+a+.0012,'red',.0005,P) for a in (-h+.001,-.002,h-.001)]
    G_.append(lathe([(0,.0066),(.006,.0066),(.007,.0055),(.007,0)],c,X,'red',20,P)); key('sw_alt_gear',G_,X,'P',.003)
    sw('sw_ldg_lights',at(LI,38,53),X,U3,'P','controls/lighting/landing-lights',span=44,off=-22,L=.016,store=D,mx=P,big=True,m='white')
    sw('sw_park_brake',at(LO,31,43),X,U3,'P','controls/gear/brake-parking',span=48,off=-24,L=.019,store=D,mx=P)
    # emergency jettison: clear grey rotary with a striped centre button
    c=at(LO,31,157); m=mat('jstr'); nodes_for(m,MATS['loopy'],stripe=(None,None,1)); bm=bmesh.new(); uv=bm.loops.layers.uv.new('src'); ring=[Vector((xf+.0302,c[1]+.0115*math.cos(a),c[2]+.0115*math.sin(a))) for a in [2*math.pi*k/32 for k in range(32)]]; f=bm.faces.new([bm.verts.new(p) for p in ring])
    for l in f.loops: l[uv].uv=((l.vert.co.y-c[1]+l.vert.co.z-c[2])*170+20,0)
    bt=obj('jb',bm,[m,m],P)
    if bt.data.polygons[0].normal.x<0: bt.data.flip_normals()
    ctl('sw_jettison',[lathe([(0,.0225),(.004,.0225),(.0045,.0200),(.024,.0190),(.027,.0170),(.027,.0128),(.024,.0122),(.024,0)],c,X,'clear',40,P,flutes=10,fd=.045),lathe([(.022,.0118),(.0295,.0118),(.0300,.0114),(.0300,0)],c,X,'yellow',32,P),bt],'P',kind='translate',axis=(-1,0,0),factor=.003,offset=0,prop='f35/cockpit/press/sw_jettison')
    # auto recovery: red guard over a toggle
    c=at(RI,38,252); a,b=toggle(c,X,U3,P,tilt=-20,L=.016); D+=[a,b]
    key('sw_auto_recovery',[guard((xf+.001,c[1],c[2]+.004),X,U3,Y,P,w=.019,l=.046,h=.026)],X,'P',.003)
    # zeroize selector, battery and IPP switches
    rot('sw_right_aux_374',knob(at(RO,31,198),X,.0105,.017,P,'clear',ptr=(0,0,1)),at(RO,31,198),X,'P','f35/gcas/enabled',90,-45)
    sw('sw_right_batt',at(RO,31,118),X,U3,'P','controls/electric/battery-switch',L=.021,big=True,store=D,mx=P); sw('sw_right_aux_334',at(RO,31,52),X,U3,'P','controls/electric/apu-generator',L=.021,store=D,mx=P)
    put('aux_details',D,'P','pnl',mx=P)
    # centre pedestal
    B=[prism([(-.108,-.372),(-.108,-.124),(.108,-.124),(.108,-.372),(.076,-.446),(-.052,-.446)],-.035,.074,'struct',.004,P),box(.060,.0775,-.106,.106,-.1745,-.1235,'black',.0015,P)]
    put('pedestal_body',B,'P','pnl',mx=P); x1=.0775; pz=lambda n,y,u,x=x1,**k:plate(n,(x,y,u),Y,U3,X,P,t=.0035,**k)
    put('ufcp_strip',[pz('P_top',-.103,-.172,x1+.0015)],'P','pnl',mx=P); x2=x1+.0015
    pt=lambda x,y:(x2,-.103+x/1000,-.172+y/1000); S_=[]
    def rocker(x,y=23):
        c=pt(x,y); S_.append(box(x2-.001,x2+.0012,c[1]-.0058,c[1]+.0058,c[2]-.0112,c[2]+.0112,'black',.0006,P))
        return [prism([(x2,c[2]-.0098),(x2+.0066,c[2]-.0092),(x2+.0038,c[2]),(x2+.0066,c[2]+.0092),(x2,c[2]+.0098)],c[1]-.0045,c[1]+.0045,'clear',.0006,P,axis='y')]
    for n,x,pr in (('ufcp_knob_0',23,1),('ufcp_knob_2',88,1),('ufcp_knob_3',116,1),('ufcp_knob_5',188,1)): key(n,rocker(x),X,'P',.0014)
    for n,x,pr in (('ufcp_knob_1',56,'f35/cockpit/hmd-knob'),('ufcp_knob_4',155,'f35/cockpit/mfd-knob')): c=pt(x,20); rot(n,knob(c,X,.0080,.015,P,'clear',ptr=(0,0,1),flutes=9),c,X,'P',pr,48,-78)
    # master arm and radio volume knobs (skirted, two diameters)
    pa=lambda x,y:(x1,-.103+x/1000,-.2605+y/1000)
    def vol(c): return [lathe([(0,.0092),(.002,.0092),(.0028,.0078),(.012,.0074),(.0128,.0066),(.0128,.0050),(.0225,.0047),(.0235,.0038),(.0235,0)],c,X,'clear',36,P,flutes=12,fd=.07),box(x1+.0235,x1+.0240,c[1]-.0005,c[1]+.0005,c[2],c[2]+.0040,'black',.0001,P)]
    for n,x,y,pr in (('kn_vol_a',40,68,'instrumentation/comm/volume'),('kn_vol_b',17,42,'instrumentation/comm[1]/volume'),('kn_vol_c',40,15,'sim/sound/volume')): rot(n,vol(pa(x,y)),pa(x,y),X,'P',pr,270,-135)
    sw('sw_master_arm',pa(66,42),X,U3,'P','controls/armament/master-arm',L=.021,mx=P,big=True); put('master_arm_base',S_,'P','pnl',mx=P)
    # weapon bay doors, below the master arm on the blank cover
    sw('sw_wpn_bay',(x1+.0025,-.0270,-.3095),X,U3,'P','controls/armament/bay-doors',L=.021,mx=P,big=True)
    # blank cover, pedal adjustment, test connector, air outlet
    put('pedestal_lower_plate',[pz('P_arm',-.103,-.2605),pz('P_cov',-.0535,-.3500,x1+.0010,extra='struct'),pz('P_bay',-.0490,-.3345,x1+.0025)],'P','pnl',mx=P)
    put('pedestal_keys',[lathe([(0,.0125),(.0015,.0125),(.0015,.0105)],(x1-.003,-.0300,-.4010),X,'steel',28,P)]+[screw((.0745,-.0300+a,-.4010+b),X,.0020,P) for a in (-.0135,.0135) for b in (-.0135,.0135)]+[lathe([(0,.0102),(.004,.0102),(.004,.0095),(.0055,.0095),(.0055,.0102),(.0095,.0102),(.0095,.0112),(.0175,.0112),(.0185,.0102),(.0185,.002),(.0200,.0018),(.0200,0)],(.0745,-.0300,-.4010),X,'steel',32,P,flutes=16,fd=.03)]
        +[tube([(.0930,-.0300,-.4010),(.0975,-.0285,-.4060),(.0960,-.0235,-.4200),(.0900,-.0215,-.4270),(.0835,-.0250,-.4200),(.0760,-.0300,-.4150)],.0009,'steel',6,P)],'P','pnl',mx=P)
    H_=[plate('P_adj',(.0985,-.0885,-.3350),Y,U3,X,P,t=.0065,extra='clear')]; key('sw_pedal_adj',H_,X,'P',.004)
    put('pedestal_handle',[lathe([(0,.0060),(.018,.0060),(.018,0)],(.0740,-.0820,-.3070),X,'dmetal',18,P),box(.0735,.0755,-.1010,-.0630,-.3440,-.2680,'struct',.0008,P)]+[screw((.0755,a,b),X,.0026,P) for a,b in ((-.0960,-.2745),(-.0680,-.3375),(-.0960,-.3375))],'P','pnl',mx=P)
    put('pedestal_vent',[plate('P_vent',(x1,.0060,-.4260),Y,U3,X,P,t=.0045),lathe([(0,.0205),(.004,.0205),(.010,.0175),(.024,.0160),(.026,.0150),(.026,.0125),(.006,.0120),(.006,0)],(x1,.0370,-.3970),X,'black',36,P)],'P','pnl',mx=P)
    # standby display: bezel round the untouched screen quad (y -.012...079, u -.242..-.180)
    q=pc['sfd_screen']['v']; y0,y1=min(-p[2] for p in q),max(-p[2] for p in q); u0,u1=min(p[1] for p in q),max(p[1] for p in q); xs=q[0][0]; print('SFD',xs,y0,y1,u0,u1)
    Z=[box(.074,xs-.0006,y0-.006,y1+.014,u0-.0165,u1+.005,'black',.001,P)]
    for a in ((y0-.006,y1+.014,u1+.0005,u1+.005),(y0-.006,y1+.014,u0-.0165,u0-.0005),(y0-.006,y0-.0005,u0-.0005,u1+.0005),(y1+.0005,y1+.014,u0-.0005,u1+.0005)): Z.append(box(xs-.001,xs+.0045,*a,'black',.0012,P))
    Z+=[screw((xs+.0045,y1+.008,b),X,.0024,P) for b in (u1-.002,u0+.020)]; put('sfd_bezel',Z,'P','pnl',mx=P)
    yb=y0+.024
    put('sfd_knob_2',[plate('S_aln',(xs+.0066,yb,u0-.0125),Y,U3,X,P,t=.003)],'P','pnl',mx=P); key('sfd_knob_1',[plate('S_brt',(xs+.0066,yb+.0215,u0-.0125),Y,U3,X,P,t=.003)],X,'P',.0012)
    c=(xs+.0045,y1+.0075,u0-.0045); rot('sfd_knob_3',knob(c,X,.0068,.014,P,'black',ptr=(0,0,1),flutes=9),c,X,'P','instrumentation/altimeter/setting-inhg',360,0)
    put('sfd_screen',[old(pc,'sfd_screen','glass',P)],'P','KEEP',mx=P)
    # glareshield
    put('glare_top',hood(P),'P','pnl',mx=P)
    for n,o in frame(P).items(): put(n,[o],'P','pnl',mx=P)
    for n,o in pc.items():
        if n=='pcd_screen' or n.startswith('btn_'):
            if n!='pcd_screen': o['v']=[(a,b,c*KEYS) for a,b,c in o['v']]
            x,_=mk(o,P); x.data.materials.clear(); x.data.materials.append(MT('black')); G[n]=(x,'P','KEEP',False)
    return G
