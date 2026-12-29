"""Reversible native neutral-eye morph, independent of renderer and the game."""
import base64
import copy
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'art_sources/characters/v2/tools'))
from neutral_blink import BASE_SHA, BANK, MARK, SHAPE, TARGET, apply_package
from fit_eyebrows import TextGltf

BASE = ROOT / 'assets/characters/v2'
HEAD = BASE / TARGET


def encoded(doc):
    return json.dumps(doc, ensure_ascii=False, separators=(',', ':')).encode()


def source_without_blink(doc):
    """Remove only the marked, appended resources. Prove all remaining bytes match."""
    d = copy.deepcopy(doc)
    if d.get('extras', {}).get(MARK) != 1:
        raise ValueError('Unexpected neutral blink marker')
    m = d['meshes'][0]
    targets = [p.pop('targets') for p in m['primitives']]
    if targets != [[{'POSITION': 430, 'NORMAL': 431}], [{'POSITION': 432, 'NORMAL': 432}]]:
        raise ValueError('Unexpected target layout')
    if m.pop('weights') != [0.0] or m.pop('extras') != {'targetNames': [SHAPE]}:
        raise ValueError('Unexpected morph defaults')
    if [len(d[k]) for k in ('buffers', 'bufferViews', 'accessors')] != [2, 435, 433]:
        raise ValueError('Unexpected appended glTF resources')
    if {v['buffer'] for v in d['bufferViews'][-4:]} != {1}:
        raise ValueError('Sparse data is not isolated in the appended buffer')
    del d['accessors'][-3:]
    del d['bufferViews'][-4:]
    del d['buffers'][-1:]
    del d['extras'][MARK]
    if hashlib.sha256(encoded(d)).hexdigest() != BASE_SHA:
        raise ValueError('Unrelated rest, material, rig or animation data changed')
    return d


class NeutralBlinkAssetTest(unittest.TestCase):
    def test_restore_base_bytes_and_repack(self):
        data = HEAD.read_bytes()
        self.assertEqual(len(data), 875583)
        self.assertEqual(hashlib.sha256(data).hexdigest(),
                         'aca452745030e38fdcc421407735661eb7b295e30dfe26999ff55cd4b3a9f561')
        before = encoded(source_without_blink(json.loads(data)))
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            head = root / TARGET
            head.parent.mkdir()
            head.write_bytes(before)
            row = {'path': TARGET}
            self.assertTrue(apply_package(root, [row]))
            self.assertEqual(head.read_bytes(), data)
            self.assertEqual((row['bytes'], row['sha256']), (len(data), hashlib.sha256(data).hexdigest()))
            self.assertFalse(apply_package(root, [row]))
            self.assertEqual(head.read_bytes(), data)
            alternate = before + b'\n'
            head.write_bytes(alternate)
            self.assertFalse(apply_package(root, [row]))
            self.assertEqual(head.read_bytes(), alternate)

    def test_sorted_sparse_geometry_is_local_and_bilateral(self):
        doc = json.loads(HEAD.read_bytes())
        primitives = doc['meshes'][0]['primitives']
        skin = next(p for p in primitives if doc['materials'][p['material']]['name'] == 'Skin_PBR')
        model = TextGltf(HEAD)
        base = np.array(model.read(skin['attributes']['POSITION']))
        normals = np.array(model.read(skin['attributes']['NORMAL']))
        extra = doc['buffers'][-1]
        raw = base64.b64decode(extra['uri'].split(',', 1)[1], validate=True)
        self.assertEqual(extra['byteLength'], len(raw))
        self.assertEqual(len(raw), 20356)
        bank = json.loads(BANK.read_text())
        for role, count in [('POSITION', 644), ('NORMAL', 810)]:
            accessor = doc['accessors'][skin['targets'][0][role]]
            sparse = accessor['sparse']
            self.assertEqual((accessor['type'], accessor['componentType'], accessor['count']),
                             ('VEC3', 5126, len(base)))
            self.assertEqual(sparse['count'], count)
            self.assertEqual(sparse['indices']['componentType'], 5123)
            def view(k):
                v = doc['bufferViews'][sparse[k]['bufferView']]
                start = v.get('byteOffset', 0)
                self.assertEqual(start % 4, 0)
                self.assertEqual(v['buffer'], 1)
                return raw[start:start+v['byteLength']]
            ids = np.frombuffer(view('indices'), dtype='<u2').astype(int)
            values = np.frombuffer(view('values'), dtype='<f4').reshape(-1, 3)
            self.assertEqual(len(ids), count)
            self.assertTrue(np.all(np.diff(ids) > 0) and ids[-1] < len(base))
            self.assertTrue(np.isfinite(values).all())
            self.assertTrue(np.allclose(values.min(axis=0), bank[role.lower()]['min'], atol=1e-6))
            self.assertTrue(np.allclose(values.max(axis=0), bank[role.lower()]['max'], atol=1e-6))
            where = base[ids]
            self.assertEqual(int(sum(where[:,0] < 0)), count // 2)
            self.assertEqual(int(sum(where[:,0] > 0)), count // 2)
            self.assertLess(np.max(np.abs(where[:,0])), .052)
            self.assertTrue(np.all((where[:,1] > 1.664) & (where[:,1] < 1.707)))
            self.assertTrue(np.all((where[:,2] > -.164) & (where[:,2] < -.122)))
            if role == 'POSITION':
                self.assertLess(np.linalg.norm(values, axis=1).max(), .008)
                self.assertGreater(np.linalg.norm(values, axis=1).max(), .006)
                self.assertTrue(np.all(values[:,0] == 0))
            else:
                lengths = np.linalg.norm(normals[ids] + values, axis=1)
                self.assertLess(np.max(np.abs(lengths - 1)), .002)
        lip = next(p for p in primitives if p is not skin)
        zero = doc['accessors'][lip['targets'][0]['POSITION']]
        self.assertNotIn('bufferView', zero)
        self.assertNotIn('sparse', zero)
        self.assertEqual(zero['count'], doc['accessors'][lip['attributes']['POSITION']]['count'])

    def test_unsolicited_change_to_protected_base_is_detected(self):
        doc = json.loads(HEAD.read_bytes())
        doc['materials'][0]['name'] += ' altered'
        with self.assertRaises(ValueError):
            source_without_blink(doc)


if __name__ == '__main__':
    unittest.main()
