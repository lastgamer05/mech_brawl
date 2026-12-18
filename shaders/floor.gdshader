shader_type spatial;
uniform vec3 line_col : source_color = vec3(0.85,0.55,0.12);
varying vec3 wp;
float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5);}
float n(vec2 x){vec2 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 vec2 p=wp.xz; float r=length(p);
 float g=n(p*0.7)*.6+n(p*3.1)*.3+n(p*13.)*.1;
 vec2 t=abs(fract(p/2.4)-.5)*2.4; float seam=smoothstep(.03,.012,1.2-max(t.x,t.y));
 float worn=smoothstep(.3,.5,n(p*5.)*.6+n(p*17.)*.4);
 float ring=(1.-smoothstep(.07,.09,abs(r-9.0)))*worn;
 float cen=(1.-smoothstep(.04,.06,abs(p.y)))*step(r,9.0)*worn*.6;
 vec3 c=mix(vec3(.035,.037,.042),vec3(.085,.085,.088),g);
 c=mix(c,vec3(.008),seam); c=mix(c,line_col*.75,max(ring,cen));
 ALBEDO=c; METALLIC=.15; SPECULAR=.6;
 ROUGHNESS=mix(.16,.75,smoothstep(.38,.62,g));
}
