class_name Arena
extends Node3D
## 격납고 링: 바닥, 조명, 배경

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 5.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.2
	env.ssao_enabled = true
	env.ssao_intensity = 2.5
	env.ssr_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.10, 0.13, 0.17)
	env.fog_density = 0.022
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
	add_child(fl)

	_spot(Vector3(-6, 14, -5), Vector3(0, 0, 0), Color(1.0, 0.94, 0.86), 17.0, 46, true)   # 주광
	_spot(Vector3(13, 9, 5), Vector3(0, 2, 0), Color(0.35, 0.62, 1.0), 20.0, 44, true)     # 푸른 림
	_spot(Vector3(-3, 8, 14), Vector3(0, 2, 0), Color(1.0, 0.48, 0.20), 17.0, 44, false)   # 주황 림
	_spot(Vector3(-13, 7, 2), Vector3(0, 2, 0), Color(0.55, 0.72, 1.0), 8.0, 44, false)
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.16, 0.17, 0.19)
	frame.metallic = 0.2
	frame.roughness = 0.6
	# 어느 쪽을 봐도 배경이 있도록 원형 격납고
	for i in 24:
		var a := i * TAU / 24.0
		var b := Basis(Vector3.UP, a)
		_box(Vector3(5.2, 16, 0.5), b * Vector3(0, 8, 19.5), frame, b)
		_box(Vector3(0.9, 16, 0.9), b * Vector3(2.4, 8, 18.2), frame, b)
		_box(Vector3(5.0, 0.4, 0.4), b * Vector3(0, 6.6, 18.2), frame, b)
		_box(Vector3(5.0, 0.3, 0.3), b * Vector3(0, 2.2, 18.2), frame, b)
		_lamp(Vector3(0.10, 2.8, 0.08), b * Vector3(2.4, 4.4, 17.6), Color(0.5, 0.75, 1.0) if i % 2 else Color(1.0, 0.5, 0.2), 3.5, b)
		if i % 4 == 0:
			var l := OmniLight3D.new()
			l.position = b * Vector3(0, 0.8, 16.5)
			l.light_color = Color(0.3, 0.5, 0.9) if i % 8 else Color(1.0, 0.45, 0.18)
			l.light_energy = 7.0
			l.omni_range = 9.0
			add_child(l)
		if i % 2 == 0:
			_box(Vector3(0.28, 0.9, 0.28), b * Vector3(0, 0.45, 10.2), frame, b)
			_lamp(Vector3(0.30, 0.06, 0.30), b * Vector3(0, 0.7, 10.2), Color(1.0, 0.45, 0.12), 3.0, b)
	for k in 6:
		var b := Basis(Vector3.UP, k * TAU / 6.0)
		_box(Vector3(3.2, 0.4, 0.6), b * Vector3(0, 12.5, 9), frame, b)
		_lamp(Vector3(2.8, 0.06, 0.4), b * Vector3(0, 12.27, 9), Color(1, 0.95, 0.88), 7.0, b)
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
	b.size = Vector3.ONE * 0.009
	var m := StandardMaterial3D.new()
	m.emission_enabled = true
	m.emission = Color(1.0, 0.7, 0.4)
	m.emission_energy_multiplier = 1.5
	b.material = m
	d.mesh = b
	add_child(d)

func _spot(at: Vector3, to: Vector3, col: Color, e: float, ang: float, shadow: bool) -> void:
	var l := SpotLight3D.new()
	add_child(l)
	l.look_at_from_position(at, to)
	l.light_color = col
	l.light_energy = e
	l.spot_range = 32.0
	l.spot_angle = ang
	l.spot_attenuation = 0.7
	l.shadow_enabled = shadow
	l.shadow_blur = 1.4
	l.light_size = 0.15

func _box(size: Vector3, at: Vector3, mat: Material, rot := Basis()) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.transform = Transform3D(rot, at)
	add_child(m)

func _lamp(size: Vector3, at: Vector3, col: Color, e: float, rot := Basis()) -> void:
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = e
	_box(size, at, mat, rot)
