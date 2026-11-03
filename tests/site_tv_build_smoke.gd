extends Node
## 电视台 site 关卡全量构建冒烟：用装配器（site_level.gd）把 res://data/levels/tv_station
## 建成完整场景，断言几何 / 门 / 摆件计数与数据文件一致，并烘焙导航、逐条验 level.json
## 的 routes 在导航上真实可达。
## 历史教训（均已修复，留档防再犯）：① 生成端初版楼梯同梯道续行，s_main 的洞口护栏
## 正横在 s_23 梯脚上，机房/楼顶路线物理不可达——生成端已改交替梯道（procedural-city
## 109cf4c）。② 烘焙在门洞处的临界链接曾因几何汤改动翻转、令 2F 整体脱钩——装配器
## 现以 NavigationLink3D 兑现 portals/stairs 的连通契约（见 site_level.gd 文件头）。
## 跑法：godot --headless --path . res://tests/site_tv_build_smoke.tscn
## 完成标记行：site_tv_build_smoke: DONE checks=<n> fails=<n>；退出码 0 = 全过。
##
## 为什么是场景测试而不是 --script：door.gd / effects.gd 引用 autoload（EventBus /
## AudioManager），裸 --script 的 SceneTree 不注册 autoload 标识符，这两个脚本根本编译
## 不过（实测 Compile Error: Identifier not found）。按 ENGINEERING-STANDARDS
## 「场景测试用 tests/*.tscn，保持 autoload 真实接线；纯规则才可单独 --script」执行。

const MAP_DIR := "res://data/levels/tv_station"
## 计数期望一律以数据文件本身为准（不再写死快照数）：生成端规则修复会正当地
## 增减个别构件（如叠梯出发口省略一条护栏），写死数字只会把正当变化报成失败；
## 本冒烟的职责是验「构建结果 == 数据声明」，数量基线由生成端自检与测试把守。

var _checks := 0
var _fails := 0


func _ready() -> void:
    run()


func _check(cond: bool, label: String) -> void:
    _checks += 1
    if not cond:
        _fails += 1
        print("  FAIL: ", label)


func run() -> void:
    var level_data: Dictionary = JSON.parse_string(
        FileAccess.get_file_as_string(MAP_DIR + "/tv_station.level.json"))
    var geometry_data: Dictionary = JSON.parse_string(
        FileAccess.get_file_as_string(MAP_DIR + "/tv_station.geometry.json"))
    var props_data: Dictionary = JSON.parse_string(
        FileAccess.get_file_as_string(MAP_DIR + "/tv_station.props.json"))

    var level := SiteLevel.new()
    level.name = "TvStation"
    add_child(level)
    var s: Dictionary = level.build(MAP_DIR)
    print("site_tv_build_smoke: summary=", s)
    var locked_expect := 0
    for d in geometry_data.get("doors", []):
        if bool(d.get("locked", false)):
            locked_expect += 1
    _check(bool(s.get("ok", false)), "装配器 build 返回 ok")
    _check(s.get("walls") == geometry_data.walls.size(),
        "墙 %s != geometry 的 %d" % [s.get("walls"), geometry_data.walls.size()])
    _check(s.get("slabs") == geometry_data.slabs.size(),
        "楼板 %s != geometry 的 %d" % [s.get("slabs"), geometry_data.slabs.size()])
    _check(s.get("windows") == geometry_data.windows.size(),
        "窗 %s != geometry 的 %d" % [s.get("windows"), geometry_data.windows.size()])
    _check(s.get("stairs") == geometry_data.stairs.size(),
        "楼梯 %s != geometry 的 %d" % [s.get("stairs"), geometry_data.stairs.size()])
    _check(s.get("doors") == geometry_data.doors.size(),
        "门 %s != geometry 的 %d" % [s.get("doors"), geometry_data.doors.size()])
    _check(s.get("locked_doors") == locked_expect,
        "锁门 %s != geometry 的 %d" % [s.get("locked_doors"), locked_expect])
    _check(get_tree().get_nodes_in_group("doors").size() == geometry_data.doors.size(),
        "doors 组 %d != %d" % [get_tree().get_nodes_in_group("doors").size(), geometry_data.doors.size()])
    _check(s.get("props") == props_data.get("props", []).size(),
        "摆件 %s != props.json 的 %d" % [s.get("props"), props_data.get("props", []).size()])
    _check(s.get("props_failed") == 0, "摆件失败 %s != 0" % s.get("props_failed"))
    _check(s.get("floors") == level_data.floors.size(),
        "楼层 %s != level 的 %d" % [s.get("floors"), level_data.floors.size()])
    _check(s.get("rooms") == level_data.rooms.size(),
        "房间 %s != level 的 %d" % [s.get("rooms"), level_data.rooms.size()])

    if bool(s.get("ok", false)):
        level.bake_nav()
        var ready: bool = await level.wait_nav_ready()
        _check(ready, "导航烘焙未就绪")
        if ready:
            var anchors := {}
            for a in level_data.get("anchors", []):
                anchors[a.id] = Vector3(a.position[0], a.position[1], a.position[2])
            _check(s.get("nav_links") == level_data.get("portals", []).size()
                + geometry_data.get("stairs", []).size(),
                "导航链接 %s != portals+stairs" % s.get("nav_links"))
            for r in level_data.get("routes", []):
                var p := level.nav_path(anchors[r.from], anchors[r.to])
                var ok := SiteLevel.reaches(p, anchors[r.to])
                _check(ok, "路线 %s 不可达（%s → %s，路径点 %d）" % [r.id, r.from, r.to, p.size()])
    else:
        _check(false, "build 失败，跳过导航与路线检查")

    print("site_tv_build_smoke: DONE checks=%d fails=%d" % [_checks, _fails])
    get_tree().quit(1 if _fails > 0 else 0)
