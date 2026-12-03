"""Meridian: a compact business hotel with a brass-edged motor canopy."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/'tools'))
from lodging_studio import *


def model():
    w,d,cy=12.70,9.44,2.12; front=cy-d/2; top=G+6*STEP
    arrival(16,front,10.9); block('Hotel / lobby plinth',0,cy,G,w,d,STEP,'stone')
    block('Hotel / brick guest wings',0,cy,G+STEP,w,d,5*STEP,'wall')
    for k in range(1,6): sill_windows(0,cy,G+(k+.53)*STEP,w,d,4,3,'stone',1.69,1.57)
    for s in (-1,1):
        for xx in (s*1.57,s*4.78):
            box('Hotel / precast eyebrows',xx,front-.17,top-.21,2.45,.42,.16,'ivory')
        for xx in (s*3.17,s*6.14):block('Hotel / facade fins',xx,front-.066,G+STEP,.18,.19,5*STEP,'ivory')
        box('Lobby / fluted limestone',s*4.57,front-.065,G+1.43,2.15,.14,2.73,'sand')
        for xx in xs(s*4.57,1.82,7):box('Lobby / reveals',xx,front-.148,G+1.43,.058,.05,2.63,'timber')
    door(0,front,w=2.25); cap(0,cy,top,w,d,'stone',.43); roof_unit(-3,3.30,top+.10,2.23); roof_unit(-.35,3.3,top+.10,2.23)
    canopy(0,front,8.64,3.54,3.31,'pine'); sign(0,front-3.55,3.34,5.06,.66,'MERIDIAN  HOTEL','pine')
    sign(0,front-.32,top-.42,4.7,.86,'HOTEL','pine'); plant(-6.15,-4.65,2.38,1.45); plant(6.10,-4.65,2.43,1.45)

if __name__=='__main__':render_asset(__file__,'메리디언 비즈니스 호텔',4,6,'hotel',model)
