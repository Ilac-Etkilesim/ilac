"""Uygulama ikonunu (kalp icinde kapsul) Android mipmap klasorlerine uretir.

Kullanim (depo kokunden, Pillow gerekir):
  python tool/uygulama_ikonu.py android/app/src/main/res onizleme-512.png onizleme-daire.png

Son iki arguman yalnizca goz kontrolu icin onizleme dosyalaridir; depoya eklenmez.
"""
import sys, os, math
from PIL import Image, ImageDraw
NAVY=(0x19,0x34,0x5E,255); BLUE=(0x24,0x69,0xCE,255); LIGHT=(0x85,0xB7,0xEB,255); WHITE=(255,255,255,255)
S=2160; U=S/108
def art(scale, bg):
    """108 birimlik tuvalde kalp + kapsul; scale merkeze gore kucultur."""
    im=Image.new('RGBA',(S,S),bg); d=ImageDraw.Draw(im)
    def p(x,y): return ((54+(x-54)*scale)*U,(54+(y-54)*scale)*U)
    def circ(cx,cy,r,f):
        x,y=p(cx,cy); rr=r*scale*U; d.ellipse((x-rr,y-rr,x+rr,y+rr),fill=f)
    r=19; cy=42; cxl,cxr=38,70; tip=(54,90)
    circ(cxl,cy,r,WHITE); circ(cxr,cy,r,WHITE)
    # alt uc: dairelere teget dogrular
    def tangent(cx,side):
        dx,dy=tip[0]-cx,tip[1]-cy; L=math.hypot(dx,dy); a=math.atan2(dy,dx); b=math.acos(r/L)
        t=a+side*b; return (cx+r*math.cos(t),cy+r*math.sin(t))
    tl=tangent(cxl,+1); tr=tangent(cxr,-1)
    d.polygon([p(*tl),p(cxl,cy),p(54,cy+8),p(cxr,cy),p(*tr),p(*tip)],fill=WHITE)
    # kapsul
    w,h=40*scale*U,17*scale*U; pad=int(w)
    c=Image.new('RGBA',(pad*2,pad*2),(0,0,0,0)); cd=ImageDraw.Draw(c)
    x0,y0=pad-w/2,pad-h/2
    m=Image.new('L',c.size,0); ImageDraw.Draw(m).rounded_rectangle((x0,y0,x0+w,y0+h),radius=h/2,fill=255)
    cd.rectangle((x0,y0,pad,y0+h),fill=LIGHT); cd.rectangle((pad,y0,x0+w,y0+h),fill=BLUE)
    c.putalpha(m); c=c.rotate(45,resample=Image.BICUBIC)
    cx,cyy=p(54,51); im.alpha_composite(c,(int(cx-pad),int(cyy-pad)))
    return im
def rounded(im,rad):
    m=Image.new('L',im.size,0); ImageDraw.Draw(m).rounded_rectangle((0,0,im.size[0]-1,im.size[1]-1),radius=rad,fill=255)
    out=Image.new('RGBA',im.size,(0,0,0,0)); out.paste(im,(0,0),m); return out
res=sys.argv[1]
legacy=rounded(art(0.92,NAVY),24*U)
fg=art(0.62,(0,0,0,0))
for name,px in [('mdpi',48),('hdpi',72),('xhdpi',96),('xxhdpi',144),('xxxhdpi',192)]:
    dd=os.path.join(res,'mipmap-'+name); os.makedirs(dd,exist_ok=True)
    legacy.resize((px,px),Image.LANCZOS).save(os.path.join(dd,'ic_launcher.png'),optimize=True)
    f=px*108//48
    fg.resize((f,f),Image.LANCZOS).save(os.path.join(dd,'ic_launcher_foreground.png'),optimize=True)
# Bildirim ikonu: Android durum cubugunda yalnizca seffaflik kullanilir,
# bu yuzden beyaz kalp ve icinde oyulmus kapsul.
notif=art(1.3,(0,0,0,0))
a=notif.split()[3].point(lambda v:v)
import PIL.ImageChops as IC
r_,g_,b_,_=notif.split()
beyaz=IC.darker(IC.darker(r_,g_),b_).point(lambda v:255 if v>235 else 0)
notif=Image.merge('RGBA',(Image.new('L',notif.size,255),)*3+(IC.multiply(a,beyaz),))
for name,px in [('mdpi',24),('hdpi',36),('xhdpi',48),('xxhdpi',72),('xxxhdpi',96)]:
    dd=os.path.join(res,'drawable-'+name); os.makedirs(dd,exist_ok=True)
    notif.resize((px,px),Image.LANCZOS).save(os.path.join(dd,'ic_notification.png'),optimize=True)
notif.resize((384,384),Image.LANCZOS).save(sys.argv[3].replace('.png','-bildirim.png'))
legacy.resize((512,512),Image.LANCZOS).save(sys.argv[2])
# uyarlanabilir ikonun daire maskeli onizlemesi
full=Image.new('RGBA',(S,S),NAVY); full.alpha_composite(fg)
cm=Image.new('L',(S,S),0); k=18*U; ImageDraw.Draw(cm).ellipse((k,k,S-k,S-k),fill=255)
pv=Image.new('RGBA',(S,S),(240,240,240,255)); pv.paste(full,(0,0),cm); pv.crop((int(k),int(k),int(S-k),int(S-k))).resize((384,384),Image.LANCZOS).save(sys.argv[3])
