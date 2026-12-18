class_name Trail
extends MeshInstance3D
## 주먹과 발이 지나간 자리에 남는 빛줄기

var pts: Array = []
var on := false
var im := ImmediateMesh.new()
var mat := StandardMaterial3D.new()

func _init() -> void:
	top_level = true
	mesh = im
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func feed(a: Vector3, b: Vector3, col: Color, dt: float) -> void:
	for p in pts: p[3] -= dt * 5.0
	while pts.size() and pts[0][3] <= 0.0: pts.pop_front()
	if on: pts.append([a, b, col, 1.0])
	im.clear_surfaces()
	if pts.size() < 2: return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p in pts:
		var c: Color = p[2] * (p[3] * p[3] * 1.5)
		c.a = p[3]
		im.surface_set_color(c); im.surface_add_vertex(p[0])
		im.surface_set_color(c * 0.3); im.surface_add_vertex(p[1])
	im.surface_end()
