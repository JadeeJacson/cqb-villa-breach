# 卡宾 v1 外观制作源

只制作一把 AR-pattern 无商标卡宾的外观。Blender 4.5.4 LTS / Godot 4.7.2。

从仓库根执行 `blender -b --python-exit-code 1 --python art_sources/weapons/carbine_v1/tools/build_carbine.py`。
生成器仅写 `source/carbine_v1.generated.blend`；手工精修必须另存新名。二进制 LFS 链未建立，源不冒称已完整入仓；入仓的是重建脚本与标准自包含 glTF。

运行时 `assets/models/weapons/carbine_v1/`；接口、单位、实测旧坐标和锚点见 `docs/WEAPON-CARBINE-V1-INTERFACE.md`。Empty 与分件已保存在源和导出文件，不只在说明文字里。

原创项目外观和纯色 PBR，无外部模型/纹理，不含内部机构或真实制造数据。保留 art_sources/.gdignore，不编辑人物骨架或生产枪械。

## 验收与预览

```bash
blender -b --python-exit-code 1 --python art_sources/weapons/carbine_v1/tools/test_source.py -- /path/to/source-report.json
python art_sources/weapons/carbine_v1/tools/accept_carbine.py --godot /path/to/godot --evidence /path/to/qa
godot --path . res://scenes/labs/carbine_model_lab.tscn
```

Windows 可用 start-carbine-model-lab.bat（本轮未实测 Windows）。1–6 正侧/俯视/握持/弹匣井/三四/瞄具，M 装入/拔出，Space 拔匣演示，R 复位。演示无弹药或游戏事件。

干净 Godot 项目由 accept_carbine.py 自动创建，仅复制本片必要资源，不依赖游戏 autoload。其标准库结构审计检查标准 glTF、buffer/accessor、索引、退化面、法线、材质和节点；退出码/唯一完成标记/样本数/引擎错误一起判断。自动测试不代替 docs/qa/weapon-carbine-v1 中逐图观察。

实际旧人物测量可用 measure_legacy.py 重现，需 Python3 + NumPy（生成模型本身只需 Blender 内置 Python）。默认输入是库里的两份人物 glTF，--report 指定输出。空目录重建结果可用 compare_rebuild.py 比对；本片有向三角面的位置/法线语义与接口一致，但等价顶点原始索引、未使用 UV 与 buffer 分配顺序可能不同，不承诺逐字节重建。
