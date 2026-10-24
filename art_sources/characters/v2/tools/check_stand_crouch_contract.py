"""Compare delivered glTF rest/bind contract against unchanged delivered PR4 authoring-probe V2."""
import pathlib,json,base64,struct,hashlib
REPO=pathlib.Path(__file__).resolve().parents[4]
def load(folder):
 root=REPO/'assets/characters'/folder;m=json.loads((root/'manifest.json').read_text(encoding="utf-8"));p=root/next(x['path'] for x in m['modules'] if x['primary']);return json.loads(p.read_text(encoding="utf-8")),p
source=REPO/'assets/characters/v2_authoring_probes/parts/00_Skin_HeadNeck.gltf'
if hashlib.sha256(source.read_bytes()).hexdigest()!='25c85624e7cae595c237fcc34cddae88ce8c8d09f1ca9201e3ad6295801625cc':raise RuntimeError('Reference fingerprint differs from pinned PR4 delivery')
ref=json.loads(source.read_text(encoding="utf-8"));new,dest=load('v2_stand_crouch')
def contract(d):
 js=d['skins'][0]['joints'];parents={child:i for i,n in enumerate(d['nodes']) for child in n.get('children',[])}
 return [{'name':d['nodes'][i]['name'],'parent':d['nodes'][parents[i]]['name'] if i in parents else None,'translation':d['nodes'][i].get('translation',[0,0,0]),'rotation':d['nodes'][i].get('rotation',[0,0,0,1]),'scale':d['nodes'][i].get('scale',[1,1,1])} for i in js]
def binds(d):
 a=d['accessors'][d['skins'][0]['inverseBindMatrices']];v=d['bufferViews'][a['bufferView']];b=base64.b64decode(d['buffers'][v['buffer']]['uri'].split(',',1)[1]);off=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',64)
 return [x for i in range(a['count']) for x in struct.unpack_from('<16f',b,off+i*stride)]
a,b=contract(ref),contract(new);ra,rb=binds(ref),binds(new);error=max(abs(x-y) for x,y in zip(ra,rb)) if len(ra)==len(rb) else None
r={'deform_bones':len(b),'names_order_parents_rest_exact':a==b,'inverse_bind_max_component_error':error,'reference_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'candidate_sha256':hashlib.sha256(dest.read_bytes()).hexdigest(),'failures':[]}
if len(b)!=164 or a!=b:r['failures'].append('rest_contract')
if error!=0:r['failures'].append('inverse_bind')
(REPO/'docs/qa/character-v2-stand-crouch/reports/runtime-contract.json').write_text(json.dumps(r,indent=2)+'\n');print('STAND_CROUCH_RUNTIME_CONTRACT_DONE',json.dumps(r))
if r['failures']:raise RuntimeError(str(r['failures']))
