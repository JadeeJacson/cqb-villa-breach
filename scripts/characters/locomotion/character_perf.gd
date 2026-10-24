extends RefCounted
## CPU phase timings only. Opt in: -- --character-perf. No FPS/GPU claims.
static var enabled:bool="--character-perf" in OS.get_cmdline_user_args()
static var _rows:Dictionary={}
static var _next_report_us:int=0
static func start() -> int:
    return Time.get_ticks_usec() if enabled else 0
static func phase(label:String,began:int) -> int:
    if not enabled:return 0
    var now:=Time.get_ticks_usec()
    note(label,maxi(0,now-began))
    return now
static func note(label:String,microseconds:int) -> void:
    if not enabled:return
    if not _rows.has(label):_rows[label]={"samples":0,"total_us":0,"max_us":0}
    var row:Dictionary=_rows[label]
    row.samples+=1;row.total_us+=microseconds;row.max_us=maxi(row.max_us,microseconds)
static func count(label:String,amount:int=1) -> void:
    if enabled:note(label,amount)
static func snapshot() -> Dictionary:return _rows.duplicate(true)
static func reset() -> void:
    _rows.clear();_next_report_us=Time.get_ticks_usec()+5000000
static func report_if_due() -> void:
    if not enabled:return
    var now:=Time.get_ticks_usec()
    if _next_report_us==0:_next_report_us=now+5000000
    if now<_next_report_us:return
    print("[CHAR_PERF] CPU microseconds per phase; counters use total_us as amount: ",JSON.stringify(_rows))
    reset()
