extends RefCounted
## Full-session index over existing v1 ring chunks. Bounded memory, incremental disk.
## The v1 wire contract and 8-second death-buffer remain unchanged.
const File = preload("res://scripts/replay/replay_file.gd")
const Visual = preload("res://scripts/replay/replay_visual_archive.gd")
const MAGIC := "CQBSV001"
const MAX_MANIFEST := 67108864
const MAX_TOTAL := 536870912
const MAX_CHUNKS := 720
var directory := ""
var index: Array = []
var visuals := {}
var metadata := {}
var last_error := ""
var bytes_written := 0
var _last_flush := -1

func begin() -> bool:
    directory = "user://replays/%d-%d" % [int(Time.get_unix_time_from_system()*1000000), Time.get_ticks_usec()]
    index = []; visuals = {}; metadata = {}; bytes_written = 0; _last_flush = -1; last_error = ""
    var error := DirAccess.make_dir_recursive_absolute(directory)
    if error != OK: last_error = "create replay directory: " + str(error)
    return error == OK

func should_flush(time_us: int) -> bool:
    return time_us - maxi(_last_flush, 0) >= 5000000

func append_chunk(tape: Dictionary, force := false) -> bool:
    if not last_error.is_empty() or tape.is_empty(): return false
    var ending: int = tape.get("end_us", -1)
    if ending <= _last_flush: return true
    if not force and ending - maxi(_last_flush, 0) < 5000000: return true
    if index.size() >= MAX_CHUNKS: last_error = "full-session duration/chunk budget"; return false
    var storage := File.new()
    var path := directory.path_join("%04d.cqbr" % index.size())
    if not storage.save_tape(path, tape): last_error = storage.last_error; return false
    var size := FileAccess.open(path, FileAccess.READ).get_length()
    bytes_written += size
    if bytes_written > MAX_TOTAL:
        last_error = "full-session 512 MiB disk budget"; return false
    index.append({"start": tape.start_us, "end": ending, "bytes": size})
    _last_flush = ending
    return true

func finish(graphs: Dictionary, meta: Dictionary) -> bool:
    if not last_error.is_empty() or index.is_empty(): return false
    visuals = graphs; metadata = meta
    var manifest := {"format": "cqb.session", "version": 1, "chunks": index, "visuals": visuals, "meta": metadata}
    last_error = validate(manifest)
    if not last_error.is_empty(): return false
    var raw := var_to_bytes(manifest)
    if raw.size() > MAX_MANIFEST: last_error = "manifest raw budget"; return false
    var packed := raw.compress(FileAccess.COMPRESSION_GZIP)
    if bytes_written + packed.size() + 48 > MAX_TOTAL: last_error = "session disk budget"; return false
    var path := directory.path_join("session.cqbs")
    if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".tmp"):
        last_error = "session destination exists; retained"; return false
    var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
    if file == null: last_error = "manifest open failed"; return false
    var lengths := PackedByteArray(); lengths.resize(8)
    lengths.encode_u32(0, raw.size()); lengths.encode_u32(4, packed.size())
    var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(lengths); hash.update(packed)
    file.store_buffer(MAGIC.to_ascii_buffer()); file.store_buffer(lengths); file.store_buffer(hash.finish()); file.store_buffer(packed)
    file.flush(); var error := file.get_error(); file.close()
    if error != OK: last_error = "manifest write failed"; return false
    error = DirAccess.rename_absolute(path + ".tmp", path)
    if error != OK: last_error = "manifest atomic rename failed; staging retained"; return false
    return true

## 只读清单元数据（回放库列表用，P4-4 S2）：校验文件头与 SHA-256、解出
## manifest 的 meta 即返回，**不校验分片**——打开播放时 load_session 仍做
## 全量校验，列表读坏文件只会得到空字典、回退到时间戳标签。
static func read_meta(path: String) -> Dictionary:
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null or file.get_length() < 49 or file.get_length() > MAX_MANIFEST + 48: return {}
    if file.get_buffer(8).get_string_from_ascii() != MAGIC: return {}
    var lengths := file.get_buffer(8)
    var raw_size := lengths.decode_u32(0); var packed_size := lengths.decode_u32(4)
    if raw_size < 1 or raw_size > MAX_MANIFEST or packed_size != file.get_length() - 48: return {}
    var digest := file.get_buffer(32); var packed := file.get_buffer(packed_size); file.close()
    var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(lengths); hash.update(packed)
    if hash.finish() != digest: return {}
    var raw := packed.decompress(raw_size, FileAccess.COMPRESSION_GZIP)
    if raw.size() != raw_size: return {}
    var data: Variant = bytes_to_var(raw) # object construction is disabled
    if not data is Dictionary or not data.get("meta") is Dictionary: return {}
    return data.meta


const LIBRARY_ROOT := "user://replays"
const MAX_SAVED := 24   # 库上限（份）：超出在新局保存后自动清最旧（P4-4 S2）


## 完整回放的目录名，新→旧（目录名以微秒时间戳打头，字典序即时间序）。
static func library_names() -> Array[String]:
    var names: Array[String] = []
    var dir := DirAccess.open(LIBRARY_ROOT)
    if dir == null: return names
    for name in dir.get_directories():
        if FileAccess.file_exists(LIBRARY_ROOT.path_join(name).path_join("session.cqbs")):
            names.append(name)
    names.sort(); names.reverse()
    return names


## 删一份回放（整个目录：清单 + 全部分片）。名字来自 library_names 的枚举，
## 仍做一道防穿越检查，绝不接受带路径分隔符的名字。
static func delete_library_entry(name: String) -> bool:
    if name.is_empty() or name.contains("/") or name.contains("\\") or name == "..":
        return false
    var root := LIBRARY_ROOT.path_join(name)
    var dir := DirAccess.open(root)
    if dir == null: return false
    for f in dir.get_files():
        DirAccess.remove_absolute(root.path_join(f))
    return DirAccess.remove_absolute(root) == OK


## 只保留最新 keep 份，删更旧的完整回放（写入新局后由 live_replay 调用）。
static func prune_library(keep: int = MAX_SAVED) -> void:
    var names := library_names()
    for i in range(keep, names.size()):
        delete_library_entry(names[i])


func load_session(path: String) -> bool:
    last_error = ""
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null: last_error = "session open failed"; return false
    if file.get_length() < 49 or file.get_length() > MAX_MANIFEST + 48: last_error = "session length budget"; return false
    if file.get_buffer(8).get_string_from_ascii() != MAGIC: last_error = "session magic"; return false
    var lengths := file.get_buffer(8)
    var raw_size := lengths.decode_u32(0); var packed_size := lengths.decode_u32(4)
    if raw_size < 1 or raw_size > MAX_MANIFEST or packed_size != file.get_length()-48: last_error = "session advertised lengths"; return false
    var digest := file.get_buffer(32); var packed := file.get_buffer(packed_size); file.close()
    var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(lengths); hash.update(packed)
    if hash.finish() != digest: last_error = "session checksum"; return false
    var raw := packed.decompress(raw_size, FileAccess.COMPRESSION_GZIP)
    if raw.size() != raw_size: last_error = "session decompression length"; return false
    var data: Variant = bytes_to_var(raw) # object construction is disabled
    if not data is Dictionary: last_error = "session dictionary"; return false
    last_error = validate(data)
    if not last_error.is_empty(): return false
    # Validate ALL chunks before admitting the manifest. Missing/corrupt files
    # cannot present as a successful shorter replay. At most one chunk in memory.
    var storage := File.new()
    var total := file_length(path)
    for i in data.chunks.size():
        var chunk_path := path.get_base_dir().path_join("%04d.cqbr" % i)
        var tape := storage.load_tape(chunk_path)
        if tape.is_empty() or tape.start_us != data.chunks[i].start or tape.end_us != data.chunks[i].end or file_length(chunk_path) != data.chunks[i].bytes:
            last_error = "missing/corrupt session chunk %d: %s" % [i, storage.last_error]; return false
        total += data.chunks[i].bytes
        if total > MAX_TOTAL: last_error = "session total budget"; return false
    directory = path.get_base_dir(); index = data.chunks; visuals = data.visuals; metadata = data.meta
    bytes_written = total; _last_flush = index[-1].end
    return true

func validate(data: Dictionary) -> String:
    if data.size() != 5 or data.get("format") != "cqb.session" or data.get("version") != 1: return "session version/schema"
    if not data.get("chunks") is Array or data.chunks.is_empty() or data.chunks.size() > MAX_CHUNKS: return "session chunk count"
    var ending := -1
    for c in data.chunks:
        if not c is Dictionary or c.size() != 3 or not c.get("start") is int or not c.get("end") is int or not c.get("bytes") is int: return "chunk schema"
        if c.start < 0 or c.end < c.start or c.end <= ending or c.end > 86400000000 or c.bytes < 48 or c.bytes > MAX_MANIFEST+48: return "chunk bounds"
        if ending == -1 and c.start != 0: return "session must start at deployment"
        if ending >= 0 and c.start > ending: return "session timeline gap"
        ending = c.end
    if not data.get("visuals") is Dictionary or data.visuals.is_empty() or data.visuals.size() > 130: return "session visual count"
    var visual := Visual.new()
    for key in data.visuals:
        if not key is String or not (key == "world" or preload("res://scripts/replay/replay_format.gd").identifier(key)) or not data.visuals[key] is Dictionary: return "visual identity"
        var error := visual.validate(data.visuals[key])
        if not error.is_empty(): return key + ": " + error
    if not data.get("meta") is Dictionary or data.meta.size() > 16: return "session metadata"
    for key in data.meta:
        if not key is String or key.length() > 64 or not data.meta[key] is String or data.meta[key].length() > 512: return "metadata strings"
    return ""

func read_chunk(i: int) -> Dictionary:
    var file := File.new()
    var result := file.load_tape(directory.path_join("%04d.cqbr" % i))
    last_error = file.last_error
    return result

func file_length(path: String) -> int:
    var file := FileAccess.open(path, FileAccess.READ)
    return file.get_length() if file != null else -1
