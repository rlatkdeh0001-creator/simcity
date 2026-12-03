"""Tideway: a pale green slab lifted on exposed concrete parking columns."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/'tools'))
from lodging_studio import *


def model():
    w,d,cy=13.66,7.88,.93; front=cy-d/2; top=G+5*STEP
    arrival(16,front,11.01); block('Parking / undercroft',0,cy,G,w,d,.021,'drive')
    block('Motel / reception and lift',0,cy+.38,G,3.45,d-.76,STEP,'stone'); door(0,front+.76,w=1.57)
    for xx in (-6.52,-1.84,1.84,6.52):
        for yy in (front+.31,cy+d/2-.33):block('Parking / piloti',xx,yy,G,.36,.38,STEP,'ivory')
    for xx in (-5.42,-3.17,3.17,5.42):bay(xx,cy-.08,2.13,4.58)
    block('Motel / guest slab',0,cy,G+STEP,w,d,4*STEP,'sage')
    for k in range(1,5):
        sill_windows(0,cy,G+(k+.54)*STEP,w,d,5,3,'ivory',1.45,1.27)
        box('Motel / horizontal eyebrows',0,cy,G+k*STEP+.10,w+.30,d+.33,.23,'ivory')
    cap(0,cy,top,w,d,'ivory',.27); roof_unit(-2.68,1.7,top+.10,1.90)
    canopy(0,front+.76,3.35,2.37,2.70,'dark'); sign(0,front-.19,top-.45,4.47,.86,'MOTEL','dark'); box('Sign / brackets',0,front-.08,top-.45,3.90,.22,.32,'dark')
    plant(6.61,-5.61,1.18,2.71); plant(-6.61,-5.61,1.18,2.71)

if __name__=='__main__':render_asset(__file__,'타이드웨이 필로티 모텔',4,5,'motel',model)
