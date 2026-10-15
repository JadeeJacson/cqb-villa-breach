# Third-party asset notices

## Poly Haven PBR textures — furnished villa living wing

The actual texture assets listed below are offered by Poly Haven under **CC0 1.0**:
https://polyhaven.com/license · https://creativecommons.org/publicdomain/zero/1.0/

- `wood_floor`: https://polyhaven.com/a/wood_floor
- `fine_grained_wood`: https://polyhaven.com/a/fine_grained_wood
- `rough_linen`: https://polyhaven.com/a/rough_linen
- `marble_01`: https://polyhaven.com/a/marble_01
- `plastered_wall_03`: https://polyhaven.com/a/plastered_wall_03

Only actual diffuse/OpenGL-normal/ARM source maps were incorporated, not website
screenshots, preview renders, logos or other website content. Attribution here is
provided for traceability; CC0 assets do not impose an attribution condition.

Original URLs, download lengths/MD5/SHA-256, derivative sizes/SHA-256 and processing
parameters are recorded in `data/art/villa_texture_sources.json`. The project uses
resized/re-encoded JPEG derivatives; linen is neutralized, walnut contrast and
brightness adjusted, and plaster made subtler. The material libraries contain the
actual derivatives. This notice does not relicense Poly Haven's website content.

Furniture, architectural assets, plants and relief artwork in this slice are
original project Blender authoring, not third-party furniture/character downloads.
This file describes this addition; it is not a blanket audit of every future or
historical asset in the repository.

## MakeHuman / MPFB2 anatomy — isolated character V2 study

Base human mesh, rig, weights and macro targets: MPFB2 v2.0.18, commit
`d0a32e57a7f915cb2f2b95410e2117648c7bbb7e`:
https://github.com/makehumancommunity/mpfb2/tree/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e

Upstream separates GPLv3 plugin code from CC0 1.0 asset data and permits scripted
output. This repository distributes generated character assets and its own
authoring scripts, not the plugin source code. The base human is not claimed as
original anatomy. Clothing processing, gear, four basic textures and study
animation clips are project authoring.

Upstream statement and full asset license are retained at
`art_sources/characters/v2/MPFB-LICENSE.md` and `LICENSE.ASSETS.md`.
Plugin code license:
https://github.com/makehumancommunity/mpfb2/blob/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e/LICENSE.CODE.md

Reproduction and editing: `art_sources/characters/v2/README.md`.
This is an isolated editable study, not a production-character replacement.


## AR-pattern carbine v1 exterior study (2026-10-15)

`art_sources/weapons/carbine_v1` and `assets/models/weapons/carbine_v1` contain
original project exterior game-art geometry and plain PBR materials. No external
weapon model, commercial mesh, brand logo, or third-party texture was used.
The AR-pattern choice follows the existing ar15/rifle game direction; this is
not a branded replica, internal mechanism model, manufacturing specification
or assembly guide. Existing character MPFB and villa texture notices above
remain unchanged and are not reattributed to this weapon.

Blender 4.5.4 LTS and Godot 4.7.2 were authoring/validation tools, not bundled
third-party binaries in this addition. Editable source reproduction and the
incomplete binary Git LFS version-chain status are documented in the weapon
source README.


## 2026-10-15：AR / AK 外观候选照片参考（PR #7）

realism_v1 网格与平铺表面纹理由本项目生成，没有导入第三方枪械模型/商业贴图或商标。参考照片不随资产再分发，也未投影成纹理。来源：Wikimedia Commons Carbine_M4_1.jpg（U.S. Army / tri.army.mil，页面标美国公有领域）；AKM_(rifle).jpg（Themothman1138，GFDL1.2+ / CC BY-SA3.0）；Rifle_AK_MON.jpg（Polish Ministry of National Defence / www.wp.mil.pl，页面 Attribution 许可）。精确链接和许可在 art_sources/weapons/realism_v1/REFERENCES.md。改名或不完全相同不自动消除其他权利，发行前审查另行进行。旧素材声明完全保留。
