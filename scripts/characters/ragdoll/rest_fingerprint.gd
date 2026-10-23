extends RefCounted
## Exact, bounded one-layout cache. No Skeleton/Object references are retained.
## Validate every name/parent/local rest synchronously on EVERY request; never
## depend on deferred rest_updated/bone_list_changed delivery or pose revision.
static var _names:=PackedStringArray()
static var _parents:=PackedInt32Array()
static var _rests:Array[Transform3D]=[]
static var _signature:=""
static func signature(rig:Skeleton3D)->String:
    var names:=PackedStringArray()
    var parents:=PackedInt32Array()
    var rests:Array[Transform3D]=[]
    for i in rig.get_bone_count():
        names.append(rig.get_bone_name(i))
        parents.append(rig.get_bone_parent(i))
        rests.append(rig.get_bone_rest(i))
    # Exact equality, not is_equal_approx: even tiny immediate edits invalidate.
    if not _signature.is_empty() and names==_names and parents==_parents and rests==_rests:
        return _signature
    var text:=""
    for i in names.size():
        # Keep the original versioned serialization byte-for-byte unchanged.
        text+="%s|%s|%s;"%[names[i],parents[i],rests[i]]
    _signature=text.sha256_text()
    _names=names;_parents=parents;_rests=rests
    return _signature
