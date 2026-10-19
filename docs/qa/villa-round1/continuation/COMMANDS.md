# 本次实际命令与判定

工作目录为恢复工程根。G指向官方Godot4.7.2 ed1daf0bf。本轮环境再次重置，已枚举文件逐个恢复；不将旧绿色当新结果。PR23/base22保持未合并。

```bash
G=/data/engine/Godot_v4.7.2-stable_linux.x86_64
python3 -m unittest discover -s tests/villa_exterior -p 'test_*.py' -v
# python-spec.log: 6/0
"$G" --headless --editor --path . --import
# import-restored.log有缺UI依赖的红记录；补原资源后import-ready.log无SCRIPT ERROR/ERROR，退出0。
timeout 120 "$G" --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_exterior/verify_exterior_furniture.tscn
# furniture-restored-baseline.log: 507/0、92通行、4个ObjectDB泄漏警告
timeout 180 "$G" --headless --verbose --fixed-fps 60 --max-fps 120 --path . res://tests/villa_exterior/verify_exterior_furniture.tscn
# furniture-after-verbose.log: 507/0、92通行、14个音频对象泄漏及孤立Master，非稳定性通过
"$G" --headless --path . res://tests/villa_exterior/verify_exterior_preview.tscn
# preview-baseline.log / preview-after.log: 均11/0
timeout 30 "$G" --headless --path . res://tests/villa_round1/verify_shadow_policy.tscn
# 原生产默认.03时shadow-policy-red.log退出1、22检查1失败；修改.14后green退出0、22/0
```

## 影像

各实际渲染命令采用DISPLAY=:99、XDG_RUNTIME_DIR=/data/xdg、LP_NUM_THREADS=2或6（Compatibility控制为3、survey为4）。Forward+另设VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.x86_64.json。不是物理GPU。保存原PNG，不缩放、不后处理。

- 初始Forward+隔离：probe_villa_round1.tscn，baseline生产7db73d4，640×360，normal/no-shadows/no-normals/no-msaa，各3帧。
- 庭院单光源隔离：probe_villa_shadow.tscn，baseline生产7db73d4；仅庭院无阴影、bias.20、normalbias2，各1帧。
- 最小偏移比较：相同baseline与镜头，bias.06/.10/.14，各1帧。
- Compatibility控制：af8eb541，庭院无阴影/.40/.80，各1帧；只做诊断，不用于生产。
- 修复后双后端：capture_villa_round1.tscn，af8eb541，960×540，站/蹲/贴近/反向各3帧；两命令均退出0，8次save=0。lighting与camera见after-compat/after-forward.log。
- 跨楼层：capture_villa_survey.tscn，af8eb541，Compatibility，960×540、8视角各1帧，退出0、8次save=0。
- 辅助诊断误用shadow_near属性造成等待，已停止，不算产品缺陷或通过；未在生产中引入该属性。

全部29张原图与局部运行恢复包在Notion证据页附件：
https://app.notion.com/p/b936db416da046bab379fd240221d6c6

验证附件：`python3 docs/qa/villa-round1/continuation/verify_bundle.py /path/to/archive.zip`；本地实际验证通过：585文件、29原PNG。附件不是最新仓库完整副本，先核对PR最新HEAD再恢复。旧5张base64原图仍保持在上一检查点目录。

诊断脚本当前支持ROUND1_PROBE_MODES筛选重放，生产已经.14；重现baseline控制时应使用7db73d4生产文件，或只在诊断中显式恢复庭院.03。不能将新生产默认当初始baseline。两张640×360同镜头Forward+关键对照另附本目录base64，保存的是原PNG字节。

矩阵未重新签收：92passed/4blocked/384not_checked继承上个矩阵状态。此次未重跑矩阵12项单测或完整验收门槛，不把上轮12/0计成本次新成绩。原正式入口未改，本次未重新跑正式任务。
