class_name Fx
extends Node3D
## 타격감 담당: 히트스톱, 카메라 흔들림, 불꽃, 충격파, 섬광, 파편, 소리

var cam: Camera3D
var trauma := 0.0
var punch := 0.0      # 순간 줌인
var _stop := 0.0
var _slow := 0.0
var _noise := FastNoiseLite.new()
var _clock := 0.0
var _debris: Array = []

## 히트스톱: 잠깐 시간을 거의 멈춘다. 무거운 기술일수록 길게.
func hitstop(sec: float) -> void: _stop = maxf(_stop, sec)
func slowmo(sec: float) -> void: _slow = sec
func shake(v: float) -> void: trauma = minf(trauma + v, 1.0)

func tick(dt: float) -> void: # dt = 실제 시간(슬로모션 영향 없음)
	_clock += dt
	_stop -= dt
	_slow -= dt
	Engine.time_scale = 0.02 if _stop > 0.0 else (0.22 if _slow > 0.0 else 1.0)
	trauma = maxf(trauma - dt * 1.9, 0.0)
	punch = lerpf(punch, 0.0, 1.0 - exp(-dt * 7.0))

func shake_offset() -> Vector3:
	var a := trauma * trauma
	var c := _clock * 900.0
	return Vector3(_noise.get_noise_2d(c, 0), _noise.get_noise_2d(c, 99), _noise.get_noise_2d(c, 199)) * a

func sound(n: String, pitch := 1.0, db := 0.0) -> void:
	var s := AudioStreamPlayer.new()
	s.stream = load("res://sounds/%s.wav" % n)
	s.pitch_scale = pitch * randf_range(0.95, 1.05)
	s.volume_db = db
	s.finished.connect(s.queue_free)
	add_child(s)
	s.play()

func sparks(at: Vector3, dir: Vector3, col: Color, amount: int, speed: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = amount
	p.lifetime = 0.75
	p.explosiveness = 1.0
	p.direction = dir
	p.spread = 62.0
	p.initial_velocity_min = speed * 0.25
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -13, 0)
	p.damping_min = 2.0
	p.damping_max = 5.0
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.3
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1)); sc.add_point(Vector2(1, 0))
	p.scale_amount_curve = sc
	var b := BoxMesh.new()
	b.size = Vector3(0.022, 0.26, 0.022)
	b.material = _glow(col, 7.0)
	p.mesh = b
	p.position = at
	add_child(p)
	get_tree().create_timer(1.4, true, false, true).timeout.connect(p.queue_free)

func smoke(at: Vector3, amount := 10) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = amount
	p.lifetime = 1.3
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 2.6
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.gravity = Vector3(0, 0.5, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.9
	var g := Gradient.new()
	g.set_color(0, Color(0.5, 0.48, 0.45, 0.22)); g.set_color(1, Color(0.3, 0.3, 0.3, 0))
	p.color_ramp = g
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft()
	q.material = m
	p.mesh = q
	p.position = at
	add_child(p)
	get_tree().create_timer(2.2, true, false, true).timeout.connect(p.queue_free)

func ring(at: Vector3, normal: Vector3, col: Color, size: float, sec := 0.3) -> void:
	var m := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.965
	t.outer_radius = 1.0
	t.rings = 48
	t.ring_segments = 6
	var mat := _glow(col, 4.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.mesh = t
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.position = at
	m.quaternion = Quaternion(Vector3.UP, normal.normalized())
	m.scale = Vector3.ONE * 0.15
	var tw := create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3(size, size * 0.4, size), sec).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_property(mat, "albedo_color:a", 0.0, sec)
	tw.tween_property(mat, "emission_energy_multiplier", 0.0, sec)
	tw.chain().tween_callback(m.queue_free)

func flash(at: Vector3, col: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = 9.0
	l.position = at
	add_child(l)
	# 별 모양 섬광
	var star := Node3D.new()
	star.position = at
	add_child(star)
	for i in 7:
		var m := MeshInstance3D.new()
		var c := MechMesh.tube(0.05, 1.0, 0.0, 5)
		m.mesh = c
		m.material_override = _glow(col.lerp(Color.WHITE, 0.6), 9.0)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var b := Basis(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf() * TAU)
		var ln := randf_range(0.5, 1.3) * clampf(energy / 14.0, 0.5, 1.5)
		m.transform = Transform3D(b.scaled_local(Vector3(1, ln, 1)), b.y * ln * 0.5)
		star.add_child(m)
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "light_energy", 0.0, 0.16)
	tw.tween_property(star, "scale", Vector3.ONE * 0.01, 0.09).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func(): l.queue_free(); star.queue_free())

func debris(at: Vector3, dir: Vector3, mat: Material, count: int) -> void:
	for i in count:
		var m := MeshInstance3D.new()
		m.mesh = MechMesh.plate(Vector3(randf_range(0.06, 0.24), randf_range(0.04, 0.08), randf_range(0.06, 0.2)), 0.015)
		m.material_override = mat
		m.position = at
		add_child(m)
		var v := dir * randf_range(1.0, 5.0) + Vector3(randf_range(-3, 3), randf_range(1.5, 6), randf_range(-2, 2))
		_debris.append({n = m, v = v, w = Vector3(randf_range(-14, 14), randf_range(-14, 14), 0), t = 5.0})

func _physics_process(dt: float) -> void:
	for d in _debris.duplicate():
		d.t -= dt
		d.v.y -= 12.0 * dt
		d.n.position += d.v * dt
		d.n.rotation += d.w * dt
		if d.n.position.y < 0.05 and d.v.y < 0.0:
			d.n.position.y = 0.05
			d.v = Vector3(d.v.x * 0.5, -d.v.y * 0.32, d.v.z * 0.5)
			d.w *= 0.4
		if d.t <= 0.0:
			d.n.queue_free()
			_debris.erase(d)

func _glow(col: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.albedo_color = Color(0, 0, 0, 1)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	return m

static var _soft_tex: GradientTexture2D
func _soft() -> Texture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE); g.set_color(1, Color(1, 1, 1, 0))
		_soft_tex = GradientTexture2D.new()
		_soft_tex.gradient = g
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_tex.fill_from = Vector2(0.5, 0.5)
		_soft_tex.fill_to = Vector2(0.5, 0.0)
	return _soft_tex
