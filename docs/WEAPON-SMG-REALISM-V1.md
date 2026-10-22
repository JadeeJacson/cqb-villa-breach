# 写实冲锋枪候选 V1

这是原创的紧凑型冲锋枪游戏外观候选，不是特定品牌或可制造复刻。视觉方向来自制作人提供的三张第三方游戏截图：固定聚合物枪托、短护木、冲压式上机匣、弧形可拆弹匣与开放顶导轨。截图、商标、红色铭文、第三方网格和贴图均未提交或复制。

## 范围

- 五个可重建模块：`core.gltf`、`foreend.gltf`、`furniture.gltf`、`magazine.gltf`、`optic.gltf`。
- 77 个网格，14,552 个三角形；米制、根缩放 1、Godot `+X` 右 / `+Y` 上 / `-Z` 枪口。
- Blender 4.5.3 LTS 生成器：`tools/art/build_realistic_smg.py`。运行时 glTF 使用内嵌缓冲区与内嵌原创微表面纹理；可编辑 `.generated.blend` 输出到仓库外的交付目录。
- `optic.gltf` 只含机械瞄具、顶导轨和 identity 安装基准，不复制 SQ01/SQ02 瞄具。

## 接口

权威数据是 `assets/models/weapons/realism_v1/smg/interface.json`（`realism-smg-v1`）。通用根与锚点：

- `WPN_Body`、`WPN_Grip_R`、`WPN_Muzzle`
- `WPN_Magazine`、`WPN_Magwell`、`WPN_MagazineSeated`、`WPN_MagazineOut`、`WPN_MagazineGrip`
- `WPN_EjectionPort`（局部 `+X` 抛壳）
- `WPN_OpticSocket`（兼容 `none`、`sq01_frameless`、`sq02_thinframe`）
- `WPN_ChargeHandle`、`WPN_StockContact`、`WPN_Support_L`
- `WPN_SightRear`、`WPN_SightFront`

不使用新 fallback。共享附件以 identity 挂到插槽；枪身导轨不会随附件重复实例化。

## 第一人称准备

`FpsWeaponProfile.smg()` 登记 72° 候选 FOV、120 mm 候选眼距、0.145 s ADS、800 RPM 节奏。战术换弹和空仓换弹均在 `mag_seat` 提交；空仓时间线额外包含 `charge_handle` 标记。`fps_smg_asset_adapter.gd` 只验证锚点和读取数据，不写枪身变换；最终姿态仍由现有 `FpsPosePipeline` 单一写入。

当前是**第一人称适配准备**，不是正式手臂/状态机生产接入。尚未把 SMG 交给 `FpsDirector`，也未完成 V4 手臂接触、动画构图、取消复位、SQ01/SQ02 实机 ADS、枪口/弹壳连续画面或正式 Weapon 数值接线。

## 重建

```sh
LD_LIBRARY_PATH=/path/to/local/gl-libs:/path/to/blender/lib \
blender -b --factory-startup --python tools/art/build_realistic_smg.py -- \
  "$PWD" /tmp/smg-delivery
python3 tools/art/validate_realistic_smg.py "$PWD" /tmp/smg-static-validation.json
```

参考图只保存在任务沙箱的 `weapon-reference` 目录，不进入仓库。
