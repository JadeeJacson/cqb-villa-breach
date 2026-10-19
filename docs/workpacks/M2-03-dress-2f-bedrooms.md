# [WP M2-03] 2F 卧室区装配（次卧 / 公共浴室 / 主卧 / 衣帽间 / 主卧浴室）

- **环境**：🟦 · **依赖**：M2-00、M2-01（浴室需要 VL_TileBath / VL_Marble / VL_Glass）
- **拥有文件**：`data/levels/villa_m2/dressing/{upper.bedroom_b,upper.bath,upper.master,upper.closet,upper.master_bath}.json`、`assets/environment/villa_m2/{upper_bedroom_b,upper_bath,upper_master,upper_closet,upper_master_bath}/**`、`tools/art/villa_m2/build_2f_bedrooms.py`、`docs/qa/m2-03/**`
- **参照**：北卧室 batch1（`data/levels/villa_rooms/batch1.json`、`assets/environment/villa_rooms/batch1/`）已是验收过的卧室样板——尺度、床高、窗帘做法照它，**不要改北卧室文件**。
- **流程**：照 [通用流程](M2-DRESS-COMMON.md)。二层地面 y = 3.4。

## 房间设计

### upper.master 主卧（**任务目标房** `m1.master` objective）
- 家具：双人床 2.0×2.1（床高 0.55，床头靠墙，低掩体）、床头柜 ×2 + 台灯（socket ×2）、五斗柜（1.0 高）、单人沙发、电视柜 + 壁挂电视（无碰撞）、地毯（VL_Carpet）、窗帘（M2-05 窗位确定后对齐）。
- 目标点：`m1.master` 周围 0.6 m 清空；新增 `m2.master.bedside_cover`（cover）、`m2.master.door_corner`（hold，门后死角）。
- CQB：从走廊门口第一眼看到床和目标点；衣帽间/浴室门口两个"第二威胁方向"要有清角空间（各自门内 1 m 净空自动检查）。

### upper.closet 衣帽间（hold 点）
- U 形衣柜（高 2.2，高遮挡，深 0.6）、中岛 1.2×0.6×0.9（低掩体）、全身镜、保险箱（tag `evidence_candidate`）。通道 ≥ 0.9 m。

### upper.master_bath 主卧浴室（hold 点）
- 双台盆台面（VL_Marble，0.9 高）、淋浴间玻璃隔断（VL_Glass，**有碰撞、透视**——玻璃碰撞放 layer 1，但视线射线需透过：在 notes 标出，交由 M5 感知规则处理）、浴缸（低掩体 0.6）、马桶、镜子（无碰撞，**不做实时反射**，用粗糙度 0.05 静态材质）。
- 墙地：VL_TileBath。

### upper.bath 公共浴室
- 单台盆、马桶、淋浴（玻璃门）、毛巾架。小房间：只留 1 个低掩体（浴缸或台盆柜）。

### upper.bedroom_b 次卧
- 单人/1.5 m 床、书桌 + 椅、衣柜 ×1（高遮挡）、书架矮柜、台灯（socket）。风格可偏青少年房，用于识别"非威胁住户"场景。

## 验收
照通用流程；另加：主卧目标点四方向（门口/床侧/衣帽间门/浴室门）各一张截图，证明目标在每个进入方向都可读。
