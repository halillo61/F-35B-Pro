import bpy,sys,os,math,time; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from mathutils import Matrix,Vector
import aclib
from ckpath import WORK,ORIG as M
def A2B(p): return (p[0],-p[2],p[1])
PCD=Matrix.Translation((-5.525,-0.0087,0.715))@Matrix.Rotation(math.radians(-17),4,'Y')
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc=bpy.context.scene; sc.render.engine='CYCLES'
    pr=bpy.context.preferences.addons['cycles'].preferences
    for t in ('HIP','OPTIX','CUDA','ONEAPI'):
        try:
            pr.compute_device_type=t; pr.get_devices()
            d=[x for x in pr.devices if x.type==t]
            if d:
                for x in pr.devices: x.use=x.type==t
                sc.cycles.device='GPU'; print('DEVICE',t,[x.name for x in d]); break
        except Exception as e: pass
    return sc
def mk(o,mx=None):
    me=bpy.data.meshes.new(o['name']); seen=set(); fs=[]; ms=[]
    for m,r,_ in o['f']:
        t=[a for a,_,_ in r]
        if len(set(t))<3: continue
        k=tuple(sorted(t)); 
        if k in seen: continue
        seen.add(k); fs.append(t); ms.append(m)
    me.from_pydata([A2B(p) for p in o['v']],[],fs); me.validate()
    ob=bpy.data.objects.new(o['name'],me); bpy.context.scene.collection.objects.link(ob)
    if mx: ob.matrix_world=mx
    return ob,ms
def cam(sc,yaw,pitch,fov,eye=(-4.70,0,1.15),w=1200,h=675):
    c=bpy.data.cameras.new('c'); o=bpy.data.objects.new('c',c); sc.collection.objects.link(o)
    c.angle=math.radians(fov); c.clip_start=.02
    # looks towards -X; yaw>0 = left (-Y)
    d=Vector((-math.cos(math.radians(pitch))*math.cos(math.radians(yaw)),-math.cos(math.radians(pitch))*math.sin(math.radians(yaw)),math.sin(math.radians(pitch))))
    o.rotation_euler=d.to_track_quat('-Z','Y').to_euler(); o.location=eye
    sc.camera=o; sc.render.resolution_x=w; sc.render.resolution_y=h; return o
