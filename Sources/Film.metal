#include <metal_stdlib>
using namespace metal;
struct P { float bw,k,sat,warm,lift,grain,size,hal,soft,wr,wg,wb,frame,lens,cross; };
static float h(float3 p){ p=fract(p*0.1031); p+=dot(p,p.yzx+33.33); return fract((p.x+p.y)*p.z); }
static float noise(float2 p,float s){ float2 i=floor(p),f=fract(p); f=f*f*(3-2*f);
  return mix(mix(h(float3(i,s)),h(float3(i+float2(1,0),s)),f.x),
             mix(h(float3(i+float2(0,1),s)),h(float3(i+1,s)),f.x),f.y)-0.5; }
static float3 shoulder(float3 c,float knee){
  float m=max(c.r,max(c.g,c.b));
  if(m<=knee) return c;
  float t=knee+(1-knee)*(1-exp(-(m-knee)/(1-knee)));
  float3 k=c*(t/m);
  return mix(k,float3(t),smoothstep(0.9f,2.5f,m)*0.6f); }
kernel void film(texture2d<float,access::sample> src [[texture(0)]],
                 texture2d<float,access::write> dst [[texture(1)]],
                 texture3d<float,access::sample> lut [[texture(2)]],
                 constant P &p [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
  constexpr sampler s(filter::linear,address::clamp_to_edge);
  float2 out=float2(dst.get_width(),dst.get_height()), uv=(float2(id)+0.5)/out;
  // gate weave: slow drift plus per-frame jitter
  float2 weave=float2(noise(float2(p.frame*0.21,1),3),noise(float2(p.frame*0.33,2),7))*0.0025;
  float2 asp=out/min(out.x,out.y);
  float r=length((uv-0.5)*asp);
  if(p.bw>1.5){ // per-pixel finish for stills, digicams and tape
    float line=floor(uv.y*480);
    float2 q=uv+float2((h(float3(line,p.frame,2))-0.5)*p.soft,0);
    float2 ca=(uv-0.5)*r*r*p.hal;
    float3 c=float3(src.sample(s,q+ca).r,src.sample(s,q).g,src.sample(s,q-ca).b);
    c=shoulder(max(c,float3(0))*p.sat*(1-p.k*0.22*r*r),p.cross);
    float3 e=select(1.055*pow(c,float3(1/2.4))-0.055,c*12.92,c<=0.0031308);
    float2 g=uv*asp*p.size; float y=dot(e,float3(0.299,0.587,0.114));
    float3 n=float3(noise(g,p.frame),noise(g+17,p.frame+0.3),noise(g+41,p.frame+0.7));
    float mono=noise(g*1.7,p.frame+5);
    e+=(mono+0.35*n)*p.grain*(0.35+2.6*max(y*(1-y),0.0f));
    float2 px=float2(id);
    float3 sn=float3(h(float3(px,p.frame)),h(float3(px,p.frame+1)),h(float3(px,p.frame+2)))-0.5;
    e+=sn*p.lift*(1-y)*(1-y);
    dst.write(float4(saturate(e),1),id); return; }
  float2 q=(uv-0.5)*(0.992+(1-p.lens)*0.02*(r*r-0.5))+0.5+weave;   // wide-end barrel
  // lens and emulsion softness, stronger toward corners
  float2 px=p.soft/asp*1.333*(1+2*r*r)*(1+0.5*p.lens);
  float3 c=src.sample(s,q).rgb*0.25;
  for(int i=0;i<8;i++){ float a=i*0.7854; c+=src.sample(s,q+float2(cos(a),sin(a))*px*(i%2?1.0:0.6)).rgb*0.09375; }
  // halation: light scattered back from the base, mostly into red, before the curve
  float3 halo=0;
  for(int i=0;i<24;i++){ float a=i*2.39996, d=sqrt((i+0.5)/24.0)*0.012;
    float3 t=src.sample(s,q+float2(cos(a),sin(a))/asp*1.333*d).rgb;
    halo+=max(t-0.8,float3(0)); }
  c+=halo/24.0*float3(1.0,0.35,0.08)*p.hal;
  c*=1-mix(0.35,0.18,p.lens)*r*r*r;                          // lens falloff
  c*=1+noise(float2(p.frame*0.8,5),11)*0.06; // shutter flicker
  c=shoulder(max(c,float3(0))*p.sat,0.5f);
  float3 e;
  if(p.bw>0.5){ // black and white
    float3 x=log2(max(dot(c,float3(p.wr,p.wg,p.wb)),1e-5)/0.18);
    float3 y=p.lift+(1-p.lift)/(1+exp(-p.k*(x-1.516/p.k)));
    e=pow(y,float3(1/2.2));
  } else {                       // colour: table baked from measured film data
    float3 t=saturate((log2(max(c,float3(1e-5))/0.18)+8)/14);
    e=lut.sample(s,t*(32.0/33.0)+0.5/33.0).rgb;
  }
  // grain: sized to the film frame, new every frame, strongest in midtones
  float2 g=uv*asp*p.size;
  float3 n=float3(noise(g,p.frame),noise(g+17,p.frame+0.3),noise(g+41,p.frame+0.7));
  n+=0.5*float3(noise(g*2.1,p.frame+5));
  if(p.bw>0.5) n=float3(n.x);
  e+=n*p.grain*(0.35+2.6*e*(1-e));
  // rounded gate
  float2 b=abs(uv-0.5)-float2(0.488,0.484)+0.035;
  float edge=length(max(b*asp,float2(0)))-0.035;
  e*=1-smoothstep(-0.004,0.004,edge);
  dst.write(float4(saturate(e),1),id);
}
