import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from model import *
sc=reset(); t=time.time(); G=build(sc)
n=0
for k,(o,f,tx,mv) in G.items(): n+=len(o.data.vertices)
print('OBJECTS',len(G),'verts',n,'build',time.time()-t); print({k:len(o.data.vertices) for k,(o,_,_,_) in G.items() if len(o.data.vertices)>1500})
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[1].default_value=1
# show albedo x ao
for m in bpy.data.materials:
    if m.node_tree and 'EM' in m.node_tree.nodes:
        nt=m.node_tree; k=nt.nodes.new('ShaderNodeVectorMath'); k.operation='SCALE'; src=nt.nodes['EM'].inputs[0].links[0].from_socket; nt.links.new(src,k.inputs[0]); nt.links.new(nt.nodes['EA'].inputs[0].links[0].from_socket,k.inputs['Scale']); nt.links.new(k.outputs[0],nt.nodes['EM'].inputs[0])
sc.cycles.samples=10; sc.cycles.use_denoising=True; sc.cycles.max_bounces=0; sc.view_settings.view_transform='Standard'; sc.view_settings.exposure=.7
CV={"thc":(75,-38,40,(-4.78,-.12,.86)),"low":(0,-30,34,(-4.95,.02,.62)),"lcon":(38,-58,62,(-4.72,-.15,1.10)),"rcon":(-42,-55,60,(-4.72,.12,1.10)),'front':(0,-24,80),'left':(62,-42,60),'right':(-62,-42,60),'ped':(0,-38,42),'laux':(27,-30,30),'raux':(-27,-30,30),'seat':(0,-68,80),'thr':(68,-52,30),'thr2':(110,-25,26,(-4.95,.0,.85)),'stk':(-55,-48,30),'back':(180,-10,90,(-5.45,0,1.05))}
for n in sys.argv[sys.argv.index('--')+1].split(','):
    cam(sc,*CV[n],w=1000,h=640); sc.render.filepath=S+'p_%s.png'%n; t=time.time(); bpy.ops.render.render(write_still=True); print('T',n,round(time.time()-t,1))
