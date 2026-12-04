"""Dawn Motor Lodge: exterior gallery above a pair of side-access bays."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/'tools'))
from lodging_studio import *


def model():
    w,d,cy=7.38,3.61,1.92; f=cy-d/2; top=G+2*STEP
    arrival(8,2.17,7.64); block('Lodge / ground wing',-2.60,cy,G,2.17,d,STEP,'clay')
    block('Lodge / reception',1.33,2.93,G,4.70,1.52,STEP,'clay'); door(0,2.17,w=1.38)
    for x in (-1.54,3.72):block('Lodge / parking supports',x,f+.22,G,.15,.18,STEP,'stone')
    bay(.56,-.45,2.06,4.55); bay(2.67,-.45,2.06,4.55)
    block('Lodge / upper rooms',0,cy,G+STEP,w,d,STEP,'sand'); cap(0,cy,top,w,d,'sage',.20)
    sill_windows(0,cy,G+STEP+1.51,w,d,3,2,'ivory',1.15,1.16)
    for xx in (-1.10,1.05):door(xx,f,G+STEP,.72,True)
    gallery(.57,f,w-1.14,G+STEP); stairs(-3.12,-3.87,.92,3.03,STEP)
    box('Stair / upper landing',-3.12,f-.48,G+STEP-.08,1.14,.96,.16,'stone')
    for x in (-3.55,3.71):block('Gallery / posts',x,f-.79,G,.14,.14,STEP-.09,'sage')
    sign(-.34,f-.34,top+.05,4.32,.80,'MOTEL','clay'); box('Sign / bracket',-.34,f-.14,top,4.13,.40,.26,'dark')
    plant(-2.11,-2.73,.69,1.26)

if __name__=='__main__': render_asset(__file__,'새벽 외랑 모텔',2,2,'motel',model)
