# [WP M2-04] 2F 起居室 / 南露台 / 二层西走廊装配

- **环境**：🟦 · **依赖**：M2-00、M2-01；露台栏杆形式与 M2-05 对齐（露台栏杆结构属于 M2-05，本包只放露台家具）
- **拥有文件**：`data/levels/villa_m2/dressing/{upper.lounge,upper.terrace,upper.west_hall}.json`、`assets/environment/villa_m2/{upper_lounge,upper_terrace,upper_west_hall}/**`、`tools/art/villa_m2/build_2f_lounge.py`、`docs/qa/m2-04/**`
- **流程**：照 [通用流程](M2-DRESS-COMMON.md)。二层地面 y = 3.4。

## 房间设计

### upper.lounge 二层起居室（observation，连接楼梯廊道与露台）
- L 形沙发（背高 0.85，低掩体，**背朝露台门**，让从露台进入的人面对沙发背）、茶几、电视墙柜（高 2.0，高遮挡，靠墙）、吧台车、单人椅 ×2、落地灯（socket）、地毯。
- CQB：两个入口（廊道、露台）之间要有对视线；沙发不能完全挡住露台门视线。新锚点 `m2.lounge.sofa_cover`（cover）。

### upper.terrace 南露台（observation，室外）
- 户外沙发组（低掩体）、大花盆 ×3、遮阳伞（伞面无碰撞，伞杆细碰撞 0.06）、户外灯串（socket，M2-06 决定是否点亮）。地面 VL_WoodDeck。
- 安全：任何家具离栏杆 ≥ 0.3 m，不给玩家"踩家具翻栏杆"的落脚点（家具高度 ≤ 0.5 m 的放在离栏杆 ≥ 0.8 m 处）。

### upper.west_hall 二层西走廊（巡逻）
- 窄边柜（低）、挂画 ×3、吸顶灯 ×2（socket）、亚麻柜（嵌墙，0.4 深，高遮挡，放在两门之间的墙段）、长地毯。
- CQB：与一层西翼走廊同理，保持长直视线；走廊中段只允许低物。

## 验收
照通用流程；另加：从楼梯顶（`villa.upper`）→ 上层廊道 → 起居室 → 露台 的连续截图，和露台回看起居室的反向截图。
