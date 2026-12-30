#!/usr/bin/env python3
"""Builds the maps and the bounding box of the vapour over the wing (Models/Effects/vapor/).

vapor-map.png    seen from above, one half of the aircraft (the other half is mirrored)
                 grey: height of the upper surface, continued beyond the edges    alpha: thickness of the airframe, 0 = no airframe
vapor-flow.png   same area    grey: how strongly the flow condenses there    alpha: place along the flow, 0 = where it starts, 0.5 = trailing edge
vapor-cloud.png  cloud noise, 64 slices of 64x64 that repeat in all directions; alpha is the next slice of grey
vapor.ac         the box in which vapor.frag looks for the cloud
The pictures are grey with alpha because FlightGear compresses coloured ones, and that breaks heights into steps.
Run it again after a change of the airframe. The numbers of the box and of the fins are printed for vapor.frag."""
import os,re
import numpy as np
from PIL import Image
from scipy import ndimage as nd
R=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../'); OUT=R+'Models/Effects/vapor/'
X0,X1,Y1,Z0,Z1=-3.5,9.5,6.0,-1.0,2.0       # area of the map in metres, x aft, y to the side, z up
W,H=512,256
def ac(f):
    out={}; L=open(f,errors='replace').read().split('\n'); i=0; o=None
    while i<len(L):
        t=L[i].split()
        if t[:1]==['OBJECT']: o=dict(loc=np.zeros(3),v=np.zeros((0,3)),f=[]); n=''
        elif t[:1]==['name']: out[L[i].split('"')[1]]=o
        elif t[:1]==['loc']: o['loc']=np.array(t[1:4],float)
        elif t[:1]==['numvert']: k=int(t[1]); o['v']=np.array([x.split()[:3] for x in L[i+1:i+1+k]],float).reshape(-1,3); i+=k
        elif t[:1]==['refs']: k=int(t[1]); o['f'].append([int(x.split()[0]) for x in L[i+1:i+1+k]]); i+=k
        i+=1
    return {n:((o['v']+o['loc'])[:,[0,2,1]],o['f']) for n,o in out.items()}      # to x aft, y side, z up
def raster(objs):
    top=np.full((H,W),-9.); bot=np.full((H,W),9.)
    for v,faces in objs:
        p=np.c_[(v[:,0]-X0)/(X1-X0)*W-.5,np.abs(v[:,1])/Y1*H-.5,v[:,2]]
        for f in faces:
            for k in range(1,len(f)-1):
                a,b,c=p[f[0]],p[f[k]],p[f[k+1]]; d=(b[0]-a[0])*(c[1]-a[1])-(c[0]-a[0])*(b[1]-a[1])
                if abs(d)<1e-9: continue
                x0,x1=int(max(0,np.floor(min(a[0],b[0],c[0])))),int(min(W-1,np.ceil(max(a[0],b[0],c[0]))))
                y0,y1=int(max(0,np.floor(min(a[1],b[1],c[1])))),int(min(H-1,np.ceil(max(a[1],b[1],c[1]))))
                if x1<x0 or y1<y0: continue
                X,Y=np.meshgrid(np.arange(x0,x1+1),np.arange(y0,y1+1))
                u=((X-a[0])*(c[1]-a[1])-(c[0]-a[0])*(Y-a[1]))/d; w=((b[0]-a[0])*(Y-a[1])-(X-a[0])*(b[1]-a[1]))/d
                m=(u>=-.02)&(w>=-.02)&(u+w<=1.02); z=a[2]+u*(b[2]-a[2])+w*(c[2]-a[2])
                s=(slice(y0,y1+1),slice(x0,x1+1)); top[s]=np.where(m,np.maximum(top[s],z),top[s]); bot[s]=np.where(m,np.minimum(bot[s],z),bot[s])
    return top,bot
def smooth(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
A=ac(R+'Models/F-35B.ac')
WING=('fuselage','spoilerL','flaperonL','thrusterL')       # spoilerL is the leading edge flap
if __name__=='__main__':
    top,bot=raster([A[n] for n in WING+('elevators','canopy')]); wt,_=raster([A[n] for n in WING])
    m=int(.9/Y1*H); t2=np.r_[top[:m][::-1],top[:m]]; t2=nd.grey_closing(t2,size=(1,101)); top[:m]=np.maximum(top[:m],t2[m:])          # closes the fan and the intake door
    inside=top>-8; print('covered %.0f%%'%(inside.mean()*100))
    idx=nd.distance_transform_edt(~inside,return_distances=False,return_indices=True); hs=nd.gaussian_filter(top[tuple(idx)],1.0)
    ref=np.where(inside,np.maximum(hs,top),nd.gaussian_filter(top[tuple(idx)],4))
    b2=nd.minimum_filter(np.r_[bot[::-1],bot],size=(45,45))[H:]; bot=np.where(inside&(np.abs(Y1*(np.arange(H)[:,None]+.5)/H)<2.6),nd.maximum_filter(b2,size=(31,31)),bot); bot=np.minimum(bot,top-.03)      # closes the bays
    thick=np.where(inside,np.clip(top-bot,.03,3),0)
    x=X0+(np.arange(W)+.5)/W*(X1-X0); y=(np.arange(H)+.5)/H*Y1; X,Y=np.meshgrid(x,y)
    wing=wt>-8; le=np.array([x[r][0] if r.any() else np.nan for r in [np.where(wing[j])[0] for j in range(H)]]); te=np.array([x[r][-1] if r.any() else np.nan for r in [np.where(wing[j])[0] for j in range(H)]])
    # where the flow starts to condense: behind the lift fan, at the shoulder of the intake, along the leading edge of the wing
    y0=np.array([0,.7,1.1,1.9,2.1]); start=np.interp(y,y0,[-.4,-.9,-2.5,-2.3,-.5]); start=np.where(y>2.05,np.where(np.isnan(le),9,le)-.05,start)
    end=np.where(y<2.05,4.0,np.where(np.isnan(te),10,np.minimum(te,4.6))); start[y>5.45]=start[y<=5.45][-1]; end[y>5.45]=end[y<=5.45][-1]
    start=nd.gaussian_filter1d(start,4); end=nd.gaussian_filter1d(end,6)
    s=np.clip((X-start[:,None])/(end-start)[:,None]/2,0,1)
    k=np.interp(y,[0,.6,1.1,1.5,2.1,2.7,3.6,4.6,5.2,5.6],[.35,.45,.9,1,1,.8,.6,.45,.2,0]); st=np.repeat(k[:,None],W,1)
    c=lambda a:np.uint8(np.clip(a,0,1)*255+.5)
    grey=lambda a,b,n:Image.fromarray(np.dstack([a,b])[::-1].copy(),'LA').save(OUT+n,optimize=True)
    grey(c((ref-Z0)/(Z1-Z0)),c(thick/3),'vapor-map.png'); grey(c(st),c(s),'vapor-flow.png')
    # noise that repeats: sum of octaves of smoothed random numbers, and a billowed layer for the round shapes
    N=64; rng=np.random.default_rng(35)
    def octave(cells):
        g=rng.random((cells,)*3); z=np.arange(N)*cells/N; i=np.floor(z).astype(int); f=z-i; f=f*f*(3-2*f); a=g
        for ax in range(3): a=np.moveaxis(a,ax,0); a=a[i%cells]*(1-f)[:,None,None]+a[(i+1)%cells]*f[:,None,None]; a=np.moveaxis(a,0,ax)
        return a
    def cells3(n):                                   # distance to the nearest of n^3 points: round, puffy shapes
        p=(np.stack(np.meshgrid(*[np.arange(n)]*3,indexing='ij'),-1).reshape(-1,3)+rng.random((n**3,3)))/n; q=np.stack(np.meshgrid(*[np.arange(N)/N]*3,indexing='ij'),-1).reshape(-1,3)
        from scipy.spatial import cKDTree
        d,_=cKDTree(p%1.0,boxsize=1).query(q); return 1-np.clip(d*n*1.15,0,1).reshape(N,N,N)
    f=sum(octave(c)*w for c,w in ((4,.5),(8,.27),(16,.15),(32,.08))); w3=cells3(4)*.6+cells3(8)*.27+cells3(16)*.13
    n=.5*(f-f.min())/(f.max()-f.min())+.5*(w3-w3.min())/(w3.max()-w3.min()); lo,hi=np.percentile(n,[1,99]); n=np.clip((n-lo)/(hi-lo),0,1)
    # equal share of every value, so that a threshold in the shader is a share of the volume
    n=(np.argsort(np.argsort(n.ravel()))/(n.size-1)).reshape(n.shape)*.5+n*.5
    at=np.zeros((8*N,8*N,2),np.uint8)
    for k in range(N): r,q=divmod(k,8); at[r*N:r*N+N,q*N:q*N+N,0]=c(n[k]); at[r*N:r*N+N,q*N:q*N+N,1]=c(n[(k+1)%N])
    grey(at[...,0],at[...,1],'vapor-cloud.png')
    lo,hi=(-2.9,-5.7,.25),(8.2,5.7,3.05); v=[(x,y,z) for x in (lo[0],hi[0]) for y in (lo[1],hi[1]) for z in (lo[2],hi[2])]
    q=[(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]
    # AC3D: x, up, -side
    o=['AC3Db','MATERIAL "vapor" rgb 1 1 1  amb 1 1 1  emis 0 0 0  spec 0 0 0  shi 0  trans 0.5','OBJECT world','kids 1','OBJECT poly','name "Vapor"','numvert 8']+['%g %g %g'%(a,c_,-b) for a,b,c_ in v]+['numsurf 6']
    for f_ in q: o+=['SURF 0x0','mat 0','refs 4']+['%d 0 0'%k for k in f_]
    open(OUT+'vapor.ac','w').write('\n'.join(o+['kids 0',''])); print('box',lo,hi)
