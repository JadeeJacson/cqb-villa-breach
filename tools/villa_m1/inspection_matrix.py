#!/usr/bin/env python3
"""Seed the round-1 inspection ledger from actual composed M1 definitions.

This is coverage bookkeeping, NOT an engine, visual or acceptance test.
Never overwrites an existing ledger. No row is automatically marked passed.
"""
import argparse
import csv
import hashlib
import json
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SPECS = tuple('data/levels/' + name + '.json' for name in (
    'villa_living_wing', 'villa_service_runtime', 'villa_full_m1', 'villa_basement_m1'))
VIEWS = ('stand', 'crouch', 'close', 'reverse')
FIELDS = ('check_id', 'kind', 'floor', 'region', 'label', 'object_location', 'view',
          'status', 'severity', 'issue', 'repair_commit', 'evidence_commit', 'scene',
          'renderer', 'lighting', 'screenshot_or_log', 'retest_status')
STATUSES = {'not_checked', 'blocked', 'failed', 'passed'}
SCENE = 'res://scenes/dev/villa_exterior_m1.tscn'


def load_topology(root=ROOT):
    """Mirror the append-only definition merges, not the older blueprint."""
    docs = [(path, json.loads((root / path).read_text(encoding="utf-8"))) for path in SPECS]
    merged = {key: [] for key in ('rooms', 'portals', 'anchors', 'routes')}
    hashes = {}
    for path, doc in docs:
        hashes[path] = hashlib.sha256((root / path).read_bytes()).hexdigest()
        for key in merged:
            merged[key].extend(doc[key])
    for key, rows in merged.items():
        ids = [r['id'] for r in rows]
        if len(ids) != len(set(ids)):
            raise ValueError('duplicate ' + key + ' ids')
    rooms = {r['id']: r for r in merged['rooms']}
    anchors = {a['id']: a for a in merged['anchors']}
    # The B1 builder updates existing anchors after appending its definitions.
    for patch in docs[-1][1].get('anchor_updates', []):
        anchor = anchors.get(patch['id'])
        if anchor is None or anchor['position'] != patch['expected']:
            raise ValueError('anchor patch drift: ' + patch['id'])
        anchor['position'] = patch['position']
    for p in merged['portals']:
        if p['from'] not in rooms or p['to'] not in rooms:
            raise ValueError('unknown portal room: ' + p['id'])
    for route in merged['routes']:
        if route['from'] not in anchors or route['to'] not in anchors:
            raise ValueError('unknown route anchor: ' + route['id'])
    counts = (len(rooms), sum(p['kind'] == 'door' for p in merged['portals']), len(merged['routes']))
    if counts != (37, 30, 46):
        raise ValueError('topology contract changed: ' + repr(counts))
    return merged, hashes


def seed_rows(topology):
    rows = []
    rooms = {r['id']: r for r in topology['rooms']}

    def add(ident, kind, room, label, location, view):
        row = dict.fromkeys(FIELDS, '')
        row.update(check_id=ident, kind=kind, floor=room['floor'], region=room['id'],
                   label=label, object_location=location, view=view, status='not_checked',
                   scene=SCENE, retest_status='not_run')
        rows.append(row)

    for room in topology['rooms']:
        for view in VIEWS:
            add('region/' + room['id'] + '/' + view, 'region', room,
                room.get('label', room['id']), json.dumps(room['bounds']), view)
    for portal in topology['portals']:
        if portal['kind'] != 'door':
            continue
        for side in ('from', 'to'):
            room = rooms[portal[side]]
            for view in VIEWS:
                add('door/' + portal['id'] + '/' + side + '/' + view, 'door', room,
                    portal['id'], json.dumps({'start': portal['start'], 'end': portal['end']}),
                    side + ':' + view)
    for route in topology['routes']:
        for direction in ('forward', 'reverse'):
            source, dest = route['from'], route['to']
            if direction == 'reverse':
                source, dest = dest, source
            anchor = next(a for a in topology['anchors'] if a['id'] == source)
            room = rooms[anchor['room']]
            add('route/' + route['id'] + '/' + direction, 'route', room,
                route['id'], source + ' -> ' + dest, direction)
    return rows


def validate_rows(rows, expected):
    ids = [r['check_id'] for r in rows]
    if len(ids) != len(set(ids)) or set(ids) != {r['check_id'] for r in expected}:
        raise ValueError('missing, extra, or duplicate checks')
    for row, seed in zip(sorted(rows, key=lambda r: r['check_id']),
                         sorted(expected, key=lambda r: r['check_id'])):
        for key in ('kind', 'floor', 'region', 'label', 'object_location', 'view'):
            if row[key] != seed[key]:
                raise ValueError('coverage identity changed: ' + row['check_id'])
        if row['status'] not in STATUSES:
            raise ValueError('invalid status: ' + row['check_id'])
        if row['status'] == 'passed':
            required = ('evidence_commit', 'scene', 'renderer', 'lighting', 'screenshot_or_log')
            if any(not row.get(k, '').strip() for k in required):
                raise ValueError('passed without evidence: ' + row['check_id'])
            if row['severity'] not in ('', 'none') or row['retest_status'] != 'passed':
                raise ValueError('unresolved issue/retest on passed row: ' + row['check_id'])
        if row['status'] in ('failed', 'blocked') and not row.get('issue', '').strip():
            raise ValueError('failed/blocked without issue: ' + row['check_id'])
    return Counter(row['status'] for row in rows)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('action', choices=('seed', 'check'))
    ap.add_argument('--output', type=Path, default=ROOT / 'docs/qa/villa-round1/inspection-matrix.csv')
    args = ap.parse_args(argv)
    topology, hashes = load_topology()
    expected = seed_rows(topology)
    if args.action == 'seed':
        args.output.parent.mkdir(parents=True, exist_ok=True)
        with args.output.open('x', newline='', encoding='utf-8') as f:
            writer = csv.DictWriter(f, fieldnames=FIELDS)
            writer.writeheader()
            writer.writerows(expected)
        args.output.with_suffix('.sources.json').write_text(json.dumps(hashes, indent=2) + '\n')
        print(f'Seeded {len(expected)} NOT-CHECKED rows; no acceptance claimed.')
        return 0
    with args.output.open(newline='', encoding='utf-8') as f:
        rows = list(csv.DictReader(f))
    if json.loads(args.output.with_suffix('.sources.json').read_text(encoding="utf-8")) != hashes:
        raise ValueError('source specs changed; review and migrate ledger, never silently reseed')
    counts = validate_rows(rows, expected)
    print(json.dumps(dict(counts), sort_keys=True))
    if counts['passed'] != len(expected):
        print('INCOMPLETE: required engine/visual checks remain; this is NOT an acceptance pass.')
        return 1
    print('Ledger is filled; manual evidence review and all other plan gates still required.')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
