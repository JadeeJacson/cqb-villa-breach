# 写实冲锋枪 V1 · QA

## 基线与范围

- 实际父提交：`8ac83613cb48bcc87c79b380e9d0c7e3a11fa422`
- 分支：`feat/weapon-smg-model-20261022`
- 引擎：Godot `4.7.2.stable.official.ed1daf0bf`
- 建模：Blender `4.5.3 LTS`
- 图形环境：Blender Cycles CPU；Godot 测试为 headless / Dummy audio。没有把软件渲染当目标显卡验收。
- 参考权利：制作人上传的第三方游戏截图仅作视觉方向；不提交截图，不复制品牌、文字、网格或贴图。

## 构建结果

| 模块 | 网格 | 三角形 | glTF 字节 |
|---|---:|---:|---:|
| core | 19 | 3,152 | 759,298 |
| foreend | 15 | 4,392 | 953,434 |
| furniture | 12 | 1,568 | 515,898 |
| magazine | 9 | 1,012 | 378,336 |
| optic / rail / iron sights | 22 | 4,428 | 595,578 |
| **总计** | **77** | **14,552** | **3,202,544** |

所有模块均为自包含文本 glTF；77 个网格具有索引、法线、UV 与 PBR 材质。静态解析未发现越界索引或零面积三角形。

## 测试证据

```sh
python3 tools/art/validate_realistic_smg.py . /data/weapon-qa/smg-static-validation.json
# SMG_STATIC_DONE meshes=77 triangles=14552 failures=0

rm -rf .godot
/data/engines/godot-4.7.2 --headless --audio-driver Dummy --path . --editor --import --quit
# exit 0; import log has no ERROR / SCRIPT ERROR / Parse Error

/data/engines/godot-4.7.2 --headless --audio-driver Dummy --path . \
  --script res://tests/verify_smg_asset.gd
# SMG_ASSET_DONE checks=479 failures=0
```

479 项覆盖：真实 glTF 导入、identity 根、77/14,552 账目、网格非空、单位缩放、法线/UV/PBR/纹理、索引和退化三角形、接口锚点、局部 `+X` 抛壳方向、弹匣移出/复位、移动枪口负例、未知瞄具负例、无瞄具、SMG 射速/FOV/眼距、战术换弹提交点与空仓拉机柄标记。

## 视觉检查

逐张检查了右侧、左侧、顶部三分之四和第一人称准备机位。确认固定枪托、接收机、护木、弹匣、枪管、顶轨和机械瞄准线均可辨；第一人称机位不再被枪托遮挡，环形机械瞄具是开孔网格。QA PNG 与 `.generated.blend` 留在仓库外 `/data/weapon-qa/smg-build`，不提交。

## 未验证 / 明确限制

- 未在完整仓库运行 `verify_realistic_weapons.gd`、`verify_square_reflex.gd`、`verify_fps_director.gd`、基础/V4 换弹视图；本沙箱没有通过 Git 克隆取得完整私有仓库，只对本次新增文件和最小依赖做了隔离冷导入。
- 未完成 V4 手臂 IK、真实腰射/ADS/开火/冲刺/切枪/死亡取消、弹匣换父节点动画、弹壳跟随或正式 Weapon 接线；不能称第一人称已完成。
- SQ01/SQ02 兼容性已登记、共享 identity 安装逻辑已有基线覆盖，但本隔离工程未包含其场景，未做组合渲染。
- Cycles CPU 预览不是 Windows/4060、目标平台性能、真实游戏光照或透明排序验收；性能未测。
- 模型是原创游戏比例，不是现实尺寸、内部机械或操作说明。

## 回退

删除 `realism_v1/smg/`、SMG 专属生成器/验证器/测试/文档/适配器，并从 `realistic_weapon_asset.gd` 与 `fps_weapon_profile.gd` 移除 SMG 登记即可；AK/AR 路径和共享瞄具文件未复制或替换。
