"""Build a 30 m bidirectional express study. Run `python build.py` in an empty output revision."""
import json
import math
import os
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
COLORS = dict(shell='e7e6da', roof='cdd8d2', skirt='34676d', pin='d89957', glass='263e4b',
              glass2='436271', rubber='343c41', wheel='545f63', frame='a1b0a9', lamp='fff1af')
# One clockwise half-section, bottom centre to roof centre. Faces carry the
# livery, so the window ribbon follows the actual profile without overlays.
SECTION = [(0, .45), (.76, .45), (.90, .64), (.96, 1.05), (.985, 1.16),
           (1, 1.23), (1, 1.91), (1, 2.67), (.984, 2.85), (.95, 3.03),
           (.87, 3.19), (.70, 3.32), (.42, 3.39), (0, 3.40)]
FINISH = ['rubber', 'skirt', 'skirt', 'skirt', 'pin', 'shell', 'glass', 'shell', 'shell', 'roof', 'roof', 'roof', 'roof']
# axial station, half-width, underside, crown; full profile at 47.3% of the cab length
NOSE = [(0,.10,.84,.96),(.26,.49,.78,1.08),(.68,.86,.70,1.28),
        (1.15,1.14,.57,1.59),(1.67,1.31,.48,2.09),(2.22,1.45,.45,2.93),(2.60,1.5,.45,3.40)]
LENGTHS = [5.5, 4.75, 4.75, 4.75, 4.75, 5.5]


class Car:
    def __init__(self, start, length, reverse):
        self.start, self.length, self.reverse = start, length, reverse
        self.vertices, self.faces, self.slots = [], [], []

    def vertex(self, x, s, z):
        self.vertices.append((x, self.start + (self.length-s if self.reverse else s), z))
        return len(self.vertices)-1

    def face(self, ids, mat):
        self.faces.append(ids); self.slots.append(mat)

    def tube(self, sections, mats, cap='rubber'):
        n = len(sections[0]); self.face(sections[0][::-1], cap)
        for k,(a,b) in enumerate(zip(sections, sections[1:])):
            for j in range(n):
                self.face([a[j],a[(j+1)%n],b[(j+1)%n],b[j]], mats(k,j))
        self.face(sections[-1], cap)

    def profile(self, s, cab):
        if cab and s < 2.6:
            for a,b in zip(NOSE,NOSE[1:]):
                if s <= b[0]:
                    t=(s-a[0])/(b[0]-a[0]);return [a[i]+(b[i]-a[i])*t for i in (1,2,3)]
        return 1.5,.45,3.4

    def surface(self, s, cab, q, z):
        w,lo,hi=self.profile(s,cab)
        return w*q,s,lo+(z-.45)*(hi-lo)/2.95

    def shell(self,cab):
        length=self.length; lo=0 if cab else .095; hi=length-.095
        pillar=[2.96,3.02,4.03,4.09] if cab else [.62,.68,1.65,1.71,2.64,2.70,3.63,3.69]
        door=(length-.94,length-.30)
        ss=sorted(set([lo,hi,*pillar,*door]+([s[0] for s in NOSE]+[2.40] if cab else [])))
        sec=SECTION+[(-q,z) for q,z in SECTION[-2:0:-1]]
        def mat(k,j):
            j=min(j,len(sec)-1-j);mid=(ss[k]+ss[k+1])/2;typ=FINISH[j]
            if cab and 1.15<mid<2.40 and j>=11:return 'glass'
            if j==6:
                if cab and mid<2.22:return 'shell'
                if any(a<mid<b for a,b in zip(pillar[::2],pillar[1::2])):return 'frame'
                if door[0]<mid<door[1]:return 'glass2'
            if j in (5,7,8) and door[0]<mid<door[1]:return 'frame'
            return typ
        def point(s,q,z):
            # The glass owns the roof faces; no second skin can intersect them.
            if cab and 1.15<=s<=2.40 and abs(q)==.70:
                a=.55+.24*(s-1.15)/1.25
                q=math.copysign(a,q)
                z=3.39-(min(a,.70)-.42)*.07/.28-max(0,a-.70)*.13/.17
            return self.vertex(*self.surface(s,cab,q,z))
        self.tube([[point(s,q,z) for q,z in sec] for s in ss],mat,cap='shell')
        # Gangways stop at each vehicle's pitch boundary; no hidden length dividend.
        for a,b in ([(hi,length)] if cab else [(0,lo),(hi,length)]):
            rings=[]
            for s in (a,b):
                rings.append([self.vertex(q*1.23,s,.68+(z-.45)*.86) for q,z in sec])
            self.tube(rings,lambda k,j:'rubber')
        if cab:
            for side in (-1,1):
                pts=[self.surface(s,True,q*side,z) for s,q,z in [(.58,.98,1.93),(.86,.995,1.87),(.94,.99,2.17),(.62,.98,2.16)]]
                self.face([self.vertex(x+side*.015,y,z) for x,y,z in pts],'lamp')
        for s in ([2.20,2.77,4.36,4.93] if cab else [.50,1.06,length-1.06,length-.50]):
            for sign in (-1,1):
                rings=[]
                for x in (.7175,.84):
                    rings.append([self.vertex(sign*x,s+.34*math.sin(i*math.tau/16),.34-.34*math.cos(i*math.tau/16)) for i in range(16)])
                self.tube(rings,lambda k,j:'rubber',cap='wheel')


def build(bpy):
    import bmesh
    for name in ('concept.blend','concept.glb','spec.json'):
        if (HERE/name).exists():raise FileExistsError(HERE/name)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats={}
    for name,hx in COLORS.items():
        srgb=[int(hx[i:i+2],16)/255 for i in (0,2,4)];rgba=tuple(((v+.055)/1.055)**2.4 if v>.04045 else v/12.92 for v in srgb)+(1,)
        m=bpy.data.materials.new(name);m.diffuse_color=rgba;m.use_nodes=True
        bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=rgba;bs.inputs['Roughness'].default_value=.29 if name.startswith('glass') else .53;mats[name]=m
    start=-sum(LENGTHS)/2;total=0;counts=[]
    for i,length in enumerate(LENGTHS):
        cab=i in (0,5); c=Car(start,length,i==5);c.shell(cab)
        name=('Cab' if cab else 'Coach')+'_%02d'%(i+1);mesh=bpy.data.meshes.new(name);mesh.from_pydata(c.vertices,[],c.faces);mesh.update();keys=list(dict.fromkeys(c.slots))
        for k in keys:mesh.materials.append(mats[k])
        for poly,k in zip(mesh.polygons,c.slots):poly.material_index=keys.index(k)
        bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free()
        # Ensure the isolated lamp patches face out after recalc.
        for p in mesh.polygons:
            k=keys[p.material_index]
            if k=='lamp' and p.normal.x*p.center.x<0:p.flip()
        mesh.calc_loop_triangles();counts.append(len(mesh.loop_triangles));total+=counts[-1]
        ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob)
        xyz=list(zip(*c.vertices));assert all(abs(a-b)<.0001 for a,b in zip([min(xyz[0]),max(xyz[0]),min(xyz[1]),max(xyz[1]),min(xyz[2]),max(xyz[2])],[-1.5,1.5,start,start+length,0,3.4]));start+=length
    assert abs(start-15)<.0001 and .45 <= NOSE[-1][0]/LENGTHS[0] <= .50
    bpy.context.scene.unit_settings.system='METRIC'
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'concept.blend'),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(HERE/'concept.glb'),export_animations=False,export_cameras=False,export_lights=False)
    spec=dict(id='express-six',status='concept_only',front_blender='-Y and +Y (outward end cabs)',length_m=sum(LENGTHS),width_m=3,height_m=3.4,nose_m=2.60,car_pitch_m=LENGTHS,rail_top_z_m=0,triangles=total,triangles_per_car=counts,builder='build.py')
    (HERE/'spec.json').write_text(json.dumps(spec,indent=2)+'\n',encoding='utf8');print('TRAIN',spec)


if __name__=='__main__':
    try:
        import bpy
    except ImportError:
        blender=os.environ.get('BLENDER_EXE',str(Path(os.environ['LOCALAPPDATA'])/'hermes/profiles/cities-gpt/tools/blender/blender-4.3.2-windows-x64/blender.exe'))
        subprocess.run([blender,'-b','--factory-startup','--disable-autoexec','--python-exit-code','1','-P',__file__],check=True)
    else:
        build(bpy)
