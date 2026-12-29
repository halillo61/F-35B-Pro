import pickle,glob,sys,os,numpy as np,aclib
from ckpath import WORK,REPO as R,ORIG as O
os.chdir(WORK)
from PIL import Image,ImageFilter
from scipy import ndimage as nd
os.makedirs(R+'Models/Cockpit',exist_ok=True)
F={'C':{},'P':{}}
for tx in ('tub','seat','ctl','pnl'):
    ACM,f,LEG=pickle.load(open('geo_%s.pkl'%tx,'rb'))
    for k in 'CP':
        for o in f[k]: F[k][o['name']]=o
    if len(sys.argv)>1 and tx not in sys.argv[1].split(','): continue
    z=np.load('bk_%s.npz'%tx); c=z['col'].astype(np.float32); ao=z['ao'].astype(np.float32); n=c.shape[0]; cov,aoc=z['cov'],z['aoc']
    ix=nd.distance_transform_edt(~aoc,return_distances=False,return_indices=True); ao=ao[ix[0],ix[1]]; ao=nd.gaussian_filter(ao,.7)
    ix=nd.distance_transform_edt(~cov,return_distances=False,return_indices=True); c=c[ix[0],ix[1]]; del ix
    ao=np.asarray(Image.fromarray(ao).resize((n,n),Image.BICUBIC)).clip(0,1)
    c=c*(1.30*(.34+.66*ao**1.1))[...,None]; c=np.where(c<=.0031308,c*12.92,1.055*np.maximum(c,1e-6)**(1/2.4)-.055)
    im=Image.fromarray(np.uint8((c[::-1]*255+.5).clip(0,255))); im=im.resize((im.width//2,im.height//2),Image.LANCZOS); p=R+('Models/Instruments/PCD/' if tx=='pnl' else 'Models/Cockpit/')+'ck_%s.png'%tx; im.save(p,optimize=False,compress_level=6); print(p,im.size,os.path.getsize(p)//1024,'KB')
# night legends: one overlay object per file, lit by the cockpit lighting level
K=3.0; N=2048
for fk,isP,tn in (('C',False,'Cockpit/ck_legends.png'),('P',True,'ck_legends.png')):
    img=Image.new('L',(N,N),0); x=y=rh=0; ob=dict(name='panel_legends',crease=40.0,tex=tn,v=[],f=[])
    it=[]
    for (n,lo,u,v,nn,p,w,h) in LEG:
        if p!=isP: continue
        im=Image.open('dec/%s_leg.png'%n); bb=im.getbbox()
        if not bb: continue               # nothing printed that lights up
        X,Y=im.size; bb=(max(0,bb[0]-6),max(0,bb[1]-6),min(X,bb[2]+6),min(Y,bb[3]+6)); it.append((im.crop(bb),bb[0]/X,1-bb[3]/Y,bb[2]/X,1-bb[1]/Y,n,lo,u,v,nn,w,h))
    for (im,a0,b0,a1,b1,n,lo,u,v,nn,w,h) in sorted(it,key=lambda t:-t[0].size[1]):
        W,H=int(im.size[0]/10*K),int(im.size[1]/10*K)
        if x+W+6>N: x=0; y+=rh+6; rh=0
        assert y+H<N,(n,y,H); img.paste(im.resize((W,H),Image.LANCZOS),(x,y)); b=len(ob['v'])
        for a,q in ((a0,b0),(a1,b0),(a1,b1),(a0,b1)):
            P=[lo[i]+u[i]*w*a+v[i]*h*q+nn[i]*.0007 for i in range(3)]; ob['v'].append((P[0],P[2],-P[1]))
        U0,U1,V0,V1=x/N,(x+W)/N,1-(y+H)/N,1-y/N
        ob['f'].append((len(ACM),[(b,U0,V0),(b+1,U1,V0),(b+2,U1,V1),(b+3,U0,V1)],0x10)); x+=W+6; rh=max(rh,H)
    g=np.asarray(img); Image.fromarray(np.dstack([np.full_like(g,255)]*3+[g])).save(R+'Models/'+('Instruments/PCD/' if isP else '')+tn,compress_level=6); F[fk]['panel_legends']=ob
ACM=ACM+['MATERIAL "ck_legend" rgb 0 0 0  amb 0 0 0  emis 1 0.62 0.24  spec 0 0 0  shi 1  trans 0']; nm=len(ACM)
# ---- write the model files; objects that are not rebuilt keep their original data
def write(dst,src,new,keep):
    mats,obs=aclib.load(O+src); used=sorted({m for o in obs if keep(o['name']) for m,_,_ in o['f']}); mp={m:nm+i for i,m in enumerate(used)}
    out=[]
    for o in obs:
        if o['name']=='pcd_screen': o['v']=[(.007,-.105,.300),(.007,-.105,-.300),(.007,.120,-.300),(.007,.120,.300)]   # 600 x 225 mm, the 8:3 shape of the picture
        if o['name']=='pcd_bezel_top': o['v']=[(x,min(y,.1245),z) for x,y,z in o['v']]   # the brow hides the rest; a second layer would darken the EO-DAS view
        if keep(o['name']): out.append(dict(name=o['name'],crease=o['crease'],tex=o['tex'],v=o['v'],f=[(mp[m],r,fl) for m,r,fl in o['f']]))
    out+=[new[k] for k in new]; L=out[-1]; 
    aclib.save(R+'Models/'+dst,ACM+[mats[m] for m in used],out); print(dst,len(out),'objects',sum(len(o['v']) for o in out),'verts',os.path.getsize(R+'Models/'+dst)//1024,'KB'); return [o['name'] for o in out]
ledm='gear_light_N gear_light_L gear_light_R gear_caution_led'.split()
for n in ledm:
    if n in F['P']:
        for i,(m,r,fl) in enumerate(F['P'][n]['f']): F['P'][n]['f'][i]=(1000 if n!='gear_caution_led' else 1001,r,fl)
ACM+=['MATERIAL "ck_led_green" rgb 0.10 0.90 0.25  amb 0.08 0.50 0.15  emis 0.10 0.90 0.25  spec 0.5 0.6 0.5  shi 80  trans 0','MATERIAL "ck_led_red" rgb 0.90 0.12 0.10  amb 0.50 0.08 0.06  emis 0.85 0.10 0.08  spec 0.5 0.4 0.4  shi 80  trans 0']
for n in ledm: F['P'][n]['f']=[(nm+m-1000,r,fl) for m,r,fl in F['P'][n]['f']]
nm+=2
cn=write('Cockpit.ac','Cockpit.ac',F['C'],lambda n:n=='panel')
pn=write('Instruments/PCD/pcd_3d.ac','Instruments/PCD/pcd_3d.ac',F['P'],lambda n:n.startswith(('pcd_','btn_')) or n=='sfd_screen')
pickle.dump((cn,pn),open('names.pkl','wb')); print(cn,pn)
