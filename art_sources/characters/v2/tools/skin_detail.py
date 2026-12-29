"""Attach the checked-in neutral skin detail to its original head at packaging time (stdlib only)."""
from pathlib import Path
import hashlib, json, shutil, struct
from fit_eyebrows import TextGltf

# Do not attach an anatomical mask or surface treatment to unrelated/re-authored UVs.
EXPECTED_GEOMETRY=(
    '662662c9684a17925e8d7032fd13f4f5a10ef1e4808ead5b59bae526007acd58',
    '76a739a52c49dff614d4a035a09afab3b69424c6238848d6ed7dc2e1393fcfaa',
    '68e33bee1155c320a8b1961ae634841ef0b492ecabe67cc3721fc3af6a6df7f6',
)
def signature(g,p):
    answer=[]
    for i in (p['attributes']['POSITION'], p['attributes']['TEXCOORD_0'], p['indices']):
        a,b,fmt,start,stride=g.accessor(i);w=struct.calcsize(fmt)
        answer.append(hashlib.sha256(b''.join(b[start+j*stride:start+j*stride+w] for j in range(a['count']))).hexdigest())
    return tuple(answer)


BASE_GLB_SHA256='4f672f1bd9fec4b538e39ef2488ee2a6b8ab0e59e95a872575b0cdd313a2cee4'
MARK='cqb_neutral_skin_detail'
TARGET='parts/00_Skin_HeadNeck.gltf'
SUBDIR='neutral_detail'
FILES=('neutral_skin_normal.png','neutral_skin_mr.png')
BANK=Path(__file__).resolve().parents[4]/'assets/characters/v2'/SUBDIR

def apply_package(dest,entries,bank=BANK):
    dest=Path(dest);bank=Path(bank)
    row=next((r for r in entries if r['path']==TARGET),None)
    if row is None:return False
    path=dest/TARGET;doc=json.loads(path.read_text())
    mats=[m for m in doc.get('materials',[]) if m.get('name')=='Skin_PBR']
    if len(mats)!=1:return False
    mat=mats[0];pbr=mat.get('pbrMetallicRoughness',{})
    installed=doc.get('extras',{}).get(MARK)==1
    if not installed:
        # Preserve replacement art rather than discarding or layering over it.
        if 'normalTexture' in mat or 'metallicRoughnessTexture' in pbr:return False
        if not isinstance(pbr.get('baseColorTexture',{}).get('index'),int):return False
        if pbr.get('metallicFactor')!=0 or abs(pbr.get('roughnessFactor',1)-.62)>.0001:return False
        model=TextGltf(path)
        if signature(model,model.primitive('Skin_PBR'))!=EXPECTED_GEOMETRY:
            raise ValueError('Neutral head geometry/UV changed: review skin detail art first')
    # PNGs deliberately remain separate; the 880 KB cap still applies to the
    # text glTF, and original binary accessor + animation data stay byte-identical.
    out=dest/SUBDIR;out.mkdir(exist_ok=True)
    for name in FILES:
        a=bank/name;b=out/name
        if a.resolve()==b.resolve():
            if not b.is_file():raise FileNotFoundError(b)
        elif b.exists():
            if b.read_bytes()!=a.read_bytes():raise ValueError('Refusing to overwrite different authored texture: '+name)
        else:shutil.copyfile(a,b)
    if installed:return False
    indices=[]
    sampler=doc['textures'][pbr['baseColorTexture']['index']].get('sampler')
    for name in FILES:
        image=len(doc['images'])
        doc['images'].append({'uri':'../'+SUBDIR+'/'+name,'name':Path(name).stem})
        tex={'source':image}
        if sampler is not None:tex['sampler']=sampler
        indices.append(len(doc['textures']));doc['textures'].append(tex)
    mat['normalTexture']={'index':indices[0],'scale':.30}
    pbr['roughnessFactor']=1.
    pbr['metallicRoughnessTexture']={'index':indices[1]}
    doc.setdefault('extras',{})[MARK]=1
    value=json.dumps(doc,separators=(',',':'),ensure_ascii=False).encode()
    if len(value)>880000:raise ValueError('Neutral head exceeds module delivery budget')
    path.write_bytes(value)
    row['bytes']=len(value);row['sha256']=hashlib.sha256(value).hexdigest()
    return True
