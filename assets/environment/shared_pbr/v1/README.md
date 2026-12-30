# Shared surface scans — ambientCG, CC0 1.0

These are derived textures from the official ambientCG 1K-JPG archives,
not AI-generated reference pictures. Original asset URLs, archive SHA-256,
output SHA-256 and resolution are recorded in manifest.json. The useful
channels have been resized and encoded WebP, with ambient occlusion,
roughness and metalness packed into R, G and B respectively. Normal maps use
OpenGL orientation. All imports explicitly use mipmaps and desktop
VRAM texture compression, including normal-map handling.

Source and license: https://ambientcg.com/ and https://docs.ambientcg.com/license/
Recreate with `python tools/materials/build_shared_pbr.py <downloaded ZIP directory> assets/environment/shared_pbr/v1`.
The tool uses Pillow and does not download external assets automatically.
