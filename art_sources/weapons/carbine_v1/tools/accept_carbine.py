"""Isolated clean Godot import/test gate; standard-library-only asset audit.
Does not run main-game regression or certify visual/hardware/human acceptance.
"""
import argparse,base64,json,math,pathlib,re,shutil,struct,subprocess,tempfile
ROOT=pathlib.Path(__file__).resolve().parents[4]

def gate(code,text,marker,minimum):
 rows=re.findall(re.escape(marker)+r' checks=(\d+) failures=(\d+)',text)
 return code==0 and len(rows)==1 and int(rows[0][0])>=minimum and int(rows[0][1])==0 and not re.search(r'(?:SCRIPT ERROR|Parse Error|ERROR:|Traceback)',text)

def audit(model,contract):
 d=json.loads(model.read_text(encoding="utf-8"));c=json.loads(contract.read_text(encoding="utf-8"));assert d['asset']['version']=='2.0'
 assert c['interface_version']=='carbine-v1.0' and c['unit']=='metre'
 buffers=[]
 for b in d['buffers']:
  assert b['uri'].startswith('data:application/octet-stream;base64,'),'not standard self-contained glTF'
  raw=base64.b64decode(b['uri'].split(',',1)[1],validate=True);assert len(raw)==b['byteLength'];buffers.append(raw)
 widths={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16};formats={5126:'f',5125:'I',5123:'H',5121:'B'}
 def read(index):
  a=d['accessors'][index];v=d['bufferViews'][a['bufferView']];form='<'+formats[a['componentType']]*widths[a['type']];size=struct.calcsize(form);step=v.get('byteStride',size);start=v.get('byteOffset',0)+a.get('byteOffset',0);blob=buffers[v['buffer']]
  assert step>=size and start+(a['count']-1)*step+size<=v.get('byteOffset',0)+v['byteLength']<=len(blob),'accessor bounds'
  rows=[struct.unpack_from(form,blob,start+i*step) for i in range(a['count'])]
  assert all(math.isfinite(x) for row in rows for x in row),'nonfinite accessor';return rows
 for i in range(len(d['accessors'])):read(i)
 triangles=0
 for mesh in d['meshes']:
  for p in mesh['primitives']:
   assert p.get('mode',4)==4;vs=read(p['attributes']['POSITION']);ns=read(p['attributes']['NORMAL']);ix=[v[0] for v in read(p['indices'])];assert len(ix)%3==0 and max(ix)<len(vs) and len(ns)==len(vs)
   assert all(abs(sum(x*x for x in n)-1)<.001 for n in ns),'normals not unit'
   for k in range(0,len(ix),3):
    a,b,c_=[vs[ix[k+j]] for j in range(3)];u=[b[j]-a[j] for j in range(3)];v=[c_[j]-a[j] for j in range(3)];cross=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]];assert sum(x*x for x in cross)>1e-18,'degenerate triangle'
   triangles+=len(ix)//3
 assert triangles==c['triangles'] and triangles<=18000
 assert len(d['meshes'])==c['mesh_count'] and len(d['materials'])==5
 names=[n['name'] for n in d['nodes']];assert len(names)==len(set(names)),'ambiguous node names'
 parents={child:i for i,n in enumerate(d['nodes']) for child in n.get('children',[])}
 for label,r in c['anchors'].items():
  idx=names.index(label);node=d['nodes'][idx];assert names[parents[idx]]==r['parent'];assert max(abs(x-y) for x,y in zip(node.get('translation',[0,0,0]),r['position']))<1e-6
 assert parents[names.index('WPN_Body')]==parents[names.index('WPN_Magazine')]
 return {'mesh_count':len(d['meshes']),'triangles':triangles,'accessors':len(d['accessors']),'standard_embedded_buffers':len(buffers),'anchors':len(c['anchors'])}

def selftest():
 assert gate(0,'CARBINE_ASSET_DONE checks=286 failures=0','CARBINE_ASSET_DONE',286)
 for code,text in [(1,'CARBINE_ASSET_DONE checks=286 failures=0'),(0,''),(0,'CARBINE_ASSET_DONE checks=285 failures=0'),(0,'CARBINE_ASSET_DONE checks=286 failures=1'),(0,'ERROR: engine\nCARBINE_ASSET_DONE checks=286 failures=0'),(0,'SCRIPT ERROR\nCARBINE_ASSET_DONE checks=286 failures=0'),(0,'CARBINE_ASSET_DONE checks=286 failures=0\nCARBINE_ASSET_DONE checks=286 failures=0')]:assert not gate(code,text,'CARBINE_ASSET_DONE',286)
 print('CARBINE_GATE_SELFTEST_DONE checks=8 failures=0')

def main():
 parser=argparse.ArgumentParser();parser.add_argument('--godot',required=True);parser.add_argument('--evidence',type=pathlib.Path,required=True);parser.add_argument('--project',type=pathlib.Path,default=ROOT);args=parser.parse_args();args.evidence.mkdir(parents=True,exist_ok=True);selftest()
 repo=args.project.resolve();asset=repo/'assets/models/weapons/carbine_v1';summary={'asset_audit':audit(asset/'carbine_v1.gltf',asset/'interface.json')}
 with tempfile.TemporaryDirectory(prefix='carbine-clean-') as directory:
  clean=pathlib.Path(directory)
  for relative in ['assets/models/weapons/carbine_v1','scripts/weapons/labs']:
   shutil.copytree(repo/relative,clean/relative)
  for relative in ['scenes/labs/carbine_model_lab.tscn','tests/verify_carbine_asset.gd','tests/verify_carbine_asset.tscn','tests/verify_carbine_lab.gd','tests/verify_carbine_lab.tscn']:
   (clean/relative).parent.mkdir(parents=True,exist_ok=True);shutil.copy2(repo/relative,clean/relative)
  (clean/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Isolated carbine acceptance"\n[display]\nwindow/size/viewport_width=1280\nwindow/size/viewport_height=720\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
  commands=[('import',[args.godot,'--headless','--path',str(clean),'--import'],None,0),('native',[args.godot,'--headless','--path',str(clean),'res://tests/verify_carbine_asset.tscn','--','--report='+str(args.evidence.resolve()/'native-report.json')],'CARBINE_ASSET_DONE',286),('lab',[args.godot,'--headless','--path',str(clean),'res://tests/verify_carbine_lab.tscn'],'CARBINE_LAB_DONE',25)]
  for label,command,marker,minimum in commands:
   result=subprocess.run(command,text=True, encoding="utf-8",stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=180);(args.evidence/(label+'.log')).write_text(result.stdout)
   accepted=gate(result.returncode,result.stdout,marker,minimum) if marker else result.returncode==0 and not re.search(r'ERROR:|SCRIPT ERROR|Parse Error',result.stdout)
   summary[label]={'exit_code':result.returncode,'accepted':accepted,'warning_lines':[line for line in result.stdout.splitlines() if 'WARNING:' in line]};assert accepted,label+' failed; inspect full log'
 (args.evidence/'acceptance.json').write_text(json.dumps(summary,indent=2)+'\n');print('CARBINE_ACCEPTANCE_DONE clean_import=1 native=286/0 lab=25/0')
if __name__=='__main__':main()
