from base import *
import bmesh,json,random
S=WORK
PL=json.load(open(S+'dec/sizes.json'))
I4=Matrix.Identity(4)
# ---------- materials ----------
def srgb(c): return tuple((x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4) for x in (v/255 for v in c))+(1,)
#        colour(sRGB)     grain blotch bump  wearcol,wear   ac-material
MATS=dict(
 struct=((97,106,115), .08,.10,.20,(150,158,166),.35,'satin'),
 dark  =((50,55,61),    .10,.18,.25,(110,114,116),.35,'satin'),
 floor =((50,54,56),    .16,.30,.5, (112,116,116),.8,'matte'),
 black =((33,35,37),    .14,.16,.35,(92,95,97),.5,'satin'),
 glare =((24,25,26),    .22,.14,.9, (52,54,55),.4,'matte'),
 hood  =((46,49,52),    .24,.12,.8, (70,73,75),.3,'matte'),
 rubber=((30,31,32),    .16,.14,.5, (58,59,60),.4,'matte'),
 grip  =((37,39,42),    .34,.12,1.0,(78,80,82),.6,'grip'),
 steel =((150,154,156), .10,.14,.3, (196,198,198),.7,'metal'),
 dmetal=((74,77,80),    .12,.18,.3, (150,153,155),.9,'metal'),
 knob  =((124,131,139), .08,.14,.3, (176,178,178),.6,'satin'),
 white =((188,190,182), .08,.12,.2, (120,120,116),.4,'satin'),
 red   =((150,28,22),   .08,.14,.2, (190,96,84),.7,'gloss'),
 yellow=((200,152,26),  .08,.14,.2, (120,104,60),.6,'satin'),
 fabric=((38,40,43),    .30,.22,1.0,(40,41,41),0,'cloth'),
 leather=((34,35,36),   .18,.20,.8, (62,63,64),.5,'matte'),
 web   =((50,52,50),    .22,.16,1.0,(80,82,76),.4,'cloth'),
 loopy =((0,0,0),       .10,.12,.4, (0,0,0),0,'satin'),
 green =((40,70,48),    .06,.10,.1, (70,110,78),.3,'gloss'),
 key   =((44,47,49),    .10,.10,.3, (96,99,100),.6,'satin'),
 glass =((10,13,12),    .05,.10,.1, (30,34,32),.2,'gloss'),
 clear =((150,156,160),  .06,.10,.15,(186,190,192),.5,'gloss'),
 brown =((64,52,38),    .12,.20,.3, (112,96,72),.6,'metal'),
)
ACM=['MATERIAL "ck_%s" rgb 1 1 1  amb %s  emis 0 0 0  spec %s  shi %d  trans 0'%(n,' '.join([a]*3),' '.join([s_]*3),h) for n,a,s_,h in
  (('matte','0.9','0.04',8),('satin','0.9','0.14',30),('metal','0.9','0.42',60),('gloss','0.9','0.45',90),('grip','0.9','0.09',20),('cloth','0.9','0.02',4))]
ACI={n:i for i,n in enumerate(('matte','satin','metal','gloss','grip','cloth'))}
_M={}
def mat(n,bright=1.0):
    """n = key of MATS, or 'dec:<plate>:<unique>' created by plate()"""
    if n in _M: return _M[n]
    m=bpy.data.materials.new(n); m.use_nodes=True; _M[n]=m; return m
def nodes_for(m,spec,dec=None,edge=False,fab=False,stripe=None):
    c,gr,bl,bu,wc,we,acm=spec; m['ac']=ACI[acm]; nt=m.node_tree; nt.nodes.clear(); N=nt.nodes.new; L=nt.links.new
    geo=N('ShaderNodeNewGeometry'); pos=geo.outputs['Position']
    def noise(sc,det=2,stretch=None):
        t=N('ShaderNodeTexNoise'); t.inputs['Scale'].default_value=sc; t.inputs['Detail'].default_value=det
        if stretch:
            k=N('ShaderNodeVectorMath'); k.operation='MULTIPLY'; k.inputs[1].default_value=stretch; L(pos,k.inputs[0]); L(k.outputs[0],t.inputs['Vector'])
        else: L(pos,t.inputs['Vector'])
        return t.outputs[0]
    def M(op,a,b=None,cc=None,cl=False):
        k=N('ShaderNodeMath'); k.operation=op; k.use_clamp=cl
        for i,x in enumerate((a,b,cc)):
            if x is None: continue
            if isinstance(x,(int,float)): k.inputs[i].default_value=x
            else: L(x,k.inputs[i])
        return k.outputs[0]
    def mixc(f,a,b):
        k=N('ShaderNodeMix'); k.data_type='RGBA'; 
        (L(f,k.inputs[0]) if not isinstance(f,(int,float)) else setattr(k.inputs[0],'default_value',f))
        for i,x in ((6,a),(7,b)):
            if isinstance(x,tuple): k.inputs[i].default_value=x
            else: L(x,k.inputs[i])
        return k.outputs[2]
    col=srgb(c); fine=noise(1100,2); big=noise(14,4); mid=noise(90,3)
    if dec:
        img,O,U,V,w,h=dec; t=N('ShaderNodeTexImage'); t.image=img; t.extension='EXTEND'; t.interpolation='Linear'
        d=N('ShaderNodeVectorMath'); d.operation='SUBTRACT'; d.inputs[1].default_value=O; L(pos,d.inputs[0]); cb=N('ShaderNodeCombineXYZ')
        for i,(ax,s_) in enumerate(((U,w),(V,h))):
            q=N('ShaderNodeVectorMath'); q.operation='DOT_PRODUCT'; q.inputs[1].default_value=ax; L(d.outputs[0],q.inputs[0]); L(M('DIVIDE',q.outputs['Value'],s_),cb.inputs[i])
        L(cb.outputs[0],t.inputs['Vector']); col=t.outputs[0]; gr*=.3; bl*=.4; bu*=.3
    if stripe:
        o,ax,p=stripe; at=N('ShaderNodeUVMap'); at.uv_map='src'; sx=N('ShaderNodeSeparateXYZ'); L(at.outputs[0],sx.inputs[0])
        f=M('GREATER_THAN',M('FRACT',M('ADD',M('MULTIPLY',sx.outputs[0],p),sx.outputs[1])),.5); col=mixc(f,srgb((26,26,26)),srgb((204,156,28)))
    # worn paint: strong on chamfers, sparse chips elsewhere
    if we>0:
        th=.44 if edge else .715
        w=M('MULTIPLY',M('SUBTRACT',M('ADD',M('MULTIPLY',mid,.55),M('MULTIPLY',noise(320,2),.45)),th),14,cl=True); w=M('MULTIPLY',w,we if edge else we*.5); col=mixc(w,col,srgb(wc))
        if edge: col=mixc(.22,col,srgb(wc))
    b=M('ADD',1-gr/2-bl/2,M('ADD',M('MULTIPLY',fine,gr),M('MULTIPLY',big,bl)))
    H=M('ADD',M('MULTIPLY',fine,.6),M('MULTIPLY',mid,.4))
    if fab:
        sp=N('ShaderNodeSeparateXYZ'); L(pos,sp.inputs[0]); k=2*math.pi/fab; g=None
        for i in range(3):
            s_=M('SINE',M('MULTIPLY',sp.outputs[i],k)); g=s_ if g is None else M('ADD',g,s_)
        b=M('MULTIPLY',b,M('ADD',1,M('MULTIPLY',g,.05))); H=M('ADD',H,M('MULTIPLY',g,.25))
    bp=N('ShaderNodeBump'); bp.inputs['Strength'].default_value=min(1,bu); bp.inputs['Distance'].default_value=.0006; L(H,bp.inputs['Height'])
    df=N('ShaderNodeVectorMath'); df.operation='SUBTRACT'; L(bp.outputs[0],df.inputs[0]); L(geo.outputs['Normal'],df.inputs[1])
    dt=N('ShaderNodeVectorMath'); dt.operation='DOT_PRODUCT'; dt.inputs[1].default_value=(.55,.35,.62); L(df.outputs[0],dt.inputs[0])
    b=M('MULTIPLY',b,M('ADD',1,M('MULTIPLY',dt.outputs['Value'],.45)))
    k=N('ShaderNodeVectorMath'); k.operation='SCALE'; L(col,k.inputs[0]) if not isinstance(col,tuple) else setattr(k.inputs[0],'default_value',col[:3]); L(b,k.inputs['Scale'])
    em=N('ShaderNodeEmission'); em.name='EM'; L(k.outputs[0],em.inputs[0])
    ao=N('ShaderNodeAmbientOcclusion'); ao.samples=1; ao.inputs['Distance'].default_value=.22; ea=N('ShaderNodeEmission'); ea.name='EA'; L(ao.outputs['AO'],ea.inputs[0])
    ot=N('ShaderNodeOutputMaterial'); ot.name='OUT'; L(em.outputs[0],ot.inputs[0]); im=N('ShaderNodeTexImage'); im.name='BAKE'
def MT(n,edge=False):
    k=n+('+' if edge else '')
    if k in _M: return _M[k]
    m=mat(k); nodes_for(m,MATS[n],edge=edge,fab={'fabric':.0041,'web':.0026}.get(n)); return m
def fpair(n): return [MT(n),MT(n,True)]
# ---------- mesh helpers ----------
def obj(name,bm,mats,mx=I4):
    me=bpy.data.meshes.new(name); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(me); bm.free()
    for m in mats: me.materials.append(m)
    o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o); o.matrix_world=mx; return o
def bev(bm,w,seg=1,ang=40):
    if w<=0: return
    es=[e for e in bm.edges if len(e.link_faces)==2 and e.calc_face_angle(0)>math.radians(ang)]
    bmesh.ops.bevel(bm,geom=es,offset=w,segments=seg,affect='EDGES',material=1,clamp_overlap=True)
def box(x0,x1,y0,y1,z0,z1,m='black',b=.0015,mx=I4,name='p',rot=None,seg=1):
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); 
    c=Vector(((x0+x1)/2,(y0+y1)/2,(z0+z1)/2))
    for v in bm.verts: v.co=Vector((v.co.x*abs(x1-x0),v.co.y*abs(y1-y0),v.co.z*abs(z1-z0)))
    bev(bm,b,seg)
    if rot:
        for v in bm.verts: v.co=rot@v.co
    for v in bm.verts: v.co+=c
    return obj(name,bm,fpair(m),mx)
def prism(poly,x0,x1,m='struct',b=.003,mx=I4,axis='x',name='p'):
    """poly in (y,z) extruded along x, or (x,y) along z, or (x,z) along y"""
    f={'x':lambda p,t:(t,p[0],p[1]),'z':lambda p,t:(p[0],p[1],t),'y':lambda p,t:(p[0],t,p[1])}[axis]
    bm=bmesh.new(); A=[bm.verts.new(f(p,x0)) for p in poly]; B=[bm.verts.new(f(p,x1)) for p in poly]; n=len(poly)
    bm.faces.new(A); bm.faces.new(B[::-1])
    for i in range(n): bm.faces.new((A[i],B[i],B[(i+1)%n],A[(i+1)%n]))
    bev(bm,b); return obj(name,bm,fpair(m),mx)
def lathe(prof,o,d,m='knob',n=24,mx=I4,flutes=0,fd=.08,name='p'):
    """prof = [(dist along d, radius)]"""
    d=Vector(d).normalized(); u=d.orthogonal().normalized(); v=d.cross(u); o=Vector(o); bm=bmesh.new(); R=[]
    for t,r in prof:
        if r<=1e-6: R.append([bm.verts.new(o+d*t)]); continue
        R.append([bm.verts.new(o+d*t+(u*math.cos(a)+v*math.sin(a))*r*(1-(fd if flutes and int(i*flutes*2/n)%2 else 0))) for i in range(n) for a in (2*math.pi*i/n,)])
    for a,b in zip(R,R[1:]):
        if len(a)==1 and len(b)==1: continue
        for i in range(n):
            j=(i+1)%n
            if len(a)==1: bm.faces.new((a[0],b[i],b[j]))
            elif len(b)==1: bm.faces.new((a[i],b[0],a[j]))
            else: bm.faces.new((a[i],b[i],b[j],a[j]))
    for r in (R[0],R[-1]):
        if len(r)>1: bm.faces.new(r)
    return obj(name,bm,fpair(m),mx)
def tube(pts,r,m='steel',n=10,mx=I4,closed=False,name='p',caps=True,flat=None):
    P=[Vector(p) for p in pts]; bm=bmesh.new(); uv=bm.loops.layers.uv.new('src'); R=[]; k=len(P); up=None; s=0; S_=[]
    for i,p in enumerate(P):
        t=(P[(i+1)%k]-P[i-1]) if closed or 0<i<k-1 else (P[1]-P[0] if i==0 else P[-1]-P[-2]); t.normalize()
        a=(up-t*up.dot(t)).normalized() if up is not None else t.orthogonal().normalized(); up=a; b=t.cross(a)
        if i: s+=(p-P[i-1]).length
        S_.append(s); R.append([bm.verts.new(p+(a*math.cos(q)+b*math.sin(q))*r) for j in range(n) for q in (2*math.pi*j/n,)])
    for i in range(k if closed else k-1):
        A,B=R[i],R[(i+1)%k]; sb=S_[i+1] if i+1<k else s+(P[0]-P[-1]).length
        for j in range(n):
            f=bm.faces.new((A[j],B[j],B[(j+1)%n],A[(j+1)%n]))
            for l,q in zip(f.loops,((S_[i],j),(sb,j),(sb,j+1),(S_[i],j+1))): l[uv].uv=(q[0],q[1]/n)
    if not closed and caps: bm.faces.new(R[0]); bm.faces.new(R[-1])
    return obj(name,bm,fpair(m),mx)
def blob(ell,m='grip',vox=.004,smooth=8,faces=2400,mx=I4,name='p',cut=None):
    """union of rotated ellipsoids: (centre, radii, (rx,ry,rz) deg)"""
    from mathutils import Euler
    bm=bmesh.new()
    for c,r,e in ell:
        x=Matrix.Translation(c)@Euler([math.radians(q) for q in e]).to_matrix().to_4x4()@Matrix.Diagonal((*r,1))
        bmesh.ops.create_icosphere(bm,subdivisions=4,radius=1,matrix=x)
    o=obj(name,bm,fpair(m),mx)
    a=o.modifiers.new('r','REMESH'); a.mode='VOXEL'; a.voxel_size=vox; a.use_smooth_shade=True
    a=o.modifiers.new('s','SMOOTH'); a.iterations=smooth; a.factor=.5
    a=o.modifiers.new('d','DECIMATE'); a.ratio=1; apply(o); a=o.modifiers.new('d','DECIMATE'); a.ratio=min(1,faces/max(1,len(o.data.polygons)*2)); apply(o); return o
def apply(o):
    dg=bpy.context.evaluated_depsgraph_get(); me=bpy.data.meshes.new_from_object(o.evaluated_get(dg)); o.modifiers.clear(); o.data=me
_im={}
def plate(name,lo,U,V,N_,mx=I4,t=.004,extra='black'):
    """printed panel: lo = lower-left corner of the front face (local), U right, V up, N towards the pilot"""
    w,h,out=PL[name]; w/=1000; h/=1000; U,V,N_,lo=map(Vector,(U,V,N_,lo)); bm=bmesh.new()
    c=[lo+U*a/1000+V*b/1000 for a,b in (out or ((0,0),(w*1000,0),(w*1000,h*1000),(0,h*1000)))]; A=[bm.verts.new(p) for p in c]; B=[bm.verts.new(p-N_*t) for p in c]
    f=bm.faces.new(A); bm.faces.new(B[::-1])
    k=len(c)
    for i in range(k): bm.faces.new((A[i],B[i],B[(i+1)%k],A[(i+1)%k]))
    bev(bm,.0008)
    R=mx.to_3x3(); im=bpy.data.images.load(S+'dec/%s.png'%name); m=mat('dec:'+name+str(len(_M))); sp=(*MATS['black'][:1],.1,.1,.2,(92,95,97),.5,'satin')
    nodes_for(m,sp,dec=(im,mx@lo,R@U,R@V,w,h)); LEG.append((name,lo,U,V,N_,mx,w,h))
    return obj('pl_'+name,bm,[m,MT(extra,True)],mx)
LEG=[]
def join(name,objs,mx=None):
    """join parts; result keeps matrix mx (local frame of the ac file)"""
    mx=mx or I4; inv=mx.inverted(); bm=bmesh.new(); mats=[]
    uv=bm.loops.layers.uv.new('src')
    for o in objs:
        me=o.data; T=inv@o.matrix_world; idx=[]
        for m in me.materials:
            if m not in mats: mats.append(m)
            idx.append(mats.index(m))
        vs=[bm.verts.new(T@v.co) for v in me.vertices]; sl=me.uv_layers.get('src'); flip=T.determinant()<0
        for p in me.polygons:
            vv=[vs[i] for i in p.vertices]
            if len(set(vv))<3: continue
            try: f=bm.faces.new(vv[::-1] if flip else vv)
            except ValueError: continue
            f.material_index=idx[p.material_index] if idx else 0
            if sl:
                L=[sl.data[i].uv for i in p.loop_indices]
                for l,q in zip(f.loops,L[::-1] if flip else L): l[uv].uv=q
        bpy.data.objects.remove(o)
    me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for m in mats: me.materials.append(m)
    o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o); o.matrix_world=mx; return o
def screw(p,d,r=.0032,mx=I4,m='dmetal'): return lathe([(-.001,r),(.0008,r),(.0013,r*.8),(.0013,r*.45),(.0005,r*.4),(.0005,0)],p,d,m,12,mx)
def toggle(p,n,up,mx=I4,L=.021,tilt=22,m='steel',nut=True,big=False):
    """bat-handle switch. returns (static collar, moving bat)"""
    p,n,up=Vector(p),Vector(n).normalized(),Vector(up).normalized(); r=.0062 if not big else .0072
    s=lathe([(0,r*1.25),(.0018,r*1.25),(.0018,r),(.006,r),(.0068,r*.8),(.0068,r*.45)],p,n,'steel',12 if nut else 16,mx)
    d=(n*math.cos(math.radians(tilt))+up*math.sin(math.radians(tilt))).normalized()
    b=lathe([(0,.0021),(L*.35,.0022),(L*.7,.0037),(L*.92,.0042),(L,.003),(L*1.03,0)],p+n*.004,d,m,14,mx); return s,b
def knob(p,n,r=.010,h=.014,mx=I4,m='knob',flutes=12,ptr=None,cn=36):
    p,n=Vector(p),Vector(n).normalized()
    o=[lathe([(0,r*1.18),(.002,r*1.18),(.003,r),(h*.9,r*.92),(h,r*.8),(h,0)],p,n,m,cn,mx,flutes=flutes)]
    if ptr is not None:
        q=Vector(ptr).normalized(); c=p+n*(h+.0004); side=n.cross(q); bm=bmesh.new(); bm.faces.new([bm.verts.new(c+side*a*.0008+q*b) for a,b in ((-1,0),(1,0),(1,r*.75),(-1,r*.75))]); ob=obj('p',bm,fpair('white'),mx)
        for f in ob.data.polygons:
            if (f.normal@Matrix.Identity(3)).dot(n)<0: ob.data.flip_normals(); break
        o.append(ob)
    return o
