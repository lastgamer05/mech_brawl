shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear;
float h(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
void fragment(){
 float t=floor(TIME*18.0); float row=floor(SCREEN_UV.y*70.0);
 float g=step(0.93,h(vec2(row,t)))*(h(vec2(t,row))-.5)*.09;
 vec2 u=SCREEN_UV+vec2(g,0.);
 vec3 c=vec3(texture(scr,u+vec2(.003,0.)).r,texture(scr,u).g,texture(scr,u-vec2(.003,0.)).b);
 float n=h(floor(FRAGCOORD.xy/2.)+t);
 float burst=step(.82,h(vec2(floor(TIME*5.),3.)));
 c=mix(c,vec3(n),.10+.28*burst)*(0.86+.14*sin(SCREEN_UV.y*900.));
 COLOR=vec4(c,1.);
}
