"""Marea: a sixteen-storey seaside hotel, podium pool deck and a terraced tower."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/'tools'))
from lodging_studio import *


def model():
    w,d,cy=25.8,20.4,1.30; front=cy-d/2; deck=G+2*STEP; top=G+16*STEP
    arrival(32,front,16.9); block('Marea / sandstone podium',0,cy,G,w,d,2*STEP,'sand'); door(0,front,w=3.65)
    for s in (-1,1):
        for xx in (s*4.5,s*7.2,s*9.9):
            box('Marea / lobby screens',xx,front-.09,G+2.87,1.42,.21,4.75,'pine'); box('Marea / lobby windows',xx,front-.21,G+2.87,1.17,.055,4.48,'pane')
        for yy in xs(cy,d,6):box('Marea / podium bays',s*(w/2+.025),yy,G+2.91,.10,1.47,3.70,'pine')
    cap(0,cy,deck,w,d,'ivory',.67); box('Marea / terrace paving',0,cy,deck+.122,w-.42,d-.42,.07,'pave')
    ty=5.12
    for k in range(2,16):
        base=G+k*STEP; ww=21.5 if k<12 else 18.1 if k<15 else 14.5; dd=9.35 if k<12 else 8.45 if k<15 else 7.55
        block('Marea / guest tower',0,ty,base,ww,dd,STEP,'ivory'); sill_windows(0,ty,base+1.51,ww,dd,7 if k<12 else 6 if k<15 else 5,3,'stone',1.62,1.59)
        # Horizontally layered balconies accent the broad sea-facing elevation.
        for side in (-1,1):
            y=ty+side*(dd/2+.42); box('Marea / guest balconies',0,y,base+.09,ww+.30,.97,.19,'ivory'); box('Marea / balcony rails',0,y+side*.39,base+.68,ww+.22,.12,.85,'sage')
            box('Marea / balcony cap rail',0,y+side*.40,base+1.13,ww+.29,.18,.10,'ivory')
            for xx in xs(0,ww,7): box('Marea / balcony dividers',xx,y,base+.65,.11,.80,1.04,'ivory')
        if k in (11,14,15):cap(0,ty,base+STEP,ww,dd,'ivory',.33)
    roof_unit(1.96,5.4,top+.10,2.35); roof_unit(-.91,5.4,top+.10,2.35)
    # Elevated deck pool: tiled coping, inset water and opposing chaise pairs.
    px,py=-3.65,-4.37; block('Marea / pool coping',px,py,deck+.15,11.50,5.05,.28,'ivory'); block('Marea / pool tile',px,py,deck+.43,10.95,4.49,.04,'pine'); block('Marea / pool water',px,py,deck+.47,10.65,4.19,.02,'water')
    for xx in (-6.3,-1.0):box('Marea / pool tile stripe',xx,py,deck+.492,.10,3.65,.012,'sage')
    for xx in (3.59,5.11,6.63):
        for yy in (-3.20,-5.92):
            block('Marea / teak chaise',xx,yy,deck+.15,.73,1.54,.22,'timber'); block('Marea / chaise cushion',xx,yy,deck+.37,.65,1.40,.11,'linen'); block('Marea / chaise back',xx,yy+.46,deck+.48,.65,.40,.22,'linen')
    for xx in (-10.26,9.47):
        block('Marea / terrace beds',xx,-3.71,deck+.15,1.43,6.54,.49,'stone')
        for yy in xs(-3.71,5.94,6):cylinder('Marea / terrace plants',xx,yy,deck+.64,.62,.59,'leaf',10,.74)
    canopy(0,front,12.6,4.63,4.50,'pine'); sign(0,front-4.64,4.57,8.15,1.12,'MAREA  HOTEL','pine')
    for xx in (-11.4,-8.94,9.37,12.15):tree(xx,-12.5,1.06)
    for xx in (-14.26,14.26):
        for yy in (-6.4,-1.4,3.6,8.6):tree(xx,yy,.93)
    sign(0,ty-3.94,top-.52,7.85,.91,'MAREA HOTEL','pine'); box('Sign / mounting rail',0,ty-3.84,top-.52,7.40,.22,.44,'dark')

if __name__=='__main__':render_asset(__file__,'마레아 가든 리조트 호텔',8,16,'hotel',model)
