import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from model import *
import numpy as np
A=sys.argv[sys.argv.index('--')+1:]; SC=float(A[0]); only=A[1].split(',') if len(A)>1 else None
sc=reset(); G=build(sc)
SIZE={'tub':4096,'seat':2048,'ctl':4096,'pnl':4096}
WT={'left_aux_face':1.7,'right_aux_face':1.7,'ufcp_strip':1.7,'pedestal_lower_plate':1.7,'pedestal_vent':1.4,'left_aux_base':.6,'right_aux_base':.6,'glare_top':.7,'pcd_bezel':.9,'pcd_bezel_top':.9,'pcd_bezel_left':.9,'pcd_bezel_right':.9,'pedestal_body':.7,
 'throttle base':1.5,'stick_base':1.2,'console_panel_L':1.4,'console_panel_R':1.4,'pedal left':.55,'pedal right':.55,'armrest_R':.8,'harness':1.0,'eject_loop':1.2}
def act(m,img):
    n=m.node_tree.nodes['BAKE']; n.image=img; m.node_tree.nodes.active=n
def bake(objs,img,which,spp):
    for m in bpy.data.materials:
        if m.node_tree and 'EM' in m.node_tree.nodes: m.node_tree.links.new(m.node_tree.nodes[which].outputs[0],m.node_tree.nodes['OUT'].inputs[0]); act(m,img)
    sc.cycles.samples=spp; bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]; bpy.ops.object.bake(type='EMIT',margin=8,use_clear=True)
def arr(img): a=np.empty(img.size[0]*img.size[1]*4,np.float32); img.pixels.foreach_get(a); return a.reshape(img.size[1],img.size[0],4)
for tx in ('tub','seat','ctl','pnl'):
    if only and tx not in only: continue
    t=time.time(); obs={k:o for k,(o,_,x,_) in G.items() if x==tx}; bpy.ops.object.select_all(action='DESELECT')
    for o in obs.values():
        if 'src' not in o.data.uv_layers: o.data.uv_layers.new(name='src')
        l=o.data.uv_layers.new(name='bake'); o.data.uv_layers.active=l; o.select_set(True)
    bpy.context.view_layer.objects.active=next(iter(obs.values()))
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(66),island_margin=.0005,scale_to_bounds=False)
    bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.average_islands_scale(); bpy.ops.object.mode_set(mode='OBJECT')
    for k,o in obs.items():
        d=o.data.uv_layers['bake'].data; a=np.empty(len(d)*2,np.float32); d.foreach_get('uv',a); a*=WT.get(k,1.8 if k.startswith(('thr_','stk_','sw_','kn_','ufcp_knob','sfd_knob')) else 1.0); d.foreach_set('uv',a)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.pack_islands(rotate=True,scale=True,margin=.0018); bpy.ops.object.mode_set(mode='OBJECT')
    n=int(SIZE[tx]*SC); print(tx,'uv',round(time.time()-t,1),flush=True)
    im=bpy.data.images.new('b_'+tx,n,n,float_buffer=True); im.colorspace_settings.name='Non-Color'; bake(list(obs.values()),im,'EM',4); q=arr(im); col=q[...,:3].copy(); cov=q[...,3]>.5; print(tx,'colour',round(time.time()-t,1),flush=True)
    h=n//2; ia=bpy.data.images.new('a_'+tx,h,h,float_buffer=True); ia.colorspace_settings.name='Non-Color'
    st=[o for k,o in obs.items() if not G[k][3]]; mv=[o for k,o in obs.items() if G[k][3]]; ao=np.zeros((h,h),np.float32)
    for grp,hide in ((st,True),(mv,False)):
        
        if not grp: continue
        for k,(o,_,_,m_) in G.items(): o.hide_render=hide and m_
        bake(grp,ia,'EA',int(48*max(.35,SC))); a=arr(ia); ao=np.where(a[...,3]>.5,np.maximum(ao,a[...,0]),ao); AC=(a[...,3]>.5) if grp is st or not st else (AC|(a[...,3]>.5))
        # coverage masks do not overlap; margins may: static first, moving parts on top of empty space
    for k,(o,*_) in G.items(): o.hide_render=False
    np.savez_compressed(S+'bk_%s.npz'%tx,col=col.astype(np.float16),ao=ao.astype(np.float16),cov=cov,aoc=AC); print(tx,'done',round(time.time()-t,1),flush=True)
# ---------- export (geometry + uv) ----------
if 1:
    from mathutils import Matrix
    def B2A(p): return (p[0],p[2],-p[1])
    IP=PCD.inverted(); F={'C':[],'P':[]}; TEX={'C':'Cockpit/ck_%s.png','P':'ck_%s.png'}
    import pickle
    for k,(o,f,tx,mv) in G.items():
        if tx=='KEEP' or (only and tx not in only and tx): continue
        me=o.data; T=(IP@o.matrix_world) if f=='P' else o.matrix_world; me.calc_loop_triangles(); d=me.uv_layers.get('bake'); fs=[]
        ng=[p for p in me.polygons if len(p.vertices)<=4]; tri={p.index for p in ng}
        ac=[m.get('ac',0) for m in me.materials]
        for p in ng: fs.append((ac[p.material_index],[(me.loops[i].vertex_index,*(d.data[i].uv if d else (0,0))) for i in p.loop_indices],0x10))
        for t in me.loop_triangles:
            if t.polygon_index not in tri: fs.append((ac[t.material_index],[(me.loops[i].vertex_index,*(d.data[i].uv if d else (0,0))) for i in t.loops],0x10))
        F[f].append(dict(name=k,crease=52.0 if k in('stick','throttle') else (45.0 if k=='seat' else 40.0),tex=(TEX[f]%tx) if tx else None,v=[B2A(T@v.co) for v in me.vertices],f=fs))
    pickle.dump((ACM,F,[(n,tuple(lo),tuple(u),tuple(v),tuple(nn),mx==PCD,w,h) for n,lo,u,v,nn,mx,w,h in LEG]),open(S+'geo_%s.pkl'%(only[0] if only else 'all'),'wb'))
    pickle.dump((ANI,RIDE),open(S+'ani.pkl','wb')); print('EXPORT',{k:len(v) for k,v in F.items()})
