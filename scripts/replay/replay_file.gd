extends RefCounted
## Explicit-path, bounded object-free storage. Never loads scenes or Resources.
const Format = preload("res://scripts/replay/replay_format.gd")
const MAGIC := "CQBRP001"
var last_error := ""

func save_tape(path: String, tape: Dictionary) -> bool:
    last_error = Format.validate(tape)
    if not last_error.is_empty():
        return false
    var bytes := var_to_bytes(tape) # No objects permitted by the schema.
    if bytes.size() > Format.MAX_FILE_BYTES:
        last_error = "file budget"
        return false
    var compressed := bytes.compress(FileAccess.COMPRESSION_GZIP)
    var digest := HashingContext.new()
    digest.start(HashingContext.HASH_SHA256)
    var size_bytes := PackedByteArray()
    size_bytes.resize(4)
    size_bytes.encode_u32(0, bytes.size())
    digest.update(size_bytes)
    digest.update(compressed)
    # Same-directory staging: a failed write must not destroy the prior replay.
    var temporary := path + ".tmp"
    if FileAccess.file_exists(temporary):
        last_error = "staging file exists; preserve it for recovery"
        return false
    var file := FileAccess.open(temporary, FileAccess.WRITE)
    if file == null:
        last_error = "open failed: " + str(FileAccess.get_open_error())
        return false
    file.store_buffer(MAGIC.to_ascii_buffer())
    file.store_32(bytes.size())
    file.store_32(compressed.size())
    file.store_buffer(digest.finish())
    file.store_buffer(compressed)
    file.flush()
    var error := file.get_error()
    file.close()
    if error != OK:
        last_error = "write failed: " + str(error)
        return false
    error = DirAccess.rename_absolute(temporary, path)
    if error != OK:
        last_error = "rename failed: " + str(error) + "; staging retained"
        return false
    return true

func load_tape(path: String) -> Dictionary:
    last_error = ""
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        last_error = "open failed: " + str(FileAccess.get_open_error())
        return {}
    if file.get_length() < 48 or file.get_length() > Format.MAX_FILE_BYTES + 48:
        last_error = "file length budget"
        return {}
    if file.get_buffer(8).get_string_from_ascii() != MAGIC:
        last_error = "bad magic"
        return {}
    var raw_size := file.get_32()
    var packed_size := file.get_32()
    var expected := file.get_buffer(32)
    if raw_size <= 0 or raw_size > Format.MAX_FILE_BYTES or packed_size != file.get_length() - 48:
        last_error = "invalid lengths"
        return {}
    # Verify compressed bytes AND advertised raw size before the native decoder.
    # No object-enabled Variant decoder or scene/resource loader is ever used.
    var compressed := file.get_buffer(packed_size)
    file.close()
    var digest := HashingContext.new()
    digest.start(HashingContext.HASH_SHA256)
    var size_bytes := PackedByteArray()
    size_bytes.resize(4)
    size_bytes.encode_u32(0, raw_size)
    digest.update(size_bytes)
    digest.update(compressed)
    if digest.finish() != expected:
        last_error = "checksum mismatch"
        return {}
    var bytes := compressed.decompress_dynamic(Format.MAX_FILE_BYTES, FileAccess.COMPRESSION_GZIP)
    if bytes.size() != raw_size:
        last_error = "decompression length mismatch"
        return {}
    var decoded: Variant = bytes_to_var(bytes) # NEVER bytes_to_var_with_objects.
    if typeof(decoded) != TYPE_DICTIONARY:
        last_error = "not a replay dictionary"
        return {}
    last_error = Format.validate(decoded)
    return decoded if last_error.is_empty() else {}

func recover_tape(path: String) -> bool:
    # Explicit operator action only. Never auto-promote staging during load/save.
    # A successful target always wins; a corrupt target is kept for inspection.
    var temporary := path + ".tmp"
    var backup := path + ".corrupt"
    if DirAccess.dir_exists_absolute(path):
        last_error = "target is a directory; staging preserved"
        return false
    if load_tape(temporary).is_empty():
        last_error = "staging invalid; preserved: " + last_error
        return false
    var moved_corrupt := false
    if FileAccess.file_exists(path):
        if not load_tape(path).is_empty():
            last_error = "successful target already exists; staging preserved"
            return false
        if FileAccess.file_exists(backup) or DirAccess.dir_exists_absolute(backup):
            last_error = "corrupt backup already exists; all files preserved"
            return false
        var move_error := DirAccess.rename_absolute(path, backup)
        if move_error != OK:
            last_error = "could not preserve corrupt target: " + str(move_error)
            return false
        moved_corrupt = true
    var error := DirAccess.rename_absolute(temporary, path)
    if error != OK:
        var rollback_error := OK
        if moved_corrupt and not FileAccess.file_exists(path):
            rollback_error = DirAccess.rename_absolute(backup, path)
        last_error = "recovery rename failed: " + str(error) + "; rollback=" + str(rollback_error) + "; staging retained"
        return false
    last_error = ""
    return true
