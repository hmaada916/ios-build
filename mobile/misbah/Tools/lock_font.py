# خط ودجت القفل: من Alexandria (OFL) بحروف أقل، ونقطتين أعرض مثل الأرقام
import sys, os
from fontTools.ttLib import TTFont
from fontTools import subset
out=sys.argv[1]; os.makedirs(out,exist_ok=True)
P=lambda w,n:f'alx/package/{w}{n}/Alexandria_{w}{n}.ttf'
# وزن بين وزنين: نفس النقاط، فيكفي متوسطها
SRC={'Light':(P(200,'ExtraLight'),P(300,'Light'),.5,300),'Regular':(P(300,'Light'),P(400,'Regular'),.5,400),'SemiBold':(P(600,'SemiBold'),None,0,600)}
def mix(a,b,k):
    ga,gb=a['glyf'],b['glyf']; bad=0
    for n in a.getGlyphOrder():
        x,y=ga[n],gb[n]
        if x.isComposite():
            for p,q in zip(x.components,y.components): p.x=round(p.x+(q.x-p.x)*k); p.y=round(p.y+(q.y-p.y)*k)
        elif x.numberOfContours>0:
            if len(x.coordinates)!=len(y.coordinates): bad+=1; continue
            for i,(p,q) in enumerate(zip(list(x.coordinates),list(y.coordinates))): x.coordinates[i]=(round(p[0]+(q[0]-p[0])*k),round(p[1]+(q[1]-p[1])*k))
        aw,al=a['hmtx'][n]; a['hmtx'][n]=(round(aw+(b['hmtx'][n][0]-aw)*k),al)
    for n in a.getGlyphOrder(): ga[n].recalcBounds(ga); a['hmtx'][n]=(a['hmtx'][n][0],getattr(ga[n],'xMin',0) or 0)
    print('mixed, bad',bad)
U=[ord(c) for c in ' 0123456789:-/.,،؛؟!()«»%+✓']+list(range(0x621,0x660))+[0x670,0x671,0x20,0xA0,0x200C,0x200D,0x200E,0x200F,0x640,0x2013,0x2014]
for k,(p,p2,mk,w) in SRC.items():
    t=TTFont(p)
    if p2: mix(t,TTFont(p2),mk)
    o=subset.Options(); o.layout_features=['ccmp','fina','init','medi','isol','rlig','liga','locl','mark','mkmk','kern','tnum','pnum','calt']; o.name_IDs=['*']; o.notdef_outline=True; o.hinting=False
    s=subset.Subsetter(o); s.populate(unicodes=U); s.subset(t)
    cm=t.getBestCmap(); g=t['glyf']; gs=t.getGlyphSet()
    c=cm[ord(':')]; gl=g[c]; adv=470; w0=gl.xMax-gl.xMin; dx=round((adv-w0)/2)-gl.xMin
    top=g[cm[ord('5')]].yMax; dy=round((top-(gl.yMax-gl.yMin))/2)-gl.yMin
    if gl.isComposite():
        for q in gl.components: q.x+=dx; q.y+=dy
    else: gl.coordinates.translate((dx,dy))
    gl.recalcBounds(g); t['hmtx'][c]=(adv,gl.xMin)
    fam,ps=f'Nazm Lock {k}',f'NazmLock-{k}'
    n=t['name']; keep={0:n.getDebugName(0),13:n.getDebugName(13),14:n.getDebugName(14)}
    n.names=[]
    for i,v in {**keep,1:fam,2:'Regular',3:ps+';1.0',4:fam,5:'Version 1.000; based on Alexandria',6:ps}.items(): n.setName(v,i,3,1,0x409); n.setName(v,i,1,0,0)
    t['OS/2'].usWeightClass=w
    for x in ('DSIG','STAT'): 
        if x in t: del t[x]
    t.save(f'{out}/{ps}.ttf'); print(ps,os.path.getsize(f'{out}/{ps}.ttf'),'colon',c,gl.yMin,gl.yMax,'digit',top,'h',t['hhea'].ascent,t['hhea'].descent)
    miss=[hex(u) for u in U if u not in cm]; print(' missing',miss)
