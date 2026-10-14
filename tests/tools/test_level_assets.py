"""Independent container/asset/case-coverage counterexamples for the M0 pipeline."""
from __future__ import annotations
import copy
import importlib.util
import json
import struct
import unittest
from pathlib import Path

ROOT=Path(__file__).resolve().parents[2]


def module(path,name):
    spec=importlib.util.spec_from_file_location(name,ROOT/path)
    value=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


EMBED=module('tools/art/embed_gltf.py','m0_embed')
ASSETS=module('tools/validate_level_assets.py','m0_assets')
RUNNER=module('tests/run_regression.py','m0_runner')


def glb(doc=None,binary=None):
    if binary is None: binary=struct.pack('<9f',0,0,0,1,0,0,0,0,1)
    if doc is None:
        doc={'asset':{'version':'2.0'},'buffers':[{'byteLength':len(binary)}],
             'bufferViews':[{'buffer':0,'byteOffset':0,'byteLength':36}],
             'accessors':[{'bufferView':0,'componentType':5126,'count':3,'type':'VEC3'}],
             'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}],
             'nodes':[{'name':'Fixture','mesh':0}],'scenes':[{'nodes':[0]}],'scene':0}
    encoded=json.dumps(doc).encode()
    encoded+=b' '*((-len(encoded))%4)
    binary+=b'\0'*((-len(binary))%4)
    body=struct.pack('<I4s',len(encoded),b'JSON')+encoded+struct.pack('<I4s',len(binary),b'BIN\0')+binary
    return struct.pack('<4sII',b'glTF',2,12+len(body))+body


class ContainerTests(unittest.TestCase):
    def test_valid_container_preserves_binary(self):
        result=EMBED.convert(glb())
        self.assertEqual(ASSETS.inspect(result,{'Fixture'})['buffer_bytes'],36)
    def test_short_header(self):
        with self.assertRaises(ValueError): EMBED.convert(b'glTF')
    def test_total_length_mismatch(self):
        with self.assertRaises(ValueError): EMBED.convert(glb()+b'x')
    def test_bad_magic(self):
        with self.assertRaises(ValueError): EMBED.convert(b'bad!'+glb()[4:])
    def test_old_version(self):
        raw=bytearray(glb()); struct.pack_into('<I',raw,4,1)
        with self.assertRaises(ValueError): EMBED.convert(bytes(raw))
    def test_chunk_overrun(self):
        raw=bytearray(glb()); struct.pack_into('<I',raw,12,9999996)
        with self.assertRaises(ValueError): EMBED.convert(bytes(raw))
    def test_wrong_chunk_kind(self):
        raw=bytearray(glb()); raw[16:20]=b'BAD!'
        with self.assertRaises(ValueError): EMBED.convert(bytes(raw))
    def test_external_buffer_rejected(self):
        doc=EMBED.convert(glb()); doc['buffers'][0]['uri']='https://invalid/asset.bin'
        with self.assertRaises(ValueError): EMBED.convert(glb(doc))
    def test_bin_length_overrun(self):
        doc=EMBED.convert(glb()); doc['buffers']=[{'byteLength':1000}]
        with self.assertRaises(ValueError): EMBED.convert(glb(doc))
    def test_external_image_rejected(self):
        doc=EMBED.convert(glb()); doc['buffers']=[{'byteLength':36}]; doc['images']=[{'uri':'untracked.png'}]
        with self.assertRaises(ValueError): EMBED.convert(glb(doc))


class AssetTests(unittest.TestCase):
    def setUp(self): self.good=EMBED.convert(glb())
    def test_missing_required_node(self):
        with self.assertRaises(ValueError): ASSETS.inspect(self.good,{'NotThere'})
    def test_empty_mesh(self):
        self.good['meshes']=[]
        with self.assertRaises(ValueError): ASSETS.inspect(self.good,{'Fixture'})
    def test_external_buffer(self):
        self.good['buffers'][0]['uri']='external.bin'
        with self.assertRaises(ValueError): ASSETS.inspect(self.good,{'Fixture'})
    def test_truncated_buffer(self):
        self.good['buffers'][0]['byteLength']=37
        with self.assertRaises(ValueError): ASSETS.inspect(self.good,{'Fixture'})
    def test_node_cycle(self):
        self.good['nodes'][0]['children']=[0]
        with self.assertRaises(ValueError): ASSETS.inspect(self.good,{'Fixture'})
    def test_duplicate_root(self):
        self.good['scenes'][0]['nodes']=[0,0]
        with self.assertRaises(ValueError): ASSETS.inspect(self.good,{'Fixture'})
    def test_view_overrun(self):
        self.good['bufferViews'][0]['byteLength']=1000
        with self.assertRaises(ValueError): ASSETS.inspect(self.good,{'Fixture'})
    def test_boolean_index(self):
        self.good['scenes'][0]['nodes']=[True]
        with self.assertRaises(ValueError): ASSETS.inspect(self.good,{'Fixture'})
    def test_real_export_and_source_fingerprints(self):
        result=ASSETS.validate(ROOT)
        self.assertEqual(result['required_nodes'],32)
        self.assertGreater(result['meshes'],0)


class TraversalCoverageTests(unittest.TestCase):
    def setUp(self):
        self.routes=[f'route.{r}.{d}' for r in ('door','stair','full') for d in ('forward','reverse')]
        self.ai_routes=[f'{route}.{side}' for route in self.routes for side in ('left','right')]
    def log(self,routes=None):
        return '[LEVEL-SAMPLE-COVERAGE] '+json.dumps(self.routes if routes is None else routes)+'\n[LEVEL-SAMPLE-AI-COVERAGE] '+json.dumps(self.ai_routes)+'\n[LEVEL-SAMPLE] checks=99 failed=0\n'
    def test_complete_six_direction_cases(self):
        self.assertTrue(RUNNER.assess('level_sample',0,self.log())['passed'])
    def test_large_check_count_does_not_hide_skipped_route(self):
        self.assertFalse(RUNNER.assess('level_sample',0,self.log(self.routes[:-1]))['passed'])
    def test_duplicate_route_does_not_replace_missing_case(self):
        self.assertFalse(RUNNER.assess('level_sample',0,self.log(self.routes[:-1]+self.routes[:1]))['passed'])
    def test_missing_coverage(self):
        self.assertFalse(RUNNER.assess('level_sample',0,'[LEVEL-SAMPLE] checks=99 failed=0\n')['passed'])
    def test_missing_ai_coverage_does_not_pass_player_only(self):
        text='[LEVEL-SAMPLE-COVERAGE] '+json.dumps(self.ai_routes)+'\n[LEVEL-SAMPLE] checks=99 failed=0\n'
        self.assertFalse(RUNNER.assess('level_sample',0,text)['passed'])
    def test_missing_ai_route_is_not_hidden_by_complete_player_routes(self):
        text=self.log().replace('[LEVEL-SAMPLE-AI-COVERAGE] '+json.dumps(self.ai_routes),'[LEVEL-SAMPLE-AI-COVERAGE] '+json.dumps(self.ai_routes[:-1]))
        self.assertFalse(RUNNER.assess('level_sample',0,text)['passed'])
    def test_one_yield_side_is_not_complete_coverage(self):
        text=self.log().replace(json.dumps(self.ai_routes),json.dumps([x for x in self.ai_routes if x.endswith('.left')]))
        self.assertFalse(RUNNER.assess('level_sample',0,text)['passed'])
    def test_engine_error_despite_green_marker(self):
        self.assertFalse(RUNNER.assess('level_sample',0,self.log()+'ERROR: native query failed\n')['passed'])
    def test_failure_line_despite_green_marker(self):
        self.assertFalse(RUNNER.assess('level_sample',0,self.log()+'[FAIL] traversal did not arrive\n')['passed'])
    def test_timeout_despite_complete_marker(self):
        self.assertFalse(RUNNER.assess('level_sample',0,self.log(),timed_out=True)['passed'])


if __name__=='__main__': unittest.main()
