"""Juniper Court: three two-storey wings around a drive-in motor court."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/'tools'))
from lodging_studio import *


def model():
    top=G+2*STEP; rear=4.47; w=13.72; rear_d=4.20; f=rear-rear_d/2
    arrival(16,f,8.15); block('Court / rear lodge',0,rear,G,w,rear_d,2*STEP,'wall'); door(0,f,w=1.62)
    sill_windows(0,rear,G+STEP+1.47,w,rear_d,5,1,'cedar',1.38,1.30); cap(0,rear,top,w,rear_d,'sage',.20)
    gallery(0,f,7.86,G+STEP,1.15); sign(0,f-.93,G+STEP+.65,3.24,.77,'OFFICE','pine')
    length=7.90; ww=2.95; yy=f-length/2
    for s in (-1,1):
        x=s*(w/2-ww/2); front=yy-length/2; inner=x-s*ww/2
        block('Court / return wings',x,yy,G,ww,length,2*STEP,'sand'); cap(x,yy,top,ww,length,'sage',.20)
        for level in (0,1):
            z=G+level*STEP
            sill_windows(x,yy,z+1.55,ww,length,1,3,'cedar',1.14,1.22)
            for ry in xs(yy+.58,length-.85,3):
                box('Court / gallery room doors',inner-s*.055,ry,z+1.07,.12,.74,2.14,'timber')
        box('Court / wing gallery',inner-s*.40,yy,G+STEP-.08,.82,length,.16,'stone')
        for ry in xs(yy,length,12):block('Court / wing handrail',inner-s*.77,ry,G+STEP,.06,.06,.97,'dark')
        box('Court / wing handrail',inner-s*.77,yy,G+STEP+.96,.07,length,.075,'sage')
        for ry in xs(yy,length,3):block('Court / porch posts',inner-s*.76,ry,G,.12,.12,STEP-.14,'cedar')
    stairs(2.88,-2.87,.83,4.36,STEP); bay(-1.60,-2.33,2.13,4.54); bay(.67,-2.33,2.13,4.54)
    for xx in (-6.0,-5.51):block('Court / pylon',xx,-6.42,G,.17,.20,3.88,'timber')
    sign(-5.75,-6.53,3.48,3.30,1.12,'MOTEL','pine'); plant(6.30,-6.52,2.1,.95)

if __name__=='__main__':render_asset(__file__,'주니퍼 코트 모텔',4,2,'motel',model)
