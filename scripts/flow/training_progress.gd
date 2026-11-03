extends RefCounted
## 训练进度账（RANGE 参考）：每课独立的持久化进度，**不写生涯**——
## 生涯是正式行动的账；训练的「练到哪了」是自己的账，各自分家。
##
## 设计对齐 练手小游戏/RANGE 的 lessonProgress/lessonHistory：
## 独立 storage 键 + 版本号（文件坏了/换键不炸老进度），只增计数不判排名——
## 训练没有排名，只有「这课真的走完过几遍」。

const PATH := "user://training_progress.cfg"
const VERSION := 1

## 全部课程登记（P4-4 S3 补齐：此前只有 defuse/escort/hold 三课在记，
## 其余六课完成不留痕）：id 与各课 LESSON_ID / bump 调用点一字对应。
const COURSE_IDS := [
    "guide_basics_v1", "stance_basics_v1", "throwing_basics_v1",
    "orders_basics_v1", "door_basics_v1", "cuff_basics_v1",
    "escort_basics_v1", "hold_basics_v1", "defuse_basics_v1",
]

static var _cache: Dictionary = {}
static var _loaded := false


static func _file() -> ConfigFile:
    var cfg := ConfigFile.new()
    if not _loaded:
        _loaded = true
        if cfg.load(PATH) == OK:
            var ver := int(cfg.get_value("meta", "version", 0))
            if ver == VERSION:
                _cache = cfg.get_value("lessons", "counts", {})
        cfg.set_value("meta", "version", VERSION)
        cfg.set_value("lessons", "counts", _cache)
    return cfg


## 某课完成一次：返回最新累计次数（文件即时落盘，训练场景随时可被关掉）
static func bump(lesson_id: String) -> int:
    var cfg := _file()
    _cache[lesson_id] = int(_cache.get(lesson_id, 0)) + 1
    cfg.set_value("lessons", "counts", _cache)
    cfg.save(PATH)
    return int(_cache[lesson_id])


## 只读：某课累计完成次数（未练过 = 0）
static func count(lesson_id: String) -> int:
    _file()
    return int(_cache.get(lesson_id, 0))


## 已完成过至少一次的课程数（训练总览用：X / COURSE_IDS.size()）
static func completed_count() -> int:
    _file()
    var n := 0
    for id in COURSE_IDS:
        if int(_cache.get(id, 0)) > 0:
            n += 1
    return n
