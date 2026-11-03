# CQB vendor 子集（asset-library）

来源：JadeeJacson/asset-library @ 9a3d749（2026-11-03 同步）。
范围：只含电视台关卡（data/levels/tv_station）用到的部分——
props/ 全部脚本、catalog/catalog.json + capability_profiles.json +
lod_material_reuse.json、packs 中 5 个包（tv_station / residential /
retail / realism_expansion_i / realism_expansion_m）、5 种带模型摆件的
glTF（共 2.8MB）。prop_catalog.gd 的 _PACKS 已按此裁剪（上游为 27 包）。

重新同步：从 asset-library 覆盖上述文件，按同样口径裁剪 _PACKS，
并复跑 tests/site_tv_vendor_smoke.gd。
