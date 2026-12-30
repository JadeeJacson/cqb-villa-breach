class_name VoiceDirector
extends RefCounted
## 语音仲裁层：多个说话者同时开口时，别让它们糊成一团。
##
## 为什么要这一层：一次交火里 8 个敌人会同时触发「发现目标」，紧接着又是「开火威胁」，
## 再叠上换弹、搜索、命中 —— 十几秒里能有二十来句台词。全叠在一起谁都听不清，
## 玩家只会得到"那边很吵"而不是"那边有几个人在喊"。
##
## 这一层只回答三件事：**这句要不要说、什么时候说、谁先说**。
## 真正播出去还是 AudioManager 的活（Director 不碰播放，也不碰资源加载）。
##
## 四条硬规矩：
##   1. **一句一句来**（MIN_GAP 最小间隔）：八个敌人同时喊，喊成参差的一串，
##      不是一坨。这是"参差"两个字的落点。
##   2. **关键台词不等**（优先级 3 直接播）：破门前摇是公平窗口，听见才来得及闭眼/反打；
##      投降的那一刻同理。这类台词不受冷却限制，也不进队列。
##   3. **重复的压掉**：同一个说话者 SOURCE_COOLDOWN 内不再开口；
##      同一组台词 GROUP_COOLDOWN 内不重复 ——「换弹！换弹！换弹！」最烦人。
##   4. **队列满了先丢优先级最低的**；新来的那条比队列里所有都低 → 直接丢新的。
##
## 时钟是外部传进来的（AudioManager 传 `Time.get_ticks_msec()/1000`），
## 所以回归可以用合成时间驱动，断言不飘。

## admit() 的三个结果
const ADMIT_NOW := 0      ## 立刻播（关键台词）
const ADMIT_QUEUED := 1   ## 排队，等下一个空档
const ADMIT_DROPPED := 2  ## 被压掉了

## 两句之间至少隔这么久（秒）—— 参差感就来自这里
const MIN_GAP := 0.45
## 同一时刻最多几句在说话
const MAX_CONCURRENT := 3
## 待播队列上限
const QUEUE_MAX := 6
## 同一个说话者的开口间隔（秒）
const SOURCE_COOLDOWN := 3.0
## 同一组台词的重复间隔（秒）
const GROUP_COOLDOWN := 2.0
## 优先级 3 = 关键（立即播，不受冷却）；2 = 重要；1 = 次要（满时先丢）

static var _queue: Array = []
static var _source_at: Dictionary = {}
static var _group_at: Dictionary = {}
## 正在播的台词各自的结束时刻
static var _active_until: Array = []
## 下一句最早可以开始的时刻
static var _next_at := 0.0
static var _dropped := 0
static var _played := 0


## 这条台词要不要说、什么时候说。
## job 需要：group / priority / source（其余字段由 AudioManager 用）。
## 返回 ADMIT_NOW（立刻播）/ ADMIT_QUEUED（进队列）/ ADMIT_DROPPED（丢掉）。
static func admit(job: Dictionary, now: float) -> int:
    var group := String(job.get("group", ""))
    var priority := int(job.get("priority", 1))
    var source := int(job.get("source", 0))
    # 关键台词不受冷却限制：前摇、投降这种错过了就是不公平，不能被冷却吃掉
    if priority < 3:
        if source != 0 and _source_at.has(source) \
                and now - float(_source_at[source]) < SOURCE_COOLDOWN:
            _dropped += 1
            return ADMIT_DROPPED
        if _group_at.has(group) and now - float(_group_at[group]) < GROUP_COOLDOWN:
            _dropped += 1
            return ADMIT_DROPPED
    # 队列满了：先挤掉队列里优先级最低的那条；
    # 新来的比队列里所有都低 → 丢新的（宁可少一句，也别让杂音占满预算）
    if _queue.size() >= QUEUE_MAX:
        var lowest := -1
        for i in _queue.size():
            if lowest < 0 or int(_queue[i].get("priority", 1)) < int(_queue[lowest].get("priority", 1)):
                lowest = i
        if lowest < 0 or priority <= int(_queue[lowest].get("priority", 1)):
            _dropped += 1
            return ADMIT_DROPPED
        _queue.remove_at(lowest)
        _dropped += 1
    # 记账：冷却只在优先级 3 以下生效。
    # 关键台词**不记账**：它不能压住同一个人的下一句（主角喊完话紧接着下命令，
    # 那句协同不该被自己的喝止吞掉），也不能让第二个敌人的前摇被静音 ——
    # 两个敌人各扔各的闪光，各喊各的前摇，公平窗口不能互相抵消。
    if priority < 3:
        if source != 0:
            _source_at[source] = now
        _group_at[group] = now
    if priority >= 3:
        _played += 1
        return ADMIT_NOW
    _queue.append(job)
    return ADMIT_QUEUED


## 轮到这里了没有？有一句该播了就返回它（并把它从队列里取走），没有就返回空字典。
## force = true 时无视最小间隔与并发上限（测试与调试用）。
static func take_ready(now: float, force: bool = false) -> Dictionary:
    if _queue.is_empty():
        return {}
    if not force:
        if now < _next_at:
            return {}
        _prune_active(now)
        if _active_until.size() >= MAX_CONCURRENT:
            return {}
    # 优先级最高的一条；同优先级按入队顺序（先到先说）
    var best := 0
    for i in range(1, _queue.size()):
        if int(_queue[i].get("priority", 1)) > int(_queue[best].get("priority", 1)):
            best = i
    var job: Dictionary = _queue[best]
    _queue.remove_at(best)
    if not force:
        _next_at = now + MIN_GAP
    _played += 1
    return job


## 这一句开始播了 —— 记到"还在说话"的账上，MAX_CONCURRENT 才算得准。
static func note_playing(now: float, duration: float) -> void:
    _active_until.append(now + maxf(duration, 0.2))


static func _prune_active(now: float) -> void:
    var keep: Array = []
    for t in _active_until:
        if float(t) > now:
            keep.append(t)
    _active_until = keep


## 队列里还剩几条 / 一共丢了多少 / 一共播了多少（回归与调试看这个）
static func stats() -> Dictionary:
    return {
        "queued": _queue.size(),
        "dropped": _dropped,
        "played": _played,
        "active": _active_until.size(),
    }


## 清空全部仲裁状态（退出、测试重置用）
static func reset() -> void:
    _queue.clear()
    _source_at.clear()
    _group_at.clear()
    _active_until.clear()
    _next_at = 0.0
    _dropped = 0
    _played = 0
