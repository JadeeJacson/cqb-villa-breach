"""Validate GLB round trips and finalize asset thumbnails. Args: DELIVERY QA_DIR"""
import bpy,json,sys
from pathlib import Path
from mathutils import Vector
args=sys.argv[sys.argv.index('--')+1:]
D=Path(args[0]).resolve()
QA=Path(args[1]).resolve();QA.mkdir(parents=True,exist_ok=True)
records=[]
for stem in ['sq01_frameless','sq02_thinframe','ak_dustcover_toprail']:
 bpy.ops.wm.read_factory_settings(use_empty=True)
 bpy.ops.import_scene.gltf(filepath=str(D/(stem+'.glb')))
 names={o.name for o in bpy.context.scene.objects}
 if stem!='ak_dustcover_toprail':assert {'OPTIC_Mount','OPTIC_Aperture','LensReticleSurface'}<=names
 else:assert 'RAIL_ClampDatum' in names
 records.append({'file':stem+'.glb','real_blender_import':True,'meshes':sum(o.type=='MESH' for o in bpy.context.scene.objects)})
bpy.ops.wm.open_mainfile(filepath=str(D/'CQB_SquareReflex_Library.blend'))
collections=[bpy.data.collections[n] for n in ['SQ01_Frameless','SQ02_ThinFrame','AK_DustCover_TopRail']]
stage=bpy.data.collections.new('Library_Display_Instances');bpy.context.scene.collection.children.link(stage)
for coll,stem,pos in zip(collections,['sq01_frameless','sq02_thinframe','ak_dustcover_toprail'],[(-.043,0,0),(.043,0,0),(0,.09,0)]):
 coll.hide_render=False;coll.hide_viewport=False
 if coll.name in bpy.context.scene.collection.children:bpy.context.scene.collection.children.unlink(coll)
 instance=bpy.data.objects.new(coll.name+'_Display',None);instance.instance_type='COLLECTION';instance.instance_collection=coll;instance.location=pos;stage.objects.link(instance)
 with bpy.context.temp_override(id=coll):bpy.ops.ed.lib_id_load_custom_preview(filepath=str(D/(stem+'_hero.png')))
 assert coll.asset_data is not None and coll.preview.image_size[0]>0
 for o in coll.objects:
  if o.parent is None:assert o.location.length<1e-8 and (o.scale-Vector((1,1,1))).length<1e-8
for screen in bpy.data.screens:
 for area in screen.areas:
  if area.type=='VIEW_3D':
   area.spaces.active.region_3d.view_location=(0,.03,.02);area.spaces.active.region_3d.view_distance=.27
   area.spaces.active.region_3d.view_rotation=(Vector((0,.03,.02))-Vector((.17,-.22,.18))).to_track_quat('-Z','Y')
bpy.ops.wm.save_as_mainfile(filepath=str(D/'CQB_SquareReflex_Library.blend'),compress=True)
(QA/'native-and-glb.json').write_text(json.dumps({'blender':bpy.app.version_string,'glb_imports':records,'asset_collections': [{'name':c.name,'custom_preview_size':list(c.preview.image_size),'tag_count':len(c.asset_data.tags)} for c in collections],'root_transforms_identity':True,'source_contains_no_ak_reference':not any(o.name=='WPN_Body' for o in bpy.data.objects)},indent=2))
print('NATIVE_AND_GLB_OK')
