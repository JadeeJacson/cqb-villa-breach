extends RefCounted
## Data-only first-person preparation for the realistic SMG asset. This does not
## become a second pose writer: FpsDirector/FpsPosePipeline remain authoritative.
const Profiles = preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Asset = preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const FAMILY := "smg"

static func profile() -> Dictionary:
    return Profiles.smg()

static func required_view_anchors() -> Array[String]:
    return [
        "WPN_Grip_R", "WPN_Support_L", "WPN_Muzzle", "WPN_EjectionPort",
        "WPN_ChargeHandle", "WPN_OpticSocket", "WPN_Magazine", "WPN_MagazineGrip",
    ]

static func validate_view_asset(root: Node3D) -> Array[String]:
    var failures: Array[String] = []
    for label in required_view_anchors():
        if Asset.find_named(root,label) == null:
            failures.append("missing first-person anchor " + label)
    return failures
