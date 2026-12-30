# M870 Shotgun — game asset

High-fidelity pump-action shotgun modelled in Blender from two in-game
"weapon mod bench" reference captures (left and right side views).

## Model frame

| axis | meaning |
|------|---------|
| +X   | muzzle direction |
| +Y   | gun's LEFT side |
| +Z   | up |
| origin | X = 0 at the trigger blade, Z = 0 on the bore axis |

Overall length 1.0805 m, 45 separate parts, ~14.3 k triangles.

## Contents

```
models/m870.glb        the asset (textures embedded) + 5 animation clips
models/m870.fbx        DCC round-trip
models/m870.obj        OBJ + MTL
models/m870.blend      Blender source (textures packed, actions + NLA tracks)
textures/*.png         walnut PBR maps + steel roughness
scenes/main.tscn       gun + studio
scenes/studio.tscn     environment, lights, floor
m870_anim_spec.json    clip list, node paths, pivots, shell/optic data
```

## Godot 4.7

Open the project folder directly, or drop `models/m870.glb` into your own
project.  Every part is its own node, named `M870_<GROUP>_<Part>`, all under
an empty named `M870_Root`.

### Animation

No skinning and no armature needed — the gun is a **rigid-part rig**: each
moving piece is a separate mesh node with its origin placed on the axis it
rotates about, so an `AnimationPlayer` can drive it straight off the node
path.

| clip | node | what it does |
|------|------|--------------|
| `M870_pump` | `M870_Root/M870_FRM_PumpForend` | racks back 55 mm and returns |
| `M870_cap_off` | `M870_Root/M870_BAR_MagazineCap` | unscrews the magazine cap (2 turns) and pulls it off |
| `M870_cap_on` | `M870_Root/M870_BAR_MagazineCap` | reverse |
| `M870_trigger_pull` | `M870_Root/M870_TRG_Trigger` | trigger blade rotates 0.38 rad |
| `M870_trigger_release` | `M870_Root/M870_TRG_Trigger` | reverse |

On import Godot creates an `AnimationPlayer` next to the model with these
clips.  Suggested reload order:

```
pump  ->  cap_off  ->  insert shell x4  ->  cap_on  ->  pump  ->  trigger_pull
```

The shell itself is a **separate prop** (see `M870_Ammunition` collection):
brass case, rim, red hull and crimp, origin at the brass head, 62.2 mm long
by 10.8 mm.  Insert it base-first (rotate 180 deg about Z so the body points
toward the receiver), travel X 0.500 -> 0.245.

Ejection: the M870 throws to the **right**, so spawn the spent shell at
`(0.140, -0.014, -0.018)` with a velocity around `(-Y) * 1.35 m/s` plus spin.

### Optics

The top rail is a real Picatinny: 21 mm wide, 12.7 mm pitch, 8 slots, top
face at Z = +19 mm.  The folding rear sight occupies X 77..95 mm, so mount
an optic on **X 100..178 mm (78 mm of free rail)**.  The rail sits only
10.5 mm above the receiver top — add a riser if you want a higher sight line.

### Shell loading

The magazine tube and the pump forend are **hollow** (the tube has a real
bore, the forend is a sleeve that slides over it), so shells can travel down
the tube during the load animation.  The forend has 55 mm of rearward travel
before it meets the receiver front face.

## Part groups

* `M870_Barrel_Group`  — barrel (bored), muzzle crown, bore, magazine tube + cap, front sight
* `M870_Receiver_Group` — action with a **real ejection port opening**, Picatinny
  top rail (8 slots), rear sight, ejection-port bezel, name plate, action
  screws, safety, loading gate
* `M870_Trigger_Group` — trigger, trigger guard (open loop), guard pins
* `M870_Forend_Group`  — hollow wooden pump with two moulded grooves, end rings
* `M870_Stock_Group`   — wooden stock with the tapered wrist slot, recoil pad
* `M870_Ammunition`    — 12ga shell (brass / rim / hull / crimp)

## Materials

* `M870_Walnut` — tiled walnut base colour / roughness / normal (PNG maps)
* `M870_BluedSteel` — barrel, magazine tube
* `M870_ReceiverSteel` — action
* `M870_ParkerizedSteel` — trigger, guard, magazine cap, small parts
* `M870_RailSteel` — top rail
* `M870_ButtPadRubber` — recoil pad
* `M870_Bore` — bore interior
* `M870_ShellBrass` / `M870_ShellHull` — ammunition

## Licence / usage

Built for the CQB project.  Contains a blank name plate (no trademark text).
