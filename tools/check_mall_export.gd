extends SceneTree
## Run from an EMPTY --path with --main-pack /absolute/map.pck and this script's absolute path.
## Never validate against the source directory: missing packed bytes can fall back to local files.
func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    if args.is_empty() or not ProjectSettings.load_resource_pack(args[0]):
        push_error("Cannot load mall resource pack")
        quit(1)
        return
    var paths := ["res://data/levels/mall_reset/mall_reset.level.json","res://data/levels/mall_reset/mall_reset.geometry.json","res://assets/environment/mall_reset/reused/source-manifest.json"]
    var failed := 0
    for path in paths:
        if not FileAccess.file_exists(path):push_error("Packed data missing: "+path);failed+=1
    if failed>0:quit(1);return
    var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(paths[-1]))
    for row: Dictionary in manifest.files:
        var path: String = "res://"+row.path
        var bytes_path := path if FileAccess.file_exists(path) else path+".source"
        if not FileAccess.file_exists(bytes_path) or FileAccess.get_sha256(bytes_path)!=row.sha256:
            push_error("Packed source hash mismatch: "+path)
            failed+=1
        if path.ends_with(".gltf") and not ResourceLoader.exists(path,"PackedScene"):
            push_error("Packed imported model missing: "+path)
            failed+=1
    var hold_root := "res://assets/characters/hold/"
    var hold: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(hold_root+"animations.json"))
    for clip: String in hold.clips:
        var row: Dictionary = hold.clips[clip]
        var path: String = hold_root+row.path
        if FileAccess.get_sha256(path)!=row.sha256 or not ResourceLoader.exists(path,"Animation"):
            push_error("Packed hold clip missing or changed: "+clip)
            failed+=1
    var profile := "res://data/characters/ragdoll_v2.json"
    if not FileAccess.file_exists(profile):
        push_error("Packed production death profile missing")
        failed+=1
    print("MALL_PACK sources=",manifest.files.size()," data=3 hold=",hold.clips.size()," death_profile=",FileAccess.file_exists(profile)," failed=",failed)
    quit(0 if failed==0 else 1)
