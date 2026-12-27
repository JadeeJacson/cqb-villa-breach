# E10 – Fresh delivery acceptance and optional runtime texture reuse

## Delivery acceptance

The already delivered `CQB-E9-complete-finish-collection.zip` (19,514,924 bytes, SHA-256 79bf07f14de8f8a69dd3e55772d61f252e1516434556073d3bfdbae8a95107bb) was freshly extracted in an isolated temporary directory. The archive includes ten original GLBs, 33 external shared files (ten descriptors, 15 source WebPs and eight geometry buffers), raw three CPU renders and documentation. Verification checked every original SHA, every referenced external file digest and length, the complete shared-path set/total, three raw render digests, nine exact Git blobs (including the original source manifest and evidence), and reproduced the entire 33-file shared package byte for byte from the extracted originals plus the source manifest. No prior build directory or old import cache was used. Fresh minimal Godot 4.7.2 project, source-versus-shared 1278/1278 and gallery 41/41, zero errors/warnings; this is a delivery acceptance rerun, not a new improvement to geometry or pixels.

## Runtime audit and optional optimization

E9 shared disk storage **did not** automatically produce equal runtime texture identities. In the independent gallery of four models, actual Godot headless inspection found 52 material texture slots with 39 unique ImageTexture object identities for only 15 distinct decoded image contents. Thus actual file sharing was different from runtime object sharing.

E10 adds an explicitly optional F4 toggle, off by default. For the independent art gallery only, it uses a local transaction-scoped pool keyed by role (color, normal, linear), ImageTexture class, dimensions, pixel format, mip state and actual decoded bytes SHA-256. It does not pool procedural or unavailable textures; it preserves per-material values/channel selection. Old art is untouched until new specimens load successfully. The pool is local; the displayed meshes own the surviving references. No global cache or formal game code is changed.

| Measured active independent display | Baseline | Reuse candidate |
|---|---:|---:|
| Texture slots | 52 | 52 |
| Actual distinct decoded contents | 15 | 15 |
| Unique active ImageTexture object identities | 39 | 15 |
| Sum of decoded bytes counted once per texture object | 62,521,344 | 24,772,608 |
| Mesh/material identities | 19/19 | 19/19 |

Unique texture object count drops 61.54%, and the **logical decoded image byte sum by unique object identity** falls 60.38%. This is not resident RAM/VRAM measurement, not a native GPU allocation count, and not a frame rate improvement. Decoded-image hashing and reloading take time; F4 is opt-in pending native measurements. The original high/low and palette keys continue to work and preserve the active F4 choice; disabling reuse restores the original behavior.

The lifecycle contract captures weak references to all art nodes, meshes, materials and texture resources, checks 12 successive transitions in each mode (four variant states × three cycles), compares actual mesh/transform/material/decoded texture-slot semantic digests across modes, confirms precisely 15 prior texture object identities are reused per enabled transition, confirms no old unattached objects remain after two process frames, and checks rollback and full gallery destruction. A test subclass injects failure into the last specimen load after the other three are created; the current gallery objects, settings and content remain unchanged, 17 captured trial references are released. No assets or runtime material semantics are changed outside the independent display.

The timings are synchronous headless display-switch durations in the same container, not rendered frame durations, not GPU, not production performance. The reversed-order run helps expose order/warm-cache sensitivity. Two final 1,098/1,098-check runs passed with opposite mode order; per-mode medians from 12 synchronous switches are below.

| Mode order | Baseline median | Reuse median |
|---|---:|---:|
| Baseline first | 512.9 ms | 857.5 ms |
| Reuse first | 467.1 ms | 1,145.4 ms |

Reuse is slower at switching in both orders on this headless machine. Keeping it opt-in is intentional; it is an object-lifetime and identity experiment, not a recommended default performance optimization. See raw per-switch times in `e10-evidence.json`; do not choose the optional path solely from the object count.

## Reproduce

To use the E10 code with the E9 delivery, extract only `artifacts/` from the already delivered ZIP into the repository at the current PR revision, so its older bundled E9 scripts do not overwrite E10 code. Alternatively apply the tiny E10 add-on after extracting a standalone E9 ZIP. The generated assets and original/shared file pack are unchanged.

```sh
python tools/character_visual_lab/verify_delivered_finish_zip.py --archive CQB-E9-complete-finish-collection.zip --manifest assets/environment/shared_pbr/v1/manifest.json --out fresh-delivery.json
godot --headless --path . --script tests/shared_finish_assets_contract.gd
godot --headless --path . --script tests/finish_collection_gallery_contract.gd
godot --headless --path . --script tests/finish_collection_lifecycle_contract.gd
godot --headless --path . --script tests/finish_collection_lifecycle_contract.gd -- --reuse-first
```

In the static `scenes/labs/finish_collection.tscn` only, F1/F2 high/low, F3 bench palette, F4 opt-in runtime reuse. Native Godot shader/renderer, full game start and gameplay/physics remain outside this independent evidence.
