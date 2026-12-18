shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.2,0.9,0.8);
uniform float power = 0.0;
uniform float hit = 0.0;
float hex(vec2 p){p=abs(p);return max(dot(p,normalize(vec2(1.,1.732))),p.x);}
void fragment(){
 vec2 u=(UV-.5)*2.; float r=hex(u);
 vec2 q=u*7.,s=vec2(1.,1.732); vec2 a=mod(q,s)-s*.5,b=mod(q-s*.5,s)-s*.5; vec2 g=dot(a,a)<dot(b,b)?a:b;
 float cell=smoothstep(.43,.5,hex(g));
 float rim=smoothstep(.72,.86,r)*(1.-smoothstep(.86,.89,r));
 float wave=smoothstep(.15,.0,abs(length(u)-hit*1.1))*step(.001,hit)*(1.-hit);
 float m=1.-step(.89,r);
 ALBEDO=tint*(rim*2.2+cell*(.35+wave*4.)+.06+wave*1.2);
 ALPHA=m*power;
}
