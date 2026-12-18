class_name Arena
extends Node3D
## 격납고 링: 바닥, 조명, 배경
## 벽과 기둥은 움직이지 않으므로 한 메시로 합치고, 빛은 버텍스 색에 미리 칠한다(실시간 광원 없음).

const FLOOR_LAYER := 2               # 윤곽 빛이 바닥을 물들이지 않도록 바닥만 다른 레이어에 둔다

var _lamps: Array = []                # [재질, 원래 색, 원래 세기]
var _floor: ShaderMaterial
var _pulse := 0.0
var _pulse_col := Color.WHITE
var _rig := Node3D.new()             # 카메라를 따라 도는 보조광과 윤곽 빛

func _ready() -> void:
	# 웹(Compatibility)은 어두운 면이 새까맣게 뭉개지고 Forward+는 뿌옇게 뜨므로 보조광을 따로 맞춘다
	var web := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.4 if web else 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 5.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.2
	env.ssao_enabled = true
	env.ssao_intensity = 2.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.13, 0.17, 0.23)
	env.fog_density = 0.012
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(70, 70)
	fl.mesh = pm
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/floor.gdshader")
	fl.material_override = fm
	_floor = fm
	fl.layers = FLOOR_LAYER
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fl)

	# 주광은 거의 바로 위에 고정하고 그림자도 이것만 만든다
	var key := _spot(self, Vector3(-4, 17, -3), Color(1.0, 0.95, 0.88), 12.5, 40)
	key.shadow_enabled = true
	key.shadow_bias = 0.12
	key.shadow_normal_bias = 3.0
	key.shadow_blur = 1.2
	key.light_size = 0.15
	# 나머지는 카메라와 함께 돌아서, 어느 쪽에서 봐도 앞면은 보이고 윤곽은 밝다
	add_child(_rig)
	_spot(_rig, Vector3(5, 7, 15), Color(0.80, 0.88, 1.0), 16.0 if web else 5.0, 46).light_specular = 0.3
	_spot(_rig, Vector3(-13, 9, -12), Color(0.42, 0.68, 1.0), 22.0, 46).light_cull_mask = ~FLOOR_LAYER
	_spot(_rig, Vector3(14, 8, -11), Color(1.0, 0.78, 0.58), 16.0, 46).light_cull_mask = ~FLOOR_LAYER
	_hangar()
	# 떠다니는 먼지
	var d := CPUParticles3D.new()
	d.amount = 45
	d.lifetime = 9.0
	d.preprocess = 9.0
	d.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	d.emission_box_extents = Vector3(9, 3, 9)
	d.position = Vector3(0, 3.5, 0)
	d.gravity = Vector3(0, 0.02, 0)
	d.initial_velocity_min = 0.05
	d.initial_velocity_max = 0.25
	d.spread = 180.0
	var b := BoxMesh.new()
	b.size = Vector3.ONE * 0.016
	var m := StandardMaterial3D.new()
	m.emission_enabled = true
	m.emission = Color(1.0, 0.7, 0.4)
	m.emission_energy_multiplier = 3.0
	b.material = m
	d.mesh = b
	add_child(d)

## 큰 충격에 경기장 전체의 램프와 바닥 선이 그 색으로 번쩍인다
func pulse(col: Color, power: float) -> void:
	if power < _pulse: return
	_pulse = power
	_pulse_col = col

func _process(dt: float) -> void:
	if _pulse > 0.0:
		_pulse = move_toward(_pulse, 0.0, dt / maxf(Engine.time_scale, 0.1) * 2.4)
		for l in _lamps:
			l[0].emission = l[1].lerp(_pulse_col, minf(_pulse * 1.5, 1.0))
			l[0].emission_energy_multiplier = l[2] * (1.0 + _pulse * 2.0)
		_floor.set_shader_parameter("pulse", Vector3(_pulse_col.r, _pulse_col.g, _pulse_col.b) * _pulse)
	var cam := get_viewport().get_camera_3d()
	if cam: _rig.rotation.y = lerp_angle(_rig.rotation.y, cam.global_rotation.y, 1.0 - exp(-dt * 6.0))

func _spot(to: Node3D, at: Vector3, col: Color, e: float, ang: float) -> SpotLight3D:
	var l := SpotLight3D.new()
	to.add_child(l)
	l.transform = Transform3D(Basis(), at).looking_at(Vector3(0, 1.5, 0))
	l.light_color = col
	l.light_energy = e
	l.spot_range = 34.0
	l.spot_angle = ang
	l.spot_attenuation = 0.7
	return l

## 어느 쪽을 봐도 배경이 있도록 원형 격납고. 아래쪽이 밝아서 로봇 윤곽이 배경에 묻히지 않는다.
func _hangar() -> void:
	var walls := MechMesh.Batch.new()
	for i in 24:
		var b := Basis(Vector3.UP, i * TAU / 24.0)
		var warm := i % 8 == 0
		_wall(walls, b, Vector3(5.2, 2.2, 0.5), Vector3(0, 1.1, 19.5), 1.0, warm)
		_wall(walls, b, Vector3(5.2, 4.4, 0.5), Vector3(0, 4.4, 19.5), 1.0, warm)
		_wall(walls, b, Vector3(5.2, 9.4, 0.5), Vector3(0, 11.3, 19.5), 1.0, warm)
		_wall(walls, b, Vector3(0.9, 6.6, 0.9), Vector3(2.4, 3.3, 18.2), 0.55, warm)
		_wall(walls, b, Vector3(0.9, 9.4, 0.9), Vector3(2.4, 11.3, 18.2), 0.55, warm)
		_wall(walls, b, Vector3(5.0, 0.4, 0.4), Vector3(0, 6.6, 18.2), 0.6, warm)
		_wall(walls, b, Vector3(5.0, 0.3, 0.3), Vector3(0, 2.2, 18.2), 0.6, warm)
		if i % 2 == 0: _wall(walls, b, Vector3(0.28, 0.9, 0.28), Vector3(0, 0.45, 10.2), 0.5, warm)
	for k in 6: _wall(walls, Basis(Vector3.UP, k * TAU / 6.0), Vector3(3.2, 0.4, 0.6), Vector3(0, 12.5, 9), 0.8, false)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	_show(walls, m)
	# 램프는 색마다 한 메시
	var cool := MechMesh.Batch.new()
	var warm_lamp := MechMesh.Batch.new()
	var top := MechMesh.Batch.new()
	for i in 24:
		var b := Basis(Vector3.UP, i * TAU / 24.0)
		(cool if i % 2 else warm_lamp).add(_cube(Vector3(0.10, 2.8, 0.08)), Transform3D(b, b * Vector3(2.4, 4.4, 17.6)))
		if i % 2 == 0: warm_lamp.add(_cube(Vector3(0.30, 0.06, 0.30)), Transform3D(b, b * Vector3(0, 0.7, 10.2)))
	for k in 6:
		var b := Basis(Vector3.UP, k * TAU / 6.0)
		top.add(_cube(Vector3(2.8, 0.06, 0.4)), Transform3D(b, b * Vector3(0, 12.27, 9)))
	_show(cool, _lamp(Color(0.5, 0.75, 1.0), 2.0))
	_show(warm_lamp, _lamp(Color(1.0, 0.5, 0.2), 2.0))
	_show(top, _lamp(Color(1, 0.95, 0.88), 6.0))
	_shafts()

## 천장 등에서 내려오는 빛기둥. 가운데를 향한 판 한 장씩이라 거의 공짜다
func _shafts() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 6:
		var b := Basis(Vector3.UP, k * TAU / 6.0)
		var q := [[-1.3, 12.2, 0.0, 0.0], [1.3, 12.2, 1.0, 0.0], [3.6, 0.0, 1.0, 1.0], [-3.6, 0.0, 0.0, 1.0]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2(q[i][2], q[i][3]))
			st.add_vertex(b * Vector3(q[i][0], q[i][1], 12.5 if q[i][3] > 0.5 else 9.6))
	var sh := Shader.new()
	sh.code = "shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment(){ float x = 1.0 - abs(UV.x * 2.0 - 1.0); ALBEDO = vec3(0.62, 0.74, 0.95) * 0.16; ALPHA = x * x * (3.0 - 2.0 * x) * pow(1.0 - UV.y, 1.3); }"
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = -2
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)

func _wall(to: MechMesh.Batch, b: Basis, size: Vector3, at: Vector3, k: float, warm: bool) -> void:
	to.add_box(size, Transform3D(b, b * at), func(p: Vector3, n: Vector3) -> Color:
		var low := Color(0.40, 0.31, 0.27) if warm else Color(0.27, 0.34, 0.43)
		var c := low.lerp(Color(0.07, 0.085, 0.11), clampf(p.y / 11.0, 0.0, 1.0) ** 0.8)
		var inward := 0.75 + 0.25 * n.dot(-Vector3(p.x, 0, p.z).normalized())
		c = c * k * inward
		c.a = 1.0
		return c)

func _cube(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

func _lamp(col: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	_lamps.append([m, col, e])
	return m

func _show(b: MechMesh.Batch, mat: Material) -> void:
	var m := MeshInstance3D.new()
	m.mesh = b.commit()
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
