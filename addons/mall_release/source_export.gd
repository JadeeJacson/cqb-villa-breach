@tool
extends EditorExportPlugin
## Godot remaps glTF to imported PackedScene and normally drops the source text.
## Include original verified bytes under a non-resource suffix; don't interfere with import/remap.
func _get_name() -> String:return "MallSourceIntegrity"
func _export_begin(_features: PackedStringArray,_debug: bool,_path: String,_flags: int) -> void:
    var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/environment/mall_reset/reused/source-manifest.json"))
    for row: Dictionary in manifest.files:
        var path: String = "res://"+row.path
        if not path.ends_with(".gltf"):continue
        if FileAccess.get_sha256(path)!=row.sha256:
            push_error("Cannot export altered mall source: "+path)
            continue
        add_file(path+".source",FileAccess.get_file_as_bytes(path),false)

    # Hashes use original .tres bytes; ResourceLoader still uses the binary remap.
    var hold_root := "res://assets/characters/hold/"
    var definition: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(hold_root+"animations.json"))
    for clip: String in definition.clips:
        var row: Dictionary = definition.clips[clip]
        var path: String = hold_root+row.path
        if FileAccess.get_sha256(path)!=row.sha256:
            push_error("Cannot export altered production hold clip: "+path)
            continue
        add_file(path,FileAccess.get_file_as_bytes(path),false)
    # Preserve the unchanged default-map raw glTF contracts as well as remaps.
    for directory: String in ["res://assets/environment/villa_living/","res://assets/environment/villa_service/","res://assets/environment/villa_rooms/batch1/"]:
        var villa_manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory+"manifest.json"))
        for row: Dictionary in villa_manifest.assets:
            var path: String = directory+row.file
            if FileAccess.get_sha256(path)!=row.sha256:
                push_error("Cannot export altered default-map source: "+path)
                continue
            add_file(path,FileAccess.get_file_as_bytes(path),false)
