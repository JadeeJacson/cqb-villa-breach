"""Shared offline rig/skin/surface math for the FPS hand grip solver and audits (numpy only)."""
import json,pathlib,numpy as np
def m34(a):
    m=np.eye(4);m[:3,:]=np.array(a,float).reshape(3,4);return m
def quat_to_m(q):
    x,y,z,w=q;return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
def m_to_quat(m):
    t=np.trace(m)
    if t>0:s=np.sqrt(t+1)*2;return np.array([(m[2,1]-m[1,2])/s,(m[0,2]-m[2,0])/s,(m[1,0]-m[0,1])/s,.25*s])
    i=int(np.argmax(np.diag(m)))
    if i==0:s=np.sqrt(1+m[0,0]-m[1,1]-m[2,2])*2;return np.array([.25*s,(m[0,1]+m[1,0])/s,(m[0,2]+m[2,0])/s,(m[2,1]-m[1,2])/s])
    if i==1:s=np.sqrt(1+m[1,1]-m[0,0]-m[2,2])*2;return np.array([(m[0,1]+m[1,0])/s,.25*s,(m[1,2]+m[2,1])/s,(m[0,2]-m[2,0])/s])
    s=np.sqrt(1+m[2,2]-m[0,0]-m[1,1])*2;return np.array([(m[0,2]+m[2,0])/s,(m[1,2]+m[2,1])/s,.25*s,(m[1,0]-m[0,1])/s])
def axis_angle(axis,ang):
    a=np.asarray(axis,float);a=a/np.linalg.norm(a);x,y,z=a;c,s=np.cos(ang),np.sin(ang);C=1-c
    return np.array([[c+x*x*C,x*y*C-z*s,x*z*C+y*s],[y*x*C+z*s,c+y*y*C,y*z*C-x*s],[z*x*C-y*s,z*y*C+x*s,c+z*z*C]])
class Rig:
    def __init__(self,d):
        self.d=pathlib.Path(d);self.r=json.loads((self.d/'rig.json').read_text(encoding="utf-8"));self.H=json.loads((self.d/'header.json').read_text(encoding="utf-8"))
        self.names=[b['name'] for b in self.r['bones']];self.parent=[b['parent'] for b in self.r['bones']];self.idx={n:i for i,n in enumerate(self.names)}
        self.children={i:[] for i in range(len(self.names))}
        for i,p in enumerate(self.parent):
            if p>=0:self.children[p].append(i)
        self.mesh={}
        for name,m in self.r['meshes'].items():
            v=np.fromfile(self.d/f'rig-{name}-vertex.f32',np.float32).reshape(-1,3).astype(float)
            per=m['per'];b=np.fromfile(self.d/f'rig-{name}-bones.i32',np.int32).reshape(-1,per);w=np.fromfile(self.d/f'rig-{name}-weights.f32',np.float32).reshape(-1,per).astype(float)
            binds=[(x['bone'],m34(x['pose'])) for x in m['binds']]
            self.mesh[name]={'v':v,'b':b,'w':w,'binds':binds,'dominant':np.array(self.H['meshes'][name]['dominant'])}
    def sample(self,label):return next(s for s in self.H['samples'] if s['label']==label)
    def local(self,sample):
        L=[]
        for p in sample['local_pose']:
            m=np.eye(4);m[:3,:3]=quat_to_m(p[3:7])*np.array(p[7:10]);m[:3,3]=p[0:3];L.append(m)
        return L
    def fk(self,L):
        G=[None]*len(L)
        def go(i):
            if G[i] is not None:return G[i]
            p=self.parent[i];G[i]=L[i] if p<0 else go(p)@L[i];return G[i]
        for i in range(len(L)):go(i)
        return G
    def subtree(self,i):
        out=[i];st=[i]
        while st:
            k=st.pop()
            for c in self.children[k]:out.append(c);st.append(c)
        return out
    def skin(self,name,G,skel_global,mask=None):
        m=self.mesh[name];v=m['v'] if mask is None else m['v'][mask];b=m['b'] if mask is None else m['b'][mask];w=m['w'] if mask is None else m['w'][mask]
        X=np.stack([G[bone]@bp for bone,bp in m['binds']])
        vh=np.c_[v,np.ones(len(v))];acc=np.zeros((len(v),4))
        for k in range(b.shape[1]):acc+=w[:,k:k+1]*np.einsum('nij,nj->ni',X[b[:,k]],vh)
        acc/=np.maximum(w.sum(1,keepdims=True),1e-9)
        return (skel_global@acc.T).T[:,:3]
def boundary_edges(T):
    import collections
    V=np.round(T.reshape(-1,3),5);ids={};idx=np.array([ids.setdefault(tuple(v),len(ids)) for v in V]).reshape(-1,3);E=collections.Counter()
    for a,b,c in idx:
        for e in ((a,b),(b,c),(c,a)):E[(min(e),max(e))]+=1
    return sum(1 for v in E.values() if v==1)
def tris(d,sample,groups=None):
    """List of per-mesh triangle arrays; parity is evaluated per mesh (overlapping closed parts)."""
    out=[]
    for k,p in sample['props'].items():
        if groups is None or p['group'] in groups:
            T=np.fromfile(pathlib.Path(d)/f"{sample['label']}-{k}.f32",np.float32).reshape(-1,3,3).astype(float)
            out.append({'key':k,'path':p['path'],'T':T,'closed':boundary_edges(T)<=max(8,len(T)//40) and len(T)>8})
    return out
def closest(P,T,chunk=48):
    """Return (distance, closest point) of points P to triangle soup T."""
    A,B,C=T[:,0],T[:,1],T[:,2];ab=B-A;ac=C-A;D=np.empty(len(P));Q=np.empty((len(P),3))
    for i0 in range(0,len(P),chunk):
        p=P[i0:i0+chunk,None,:];ap=p-A
        d1=(ab*ap).sum(-1);d2=(ac*ap).sum(-1);bp=p-B;d3=(ab*bp).sum(-1);d4=(ac*bp).sum(-1);cp=p-C;d5=(ab*cp).sum(-1);d6=(ac*cp).sum(-1)
        va=d3*d6-d5*d4;vb=d5*d2-d1*d6;vc=d1*d4-d3*d2;den=va+vb+vc;den=np.where(np.abs(den)<1e-18,1e-18,den)
        q=A+(vb/den)[...,None]*ab+(vc/den)[...,None]*ac;inside=(va>=0)&(vb>=0)&(vc>=0)
        cands=[np.where(inside[...,None],q,np.inf)]
        for a,b in ((A,B),(A,C),(B,C)):
            t=np.clip(((p-a)*(b-a)).sum(-1)/np.maximum(((b-a)**2).sum(-1),1e-18),0,1);cands.append(a+t[...,None]*(b-a))
        dist=np.stack([((p-c)**2).sum(-1) for c in cands]);arg=dist.argmin(0);dd=np.take_along_axis(dist,arg[None],0)[0]
        j=dd.argmin(1);D[i0:i0+chunk]=np.sqrt(dd[np.arange(len(j)),j])
        cs=np.stack(cands);Q[i0:i0+chunk]=cs[arg[np.arange(len(j)),j],np.arange(len(j)),j]
    return D,Q
def inside(P,T,chunk=48):
    """Majority vote of 3-ray parity; meaningful for closed meshes only."""
    if len(P)==0:return np.zeros(0,bool)
    if len(P)>chunk:return np.concatenate([inside(P[i:i+chunk],T) for i in range(0,len(P),chunk)])
    A,B,C=T[:,0],T[:,1],T[:,2];e1=B-A;e2=C-A;votes=np.zeros(len(P),int)
    for Dv in np.array([[.577,.577,.577],[-.8,.36,.48],[.1,-.97,.22]]):
        h=np.cross(Dv,e2);a=(e1*h).sum(-1);ok=np.abs(a)>1e-12;f=np.where(ok,1/np.where(ok,a,1),0)
        s=P[:,None,:]-A;u=f*(s*h).sum(-1);q=np.cross(s,e1);v=f*(q*Dv).sum(-1);t=f*(e2*q).sum(-1)
        votes+=((ok&(u>=0)&(v>=0)&(u+v<=1)&(t>1e-9)).sum(1)%2==1)
    return votes>=2
def signed(P,meshes):
    """Positive gap outside, negative depth inside any closed mesh (depth = distance to nearest surface)."""
    lo=P.min(0)-.06;hi=P.max(0)+.06;near_meshes=[m for m in meshes if np.all((m['T'].reshape(-1,3).max(0)>lo)&(m['T'].reshape(-1,3).min(0)<hi))]
    if not near_meshes:return np.full(len(P),np.inf),P.copy()
    T=np.concatenate([m['T'] for m in near_meshes]);sel=np.all((T.max(1)>lo)&(T.min(1)<hi),1);T=T[sel]
    if len(T)==0:return np.full(len(P),np.inf),P.copy()
    D,Q=closest(P,T);near=D<0.05;ins=np.zeros(len(P),bool)
    if near.any():
        idx=np.where(near)[0]
        for m in near_meshes:
            if not m['closed']:continue
            Tm=m['T'];bl=Tm.reshape(-1,3).min(0);bh=Tm.reshape(-1,3).max(0);inbox=np.all((P[idx]>bl)&(P[idx]<bh),1)
            if inbox.any():ins[idx[inbox]]|=inside(P[idx[inbox]],Tm)
    return np.where(ins,-D,D),Q
