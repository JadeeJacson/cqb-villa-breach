"""Generate a reversible material-only overlay for the existing production clothing manifest.

The original project is never written. This output is for review and not auto-installed.
Only the two allowlisted existing clothing modules may change.
"""
import argparse,hashlib,json,shutil
from pathlib import Path

CANDIDATE_NAMES=("02_Combat_Shirt_Left.gltf","02_Combat_Shirt_Right.gltf")
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def stage(manifest_path, candidate_dir, out):
    manifest_path=manifest_path.resolve();candidate_dir=candidate_dir.resolve();out=out.resolve()
    if out.exists():raise FileExistsError(out)
    original=json.loads(manifest_path.read_text(encoding="utf-8"))
    assert original["expected_bones"]==164
    updated=json.loads(json.dumps(original))
    replacements={}
    textures={}
    for row in updated["modules"]:
        name=Path(row["path"]).name
        if name not in CANDIDATE_NAMES:continue
        assert row["path"]=="parts/"+name
        old=manifest_path.parent/row["path"]
        assert sha(old)==row["sha256"] and old.stat().st_size==row["bytes"]
        src=candidate_dir/name
        old_doc=json.loads(old.read_text());new_doc=json.loads(src.read_text())
        for field in ("nodes","skins","meshes","accessors","scenes","scene","animations","buffers","bufferViews"):
            assert old_doc.get(field)==new_doc.get(field),field
        for field in ("images","textures"):
            assert old_doc[field]==new_doc[field][:len(old_doc[field])]
        assert len(old_doc["materials"])==len(new_doc["materials"])==1
        old_material=old_doc["materials"][0]
        new_material=json.loads(json.dumps(new_doc["materials"][0]))
        new_material.pop("normalTexture")
        new_material["pbrMetallicRoughness"]["baseColorTexture"]=old_material["pbrMetallicRoughness"]["baseColorTexture"]
        assert new_material==old_material
        extra_images=new_doc["images"][len(old_doc["images"]):]
        extra_textures=new_doc["textures"][len(old_doc["textures"]):]
        assert len(extra_images)==len(extra_textures)==2
        color_index=new_doc["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        normal=new_doc["materials"][0]["normalTexture"]
        assert color_index==len(old_doc["textures"]) and normal["index"]==color_index+1
        assert abs(normal["scale"]-.36)<1e-8
        assert [t["source"] for t in extra_textures]==list(range(len(old_doc["images"]),len(old_doc["images"])+2))
        for img in extra_images:
            name_img=img["uri"]
            assert Path(name_img).name==name_img and name_img.endswith(".png") and name_img.startswith("textile_")
            img_path=candidate_dir/name_img
            assert img_path.is_file() and not img_path.is_symlink()
            digest=sha(img_path)
            assert name_img.endswith("-"+digest[:16]+".png")
            assert img_path.read_bytes().startswith(b"\x89PNG\r\n\x1a\n")
            textures[name_img]=digest
        replacements[name]={"old_sha256":row["sha256"],"new_sha256":sha(src),"old_bytes":row["bytes"],"new_bytes":src.stat().st_size}
        row["sha256"]=sha(src);row["bytes"]=src.stat().st_size
    assert set(replacements)==set(CANDIDATE_NAMES) and len(textures)==2
    for a,b in zip(original["modules"],updated["modules"]):
        if Path(a["path"]).name not in CANDIDATE_NAMES:assert a==b
    assert {k:v for k,v in original.items() if k!="modules"}=={k:v for k,v in updated.items() if k!="modules"}
    # No writes until source and complete candidate validation has passed.
    out.mkdir(parents=True);(out/"parts").mkdir()
    for name in replacements:shutil.copyfile(candidate_dir/name,out/"parts"/name)
    for name in textures:shutil.copyfile(candidate_dir/name,out/"parts"/name)
    (out/"manifest.json").write_text(json.dumps(updated,indent=2,ensure_ascii=False)+"\n",encoding="utf-8")
    (out/"manifest.original.json").write_bytes(manifest_path.read_bytes())
    (out/"overlay-report.json").write_text(json.dumps({"original_manifest_sha256":sha(manifest_path),"replacements":replacements,"shared_textures":textures,"untouched_module_count":len(original["modules"])-2,"default_modified":False},indent=2))
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("--manifest",type=Path,required=True);p.add_argument("--candidate",type=Path,required=True);p.add_argument("--out",type=Path,required=True);a=p.parse_args()
    stage(a.manifest,a.candidate,a.out)
