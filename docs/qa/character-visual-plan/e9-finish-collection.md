# E9 – Independent finish collection and shared resource pack

This optional art-only package combines four previously validated independent specimens (counter, column finish, ceiling finish presented upright as a material sample, three-seat bench). It is a photography-stage exhibit only, not a playable map or change to formal scene, navigation, collision, illumination, or gameplay. GLB originals remain available alongside the external-file candidate.

## Measured disk resource redundancy

The ten **exact** prior E6–E8 GLBs (two counter, four architecture, four bench) contain 96 embedded image occurrences, representing 15 unique verified ambientCG CC0 WebP files (Wood062, Metal010, Tiles078, Plaster001, Fabric082A). The original repository material manifest Git blob is a7482fd2de83df2e02fbd11c0ed6fc3703086df6. All ten source SHA-256 identities are pinned in the pack builder. Original image bytes and every non-image geometry buffer-view payload are preserved exactly. External URIs are content-addressed; the sage/neutral bench variants also share the exact geometry buffer within each quality. No scans are decoded or recompressed to create the package; no material changes.

| Actual uncompressed file accounting | Bytes |
|---|---:|
| Ten original GLBs | 11,880,660 |
| Embedded images across originals | 10,419,816 |
| 15 unique image files | 1,404,126 |
| Repeated image bytes removed | 9,015,690 |
| Original geometry buffer occurrence bytes after image removal | 1,384,032 |
| 8 unique external geometry buffers | 1,068,624 |
| Repeated geometry buffer bytes removed | 315,408 |
| 10 compact glTF descriptors | 78,796 |
| Shared glTF + buffers + images | **2,551,546** |

The shared-file variant is **78.52% smaller on disk before archive compression**. This is not a claim that runtime images share GPU allocations, that VRAM decreases by this amount, or that frame time improves. Two independent builds produced byte-identical shared packages. Every actual output image and geometry view is compared against source bytes on readback. Only image storage location and geometry buffer view offsets/indices change; all material, texture, mesh, transform and accessor semantics are preserved. External references are now package-relative, so keep its directory structure together.

## Actual verification

Godot 4.7.2 isolated headless contract 1,278/1,278 compares all 10 original GLBs with the 10 corresponding shared external glTF files: actual mesh arrays, material properties, texture presence, dimensions and **decoded image byte arrays**, plus no physical/light nodes. The separate four-specimen exhibit contract 41/41 verifies the four actual models, geometry, their neutral studio support, high/low and palette switching/rollback. Both final runs have zero errors/warnings. No formal game scene code changed.

The neutral studio's four high-quality specimens total 19,152 triangles, low-quality 4,296 (−77.57%) and retain 19 material mesh groups. The photographic stand/floor are not counted as specimens and not part of the reusable models. All comparison images use actual exported glTF/GLB in Blender Cycles CPU, 1,600×900, 32 samples, fixed camera, identical light, seed 27. The original-high GLB and shared-high external glTF images were decoded to RGB and compared: all 1,440,000 pixels are exactly identical (RGB RMS and max channel delta 0); PNG metadata differs, so encoded file hashes are different. No native Godot screenshot or GPU/performance claim.

## Reproduce

```sh
python tools/character_visual_lab/pack_shared_finish_assets.py --counter artifacts/retail_counter_art_lab --architecture artifacts/architectural_finishes_lab --bench artifacts/upholstered_bench_art_lab --out artifacts/finish_collection --manifest assets/environment/shared_pbr/v1/manifest.json --evidence finish-collection-pack-evidence.json
```

Use an empty output folder. Copy/add a `.gdignore` to the shared package folder and retain all `images/` and `buffers/` children. Existing original GLB galleries remain available. Open the independent `scenes/labs/finish_collection.tscn` (F1 high, F2 low, F3 bench palette). The static exhibit preserves all prior individual tools.

```sh
godot --headless --path . --script tests/shared_finish_assets_contract.gd
godot --headless --path . --script tests/finish_collection_gallery_contract.gd
```

E9 includes a portable delivery with both the original asset directory structure and shared alternative; the source GLBs themselves are not large binary commits. The evidence JSON specifies actual measured file sizes, source identities, renderer hashes, and final contracts. 
