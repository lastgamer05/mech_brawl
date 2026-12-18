shader_type sky;
// 금속에 비칠 스튜디오 조명용 하늘(소프트박스 줄)
uniform vec3 cool : source_color = vec3(0.35,0.55,0.8);
uniform vec3 warm : source_color = vec3(1.0,0.55,0.28);
float box(float v,float a,float b,float s){return smoothstep(a-s,a+s,v)*(1.-smoothstep(b-s,b+s,v));}
void sky(){
 vec3 d=EYEDIR; float az=atan(d.x,d.z);
 vec3 c=mix(vec3(0.010,0.012,0.016),vec3(0.035,0.042,0.055),smoothstep(-0.3,0.9,d.y));
 c+=vec3(1.0,0.96,0.9)*box(d.y,0.62,0.8,0.04)*box(abs(sin(az*2.0)),0.35,1.1,0.08)*2.2;
 c+=cool*box(d.y,0.05,0.42,0.06)*box(az,0.9,1.5,0.08)*2.4;
 c+=warm*box(d.y,0.02,0.36,0.06)*box(az,-2.6,-2.0,0.08)*2.0;
 if(!AT_CUBEMAP_PASS) c=mix(vec3(0.008,0.009,0.012),vec3(0.02,0.024,0.032),smoothstep(0.4,-0.1,d.y));
 COLOR=c;
}
