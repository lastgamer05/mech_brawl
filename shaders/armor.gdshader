shader_type spatial;
// 도색된 장갑판. 버텍스 컬러 R = 모서리(1) / 평면(0) → 모서리부터 도색이 벗겨진다.
uniform vec3 paint : source_color = vec3(0.8);
uniform float paint_metal = 0.35;
uniform float paint_rough = 0.38;
uniform float wear = 0.6;
uniform float flash = 0.0;
instance uniform float harm = 0.0; // 부위 손상 0~1: 그을리고, 심하면 틈이 달아오른다
varying vec3 op;
float h(vec3 p){ p=fract(p*0.3183099+.1); p*=17.0; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
float n(vec3 x){ vec3 i=floor(x),f=fract(x); f=f*f*(3.-2.*f);
 return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
  mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z); }
void vertex(){ op = VERTEX; }
void fragment(){
 float big=n(op*5.0+3.0), fine=n(op*46.0)*0.6+n(op*19.0)*0.4, streak=n(op*vec3(45.0,3.0,45.0));
 float edge=COLOR.r*smoothstep(0.62-wear*0.5,0.95-wear*0.4,big*0.6+fine*0.5);
 float chip=smoothstep(0.93-wear*0.06,0.95,fine*0.55+big*0.5);
 float bare=clamp(max(edge,chip),0.0,1.0);
 vec3 col=paint*(0.82+0.18*big)*mix(1.0,0.72,smoothstep(0.55,0.95,streak)*wear);
 float burn=harm*smoothstep(0.75-harm*0.6,1.0-harm*0.45,big*0.65+fine*0.4);
 col=mix(col,vec3(0.02),burn); bare=clamp(bare+harm*0.25*step(0.6,fine),0.,1.);
 ALBEDO=mix(col,vec3(0.56,0.55,0.53),bare);
 METALLIC=mix(paint_metal,1.0,bare);
 ROUGHNESS=clamp(mix(paint_rough+0.22*(big-0.4),0.3,bare),0.12,1.0);
 EMISSION=vec3(1.0,0.9,0.75)*flash*0.45+vec3(1.0,0.22,0.03)*smoothstep(0.6,1.0,harm)*smoothstep(0.62,0.8,fine*0.6+big*0.4)*(2.5+sin(TIME*23.0)*1.2);
}
