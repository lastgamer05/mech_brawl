shader_type canvas_item;
// 내가 맞으면 맞은 쪽 화면 가장자리가 달아오른다
render_mode blend_add;
uniform vec2 from = vec2(1.0, 0.0);
uniform float power = 0.0;
uniform vec3 col : source_color = vec3(1.0, 0.16, 0.03);
void fragment(){
 vec2 p = UV * 2.0 - 1.0;
 float edge = smoothstep(0.55, 1.25, length(p * vec2(0.92, 0.98)));
 float side = 0.18 + 0.82 * smoothstep(-0.1, 0.9, dot(normalize(p + 1e-4), from));
 COLOR = vec4(col, edge * side * power);
}
