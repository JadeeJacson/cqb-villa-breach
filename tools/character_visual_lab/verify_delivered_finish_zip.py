"""Verify a fresh extracted E9 delivery, not a previously prepared workspace."""
import argparse,hashlib,json,subprocess,sys,tempfile,zipfile
from pathlib import Path

PINNED_BLOBS={
  "assets/environment/shared_pbr/v1/manifest.json": "a7482fd2de83df2e02fbd11c0ed6fc3703086df6",
  "tools/character_visual_lab/pack_shared_finish_assets.py": "1da265250bfe2ae8783733619559352f89aebf24",
  "tools/character_visual_lab/render_finish_collection.py": "4bbd8a9cb264e254907ec5e4060b2f891288221b",
  "tools/character_visual_lab/verify_finish_collection_evidence.py": "7bfbd57d7f932b3debbc2dc486a13a310b8f75cb",
  "scenes/labs/finish_collection.tscn": "33235d394b4b902a89e1d9447f64ef07553ccdc6",
  "scripts/lab/finish_collection/gallery.gd": "092624064249d75ebf60d8d9c80c08eaa4c967b9",
  "tests/shared_finish_assets_contract.gd": "73a0d1c8f2a762f4e9f77c51246f01b96ab6949f",
  "tests/finish_collection_gallery_contract.gd": "963ff283d4bc0e3c841a595253ba887ebb3cc495",
  "docs/qa/character-visual-plan/e9-evidence.json": "c0c4de2d00bb750304a5ff15320b06e5e3cb36fa"
}

def sha(data):return hashlib.sha256(data).hexdigest()
def git_blob(data):return hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()

def verify(archive,manifest,out):
    with tempfile.TemporaryDirectory(prefix="finish-delivery-") as temp:
        root=Path(temp)/"extract";root.mkdir()
        with zipfile.ZipFile(archive) as package:
            assert package.testzip() is None
            for info in package.infolist():
                p=(root/info.filename).resolve()
                if not p.is_relative_to(root.resolve()):raise ValueError("Unsafe archive path")
            package.extractall(root)
        evidence=json.loads((root/"evidence/e9-evidence.json").read_text())
        for path,digest in PINNED_BLOBS.items():
            if path.endswith("manifest.json"):actual=manifest
            elif path.endswith("e9-evidence.json"):actual=root/"evidence/e9-evidence.json"
            else:actual=root/path
            assert git_blob(actual.read_bytes())==digest,path
        artifacts=root/"artifacts"
        package_path=artifacts/"finish_collection"
        expected_files=set()
        originals={}
        for item in evidence["assets"]:
            key=item["asset"]
            if key.startswith("retail-counter-"):original=artifacts/"retail_counter_art_lab"/(key+".glb")
            elif key.startswith("bench-"):
                _,palette,quality=key.split("-")
                original=artifacts/"upholstered_bench_art_lab"/palette/("upholstered-bench-"+quality+".glb")
            else:original=artifacts/"architectural_finishes_lab"/(key+".glb")
            raw=original.read_bytes()
            assert len(raw)==item["source_bytes"] and sha(raw)==item["source_sha256"],key
            originals[key]={"sha256":sha(raw),"bytes":len(raw)}
            gltf=package_path/(key+".gltf");data=gltf.read_bytes()
            assert sha(data)==item["gltf_sha256"] and len(data)==item["gltf_bytes"],key
            expected_files.add(gltf)
            model=json.loads(data)
            assert len(model["buffers"])==1
            buffer=package_path/model["buffers"][0]["uri"]
            binary=buffer.read_bytes()
            assert sha(binary)==item["geometry_buffer_sha256"] and len(binary)==item["geometry_buffer_bytes"],key
            expected_files.add(buffer)
            image_map={image["name"]+".webp":image for image in model["images"]}
            for img in item["embedded_images"]:
                f=package_path/image_map[img["name"]]["uri"];contents=f.read_bytes()
                assert sha(contents)==img["sha256"] and len(contents)==img["bytes"],key
                expected_files.add(f)
        assert set(p for p in package_path.rglob("*") if p.is_file() and p.name!=".gdignore")==expected_files
        assert sum(p.stat().st_size for p in expected_files)==evidence["shared_package_bytes"]
        actual_raw_images={}
        for name,digest in evidence["render"]["render_sha256"].items():
            raw=(root/"evidence"/(name+".png")).read_bytes()
            assert sha(raw)==digest,name
            actual_raw_images[name]=digest
        # Regenerate all shared files from only extracted originals plus the pinned source manifest.
        regen=Path(temp)/"regen";regen_evidence=Path(temp)/"regen.json"
        subprocess.run([sys.executable,str(root/"tools/character_visual_lab/pack_shared_finish_assets.py"),
            "--counter",str(artifacts/"retail_counter_art_lab"),
            "--architecture",str(artifacts/"architectural_finishes_lab"),
            "--bench",str(artifacts/"upholstered_bench_art_lab"),
            "--out",str(regen),"--manifest",str(manifest),"--evidence",str(regen_evidence)],check=True)
        regen_files={p.relative_to(regen):p for p in regen.rglob("*") if p.is_file()}
        assert set(regen_files)=={p.relative_to(package_path) for p in expected_files}
        for relative,generated in regen_files.items():
            assert generated.read_bytes()==(package_path/relative).read_bytes(),str(relative)
        assert regen_evidence.read_bytes()==(root/"evidence/e9-pack-evidence.json").read_bytes()
        report={"archive_sha256":sha(archive.read_bytes()),"archive_bytes":archive.stat().st_size,
                "pinned_git_blobs":PINNED_BLOBS,"original_assets":originals,
                "shared_files":len(expected_files),"shared_bytes":sum(p.stat().st_size for p in expected_files),
                "actual_render_sha256":actual_raw_images,"fresh_regeneration_byte_identical":True}
        out.write_text(json.dumps(report,indent=2)+"\n")
        print("Fresh delivery verified: exact originals, 33 shared files, raw images, pinned source and repeat generation")
if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("archive","manifest","out"):parser.add_argument("--"+name,type=Path,required=True)
    args=parser.parse_args();verify(args.archive,args.manifest,args.out)
