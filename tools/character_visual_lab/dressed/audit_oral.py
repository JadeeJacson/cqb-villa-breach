"""Bidirectional sampled vertex-to-surface deviation for the rigid oral LOD."""
import bpy,sys,json,math
from argparse import ArgumentParser
from pathlib import Path
from mathutils.bvhtree import BVHTree
p=ArgumentParser();p.add_argument("--source",type=Path,required=True);p.add_argument("--candidate",type=Path,required=True);p.add_argument("--out",type=Path,required=True)
a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
def take(path):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path))
 result={}
 for kind in ("teeth_base","tongue01"):
  ob=next(o for o in bpy.context.scene.objects if o.type=="MESH" and kind in o.name)
  coordinates=[ob.matrix_world@v.co for v in ob.data.vertices]
  polys=[list(f.vertices) for f in ob.data.polygons]
  result[kind]=(coordinates,BVHTree.FromPolygons(coordinates,polys))
 return result
source=take(a.source);candidate=take(a.candidate)
def measure(points,tree):
 distances=sorted(tree.find_nearest(p)[3] for p in points)
 return {"count":len(distances),"mean_m":sum(distances)/len(distances),"p95_m":distances[math.ceil(.95*len(distances))-1],"max_m":max(distances)}
report={}
for name in source:
 report[name]={"source_to_low":measure(source[name][0],candidate[name][1]),"low_to_source":measure(candidate[name][0],source[name][1])}
print(json.dumps(report,indent=2));a.out.write_text(json.dumps(report,indent=2)+"\n")
