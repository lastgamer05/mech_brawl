shader_type spatial;
// 강한 명중과 뜯기 순간, 로봇 뒤 배경만 어두워지고 충격점에서 빛줄기가 뻗는다
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col : source_color = vec3(1.0, 0.4, 0.06);
uniform float power = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
varying float high; // 바닥과 만나는 선이 보이지 않게 아래로 갈수록 옅어진다
float h(float x){ return fract(sin(x * 127.1 + seed) * 43758.5); }
void vertex(){ high = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment(){
 vec2 p = UV * 2.0 - 1.0; float r = length(p);
 float a = atan(p.y, p.x) * 11.0;                  // 약 69갈래
 float k = floor(a); float f = abs(fract(a) - 0.5) * 2.0;
 float from = 0.10 + 0.25 * h(k) + t * 0.35;
 float ray = step(0.45, h(k + 7.0)) * smoothstep(0.75, 0.35, f) * smoothstep(from, from + 0.12, r) * smoothstep(1.0, 0.6, r);
 float core = exp(-r * 7.0);
 ALBEDO = col * (ray * 1.5 + core * 1.1);
 ALPHA = power * smoothstep(1.0, 0.75, r) * mix(0.80, 1.0, ray) * smoothstep(0.0, 4.0, high);
}
