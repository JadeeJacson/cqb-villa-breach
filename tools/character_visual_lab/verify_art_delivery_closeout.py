"""Read-only acceptance of frozen independent art deliverables and evidence."""
import argparse,hashlib,io,json,subprocess,zipfile
from fractions import Fraction
from pathlib import Path
import numpy as np

EVIDENCE_BLOBS={
  "d5-evidence.json": "fbfceed3244e3b15cce6879f1804812f3d6f6bdf",
  "e3-evidence.json": "1f9d30255bc90cf61627ba5b290294d8cf5095e5",
  "e4-evidence.json": "10937ab8519c1dcae60e3154240439a89f18d7cc",
  "e5-evidence.json": "684c624d13302ae171572d8bbfde3b75b90a8584",
  "e9-evidence.json": "c0c4de2d00bb750304a5ff15320b06e5e3cb36fa",
  "e10-evidence.json": "b3296d9fefd997079441538f5408dd3508e7a2bf"
}
CODE_BLOBS={
  "scenes/labs/dressed_character.tscn": "43797424eeb62fd2cf848ca312940c4746d17893",
  "scenes/labs/dressed_arms_visual.tscn": "5d19398113ddb30f91a28fcc296da5bd234f6cd0",
  "scripts/lab/dressed_character/gallery.gd": "8f2137ffc5e2300fac8f5f06f0cd0e129cb04f6d",
  "scripts/lab/dressed_arms_visual/gallery.gd": "36a1596228b9e960c8bd8a933c356176cb4e9077",
  "tests/dressed_character_contract.gd": "5f2eb88d97826e7a31b6181f816c05a569ea73d7",
  "tests/dressed_arms_visual_contract.gd": "067640d0c67d2f242fb203654233821371ea4d56",
  "tests/unified_art_profiles_contract.gd": "2362a04d1efeec218ca010a7402bbf79fd24496c",
  "scenes/labs/ordinary_motion_compare.tscn": "7f02d4dc67db7e3202f8a60dca94ca62f53de2ba",
  "scripts/lab/ordinary_motion_compare/gallery.gd": "80729dbb659c8e03e1aab599c3f33b2a6111d886",
  "tests/ordinary_motion_compare_contract.gd": "acae04879dd12fc159859eed15d6a6b9b7685ed2"
}
def sha(b):return hashlib.sha256(b).hexdigest()
def git_blob(b):return hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
def verify_bytes(z,path,digest,size=None):
    b=z.read(path)
    assert sha(b)==digest,path
    if size is not None:assert len(b)==size,path
    return b
def check_video(root,name,meta):
    path=root/name;data=path.read_bytes()
    assert sha(data)==meta["sha256"] and len(data)==meta["encoded_bytes"]
    raw=subprocess.check_output(["ffprobe","-v","error","-count_frames","-show_streams","-of","json",str(path)])
    streams=json.loads(raw)["streams"]
    assert len(streams)==1 and streams[0]["codec_type"]=="video"
    s=streams[0]
    assert (int(s["width"]),int(s["height"]))==(meta["width"],meta["height"])
    assert int(s["nb_read_frames"])==meta["frames"] and Fraction(s["avg_frame_rate"])==meta["fps"]
    assert abs(float(s["duration"])-meta["duration_seconds"])<.001
    return {"sha256":sha(data),"bytes":len(data),"frames":int(s["nb_read_frames"]),
            "seconds":float(s["duration"]),"fps":float(Fraction(s["avg_frame_rate"])),"audio":False}
def verify(root,e3_file,code_root,logs,out):
    names={
      "D5":("CQB-D-stage-verified-art-assets.zip","evidence/d5-evidence.json"),
      "E4":("CQB-E4-neutral-replay-evidence.zip","e4-evidence.json"),
      "E5":("CQB-E5-unified-near-art-add-on.zip","evidence/e5-evidence.json"),
      "E9":("CQB-E9-complete-finish-collection.zip","evidence/e9-evidence.json"),
      "E10":("CQB-E10-finish-gallery-addon.zip","docs/qa/character-visual-plan/e10-evidence.json")}
    packages={};evidence={}
    for stage,(name,path) in names.items():
        file=root/name
        with zipfile.ZipFile(file) as z:
            assert z.testzip() is None,name
            raw=z.read(path)
            key=Path(path).name
            assert git_blob(raw)==EVIDENCE_BLOBS[key],key
            evidence[stage]=json.loads(raw)
            packages[stage]={"name":name,"bytes":file.stat().st_size,"sha256":sha(file.read_bytes()),
                             "entries":sum(not info.is_dir() for info in z.infolist()),"evidence_git_blob":EVIDENCE_BLOBS[key]}
    body_assets={}
    with zipfile.ZipFile(root/names["D5"][0]) as z:
        for name,record in evidence["D5"]["glb_assets"].items():
            verify_bytes(z,"artifacts/character_dressed_lab/"+name,record["sha256"],record["bytes"])
            body_assets[name]={"sha256":record["sha256"],"bytes":record["bytes"]}
    with zipfile.ZipFile(root/names["E5"][0]) as z:
        for name,key,digest_key in [("human-motion-near-art.glb","near_art","output_sha256"),("human-arms-skin-fine.glb","hand_fine_candidate","sha256")]:
            record=evidence["E5"][key];verify_bytes(z,"artifacts/character_dressed_lab/"+name,record[digest_key],record["bytes"])
            body_assets[name]={"sha256":record[digest_key],"bytes":record["bytes"]}
    # Verify all actual files in the new isolated project's artifacts folder.
    for name,record in body_assets.items():
        data=(code_root/"artifacts/character_dressed_lab"/name).read_bytes()
        assert len(data)==record["bytes"] and sha(data)==record["sha256"],name
    assert evidence["E5"]["far_candidate"]["sha256"]==body_assets["human-motion-conservative-far.glb"]["sha256"]
    with zipfile.ZipFile(root/names["E4"][0]) as z:
        ev=evidence["E4"]["cpu_skin_replay"]
        verify_bytes(z,"neutral-pose-final.json",ev["source_capture_sha256"])
        npz=verify_bytes(z,"neutral-replay-final.npz",ev["replay_sha256"])
        with np.load(io.BytesIO(npz),allow_pickle=False) as d:
            positions=np.concatenate([d["positions_0"],d["positions_1"]],axis=1)
            assert positions.shape==(81,8546,3)
            mins=positions[:,:,2].min(axis=1);maxs=positions[:,:,2].max(axis=1)
            below=(positions[:,:,2]<-.01).sum(axis=1)
            for i,frame in enumerate(ev["frames"]):
                assert frame["tick"]==i*3
                assert abs(float(mins[i])-frame["min_y_m"])<1e-6
                assert abs(float(maxs[i])-frame["max_y_m"])<1e-6
                assert int(below[i])==frame["below_floor_1cm_vertices"]
            worst=int(np.argmin(mins))
            assert worst==10 and int(below[worst])==5715 and int(below[-1])==1240
            floor={"samples_verified":len(mins),"worst_tick":worst*3,"minimum_y_m":float(mins[worst]),
                   "worst_records_below_1cm":int(below[worst]),"settled_tick":240,
                   "settled_minimum_y_m":float(mins[-1]),"settled_records_below_1cm":int(below[-1]),
                   "visual_quality_gate":"FAILED","scope":"read-only recomputation from saved independent mannequin replay, no simulation changes"}
    assert packages["E9"]["sha256"]==evidence["E10"]["archive_sha256"]
    assert packages["E9"]["bytes"]==evidence["E10"]["archive_bytes"]
    with zipfile.ZipFile(root/names["E10"][0]) as z:
        for file,digest in evidence["E10"]["candidate_source_sha256"].items():verify_bytes(z,file,digest)
    e3raw=e3_file.read_bytes();assert git_blob(e3raw)==EVIDENCE_BLOBS["e3-evidence.json"]
    e3=json.loads(e3raw)
    videos={}
    for name,meta in [("CQB-E3-ordinary-body-blend-review.mp4",e3["encoded_body"]),
                      ("CQB-E3-ordinary-open-hands-review.mp4",e3["encoded_arms"]),
                      ("CQB-E4-actual-neutral-mannequin-replay.mp4",evidence["E4"]["video"])]:
        videos[name]=check_video(root,name,meta)
    for path,digest in CODE_BLOBS.items():
        assert git_blob((code_root/path).read_bytes())==digest,path
    markers={"dressed_character_contract":"DRESSED_CHARACTER_CONTRACT checks=179 failures=0",
             "dressed_arms_visual_contract":"DRESSED_ARMS_VISUAL_CONTRACT 76/76",
             "unified_art_profiles_contract":"UNIFIED_ART_PROFILES_CONTRACT 23/23",
             "ordinary_motion_compare_contract":"ORDINARY_MOTION_COMPARE_CONTRACT 16/16"}
    godot={}
    for key,marker in markers.items():
        data=(logs/(key+".log")).read_bytes();text=data.decode()
        assert "4.7.2.stable.official.ed1daf0bf" in text and marker in text and not any(word in text for word in ("ERROR","WARNING","FAIL"))
        godot[key]={"marker":marker,"sha256":sha(data)}
    report={"scope":"Fresh isolated delivery acceptance; no full game, native GPU, or changes to the independent neutral replay physics.",
            "code_ref":"88ad0cc1877fee6117175b47ef1bff8ed73400c8",
            "packages":packages,"character_assets":body_assets,"video_streams":videos,
            "neutral_replay_quality":floor,"verified_evidence_git_blobs":EVIDENCE_BLOBS,
            "fresh_character_project_git_blobs":CODE_BLOBS,"fresh_character_godot":{"version":"4.7.2.stable.official.ed1daf0bf","contracts":godot}}
    out.write_text(json.dumps(report,indent=2)+"\n")
    print("Five archives, ten character GLBs, three encoded videos, all 81 saved replay samples, source blobs and four independent fresh character contracts verified")

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for arg in ("root","e3-file","code-root","logs","out"):parser.add_argument("--"+arg,type=Path,required=True)
    args=parser.parse_args();verify(args.root,args.e3_file,args.code_root,args.logs,args.out)
