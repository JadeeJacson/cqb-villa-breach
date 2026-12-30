"""Turn the authored GLB into standard text glTF modules with packaged texture assets.
No proprietary importer, binary-as-text file, or runtime base64 decoder is used.
The skin hierarchy and inverse-bind table are identical across every module.
"""
import argparse,base64,copy,hashlib,json,pathlib,struct
from fit_eyebrows import fit_package
from neutral_blink import apply_package as apply_neutral_blink
from face_finish import apply_package as apply_neutral_face_finish
from skin_detail import BASE_GLB_SHA256 as NEUTRAL_SKIN_SOURCE, apply_package as apply_neutral_skin_detail

def unpack(path):
    raw=path.read_bytes(); magic,version,total=struct.unpack_from('<4sII',raw)
    if magic!=b'glTF' or version!=2 or total!=len(raw):raise ValueError('Invalid GLB header')
    offset=12;doc=None;binary=None
    while offset<len(raw):
        length,kind=struct.unpack_from('<II',raw,offset);chunk=raw[offset+8:offset+8+length];offset+=8+length
        if kind==0x4e4f534a:doc=json.loads(chunk)
        elif kind==0x004e4942:binary=chunk
    if doc is None or binary is None:raise ValueError('GLB must have JSON and BIN chunks')
    return doc,binary,raw

def values(doc,binary,index):
    a=doc['accessors'][index];v=doc['bufferViews'][a['bufferView']]
    if a['componentType']!=5126 or 'sparse' in a:raise ValueError('Animation accessor must use dense float32')
    width={'SCALAR':1,'VEC3':3,'VEC4':4}[a['type']];stride=v.get('byteStride',width*4)
    offset=v.get('byteOffset',0)+a.get('byteOffset',0)
    return [struct.unpack_from('<'+'f'*width,binary,offset+i*stride) for i in range(a['count'])]

def prune_motion_tracks(doc,binary):
    # Keep a track in ALL clips if it changes in ANY clip. This retains reset
    # keys for open hands after gripping, while pruning never-animated face/toes.
    active=set()
    for animation in doc.get('animations',[]):
        for channel in animation['channels']:
            node=channel['target']['node'];path=channel['target']['path']
            default=doc['nodes'][node].get(path,{'translation':[0,0,0],'rotation':[0,0,0,1],'scale':[1,1,1]}.get(path))
            if default is None:active.add((node,path));continue
            output=values(doc,binary,animation['samplers'][channel['sampler']]['output'])
            for row in output:
                error=min(max(abs(x-y) for x,y in zip(row,default)),max(abs(x+y) for x,y in zip(row,default))) if path=='rotation' else max(abs(x-y) for x,y in zip(row,default))
                if error>1e-5:active.add((node,path));break
    original=sum(len(a['channels']) for a in doc.get('animations',[]))
    for animation in doc.get('animations',[]):
        channels=[c for c in animation['channels'] if (c['target']['node'],c['target']['path']) in active]
        sampler_ids=sorted({c['sampler'] for c in channels});mapping={old:i for i,old in enumerate(sampler_ids)}
        animation['samplers']=[animation['samplers'][i] for i in sampler_ids]
        for c in channels:c['sampler']=mapping[c['sampler']]
        animation['channels']=channels
    return {'before':original,'after':sum(len(a['channels']) for a in doc.get('animations',[])),'active_node_properties':len(active)}

def emit(doc,binary,mesh_index,primitive_ids,animation_enabled,name):
    out=copy.deepcopy(doc)
    out['asset']={'version':'2.0','generator':'CQB V2 glTF packager; Blender 4.5.4 / MPFB 2.0.18'}
    for node in out['nodes']:
        if 'mesh' in node:
            if node['mesh']==mesh_index:node['mesh']=0;node['name']=name
            else:node.pop('mesh');node.pop('skin',None)
    mesh=copy.deepcopy(doc['meshes'][mesh_index]);mesh['primitives']=[mesh['primitives'][i] for i in primitive_ids];mesh['name']=name
    out['meshes']=[mesh]
    if not animation_enabled:out.pop('animations',None)
    material_ids=sorted({p['material'] for p in mesh['primitives']});material_map={old:i for i,old in enumerate(material_ids)}
    out['materials']=[copy.deepcopy(doc['materials'][i]) for i in material_ids]
    for p in mesh['primitives']:p['material']=material_map[p['material']]
    texture_refs=[]
    def collect(value):
        if isinstance(value,dict):
            for k,v in value.items():
                if k.endswith('Texture') and isinstance(v,dict) and 'index' in v:texture_refs.append(v)
                else:collect(v)
        elif isinstance(value,list):
            for v in value:collect(v)
    collect(out['materials'])
    texture_ids=sorted({v['index'] for v in texture_refs});texture_map={old:i for i,old in enumerate(texture_ids)}
    out['textures']=[copy.deepcopy(doc['textures'][i]) for i in texture_ids]
    for ref in texture_refs:ref['index']=texture_map[ref['index']]
    image_ids=sorted({t['source'] for t in out['textures']});image_map={old:i for i,old in enumerate(image_ids)}
    out['images']=[copy.deepcopy(doc['images'][i]) for i in image_ids]
    for t in out['textures']:t['source']=image_map[t['source']]
    accessor_refs=[]
    for p in mesh['primitives']:
        accessor_refs.extend((p['attributes'],k) for k in p['attributes']);accessor_refs.append((p,'indices'))
    for skin in out['skins']:accessor_refs.append((skin,'inverseBindMatrices'))
    for a in out.get('animations',[]):
        for s in a['samplers']:accessor_refs.extend([(s,'input'),(s,'output')])
    accessor_ids=sorted({obj[k] for obj,k in accessor_refs});accessor_map={old:i for i,old in enumerate(accessor_ids)}
    out['accessors']=[copy.deepcopy(doc['accessors'][i]) for i in accessor_ids]
    for obj,k in accessor_refs:obj[k]=accessor_map[obj[k]]
    view_ids=sorted({a['bufferView'] for a in out['accessors']}|{i['bufferView'] for i in out['images']})
    view_map={old:i for i,old in enumerate(view_ids)};payload=bytearray();out['bufferViews']=[]
    for old in view_ids:
        view=copy.deepcopy(doc['bufferViews'][old]);offset=view.get('byteOffset',0)
        payload.extend(b'\0'*((-len(payload))%4));view['byteOffset']=len(payload);view['buffer']=0
        payload.extend(binary[offset:offset+view['byteLength']]);out['bufferViews'].append(view)
    for a in out['accessors']:a['bufferView']=view_map[a['bufferView']]
    for i in out['images']:i['bufferView']=view_map[i['bufferView']]
    out['buffers']=[{'byteLength':len(payload),'uri':'data:application/octet-stream;base64,'+base64.b64encode(payload).decode()}]
    return json.dumps(out,separators=(',',':'),ensure_ascii=False)

def package(source,dest):
    dest.mkdir(parents=True,exist_ok=True);(dest/'parts').mkdir(parents=True,exist_ok=True)
    doc,binary,raw=unpack(source);track_info=prune_motion_tracks(doc,binary)
    node_mesh={n['mesh']:n['name'] for n in doc['nodes'] if 'mesh' in n};entries=[]
    order=sorted(range(len(doc['meshes'])),key=lambda i:0 if node_mesh[i]=='Skin_HeadNeck' else 1)
    for mesh_index in order:
        source_name=node_mesh[mesh_index];mesh=doc['meshes'][mesh_index]
        groups={}
        for index,p in enumerate(mesh['primitives']):
            mat=doc['materials'][p['material']];pbr=mat.get('pbrMetallicRoughness',{})
            group=mat['name'] if source_name=='Equipment_BoneBound' and ('baseColorTexture' in pbr or mat['name']=='Matte_Polymer') else 'shared'
            groups.setdefault(group,[]).append(index)
        for group,ids in groups.items():
            name=source_name+('' if group=='shared' else '__'+group);label=f'{len(entries):02d}_{name}'
            text=emit(doc,binary,mesh_index,ids,source_name=='Skin_HeadNeck',name)
            encoded=text.encode();filename='parts/'+label+'.gltf'
            if len(encoded)>880000:raise ValueError(f'Text module exceeds delivery cap: {filename} {len(encoded)}')
            (dest/filename).write_bytes(encoded)
            entries.append({'path':filename,'node':name,'source_mesh':source_name,'primary':source_name=='Skin_HeadNeck','bytes':len(encoded),'sha256':hashlib.sha256(encoded).hexdigest()})
    # Only the generic eyebrow primitive is fitted to its donor head surface.
    fit_package(dest,entries)
    source_sha256=hashlib.sha256(raw).hexdigest()
    # Other authoring probes and future replacement art do not opt in automatically.
    if source_sha256==NEUTRAL_SKIN_SOURCE:
        apply_neutral_skin_detail(dest,entries)
        apply_neutral_face_finish(dest,entries)
        apply_neutral_blink(dest,entries)
    manifest={'schema_version':1,'source_glb_sha256':source_sha256,'expected_bones':len(doc['skins'][0]['joints']),'clips':[a['name'] for a in doc.get('animations',[])],'modules':entries,'motion_track_pruning':track_info}
    (dest/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    return manifest

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('source',type=pathlib.Path);p.add_argument('destination',type=pathlib.Path);a=p.parse_args()
    m=package(a.source,a.destination);print('GLTF_PACKAGE_DONE modules=%d max_bytes=%d tracks=%s'%(len(m['modules']),max(e['bytes'] for e in m['modules']),m['motion_track_pruning']))
