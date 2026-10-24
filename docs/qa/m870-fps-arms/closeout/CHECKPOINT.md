# PR80 收尾恢复检查点 · 2026-10-24

本检查点尚未合并 main，也不声称整合回归通过。

- 当前 PR80 原 HEAD：5255a2b10daea76b6a2ab17ec0976ba351276a4e；当前 main 对照：543d890e98d05d990b89b7c9043fae7a64b7630f。
- 原22fa7d6交付到5255a2b合并主线后，Player、WeaponManager、Weapon的M870专用接线丢失；现以PR76 f524ab6为共同基线三方恢复，保留main的匕首、手枪、地图防翻越等修改。Weapon两个冲突分别保留knife早退与M870 managed保护，其他两文件三方合并无文本冲突。
- 新发现同步marker回调cancel/切换动作时，旧_tick仍访问DUR[idle]，6个marker取消反例均产生引擎错误；修复为marker后核对动作serial/phase/dead，旧动作不再推进替代动作。
- 官方Godot4.7.2.stable.official.ed1daf0bf，官方SHA512清单校验一致。独立无资产契约项目执行新增动作测试60检查/0失败、0引擎错误、0退出泄漏；含30/60/120/144Hz与6个marker重入。原红日志检查计数虽0失败但有6个Script Error及夹具泄漏，明确判失败；最终夹具断开signal闭包，未掩盖失败。
- 当前仅恢复了部分工程依赖。compile/UI/整合M870/verify/ops/buddy本次未跑完，不能借用上一轮数字。下一步恢复剩余运行时依赖，执行相关门禁、解决主线文档冲突，再普通merge。
- 不变：CQB_M870_FPS=1 opt-in；默认入口/装备/存档不变；不force-push。最终美术、精确皮肤接触、真实音频/键鼠、Windows4060仍未验收。
