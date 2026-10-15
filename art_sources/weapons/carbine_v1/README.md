# 卡宾 v1 外观制作源

只制作一把 AR-pattern 无商标卡宾的外观。Blender 4.5.4 LTS / Godot 4.7.2。

从仓库根执行 `blender -b --python-exit-code 1 --python art_sources/weapons/carbine_v1/tools/build_carbine.py`。
生成器仅写 `source/carbine_v1.generated.blend`；手工精修必须另存新名。二进制 LFS 链未建立，源不冒称已完整入仓；入仓的是重建脚本与标准自包含 glTF。

运行时 `assets/models/weapons/carbine_v1/`；接口、单位、实测旧坐标和锚点见 `docs/WEAPON-CARBINE-V1-INTERFACE.md`。Empty 与分件已保存在源和导出文件，不只在说明文字里。

原创项目外观和纯色 PBR，无外部模型/纹理，不含内部机构或真实制造数据。保留 art_sources/.gdignore，不编辑人物骨架或生产枪械。
