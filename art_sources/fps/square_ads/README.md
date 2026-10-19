# Square-reflex close ADS editable arms source

Native `FPS_AK_Square_ADS_Editable.blend` is delivered as a Notion attachment, not falsely claimed as Git LFS-versioned. It contains **the keyed first-person arms/sleeves/gloves only**: 164 deform bones, 3 mesh objects, `fps_ads`, frames0–24 at60Hz /0.4s. It is not an assembled AK/optic library or a polished FK/IK animator rig. The separate three-collection optics library remains the prior asset-library delivery.

Reopen was actually checked; see `docs/qa/fps-square-reflex/native-source.json`. Runtime source is self-contained standard glTF in `assets/fps/ak/square_ads`, no Blender installation needed to play.

The new pose exporter deliberately subclasses the view to use **the original** `assets/fps/ak/arms_ads.gltf` as geometry/finger pose input, avoiding a circular dependency on the generated close-ADS asset. Existing character/AK source files are not overwritten. Use the stage-two exporter/build commands in `docs/FPS-SQUARE-REFLEX-STAGE2.md`, not the historical stage-one exporter.

Authoring is scripted 25-sample rotation-only contact poses, then Blender keyframe baking, then standard glTF import and a single runtime contact correction writer. Not motion capture, handcrafted polishing, complete skin collision or production player integration. Hand geometry/finger pose derive from the prior V2/FPS source; MPFB/CC0 upstream attribution in the repository's existing notices remains applicable. Optic models are the project's original prior library assets.
