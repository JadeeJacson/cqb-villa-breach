"""Source contracts for production wiring. Not a substitute for full-game execution."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
checks=0
def check(ok,label):
 global checks
 checks+=1
 assert ok,label
def source(p):return (ROOT/p).read_text(encoding="utf-8")
w=source('scripts/weapons/weapon.gd');mgr=source('scripts/weapons/weapon_manager.gd');player=source('scripts/player/player.gd');hud=source('scripts/ui/hud.gd');d=source('scripts/fps/fps_director.gd')
setup=w.split('func setup(',1)[1].split('\nfunc ',1)[0]
check(setup.index('d.model_kind == "knife"')<setup.index('_build_mags(d)'),'zero-capacity knife skips magazine loop')
for name in ['try_fire','start_reload','update','ads_pose']:
 body=w.split('func '+name+'(',1)[1].split('\nfunc ',1)[0]
 check('if data.model_kind == "knife":' in body,'gun-only method guarded: '+name)
body=player.split('func _melee()',1)[1].split('\nfunc ',1)[0]
check(body.index('weapon_mgr.knife_attack()')<body.index('_melee_cd'),'knife routes before gun-jab cooldown and damage')
check('return # Contact comes from the knife marker' in body,'knife cannot double hit from Player')
check('for slot in WeaponData.SLOT_COUNT:' in mgr and 'weapons.append(knife)' in mgr,'separate utility slot preserves gun loadout loop')
check('KEY_4' in mgr and 'director.has_slot(3)' in mgr,'key 4 only selects an available knife presentation')
check('person, "torso", float(hit.damage)' in w,'knife uses shared person damage policy without head multiplier')
check('String(data.get("marker", "")) == "knife_hit"' in d,'contact marker is backend entry')
check('"%s:%s" % [_serial, int(data.attack_id)]' in d,'unique contact token across equip sessions')
check('if w.data.model_kind == "knife":\n            _ammo_big.text = "—"' in hud,'knife HUD does not flash empty ammunition')
check('if _is_knife():\n        return' in d.split('func _build_fx()',1)[1].split('\nfunc ',1)[0],'no muzzle/bolt effects for knife')
check('KEY_I' in mgr and 'event.is_action_pressed("inspect_weapon")' in d,'player inspect binding exists')
print(f'KNIFE_WIRING_CONTRACTS={checks} FAILED=0 (source assertions only)')
