@tool
extends EditorPlugin
const Export = preload("res://addons/mall_release/source_export.gd")
var exporter: EditorExportPlugin
func _enter_tree() -> void:
    exporter = Export.new()
    add_export_plugin(exporter)
func _exit_tree() -> void:
    if exporter!=null:remove_export_plugin(exporter)
