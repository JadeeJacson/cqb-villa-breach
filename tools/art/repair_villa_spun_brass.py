"""Give the original 48-sector Villa pendant one continuous, arc-length turning chart.
Keep all existing triangle corners, normals, materials and unrelated buffer views.
"""
import argparse
import hashlib
import json
import math
import struct
from pathlib import Path
from repair_villa_lathe_uv import FMT, N, access, decode, f32, triangulated_uv_report

ORIGINAL="810195da86d5ec815820c4b501d16c51b7f1b32a9ae986ede721a5d1494d3059"
PROFILE=[(0,.34),(.025,.35),(.23,.26),(.31,.095),(.32,.04),(.308,.037),
         (.302,.087),(.22,.249),(.025,.338),(0,.328),(0,.34)]
SEGMENTS=48


def digest(b):return hashlib.sha256(b).hexdigest()


def fractions():
    lengths=[0.0]
    for a,b in zip(PROFILE,PROFILE[1:]):lengths.append(lengths[-1]+math.dist(a,b))
    return [f32(d/lengths[-1]) for d in lengths]


def patch(data):
    import base64
    doc=json.loads(data);prefix,buf=decode(doc)
    node=next(n for n in doc['nodes'] if n['name']=='pendant_round__VL_Brass')
    prim,=doc['meshes'][node['mesh']]['primitives'];at=prim['attributes']
    assert set(at)=={'POSITION','NORMAL','TEXCOORD_0'}
    fields=(at['POSITION'],at['NORMAL'],at['TEXCOORD_0'],prim['indices'])
    pos,norm,old_uv,indices=[access(doc,buf,i) for i in fields]
    idx=[q[0] for q in indices];nv=SEGMENTS*len(PROFILE)
    if len(pos)!=nv or len(idx)!=3*2*SEGMENTS*(len(PROFILE)-1):raise ValueError("unexpected production topology")
    arc=fractions();uv=[]
    for i,(x,y,z) in enumerate(pos):
        ring,sec=divmod(i,SEGMENTS);height,radius=PROFILE[ring];a=math.tau*sec/SEGMENTS
        if math.dist((x,y,z),(radius*math.cos(a),height,radius*math.sin(a)))>1e-6:
            raise ValueError("unexpected production ring / sector ordering")
        uv.append((f32(sec/SEGMENTS),arc[ring]))
    p2=list(pos);n2=list(norm);u2=list(uv);ix=[];split={};before_seams=0
    for j in range(0,len(idx),3):
        tri=idx[j:j+3]
        sectors={i%SEGMENTS for i in tri}
        seam=0 in sectors and SEGMENTS-1 in sectors
        if seam:before_seams+=1
        for i in tri:
            if seam and i%SEGMENTS==0:
                if i not in split:
                    split[i]=len(p2);p2.append(pos[i]);n2.append(norm[i]);u2.append((1.0,uv[i][1]))
                ix.append(split[i])
            else:ix.append(i)
    assert len(split)==len(PROFILE)
    assert [p2[i] for i in ix]==[pos[i] for i in idx] and [n2[i] for i in ix]==[norm[i] for i in idx]
    changed={}
    for ai,values in zip(fields,[p2,n2,u2,[(i,) for i in ix]]):
        a=doc["accessors"][ai];v=doc["bufferViews"][a["bufferView"]]
        fmt="<"+FMT[a["componentType"]]*N[a["type"]]
        assert not a.get("byteOffset",0) and v.get('byteStride',struct.calcsize(fmt))==struct.calcsize(fmt)
        changed[a['bufferView']]=b''.join(struct.pack(fmt,*t) for t in values);a['count']=len(values)
        if 'min' in a:a['min']=[min(col) for col in zip(*values)]
        if 'max' in a:a['max']=[max(col) for col in zip(*values)]
    out=bytearray();end=0
    for i,v in sorted(enumerate(doc['bufferViews']),key=lambda t:t[1].get('byteOffset',0)):
        start=v.get('byteOffset',0);stop=start+v['byteLength'];assert end<=start<stop<=len(buf);end=stop
        out.extend(bytes(-len(out)%4));part=changed.get(i,buf[start:stop]);v['byteOffset']=len(out);v['byteLength']=len(part)
        out.extend(part)
    out.extend(bytes(-len(out)%4));doc['buffers'][0].update(uri=prefix+','+base64.b64encode(out).decode(),byteLength=len(out))
    receipt=dict(source_sha256=digest(data),triangles=len(idx)//3,split_vertices=len(split),
                 collapsed_before=triangulated_uv_report(old_uv,idx),collapsed_after=triangulated_uv_report(u2,ix),
                 seam_triangles_before=before_seams)
    assert receipt['collapsed_before']==96 and receipt['collapsed_after']==0 and before_seams==20
    return json.dumps(doc,ensure_ascii=False,separators=(',',':')).encode()+b'\n',receipt


def apply(directory):
    p=directory/'pendant_round.gltf';m=directory/'manifest.json';data=p.read_bytes();manifest=json.loads(m.read_bytes())
    entry=next(r for r in manifest['assets'] if r['id']=='pendant_round')
    sha=digest(data)
    if sha!=entry['sha256'] or len(data)!=entry['bytes']: raise ValueError("manifest / asset mismatch")
    record=manifest.get('spun_brass_chart',{})
    if record.get('target_sha256')==sha and record.get('source_sha256')==ORIGINAL:
        print("Original pendant chart already corrected:",sha);return
    if sha!=ORIGINAL: raise ValueError("unrecognized source shade")
    corrected,receipt=patch(data)
    entry.update(bytes=len(corrected),sha256=digest(corrected))
    receipt.update(target_sha256=entry['sha256'],tool='tools/art/repair_villa_spun_brass.py')
    manifest['spun_brass_chart']=receipt
    for target,content in [(p,corrected),(m,(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n').encode())]:
        temp=target.with_suffix(target.suffix+'.brass-tmp');temp.write_bytes(content);temp.replace(target)
    print(receipt)


if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--directory',type=Path,default=Path(__file__).resolve().parents[2]/'assets/environment/villa_living')
    apply(ap.parse_args().directory)
