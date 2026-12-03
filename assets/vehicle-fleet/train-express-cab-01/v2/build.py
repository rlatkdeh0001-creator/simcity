"""Blender 4.3.2: derive the cab nose from the 2f557e0 vehicle, never save its source."""
import json
from pathlib import Path
import bpy

OUT = Path(__file__).resolve().parent
BASE = OUT.parent
# Distance from nose, half breadth, underside, crown, all in metres.
OLD = [(0,.10,.84,.96),(.26,.49,.78,1.08),(.68,.86,.70,1.28),(1.15,1.14,.57,1.59),
       (1.67,1.31,.48,2.09),(2.22,1.45,.45,2.93),(2.60,1.50,.45,3.40)]
LENGTH = 2.42
# The inclined crown meets a short vertical front face immediately, not a shelf.
# Round its plan corners and soften only the junction with the horizontal roof.
NEW = [(0,.65,.79,1.36),(.242,.86,.70,1.57),(.633,1.10,.58,1.91),
       (1.070,1.26,.49,2.29),(1.554,1.40,.45,2.71),(2.066,1.48,.45,3.15),
       (2.234,1.495,.45,3.30),(LENGTH,1.50,.45,3.40)]


def interp(table,s):
    for a,b in zip(table,table[1:]):
        if s<=b[0]:
            t=max(0,(s-a[0])/(b[0]-a[0]));return tuple(u+(v-u)*t for u,v in zip(a[1:],b[1:]))
    return table[-1][1:]


def build():
    for name in ('vehicle.blend','vehicle.glb','spec.json'):
        if (OUT/name).exists():raise FileExistsError(OUT/name)
    bpy.ops.wm.open_mainfile(filepath=str(BASE/'vehicle.blend'),use_scripts=False)
    obj=bpy.data.objects[BASE.name];mesh=obj.data;spec=json.loads((BASE/'spec.json').read_text(encoding='utf8'))
    half=spec['length_m']/2
    # The wheels overlap the longitudinal nose interval. Select the connected hull
    # and its two headlamps, *not* every vertex below a common Y cut.
    near=[v.index for v in mesh.vertices if abs(v.co.y+half)<1e-5]
    graph=[[] for _ in mesh.vertices]
    for edge in mesh.edges:
        a,b=edge.vertices;graph[a].append(b);graph[b].append(a)
    hull=set(near);stack=list(near)
    while stack:
        for i in graph[stack.pop()]:
            if i not in hull:hull.add(i);stack.append(i)
    lamps={i for f in mesh.polygons if mesh.materials[f.material_index].name=='lamp' for i in f.vertices}
    old_top=max(mesh.vertices[i].co.z for i in near);assert abs(old_top-.96)<1e-5
    for i in hull|lamps:
        v=mesh.vertices[i];x,y,z=v.co;s=round(y+half,5)
        if s>OLD[-1][0]:continue
        w0,lo0,hi0=interp(OLD,s);distance=s*LENGTH/OLD[-1][0];w,lo,hi=interp(NEW,distance)
        dx=(.015 if x>0 else -.015) if i in lamps else 0.
        v.co=((x-dx)*w/w0+dx,distance-half,lo+(z-lo0)*(hi-lo)/(hi0-lo0))
    mesh.update();mesh.calc_loop_triangles()
    # Measure the finished crown at every projected hull station. Disallow the
    # original shallow lead-in or the former steep windscreen ramp.
    crown={}
    for i in hull:
        v=mesh.vertices[i].co;d=round(v.y+half,5)
        if d<=LENGTH:crown[d]=max(crown.get(d,-1),v.z)
    stations=sorted(crown);assert stations[0]==0 and stations[-1]==LENGTH
    slopes=[(crown[b]-crown[a])/(b-a) for a,b in zip(stations,stations[1:])]
    assert min(slopes)>.5 and max(slopes)<.91 and abs(crown[0]-1.36)<.00001
    assert len(mesh.loop_triangles)==spec['triangles'] and abs(crown[LENGTH]-3.4)<1e-5
    xyz=list(zip(*(v.co for v in mesh.vertices)))
    assert all(abs(min(axis)-lo)<1e-5 and abs(max(axis)-hi)<1e-5 for axis,lo,hi in zip(xyz,[-1.5,-half,0],[1.5,half,3.4]))
    assert abs(bpy.data.objects['CouplerContactRear'].location.y-2.75)<1e-5 and abs(bpy.data.objects['CouplerAnchorRear'].location.y-2.655)<1e-5
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'vehicle.blend'),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/'vehicle.glb'),export_format='GLB',export_animations=False,export_cameras=False,export_lights=False)
    prefix='assets/vehicle-fleet/'+BASE.name+'/v2/'
    spec.update(revision=2,nose_length_m=LENGTH,nose_tip_top_z_m=round(crown[0],3),nose_tip_bottom_z_m=round(min(mesh.vertices[i].co.z for i in near),3),
                source=prefix+'vehicle.blend',source_glb=prefix+'vehicle.glb',source_preview=prefix+'preview.png',reproduce='blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P '+prefix+'build.py')
    (OUT/'spec.json').write_text(json.dumps(spec,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
    print('NOSE LENGTH / TIP TOP z:',OLD[-1][0],old_top,'->',LENGTH,crown[0],'SLOPES',slopes,'TRIANGLES',len(mesh.loop_triangles))

if __name__=='__main__':build()
