"""Independent Blender reopen audit. Reports failures, never silently repairs source."""
import bpy,bmesh,json,pathlib,sys,math
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ROOT=pathlib.Path(__file__).resolve().parents[4];family=sys.argv[sys.argv.index('--')+1];report_path=sys.argv[-1]
bpy.ops.wm.open_mainfile(filepath=str(ROOT/f'art_sources/weapons/realism_v1/source/{family}.generated.blend'))
contract=json.loads((ROOT/f'assets/models/weapons/realism_v1/{family}/interface.json').read_text(encoding="utf-8"));checks=[];fail=[]
def check(ok,label):
 checks.append(label)
 if not ok:fail.append(label)
check(bpy.app.version[:3]==(4,5,4),'exact Blender version');check(bpy.context.scene.unit_settings.scale_length==1,'metre scale')
body=bpy.data.objects['WPN_Body'];mag=bpy.data.objects['WPN_Magazine'];check(body.parent==mag.parent,'independent part roots')
for n,row in contract['anchors'].items():
 o=bpy.data.objects.get(n);check(o is not None and o.type=='EMPTY',n+' saved Empty')
 if o:
  v=o.location;check((Vector((v.x,v.z,-v.y))-Vector(row['position'])).length<1e-6,n+' runtime position');check(o.parent.name==row['parent'],n+' parent')
meshes=[o for o in bpy.data.objects if o.type=='MESH'];check(len(meshes)==contract['mesh_count'],'mesh count')
for o in meshes:
 bm=bmesh.new();bm.from_mesh(o.data)
 check(all(e.is_manifold for e in bm.edges),'closed '+o.name)
 check(all(f.calc_area()>1e-12 for f in bm.faces),'nondegenerate '+o.name)
 check(bm.calc_volume(signed=True)>0,'outward '+o.name)
 check(all(abs(v-1)<1e-6 for v in o.scale),'unit scale '+o.name)
 check(len(o.data.uv_layers)>0,'UV exists '+o.name)
 check(all(math.isfinite(x) for uv in o.data.uv_layers for p in uv.data for x in p.uv),'finite UV '+o.name)
 bm.free()
check(not bpy.data.libraries,'no external model libraries');check(all(im.packed_file for im in bpy.data.images if im.name!='Render Result'),'texture pixels packed')
# Surface checks for actual magazine separation. Not character hand/reload acceptance.
def desc(o,parent):
 while o:
  if o==parent:return True
  o=o.parent
 return False
def tree(o):return BVHTree.FromPolygons([o.matrix_world@v.co for v in o.data.vertices],[list(f.vertices) for f in o.data.polygons],epsilon=0)
body_mesh=[o for o in meshes if desc(o,body)];mag_mesh=[o for o in meshes if desc(o,mag)];base=mag.location.copy();samples=[]
for i in range(25):
 mag.location=base+Vector((0,0,-.24*i/24));bpy.context.view_layer.update();hits=[]
 for a in mag_mesh:
  at=tree(a)
  for b in body_mesh:
   if at.overlap(tree(b)):hits.append([a.name,b.name])
 check(not hits,'display separation surface sample '+str(i));samples.append({'sample':i,'intersections':hits})
mag.location=base
r={'family':family,'checks':len(checks),'failures':fail,'samples':samples,'scope':'source exterior validity and display separation only, not real operation or human fit'}
pathlib.Path(report_path).write_text(json.dumps(r,indent=2)+'\n');print('REALISM_SOURCE_DONE family=%s checks=%d failures=%d'%(family,len(checks),len(fail)))
if fail:print('\n'.join(fail));raise SystemExit(1)
