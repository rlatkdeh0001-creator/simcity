"""Blender 4.3.2 -b --factory-startup --disable-autoexec --python-exit-code 1 -P build.py
Bake only a local origin shift into the approved mesh. Do not run the concept generator.
After building both units, see review.gd to regenerate the three source previews.
"""
import json
from pathlib import Path

import bpy
from mathutils import Matrix

HERE = Path(__file__).resolve().parent
CAB = 'train-express-cab-01'
CAR = 'train-express-car-01'


def build(out):
    out = Path(out)
    assert out.name in (CAB, CAR)
    cab = out.name == CAB
    root = out.parents[2]
    concept = root / 'assets/rail-concepts/express-six'
    src = f'assets/vehicle-fleet/{out.name}'
    for name in ('vehicle.blend', 'vehicle.glb', 'spec.json'):
        if (out / name).exists():
            raise FileExistsError(out / name)
    blueprint = json.loads((concept / 'spec.json').read_text(encoding='utf8'))
    index, part = (0, 'Cab_01') if cab else (1, 'Coach_02')
    length = blueprint['car_pitch_m'][index]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    with bpy.data.libraries.load(str(concept / 'concept.blend'), link=False) as (available, chosen):
        assert part in available.objects
        chosen.objects = [part]
    obj = bpy.data.objects[part]
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.update()
    mesh = obj.data
    pts = [obj.matrix_world @ v.co for v in mesh.vertices]
    lo, hi = min(v.y for v in pts), max(v.y for v in pts)
    assert abs(hi - lo - length) < 1e-5
    # Apply in the mesh: both object and exported root stay model-local identity.
    mesh.transform(Matrix.Translation((0, -(lo+hi)/2, 0)) @ obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    obj.name = out.name
    mesh.name = 'ExpressCab' if cab else 'ExpressCoach'
    mesh.update(); mesh.calc_loop_triangles(); tris = len(mesh.loop_triangles)
    assert tris == blueprint['triangles_per_car'][index]
    xyz = list(zip(*(v.co for v in mesh.vertices)))
    for axis, a, b in zip(xyz, (-1.5, -length/2, 0), (1.5, length/2, 3.4)):
        assert abs(min(axis)-a)<1e-5 and abs(max(axis)-b)<1e-5
    # Identify the full-width bodyshell end, not the end of the gangway.
    half = length/2
    flank = [v.co.y for v in mesh.vertices if abs(v.co.x)>1.49]
    anchor = round(max(flank), 4)
    if not cab: assert abs(min(flank)+anchor)<1e-5
    collar = round(half-anchor, 4)
    assert abs(collar-.095)<1e-5
    signs = [1] if cab else [-1,1]
    anchors = [[0,s*anchor,1.0] for s in signs]
    contacts = [[0,s*half,1.0] for s in signs]
    for s,a,h in zip(signs,anchors,contacts):
        for typ,point in [('Anchor',a),('Contact',h)]:
            n=bpy.data.objects.new('Coupler'+typ+('Front' if s<0 else 'Rear'),None)
            bpy.context.collection.objects.link(n);n.parent=obj;n.location=point;n.empty_display_size=.10
    sc=bpy.context.scene;sc.unit_settings.system='METRIC';sc.unit_settings.scale_length=1
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'vehicle.blend'), compress=True)
    bpy.ops.export_scene.gltf(filepath=str(out/'vehicle.glb'),export_format='GLB',export_animations=False,export_cameras=False,export_lights=False)
    spec=dict(id=out.name,name=('급행열차 운전실차' if cab else '급행열차 객차'),category=('rail_locomotive' if cab else 'rail_passenger'),style='express_six',
              status='approved_for_registration',simulation_enabled=False,body_length_m=round(length-len(signs)*collar,4),overall_length_m=length,length_m=length,width_m=3.0,height_m=3.4,
              measured_dimensions_lwh_m=[length,3,3.4],triangles=tris,gauge_m=1.435,rail_top_z_m=0,coupler_height_m=1.0,
              coupler_anchors_blender=anchors,coupler_contact_heads_blender=contacts,coupled_body_gap_m=round(2*collar,4),
              coupled_contact_gap_m=0,contact_faces=['rear'] if cab else ['front','rear'],
              frame_blender=dict(forward='-Y',left='+X',up='+Z'),frame_gltf=dict(forward='+Z',left='+X',up='+Y'),
              origin='vehicle length/width centre at rail top; identity object transform',pantograph_count=0,
              pantograph='None in the approved express-six exterior. Legacy train-loco-01/v3 has one recessed unit; train-passenger-01/v3 has none.',
              source=src+'/vehicle.blend',source_glb=src+'/vehicle.glb',source_preview=src+'/preview.png',
              model=f'res://assets/vehicles/{out.name}.glb',preview=f'res://assets/vehicles/sprites/{out.name}/045.png',
              render=dict(resolution=[430,245],camera_elevation_deg=30,angles_deg=list(range(0,360,45))),
              delivery_scope='Source GLB and preview supplied locally. res:// model and sprite paths are registration targets only; not produced in the game.',
              reproduce='blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P '+src+'/build.py')
    if cab:
        spec.update(nose_length_m=blueprint['nose_m'],nose_tip_blender_y_m=-half,nose_end='front/-Y, no contact head',coupling_end='rear/+Y only',trailing_cab_rotation_deg=180)
    (out/'spec.json').write_text(json.dumps(spec,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
    print(out.name,'length',length,'tris',tris,'anchors',anchors,'contact heads',contacts)


if __name__=='__main__':
    build(HERE)
