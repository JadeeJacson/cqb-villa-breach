"""Check visual triangle-overlap pairs in the exported poses; no physics scene."""
from pathlib import Path
import bpy,sys
from mathutils.bvhtree import BVHTree

before,after=map(Path,sys.argv[sys.argv.index("--")+1:])
def report(folder,pose):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(folder/(pose+".glb")))
    def tree(ob):
        return BVHTree.FromPolygons([ob.matrix_world@v.co for v in ob.data.vertices],
                                    [p.vertices[:] for p in ob.data.polygons],all_triangles=True)
    glove=tree(bpy.data.objects["Articulated_Gloves"]);result={}
    for ob in bpy.context.scene.objects:
        # Small visual details attached to the glove intentionally touch fabric.
        if ob.type!="MESH" or ob.name=="Articulated_Gloves" or "Matte_Polymer" in ob.name:continue
        result[ob.name]=set(glove.overlap(tree(ob)))
    return result
checks=0
for pose in ("rest","open"):
    old,new=(report(folder,pose) for folder in (before,after))
    assert len(old)==7 and new.keys()==old.keys()
    for name in old:
        assert new[name]<=old[name],(pose,name,len(old[name]),len(new[name]))
        checks+=1
    print(pose,"preexisting visual triangle overlap pairs",sum(map(len,old.values())),"->",sum(map(len,new.values())))
print(f"[NEUTRAL-DIGIT-SURFACES] {checks}/{checks} checks")
