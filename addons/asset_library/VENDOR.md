# CQB vendor 子集（asset-library）

来源：JadeeJacson/asset-library @ 9a3d749（2026-11-03 同步）。
P2 增补：JadeeJacson/asset-library @ 7c6b7eb3（2026-11-26 同步 N/O/P 三包）。
范围：只含电视台关卡（data/levels/tv_station）用到的部分——
props/ 全部脚本、catalog/catalog.json + capability_profiles.json +
lod_material_reuse.json、packs 中 9 个包（tv_station / residential /
retail / realism_expansion_b / realism_expansion_i / realism_expansion_m /
realism_expansion_n / realism_expansion_o / realism_expansion_p）、带模型摆件的 glTF。
prop_catalog.gd 的 _PACKS 已按此裁剪（上游为 27 包）。
P2 批 C（2026-11-26）：增补 b 包（visitor_chair_sled_real 办公椅等），
替换电视台 chair_office / desk_steel 办公纯色盒。

P2 零号频道精品化（2026-11-26）：新增 N（演播室）/O（导播间）/P（新闻编辑）
三包真模型 + PBR 贴图资产（studio_tv_55 / 电视墙 / 多画面监视墙 / 主播台 /
导播台 / ON AIR 灯 / 影视灯等），补电视台白盒美术。Q（会议）弱相关暂未同步。
capability_profiles.json / lod_material_reuse.json 三件套上游已含 N–Q 条目，
与 CV 逐字节同尺寸，本次无需重同步。

重新同步：从 asset-library 覆盖上述文件，按同样口径裁剪 _PACKS，
并复跑 tests/site_tv_vendor_smoke.gd。模型缺失只警告 + 灰盒、smoke 不报错，
同步后须另查无「无法加载」警告。

2026-12-25 CQB 本地 N2 补丁：`prop_primitive_visual.gd` 提取原 primitive 合并逻辑，
默认材质维持原 256 暖缓存，自定义材质改用独立 256 弱引用索引。
`prop_catalog.gd` 保留 `_merged_mesh` / `clear_visual_cache` 入口并委托该模块。
上游重新同步时保留/重放这三处本地修改，并复跑 `tests/prop_visual_cache_contract.tscn`。
