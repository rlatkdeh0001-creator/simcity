"""Luna: narrow front bay, vertically stacked mint neon on a roof-mounted blade."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/'tools'))
from lodging_studio import *


def model():
    w,d,cy=5.46,5.32,.80; front=cy-d/2; top=G+5*STEP
    arrival(8,front,5.80); block('Luna / brick spine',0,cy,G,w,d,STEP*5,'clay')
    for f in range(1,5):
        sill_windows(0,cy,G+(f+.54)*STEP,w,d,2,2,'sand',1.40,1.50)
        box('Luna / sun ledges',0,front-.13,G+f*STEP+.23,w+.12,.37,.15,'sand')
    for xx in (-w/2+.15,w/2-.15):block('Luna / mint piers',xx,front-.12,G,.24,.34,5*STEP,'sage')
    cap(0,cy,top,w,d,'sand',.36); door(0,front); canopy(0,front,3.35,1.18,2.75,'dark')
    sign(0,front-1.20,2.80,2.64,.55,'LUNA','dark'); plant(-3.10,-2.79,.89,1.26)
    # The sign rises from the roof on a twin steel saddle, not an unsupported floating panel.
    for xx in (1.14,1.78):block('Luna / roof sign standards',xx,front+.24,top+.075,.14,.27,4.40,'dark')
    neon=mats['white'].copy(); neon.name='Mint neon tubing'; mats['neon']=neon
    shader=neon.node_tree.nodes['Principled BSDF']; shader.inputs['Emission Color'].default_value=(.54,.94,.78,1); shader.inputs['Emission Strength'].default_value=1.8
    sign(1.46,front+.05,top+2.36,1.24,4.40,'M\nO\nT\nE\nL','dark','neon')
    for xx in (.78,2.14):block('Luna / neon edges',xx,front+.055,top+.16,.08,.16,4.40,'sage')
    roof_unit(-.73,2.18,top+.10,1.32)

if __name__=='__main__': render_asset(__file__,'루나 네온 모텔',2,5,'motel',model)
