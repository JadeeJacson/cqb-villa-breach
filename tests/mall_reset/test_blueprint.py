"""Offline regression and intentionally broken authoring fixtures. No engine."""
import copy
import importlib.util
import json
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('mall_check', ROOT/'tools/mall_reset/check_blueprint.py')
m=importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

class BlueprintTests(unittest.TestCase):
    def setUp(self):
        self.d=json.loads((ROOT/'data/levels/mall_reset_1f_blueprint.json').read_text(encoding="utf-8"))
    def test_original(self): self.assertEqual(m.check(self.d), [])
    def test_duplicate_room_rejected(self):
        self.d['rooms'].append(copy.deepcopy(self.d['rooms'][0]))
        self.assertIn('duplicate:rooms',m.check(self.d))
    def test_overlap_rejected(self):
        self.d['rooms'][1]['bounds']=[-8,8,12,24]
        self.assertTrue(any(e.startswith('overlap:') for e in m.check(self.d)))
    def test_endpoint_rejected(self):
        self.d['portals'][0]['start'][0]=1000
        self.assertTrue(any(e.startswith('endpoint:') for e in m.check(self.d)))
    def test_narrow_portal_rejected(self):
        self.d['portals'][0]['width']=.6
        self.assertTrue(any(e.startswith('clearance:') for e in m.check(self.d)))
    def test_bad_anchor_rejected(self):
        self.d['anchors'][0]['position'][1]=5
        self.assertTrue(any(e.startswith('anchor:') for e in m.check(self.d)))
    def test_disconnection_rejected(self):
        self.d['portals']=[p for p in self.d['portals'] if 'mr.anchor_shop' not in (p['from'],p['to'])]
        self.assertIn('disconnected:mr.anchor_shop',m.check(self.d))
    def test_front_closed_has_service_alternative(self):
        self.assertTrue(m.reachable(self.d,'mr.plaza','mr.anchor_shop',['mr.p.plaza.vestibule']))
    def test_atrium_closed_ring_remains(self):
        blocked=[p['id'] for p in self.d['portals'] if 'mr.atrium' in (p['from'],p['to'])]
        self.assertTrue(m.reachable(self.d,'mr.vestibule','mr.anchor_shop',blocked))
    def test_single_portal_loss_does_not_sever_objective(self):
        for p in self.d['portals']:
            with self.subTest(portal=p['id']):
                self.assertTrue(m.reachable(self.d,'mr.plaza','mr.anchor_shop',[p['id']]))
    def test_missing_room_rejected(self):
        self.d['portals'][0]['to']='absent'
        self.assertTrue(any(e.startswith('reference:') for e in m.check(self.d)))
    def test_missing_route_anchor_rejected(self):
        self.d['routes'][0]['to']='absent'
        self.assertTrue(any(e.startswith('route_reference:') for e in m.check(self.d)))

if __name__=='__main__': unittest.main()
