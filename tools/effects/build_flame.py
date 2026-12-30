#!/usr/bin/env python3
"""Writes Models/Effects/Afterburner/flame.ac, the two shapes in which flame.frag draws the afterburner.

x = 0 is the exit of the nozzle, x aft. Furnace: inside the duct and the nozzle, only its far side is drawn, so the
petals hide it from the side. Plume: behind the exit."""
import os,math
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../Models/Effects/Afterburner/flame.ac')
N=32
SHAPES={'Furnace':[(-1.15,.500),(-.52,.500),(-.06,.455)],'Plume':[(.02,.56),(1.2,.72),(9.0,.72)]}     # (x, radius) from front to back
o=['AC3Db','MATERIAL "flame" rgb 1 1 1  amb 1 1 1  emis 0 0 0  spec 0 0 0  shi 0  trans 0.5','OBJECT world','kids %d'%len(SHAPES)]
for name,rings in SHAPES.items():
    v=[(x,r*math.cos(2*math.pi*k/N),r*math.sin(2*math.pi*k/N)) for x,r in rings for k in range(N)]
    f=[[i*N+k,i*N+(k+1)%N,(i+1)*N+(k+1)%N,(i+1)*N+k] for i in range(len(rings)-1) for k in range(N)]
    f+=[[k for k in range(N)][::-1],[(len(rings)-1)*N+k for k in range(N)]]
    # outward normals, whatever the order above
    def out(q):
        a,b,c=(v[q[i]] for i in (0,1,2)); u=[b[i]-a[i] for i in range(3)]; w=[c[i]-a[i] for i in range(3)]
        n=(u[1]*w[2]-u[2]*w[1],u[2]*w[0]-u[0]*w[2],u[0]*w[1]-u[1]*w[0]); m=[sum(v[i][j] for i in q)/len(q) for j in range(3)]
        mid=(sum(r[0] for r in rings)/len(rings),0,0)
        return q if sum(n[j]*(m[j]-mid[j]) for j in range(3))>0 else q[::-1]
    o+=['OBJECT poly','name "%s"'%name,'numvert %d'%len(v)]+['%.4f %.4f %.4f'%p for p in v]+['numsurf %d'%len(f)]
    for q in f: q=out(q); o+=['SURF 0x0','mat 0','refs %d'%len(q)]+['%d 0 0'%i for i in q]
    o.append('kids 0')
open(OUT,'w').write('\n'.join(o)+'\n'); print('flame.ac written')
