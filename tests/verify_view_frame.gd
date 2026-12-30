extends Node
## 第一人称画框契约数值检查（手动套件，不注册进 run_regression 的 SPECS）。
## 读 tests/capture/capture_view_matrix.gd 产出的矩阵目录（环境变量
## CQB_MATRIX_DIR），逐枪核对 FpsViewFrame 契约：VM FOV、腰射握把落点
## （全队包络；定标枪 ar15 按前移后基线 ±0.01 钉死）、ADS 瞄具中心偏差
## ≤ ADS_DEV_TOL、腰射像素占比落在按类占比带内（像素法与
## view_unify/analyze_matrix.py 同口径：可见帧减藏枪帧、阈值 24、×4 降采样）。
## 跑法：
##   CQB_MATRIX_DIR=<矩阵目录> godot --headless --path . tests/verify_view_frame.tscn
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")

## 定标枪 ar15 前移后实测握把落点（uv）：契约地标 GRIP_TARGET 即此值，
## 钉死检查按基线 ±0.01（= 定标枪画面不许漂）。
const BENCH_GRIP := {
    "ar15": Vector2(0.699, 1.007),
}
const BENCH_TOL := 0.01

## 握把例外钉死（不查全队包络，改查各自基线；依据见 FpsViewFrame 契约注记）：
## ak/scar_l 为制作人裁决冻结的首版标定；qbz 为牛犊布局的画外投影点，
## 其锚点随原点深度摆幅大，容差放宽到 0.02。
const GRIP_PINNED := {
    "ak": Vector2(0.685, 1.047),
    "scar_l": Vector2(0.685, 1.047),
    "qbz": Vector2(0.827, 1.574),
}
const GRIP_PIN_TOL := {"ak": 0.01, "scar_l": 0.01, "qbz": 0.02}

## 占比例外钉死：ak/scar_l 冻结画框的占比在新步枪带外，按首版实测钉死 ±0.01。
const OCC_PINNED := {
    "ak": Vector2(0.287, 0.500),
    "scar_l": Vector2(0.287, 0.500),
}
const OCC_PIN_TOL := 0.01

var checks := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[VIEW-FRAME][FAIL] ", label)


func _ready() -> void:
    var dir := OS.get_environment("CQB_MATRIX_DIR")
    if dir == "":
        push_error("CQB_MATRIX_DIR 未设置")
        get_tree().quit(2)
        return
    var mf := FileAccess.open(dir.path_join("metrics.json"), FileAccess.READ)
    if mf == null:
        push_error("矩阵目录缺 metrics.json: " + dir)
        get_tree().quit(2)
        return
    var metrics: Dictionary = JSON.parse_string(mf.get_as_text())
    var guns := metrics.keys()
    guns.sort()
    for gun in guns:
        if not Frame.GUN_CLASS.has(gun):
            continue  # metrics 里的 _viewport 等元数据键不是枪
        var m: Dictionary = metrics[gun]
        var fov := float(m.get("fov", -1.0))
        _check(absf(fov - Frame.expected_fov(gun)) <= 0.01,
            "%s FOV %.1f != 契约 %.1f" % [gun, fov, Frame.expected_fov(gun)])
        var g: Array = m.get("grip_uv", [])
        if g.size() == 2:
            var grip := Vector2(float(g[0]), float(g[1]))
            if GRIP_PINNED.has(gun):
                var pin: Vector2 = GRIP_PINNED[gun]
                var ptol: float = GRIP_PIN_TOL[gun]
                _check(absf(grip.x - pin.x) <= ptol and absf(grip.y - pin.y) <= ptol,
                    "%s 例外握把漂移 %s vs 钉死基线 %s" % [gun, grip, pin])
            else:
                _check(Frame.GRIP_BOX.has_point(grip),
                    "%s 握把落点 %s 出全队包络 %s" % [gun, grip, Frame.GRIP_BOX])
            if BENCH_GRIP.has(gun):
                var base: Vector2 = BENCH_GRIP[gun]
                _check(absf(grip.x - base.x) <= BENCH_TOL and absf(grip.y - base.y) <= BENCH_TOL,
                    "%s 定标枪握把漂移 %s vs 基线 %s" % [gun, grip, base])
        else:
            _check(false, "%s 缺 grip_uv" % gun)
        var d: Array = m.get("ads_dev", [])
        if d.size() == 2:
            var dev := Vector2(float(d[0]), float(d[1])).length()
            _check(dev <= Frame.ADS_DEV_TOL,
                "%s ADS 偏心 %.4f 超容差 %.2f" % [gun, dev, Frame.ADS_DEV_TOL])
        else:
            _check(false, "%s 缺 ads_dev" % gun)
        var band := Frame.occ_band(gun)
        if band.is_empty():
            _check(false, "%s 无占比带定义" % gun)
        else:
            var occ := _occupancy(dir, gun)
            if occ.x < 0.0:
                _check(false, "%s 占比计算失败（缺帧图）" % gun)
            elif OCC_PINNED.has(gun):
                var opin: Vector2 = OCC_PINNED[gun]
                _check(absf(occ.x - opin.x) <= OCC_PIN_TOL and absf(occ.y - opin.y) <= OCC_PIN_TOL,
                    "%s 例外占比漂移 %.3fx%.3f vs 钉死基线 %s" % [gun, occ.x, occ.y, opin])
                print("[VIEW-FRAME] %s fov=%.0f occ=%.3fx%.3f relief=%s" % [gun, fov, occ.x, occ.y, str(m.get("relief_eff", "?"))])
            else:
                var wb: Vector2 = band.w
                var hb: Vector2 = band.h
                _check(occ.x >= wb.x and occ.x <= wb.y and occ.y >= hb.x and occ.y <= hb.y,
                    "%s 腰射占比 %.3fx%.3f 出带 w%s h%s" % [gun, occ.x, occ.y, wb, hb])
                print("[VIEW-FRAME] %s fov=%.0f occ=%.3fx%.3f relief=%s" % [gun, fov, occ.x, occ.y, str(m.get("relief_eff", "?"))])
    print("[VIEW-FRAME] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed > 0 else 0)


## 像素占比：腰射帧与藏枪帧逐像素差（任一通道 >24），×4 降采样后取包围盒。
func _occupancy(dir: String, gun: String) -> Vector2:
    var hip := Image.load_from_file(dir.path_join(gun + "_hip.png"))
    var hid := Image.load_from_file(dir.path_join(gun + "_hip_hidden.png"))
    if hip == null or hid == null or hip.get_size() != hid.get_size():
        return Vector2(-1, -1)
    var w := hip.get_width()
    var h := hip.get_height()
    var step := 4
    var minx := w
    var miny := h
    var maxx := -1
    var maxy := -1
    for y in range(0, h, step):
        for x in range(0, w, step):
            var a := hip.get_pixel(x, y)
            var b := hid.get_pixel(x, y)
            if absf(a.r - b.r) * 255.0 > 24.0 or absf(a.g - b.g) * 255.0 > 24.0 or absf(a.b - b.b) * 255.0 > 24.0:
                minx = mini(minx, x)
                maxx = maxi(maxx, x)
                miny = mini(miny, y)
                maxy = maxi(maxy, y)
    if maxx < 0:
        return Vector2(0, 0)
    return Vector2(float(maxx - minx + step) / w, float(maxy - miny + step) / h)
