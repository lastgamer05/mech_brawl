shader_type spatial;
// 도색된 장갑판과 뼈대를 한 번에 그린다.
// 버텍스 컬러 R = 모서리(1) / 평면(0), G = 재질 번호(0 주색, 1/3 보조색, 2/3 뼈대, 1 강철)
uniform vec3 paint : source_color = vec3(0.8);
uniform vec3 paint2 : source_color = vec3(0.8);
uniform vec3 rim : source_color = vec3(0.6,0.75,1.0);
uniform float rim_power = 0.7;
uniform float paint_metal = 0.15;
uniform float paint_rough = 0.42;
uniform float wear = 0.6;
uniform float flash = 0.0;
instance uniform float harm = 0.0; // 부위 손상 0~1: 그을리고, 심하면 틈이 달아오른다
varying vec3 op;
varying flat float kind;
float h(vec3 p){ p=fract(p*0.3183099+.1); p*=17.0; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
float n(vec3 x){ vec3 i=floor(x),f=fract(x); f=f*f*(3.-2.*f);
 return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
  mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z); }
void vertex(){ op = VERTEX; kind = floor(COLOR.g*3.0+0.5); }
void fragment(){
 vec3 col; float metal=paint_metal, rough=paint_rough;
 float big=n(op*4.0+3.0);
 if(kind<1.5){ // 도색: 면은 깨끗하게, 깎인 모서리만 살짝 밝고 드문드문 벗겨진다
  col=(kind<0.5?paint:paint2)*(0.93+0.07*big);
  col=mix(col,col*1.35+0.015,COLOR.r);
  float bare=COLOR.r*smoothstep(0.86-wear*0.3,0.92-wear*0.3,big);
  col=mix(col,vec3(0.5),bare); metal=mix(metal,0.8,bare);
 }
 else if(kind<2.5){ col=vec3(0.085,0.09,0.105)*(1.0+COLOR.r*0.8); metal=0.4; rough=0.5; }
 else { col=vec3(0.55,0.56,0.6); metal=0.85; rough=0.3; }
 vec3 hot=vec3(0.0);
 if(harm>0.01){
  float m=big*0.6+n(op*17.0)*0.4;
  float burn=smoothstep(0.80-harm*0.62,0.95-harm*0.45,m);
  col=mix(col,vec3(0.02),burn*0.92); rough=mix(rough,0.85,burn); metal*=1.0-burn;
  hot=vec3(1.0,0.22,0.03)*smoothstep(0.45,1.0,harm)*burn*smoothstep(0.07,0.0,abs(m-0.56))*(4.0+sin(TIME*23.0)*1.5);
 }
 float edge=1.0-clamp(dot(NORMAL,VIEW),0.0,1.0);
 float up=(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).y*0.5+0.5;
 ALBEDO=col; METALLIC=metal; ROUGHNESS=rough;
 EMISSION=rim*edge*edge*edge*(0.25+0.75*up)*rim_power+vec3(1.0,0.9,0.75)*flash*0.45+hot;
}
