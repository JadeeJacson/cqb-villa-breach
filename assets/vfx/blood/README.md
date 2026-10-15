# Blood V1 texture source

Four 256×256 RGBA PNGs are embedded losslessly in `blood_textures.gd` to permit an atomic text-only repository commit. Godot decodes them once in memory and generates mipmaps; there is no runtime disk write or network dependency.

## Provenance and edit path

AI-assisted source generated on 2026-10-15 for this work: a 1408×768 white-background 2×2 sheet, two dark burgundy impact spatters above and two irregular floor pools below. No bodies, gore, logos or third-party stock pack were used. Source was cropped to exclude separators, white-unmatted to alpha, padded and resampled to 256×256. This is not a claim of hand-painted artwork, exclusive copyright, or reproducible image-generation output. The committed PNG bytes, not the original JPEG sheet or a generation seed, are the editable canonical textures.

From repository root (Python 3 standard library only):

```sh
python tools/blood_textures.py export ../blood-textures
# edit spatter_0.png, spatter_1.png, pool_0.png, pool_1.png as RGBA 256×256
python tools/blood_textures.py import ../blood-textures
```

Export/import of the delivered set was checked byte-identical. Do not reintroduce a white matte or black quadrant separators. The shader controls aging/roughness; don't bake illumination or a rectangular background into replacement textures. The surface mesh is front-facing only and follows its supporting collider. For limitations and evidence see `docs/BLOOD-V1-2026-10-15.md`.
