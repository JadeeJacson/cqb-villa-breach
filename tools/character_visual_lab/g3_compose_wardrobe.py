"""Compare the actual original wardrobe's clothing and skin modules. No game control logic."""
import bpy,sys,json
from pathlib import Path
from mathutils import Vector
root=Path(sys.argv[sys.argv.index("--")+1]).resolve()
profile=sys.argv[-3]; view=sys.argv[-2]; target=Path(sys.argv[-1]).resolve()
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
names=['00_Skin_HeadNeck.gltf','01_Articulated_Gloves.gltf','03_Combat_Trousers.gltf','04_Cuffs.gltf','11_Garment_Edge_Details.gltf']
if (root/"assets/characters").is_dir():
    asset_root=root/"assets/characters"
    paths=[asset_root/("wardrobe" if n.startswith(("03_","11_")) else "v2")/"parts"/n for n in names]
    shirt_dir=asset_root/"hold/parts"
else:
    paths=[root/'g3-source'/n for n in names]
    shirt_dir=root/'g1-source'
candidate_dir=Path(sys.argv[sys.argv.index("--")+2]).resolve() if len(sys.argv[sys.argv.index("--")+1:])==5 else root/'g2-work/shared/fine' 
for side in ("Left","Right"):
    name=f"02_Combat_Shirt_{side}.gltf"
    paths.append(shirt_dir/name if profile=="original" else candidate_dir/name)
audit=[];reference=None
for path in paths:
    before=set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    objects=set(bpy.data.objects)-before
    rigs=[o for o in objects if o.type=="ARMATURE"]
    assert len(rigs)==1
    bones=rigs[0].data.bones
    mats={b.name:(b.parent.name if b.parent else None,[float(x) for row in b.matrix_local for x in row]) for b in bones}
    if reference is None:reference=mats
    assert mats.keys()==reference.keys() and len(mats)==164
    maxdiff=max(abs(x-y) for name,(_,a) in mats.items() for x,y in zip(a,reference[name][1]))
    assert all(mats[n][0]==reference[n][0] for n in mats) and maxdiff<1e-5
    meshes=[o for o in objects if o.type=="MESH" and len(o.data.materials)>0]
    for o in objects:
        if o.type=="MESH" and o not in meshes:o.hide_render=True
    assert len(meshes)==1
    m=meshes[0];m.data.calc_loop_triangles()
    audit.append(dict(path=path.name,mesh=m.name,vertices=len(m.data.vertices),triangles=len(m.data.loop_triangles),bone_max_diff=maxdiff))
center=Vector((0,.045,1.10 if view=="full" else 1.37))
def aim(obj,p):obj.rotation_euler=(Vector(p)-obj.location).to_track_quat("-Z","Y").to_euler()
bpy.ops.object.camera_add(location=(-2.0,3.0 if view=="front" else -3.0,1.69))
cam=bpy.context.object;aim(cam,center);cam.data.type="ORTHO";cam.data.ortho_scale=2.02 if view=="full" else .86;scene.camera=cam
def area(location,energy,size,color):
    bpy.ops.object.light_add(type="AREA",location=location);o=bpy.context.object;o.data.energy=energy;o.data.shape="DISK";o.data.size=size;o.data.color=color;aim(o,center)
sign=1 if view=="front" else -1; area((-1.4,sign*2.1,2.6),320,1.4,(1,.93,.82));area((1.1,sign*1.5,1.7),125,1.3,(.76,.86,1));area((.0,-sign*.8,2.1),125,.8,(1,1,1))
scene.world=bpy.data.worlds.new("Studio");scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.17,.17,.17,1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value=.45
scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=48;scene.cycles.use_denoising=False
scene.render.resolution_x=720;scene.render.resolution_y=960 if view=="full" else 720;scene.render.resolution_percentage=100
scene.view_settings.view_transform="AgX";scene.render.image_settings.file_format="PNG";scene.render.filepath=str(target)
bpy.ops.render.render(write_still=True)
target.with_suffix(".json").write_text(json.dumps(audit,indent=2))
