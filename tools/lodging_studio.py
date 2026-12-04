"""Shared modelling kit and orthographic studio for the eight lodging originals.
Run Blender -b --factory-startup -P assets/commercial-growth/<id>/build.py.
Optionally set LODGING_REVIEW_DIR to export a temporary GLB for the review plate.
"""
import bpy
import json
import math
import os
from collections import defaultdict
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

STEP=3.05
G=.12
COLORS={'pave':'c8c3b7','drive':'858887','paint':'f0dcac','wall':'ded4bd','ivory':'eee6d0',
        'stone':'b5ab98','sand':'c9ad88','timber':'805941','cedar':'a37653','clay':'af715e',
        'dark':'37484a','roof':'576669','sage':'78968d','pine':'386661','blue':'527786',
        'pane':'6f9099','shade':'456474','linen':'d9c7a2','brass':'be995d','leaf':'65806b',
        'leaf2':'899973','water':'5eaaa8','inlay':'dab8a5','soil':'726753','white':'fff3cf'}
# Semantic mesh groups keep the source editable without one object per window mullion.
batches=defaultdict(lambda:[[],[],[]]); mats={}; glyphs=[]; bounds=[]
faces=((0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7))
def poly(group,verts,polys,mat):
    v,f,m=batches[group]; n=len(v); v.extend(verts)
    f.extend([tuple(n+i for i in face) for face in polys]); m.extend([mat]*len(polys))
def box(group,x,y,z,w,d,h,mat):
    assert min(w,d,h)>0,(group,w,d,h)
    poly(group,[(x+a*w/2,y+b*d/2,z+c*h/2) for c in (-1,1) for a,b in ((-1,-1),(1,-1),(1,1),(-1,1))],faces,mat)
def block(group,x,y,base,w,d,h,mat): box(group,x,y,base+h/2,w,d,h,mat)
def cylinder(group,x,y,z,r,h,mat,n=12,ratio=1):
    rings=[[(x+r*k*math.cos(i*2*math.pi/n),y+r*k*math.sin(i*2*math.pi/n),z+dz) for i in range(n)] for dz,k in ((0,1),(h,ratio))]
    poly(group,rings[0]+rings[1],[tuple(reversed(range(n))),tuple(range(n,2*n))]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)],mat)
def xs(center,width,count): return [center-width/2+(i+.5)*width/count for i in range(count)]
def sill_windows(x,y,z,w,d,nx,ny,accent='ivory',ww=1.35,hh=1.43,back=True):
    """Punch-window modules; curtains and reveals add depth without shopfront glazing."""
    for side in ((-1,1) if back else (-1,)):
        yy=y+side*d/2
        for j,xx in enumerate(xs(x,w,nx)):
            box('Guestroom / frames',xx,yy+side*.03,z,ww+.18,.09,hh+.18,'dark')
            box('Guestroom / glass',xx,yy+side*.081,z,ww,.025,hh,'shade' if j%4==2 else 'pane')
            box('Guestroom / curtains',xx-ww*.32,yy+side*.103,z,ww*.19,.025,hh,'linen')
            box('Guestroom / sills',xx,yy+side*.076,z-hh/2-.09,ww+.30,.19,.13,accent)
    for side in (-1,1):
        xx=x+side*w/2
        for j,yy in enumerate(xs(y,d,ny)):
            box('Guestroom / frames',xx+side*.03,yy,z,.09,ww+.18,hh+.18,'dark')
            box('Guestroom / glass',xx+side*.081,yy,z,.025,ww,hh,'pane' if j%3 else 'shade')
            box('Guestroom / curtains',xx+side*.103,yy+ww*.32,z,.025,ww*.17,hh,'linen')
            box('Guestroom / sills',xx+side*.076,yy,z-hh/2-.09,.19,ww+.30,.13,accent)
def door(x,y,z=G,w=1.55,guest=False):
    name='Guest door' if guest else 'Reception entrance -Y'; h=2.17
    block(name,x,y-.03,z,w,.13,h+.08,'dark'); block(name,x,y-.101,z+.05,w-.16,.033,h-.14,'cedar' if guest else 'shade')
    if not guest:
        box(name,x,y-.129,z+1.16,.055,.037,2.05,'brass'); box(name,x+w*.21,y-.14,z+1.04,.055,.043,.42,'brass')
    else: box(name,x+w*.30,y-.13,z+1,.08,.04,.10,'brass')
def cap(x,y,z,w,d,trim='stone',lip=.31):
    box('Roof / coping',x,y,z,w+.16,d+.16,.16,trim)
    for s in (-1,1):
        block('Roof / parapets',x,y+s*(d/2-.07),z+.07,w,.15,lip,trim)
        block('Roof / parapets',x+s*(w/2-.07),y,z+.07,.15,d-.30,lip,trim)
    box('Roof / membrane',x,y,z+.085,w-.31,d-.31,.024,'roof')
def plant(x,y,w=.85,d=.75):
    block('Garden / beds',x,y,G,w,d,.30,'stone'); block('Garden / soil',x,y,G+.30,w-.09,d-.09,.035,'soil')
    for i,xx in enumerate(xs(x,w-.2,max(1,int(w/.65)))):
        cylinder('Garden / boxwood',xx,y,G+.32,min(d*.42,.49),.44,'leaf' if i%2 else 'leaf2',9,.77)
def tree(x,y,r=.9):
    cylinder('Garden / tree wells',x,y,G,r*.75,.20,'stone'); cylinder('Garden / tree wells',x,y,G+.19,r*.65,.05,'soil')
    cylinder('Garden / trees',x,y,G+.20,.13,1.85,'timber',8,.76)
    cylinder('Garden / trees',x,y,G+1.60,r*.70,.65,'leaf',10,1.43); cylinder('Garden / trees',x,y,G+2.25,r,.90,'leaf2',10,.52)
def sign(x,y,z,w,h,legend,bg='pine',fg='white'):
    box('Sign / enamel case',x,y,z,w,.18,h,bg)
    lines=legend.split('\n'); dh=h/len(lines)
    for i,t in enumerate(lines): glyphs.append((t,x,y-.092,z+h/2-(i+.5)*dh,w*.90,dh*.76,fg))
def canopy(x,front,w,depth,z=2.90,mat='pine'):
    box('Arrival / porte cochere',x,front-depth/2,z,w,depth,.24,mat)
    box('Arrival / brass nosing',x,front-depth-.005,z-.055,w,.032,.06,'brass')
    for xx in (x-w/2+.16,x+w/2-.16): block('Arrival / posts',xx,front-depth+.20,G,.16,.18,z-.12-G,'dark')
def arrival(lot,front,width=None):
    # Flush road edge; dry-set strips identify a centered pickup threshold instead of a shop forecourt.
    depth=front+lot/2; w=width or min(lot-.60,8.8)
    box('Arrival / lay-by',0,-lot/2+depth/2,G+.009,w,depth,.018,'drive')
    for s in (-1,1):
        xx=s*(w/2-.17); box('Arrival / pickup marks',xx,-lot/2+depth*.49,G+.022,.07,depth*.73,.012,'paint')
    for i in range(3): box('Arrival / threshold pavers',(i-1)*.45,front-.28,G+.023,.39,.40,.015,'pave')
def bay(x,y,w=2.25,d=4.55,along=False):
    for s in (-1,1):
        if along: box('Parking / striping',x,y+s*w/2,G+.032,d,.06,.02,'white')
        else: box('Parking / striping',x+s*w/2,y,G+.032,.06,d,.02,'white')
    if along: block('Parking / wheel stops',x+d/2-.34,y,G,.19,w*.65,.13,'stone')
    else: block('Parking / wheel stops',x,y+d/2-.34,G,w*.65,.19,.13,'stone')
def gallery(x,front,w,level,gate=0):
    dep=.96; yy=front-dep+.04
    box('Access gallery / deck',x,front-dep/2,level-.08,w,dep,.16,'stone')
    # Leave the stair landing clear at one end.
    span=w-gate; cx=x-gate/2
    for xx in xs(cx,span,max(2,round(span/.60))): block('Access gallery / balusters',xx,yy,level,.055,.055,.94,'dark')
    for h in (.43,.94): box('Access gallery / railing',cx,yy,level+h,span,.085,.07,'sage')
def stairs(x,y,width,run,rise,axis='y'):
    num=18
    for i in range(num):
        h=rise*(i+1)/num; q=run/num
        if axis=='y': block('Access gallery / stairs',x,y+(i+.5)*q,G,width,q,h,'stone')
        else: block('Access gallery / stairs',x+(i+.5)*q,y,G,q,width,h,'stone')
def roof_unit(x,y,base,w=1.5):
    block('Roof / plant curb',x,y,base,w+0.20,1.05,.16,'stone'); block('Roof / air plant',x,y,base+.16,w,.90,.61,'sage')
    for xx in xs(x,w-.10,7): box('Roof / air louvers',xx,y-.457,base+.46,.05,.03,.38,'dark')
def init():
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.context.preferences.filepaths.save_version=0
    batches.clear(); mats.clear(); glyphs.clear(); bounds.clear()
    for k,h in COLORS.items():
        vals=[int(h[i:i+2],16)/255 for i in (0,2,4)]; color=tuple(t/12.92 if t<=.04045 else ((t+.055)/1.055)**2.4 for t in vals)+(1,)
        m=bpy.data.materials.new(k); m.diffuse_color=color; m.use_nodes=True
        shader=m.node_tree.nodes.get('Principled BSDF'); shader.inputs['Base Color'].default_value=color; shader.inputs['Roughness'].default_value=.31 if k in ('shade','pane','water') else .74; mats[k]=m

def mesh_objects():
    scene=bpy.context.scene
    for name,(v,f,materials) in batches.items():
        mesh=bpy.data.meshes.new(name); mesh.from_pydata(v,[],f); mesh.update(); obj=bpy.data.objects.new(name,mesh); scene.collection.objects.link(obj)
        used=list(dict.fromkeys(materials)); [mesh.materials.append(mats[k]) for k in used]; mapping={k:i for i,k in enumerate(used)}
        mesh.polygons.foreach_set('material_index',[mapping[k] for k in materials])
    fontpaths=['C:/Windows/Fonts/malgunbd.ttf','/usr/share/fonts/truetype/nanum/NanumGothicBold.ttf']
    font=bpy.data.fonts.load(next(p for p in fontpaths if Path(p).is_file()))
    for text,x,y,z,w,h,col in glyphs:
        c=bpy.data.curves.new(text,'FONT'); c.body=text; c.font=font; c.align_x='LEFT'; c.align_y='BOTTOM_BASELINE'; c.resolution_u=5; c.extrude=.003
        obj=bpy.data.objects.new('Lettering / '+text,c); scene.collection.objects.link(obj); c.materials.append(mats[col]); bpy.context.view_layer.update()
        mesh=bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(obj,do_unlink=True)
        coords=[v.co.copy() for v in mesh.vertices]; assert coords,text
        lo=[min(v[i] for v in coords) for i in range(2)]; hi=[max(v[i] for v in coords) for i in range(2)]
        scale=min(w/(hi[0]-lo[0]),h/(hi[1]-lo[1])); mid=[(a+b)/2 for a,b in zip(lo,hi)]
        for v in mesh.vertices:
            a,b,c=v.co; v.co=(x+(a-mid[0])*scale,y-c*scale,z+(b-mid[1])*scale)
        o=bpy.data.objects.new('Lettering / '+text,mesh); scene.collection.objects.link(o)
    bpy.context.view_layer.update()
    return [v.co.copy() for o in scene.objects if o.type=='MESH' for v in o.data.vertices]

def render_asset(script,name,lot_cells,floors,kind,model):
    folder=Path(script).resolve().parent; ident=folder.name; density=ident.split('-')[0]; W=lot_cells*4
    init(); scene=bpy.context.scene; scene.unit_settings.system='METRIC'
    box('Lot / foundation',0,0,0,W,W,.24,'pave'); model(); vertices=mesh_objects(); low=[min(v[i] for v in vertices) for i in range(3)]; high=[max(v[i] for v in vertices) for i in range(3)]
    assert all(abs(low[i]+W/2)<.0001 and abs(high[i]-W/2)<.0001 for i in range(2)),(ident,low,high)
    assert abs(low[2]+.12)<.0001 and ('Reception entrance -Y' in batches) and glyphs
    assert ('Guestroom / glass' in batches) and 'Arrival / lay-by' in batches
    for name_,(verts,_,_) in batches.items():
        if name_!='Lot / foundation': assert min(p[2] for p in verts)>=G-.001,(name_,min(p[2] for p in verts))
    front=bpy.data.objects.new('RoadFront_BlenderMinusY',None); front.location=(0,-W/2,G); scene.collection.objects.link(front)
    for n in range(floors):
        o=bpy.data.objects.new('OccupiedFloor_%02d'%(n+1),None); o.location.z=G+n*STEP; o['storey_index']=n+1; scene.collection.objects.link(o)
    target=Vector((0,0,(high[2]+low[2])*.48)); direction=Vector((math.sqrt(.375),-math.sqrt(.375),.5)); camera=bpy.data.cameras.new('Growth orthographic'); cam=bpy.data.objects.new('Camera',camera); scene.collection.objects.link(cam); cam.location=target+direction*120; cam.rotation_euler=(-direction).to_track_quat('-Z','Y').to_euler(); camera.type='ORTHO'; camera.clip_end=250; scene.camera=cam
    scene.render.resolution_x=900; scene.render.resolution_y=1100; scene.render.resolution_percentage=100
    view=cam.rotation_euler.to_matrix().transposed(); pv=[view@(v-target) for v in vertices]; camera.ortho_scale=max(max(abs(p.x)*1100/900,abs(p.y)) for p in pv)*2/.90
    world=bpy.data.worlds.new('Overcast sky'); scene.world=world; world.use_nodes=True; bg=world.node_tree.nodes['Background']; bg.inputs[0].default_value=(.72,.77,.82,1); bg.inputs[1].default_value=.60
    sun=bpy.data.lights.new('Late morning','SUN'); sun.energy=2.35; sun.angle=math.radians(15); obj=bpy.data.objects.new('Key sun',sun); scene.collection.objects.link(obj); obj.rotation_euler=Vector((.64,.81,-1.28)).to_track_quat('-Z','Y').to_euler()
    scene.render.engine='CYCLES'; scene.cycles.samples=12; scene.cycles.use_denoising=True; scene.cycles.transparent_max_bounces=4; scene.render.film_transparent=True; scene.render.image_settings.color_mode='RGBA'; scene.view_settings.view_transform='AgX'
    bpy.context.view_layer.update()
    def px(v):
        p=world_to_camera_view(scene,cam,Vector(v)); return [round(p.x*900,4),round((1-p.y)*1100,4)]
    corners=[px((a*W/2,b*W/2,G)) for a,b in ((-1,-1),(1,-1),(1,1),(-1,1))]
    meta=dict(id=ident,name=name,zone='commercial',category=density+'_commercial',density=density,footprint_cells=[lot_cells]*2,cell_meters=4,lot_meters=[W]*2,floors=floors,occupied_storeys=floors,storey_height_m=STEP,footprint_status='user-specified',front='+Z',front_coordinate_space='gltf/Godot',front_blender='-Y',up_blender='+Z',floor_reference_m=G,plinth_min_z_m=-.12,vertex_bounds_m=[low,high],measured_dimensions_m=[b-a for a,b in zip(low,high)],image_size=[900,1100],anchor_px=corners[1],lot_corners_px=corners,camera_elevation_degrees=30,camera_azimuth_degrees=-45,orthographic_scale=camera.ortho_scale,approval_status='pending-user-review',game_registered=False,source='Original scripted Blender geometry and meshed system font; no external models or textures.',scope='Lodging source and review only; no runtime registration.',industrial_structure_only=False,lodging=True,lodging_type=kind)
    template=json.loads((folder.parent/'large-2x2-boutique-hotel-02'/'metadata.json').read_text(encoding='utf-8')); assert set(meta)==set(template)|{'lodging','lodging_type'}
    (folder/'metadata.json').write_text(json.dumps(meta,indent=2,ensure_ascii=False)+'\n',encoding='utf-8'); scene.render.filepath='//building.png'; bpy.ops.wm.save_as_mainfile(filepath=str(folder/(ident+'.blend')),compress=True)
    if os.environ.get('LODGING_REVIEW_DIR'):
        dest=Path(os.environ['LODGING_REVIEW_DIR']); dest.mkdir(parents=True,exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=str(dest/(ident+'.glb')),export_cameras=False,export_lights=False,export_yup=True)
    bpy.ops.render.render(write_still=True); print('LODGING_OK',ident,floors,round(high[2],2),flush=True)
