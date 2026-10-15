"""Run in Blender 4.5.4 with the official MPFB 2.0.18 extension enabled.
Source tool: GPLv3. Bundled anatomy/rig/weights/macro-target assets: CC0.
"""
import bpy,json,pathlib
ROOT=pathlib.Path(__file__).resolve().parents[1]
try:
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService
except ImportError as exc:
    raise RuntimeError('Install/enable MPFB 2.0.18 from official MakeHuman source; see README.') from exc
macro=TargetService.get_default_macro_info_dict()
macro.update({'gender':1.0,'muscle':.65,'weight':.52,'age':.40,'height':.55})
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
human=HumanService.create_human(macro_detail_dict=macro)
rig=HumanService.add_builtin_rig(human,'default')
(ROOT/'source').mkdir(parents=True,exist_ok=True)
(ROOT/'runtime'/'textures').mkdir(parents=True,exist_ok=True)
(ROOT/'captures').mkdir(parents=True,exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'source'/'foundation.generated.blend'),compress=True)
print('FOUNDATION_CREATED bones=%d macro=%s'%(len(rig.data.bones),json.dumps(macro,sort_keys=True)))
