extends SceneTree
## 实验室总表自检：id 唯一、tier 合法、scene 存在（pending 除外）、同 tier 内 group 相邻、
## hub 场景存在。纯数据检查，不实例化任何实验室。
## 运行：godot --headless --path . --script res://tests/verify_lab_registry.gd
## 尚未登记进 tests/run_regression.py（需要本地确认套件列表格式后再加）。

const Registry := preload("res://scripts/lab/lab_registry.gd")

var checks := 0
var failed := 0


func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
    print("  OK   " if value else "[FAIL] ", label)


func _init() -> void:
    var ids := {}
    var seen_groups := {}
    var last_key := ""
    for e in Registry.ENTRIES:
        var id := String(e.get("id", ""))
        var tier := String(e.get("tier", ""))
        var group := String(e.get("group", ""))
        _ok(id != "" and not ids.has(id), "id unique: " + id)
        ids[id] = true
        _ok(tier in Registry.TIER_ORDER, "tier valid: " + id)
        _ok(String(e.get("title", "")) != "", "title present: " + id)
        var scene := String(e.get("scene", ""))
        if bool(e.get("pending", false)):
            _ok(scene == "", "pending entry has no scene yet: " + id)
        else:
            _ok(scene != "" and ResourceLoader.exists(scene), "scene exists: %s -> %s" % [id, scene])
        var key := tier + "/" + group
        if key != last_key:
            _ok(not seen_groups.has(key), "group contiguous within tier: " + key)
            seen_groups[key] = true
            last_key = key
    for tier in Registry.TIER_ORDER:
        _ok(Registry.TIER_TITLES.has(tier) and Registry.TIER_NOTES.has(tier), "tier text: " + String(tier))
    _ok(ResourceLoader.exists("res://scenes/labs/lab_hub.tscn"), "lab hub scene exists")
    print("[LAB-REGISTRY] checks=%d failed=%d" % [checks, failed])
    quit(failed)
