# 外形照片参考与归属

只观察可见外形与材质关系，不由照片推导内部结构/公差/工程参数；没有导入他人的模型或把照片投影成纹理。下列照片未随资产再分发。

- **Carbine M4 1.jpg**：https://commons.wikimedia.org/wiki/File:Carbine_M4_1.jpg 。来源 tri.army.mil / U.S. Army，页面标为美国联邦雇员公务作品、美国公有领域。已实际打开照片观察：握把后倾、上下机匣层次、管状托连接、分离的前护木/枪管、圆弧护圈。本片为平顶现代外观，不复制该图提把，亦非精确复刻。
- **AKM (rifle).jpg**：https://commons.wikimedia.org/wiki/File:AKM_(rifle).jpg 。作者 Themothman1138，页面提供 GFDL 1.2+ / CC BY-SA 3.0，https://creativecommons.org/licenses/by-sa/3.0/ 。已打开照片观察木纹和曲面、机匣上盖、侧面铆钉、强弯曲带筋弹匣、护木上下分离和前端铁瞄轮廓。无裁图、转贴或像素贴图复用；不声称参考照片原创。
- **Rifle AK MON.jpg**：https://commons.wikimedia.org/wiki/File:Rifle_AK_MON.jpg 。Polish Ministry of National Defence / www.wp.mil.pl，页面许可 Attribution：可任意用途、需注明来源。已下载并实际打开侧面照片观察：枪托低置轮廓、上下护木间隙、枪管相对机匣高度和弹匣曲线。未将图片或其像素用于模型纹理。

- **QBZ-191 一代国产步枪（qbz，2026-11-01 入库）**：参考物是制作人提供的两张商用游戏改枪台截图（侧视与三四分之三视角），原件留在本机工作区外的 `F:/Dev/Projects/game-lab/blender/projects/qbz-rifle/ref/`（`side.jpeg` / `threequarter.jpeg` + 抠出的 `silhouette.json` / `dimensions.json` 量尺记录），**未随资产入库、未再分发、未投影成纹理**。只观察可见外形与比例：全长按 0.95 m 标定（`mm_per_px = 0.71375`），逐段量出托/机匣/护木/枪管/瞄具的毫米区间，再把这些数字**手抄**进 `tools/build_qbz.py` 的常量（脚本不读该 JSON，改外形要同时改两处）。网格、材质、平铺贴图全部由本项目程序化生成；无描摹网格、无商标、无铭文、无内部机构或制造数据。游戏内显示名用真实枪族称谓 `QBZ-191 RIFLE`，不采用参考截图里的游戏内商品名。

上述许可是来源页陈述，不代表已排除各司法辖区的商标、外观设计或其他权利；发行前如需法律结论应另行审查。游戏显示名称与品牌标记分开，源代码技术称谓 AR / AK 只描述外形家族。
