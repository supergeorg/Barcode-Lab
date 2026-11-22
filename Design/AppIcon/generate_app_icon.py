import sys
from PIL import Image, ImageDraw, ImageFilter
S=4  # supersample
N=1024*S
def px(v): return int(round(v*S))

def gradient(top,bottom):
    g=Image.new("RGB",(1,N))
    for y in range(N):
        t=y/(N-1)
        g.putpixel((0,y),tuple(int(top[i]+(bottom[i]-top[i])*t) for i in range(3)))
    return g.resize((N,N))

def rrect(d,x0,y0,x1,y1,r,fill):
    d.rounded_rectangle([px(x0),px(y0),px(x1),px(y1)],radius=px(r),fill=fill)

def glyph_mask():
    m=Image.new("L",(N,N),0); d=ImageDraw.Draw(m)
    # viewfinder brackets
    a,b=172,852; L=170; w=58; r=w/2
    for (cx,cy,sx,sy) in [(a,a,1,1),(b,a,-1,1),(a,b,1,-1),(b,b,-1,-1)]:
        # horizontal arm
        x0,x1=sorted([cx,cx+sx*L]); y0,y1=sorted([cy,cy+sy*w])
        rrect(d,x0,y0,x1,y1,r,255)
        x0,x1=sorted([cx,cx+sx*w]); y0,y1=sorted([cy,cy+sy*L])
        rrect(d,x0,y0,x1,y1,r,255)
    # QR code: 9x9 module grid in box 302..722
    o=302; u=420/9
    def mod(c,rw,size=1,rad=0.28):
        g=u*0.12
        rrect(d,o+c*u+g,o+rw*u+g,o+(c+size)*u-g,o+(rw+size)*u-g,u*rad*size,255)
    def finder(c,rw):
        x0=o+c*u; y0=o+rw*u; s=3*u
        rrect(d,x0,y0,x0+s,y0+s,u*0.9,255)
        k=u*0.62
        rrect(d,x0+k,y0+k,x0+s-k,y0+s-k,u*0.45,0)
        k=u*1.05
        rrect(d,x0+k,y0+k,x0+s-k,y0+s-k,u*0.3,255)
    finder(0,0); finder(6,0); finder(0,6)
    for c,rw in [(4,0),(4,1),(3,2),(5,2),(4,3),(0,4),(2,4),(6,4),(8,4),(1,3),(7,3),
                 (4,5),(5,6),(7,6),(8,6),(6,7),(4,7),(8,8),(5,8),(6,8),(3,8),(4,6),(7,5),(2,5)]:
        mod(c,rw)
    return m

def line_mask(pad=0):
    m=Image.new("L",(N,N),0); d=ImageDraw.Draw(m)
    rrect(d,236-pad,500-pad,788+pad,524+pad,12+pad,255)
    return m

def make(bg_top,bg_bot,fg,line,glow,out):
    img=gradient(bg_top,bg_bot)
    gm=glyph_mask(); lm=line_mask()
    # subtle shadow under glyph
    sh=gm.resize((512,512)).filter(ImageFilter.GaussianBlur(5)).resize((N,N)).point(lambda v:int(v*0.25))
    img.paste((0,0,0),(0,px(8)),sh) if False else None
    shadow=Image.new("L",(N,N),0); shadow.paste(sh,(0,px(10)))
    img.paste((0,0,0),mask=shadow)
    img.paste(fg,mask=gm)
    # gap around scan line so it reads on top of the code
    gap=line_mask(14)
    img.paste(bg_mid(bg_top,bg_bot),mask=gap)
    if glow:
        gl=lm.resize((512,512)).filter(ImageFilter.GaussianBlur(11)).resize((N,N)).point(lambda v:min(255,int(v*1.6)))
        img.paste(line,mask=gl)
    img.paste(line,mask=lm)
    img=img.resize((1024,1024),Image.LANCZOS)
    img.save(out)

def bg_mid(t,b): return tuple((t[i]+b[i])//2 for i in range(3))

d=sys.argv[1]
make((52,138,255),(16,82,224),(255,255,255),(255,69,58),True,d+"/AppIcon-Light.png")
make((44,44,48),(10,10,12),(100,170,255),(255,69,58),True,d+"/AppIcon-Dark.png")
make((0,0,0),(0,0,0),(255,255,255),(170,170,170),False,d+"/AppIcon-Tinted.png")
