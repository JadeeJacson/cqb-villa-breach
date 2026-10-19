"""Run in a separate Blender process after opening villa_service.generated.blend."""
import bpy,json,sys,hashlib
from pathlib import Path
scene=bpy.context.scene
assert scene.get('service_stage')=='authoring_checkpoint_not_runtime_integrated'
assert bpy.data.collections.get('SERVICE_WING_AUTHORING') is not None
ids=[ob.get('source_id','') for ob in bpy.data.objects]
assert 'DiningNorth' not in ids and 'EntrySouth' not in ids
assert bpy.data.objects.get('entry.front_leaf') is None, 'old decorative leaf blocks proposed front entry'
for required in ['BasinFloor','Gooseneck','InsulatedHeater','ClosedElectricalEnclosure','WorkbenchTop','ShelfTray','ParkingPaintEnd']:
 assert required in ids,required
images=[im for im in bpy.data.images if im.source=='FILE' and im.users>0]
assert images and all(im.packed_file is not None or len(im.packed_files)>0 for im in images)
assert not any(ob.library for ob in bpy.data.objects),'external linked objects'
meshes=[ob for ob in bpy.data.objects if ob.type=='MESH' and ob.users_collection and any(c.name=='SERVICE_WING_AUTHORING' for c in ob.users_collection)]
assert meshes
for ob in meshes:
 assert all(all(abs(c)<1e6 for c in v.co) for v in ob.data.vertices),ob.name
report={'scope':'native_source_separate_process_reopen_only','service_editable_mesh_objects':len(meshes),'packed_used_images':len(images),'removed_base_walls_absent':True,'external_linked_objects':False,'gameplay_accepted':False}
argv=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
if argv:Path(argv[0]).write_text(json.dumps(report,indent=2)+'\n')
print('SERVICE_SOURCE_REOPEN_OK',json.dumps(report))
