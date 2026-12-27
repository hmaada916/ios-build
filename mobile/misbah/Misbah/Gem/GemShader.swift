/// خامة الأحجار (Metal). تنترجم وقت التشغيل عشان ما نحتاج أدوات Metal وقت البناء.
/// كل خرزة مربع واحد، والكرة والضوء جوّاها محسوبة بكل بكسل.
let gemShaderSource = """
#include <metal_stdlib>
using namespace metal;
struct Gem { float4 rect; float4 axis; float4 misc; float4 deep; float4 body; float4 glow; };
struct VOut { float4 pos [[position]]; float2 uv; uint id [[flat]]; };
struct U { float2 size; float scale; float time; };

vertex VOut gem_v(uint vid [[vertex_id]], uint iid [[instance_id]], constant Gem *g [[buffer(0)]], constant U &u [[buffer(1)]]) {
  float2 a = float2(vid & 1 ? 1. : -1., vid & 2 ? 1. : -1.);
  Gem m = g[iid]; int kind = int(m.body.w + .5);
  float ext = kind == 0 ? m.misc.x : (kind == 1 ? 1. : 1.03);
  float2 ax = m.axis.xy, pr = float2(-ax.y, ax.x);
  float2 p = m.rect.xy + (ax * a.x * m.rect.w + pr * a.y * m.rect.z) * ext;
  VOut o; o.pos = float4(p.x / u.size.x * 2. - 1., 1. - p.y / u.size.y * 2., 0., 1.);
  o.uv = kind == 1 ? a : (ax * a.x + pr * a.y) * ext; o.uv.y *= kind == 1 ? 1. : -1.; o.id = iid; return o;
}
static float h3(float3 p){ p = fract(p * float3(.1031,.1030,.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
static float vn(float3 p){ float3 i = floor(p), f = fract(p); f = f*f*(3.-2.*f);
  return mix(mix(mix(h3(i),h3(i+float3(1,0,0)),f.x),mix(h3(i+float3(0,1,0)),h3(i+float3(1,1,0)),f.x),f.y),
             mix(mix(h3(i+float3(0,0,1)),h3(i+float3(1,0,1)),f.x),mix(h3(i+float3(0,1,1)),h3(i+float3(1,1,1)),f.x),f.y),f.z); }
static float fbm(float3 p){ return vn(p)*.62 + vn(p*2.3+7.)*.38; }
static float3 rot(float3 v, float3 k, float a){ float c = cos(a), s = sin(a); return v*c + cross(k,v)*s + k*dot(k,v)*(1.-c); }
static float box(float2 p, float2 b, float s){ float2 d = abs(p)-b; return (1.-smoothstep(-s,s,d.x))*(1.-smoothstep(-s,s,d.y)); }
static float3 env(float3 d, float3 glow){
  float3 c = mix(float3(.012,.014,.02), float3(.05,.055,.07), smoothstep(-.6,.9,d.y));
  float2 a = d.xy/(abs(d.z)+.35); float f = step(-.2,d.z);
  c += float3(1.,.97,.92)*2.6*box(a-float2(-.62,.95),float2(.34,.26),.05)*f;
  c += float3(.8,.9,1.)*.9*box(a-float2(1.25,.1),float2(.07,.75),.05)*f;
  return c + glow*.5*smoothstep(-.35,-.95,d.y);
}
fragment float4 gem_f(VOut in [[stage_in]], constant Gem *g [[buffer(0)]], constant U &u [[buffer(1)]]) {
  Gem m = g[in.id]; float2 p = in.uv; int kind = int(m.body.w + .5);
  float3 uDeep = m.deep.rgb, uBody = m.body.rgb, uGlow = m.glow.rgb; float alpha = m.deep.w;
  if (kind == 0) { // هالة
    float r = length(p); float E = m.misc.x; float k = exp(-r*r*.95)*.55 + exp(-r*r*.32)*.16; k *= smoothstep(E, min(1.2,E*.55), r);
    return float4(pow(uGlow, float3(.6))*k*m.glow.w, 0.); }
  if (kind == 1) { // خيط
    float s = sqrt(max(0.,1.-p.y*p.y)); float tw = .5+.5*sin(p.x*m.misc.x+p.y*2.4);
    float3 c = mix(float3(.05,.04,.035), uGlow*.55+.18, s*(.35+.5*tw)*smoothstep(1.2,-.8,p.y+.2));
    return float4(c*alpha, alpha); }
  float r2 = dot(p,p), r = sqrt(r2); if (r >= 1.) return float4(0.);
  float uSpin = m.axis.z, uLit = m.axis.w, uSeed = m.misc.x, uPearl = m.misc.y, uFleck = m.misc.z, uCloud = m.misc.w;
  float aa = 1.6/(m.rect.z*u.scale); float al = (1.-smoothstep(1.-aa,1.,r))*alpha;
  float3 n = float3(p, sqrt(1.-r2)), V = float3(0,0,1), L = normalize(float3(-.45,.72,.55));
  float3 T = float3(m.axis.x,-m.axis.y,0.), S = float3(m.axis.y,m.axis.x,0.);
  float fr = .04+.96*pow(1.-n.z,5.);
  float3 rd = refract(-V,n,1./1.52); float len = -2.*dot(rd,n), st = len/5., tr = 1.; float3 acc = 0.;
  for (int i=0;i<5;i++) { float3 q = n+rd*st*(float(i)+.5); float3 w = rot(q,S,-uSpin)+uSeed*17.3;
    float v = fbm(w*2.2+float3(0.,0.,vn(w*1.3)*1.6)); float den = smoothstep(.42,.72,v)*uCloud;
    float depth = clamp(dot(q,L)*.5+.5,0.,1.), c = length(q);
    float opp = pow(clamp(dot(normalize(q+.001),-L)*.5+.5,0.,1.),3.)*smoothstep(.2,1.,c);
    float3 e = uDeep*(.18+.4*depth)+uBody*(opp*1.7+den*(.2+.75*depth))+uGlow*(opp*opp*1.5);
    float3 o = q-float3(.10,-.22,.05); e += uBody*uLit*(.9*exp(-dot(o,o)*3.)+.1)*(.3+1.2*v);
    float a = .16+den*.55; acc += tr*e*a*st*1.7; tr *= exp(-a*st*1.5); }
  float3 wn = rot(n,S,-uSpin);
  float3 col = acc*.62 + env(rd,uGlow)*uBody*tr*.5;
  float2 lp = n.xy-float2(.26,-.40); float body = smoothstep(1.02,.25,r); col *= .16+.95*body*body;
  col += uGlow*exp(-dot(lp,lp)*4.2)*.42*(1.-uPearl)*(.55+.9*fbm(wn*2.4+uSeed*5.));
  float2 cp = n.xy-float2(.05,-.12); float core = exp(-dot(cp,cp)*3.4);
  col += (uGlow*core*core*1.6+uBody*core*.75)*uLit*(.6+.8*fbm(wn*2.+uSeed*3.))*(1.-uPearl*.4);
  col += uBody*pow(1.-n.z,1.6)*uLit*.10;
  if (uPearl > 0.) { float k = dot(n,L)*.5+.5; float3 ir = .5+.5*cos(6.283*(n.z*.9+float3(0.,.33,.62)+wn.y*.12));
    float3 pc = mix(uDeep,uBody,smoothstep(.05,.95,k))*(.75+.25*vn(wn*3.))+ir*float3(.10,.09,.13)*(1.2-n.z);
    float2 sp = n.xy-float2(.12,-.18)-L.xy*.15; float sheen = exp(-dot(sp,sp)*3.6);
    pc = pc*.62+uGlow*sheen*(.30+1.5*uLit)+uGlow*uLit*.10; col = mix(col,pc,uPearl); }
  // عمق: لبّ مشتعل وعروق غامقة حوله، والحافة أعمق لون بالحجر
  float vein = fbm(wn*3.1+float3(uSeed*2.,vn(wn*2.)*2.,0.)); col *= mix(1., .62+.76*smoothstep(.30,.72,vein), smoothstep(.12,.75,r)*(1.-uPearl*.55));
  col = mix(col*float3(.30)+uDeep*.35*(1.+uLit), col, smoothstep(1.,.52,r)*.85+.15);
  float2 hp = n.xy-float2(.04,-.14); col += (uGlow+float3(.10))*exp(-dot(hp,hp)*9.)*uLit*.85;
  float fk = smoothstep(.72,.95,vn(wn*19.+uSeed*9.))*smoothstep(.42,.62,vn(wn*2.6+4.)); col += float3(1.,.74,.32)*fk*uFleck*(.35+max(dot(n,L),0.)*1.3);
  float ax = abs(dot(n,T)); col *= 1.-smoothstep(.990,.997,ax)*.7; col += uGlow*smoothstep(.978,.988,ax)*(1.-smoothstep(.990,.996,ax))*.16;
  float3 R = reflect(-V,n); col += env(R,uGlow)*(fr*1.5+.075); col += float3(1.,.98,.95)*pow(max(dot(R,L),0.),190.)*1.6;
  col *= mix(mix(.30,1.,smoothstep(-1.,.4,n.y+.25*n.z)),1.,uLit*.6); col *= 1.-smoothstep(.90,1.,ax)*.18;
  float mx = max(col.r,max(col.g,col.b)); col = mix(col*(1.-exp(-mx*1.35))/max(mx,1e-4),1.-exp(-col*1.35),.38);
  return float4(pow(max(col,float3(0.)),float3(.4545))*al, al);
}
"""
