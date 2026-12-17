"""Blender 4.3+: register a hand-made vehicle .blend as a game vehicle.

blender -b --factory-startup -t 2 <source.blend> -P tools/register_user_vehicle.py -- --id ambulance-01 --name 구급차 --style ambulance

Keeps the user's geometry untouched: saves an uncompressed copy under assets/vehicle-fleet/<id>/,
exports cities_do/assets/vehicles/<id>.glb and renders the 8-direction sprites with the same
camera as tools/build_vehicle_fleet.py, then upserts catalog.json and render_manifest.json.
"""
import argparse
import json
from pathlib import Path
import sys

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import build_vehicle_fleet as F  # noqa: E402  (main() only runs as __main__)


def envelope(skip_words=('Mirror',)):
    """World bbox of visible meshes; mirrors excluded like the fleet's nominal body envelope."""
    lo = Vector((1e9,) * 3); hi = Vector((-1e9,) * 3); full_lo = lo.copy(); full_hi = hi.copy()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for ob in bpy.context.scene.objects:
        if ob.type != 'MESH' or ob.hide_render:
            continue
        mesh = ob.evaluated_get(depsgraph).to_mesh()
        for v in mesh.vertices:
            w = ob.matrix_world @ v.co
            full_lo = Vector(map(min, full_lo, w)); full_hi = Vector(map(max, full_hi, w))
            if not any(s in ob.name for s in skip_words):
                lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
        ob.evaluated_get(depsgraph).to_mesh_clear()
    return lo, hi, full_lo, full_hi


def upsert(path, key, entry):
    doc = json.loads(path.read_text(encoding='utf-8'))
    rows = [e for e in doc[key] if e['id'] != entry['id']]
    index = next((i for i, e in enumerate(doc[key]) if e['id'] == entry['id']), None)
    rows.insert(len(rows) if index is None else index, entry)
    doc[key] = rows
    F.write_json(path, doc)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--id', required=True); parser.add_argument('--name', required=True)
    parser.add_argument('--style', required=True); parser.add_argument('--no-render', action='store_true')
    args = parser.parse_args(sys.argv[sys.argv.index('--') + 1:])
    scene = bpy.context.scene
    # The source's own preview camera/light would leak into the export and the sprite lighting.
    for ob in [o for o in scene.objects if o.type in ('CAMERA', 'LIGHT')]:
        bpy.data.objects.remove(ob, do_unlink=True)
    lo, hi, full_lo, full_hi = envelope()
    if abs(full_lo.z) > 0.02:
        raise SystemExit(f'vehicle must sit on z=0, min z is {full_lo.z:.3f}')
    L, W, H = (round(v, 2) for v in (hi.y - lo.y, hi.x - lo.x, full_hi.z))
    roots = [o for o in scene.objects if o.parent is None and o.type == 'EMPTY']
    if roots:
        roots[0]['asset_id'] = args.id; roots[0]['forwardGltf'] = [0., 0., 1.]; roots[0]['units'] = 'metres'
    F.C.update()
    triangles = F.C.tri_count(list(scene.objects))
    spec = {'id': args.id, 'name': args.name, 'category': 'service', 'style': args.style,
            'length_m': L, 'width_m': W, 'height_m': H,
            'dimensions_source': 'user-made model; nominal body envelope excludes mirrors',
            'frame_blender': {'forward': '-Y', 'left': '+X', 'up': '+Z'},
            'frame_gltf': {'forward': '+Z', 'left': '+X', 'up': '+Y'},
            'triangles': triangles, 'driver_side': 'left',
            'reconstruction': 'user-made 2026-12-17 service asset, geometry unchanged',
            'not_validated': ['reference IoU', 'door opening', 'crash deformation', 'traffic AI', 'large-fleet performance']}
    source = ROOT / 'assets/vehicle-fleet' / args.id; source.mkdir(parents=True, exist_ok=True)
    F.write_json(source / 'spec.json', spec)
    bpy.ops.wm.save_as_mainfile(filepath=str(source / 'vehicle.blend'), compress=False, copy=True)
    game = ROOT / 'cities_do/assets/vehicles'
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=str(game / (args.id + '.glb')), export_format='GLB', export_extras=True,
                              export_yup=True, export_animations=False)
    upsert(game / 'catalog.json', 'vehicles', {**spec, 'model': 'res://assets/vehicles/' + args.id + '.glb'})
    if not args.no_render:
        ppm = F.render_views(game / 'sprites' / args.id, L, W, H)
        upsert(game / 'render_manifest.json', 'vehicles',
               {'id': args.id, 'pixels_per_metre': ppm, 'angles_deg': list(range(0, 360, 45))})
    print('USER_VEHICLE_REGISTERED', json.dumps({'id': args.id, 'L': L, 'W': W, 'H': H, 'tris': triangles,
                                                 'full_width': round(full_hi.x - full_lo.x, 3)}), flush=True)


if __name__ == '__main__':
    main()
