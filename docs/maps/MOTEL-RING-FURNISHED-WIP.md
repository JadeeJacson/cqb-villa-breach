# 旅馆整图家具初版 · WIP

本阶段按制作人要求改为“先覆盖整图，再局部优化”，不再先做入口切片。前一结构蓝图文档中的“尚未导入模型、尚无引擎运行”仅描述上一检查点，不代表本阶段。

## 已实现

- 两层围合旅馆、内外双环、16间客房、独立湿式卫浴、前台/早餐厅/办公室/洗衣/布草/员工区、中庭及前场。
- 240件场景摆件；16张床（14组真实模型双人床，2张素材库程序化单人床）、16马桶、16洗手盆、16壁挂淋浴、16镜子。两间东侧任务客房用单人床，保留锚点净空。
- 直接复用 asset-library 的6个自带PBR glTF（床架、床垫、被子、两种枕头、双人沙发），以及书桌/卫生洁具等组合几何目录。未把所有家具冒称写实模型。
- 复用 procedural-city 的确定性全图 layout/navcheck，以及适配后的 SiteBuilder/SiteProps/SiteDoor。固定 attempt=0；不靠整图换随机种子隐藏失败。
- 独立场景 `scenes/dev/motel_ring_preview.tscn`，可以打开后F6运行：F1胶囊探索，F2一层剖切，F3二层剖切，F4中庭；WASD/鼠标，Shift加速，E开门，R复位，Esc释放鼠标。
- 分区地面颜色、基础环境/日光/室内灯、房间标识；墙板/玻璃/楼梯/家具实际碰撞。门轴从墙中心移至房间面，按≤1°采样检查下一门扇位置；不是连续扫掠体证明。

## 当前验证范围

官方 Godot `4.7.2.stable.official.ed1daf0bf`，下载包经官方SHA512校验。隔离工程导入/原生契约/场景实例化、原生导航同步、精确锚点胶囊、两梯双向探索胶囊、38扇门转动检查已执行；共13项原生断言、0失败；结构12项、0失败。详情看 `docs/qa/motel-ring/native-preview.json`。Linux llvmpipe 实际场景截图，不是效果图，不代表Windows/RTX4060画质与性能。

这不是全仓库 compile/verify/ops/ui 套件，也不是生产 Player/Buddy/AI/任务/交战验收。默认入口、旧旅馆、存档格式均未修改；本场景使用独立探索胶囊，不替代真实角色。

## 明确未完成

1. 16间紧凑湿式卫生间仍有二维可走面积告警（0.64–0.89㎡，已计角色膨胀后面积）；非施工/消防合规图。淋浴利用湿区地面，没有假塞浴缸或声称干湿分离。
2. 长直廊射线、中庭上下层暴露、掩体穿透材质、AI开门/掩体行为、刷怪/目标/撤离尚待生产游戏接线与交战测试。中庭花池仅有实体碰撞，不能当弹道防护认证。
3. 小家具目前冻结为静态预览；不提供素材库的推拉、破坏、拾取、抽屉、锁钥匙玩法。
4. 六个真实模型尚未接素材库专用LOD分级模型（Godot默认网格LOD不等于性能验收）；灯光未烘焙、无性能预算验收；分区颜色是初版而非最终美术。
5. 保持 Draft，不自动合并、不替换旧图。

## 数据/复用边界

`motel.site.json` → 结构；`motel.layout-rules.json` → 家具用途规则；`motel.authored-props.json` → 中庭/前场手工覆写与淋浴原型；`motel.props.json` → 固定结果。只改目标区域覆写，后续不要无故重生成整栋。

素材固定源、Git blob及适配说明见 `assets/motel_ring/UPSTREAM.json`。`scripts/motel_ring/prop_factory.gd` 是受限静态适配器，复用原组件的合并网格与碰撞过程，不是完整素材库行为组件。

回退：关闭此Draft或普通revert本支线的专属新增文件。禁止force-push；不动其他开放分支。

## 可复现命令

生成器固定提交：procedural-city `e0e5b588f82730b696636ecded61b9e8675bf446`；素材固定提交：asset-library `e61c82914f739c2e0833f6f9e248d89e26468c10`。工具同时检查源文件Git blob；不会自动用远端最新版本重摆。

```bash
python tools/build_motel_ring.py --city-root ../procedural-city
python tools/build_motel_furniture.py --city-root ../procedural-city --asset-root ../asset-library
python tools/check_motel_ring.py --city-root ../procedural-city
python tools/check_motel_native.py --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 --workdir /data/motel-preview-qa
```

最后一条只复制旅馆依赖与现有LevelDefinition到隔离工程，不更改游戏的project.godot。需要本地原生截图时，Linux显示环境下加`--render`；不能以`--headless`的dummy渲染声称有画面。原生脚本也可直接在完整工程运行：

```bash
Godot_v4.7.2-stable_linux.x86_64 --headless --path . --script res://tests/motel_ring/native_preview.gd -- --report=/absolute/path/motel-native.json
```

本轮进一步修正：卫浴门由0.90m改1.05m以通过实际导航烘焙；仅三间卫浴的布局净空局部设1.30m，避免偏移后门扇碰卫生洁具，不更换整图随机种子。82个语义区域均有原生可达站立点；不表示可以在小卫浴里双人并行作战。
