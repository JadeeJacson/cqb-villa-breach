# R1 四层商场：隔离几何/契约验证，不是成品关卡

空间单一真值在 procedural-city：`site/examples/mall_reset.site.yaml`，提交 `7c2c29031ed0758d861e02ae584e38dc5ba13d42`，草稿 PR https://github.com/JadeeJacson/procedural-city/pull/1。
游戏仓库仅保存确定性导出、两份未改动的轻量运行时适配脚本与验证工具；没有复制 Python 生成器。R0 的一层初案保留为历史，不作为 R1 坐标真值。

## 复现

在完整 CQB 仓库运行：

```sh
python3 tests/mall_reset/run_engine_checks.py --godot /path/to/Godot_v4.7.2-stable
```

工具会检查官方 4.7.2 版本、使用当前仓库的原生 LevelDefinition、创建临时隔离项目，执行导入、21 项原生契约检查、354 项实际物理检查。不会加载生产 autoload、改存档或改默认关卡；这也意味着它不能证明生产项目全量编译/真实玩家与队友通过。

## 结果与边界

- 四层 99 房间 / 137 连接 / 78 门 / 6 楼梯跑道 / 8 上层中庭玻璃界面。
- 来源源码 13 项回归通过（含非法输入与相邻楼梯跑道分离回归）。
- 21 原生契约检查通过；354 工程胶囊物理检查通过。
- 初轮楼梯有 8 个失败，已修正，首轮及最终日志同时保留。没有删掉失败测试或对碰撞作白名单。
- 上层中庭无中心楼板；玻璃有碰撞。暂缺完整天窗屋盖、扶梯/电梯、精装/商铺摆设。
- 当前不是生产 Player/Buddy、任务、敌人、门交互或游戏帧率验收，不能替代 Windows RTX4060 走图。尚未替换旧 mall，尚未做完整游戏编译与全库测试。
- 不改别墅，不改菜单/默认场景/存档，不碰并行角色/枪械变更。

## 运行时来源

`site_builder.gd` 与 `site_door.gd` 原样复用 procedural-city 基线 `e0e5b588f82730b696636ecded61b9e8675bf446` 的 `godot/site/` 文件。这是通用几何查看/验证适配，不是 CQB Door 交互适配；实际游戏门需要在后续集成层替换。

## 续接工作

先完成南入口—咖啡店/便利店—西后勤—公共环廊连续切片：生产 Player / Door / Buddy、asset-library 真正商用资产、导航烘焙与 owner 验证、遮挡/掩体射线、再扩全层与任务。R1 仍为 Draft，不据此合并主线。
