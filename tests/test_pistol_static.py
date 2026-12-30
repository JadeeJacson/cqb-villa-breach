"""Adversarial checks of the exported glTF validator, not runtime behavior."""
import copy,importlib.util,json,struct,base64,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('pistol_validator',ROOT/'tools/art/validate_realistic_pistol.py');mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod)
class PistolStatic(unittest.TestCase):
    def test_export(self):
        a,_=mod.run(ROOT);self.assertEqual(a.errors,[])
    def test_out_of_range_index(self):
        d=json.loads((ROOT/'assets/models/weapons/realism_v1/pistol/barrel.gltf').read_text(encoding="utf-8"));p=d['meshes'][0]['primitives'][0];a=d['accessors'][p['indices']];v=d['bufferViews'][a['bufferView']];b=d['buffers'][v['buffer']];raw=bytearray(base64.b64decode(b['uri'].split(',')[1]));fmt={5123:'H',5125:'I'}[a['componentType']];struct.pack_into('<'+fmt,raw,v.get('byteOffset',0)+a.get('byteOffset',0),65535);b['uri']='data:application/octet-stream;base64,'+base64.b64encode(raw).decode();audit=mod.Audit();mod.validate(d,audit);self.assertTrue(any('invalid triangle index' in e for e in audit.errors))
    def test_zero_area(self):
        d=json.loads((ROOT/'assets/models/weapons/realism_v1/pistol/barrel.gltf').read_text(encoding="utf-8"));p=d['meshes'][0]['primitives'][0];a=d['accessors'][p['indices']];v=d['bufferViews'][a['bufferView']];b=d['buffers'][v['buffer']];raw=bytearray(base64.b64decode(b['uri'].split(',')[1]));fmt={5123:'H',5125:'I'}[a['componentType']];offset=v.get('byteOffset',0)+a.get('byteOffset',0);struct.pack_into('<'+fmt*3,raw,offset,0,0,0);b['uri']='data:application/octet-stream;base64,'+base64.b64encode(raw).decode();audit=mod.Audit();mod.validate(d,audit);self.assertTrue(any('zero-area' in e for e in audit.errors))
    def test_nonfinite_position(self):
        d=json.loads((ROOT/'assets/models/weapons/realism_v1/pistol/barrel.gltf').read_text(encoding="utf-8"));a=d['accessors'][d['meshes'][0]['primitives'][0]['attributes']['POSITION']];v=d['bufferViews'][a['bufferView']];b=d['buffers'][v['buffer']];raw=bytearray(base64.b64decode(b['uri'].split(',')[1]));struct.pack_into('<f',raw,v.get('byteOffset',0)+a.get('byteOffset',0),float('nan'));b['uri']='data:application/octet-stream;base64,'+base64.b64encode(raw).decode();audit=mod.Audit();mod.validate(d,audit);self.assertIn('nonfinite attribute',audit.errors)
if __name__=='__main__':unittest.main()
