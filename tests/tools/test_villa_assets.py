"""Independent counterexamples: corrupted geometry/PBR and skipped traversal cases."""
import base64
import copy
import io
import json
from pathlib import Path
import struct
import sys
import unittest
import tempfile
from PIL import Image
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools'))
import validate_villa_art as ART
import importlib.util
spec=importlib.util.spec_from_file_location('villa_runner',ROOT/'tests/run_regression.py')
RUNNER=importlib.util.module_from_spec(spec);spec.loader.exec_module(RUNNER)


def fixture():
    raw=struct.pack('<9f',0,0,0,1,0,0,0,1,0)+struct.pack('<3H',0,1,2)+b'\0\0'
    return {'asset':{'version':'2.0'},'buffers':[{'byteLength':len(raw),'uri':ART.PREFIX+base64.b64encode(raw).decode()}],
            'bufferViews':[{'buffer':0,'byteOffset':0,'byteLength':36},{'buffer':0,'byteOffset':36,'byteLength':6}],
            'accessors':[{'bufferView':0,'componentType':5126,'count':3,'type':'VEC3'},{'bufferView':1,'componentType':5123,'count':3,'type':'SCALAR'}],
            'meshes':[{'primitives':[{'attributes':{'POSITION':0},'indices':1}]}],
            'nodes':[{'name':'Witness','mesh':0}],'scenes':[{'nodes':[0]}],'scene':0}

class GeometryTests(unittest.TestCase):
    def setUp(self):self.good=fixture()
    def test_real_furnished_assets_source_and_budget(self):
        result=ART.validate(ROOT)
        self.assertEqual(result['assets'],31)
        self.assertEqual(result['pbr_families'],5)
        self.assertEqual(result['visual_acceptance'],'not_assessed')
        self.assertEqual(result['target_hardware_fps'],'not_measured')
    def test_valid_triangle(self):self.assertEqual(ART.inspect_geometry(self.good,{'Witness'})['triangles'],1)
    def test_triangle_index_overrun(self):
        raw=base64.b64decode(self.good['buffers'][0]['uri'][len(ART.PREFIX):]);raw=raw[:40]+struct.pack('<H',3)+raw[42:]
        self.good['buffers'][0]['uri']=ART.PREFIX+base64.b64encode(raw).decode()
        with self.assertRaisesRegex(ValueError,'indices'):ART.inspect_geometry(self.good,{'Witness'})
    def test_accessor_view_overrun(self):
        self.good['accessors'][0]['count']=4
        with self.assertRaisesRegex(ValueError,'bounds'):ART.inspect_geometry(self.good,{'Witness'})
    def test_nan_geometry(self):
        raw=base64.b64decode(self.good['buffers'][0]['uri'][len(ART.PREFIX):]);raw=struct.pack('<f',float('nan'))+raw[4:]
        self.good['buffers'][0]['uri']=ART.PREFIX+base64.b64encode(raw).decode()
        with self.assertRaisesRegex(ValueError,'nonfinite'):ART.inspect_geometry(self.good,{'Witness'})
    def test_boolean_accessor(self):
        self.good['meshes'][0]['primitives'][0]['attributes']['POSITION']=True
        with self.assertRaisesRegex(ValueError,'accessor'):ART.inspect_geometry(self.good,{'Witness'})
    def test_line_not_triangle(self):
        self.good['meshes'][0]['primitives'][0]['mode']=1
        with self.assertRaisesRegex(ValueError,'nontriangle'):ART.inspect_geometry(self.good,{'Witness'})
    def test_unsafe_stride(self):
        self.good['bufferViews'][0]['byteStride']=4
        with self.assertRaisesRegex(ValueError,'bounds'):ART.inspect_geometry(self.good,{'Witness'})

class PBRTests(unittest.TestCase):
    def setUp(self):self.good=json.loads((ROOT/'assets/environment/villa_living/material_oak.gltf').read_text(encoding="utf-8"))
    def test_glazing_is_actually_transparent_in_export(self):
        doc=json.loads((ROOT/'assets/environment/villa_living/joinery.gltf').read_text(encoding="utf-8"))
        glass=next(m for m in doc['materials'] if m['name']=='VL_Glass')
        self.assertEqual(glass['alphaMode'],'BLEND')
        self.assertAlmostEqual(glass['pbrMetallicRoughness']['baseColorFactor'][3],.13,places=5)
    def test_actual_three_roles(self):
        value=ART.inspect_pbr(self.good,'oak');self.assertEqual(value['color']['size'],[1024,1024]);self.assertEqual(value['normal']['size'],[512,512])
    def test_color_only_is_not_pbr(self):
        self.good['materials'][0].pop('normalTexture',None)
        with self.assertRaisesRegex(ValueError,'role'):ART.inspect_pbr(self.good,'oak')
    def test_wrong_family(self):
        with self.assertRaisesRegex(ValueError,'catalog'):ART.inspect_pbr(self.good,'imagined_wood')
    def test_invalid_texture_reference(self):
        self.good['materials'][0]['normalTexture']['index']=999
        with self.assertRaisesRegex(ValueError,'role'):ART.inspect_pbr(self.good,'oak')
    def test_inconsistent_wrap_filters(self):
        self.good['samplers'].append({'wrapS':33071,'wrapT':33071})
        with self.assertRaisesRegex(ValueError,'samplers'):ART.inspect_pbr(self.good,'oak')

class EmbeddedImportTests(unittest.TestCase):
    def test_basisu_profile(self):ART.inspect_embedded_import('[params]\ngltf/embedded_image_handling=2\n')
    def test_extraction_profile_rejected(self):
        with self.assertRaisesRegex(ValueError,'BasisU'):ART.inspect_embedded_import('gltf/embedded_image_handling=1\n')
    def test_discard_is_not_a_binary_fix(self):
        with self.assertRaisesRegex(ValueError,'BasisU'):ART.inspect_embedded_import('gltf/embedded_image_handling=0\n')
    def test_uncompressed_is_not_our_budget_contract(self):
        with self.assertRaisesRegex(ValueError,'BasisU'):ART.inspect_embedded_import('gltf/embedded_image_handling=3\n')
    def test_missing_profile_rejected(self):
        with self.assertRaisesRegex(ValueError,'BasisU'):ART.inspect_embedded_import('[params]\n')
    def test_only_self_contained_files(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d);(p/'manifest.json').write_text('{}');(p/'material.gltf').write_text('{}')
            ART.inspect_runtime_files(p,{'material.gltf'})
    def test_extracted_binary_sidecar_rejected(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d);(p/'manifest.json').write_text('{}');(p/'material_color.jpg').write_bytes(b'\xff\xd8')
            with self.assertRaisesRegex(ValueError,'sidecars'):ART.inspect_runtime_files(p,{'material.gltf'})

class CoverageTests(unittest.TestCase):
    def setUp(self):
        self.routes=[f'route.{r}.{d}' for r in ('entry','living_dining','table_flank','gallery','stair','full') for d in ('forward','reverse')]
        self.ai=[f'{r}.{side}' for r in self.routes for side in ('left','right')]
    def log(self,player=None,ai=None):
        return '[VILLA-PLAYER-COVERAGE] '+json.dumps(self.routes if player is None else player)+'\n[VILLA-AI-COVERAGE] '+json.dumps(self.ai if ai is None else ai)+'\n[VILLA-ART] checks=220 failed=0\n'
    def test_complete_cases(self):self.assertTrue(RUNNER.assess('villa_art',0,self.log())['passed'])
    def test_skipped_player_case(self):self.assertFalse(RUNNER.assess('villa_art',0,self.log(self.routes[:-1]))['passed'])
    def test_duplicate_cannot_replace_case(self):self.assertFalse(RUNNER.assess('villa_art',0,self.log(self.routes[:-1]+self.routes[:1]))['passed'])
    def test_skipped_ai_case(self):self.assertFalse(RUNNER.assess('villa_art',0,self.log(ai=self.ai[:-1]))['passed'])
    def test_one_yield_side_is_not_all(self):self.assertFalse(RUNNER.assess('villa_art',0,self.log(ai=[r for r in self.ai if r.endswith('.left')]))['passed'])
    def test_native_error_despite_green(self):self.assertFalse(RUNNER.assess('villa_art',0,self.log()+'ERROR: native query failed\n')['passed'])
    def test_timeout_despite_green(self):self.assertFalse(RUNNER.assess('villa_art',0,self.log(),timed_out=True)['passed'])
    def test_cannot_drop_new_assertions(self):
        self.assertFalse(RUNNER.assess('villa_art',0,self.log().replace('checks=220','checks=187'))['passed'])

    def test_missing_summary(self):self.assertFalse(RUNNER.assess('villa_art',0,'[VILLA-ART] checks=220 failed=0\n')['passed'])

if __name__=='__main__':unittest.main()
