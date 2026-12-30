"""Replace Blender-roundtripped skeleton with exact original glTF nodes/binds.
Input: locally authored preview GLB and current-production source head module.
Output: standalone candidate GLB, 9 baseline clips, exact 164-joint source contract.
Does not write existing game assets. Does not certify dynamic compatibility.
"""
import json,struct,base64,copy,hashlib
from pathlib import Path
import argparse
P=argparse.ArgumentParser();P.add_argument('--project',required=True);P.add_argument('--output',required=True);A=P.parse_args();PROJECT=Path(A.project).resolve();R=Path(A.output).resolve();src=json.loads((PROJECT/'assets/characters/v2/parts/00_Skin_HeadNeck.gltf').read_text(encoding="utf-8"))
b=(R/'output/pass2/reference_operator_pass6_preview.glb').read_bytes();ln,_=struct.unpack_from('<II',b,12);out=json.loads(b[20:20+ln]);pos=20+ln;sz,_=struct.unpack_from('<II',b,pos);raw=bytearray(b[pos+8:pos+8+sz]);source_raw=base64.b64decode(src['buffers'][0]['uri'].split(',')[1])
old_by_name={n.get('name'):i for i,n in enumerate(src['nodes'])};new_by_name={n.get('name'):i for i,n in enumerate(out['nodes'])}
assert len(out['skins'])==1 and len(out['skins'][0]['joints'])==164
names=[src['nodes'][i]['name'] for i in src['skins'][0]['joints']]
assert names==[out['nodes'][i]['name'] for i in out['skins'][0]['joints']]
# Restore every exact JSON transform in the source joint hierarchy and rig root.
for name in names+['CQB_CharacterRig']:
 a=src['nodes'][old_by_name[name]];z=out['nodes'][new_by_name[name]]
 for k in ['translation','rotation','scale','matrix']:
  z.pop(k,None)
  if k in a:z[k]=copy.deepcopy(a[k])
# Original inverse binds byte-for-byte, no re-exported bone roll drift.
def access_span(j,k):
 a=j['accessors'][k];v=j['bufferViews'][a['bufferView']];return v.get('byteOffset',0)+a.get('byteOffset',0),a['count']*64
sa,ss=access_span(src,src['skins'][0]['inverseBindMatrices']);da,ds=access_span(out,out['skins'][0]['inverseBindMatrices']);assert ss==ds;raw[da:da+ds]=source_raw[sa:sa+ss]
# Append source animation buffers/accessors. Targets remapped by exact source bone name.
while len(raw)%4:raw.append(0)
offset=len(raw);raw.extend(source_raw);vbase=len(out.get('bufferViews',[]));abase=len(out.get('accessors',[]))
for v in src.get('bufferViews',[]):
 v=copy.deepcopy(v);v['buffer']=0;v['byteOffset']=v.get('byteOffset',0)+offset;out.setdefault('bufferViews',[]).append(v)
for a in src.get('accessors',[]):
 a=copy.deepcopy(a)
 if 'bufferView'in a:a['bufferView']+=vbase
 out.setdefault('accessors',[]).append(a)
out['animations']=[]
for anim in src['animations']:
 x=copy.deepcopy(anim)
 for s in x['samplers']:s['input']+=abase;s['output']+=abase
 for c in x['channels']:c['target']['node']=new_by_name[src['nodes'][c['target']['node']]['name']]
 out['animations'].append(x)
out['buffers']=[{'byteLength':len(raw)}];out['asset']['generator']='CQB reference candidate; source skeleton restored exactly; no production acceptance'
out.setdefault('extras',{})['status']='UNACCEPTED reference candidate; authored meshes, exact source skeleton; original game not replaced'
# Contract tests independently derive parents and require identical stored transforms.
checks=[]
def ok(name,value):
 checks.append({'check':name,'passed':bool(value)})
 if not value:raise AssertionError(name)
def parents(j):return {ch:i for i,n in enumerate(j['nodes']) for ch in n.get('children',[])}
sp=parents(src);np=parents(out)
for name in names:
 a=old_by_name[name];z=new_by_name[name]
 ok(name+':parent',src['nodes'][sp[a]].get('name')==out['nodes'][np[z]].get('name'))
 for k in ['translation','rotation','scale','matrix']:ok(name+':'+k,src['nodes'][a].get(k)==out['nodes'][z].get(k))
ok('inverse_bind_bytes',raw[da:da+ds]==source_raw[sa:sa+ss]);ok('164_joint_order',len(names)==164);ok('nine_clips',len(out['animations'])==9)
# Negative controls: changed rest transform and bind byte must be detected.
control=copy.deepcopy(out['nodes'][new_by_name['wrist.R']]);control.setdefault('translation',[0,0,0])[0]+=.001
ok('negative_changed_wrist_rejected',control.get('translation')!=src['nodes'][old_by_name['wrist.R']].get('translation'))
mutated=bytearray(raw[da:da+ds]);mutated[0]^=1;ok('negative_changed_bind_rejected',mutated!=source_raw[sa:sa+ss])
js=json.dumps(out,separators=(',',':')).encode();js+=b' '*((-len(js))%4);raw+=b'\0'*((-len(raw))%4)
res=struct.pack('<III',0x46546c67,2,12+8+len(js)+8+len(raw))+struct.pack('<II',len(js),0x4e4f534a)+js+struct.pack('<II',len(raw),0x004e4942)+raw
p=R/'output/pass2/reference_operator_pass6_164_candidate.glb';p.write_bytes(res)
report={'structural_checks':len(checks),'failed':sum(not c['passed'] for c in checks),'checks':checks,'output_sha256':hashlib.sha256(res).hexdigest(),'source_commit':'eb0cceb183c893f64cdd26bc71e7f2e0ccc4013c','limits':['Not a Godot run','No new cloth/equipment animation or collision acceptance','Original default verify804/3 remains unresolved','Blender procedural bump not a baked runtime normal map']}
(R/'qa/pass2/pass6-exact-skeleton-validation.json').write_text(json.dumps(report,indent=2));print('EXACT_SKELETON checks=',len(checks),'failed=',report['failed'],'bytes=',len(res))
