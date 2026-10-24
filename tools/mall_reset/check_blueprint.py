"""Narrow offline mall blueprint checks, NOT LevelDefinition/Godot acceptance."""
import json
from collections import deque
from itertools import combinations
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT = ROOT / 'data/levels/mall_reset_1f_blueprint.json'


def reachable(data, origin, goal, blocked=()):
    adjacency = {r['id']: [] for r in data['rooms']}
    for p in data['portals']:
        if p['id'] in blocked:
            continue
        adjacency[p['from']].append(p['to'])
        if p['bidirectional']:
            adjacency[p['to']].append(p['from'])
    queue, seen = deque([origin]), {origin}
    while queue:
        current = queue.popleft()
        if current == goal:
            return True
        for nxt in adjacency[current]:
            if nxt not in seen:
                seen.add(nxt)
                queue.append(nxt)
    return False


def check(data):
    """Valid-shaped authoring JSON expected; malformed JSON/types may raise."""
    errors = []
    for key in ('floors', 'rooms', 'portals', 'anchors', 'routes'):
        ids = [row['id'] for row in data[key]]
        if len(ids) != len(set(ids)):
            errors.append('duplicate:' + key)
    if errors:
        return errors
    floors = {f['id']: f['elevation'] for f in data['floors']}
    rooms = {r['id']: r for r in data['rooms']}
    anchors = {a['id']: a for a in data['anchors']}
    def inside(point, room):
        x, y, z = point
        a, b, c, d = room['bounds']
        return a <= x <= b and c <= z <= d and abs(y - floors[room['floor']]) <= .2
    for room in rooms.values():
        a, b, c, d = room['bounds']
        if a >= b or c >= d or room['floor'] not in floors:
            errors.append('room:' + room['id'])
    if errors:
        return errors
    for a, b in combinations(rooms.values(), 2):
        x, y = a['bounds'], b['bounds']
        if a['floor'] == b['floor'] and min(x[1], y[1]) > max(x[0], y[0]) and min(x[3], y[3]) > max(x[2], y[2]):
            errors.append('overlap:' + a['id'] + '/' + b['id'])
    for p in data['portals']:
        if p['from'] not in rooms or p['to'] not in rooms or p['from'] == p['to']:
            errors.append('reference:' + p['id'])
            continue
        if not inside(p['start'], rooms[p['from']]) or not inside(p['end'], rooms[p['to']]):
            errors.append('endpoint:' + p['id'])
        if p['width'] <= data['profile']['radius'] * 2 or p['height'] < data['profile']['height']:
            errors.append('clearance:' + p['id'])
    for a in anchors.values():
        if a['room'] not in rooms or not inside(a['position'], rooms[a['room']]):
            errors.append('anchor:' + a['id'])
    if errors:
        return errors
    origin = data['rooms'][0]['id']
    for room in rooms:
        if not reachable(data, origin, room):
            errors.append('disconnected:' + room)
    for route in data['routes']:
        if route['from'] not in anchors or route['to'] not in anchors:
            errors.append('route_reference:' + route['id'])
        elif not reachable(data, anchors[route['from']]['room'], anchors[route['to']]['room']):
            errors.append('route:' + route['id'])
    return errors


if __name__ == '__main__':
    import sys
    data = json.loads(Path(sys.argv[1] if len(sys.argv) > 1 else DEFAULT).read_text(encoding="utf-8"))
    errors = check(data)
    print(json.dumps({'offline_errors': errors, 'rooms': len(data['rooms']), 'portals': len(data['portals']), 'physical_acceptance': 'not_assessed', 'godot_contract': 'not_run'}, ensure_ascii=False))
    raise SystemExit(bool(errors))
