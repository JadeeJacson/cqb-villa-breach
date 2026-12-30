"""Project hand-drawn generic decorative seam curves onto actual animated art mesh UVs."""
import argparse,hashlib,json,math,sys
from pathlib import Path
import bpy
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree

p=argparse.ArgumentParser(description=__doc__);p.add_argument("--source",type=Path,required=True);p.add_argument("--out",type=Path,required=True);a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
if hashlib.sha256(a.source.read_bytes()).hexdigest()!="f581f5591438be53bdc3be4babbf9ab28b8bd2e6be0a49423f855d6c39fbc544":raise ValueError("wrong E5 pinned art source")
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(a.source))
scene=bpy.context.scene;rig=next(o for o in scene.objects if o.type=="ARMATURE")
actions={t.name:t.strips[0].action for t in rig.animation_data.nla_tracks}
for t in rig.animation_data.nla_tracks:t.mute=True
rig.animation_data.action=None
for bone in rig.pose.bones:bone.matrix_basis=Matrix.Identity(4)
action=actions["OpenHandsLift"];rig.animation_data.action=action;scene.frame_set(int(action.frame_range[0]+24))
hand=next(o for o in scene.objects if o.type=="MESH" and "base" in o.data.name)
deps=bpy.context.evaluated_depsgraph_get()
evaluated=hand.evaluated_get(deps)
mesh=evaluated.to_mesh();mesh.calc_loop_triangles()
vertices=[evaluated.matrix_world@v.co for v in mesh.vertices]
triangles=[tuple(t.vertices) for t in mesh.loop_triangles]
uv=mesh.uv_layers.active.data
tree=BVHTree.FromPolygons(vertices,triangles,all_triangles=True)
curves=[
    [(279,482),(306,442),(337,404),(371,367),(406,330),(441,294),(479,266),(506,253)],
    [(306,474),(347,457),(383,442),(418,429),(451,414)],
    [(375,367),(406,383),(433,398)],
]
def barycentric(hit,tri):
    x,y,z=tri
    u=y-x;v=z-x;w=hit-x
    d00=u.dot(u);d01=u.dot(v);d11=v.dot(v);d20=w.dot(u);d21=w.dot(v)
    denom=d00*d11-d01*d01
    if abs(denom)<1e-16:return None
    beta=(d11*d20-d01*d21)/denom;gamma=(d00*d21-d01*d20)/denom
    return 1-beta-gamma,beta,gamma
def project(x,y,mirror):
    origin=Vector((.08*mirror,-.06,1.58))
    rot=(Vector((.163*mirror,-.46,1.34))-origin).to_track_quat("-Z","Y")
    scale=math.tan(math.radians(31)/2)
    # On opposite side, mirror the horizontal image curve as well.
    local=Vector(((x/720*2-1)*scale*mirror,(1-y/720*2)*scale,-1))
    direction=rot@local.normalized()
    hit,normal,tri_index,distance=tree.ray_cast(origin,direction,4)
    if hit is None:return None
    tri=mesh.loop_triangles[tri_index];weights=barycentric(hit,[vertices[i] for i in tri.vertices])
    if weights is None:return None
    point=sum((uv[loop].uv*weight for loop,weight in zip(tri.loops,weights)),Vector((0,0)))
    # Blender UV is bottom-up; glTF source image rows use top-down.
    return [float(point.x),float(1-point.y)]
result=[]
misses=0;hits=0
for mirror in (1,-1):
    for curve in curves:
        points=[]
        for left,right in zip(curve,curve[1:]):
            steps=max(1,int(math.dist(left,right)/2))
            for i in range(steps):
                t=i/steps;x=left[0]*(1-t)+right[0]*t;y=left[1]*(1-t)+right[1]*t
                result_point=project(x,y,mirror)
                if result_point is None:misses+=1
                else:hits+=1
                points.append(result_point)
        result.append(points)
evaluated.to_mesh_clear()
a.out.write_text(json.dumps({"projected_seams":result,"hits":hits,"misses":misses,"scope":"decorative visual seam projection; fixed ordinary pose"},indent=2)+"\n")
print("PROJECTED_SEAMS",hits,misses)
