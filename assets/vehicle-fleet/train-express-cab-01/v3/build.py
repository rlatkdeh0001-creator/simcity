"""Blender: inlay one wraparound windscreen into the existing v2 triangulated skin.
Nothing is raised above the nose. New points are only intersections on original faces.
"""
import json
from collections import defaultdict
from mathutils import Vector
from pathlib import Path
import bpy

OUT=Path(__file__).resolve().parent
V2=OUT.parent/'v2'
LOW,HIGH=.83,2.36  # from the nose tip, along +Y; centre shoulder starts at 2.42
HALF=2.75

def cut(poly,fn):
    """Split a convex polygon into inside/outside without moving a source vertex."""
    a,b=[],[]
    for p,q in zip(poly,poly[1:]+poly[:1]):
        u,v=fn(p),fn(q)
        if u>=-1e-8:a.append(p)
        if u<=1e-8:b.append(p)
        if u*v<0 and abs(u)>1e-8 and abs(v)>1e-8:
            r=p.lerp(q,u/(u-v));a.append(r);b.append(r)
    return a,b


def build():
    for f in ['vehicle.glb','vehicle.blend','spec.json']:
        if (OUT/f).exists():raise FileExistsError(OUT/f)
    bpy.ops.wm.open_mainfile(filepath=str(V2/'vehicle.blend'),use_scripts=False)
    ob=bpy.data.objects[OUT.parent.name];src=ob.data;src.calc_loop_triangles()
    mats=list(src.materials);slots={m.name:i for i,m in enumerate(mats)}
    pts=[v.co.copy() for v in src.vertices];n_old=len(pts)
    key=lambda v:tuple(round(c,6) for c in v)
    look={key(p):i for i,p in enumerate(pts)}
    faces=[];indices=[];pane=[];tris=defaultdict(list)
    for t in src.loop_triangles:tris[t.polygon_index].append(tuple(t.vertices))
    def add(poly,slot,glass=False):
        ids=[]
        for p in poly:
            k=key(p)
            if k not in look:look[k]=len(pts);pts.append(p.copy())
            j=look[k]
            if j not in ids:ids.append(j)
        if len(ids)<3:return
        if glass:pane.append(len(faces))
        faces.append(ids);indices.append(slot)
    def s(p):return p.y+HALF
    # The lower side cut is one straight reveal, not zigzags from selecting
    # successive facet columns. The upper corners meet a 60 mm cab A-pillar.
    planes=[lambda p:s(p)-LOW,lambda p:HIGH-s(p),lambda p:p.z-(1.66+.55*(s(p)-LOW))]
    for f in src.polygons:
        verts=[pts[i] for i in f.vertices];ds=[s(p) for p in verts];mid=sum(ds)/len(ds);slot=f.material_index;name=mats[slot].name
        if name not in ('roof','shell','glass') or min(ds)>2.41999 or max(ds)<LOW or max(p.z for p in verts)<1.65:
            faces.append(list(f.vertices));indices.append(slot);continue
        if name=='glass' and mid<2.42:
            # Original centre roof strip, or the two lead-in segments of the side ribbon.
            slot=slots['roof' if f.normal.z>.35 else 'shell']
        for tri in tris[f.index]:
            poly=[pts[j] for j in tri]
            for plane in planes:
                if not poly:break
                if all(plane(p)>=-1e-7 for p in poly):continue
                if all(plane(p)<=1e-7 for p in poly):add(poly,slot);poly=[];break
                poly,off=cut(poly,plane);add(off,slot)
            if poly:add(poly,slots['glass'],True)
    mesh=bpy.data.meshes.new('ExpressCabSingleScreen');mesh.from_pydata(pts,[],faces);mesh.update()
    for m in mats:mesh.materials.append(m)
    for f,idx in zip(mesh.polygons,indices):f.material_index=idx
    # Use continuous glass normals across the formed sheet. No extra glass layer,
    # centre mullion, tint or material change. Keep the approved body shading.
    pg=set(pane);normals=[(0,0,0)]*len(mesh.loops)
    for i in pane:
        f=mesh.polygons[i];f.use_smooth=True
        for li in f.loop_indices:
            p=pts[mesh.loops[li].vertex_index]
            # An optically shallow transverse bow: a hard shoulder reflection
            # across the middle would read as a mullion at sprite scale.
            normals[li]=tuple(Vector((.10*p.x/1.5,-.65,.76)).normalized())
    mesh.normals_split_custom_set(normals);mesh.update();mesh.calc_loop_triangles();ob.data=mesh
    # One face-connected pane, including its two returned side edges.
    e2f=defaultdict(list)
    for i in pane:
        for e in mesh.polygons[i].edge_keys:e2f[e].append(i)
    todo=[pane[0]];seen=set(todo)
    while todo:
        for edge in mesh.polygons[todo.pop()].edge_keys:
            for i in e2f[edge]:
                if i not in seen:seen.add(i);todo.append(i)
    assert seen==pg,(len(seen),len(pg))
    glasspts=[pts[j] for i in pane for j in faces[i]]
    lo=max(p.z for p in glasspts if abs(s(p)-LOW)<1e-5);hi=max(p.z for p in glasspts if abs(s(p)-HIGH)<1e-5)
    ext=lambda ps:round(max(p.x for p in ps)-min(p.x for p in ps),4)
    widths=[ext([p for p in glasspts if abs(s(p)-v)<1e-5]) for v in (LOW,HIGH)]
    crown={}
    for p in glasspts:
        if abs(p.x)<.00001:crown[round(s(p),5)]=max(crown.get(round(s(p),5),0),p.z)
    from math import hypot
    ks=sorted(crown);length=sum(hypot(b-a,crown[b]-crown[a]) for a,b in zip(ks,ks[1:]));assert abs(ks[0]-LOW)<1e-5 and abs(ks[-1]-HIGH)<1e-5
    assert all((mesh.vertices[i].co-src.vertices[i].co).length<1e-7 for i in range(n_old)) and all(indices[i]==slots['glass'] for i in pane)
    spec=json.loads((V2/'spec.json').read_text(encoding='utf8'));prefix='assets/vehicle-fleet/'+OUT.parent.name+'/v3/'
    spec.update(revision=3,triangles=len(mesh.loop_triangles),source=prefix+'vehicle.blend',source_glb=prefix+'vehicle.glb',source_preview=prefix+'preview.png',reproduce='blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P '+prefix+'build.py',
        windscreen=dict(panes=1,material='glass',centreline_length_m=round(length,4),bottom_top_width_m=widths,tip_to_bottom_top_m=[LOW,HIGH],rail_to_bottom_top_centre_m=[round(lo,4),round(hi,4)],shape='single flush formed sheet; continuous, no centre post'))
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'vehicle.blend'),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/'vehicle.glb'),export_format='GLB',export_animations=False,export_lights=False,export_cameras=False)
    (OUT/'spec.json').write_text(json.dumps(spec,ensure_ascii=False,indent=2)+'\n',encoding='utf8');print('V3',spec['triangles'],spec['windscreen'],'original vertices unchanged',n_old)

if __name__=='__main__':build()
