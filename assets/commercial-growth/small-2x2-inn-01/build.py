"""Solchae: a two-storey timber inn under a tiled gable."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/'tools'))
from lodging_studio import *


def model():
    w,d,cy=5.65,4.58,1.22; front=cy-d/2; eave=G+2*STEP; ridge=eave+1.48
    arrival(8,front,5.5); block('Inn / lime plaster',0,cy,G,w,d,2*STEP,'wall')
    sill_windows(0,cy,G+STEP+1.43,w,d,3,2,'cedar',1.14,1.22)
    door(0,front); plant(-3.21,-2.01,.94,1.9); plant(3.19,-1.91,.95,2.05)
    for s in (-1,1):
        box('Inn / paper lattice',s*1.89,front-.06,G+1.55,1.19,.14,1.34,'linen')
        for xx in xs(s*1.89,1.19,4): box('Inn / paper lattice',xx,front-.15,G+1.55,.055,.06,1.36,'cedar')
        box('Inn / paper lattice',s*1.89,front-.15,G+1.55,1.20,.06,.065,'timber')
        for yy in (cy-d/2+.06,cy,cy+d/2-.06):block('Inn / posts',s*(w/2-.05),yy,G,.20,.23,2*STEP,'timber')
    for xx in (-2.74,-.89,.89,2.74): block('Inn / posts',xx,front-.052,G,.16,.16,2*STEP,'timber')
    for z in (G+STEP-.22,eave-.16): box('Inn / beams',0,cy,z,w+.13,d+.13,.24,'cedar')
    # Solid gable and two overhanging slate planes, ridge aligned with the entry.
    a,b=-w/2,w/2
    poly('Inn / gables',[(xx,yy,zz) for yy in (front,cy+d/2) for xx,zz in ((a,eave),(b,eave),(0,ridge))],[(0,1,2),(5,4,3),(0,3,4,1),(1,4,5,2),(2,5,3,0)],'wall')
    for s in (-1,1):
        aa=3.18*s; y0=front-.38; y1=cy+d/2+.30; z0=eave-.17; z1=ridge+.15
        verts=[(x,y,z+t) for t in (0,.13) for x,y,z in ((0,y0,z1),(aa,y0,z0),(aa,y1,z0),(0,y1,z1))]
        poly('Inn / pitched roof',verts,faces if s>0 else [tuple(reversed(f)) for f in faces],'roof')
        for i in range(1,8):
            p=i/8; box('Inn / tile courses',aa*p,(y0+y1)/2,z1+(z0-z1)*p+.125,.095,y1-y0,.078,'dark')
    box('Inn / ridge tile',0,cy-.04,ridge+.31,.24,d+.72,.19,'dark')
    canopy(0,front,2.48,.92,2.62,'timber'); sign(0,front-.105,3.80,.96,2.10,'여\n관','pine')

if __name__=='__main__': render_asset(__file__,'솔채여관',2,2,'inn',model)
