"""Independent evaluated-mesh gate for the isolated standing contact slice.
All measurements are metres in Blender Z-up world space, not controller positions.
"""
import bpy, math
PENETRATION_M = .001
SUPPORT_GAP_M = .002
SUPPORT_DRIFT_M = .002
FRAME_JUMP_M = .020
SEAM_M = .006

def regions(obj):
    groups = {g.index: g.name for g in obj.vertex_groups}
    feet = {}; supports = {}
    for side in ('L', 'R'):
        feet[side] = [v.index for v in obj.data.vertices if v.co.z < .24 and
            sum(g.weight for g in v.groups if groups[g.group].endswith('.'+side)
                and groups[g.group].startswith(('foot', 'toe', 'lowerleg'))) > .99]
        # Actual flat bottom vertices, before pose; excludes bevel sidewall.
        supports[side] = [i for i in feet[side] if obj.data.vertices[i].co.z <= .00201]
        if len(feet[side]) < 400 or len(supports[side]) < 10:
            raise RuntimeError('Footwear/support geometry missing: '+side)
    return feet, supports

def evaluated(obj, ids):
    dg = bpy.context.evaluated_depsgraph_get(); ev = obj.evaluated_get(dg); mesh = ev.to_mesh()
    try:
        if len(mesh.vertices) != len(obj.data.vertices):
            raise RuntimeError('Contact gate requires topology-preserving evaluated skin')
        return {i: ev.matrix_world @ mesh.vertices[i].co for i in ids}
    finally:
        ev.to_mesh_clear()

def sample(arm, frames, perturb=None):
    obj = bpy.data.objects['Equipment_BoneBound']; feet, supports = regions(obj)
    ids = sorted(set(sum(feet.values(), []))); rows = []; origin = None; previous = None
    for frame in frames:
        bpy.context.scene.frame_set(math.floor(frame), subframe=frame % 1)
        arm.update_tag(); bpy.context.view_layer.update()
        if perturb: perturb(arm, frame)
        pos = evaluated(obj, ids)
        if origin is None: origin = {i: v.copy() for i, v in pos.items()}
        row = {'frame': frame, 'feet': {}, 'maximum_vertex_step_m':
            max((pos[i]-previous[i]).length for i in ids) if previous else 0.}
        for side in feet:
            row['feet'][side] = {
                'minimum_footwear_height_m': min(pos[i].z for i in feet[side]),
                'maximum_support_height_m': max(pos[i].z for i in supports[side]),
                'maximum_support_horizontal_drift_m': max(
                    math.hypot(pos[i].x-origin[i].x, pos[i].y-origin[i].y) for i in supports[side])}
        row['maximum_leg_seam_m'] = max((arm.pose.bones['lowerleg02.'+s].tail-
            arm.pose.bones['foot.'+s].head).length for s in ('L','R'))
        row['pelvis'] = list(arm.pose.bones['pelvis'].head)
        rows.append(row); previous = pos
    metrics = {
        'minimum_footwear_height_m': min(v['minimum_footwear_height_m'] for r in rows for v in r['feet'].values()),
        'maximum_support_gap_m': max(v['maximum_support_height_m'] for r in rows for v in r['feet'].values()),
        'maximum_support_horizontal_drift_m': max(v['maximum_support_horizontal_drift_m'] for r in rows for v in r['feet'].values()),
        'maximum_vertex_step_m': max(r['maximum_vertex_step_m'] for r in rows),
        'maximum_leg_seam_m': max(r['maximum_leg_seam_m'] for r in rows)}
    failures = []
    for key, maximum in [('minimum_footwear_height_m', PENETRATION_M),
                         ('maximum_support_gap_m', SUPPORT_GAP_M),
                         ('maximum_support_horizontal_drift_m', SUPPORT_DRIFT_M),
                         ('maximum_vertex_step_m', FRAME_JUMP_M), ('maximum_leg_seam_m', SEAM_M)]:
        value = -metrics[key] if key == 'minimum_footwear_height_m' else metrics[key]
        if value > maximum: failures.append(key)
    return {'samples': len(rows), 'footwear_vertex_counts': {s:len(v) for s,v in feet.items()},
        'support_vertex_counts': {s:len(v) for s,v in supports.items()},
        'thresholds_m': {'penetration': PENETRATION_M, 'gap': SUPPORT_GAP_M,
            'drift': SUPPORT_DRIFT_M, 'step': FRAME_JUMP_M, 'seam': SEAM_M},
        'metrics': metrics, 'failures': failures, 'rows': rows}
