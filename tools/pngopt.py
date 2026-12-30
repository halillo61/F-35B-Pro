#!/usr/bin/env python3
"""Makes PNG textures smaller. Needs Pillow and numpy.

  python3 tools/pngopt.py OUT 1 FILE...   paint textures: every colour value stays within 1/255, about 40 % smaller
  python3 tools/pngopt.py OUT 0 FILE...   lossless, for normal maps and other data

Run it in the aircraft directory. The results go to OUT with the same paths; look at them, then copy them back.
"""
import sys,os,zlib,struct,numpy as np
from PIL import Image
from concurrent.futures import ProcessPoolExecutor
CT={1:0,2:4,3:2,4:6}
def filters(a,bpp):
    h,w=a.shape; z=np.zeros((1,w),np.int16); up=np.vstack([z,a[:-1]]); L=np.zeros_like(a); L[:,bpp:]=a[:,:-bpp]; ul=np.vstack([z,L[:-1]])
    p=L+up-ul; pa,pb,pc=abs(p-L),abs(p-up),abs(p-ul); pae=np.where((pa<=pb)&(pa<=pc),L,np.where(pb<=pc,up,ul))
    return [((a-q)&255).astype(np.uint8) for q in (0*a,L,up,(L+up)//2,pae)]
def pack(rows): 
    c=zlib.compressobj(9,zlib.DEFLATED,15,9,zlib.Z_DEFAULT_STRATEGY); d=c.compress(rows)+c.flush()
    c=zlib.compressobj(9,zlib.DEFLATED,15,9,zlib.Z_FILTERED); e=c.compress(rows)+c.flush()
    return min(d,e,key=len)
def enc(px):
    h,w,b=px.shape; F=filters(px.reshape(h,w*b).astype(np.int16),b); cand=[]
    # row choice: smallest absolute sum, smallest entropy, and each fixed filter
    ss=np.array([np.minimum(f,256-f.astype(np.int16)).sum(1) for f in F]); cand.append(ss.argmin(0))
    en=np.array([[ (lambda c:-(c*np.log2(c/r.size)).sum())(np.bincount(r).astype(float)[np.bincount(r)>0]) for r in f] for f in F]); cand.append(en.argmin(0))
    cand+= [np.full(h,k) for k in range(5)]
    rows=[b''.join(bytes([k])+F[k][y].tobytes() for y,k in enumerate(c)) for c in cand]
    best=pack(min(rows,key=lambda r:len(zlib.compress(r,2))))
    ch=lambda t,d: struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))
    return b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',w,h,8,CT[b],0,0,0))+ch(b'IDAT',best)+ch(b'IEND',b'')
def job(t):
    out,err,f=t; i=Image.open(f); s=os.path.getsize(f)
    if i.mode not in('L','LA','RGB','RGBA') or 'transparency' in i.info: return f,s,s,'skip '+i.mode
    a=np.asarray(i); a=a.reshape(i.height,i.width,-1); q=a
    if err: q=np.minimum((a.astype(int)+1)//3*3,255).astype(np.uint8)
    d=enc(q); o=os.path.join(out,f); os.makedirs(os.path.dirname(o),exist_ok=True); open(o,'wb').write(d)
    e=int(abs(np.asarray(Image.open(o)).reshape(a.shape).astype(int)-a).max()); return f,s,len(d),'max error %d'%e
if __name__=='__main__':
    out,err=sys.argv[1],int(sys.argv[2])
    r=[]
    with ProcessPoolExecutor(2) as p:
        for t in p.map(job,[(out,err,f) for f in sys.argv[3:]]):
            r.append(t); f,a,b,n=t; print(f"{a//1024:5} -> {b//1024:5} K {100*b//a:3}% {n} {f}",flush=True)
    print('sum',sum(x[1] for x in r)//1024,'->',sum(min(x[1:3]) for x in r)//1024)
