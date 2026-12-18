class_name Trail
extends MeshInstance3D
## 주먹과 발이 지나간 자리에 남는 빛줄기. 빗나가면 하얗게 식어서 허공에 더 오래 남는다.

const PALE := Color(0.55, 0.72, 0.95)

var pts: Array = []
var on := false
var fade := 5.0
var pale := false
var im := ImmediateMesh.new()
static var mat: StandardMaterial3D

func _init() -> void:
	top_level = true
	mesh = im
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func begin() -> void:
	on = true
	pale = false
	fade = 5.0
	pts.clear()

func miss() -> void: # 빗나감: 지금까지 그린 궤적까지 통째로 색이 빠진다
	pale = true
	fade = 2.3
	for p in pts:
		p[2] = PALE
		p[3] = 1.0

func feed(a: Vector3, b: Vector3, col: Color, dt: float) -> void:
	if pts.is_empty() and not on: return
	for p in pts: p[3] -= dt * fade
	while pts.size() and pts[0][3] <= 0.0: pts.pop_front()
	if on and (pts.is_empty() or a.distance_to(pts[-1][0]) > 0.04): pts.append([a, b, PALE if pale else col, 1.0])
	im.clear_surfaces()
	if pts.size() < 2: return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in pts.size() - 1:
		# 타격은 몇 프레임 만에 끝나서 점이 적다. 사이를 곡선으로 채운다
		var p0: Array = pts[maxi(i - 1, 0)]
		var p1: Array = pts[i]
		var p2: Array = pts[i + 1]
		var p3: Array = pts[mini(i + 2, pts.size() - 1)]
		for j in 4:
			var u := j / 3.0
			if j == 0 and i > 0: continue
			_edge(p1[0].cubic_interpolate(p2[0], p0[0], p3[0], u), p1[1].cubic_interpolate(p2[1], p0[1], p3[1], u), p1[2], lerpf(p1[3], p2[3], u))
	im.surface_end()

func _edge(a: Vector3, b: Vector3, col: Color, life: float) -> void:
	var c := col * (life * life * 1.5)
	c.a = life
	im.surface_set_color(c); im.surface_add_vertex(a)
	im.surface_set_color(c * 0.25); im.surface_add_vertex(b)
