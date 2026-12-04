"""Export only P6 runtime derivatives from the eight delivered Blender scenes.
Run with Blender --background --factory-startup --disable-autoexec --python-exit-code 1 -P tools/export_lodging.py.
Do not run lodging_studio or any source build.py: they save original files.
"""
# pyright: reportMissingImports=false
import json
from pathlib import Path

import bpy
from mathutils import Matrix

ROOT = Path(__file__).resolve().parents[1]
MODELS = ROOT / 'cities_do/assets/buildings/models'
IDS = ('small-2x2-inn-01', 'small-2x2-motel-01', 'medium-2x2-motel-02',
       'small-4x4-motel-03', 'medium-4x4-motel-04', 'medium-4x4-hotel-01',
       'large-4x4-hotel-02', 'large-8x8-hotel-03')


def export(ident):
    source = ROOT / 'assets/commercial-growth' / ident
    meta = json.loads((source / 'metadata.json').read_text(encoding='utf-8'))
    assert meta['id'] == ident and meta['lodging'] and meta['front_blender'] == '-Y'
    bpy.ops.wm.open_mainfile(filepath=str(source / (ident + '.blend')), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    nodes = [o for o in scene.objects if o.type in ('MESH', 'EMPTY')]
    assert scene.objects.get('RoadFront_BlenderMinusY') in nodes
    assert any(o.name.startswith('Lettering') and o.type == 'MESH' for o in nodes)
    # The game uses bottom-of-plinth zero for directional building GLBs. Apply
    # this pure translation once per root; the source canvas anchor is unchanged.
    dz = -meta['vertex_bounds_m'][0][2]
    bpy.ops.object.select_all(action='DESELECT')
    for obj in nodes:
        if obj.parent is None:
            obj.matrix_world = Matrix.Translation((0, 0, dz)) @ obj.matrix_world
        obj.select_set(True)
    MODELS.mkdir(parents=True, exist_ok=True)
    model = MODELS / (ident + '.glb')
    result = bpy.ops.export_scene.gltf(filepath=str(model), export_format='GLB', use_selection=True,
                                        export_yup=True, export_cameras=False, export_lights=False, export_animations=False)
    assert 'FINISHED' in result and model.is_file()
    texture = MODELS.parent / (ident + '.png')
    texture.write_bytes((source / 'building.png').read_bytes())
    density = meta['density']
    def resource(p): return 'res://' + p.relative_to(ROOT / 'cities_do').as_posix()
    return {'id': ident, 'name': meta['name'], 'zone': 'commercial', 'category': meta['category'],
            'category_name': {'small':'소형', 'medium':'중형', 'large':'대형'}[density] + ' 숙박 상업',
            'density': density, 'footprint': meta['footprint_cells'], 'storeys': meta['occupied_storeys'],
            'min_level': {'small':1, 'medium':3, 'large':5}[density], 'max_level': {'small':2, 'medium':4, 'large':5}[density],
            'lodging': True, 'lodging_type': meta['lodging_type'], 'growth_enabled': False,
            'model': resource(model), 'texture': resource(texture), 'image_size': meta['image_size'], 'anchor_px': meta['anchor_px'],
            'lot_width_px': meta['lot_corners_px'][2][0] - meta['lot_corners_px'][0][0], 'front_axis': [0, 1],
            'height_m': meta['measured_dimensions_m'][2], 'source': (source / (ident + '.blend')).relative_to(ROOT).as_posix()}


if __name__ == '__main__':
    entries = [export(ident) for ident in IDS]
    path = MODELS.parent / 'lodging.json'
    path.write_text(json.dumps({'buildings': entries}, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
