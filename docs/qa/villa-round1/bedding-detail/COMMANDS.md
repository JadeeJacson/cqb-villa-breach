# 本批复测命令与环境

从仓库根目录执行，Godot官方4.7.2，Linux；软件摄影不能作为目标性能结果。

```sh
G=/path/to/Godot_v4.7.2-stable_linux.x86_64
"$G" --headless --editor --path . --import
"$G" --headless --verbose --fixed-fps 60 --max-fps 120 --path . res://tests/villa_upper/verify_upper_furniture.tscn
"$G" --headless --verbose --fixed-fps 60 --max-fps 120 --path . res://tests/villa_exterior/verify_exterior_furniture.tscn
"$G" --headless --path . --script res://tests/villa_upper/verify_furniture_mesh.gd
"$G" --headless --path . res://tests/villa_upper/verify_upper_preview.tscn
"$G" --headless --path . res://tests/villa_exterior/verify_exterior_preview.tscn
"$G" --headless --path . res://tests/villa_round1/verify_shadow_policy.tscn
"$G" --headless --path . res://tests/villa_round1/verify_bedding_mesh.tscn
python -m unittest discover -s tests/villa_exterior -p 'test*.py'
python -m unittest discover -s tests/villa_round1 -p 'test*.py'
python tools/villa_m1/inspection_matrix.py check # expected INCOMPLETE, exit1
```

新床品测试有效红使用c55d9c1原Kit；绿使用72a4474。基线Kit保存在增量ZIP的baseline/下，仅在单独临时工作副本重现红，不覆盖当前分支。

```sh
export DISPLAY=:99 XDG_RUNTIME_DIR=/data/xdg LP_NUM_THREADS=2
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.x86_64.json
ROUND1_ART_VIEWS=master-stand,master-crouch,master-close,master-reverse \
ROUND1_ART_OUTPUT=/data/captures "$G" --path . --rendering-method forward_plus --audio-driver Dummy res://scenes/dev/capture_villa_detail.tscn
# 次卧改为secondary-*四ID；Compatibility改 --rendering-method gl_compatibility
# 只拍基线12图时显式选择master/wine/bath的12ID；当前默认配置包含16机位。
ROUND1_ART_VIEWS=DOES-NOT-EXIST "$G" --headless --path . res://scenes/dev/capture_villa_detail.tscn # expected exit1
```

实际timeout上限：家具240秒、其他引擎180秒、摄影240秒、最终导入120秒；均非性能采样。摄影机位固定，无生产Player输入/AI。原before摄影版本尚无错误配置前置校验，捕图逻辑相同；最终工具版本随72a4474保存，所有原图逐图参数在manifest。
