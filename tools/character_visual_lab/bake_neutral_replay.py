#!/usr/bin/env python3
"""Evaluate the actual captured Godot mannequin skin matrices without modifying physics."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np


def affine(value):
    values=np.asarray(value,dtype=np.float64)
    if values.shape!=(12,) or not np.all(np.isfinite(values)):
        raise ValueError("Invalid captured transform")
    matrix=np.eye(4)
    matrix[:3,:3]=values[:9].reshape(3,3).T
    matrix[:3,3]=values[9:]
    return matrix


def bake(source):
    raw=source.read_bytes()
    data=json.loads(raw)
    if data.get("source_asset_sha256") != "08d3dcb5fba5f1c498cfb42e75b2b68af9c5d78d8c3715a6bea69ef84ba44b57" or data["physics_ticks_per_second"]!=60 or len(data["bone_names"])!=53:
        raise ValueError("Unexpected independent studio source")
    samples=data["samples"]
    if [sample["tick"] for sample in samples]!=list(range(241)):
        raise ValueError("Capture must contain every actual recorded tick 0..240")
    binds=data["geometry"]["binds"]
    bone_indexes=[item["bone"] for item in binds]
    bind_matrices=np.array([affine(item["pose"]) for item in binds])
    surfaces=[]
    for surface in data["geometry"]["surfaces"]:
        vertices=np.asarray(surface["vertices"],dtype=np.float64).reshape(-1,3)
        normals=np.asarray(surface["normals"],dtype=np.float64).reshape(-1,3)
        triangles=np.asarray(surface["indices"],dtype=np.int32).reshape(-1,3)
        joints=np.asarray(surface["joints"],dtype=np.int32).reshape(len(vertices),-1)
        weights=np.asarray(surface["weights"],dtype=np.float64).reshape(joints.shape)
        if np.any(joints<0) or np.any(joints>=len(binds)):
            raise ValueError("Invalid named skin bind")
        if np.max(np.abs(weights.sum(axis=1)-1.0))>0.0001:
            raise ValueError("Unexpected skin weight sum")
        homogeneous=np.column_stack((vertices,np.ones(len(vertices))))
        # Godot's stored mesh uses clockwise triangles; Blender needs opposite winding.
        cross=np.cross(vertices[triangles[:,1]]-vertices[triangles[:,0]],vertices[triangles[:,2]]-vertices[triangles[:,0]])
        valid=np.linalg.norm(cross,axis=1)>1e-12
        if np.any(np.einsum("ij,ij->i",cross[valid],normals[triangles[valid,0]])>0):
            raise ValueError("Unexpected source winding")
        surfaces.append((homogeneous,normals,triangles[:,[0,2,1]],joints,weights,surface["material"]))
    archive={}
    positions=[[] for _ in surfaces]
    normals_output=[[] for _ in surfaces]
    sample_ticks=list(range(0,241,3))
    summary=[]
    for tick in sample_ticks:
        sample=samples[tick]
        world=affine(sample["skeleton_world"])
        bone_poses=np.array([affine(item) for item in sample["bone_poses"]])
        skin_matrices=world[None,:,:]@bone_poses[bone_indexes]@bind_matrices
        all_vertices=[]
        for index,(vertices,normals,triangles,joints,weights,material) in enumerate(surfaces):
            transforms=skin_matrices[joints]
            vertices_out=((transforms@vertices[:,None,:,None])[:,:,:3,0]*weights[:,:,None]).sum(axis=1)
            # Rotation-only rig; weight blend of skin linear basis is the source normal transform.
            normals_transformed=((transforms[:,:,:3,:3]@normals[:,None,:,None])[:,:,:,0]*weights[:,:,None]).sum(axis=1)
            normals_transformed/=np.maximum(np.linalg.norm(normals_transformed,axis=-1,keepdims=True),1e-12)
            if not np.all(np.isfinite(vertices_out)) or not np.all(np.isfinite(normals_transformed)):
                raise ValueError("Nonfinite captured mesh")
            all_vertices.append(vertices_out)
            # Godot coordinates (x,y,z) to Blender (x,-z,y).
            vertices_blender=vertices_out[:,[0,2,1]].copy()
            vertices_blender[:,1]*=-1
            normals_blender=normals_transformed[:,[0,2,1]].copy()
            normals_blender[:,1]*=-1
            positions[index].append(vertices_blender.astype(np.float32))
            normals_output[index].append(normals_blender.astype(np.float32))
        all_vertices=np.concatenate(all_vertices)
        summary.append({"tick":tick,"hips_y_m":sample["hips_world"][1],"min_y_m":float(all_vertices[:,1].min()),"max_y_m":float(all_vertices[:,1].max()),
                        "below_floor_1cm_vertices":int(np.sum(all_vertices[:,1]<-.01))})
    for index,(_,_,triangles,_,_,material) in enumerate(surfaces):
        archive[f"positions_{index}"]=np.asarray(positions[index])
        archive[f"normals_{index}"]=np.asarray(normals_output[index])
        archive[f"triangles_{index}"]=triangles
        archive[f"albedo_{index}"]=np.asarray(material["albedo"],dtype=np.float32)
        archive[f"roughness_{index}"]=np.asarray(material["roughness"],dtype=np.float32)
        archive[f"metallic_{index}"]=np.asarray(material["metallic"],dtype=np.float32)
    report={"source_capture_sha256":hashlib.sha256(raw).hexdigest(),"source_asset_sha256":data["source_asset_sha256"],"capture_ticks":len(samples),"baked_frames":len(sample_ticks),"fps":20,"surface_count":len(surfaces),
            "vertices":sum(len(surface[0]) for surface in surfaces),"triangles":sum(len(surface[2]) for surface in surfaces),
            "matrix_convention":"Godot world x bone global pose x named inverse bind; original imported vertex weights, no editing of sampled motion",
            "frames":summary,"maximum_floor_crossing_m":max(0.0,-min(frame["min_y_m"] for frame in summary))}
    return archive,report

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture",type=Path,required=True)
    parser.add_argument("--out",type=Path,required=True)
    args=parser.parse_args()
    if args.out.exists():raise SystemExit("Refuse overwrite")
    archive,report=bake(args.capture)
    np.savez_compressed(args.out,**archive)
    report["replay_sha256"]=hashlib.sha256(args.out.read_bytes()).hexdigest()
    args.out.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps({key:report[key] for key in report if key!="frames"},indent=2))
