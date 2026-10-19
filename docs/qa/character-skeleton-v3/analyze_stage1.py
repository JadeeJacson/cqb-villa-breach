"""Stage 1 gate analysis: compares a candidate packaged V2-format character
against the baseline on the frozen gates (docs/qa/character-skeleton-v3/stage1-gates.json).
usage: python analyze_stage1.py <baseline_dir> <candidate_dir> <gates.json> <out.json>
Reads only the animation-carrying module (00_Skin_HeadNeck.gltf). Pure numpy."""
import json,base64,sys,math
import numpy as np
CT={5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32}
NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def load(f):
    g=json.load(open(f));bufs=[base64.b64decode(b['uri'].split(',',1)[1]) for b in g['buffers']]
    def acc(i):
        a=g['accessors'][i];bv=g['bufferViews'][a['bufferView']];dt=CT[a['componentType']];n=NC[a['type']]
        off=bv.get('byteOffset',0)+a.get('byteOffset',0)
        arr=np.frombuffer(bufs[bv['buffer']],dt,count=a['count']*n,offset=off).reshape(a['count'],n).astype(np.float64)
        if a.get('normalized'):arr=arr/np.iinfo(dt).max
        return arr
    return g,acc
def qmul(a,b):
    x1,y1,z1,w1=a;x2,y2,z2,w2=b
    return np.array([w1*x2+x1*w2+y1*z2-z1*y2,w1*y2-x1*z2+y1*w2+z1*x2,w1*z2+x1*y2-y1*x2+z1*w2,w1*w2-x1*x2-y1*y2-z1*z2])
def qinv(q):return np.array([-q[0],-q[1],-q[2],q[3]])
def qmat(q):
    x,y,z,w=q
    return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
def sample(times,vals,t,rot):
    if t<=times[0]:return vals[0]
    if t>=times[-1]:return vals[-1]
    i=np.searchsorted(times,t)-1;u=(t-times[i])/(times[i+1]-times[i]);a=vals[i];b=vals[i+1]
    if rot and np.dot(a,b)<0:b=-b
    v=a*(1-u)+b*u
    return v/np.linalg.norm(v) if rot else v
class Char:
    def __init__(s,d):
        s.g,s.acc=load(d+'/parts/00_Skin_HeadNeck.gltf');s.nodes=s.g['nodes']
        s.idx={n.get('name'):i for i,n in enumerate(s.nodes)};s.parent={}
        for i,n in enumerate(s.nodes):
            for c in n.get('children',[]):s.parent[c]=i
        s.anims={a['name']:a for a in s.g['animations']}
    def tracks(s,clip):
        a=s.anims[clip];out={}
        for c in a['channels']:
            sm=a['samplers'][c['sampler']];out[(c['target']['node'],c['target']['path'])]=(s.acc(sm['input'])[:,0],s.acc(sm['output']))
        return out
    def times(s,clip):
        T=set()
        for (n,p),(t,v) in s.tracks(clip).items():T.update(np.round(t,5).tolist())
        return sorted(T)
    def local(s,tr,i,t):
        n=s.nodes[i]
        T=np.array(n.get('translation',[0,0,0]),float);R=np.array(n.get('rotation',[0,0,0,1]),float)
        if (i,'translation') in tr:T=sample(*tr[(i,'translation')],t,False)
        if (i,'rotation') in tr:R=sample(*tr[(i,'rotation')],t,True)
        return T,R
    def world(s,tr,i,t):
        T,R=s.local(tr,i,t)
        if i in s.parent:
            PT,PR=s.world(tr,s.parent[i],t);return PT+qmat(PR)@T,qmul(PR,R)
        return T,R
    def delta(s,tr,name,t):
        i=s.idx[name];_,R=s.local(tr,i,t);return qmul(qinv(np.array(s.nodes[i].get('rotation',[0,0,0,1]),float)),R)
def twist(d):a=2*math.degrees(math.atan2(d[1],d[3]));return (a+180)%360-180
def ang(d):return 2*math.degrees(math.acos(min(1,abs(d[3]))))
base=Char(sys.argv[1]);cand=Char(sys.argv[2]);gates=json.load(open(sys.argv[3]))
G=gates['twist'];C=gates['channels'];res={'clips':{},'failures':[]}
for clip in cand.anims:
    tb=base.tracks(clip);tc=cand.tracks(clip);ts=cand.times(clip)
    r={'max_axial_twist_deg':{},'hand_delta_mm':0,'hand_delta_deg':0,'missing_channels':[]}
    for side in 'LR':
        for b in ['lowerarm01','lowerarm02','wrist']:
            n=b+'.'+side;r['max_axial_twist_deg'][n]=round(max(abs(twist(cand.delta(tc,n,t))) for t in ts),2)
            r['max_axial_twist_deg']['baseline_'+n]=round(max(abs(twist(base.delta(tb,n,t))) for t in ts),2)
        for t in ts:
            pb,qb=base.world(tb,base.idx['wrist.'+side],t);pc,qc=cand.world(tc,cand.idx['wrist.'+side],t)
            r['hand_delta_mm']=max(r['hand_delta_mm'],float(np.linalg.norm(pb-pc))*1000)
            r['hand_delta_deg']=max(r['hand_delta_deg'],ang(qmul(qinv(qb),qc)))
    names={cand.nodes[i].get('name') for (i,p) in tc if p=='rotation'}
    r['missing_channels']=[n for n in C['must_be_animated_in_every_clip'] if n not in names]
    sp=[ang(cand.delta(tc,n,ts[0])) for n in ['spine05','spine04','spine03','spine02','spine01']]
    r['spine_max_share']=round(max(sp)/sum(sp),3) if sum(sp)>1e-6 else None
    nk=[ang(cand.delta(tc,n,ts[0])) for n in ['neck01','neck02','neck03','head']]
    r['head_share']=round(nk[3]/sum(nk),3) if sum(nk)>1e-6 else None
    r['clavicle_deg']={s:round(ang(cand.delta(tc,'clavicle.'+s,ts[0])),2) for s in 'LR'}
    r['metacarpal_deg']={n+'.'+s:round(ang(cand.delta(tc,n+'.'+s,ts[0])),2) for s in 'LR' for n in ['metacarpal3','metacarpal4']}
    r['hand_delta_mm']=round(r['hand_delta_mm'],4);r['hand_delta_deg']=round(r['hand_delta_deg'],4)
    f=res['failures']
    for side in 'LR':
        if r['max_axial_twist_deg']['wrist.'+side]>G['max_wrist_axial_twist_deg']:f.append(f'{clip}: wrist.{side} twist {r["max_axial_twist_deg"]["wrist."+side]}')
        for b in ['lowerarm01','lowerarm02']:
            if r['max_axial_twist_deg'][b+'.'+side]>G['max_lowerarm_segment_axial_twist_deg']:f.append(f'{clip}: {b}.{side} twist {r["max_axial_twist_deg"][b+"."+side]}')
    if r['hand_delta_mm']>G['hand_world_position_max_delta_mm']:f.append(f'{clip}: hand moved {r["hand_delta_mm"]} mm')
    if r['hand_delta_deg']>G['hand_world_rotation_max_delta_deg']:f.append(f'{clip}: hand rotated {r["hand_delta_deg"]} deg')
    if r['missing_channels']:f.append(f'{clip}: missing channels {r["missing_channels"]}')
    if r['spine_max_share'] and r['spine_max_share']>C['spine_single_segment_max_share']+1e-3:f.append(f'{clip}: spine share {r["spine_max_share"]}')
    if r['head_share'] and r['head_share']>C['head_max_share_of_neck_head_turn']+1e-3:f.append(f'{clip}: head share {r["head_share"]}')
    if clip=='kneel_hands_up':
        lo,hi=C['kneel_hands_up_clavicle_elevation_deg']
        for s in 'LR':
            if not lo<=r['clavicle_deg'][s]<=hi:f.append(f'kneel clavicle.{s} {r["clavicle_deg"][s]}')
    if clip in ('ready_idle','aim_idle','walk_ready','crouch_ready','crouch_walk','look_scan'):
        lo,hi=C['metacarpal_arch_deg_in_grip']
        for k,v in r['metacarpal_deg'].items():
            if not lo<=v<=hi:f.append(f'{clip}: {k} arch {v}')
    res['clips'][clip]=r
res['pass']=not res['failures']
json.dump(res,open(sys.argv[4],'w'),indent=1)
print('STAGE1_ANALYSIS pass=%s failures=%d'%(res['pass'],len(res['failures'])))
for x in res['failures'][:40]:print(' -',x)
