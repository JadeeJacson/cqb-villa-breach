"""Reopen source independently and audit magazine exterior extraction path."""
import bpy,json,pathlib,sys,bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ROOT=pathlib.Path(__file__).resolve().parents[4];SRC=ROOT/'art_sources/weapons/carbine_v1'
bpy.ops.wm.open_mainfile(filepath=str(SRC/'source/carbine_v1.generated.blend'))
contract=json.loads((ROOT/'assets/models/weapons/carbine_v1/interface.json').read_text(encoding="utf-8"));checks=[];failures=[]
def check(good,label):
 checks.append(label)
 if not good:failures.append(label)
check(bpy.app.version[:3]==(4,5,4),'Blender version 4.5.4')
check(bpy.context.scene.unit_settings.scale_length==1,'source metre scale')
body=bpy.data.objects['WPN_Body'];mag=bpy.data.objects['WPN_Magazine']
check(body.parent==mag.parent,'independent source roots')
for name,entry in contract['anchors'].items():
 o=bpy.data.objects.get(name);check(o is not None and o.type=='EMPTY','saved Empty '+name)
 if o:
  p=o.location;v=entry['position'];check((Vector((p.x,p.z,-p.y))-Vector(v)).length<1e-6,'source anchor transform '+name);check(o.parent.name==entry['parent'],'source anchor parent '+name)
meshes=[o for o in bpy.data.objects if o.type=='MESH'];check(len(meshes)==contract['mesh_count'],'source mesh count')
for o in meshes:
 bm=bmesh.new();bm.from_mesh(o.data)
 check(all(e.is_manifold for e in bm.edges),'closed exterior mesh '+o.name)
 check(all(f.calc_area()>1e-12 for f in bm.faces),'nondegenerate source faces '+o.name)
 check(bm.calc_volume(signed=True)>0,'outward signed exterior volume '+o.name)
 check(len(o.data.materials)==1,'source material saved '+o.name)
 check(all(abs(x-1)<1e-6 for x in o.scale),'source scale '+o.name)
 bm.free()
check(not bpy.data.libraries,'no linked model libraries')
base=mag.location.copy();samples=[]
def tree(o):
 return BVHTree.FromPolygons([o.matrix_world@v.co for v in o.data.vertices],[list(p.vertices) for p in o.data.polygons],all_triangles=False,epsilon=0)
for i in range(23):
 mag.location=base+Vector((0,0,-.22*i/22));bpy.context.view_layer.update();hits=[]
 for m in [o for o in meshes if o.parent==mag]:
  mt=tree(m)
  for b in [o for o in meshes if o.parent==body]:
   if mt.overlap(tree(b)):hits.append([m.name,b.name])
 samples.append({'sample':i,'pull_m':.22*i/22,'intersections':hits});check(not hits,'actual surface clearance pull sample '+str(i))
mag.location=base
report={'checks':len(checks),'failures':failures,'mesh_count':len(meshes),'source_version':bpy.app.version_string,'samples':samples,'scope':'surface overlap, not hand/collision/manufacturing acceptance'}
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
p=pathlib.Path(args[0]) if args else SRC/'source/source-test.json';p.write_text(json.dumps(report,indent=2)+'\n')
print('CARBINE_SOURCE_DONE checks=%d failures=%d'%(len(checks),len(failures)))
if failures:print('\n'.join(failures));raise SystemExit(1)
