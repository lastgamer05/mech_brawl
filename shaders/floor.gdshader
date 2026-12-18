shader_type spatial;
// 어둡고 차분한 바닥. 로봇과 예고 표시가 묻히지 않게 얼룩과 반사를 거의 없앤다.
uniform vec3 line_col : source_color = vec3(0.85,0.55,0.12);
uniform vec3 haze : source_color = vec3(0.20,0.25,0.32); // 벽 쪽에서 번지는 빛
uniform vec3 pulse = vec3(0.0); // 큰 충격에 경기장 선이 번쩍인다
varying vec3 wp;
float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5);}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 vec2 p=wp.xz; float r=length(p);
 vec2 c=p/2.4; float tile=h(floor(c));
 vec2 t=(.5-abs(fract(c)-.5))*2.4; // 이음매까지 거리
 float aa=fwidth(r)+.004;
 float seam=1.-smoothstep(.012,.012+aa*1.5,min(t.x,t.y));
 float ring=1.-smoothstep(.06,.06+aa,abs(r-9.0));
 float mark=(1.-smoothstep(.035,.035+aa,abs(r-9.35)))*step(.5,fract(atan(p.y,p.x)*11.459));
 vec3 col=vec3(.040,.044,.052)*(.88+.24*tile);
 col=mix(col,vec3(.014),seam*.8);
 col=mix(col,line_col*.6,max(ring,mark*.6));
 ALBEDO=col; METALLIC=0.; SPECULAR=.35; ROUGHNESS=.55+.12*tile;
 EMISSION=haze*smoothstep(9.,19.,r)*.35+max(ring,mark*.6)*(line_col*.9+pulse*3.);
}
