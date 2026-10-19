# [WP M2-02] 1F 西翼 + 室外三区装配

- **环境**：🟦（Blender 可选）· **依赖**：M2-00、M2-01（材质库未合入前可先用已有 VL_* 做 kit 阶段）
- **拥有文件**：`data/levels/villa_m2/dressing/{west.hall,west.study,west.storage,exterior.courtyard,exterior.west,exterior.rear_west}.json`、`assets/environment/villa_m2/{west_hall,west_study,west_storage,ext_courtyard,ext_west,ext_rear_west}/**`、`tools/art/villa_m2/build_1f_west.py`、`docs/qa/m2-02/**`
- **流程**：照 [通用流程](M2-DRESS-COMMON.md)。房间 bounds、门洞坐标从 `villa_full_m1.json` 读。
- **不做**：外墙/窗（M2-05）；灯光数值（M2-06，只放灯具 + `light_socket`）。

## 房间设计

### west.hall 西翼走廊（巡逻路线，连接客厅北门 ↔ 书房/储藏室/内院）
- 家具：窄边桌 0.9×0.35×0.8（低掩体，靠墙非门侧）、长条地毯（无碰撞）、挂画 ×2、吸顶灯 ×2（light_socket `m2.west_hall.ceiling_a/b`）、伞架。
- CQB：走廊是"长直视线 + 侧门"——**不要**在走廊中段放高物；边桌放在离任何门 ≥1.2 m 处。
- 进门第一眼：从客厅北门看到走廊尽头书房门。

### west.study 书房（侧翼突入点，有西院外门）
- 家具：书桌 1.6×0.8×0.76 + 办公椅（桌=低掩体，朝向外门形成对峙角）、书架 ×2（高遮挡，靠北墙）、单人沙发 + 落地灯（socket）、地毯、保险柜 0.5×0.5×0.9（可作后续任务物证点，tag `evidence_candidate`）、窗边绿植（M2-05 有窗后再对齐）。
- 新锚点：`m2.study.desk_cover`（cover，桌后）、`m2.study.safe`（objective 候选）。
- CQB：外门进入后第一眼必须看到书桌后方是否有人——书桌不要背靠外门墙。

### west.storage 储藏室（小、暗、死角）
- 家具：金属货架 ×3（1.0×0.45×1.9，高遮挡，形成 1 条 0.9 m 通道）、纸箱堆（部分无碰撞）、梯子、热水器/配电箱（墙挂，无碰撞）。
- CQB：故意做 1 个货架后的死角；锚点 `m2.storage.shelf_corner`（hold）。

### exterior.courtyard 内院廊下（掩体区）
- 家具：大型花盆 ×3（0.8 高，低掩体）、户外长椅、廊柱（若 M2-05 未提供，先 kit）、户外桌椅一组。
- 地面：VL_Paving + 局部 VL_WoodDeck。保持 `m1.courtyard`（cover）锚点四周可站。

### exterior.west 西院（入口区）
- 家具：绿篱（1.2 高，**不阻断**进入书房外门的路线）、碎石小径（VL_Gravel 地面贴片，无碰撞）、垃圾桶 ×2、空调外机（低掩体）、园艺工具棚（kit 尺寸 2×1.5×2.2，可选）。
- `m1.west_yard`（entry）锚点：队伍集结点，周围 2 m 只放低矮物。

### exterior.rear_west 后院西段（巡逻）
- 家具：户外烧烤台、躺椅 ×2、壁灯 ×2（socket）、晾衣架、矮墙花坛。

## 验收
照通用流程 4 项；另加：从 `exterior.west` 经书房外门进入 → 西翼走廊 → 客厅 的路线截图序列（每门口一张）。
