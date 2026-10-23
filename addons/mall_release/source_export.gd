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
