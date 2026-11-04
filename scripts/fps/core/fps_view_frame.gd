class_name FpsViewFrame
extends RefCounted
## 第一人称画框契约（2026-11-04 视角统一立项）：所有持枪视图共用的取景规则
## 单一来源。各视图/profile 只准从这里读共用数值；逐枪差异只许存在于各枪
## profile 的 `frame` 适配数据里（腰射原点、目镜距、AK 的缩放/前移），且必须
## 落在本契约的包络与容差内。数值检查：tests/verify_view_frame.gd（手动套件，
## 读 tests/capture/capture_view_matrix.gd 产出的矩阵目录）。
##
## 数值依据（改前矩阵实测，1280x720、实验室口径）：
##   基准枪 ak 握把锚点屏幕位 (0.685, 1.047)、ar15 (0.662, 0.913)（uv，原点左上）；
##   ADS 瞄具锚点偏心全队 ≤ 0.0006（构造性居中）；占比为可见帧减藏枪帧的像素包围盒。

## VM 相机视场角：V4 手臂按 75° 标定，导演线（ak/ar/cs01/smg/special/pistol/knife）
## 全部枪只用这一个数。profile 里不许再写别的 view_fov。
const VM_FOV := 75.0
## 霰弹线（m870/m870_realism，独立导演）例外 72°：制作人 2026-10-25 裁决霰弹在
## 视野里要显得大，且生产实效一直是 WeaponManager._select_director 钉的 72
## （grip_profile 与 FpsShotgunProfile 旧写的 64 从未在生产生效，2026-11-04 对齐到 72）。
const SHOTGUN_VM_FOV := 72.0

## 腰射主握把锚点（WPN_Grip_R）的共用落点：基准两枪实测均值。
const GRIP_TARGET := Vector2(0.674, 0.980)
## 全队包络（uv）：改前实测 x 0.613..0.700、y 0.789..1.126（牛犊/长枪的几何
## 散布），四边各放约 0.01..0.015 余量。基准枪另有 ±0.01 的钉死容差（见验证套件）。
const GRIP_BOX := Rect2(0.60, 0.78, 0.12, 0.36)

## ADS 契约：瞄具锚点（OPTIC_Aperture，无瞄具时 WPN_SightRear）落在屏幕中心，
## 容差 0.01 uv（实测全队 ≤0.0006，留 16 倍余量给瞄具变体）。
## 目镜距不设统一数：各家锚点构造不同（AK 量到透镜中心、快照家量到孔径锚、
## m870 量到枪口端瞄具），数字不可通约；且 cs01 0.44 / vk9 0.30 已被各自
## 家族套件钉为逐枪标定。契约只管「居中 + 占比」，目镜距留逐枪数据并在
## 结账里列表备案（实测有效值：ak 0.187、ar 0.34、qbz 0.40、br01 0.50、
## cs01 0.44、vk9 0.30、special 0.50、p17 0.30、m870 0.60/0.63）。
const ADS_DEV_TOL := 0.01

## 肘部极点（视图空间，按左右手）：ak V4 / 手枪 / 匕首 / m870（grip_profile.json）
## 早已共用这一组；ar/cs01/smg 三家 2026-11-04 由 (−0.8,−0.5,0)/(0.48,−0.47,−0.20)
## 收编至此。AK V4 再按其整套缩放做相似变换换算（视图内部处理）。
const POLE_R := Vector3(0.45, -0.85, -0.05)
const POLE_L := Vector3(-0.65, -0.85, -0.20)

## AK 家族视图缩放与前移（2026-10-25 制作人裁决的基准值）：逐枪 frame 数据
## 可覆盖，缺省即此值。VM_SHIFT_Z 由视图按 (1−scale)×(眼距+前移) 现算，不单存。
const AK_GUN_SCALE := 0.90
const AK_VIEW_FORWARD_M := 0.06

## 腰射占比带：枪身像素包围盒宽/高占画面比，按枪类别（改前矩阵实测包络）。
const OCC_BANDS := {
    "rifle": {"w": Vector2(0.18, 0.42), "h": Vector2(0.34, 0.52)},
    "smg": {"w": Vector2(0.42, 0.53), "h": Vector2(0.47, 0.58)},
    "special": {"w": Vector2(0.38, 0.50), "h": Vector2(0.41, 0.57)},
    "pistol": {"w": Vector2(0.07, 0.13), "h": Vector2(0.35, 0.43)},
    "shotgun": {"w": Vector2(0.13, 0.23), "h": Vector2(0.36, 0.49)},
}

const GUN_CLASS := {
    "ak": "rifle", "scar_l": "rifle", "ar15": "rifle", "ar_longrail": "rifle",
    "br01": "rifle", "qbz": "rifle", "cs01": "rifle",
    "vk9": "smg", "m490": "special", "ir40": "special",
    "p17": "pistol", "m870": "shotgun", "m870_realism": "shotgun",
}


static func occ_band(gun_id: String) -> Dictionary:
    return OCC_BANDS.get(String(GUN_CLASS.get(gun_id, "")), {})


static func expected_fov(gun_id: String) -> float:
    return SHOTGUN_VM_FOV if GUN_CLASS.get(gun_id, "") == "shotgun" else VM_FOV
