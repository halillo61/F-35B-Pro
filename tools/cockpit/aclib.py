import re,math
def load(f):
    """flat list of objects: world-space verts (ac axes), faces [(mat,[(vi,u,v)])], header info"""
    L=open(f,errors='replace').read().split('\n'); mats=[l for l in L if l.startswith('MATERIAL')]; out=[]; i=0
    while not L[i].startswith('OBJECT'): i+=1
    def rec(i,off):
        o=dict(type=L[i].split()[1],name=None,loc=(0,0,0),v=[],f=[],tex=None,crease=45.0,extra=[]); i+=1; par=off
        while True:
            l=L[i]; k=l.split()[0] if l.split() else ''
            if k=='name': o['name']=l[5:].strip().strip('"')
            elif k=='loc': o['loc']=tuple(map(float,l.split()[1:4])); par=tuple(a+b for a,b in zip(off,o['loc']))
            elif k=='texture': o['tex']=l[8:].strip().strip('"') or None
            elif k=='crease': o['crease']=float(l.split()[1])
            elif k=='data': i+=1
            elif k=='numvert':
                n=int(l.split()[1]); o['v']=[tuple(a+b for a,b in zip(map(float,L[i+1+j].split()[:3]),par)) for j in range(n)]; i+=n
            elif k=='numsurf':
                n=int(l.split()[1]); i+=1
                for _ in range(n):
                    fl=int(L[i].split()[1],16); i+=1; m=0
                    if L[i].startswith('mat'): m=int(L[i].split()[1]); i+=1
                    r=int(L[i].split()[1]); i+=1
                    o['f'].append((m,[(int(a),float(b),float(c)) for a,b,c in (L[i+j].split()[:3] for j in range(r))],fl)); i+=r
                continue
            elif k=='kids':
                n=int(l.split()[1]); i+=1
                if o['v']: out.append(o)
                for _ in range(n): i=rec(i,par)
                return i
            i+=1
    rec(i,(0,0,0)); return mats,out
def save(f,mats,objs):
    w=['AC3Db']+mats+['OBJECT world','kids %d'%len(objs)]
    for o in objs:
        w+=['OBJECT poly','name "%s"'%o['name']]
        if o.get('tex'): w.append('texture "%s"'%o['tex'])
        w.append('crease %f'%o['crease']); w.append('numvert %d'%len(o['v']))
        w+=['%.5f %.5f %.5f'%tuple(p) for p in o['v']]; w.append('numsurf %d'%len(o['f']))
        for m,r,fl in o['f']:
            w+=['SURF 0x%x'%fl,'mat %d'%m,'refs %d'%len(r)]+['%d %.5f %.5f'%t for t in r]
        w.append('kids 0')
    open(f,'w').write('\n'.join(w)+'\n')
