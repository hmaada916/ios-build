"""زخارف المصحف: إطار اسم السورة وحبة رقم الصفحة. رسم متجهي خاص بالتطبيق. الناتج ornaments.json
كل طبقة: d مسار مطلق M/L/C/Z، f لون التعبئة، s لون الخط (plate/soft/deep/line)، w سماكته.   python3 -I ornaments.py <الإخراج>
"""
import json, math, re, sys
F=lambda v:('%.1f'%v).rstrip('0').rstrip('.')
class Pen:
    def __init__(s): s.o=[]
    def M(s,x,y): s.o.append(f'M{F(x)} {F(y)}'); return s
    def L(s,x,y): s.o.append(f'L{F(x)} {F(y)}'); return s
    def C(s,*a): s.o.append('C'+' '.join(F(v) for v in a)); return s
    def Z(s): s.o.append('Z'); return s
    def d(s): return ''.join(s.o)
def tf(d,f):
    out=[]
    for c,a in re.findall(r'([MLCZ])([^MLCZ]*)',d):
        n=[float(x) for x in a.split()]; q=[]
        for i in range(0,len(n),2): q+=f(n[i],n[i+1])
        out.append(c+' '.join(F(v) for v in q))
    return ''.join(out)
def mirx(d,w): return tf(d,lambda x,y:(w-x,y))
def miry(d,h): return tf(d,lambda x,y:(x,h-y))
def circle(cx,cy,r):
    k=.5523*r
    return Pen().M(cx+r,cy).C(cx+r,cy+k,cx+k,cy+r,cx,cy+r).C(cx-k,cy+r,cx-r,cy+k,cx-r,cy).C(cx-r,cy-k,cx-k,cy-r,cx,cy-r).C(cx+k,cy-r,cx+r,cy-k,cx+r,cy).Z().d()
def petals(cx,cy,r0,r1,n,w,rot=0):
    o=''
    for i in range(n):
        a=rot+i*2*math.pi/n
        def p(r,t): return cx+r*math.cos(a+t),cy+r*math.sin(a+t)
        q=Pen().M(*p(r0,0)); mid=(r0+r1)*.55
        q.C(*p(mid*.7,w*1.1),*p(r1*.86,w*.95),*p(r1,0)).C(*p(r1*.86,-w*.95),*p(mid*.7,-w*1.1),*p(r0,0)).Z(); o+=q.d()
    return o
# ورقة على غصن: شكل قطرة ملتف
def leaf(x,y,ang,l,w):
    c,s=math.cos(ang),math.sin(ang)
    def p(a,b): return x+a*c-b*s,y+a*s+b*c
    return Pen().M(*p(0,0)).C(*p(l*.25,-w),*p(l*.75,-w*1.05),*p(l,0)).C(*p(l*.72,w*.25),*p(l*.35,w*.55),*p(0,0)).Z().d()
def spiral(cx,cy,r,a0,turns,cw=1,shrink=.22):
    # خط حلزوني بأقواس بيزيه
    n=int(turns*4); q=Pen(); r1=r; a=a0
    def pt(rr,aa): return cx+rr*math.cos(aa),cy+rr*math.sin(aa)
    q.M(*pt(r1,a))
    for i in range(n):
        r2=r1*(1-shrink); b=a+cw*math.pi/2; k=.5523
        x0,y0=pt(r1,a);x3,y3=pt(r2,b)
        t0=(-math.sin(a)*cw,math.cos(a)*cw);t1=(-math.sin(b)*cw,math.cos(b)*cw)
        q.C(x0+t0[0]*k*r2,y0+t0[1]*k*r2,x3-t1[0]*k*r1,y3-t1[1]*k*r1,x3,y3); r1=r2;a=b
    return q.d(),pt(r1,a),a
W,H=900,100
def lobes(cx,cy,r,a0,a1,n,k=1.25,base=None):
    """حافة مفصّصة على قوس"""
    P=lambda rr,a:(cx+rr*math.cos(a),cy+rr*math.sin(a)); st=(a1-a0)/n
    q=Pen().M(*P(r,a0))
    for i in range(n):
        x=a0+i*st; h=r*abs(st)*.62*k
        q.C(*P(r+h,x+st*.02),*P(r+h,x+st*.98),*P(r,x+st))
    return q
L=lambda d,f=None,s=None,w=0:dict(d=d,f=f,s=s,w=w)
def strap(d,w=6.6,g=2.0): return [L(d,None,'line',w),L(d,None,'deep',w-g)]
def bulb(x,y,r): return circle(x,y,r)
def band():
    rr=lambda i,r:Pen().M(i+r,i).L(W-i-r,i).C(W-i-r*.45,i,W-i,i+r*.45,W-i,i+r).L(W-i,H-i-r).C(W-i,H-i-r*.45,W-i-r*.45,H-i,W-i-r,H-i).L(i+r,H-i).C(i+r*.45,H-i,i,H-i-r*.45,i,H-i-r).L(i,i+r).C(i,i+r*.45,i+r*.45,i,i+r,i).Z().d()
    cx,cy,ax=131.6,50,47.7
    quad=lambda d:(lambda e:e+tf(e,lambda x,y:(2*cx-x,y)))(d+miry(d,H))
    both=lambda d:d+mirx(d,W)
    lens=lambda d:d+tf(d,lambda x,y:(2*ax-x,y))        # طرفين الجديلة حول العين
    Q=lambda d:both(quad(d))
    # الجديلة: من لفّة الركن، تعلى، تنزل حول العين، وتصير معيّن الوردة
    og=Pen().M(cx,21).C(130.5,15,126,10.8,119,9.5).C(112,8.5,102,10.5,96,18).C(88,28,85,39.5,71,44).C(60,47.6,50.5,46.5,44.8,40).C(39,33,39.6,23,45,16).C(49.5,10.3,57.5,8.6,63,12).C(68,15.5,71,20.5,76,17.5).C(78.5,16,80,14.5,82.5,13.5)
    # الطرف الثاني للجديلة: نفسه معكوس، ويلف ورا ويلتقي بالأول
    twin=tf(Pen().M(71,44).C(60,47.6,50.5,46.5,44.8,40).C(39,33,39.6,23,45,16).C(49.5,10.3,57.5,8.6,63,12).C(68,15.5,71,20.5,76,17.5).C(78.5,16,80,14.5,82.5,13.5).d(),lambda x,y:(2*ax-x,y))
    fill=Pen().M(56,50).C(64,49,68,46,73,43.5).C(85,39.5,88,28,96,18).C(102,10.5,112,8.5,119,9.5).C(126,10.8,130.5,15,cx,21).L(cx,50).Z().d()
    al=Pen().M(ax,17.5).C(53,24,53,32,ax,39.5).C(42.4,32,42.4,24,ax,17.5).Z().d()
    hook=Pen().M(36.5,18.5).C(33.5,25,29.5,28.5,24.5,29.8).C(26,32,28.5,32.6,30.5,32).C(31.5,35.6,37.5,35,39.5,27).Z().d()+Pen().M(17.5,17.5).C(21,19,21.5,24,20.6,27).C(25.5,26.5,28.5,21,29,17).Z().d()
    edge=Pen().M(13.6,22.5).C(12.6,34,16,43.5,26.5,43.4).C(29.5,39.5,25,36.6,22.6,39.6).C(17.6,36.5,15,30,13.6,22.5).Z().d()
    # ورق أكانثوس على ظهر المعيّن
    ac=''.join(Pen().M(78.2+i*3.6,38.2-i*4.9).C(81.5+i*3.6,37.5-i*4.9,83.3+i*3.6,40-i*4.7,82.6+i*3.6,42.6-i*4.6).d() for i in range(5))
    ac+=Pen().M(104,24.5).C(99,18.5,104,12.5,113,12).d()+Pen().M(108.5,24).C(104.5,19.5,107,15.5,113.5,14).d()
    ros=lobes(cx,cy,28.6,math.pi/8,2*math.pi+math.pi/8,16,1.1).Z().d()
    pet=petals(cx,cy,1.5,30.6,8,.40,0)
    # الخرطوش: كسرات متدرجة لين ما توصل الإطار
    def cart(i):
        P=[(240,50-7+i*1.1),(247,40+i,250,30+i*.9,254.5,29.5+i),(265,33+i,271,22+i,279.5,14.5+i),(285,10+i,291,10.5+i,297,18.5+i),(299,9+i,303,1+i,313,.6+i)]
        pts=[(p[-2],p[-1]) for p in P]
        full=Pen().M(233+i,50).L(*P[0])
        for c in P[1:]: full.C(*c)
        full.L(W-313,.6+i)
        for k in range(len(P)-1,0,-1):
            c=P[k]; full.C(W-c[2],c[3],W-c[0],c[1],W-pts[k-1][0],pts[k-1][1])
        full.L(W-233-i,50).L(W-P[0][0],H-P[0][1])
        for c in P[1:]: full.C(W-c[0],H-c[1],W-c[2],H-c[3],W-c[4],H-c[5])
        full.L(313,H-.6-i)
        for k in range(len(P)-1,0,-1):
            c=P[k]; full.C(c[2],H-c[3],c[0],H-c[1],pts[k-1][0],H-pts[k-1][1])
        return full.Z().d()
    o=[L(rr(.8,9),'deep','line',1.2),L(rr(5.2,5.4),'plate','line',1.1)]
    o+=[L(Q(fill),'soft'),L(Q(lens(al)),'soft','line',.9)]
    o+=[L(Q(lens(hook)),'deep','line',.9),L(both(edge+miry(edge,H)),'deep','line',.9)]
    o+=strap(Q(twin),6.4,2.0)+strap(Q(og.d()),6.4,2.0)
    o+=[L(Q(ac),None,'line',1.0)]
    o+=[L(Q(lens(circle(12.2,13.2,3.9)+circle(38.4,22,3.6))),'deep','line',1.0),L(Q(lens(circle(12.2,13.2,3)+circle(38.4,22,2.7))),'deep')]
    o+=[L(both(ros),'plate','line',1.1),L(both(pet),'deep','line',1.1),L(both(circle(cx,cy,5)),'line')]
    o+=[L(cart(0),'deep','line',1.2),L(cart(5),'deep','line',1.1)]
    o+=[L(both(circle(233,50,7.4)),'soft','line',1.1)]
    return dict(w=W,h=H,l=o)
def pill():
    w,h=148,56
    st=lambda i:Pen().M(24+28,i).L(w-52,i).C(w-52+(28-i)*.5523,i,w-24-i,28-(28-i)*.5523,w-24-i,28).C(w-24-i,28+(28-i)*.5523,w-52+(28-i)*.5523,h-i,w-52,h-i).L(52,h-i).C(52-(28-i)*.5523,h-i,24+i,28+(28-i)*.5523,24+i,28).C(24+i,28-(28-i)*.5523,52-(28-i)*.5523,i,52,i).Z().d()
    og=Pen().M(56,1.2).C(34,1.2,16,12,7,28).C(16,44,34,54.8,56,54.8)
    fan=lobes(12,28,8.5,math.pi*.5,math.pi*1.5,5,1.1).Z().d()
    lf=leaf(14,27,-.85,17,4.2); lf+=miry(lf,h)
    two=lambda d:d+mirx(d,w)
    return dict(w=w,h=h,l=[L(two(fan),'plate','line',1.4),L(two(og.d()),'deep','line',1.5),L(two(lf),'plate','line',1.1),L(two(circle(9.5,28,3)),'line'),L(st(1.4),'deep','line',1.5),L(st(5.2),None,'line',1.0)])
if __name__=='__main__': json.dump(dict(band=band(),pill=pill()),open(sys.argv[1],'w'),separators=(',',':'))
