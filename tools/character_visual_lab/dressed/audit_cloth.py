"""Actual deformed ordinary-pose garment distance, cuff and skin-edge audit."""
import bpy,sys,json,math
from argparse import ArgumentParser
from pathlib import Path
from mathutils.bvhtree import BVHTree
p=ArgumentParser();p.add_argument("--source",type=Path,required=True);p.add_argument("--candidate",type=Path,required=True);p.add_argument("--out",type=Path,required=True)
a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
def get_data(path):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path))
 rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
 cloth=next(o for o in bpy.context.scene.objects if o.type=="MESH" and "casualsuit01" in o.name)
 shoes=next(o for o in bpy.context.scene.objects if o.type=="MESH" and "shoes02" in o.name)
 body=next(o for o in bpy.context.scene.objects if o.type=="MESH" and o.name=="Human_export")
 sock_indices=[v.index for v in shoes.data.vertices if (shoes.matrix_world@v.co).z>.105]
 for t in list(rig.animation_data.nla_tracks):rig.animation_data.nla_tracks.remove(t)
 result={}
 for clip in ("Idle","Walk","Walk_Formal"):
  action=next(ac for ac in bpy.data.actions if ac.name==clip or (ac.name.startswith(clip+"_") and (clip!="Walk" or "Formal" not in ac.name)))
  rig.animation_data.action=action
  start,end=action.frame_range
  for phase in range(8):
   frame=start+(end-start)*phase/8
   bpy.context.scene.frame_set(int(frame),subframe=frame-int(frame));bpy.context.view_layer.update()
   deps=bpy.context.evaluated_depsgraph_get()
   def vertices(obj,tree=False):
    ev=obj.evaluated_get(deps);m=ev.to_mesh();v=[ev.matrix_world@p.co for p in m.vertices]
    bvh=BVHTree.FromPolygons(v,[list(poly.vertices) for poly in m.polygons]) if tree else None
    ev.to_mesh_clear();return v,bvh
   coords,bvh=vertices(cloth,True)
   shoe_v,_=vertices(shoes);body_v,_=vertices(body)
   result[(clip,phase)]=(coords,bvh,[shoe_v[i] for i in sock_indices],body_v)
 return result
def dist(points,tree):
 pairs=sorted((tree.find_nearest(x)[3],i) for i,x in enumerate(points))
 measures=[pair[0] for pair in pairs]
 worst=points[pairs[-1][1]]
 return {"p95_m":measures[math.ceil(.95*len(measures))-1],"max_m":measures[-1],"mean_m":sum(measures)/len(measures),"worst_vertex_world":list(worst)}
def signed(v,tree):
 point,norm,idx,d=tree.find_nearest(v)
 return (v-point).dot(norm),d
source=get_data(a.source);candidate=get_data(a.candidate)
rows=[]
for (clip,phase),(sv,st,ss,sb) in source.items():
 cv,ct,cs,cb=candidate[(clip,phase)]
 if len(ss)!=len(cs) or len(sb)!=len(cb):raise ValueError("Non-garment sample counts changed")
 inside=[]
 for index,v in enumerate(sb):
  sign,dis=signed(v,st)
  if sign<-.001 and dis<.02:inside.append(index)
 new_outside=[]
 for i in inside:
  sign,_=signed(cb[i],ct)
  if sign>.001:new_outside.append(sign)
 row={"clip":clip,"phase":phase/8,"source_to_low":dist(sv,ct),"low_to_source":dist(cv,st),
      "sock_source_outside":sum(signed(v,st)[0]>.001 for v in ss),"sock_low_outside":sum(signed(v,ct)[0]>.001 for v in cs),
      "inside_source_skin_samples":len(inside),"new_skin_outside":len(new_outside),"max_new_skin_m":max(new_outside,default=0)}
 rows.append(row)
report={"samples":rows,"source_to_low_max_p95_m":max(r["source_to_low"]["p95_m"] for r in rows),"source_to_low_max_m":max(r["source_to_low"]["max_m"] for r in rows),"low_to_source_max_p95_m":max(r["low_to_source"]["p95_m"] for r in rows),"low_to_source_max_m":max(r["low_to_source"]["max_m"] for r in rows),"max_sock_source_outside":max(r["sock_source_outside"] for r in rows),"max_sock_low_outside":max(r["sock_low_outside"] for r in rows),"max_new_skin_outside":max(r["new_skin_outside"] for r in rows),"max_new_skin_m":max(r["max_new_skin_m"] for r in rows)}
a.out.write_text(json.dumps(report,indent=2)+"\n")
print(json.dumps({k:v for k,v in report.items() if k!="samples"},indent=2))
