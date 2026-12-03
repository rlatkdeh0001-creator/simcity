"""Orion: art-deco hotel, double-height lobby and a stepped lantern crown."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/'tools'))
from lodging_studio import *


def model():
    cy=1.07; w,d=13.42,10.35; f=cy-d/2; top=G+13*STEP; arrival(16,f,11.1)
    block('Orion / lobby and mezzanine',0,cy,G,w,d,2*STEP,'stone'); door(0,f,w=2.82)
    for s in (-1,1):
        for xx in (s*2.55,s*4.73):
            block('Orion / lobby lancets',xx,f-.04,G+.63,1.47,.13,4.67,'dark'); block('Orion / lobby lancets',xx,f-.12,G+.78,1.15,.075,4.36,'pane'); block('Orion / lobby mullions',xx,f-.17,G+.78,.10,.07,4.36,'brass')
    cap(0,cy,G+STEP*2,w,d,'sand',.25)
    for k in range(2,13):
        ww,dd=(11.51,9.25) if k<10 else (9.39,7.97) if k<12 else (7.29,6.77)
        base=G+k*STEP; block('Orion / stepped guest tower',0,cy,base,ww,dd,STEP,'wall'); sill_windows(0,cy,base+1.54,ww,dd,4 if k<12 else 3,3 if k<12 else 2,'sand',1.20,1.64)
        for s in (-1,1):
            for off in (.18,.46):block('Orion / fluted corners',s*(ww/2-off),cy-dd/2-.095,base,.13,.22,STEP,'sand')
        if k in (9,11,12): cap(0,cy,base+STEP,ww,dd,'sand',.31)
    block('Orion / lantern base',0,cy,top+.09,4.50,3.59,1.54,'dark'); block('Orion / lantern cornice',0,cy,top+1.63,4.78,3.86,.23,'brass')
    for xx in xs(0,3.8,7):block('Orion / lantern fins',xx,cy-1.82,top+.15,.13,.18,1.38,'brass')
    for x in (-2.24,2.24):block('Orion / crown sign supports',x,cy-3.23,top+.08,.18,.23,1.41,'dark')
    sign(0,cy-3.36,top+.84,6.87,1.17,'ORION HOTEL','dark'); canopy(0,f,7.61,2.39,3.57,'dark'); sign(0,f-2.4,3.57,4.22,.67,'ORION','dark'); plant(-6.46,-5.83,1.31,1.79); plant(6.46,-5.83,1.31,1.79)

if __name__=='__main__':render_asset(__file__,'오리온 그랜드 호텔',4,13,'hotel',model)
