# Panel prints. 1 px = 0.1 mm. Every plate: (left, bottom) origin, size in mm.
from PIL import Image,ImageDraw,ImageFont,ImageFilter
import numpy as np,json,math,sys,os
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from ckpath import WORK
os.chdir(WORK)
rng=np.random.default_rng(7)
FB='/usr/share/fonts/liberation/LiberationSansNarrow-Bold.ttf'
import os
if not os.path.exists(FB): FB='/usr/share/fonts/liberation/LiberationSans-Bold.ttf'
W=(214,218,212); BK=(33,35,37)
class Plate:
    def __init__(s,name,w,h,base=BK,out=None):
        s.out=out; s.name,s.w,s.h=name,w,h; s.im=Image.new('RGB',(int(w*10),int(h*10)),base); s.d=ImageDraw.Draw(s.im); s.leg=Image.new('L',s.im.size,0); s.ld=ImageDraw.Draw(s.leg)
        n=rng.normal(0,1,(int(h*10)//2+1,int(w*10)//2+1)); n=Image.fromarray(np.uint8(np.clip(128+n*26,0,255))).resize(s.im.size,3).filter(ImageFilter.GaussianBlur(1))
        a=np.asarray(s.im,float)+(np.asarray(n,float)[...,None]-128)*.13; s.im=Image.fromarray(np.uint8(a.clip(0,255))); s.d=ImageDraw.Draw(s.im)
        # machined edge: light on top, dark below
        X,Y=s.im.size; s.d.rectangle((0,0,X-1,Y-1),outline=(62,65,67),width=5); s.d.line((0,Y-3,X,Y-3),fill=(14,15,16),width=6)
    def xy(s,x,y): return x*10,(s.h-y)*10
    def text(s,x,y,t,size=3.2,col=W,rot=0,lit=True,anchor='mm'):
        f=ImageFont.truetype(FB,int(size*10*1.36*1.18)); X,Y=s.xy(x,y)
        if rot:
            b=f.getbbox(t); m=Image.new('L',(b[2]+8,b[3]+8),0); ImageDraw.Draw(m).text((4,4),t,font=f,fill=255); m=m.rotate(rot,expand=True,resample=3)
            p=(int(X-m.size[0]/2),int(Y-m.size[1]/2)); s.im.paste(col,p,m); 
            if lit: s.leg.paste(255,p,m)
        else:
            s.d.text((X,Y),t,font=f,fill=col,anchor=anchor,align='center'); 
            if lit: s.ld.text((X,Y),t,font=f,fill=255,anchor=anchor,align='center')
    def line(s,pts,w=.5,col=W,lit=True):
        p=[s.xy(*q) for q in pts]; s.d.line(p,fill=col,width=int(w*10),joint='curve')
        if lit: s.ld.line(p,fill=255,width=int(w*10),joint='curve')
    def screw(s,x,y,r=2.6):
        X,Y=s.xy(x,y); R=r*10
        s.d.ellipse((X-R-5,Y-R-5,X+R+5,Y+R+5),fill=(13,14,15)); s.d.ellipse((X-R,Y-R,X+R,Y+R),fill=(58,60,62)); s.d.ellipse((X-R+4,Y-R+5,X+R-3,Y+R-2),fill=(46,48,50))
        a=rng.uniform(0,math.pi); 
        for k in (0,math.pi/2): s.d.line((X-R*.62*math.cos(a+k),Y-R*.62*math.sin(a+k),X+R*.62*math.cos(a+k),Y+R*.62*math.sin(a+k)),fill=(12,12,13),width=6)
        s.d.arc((X-R,Y-R,X+R,Y+R),190,330,fill=(120,123,125),width=3)
    def screws(s,m=5,mid=()):
        for x in (m,s.w-m):
            for y in (m,s.h-m,*mid): s.screw(x,y)
    def hazard(s,x0,y0,x1,y1,p=5.4,edge=True):
        w,h=int((x1-x0)*10),int((y1-y0)*10); yy,xx=np.mgrid[0:h,0:w]; m=((xx+yy)/(p*20)%1)<.5
        a=np.where(m[...,None],(196,150,28),(24,24,25)).astype(float); a+=rng.normal(0,4,(h,w,1)); 
        g=Image.fromarray(np.uint8(np.clip(rng.normal(128,60,(h//40+2,w//40+2)),0,255))).resize((w,h),3); a*=(.86+.22*np.asarray(g,float)/255)[...,None]
        X,Y=s.xy(x0,y1); s.im.paste(Image.fromarray(np.uint8(a.clip(0,255))),(int(X),int(Y))); s.d=ImageDraw.Draw(s.im)
    def rect(s,x0,y0,x1,y1,fill=None,out=None,w=.4,r=1,lit=False):
        a=s.xy(x0,y1)+s.xy(x1,y0); s.d.rounded_rectangle(a,int(r*10),fill=fill,outline=out,width=int(w*10))
        if lit: s.ld.rounded_rectangle(a,int(r*10),outline=255,width=int(w*10))
    def recess(s,x0,y0,x1,y1,r=2,fill=(9,9,10)):
        s.rect(x0-.6,y0-.6,x1+.6,y1+.6,fill=(66,69,71),r=r+.6); s.rect(x0-.5,y0-.2,x1+.5,y1+.6,fill=(18,19,20),r=r+.4); s.rect(x0,y0,x1,y1,fill=fill,r=r)
    def save(s):
        a=np.asarray(s.im.convert('RGB'),float); h,w=a.shape[:2]
        g=Image.fromarray(np.uint8(np.clip(rng.normal(128,46,(h//60+3,w//60+3)),0,255))).resize((w,h),3); a*=((.95+.10*np.asarray(g,float)/255) if a.mean()>70 else (.90+.20*np.asarray(g,float)/255))[...,None]
        s.im=Image.fromarray(np.uint8(a.clip(0,255))); d=ImageDraw.Draw(s.im,'RGBA')
        for _ in range(int(s.w*s.h/260)):     # hairline scratches
            x,y=rng.uniform(0,w),rng.uniform(0,h); L=rng.uniform(15,110); t=rng.uniform(0,6.3); d.line((x,y,x+L*math.cos(t),y+L*math.sin(t)),fill=(170,174,176,int(rng.uniform(14,48))),width=2)
        s.im.save('dec/%s.png'%s.name); s.leg.save('dec/%s_leg.png'%s.name); PL[s.name]=(s.w,s.h,s.out)
PL={}
GY=(90,98,106)                       # structure paint, for printed covers
def tick(p,x,y,r0,r1,a,w=.45):       # radial mark, a = degrees clockwise from up
    q=math.radians(a); p.line([(x+r*math.sin(q),y+r*math.cos(q)) for r in (r0,r1)],w)
def arcline(p,x,y,r,a0,a1,w=.5): p.line([(x+r*math.sin(math.radians(a)),y+r*math.cos(math.radians(a))) for a in range(a0,a1+1,6)],w)
# ---- left wing, inboard: HOOK/STOVL key, gear lever, alternate extension, lights
p=Plate('L_in',76,410,out=[(0,0),(76,0),(76,410),(38,410),(0,348)])
for q in ((70,404),(6,340),(14,326),(60,330),(5,268),(71,272),(38,268),(5,160),(71,162),(40,158),(12,40),(64,42),(5,5),(71,5)): p.screw(*q,2.4 if q[0] in (5,6,70,71) else 1.7)
p.text(51,396,'HOOK / STOVL',2.9); p.rect(27,344,75,380,fill=(17,18,19),out=(70,73,75),w=.4,r=1)
p.recess(30,178,46,250,r=6); p.text(57,257,'UP',3.0); p.text(57,170,'DN',3.0)
for i,ch in enumerate('LDG GEAR'): p.text(58,242-i*8.2,ch,3.0)
p.text(38,143,'ALT GEAR',2.9); p.text(38,136,'EXTENSION',2.9)
p.text(38,84,'LAND / TAXI',2.9); p.text(38,77,'LIGHTS',2.9); p.text(38,34,'OFF',2.6); p.save()
# ---- left wing, outboard: jettison, tow mode, parking brake
p=Plate('L_out',62,232); p.hazard(3,128,59,186)
for q in ((6,226),(56,226),(31,226),(44,121),(56,6),(50,30)): p.screw(*q,2.4 if q[1] in (226,6) and q[0]!=31 else 1.7)
p.text(31,208,'EXT',2.9); p.text(12,192,'ALL',2.7); p.text(50,192,'SEL',2.7)
p.text(31,112,'TOW MODE',2.9); p.text(31,105.5,'STATUS',2.9); p.recess(17,82,47,99,r=.8,fill=(20,21,22))
for i in range(4):
    for k in range(2): p.rect(20+i*6.6,84.5+k*7,24+i*6.6,89+k*7,fill=(9,10,10),r=.5)
p.text(31,68,'PARKING BRAKE',2.9); p.text(31,20,'OFF',2.7); p.rect(8,3,46,12,fill=(12,13,14),out=(120,124,126),w=.35,r=.6); p.text(27,7.5,'RADIO CALL  BF-35',2.2,lit=False); p.save()
# ---- right wing, inboard: auto recovery on an otherwise plain plate
p=Plate('R_in',76,410,out=[(0,0),(76,0),(76,348),(38,410),(0,410)])
for q in ((6,404),(70,340),(10,330),(5,270),(71,290),(62,206),(20,198),(5,176),(71,160),(38,120),(5,5),(71,5),(30,52)): p.screw(*q,2.4 if q[0] in (5,6,70,71) else 1.7)
p.hazard(12,218,64,284); p.rect(28,228,48,276,fill=(20,21,22),r=1); p.save()
# ---- right wing, outboard: ground collision avoidance, electrical power
p=Plate('R_out',62,246)
for q in ((6,240),(56,240),(31,239),(5,150),(57,148),(12,20),(56,6),(6,6)): p.screw(*q,2.4 if q[1] in (240,6) else 1.7)
p.text(31,228,'AUTO GCAS',3.0); p.text(13,215,'OFF',2.5); p.text(49,215,'ON',2.5)
for a in (-45,45): tick(p,31,198,13.5,17.5,a)
p.line([(6,160),(56,160)],.35,(74,77,79),False); p.text(31,94,'OFF',2.6); p.text(31,76,'IPP',3.0); p.text(31,28,'OFF',2.6); p.save()
# ---- strip under the PCD: helmet display and panoramic display controls
p=Plate('P_top',206,46)
for q in ((5,41),(201,41),(70,42),(134,41)): p.screw(*q,1.7)
def rot4(x):
    for a,t,dx in ((-78,'OFF',-6),(-32,'NIGHT',-6),(20,'AUTO',5),(66,'DAY',5.5)):
        tick(p,x,20,10.6,14,a,.5); q=math.radians(a); p.text(x+18*math.sin(q)+dx*.35,20+17.2*math.cos(q),t,2.25)
for x,t in ((23,'BRT'),(88,'VIDEO\nBRT'),(116,'VIDEO\nCONT'),(188,'BRT')): p.text(x,38.5 if '\n' in t else 37.5,t,2.3)
rot4(56); rot4(155)
def brk(x0,x1,t):
    m=(x0+x1)/2; p.line([(x0,9),(x0,4.5),(m-7,4.5)],.5); p.line([(m+7,4.5),(x1,4.5),(x1,9)],.5); p.text(m,4.5,t,2.6)
brk(16,125,'HMD'); brk(136,196,'MFD'); p.save()
# ---- master arm and the radio volume knobs
p=Plate('P_arm',92,86); [p.screw(*q,2.4) for q in ((5,81),(87,81),(5,5),(87,5))]; [p.screw(*q,1.6) for q in ((22,58),(70,18),(80,72))]
p.text(26,76,'A',3.0); p.text(6,53,'B',3.0); p.text(24,23,'C/BUR',2.7); p.text(67,62.5,'MASTER',2.7); p.text(66,25,'OFF',2.6); p.save()
def cover(n,w,h,sc,txt=(),base=GY,**k):
    p=Plate(n,w,h,base=base,**k)
    for q in sc: p.screw(*q)
    for t in txt: p.text(*t)
    return p
cover('P_cov',158,84,((6,78),(152,78),(152,8),(6,8),(152,46))).save()
p=Plate('P_bay',44,50); [p.screw(*q,2.0) for q in ((4,46),(40,46),(4,4),(40,4))]; p.text(22,45,'WPN BAY',2.9); p.text(22,38.5,'OPEN',2.6); p.text(22,7.5,'CLOSE',2.6); p.save()
import math as _m
p=Plate('P_adj',13,56,base=(150,156,160),out=[(6.5+6.5*_m.sin(a),28+28*_m.cos(a)) for a in [2*_m.pi*k/28 for k in range(28)][::-1]]); p.text(6.5,28,'PEDAL ADJ',3.6,(40,44,48),rot=90,lit=False); p.save()
p=Plate('P_vent',62,58); [p.screw(*q,2.6) for q in ((6,6),(56,6),(6,52),(56,52))]; p.save()
for n,t in (('S_aln','ALIGN'),('S_brt','BRT')): p=Plate(n,19,8.5,base=(20,21,23)); p.text(9.5,4.2,t,2.6); p.save()
# ---- left console (image up = forward)
p=Plate('C_thr',88,650); p.recess(35,236,49,588,r=5,fill=(6,6,7))
for x in (25,59): p.line([(x,50),(x,642)],.45,(14,15,16),False); p.line([(x+.7,50),(x+.7,642)],.25,(66,69,72),False)
p.line([(0,46),(88,46)],.6,(12,12,13),False)
for y in (62,140,222,300,372,446,520,600,642): p.screw(64,y,1.7); p.screw(83,y+(9 if y<600 else 0),1.7)
for y in (222,300,372,446,520,600): p.screw(20,y+14,1.7)
for q in ((8,22),(80,22),(44,24)): p.screw(*q,3.2)
p.text(14,199,'PASSIVE',2.6); p.text(14,132,'ACTIVE',2.6); p.recess(20,206,23,209,r=1.4); arcline(p,14,96,9.5,-120,10); p.text(14,78,'FRICTION',2.5); p.save()
p=Plate('C_rud',38,212)
for q in ((5,206),(33,207),(5,6),(33,6)): p.screw(*q,2.4)
for q in ((19,206),(8,46),(28,40)): p.screw(*q,1.6)
p.text(19,172,'RUDDER',2.7); p.text(7,160,'L',2.8); p.text(31,160,'R',2.8); p.text(19,121,'FCS/ENG',2.6); p.text(19,115,'RESET',2.6); arcline(p,19,96,7,-150,150,.45); p.line([(19,60),(19,64)],.5); p.line([(17,62),(21,62)],.5); p.save()
p=Plate('C_cnp',36,34,base=GY); p.text(18,29,'CANOPY',2.6,(20,22,24)); p.text(18,4,'CLOSE',2.2,(20,22,24)); p.save()
p=Plate('C_L',96,656,base=GY)
for q in ((88,648),(88,470),(8,560),(88,330),(8,300),(88,40),(8,20),(50,300)): p.screw(*q,2.0)
p.line([(0,286),(96,286)],.5,(40,46,53),False); p.recess(40,392,46,520,r=2.5,fill=(8,9,10)); p.text(62,522,'MAX',2.5,(20,22,24),rot=90); p.text(62,456,'DEFOG',2.8,(20,22,24),rot=90); p.text(62,390,'MIN',2.5,(20,22,24),rot=90); p.line([(54,398),(54,514)],.4,(20,22,24)); p.save()
p=Plate('C_eng',64,196,out=[(0,0),(64,0),(64,184),(52,196),(12,196),(0,184)])
for q in ((54,186),(10,186),(54,120),(8,108),(56,10),(8,10)): p.screw(*q,2.0)
p.text(28,170,'VS',2.9); p.text(28,163,'BIT',2.9); p.text(32,96,'ENGINE',3.0); p.text(14,86,'RUN',2.7); p.text(51,86,'OFF',2.7); p.save()
p=Plate('C_bos',42,150)
for q in ((5,144),(37,145),(5,5),(37,5)): p.screw(*q,2.0)
p.text(21,143,'BOS',2.7); p.text(21,104,'NORM',2.5); p.text(7,72,'TEST',2.3,rot=90); p.hazard(3,42,13,58,3); p.text(21,26,'AUTO',2.5); p.text(7,26,'MAX',2.3,rot=90); p.save()
p=Plate('C_kit',15,128,base=(26,27,28)); p.text(7.5,64,'KIT RELEASE',5.2,rot=90); p.save()
# ---- right console
p=Plate('C_stk',122,420)
for q in ((5,414),(117,414),(5,300),(5,190),(117,190),(5,6),(117,6)): p.screw(*q,2.2)
p.save()
p=Plate('C_act',34,96); p.text(17,90,'PASSIVE',2.5); p.text(17,7,'ACTIVE',2.5); p.screw(29,16,1.5); p.save()
p=Plate('C_R',96,656,base=GY)
for q in ((8,648),(88,648),(30,520),(88,430),(8,400),(88,300),(8,190),(88,170),(50,16)): p.screw(*q,2.2)
p.line([(0,440),(96,440)],.5,(40,46,53),False); p.line([(0,196),(96,196)],.5,(40,46,53),False); p.save()
p=Plate('C_int',70,150)
for q in ((6,144),(64,144),(6,6),(64,6)): p.screw(*q,2.0)
p.text(35,136,'INT LIGHTS',2.9); arcline(p,35,92,16,-120,60,.5)
for a,t in ((-120,'AUTO'),(-60,'OFF'),(0,'DIM'),(60,'BRT')): tick(p,35,92,14,18,a); q=math.radians(a); p.text(35+24*math.sin(q),92+22*math.cos(q),t,2.3)
p.text(35,44,'HUD COLOR',2.5); p.text(35,8,'IR',2.4); p.save()
p=Plate('C_edt',78,120,base=(24,25,27)); p.text(39,12,'EDTC',3.6); p.line([(0,60),(78,60)],.4,(12,12,13),False); p.save()
p=Plate('S_safe',26,30,base=(206,208,204),out=[(6,0),(20,0),(26,30),(0,30)]); p.text(13,17,'SAFE',5.0,(16,17,18),lit=False); p.save()
# buckle print (centre-text on arc)
p=Plate('buckle',90,90,base=(52,52,44))
def arc(t,r,a0,step):
    for i,ch in enumerate(t):
        a=math.radians(a0-i*step); p.text(45+r*math.cos(a),45+r*math.sin(a),ch,6.2,(206,204,186),rot=math.degrees(a)-90,lit=False)
arc('PUSH BUTTON',31,158,13.6); arc('TURN TO RELEASE',31,-12,11.2); p.save()
json.dump(PL,open('dec/sizes.json','w'))
S=[Image.open('dec/%s.png'%n) for n in PL]; w=sum(i.size[0]//4+10 for i in S); T=Image.new('RGB',(w,1700),(90,90,90)); x=0
for i in S: j=i.resize((i.size[0]//4,i.size[1]//4),3); T.paste(j,(x,0)); x+=j.size[0]+10
T.save('dec/sheet.png'); print(T.size)
