# 制作人指定35°探头（取代18.3°及临时27.5°）

站姿与蹲姿左右满幅均为35°，腰部spine01枢轴，整个上半身随动、骨盆及双脚不旋转/侧移；保留平滑进出。准备/瞄准的低右肘和已缩小的腿幅不变。参数同时应用于独立动作作者与正式运行适配器。

本轮专项22/0、原角色专项124/0，无引擎错误。运行录像退出0：87帧12fps、四个站/蹲左右状态。四张稳态关键帧逐张打开查看：方向一致、腰上整体倾斜、双脚稳定、角色与HUD无覆盖；不是自主AI任务录像。VSync warning保留。软件渲染约56秒完成7.25秒离线录像，不代表实时FPS/Windows验收。

recording.json包含实际MP4的base64与SHA256，可恢复：
```python
import json,base64
from pathlib import Path
j=json.loads(Path('recording.json').read_text())
Path('lean-35.mp4').write_bytes(base64.b64decode(j['mp4_base64']))
```

本次只加大角度；PR36两次主回归门口阻塞未关闭，仍Draft、不合main，不把专项通过当全回归通过。GIF在对话中交付。
