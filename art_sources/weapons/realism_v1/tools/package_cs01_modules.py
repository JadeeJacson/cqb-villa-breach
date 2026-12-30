"""Split Blender's genuine glTF into standard self-contained glTF modules.
No custom encoding, extension disguises or runtime base64 decoders.
Core retains all semantic Empty hierarchy; decorative geometry modules carry no anchors.
"""
import json,pathlib,base64,copy,sys
ROOT=pathlib.Path(__file__).resolve().parents[4]
def package(family):
 p=ROOT/'assets/models/weapons/realism_v1'/family;d=json.loads((p/'whole.gltf').read_text(encoding="utf-8"));buffers=[(p/b['uri']).read_bytes() for b in d['buffers']]
 names={n.get('name'):i for i,n in enumerate(d['nodes'])}
 def descendants(i):
  out=[i]
  for ch in d['nodes'][i].get('children',[]):out+=descendants(ch)
  return out
 sets={name:set(descendants(names['ART_'+name])) for name in ('foreend','furniture','magazine','optic')}
 extras=set.union(*sets.values());sets['core']=set(range(len(d['nodes'])))-extras
 # Retain empty ART module parents in core, meshes added under their saved local frames.
 for name in ('foreend','furniture','magazine','optic'):sets['core'].add(names['ART_'+name])
 reports={}
 for part in ('core','foreend','furniture','magazine','optic'):
  ids=sorted(sets[part] if part=='core' else sets[part]-{names['ART_'+part]});mp={old:new for new,old in enumerate(ids)}
  out={'asset':d['asset'],'scene':0,'scenes':[{'nodes':[]}],'nodes':[],'meshes':[],'accessors':[],'bufferViews':[],'buffers':[],'materials':[]}
  am={};mm={};matmap={};tm={};im={};sm={};raw=bytearray()
  def view(v):
   b=d['bufferViews'][v];start=b.get('byteOffset',0);chunk=buffers[b['buffer']][start:start+b['byteLength']]
   while len(raw)%4:raw.append(0)
   n=copy.deepcopy(b);n['buffer']=0;n['byteOffset']=len(raw);raw.extend(chunk);i=len(out['bufferViews']);out['bufferViews'].append(n);return i
  vm={}
  def accessor(a):
   if a in am:return am[a]
   n=copy.deepcopy(d['accessors'][a]);v=n['bufferView']
   if v not in vm:vm[v]=view(v)
   n['bufferView']=vm[v];am[a]=len(out['accessors']);out['accessors'].append(n);return am[a]
  def texture(t):
   if t in tm:return tm[t]
   n=copy.deepcopy(d['textures'][t]);src=n['source']
   if src not in im:
    image=copy.deepcopy(d['images'][src]);image['uri']='data:image/png;base64,'+base64.b64encode((p/image['uri']).read_bytes()).decode();im[src]=len(out.setdefault('images',[]));out['images'].append(image)
   n['source']=im[src]
   if 'sampler' in n:
    si=n['sampler']
    if si not in sm:sm[si]=len(out.setdefault('samplers',[]));out['samplers'].append(d['samplers'][si])
    n['sampler']=sm[si]
   tm[t]=len(out.setdefault('textures',[]));out['textures'].append(n);return tm[t]
  def material(m):
   if m in matmap:return matmap[m]
   n=copy.deepcopy(d['materials'][m])
   def fix(x):
    if isinstance(x,dict):
     for k,v in x.items():
      if k.endswith('Texture') and isinstance(v,dict) and 'index' in v:v['index']=texture(v['index'])
      else:fix(v)
    elif isinstance(x,list):
     for v in x:fix(v)
   fix(n);matmap[m]=len(out['materials']);out['materials'].append(n);return matmap[m]
  parented=set()
  for old in ids:
   n=copy.deepcopy(d['nodes'][old]);n['children']=[mp[x] for x in n.get('children',[]) if x in mp];parented.update(n['children'])
   if not n['children']:n.pop('children',None)
   if 'mesh' in n:
    m=n['mesh']
    if m not in mm:
     me=copy.deepcopy(d['meshes'][m])
     for pr in me['primitives']:
      pr['attributes']={k:accessor(v) for k,v in pr['attributes'].items()}
      if 'indices' in pr:pr['indices']=accessor(pr['indices'])
      if 'material' in pr:pr['material']=material(pr['material'])
     mm[m]=len(out['meshes']);out['meshes'].append(me)
    n['mesh']=mm[m]
   out['nodes'].append(n)
  out['scenes'][0]['nodes']=[i for i in range(len(ids)) if i not in parented]
  out['buffers']=[{'byteLength':len(raw),'uri':'data:application/octet-stream;base64,'+base64.b64encode(raw).decode()}]
  (p/(part+'.gltf')).write_text(json.dumps(out,separators=(',',':'))+'\n')
  reports[part]={'bytes':(p/(part+'.gltf')).stat().st_size,'meshes':len(out['meshes']),'nodes':len(out['nodes']),'images':len(out.get('images',[]))}
 print(family,json.dumps(reports))
 return reports
if __name__=='__main__':package(sys.argv[1])
