"""Extract the authored PNG images embedded in committed standard glTF files.
This prepares Blender editing sources; players need neither Python nor Blender.
"""
import base64,hashlib,json,pathlib
ROOT=pathlib.Path(__file__).resolve().parents[1]
REPO=ROOT.parents[2]
assets=REPO/'assets'/'characters'/'v2'
out=ROOT/'runtime'/'textures';out.mkdir(parents=True,exist_ok=True)
manifest=json.loads((assets/'manifest.json').read_text(encoding="utf-8"));images={}
for entry in manifest['modules']:
    doc=json.loads((assets/entry['path']).read_text(encoding="utf-8"))
    buffers=[base64.b64decode(b['uri'].split(',',1)[1],validate=True) for b in doc['buffers']]
    for image in doc.get('images',[]):
        if image.get('mimeType')!='image/png':raise ValueError('Only PNG textures are expected')
        view=doc['bufferViews'][image['bufferView']];offset=view.get('byteOffset',0)
        data=buffers[view.get('buffer',0)][offset:offset+view['byteLength']]
        name=image['name']
        if name in images and images[name]!=data:raise ValueError('Conflicting texture '+name)
        images[name]=data
for name,data in images.items():
    path=out/(name+'.png');path.write_bytes(data)
    print('TEXTURE_EXTRACTED',path.name,hashlib.sha256(data).hexdigest())
if set(images)!={'skin','uniform','pants','carrier'}:raise ValueError('The four authoring textures are required')
