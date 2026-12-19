class_name Fx
extends Node3D
## 타격감 담당: 히트스톱, 카메라 흔들림, 충격 모양, 방벽, 불꽃, 파편, 소리
##
## 판정마다 모양이 다르다. 소리를 꺼도 이것만 보고 구분할 수 있어야 한다.
##   막음 = 차가운 흰빛 육각 방벽. 배경은 그대로   명중 = 맞은 쪽으로 뻗는 주황 가시. 강하면 배경이 어두워지고 빛줄기가 뻗는다
##   뜯기 = 사방으로 터지는 큰 가시 + 고리 두 개 + 가장 긴 배경 빛줄기
##
## 노드는 시작할 때 만들어 두고 돌려 쓴다. 웹에서 노드와 재질을 새로 만들면 끊기기 때문이다.

const SPARK_POOL := 7
const SMOKE_POOL := 3
const RING_POOL := 4
const SHIELD_POOL := 2
const LIGHT_POOL := 2
const DEBRIS_MAX := 28
const HOT := Color(1.0, 0.95, 0.72)
const HIT := Color(1.0, 0.36, 0.04)
const ICE := Color(0.62, 0.86, 1.0)
const TEAR := Color(1.0, 0.62, 0.08)
const JET := Color(0.34, 0.32, 0.28)   # 추진기 분사. 뜻이 있는 세 색(주황, 흰빛, 호박)과 겹치지 않는 뼈색

const BURST_SHADER := "
shader_type spatial;
// 가시 하나하나가 밖으로 날아가며 얇아진다. NORMAL = 가시 방향, UV2.x = 길이, UV.y = 1이면 끝점, UV.x = 가운데에서 벗어난 정도
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;
uniform float t = 0.0;
uniform vec3 hot : source_color = vec3(1.0);
uniform vec3 edge : source_color = vec3(1.0, 0.4, 0.05);
varying vec2 k;
void vertex(){
	k = UV;
	float grow = 1.0 - pow(1.0 - t, 3.0);
	vec2 along = NORMAL.xy * dot(VERTEX.xy, NORMAL.xy);
	vec2 wide = (VERTEX.xy - along) * (1.0 - t * t);
	float tip = UV.y;
	VERTEX.xy = along * mix(0.55, 1.0, grow) + wide + NORMAL.xy * UV2.x * (1.0 - tip) * 0.75 * t * t;
}
void fragment(){
	float h = smoothstep(0.75, 0.25, abs(k.x) + k.y * 0.7 + t * 0.5);
	ALBEDO = mix(edge * 1.6, hot * 2.2, h);
	ALPHA = 1.0 - smoothstep(0.75, 1.0, t);
}"

var cam: Camera3D
var trauma := 0.0
var punch := 0.0      # 순간 줌인
var kick := Vector3.ZERO # 맞은 방향으로 카메라가 밀린다
var _stop := 0.0
var _slow := 0.0
var _noise := FastNoiseLite.new()
var _clock := 0.0
var _warm := 3        # 첫 몇 프레임 동안 모든 효과를 한 번씩 그려 셰이더를 미리 준비한다
var _debris: Array = []
var _chips: Array[Mesh] = []
var _streams := {}
var _sparks: Array[Dictionary] = []
var _smokes: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _shields: Array[Dictionary] = []
var _bursts: Array[Dictionary] = []  # 순서대로 약, 강, 뜯기, 속도형의 바늘
var _lights: Array[Dictionary] = []
var _back: Array[Dictionary] = []    # 로봇 뒤에 서는 충격 배경
var arena: Arena

func _ready() -> void:
	_build_sparks()
	_build_smokes()
	_build_rings()
	_build_shields()
	_build_bursts()
	_build_back()
	for i in LIGHT_POOL:
		var l := OmniLight3D.new()
		l.omni_range = 7.0
		l.visible = false
		add_child(l)
		_lights.append({n = l, t = 0.0, sec = 1.0, e = 0.0})
	for s in [Vector3(0.08, 0.05, 0.10), Vector3(0.14, 0.06, 0.09), Vector3(0.20, 0.06, 0.16), Vector3(0.24, 0.08, 0.12)]:
		_chips.append(MechMesh.plate(s, 0.015))

## 히트스톱: 잠깐 시간을 거의 멈춘다. 무거운 기술일수록 길게.
func hitstop(sec: float) -> void:
	_stop = maxf(_stop, sec)
	Engine.time_scale = 0.02      # 바로 다음 프레임부터 멈춘다. 한 프레임만 늦어도 주먹이 이미 떨어져 보인다
func slowmo(sec: float) -> void: _slow = sec
func shake(v: float) -> void: trauma = minf(trauma + v, 1.0)

func tick(dt: float) -> void: # dt = 실제 시간(슬로모션 영향 없음)
	_clock += dt
	_stop -= dt
	_slow -= dt
	Engine.time_scale = 0.02 if _stop > 0.0 else (0.22 if _slow > 0.0 else 1.0)
	trauma = maxf(trauma - dt * 1.9, 0.0)
	punch = lerpf(punch, 0.0, 1.0 - exp(-dt * 7.0))
	kick *= exp(-dt * 9.0)
	if _warm > 0:
		_warm -= 1
		if _warm == 0: _hide_all()
	_animate(dt)

func shake_offset() -> Vector3:
	var a := trauma * trauma
	var c := _clock * 900.0
	return Vector3(_noise.get_noise_2d(c, 0), _noise.get_noise_2d(c, 99), _noise.get_noise_2d(c, 199)) * a

func sound(n: String, pitch := 1.0, db := 0.0) -> void:
	if not _streams.has(n): _streams[n] = load("res://sounds/%s.wav" % n)
	var s := AudioStreamPlayer.new()
	s.stream = _streams[n]
	s.pitch_scale = pitch * randf_range(0.95, 1.05)
	s.volume_db = db
	s.finished.connect(s.queue_free)
	add_child(s)
	s.play()

# ---------------------------------------------------------------- 판정별 효과
## 명중. travel = 주먹이 지나가는 방향. 가시는 그쪽으로만 뻗는다. level 0 약, 1 강
func hit(at: Vector3, travel: Vector3, level: int) -> void:
	_burst(level, at, travel, 0.30 if level else 0.20, HOT, HIT)
	sparks(at, travel, Color(1.0, 0.55, 0.18), 26 if level else 12, 16.0 if level else 10.0)
	arena.pulse(HIT, 1.0 if level else 0.25)
	if level: # 배경 빛줄기는 강공격과 뜯기에만. 매번 터지면 금방 무뎌진다
		backdrop(at, HIT, 0.85, 0.30)
		ring(at, travel, HIT, 1.9, 0.24)
		light(at, HIT, 14.0, 0.22)

## 로봇 뒤 배경만 어둡게 누르고 충격점에서 빛줄기를 뻗는다
func backdrop(at: Vector3, col: Color, power: float, sec: float) -> void:
	var b := _back[0]
	if b.t < b.sec and b.p * (1.0 - b.t / b.sec) > power: return # 더 센 것이 떠 있으면 둔다
	b.t = 0.0
	b.sec = sec
	b.p = power
	b.at = at
	b.m.set_shader_parameter("col", col)
	b.m.set_shader_parameter("power", power)
	b.m.set_shader_parameter("t", 0.0)
	b.m.set_shader_parameter("seed", randf() * 50.0)
	_stand(b)
	b.n.visible = true

func _stand(b: Dictionary) -> void: # 카메라에서 충격점을 지나 조금 더 간 곳에, 카메라를 보고 선다
	var z: Vector3 = (cam.global_position - b.at).normalized()
	var x := Vector3.UP.cross(z).normalized()
	b.n.global_transform = Transform3D(Basis(x, z.cross(x), z), b.at - z * 4.0)

## 막음. out = 방벽이 바라보는 쪽(공격이 오는 쪽)
func block(at: Vector3, out: Vector3, strong: bool) -> void:
	var col := ICE
	arena.pulse(ICE, 0.7 if strong else 0.3)
	var s := _take(_shields, true)
	s.t = 0.0
	s.sec = 0.42 if strong else 0.30
	s.size = 1.35 if strong else 1.0
	s.at = at
	# 옆에서 보면 선 하나로 보이므로 카메라 쪽으로 조금 돌려 세운다
	var eye := (cam.global_position - at).normalized()
	s.out = (out.normalized() * 0.8 + (eye if eye.dot(out) > -0.2 else -eye)).normalized()
	var m: MeshInstance3D = s.n
	m.global_transform = Transform3D(_face(s.out), at).scaled_local(Vector3.ONE * s.size)
	s.m.set_shader_parameter("tint", col)
	s.r.set_shader_parameter("tint", col.lerp(Color.WHITE, 0.25))
	s.m.set_shader_parameter("power", 1.0)
	s.r.set_shader_parameter("power", 1.0)
	m.visible = true
	# 방벽 면을 따라 옆으로 미끄러지는 불꽃
	var along := Vector3.UP.cross(s.out).normalized()
	for k in [1.0, -1.0]: sparks(at, along * k + Vector3(0, 0.25, 0), col.lerp(Color.WHITE, 0.6), 12 if strong else 7, 13.0)
	ring(at, s.out, ICE, 2.6 if strong else 1.8, 0.20)
	if strong: light(at, ICE, 9.0, 0.16)

## 뜯기. 게임의 핵심이라 무엇보다 크다
func tear(at: Vector3, pull: Vector3, col: Color) -> void:
	backdrop(at, TEAR, 1.0, 0.75)
	arena.pulse(TEAR, 1.6)
	_burst(2, at, pull, 0.55, Color.WHITE, TEAR)
	_burst(1, at, pull, 0.40, HOT, HIT)
	ring(at, pull, TEAR, 3.4, 0.45)
	ring(at, Vector3.UP, col, 2.4, 0.60)
	light(at, TEAR, 20.0, 0.45)
	sparks(at, pull + Vector3(0, 0.8, 0), Color(1.0, 0.6, 0.2), 48, 18.0)
	sparks(at, -pull, col, 18, 11.0)

# ---------------------------------------------------------------- 유형별 무게감
# 걷는 내내 나는 효과라 작게 둔다. 먼지와 불꽃은 자리가 남을 때만 쓰고, 흔들림은 쌓이지 않는다.
# 화면이 어두워지는 배경과 히트스톱은 여기서 쓰지 않는다. kind는 Kinds의 "std", "swift", "heavy"

## 발을 디뎠다. at = 발 위치, mine = 내 로봇인지(상대 발소리는 조금 작다)
func step(kind: String, at: Vector3, mine: bool) -> void:
	var far := 0.0 if mine else -2.0
	match kind:
		"heavy":
			sound("step_heavy", 1.0, -10.0 + far)
			_dust(at, 6, Vector3.UP, 88.0, 2.2)
			_rumble(0.26 if mine else 0.20)
		"swift": sound("step_swift", 1.0, -24.0 + far)
		_: sound("step", 1.0, -13.0 + far)

## 휘두른다
func swing(kind: String, strong: bool) -> void:
	match kind:
		"heavy": sound("swing_heavy", 0.80 if strong else 1.0, 3.0 if strong else 0.0)
		"swift": sound("swing_swift", 0.80 if strong else 1.10, 0.0 if strong else -2.0)
		_: sound("whoosh", 0.75 if strong else 1.15, -2.0)

## 대시를 시작했다. at = 로봇의 바닥 위치, dir = 나아가는 쪽
func dash(kind: String, at: Vector3, dir: Vector3) -> void:
	var back := -dir.normalized()
	match kind:
		"heavy": # 바닥을 밀어내며 먼지가 뒤로 낮게 깔린다
			sound("dash_heavy", 1.0, -1.0)
			_dust(Vector3(at.x, 0.25, at.z) + back * 0.4, 10, back + Vector3(0, 0.2, 0), 50.0, 5.0, 0.9)
			_rumble(0.42)
		"swift": # 등 높이에서 뒤로 곧게 뿜는다
			sound("dash_swift", 1.0, -8.0)
			sparks(at + back * 0.6 + Vector3(0, 2.7, 0), back + Vector3(0, -0.25, 0), JET, 18, 10.0, true, 14.0)
			_dust(Vector3(at.x, 0.2, at.z) + back * 0.6, 4, back, 25.0, 5.0)
		_: sound("whoosh", 1.35, -12.0)

## 맞혔다. hit()와 함께 부르면 그 위에 유형의 차이만 얹는다
func strike(kind: String, at: Vector3, travel: Vector3, strong: bool) -> void:
	match kind:
		"heavy": # 깊고 무겁게: 느리게 퍼지는 두 번째 고리, 발밑까지 눌린 먼지
			sound("strike_heavy", 0.85 if strong else 1.15, 3.0 if strong else -1.0)
			ring(at, travel, HIT, 2.9 if strong else 1.7, 0.46 if strong else 0.34)
			_dust(Vector3(at.x, 0.2, at.z), 9 if strong else 5, Vector3.UP, 88.0, 3.8 if strong else 2.4, 1.3 if strong else 0.8)
			shake(0.15 if strong else 0.10)
		"swift": # 날카롭고 짧게: 몸을 꿰뚫는 가는 바늘
			sound("strike_swift", 0.90 if strong else 1.15, -3.0 if strong else -6.0)
			_burst(3, at, travel, 0.17 if strong else 0.13, Color.WHITE, HIT, 1.0 if strong else 0.72)

func _rumble(v: float) -> void: trauma = maxf(trauma, v)   # 더하지 않고 바닥값만 준다. 걸음이 쌓여 화면이 떨리지 않게

func _dust(at: Vector3, amount: int, dir: Vector3, spread: float, speed: float, wide := 0.45) -> void: # 낮게 깔리고 빨리 사라지는 먼지
	if _smokes.filter(func(s): return s.t >= s.sec).size() < 2: return # 한 자리는 늘 부서지는 연기를 위해 남긴다
	_puff(at, amount, dir, spread, speed, 0.65, wide, Color(1.25, 1.2, 1.1, 1.5))

func _burst(i: int, at: Vector3, travel: Vector3, sec: float, hot: Color, edge: Color, size := 1.0) -> void:
	var b := _bursts[i]
	var z := (cam.global_position - at).normalized() if cam else Vector3.BACK
	var y := travel - z * travel.dot(z)          # 화면에 비친 방향
	if y.length() < 0.15: y = Vector3.UP - z * z.y
	y = y.normalized()
	b.n.global_transform = Transform3D(Basis(y.cross(z), y, z), at).scaled_local(Vector3.ONE * size)
	b.t = 0.0
	b.sec = sec
	b.m.set_shader_parameter("hot", hot)
	b.m.set_shader_parameter("edge", edge)
	b.m.set_shader_parameter("t", 0.0)
	b.n.visible = true

## minor = 장식용. 빈 자리가 없으면 중요한 불꽃을 뺏지 않고 그냥 건너뛴다
func sparks(at: Vector3, dir: Vector3, col: Color, amount: int, speed: float, minor := false, spread := 38.0) -> void:
	var s := _take(_sparks, not minor)
	if s.is_empty(): return
	var p: CPUParticles3D = s.n
	s.t = 0.0
	s.sec = 0.55
	p.amount = amount
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.25
	p.initial_velocity_max = speed
	p.color = col
	p.global_position = at
	p.visible = true
	p.restart()

func smoke(at: Vector3, amount := 10) -> void:
	_puff(at, amount, Vector3.UP, 85.0, 2.6, 1.2, 0.0, Color.WHITE)

func _puff(at: Vector3, amount: int, dir: Vector3, spread: float, speed: float, life: float, wide: float, col: Color) -> void:
	var s := _take(_smokes, false)
	if s.is_empty(): return
	var p: CPUParticles3D = s.n
	s.t = 0.0
	s.sec = life + 0.1
	p.amount = mini(amount, 10)
	p.lifetime = life
	p.color = col
	p.emission_box_extents = Vector3(wide, 0.04, wide)   # 처음부터 퍼져 있어야 멈춘 순간에 공처럼 뭉쳐 보이지 않는다
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.23
	p.initial_velocity_max = speed
	p.global_position = at
	p.visible = true
	p.restart()

func ring(at: Vector3, normal: Vector3, col: Color, size: float, sec := 0.3) -> void:
	var r := _take(_rings, true)
	r.t = 0.0
	r.sec = sec
	r.size = size
	r.col = col
	r.n.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal.normalized())), at).scaled_local(Vector3.ONE * 0.1)
	r.m.albedo_color = col
	r.n.visible = true

func light(at: Vector3, col: Color, energy: float, sec: float) -> void:
	var l := _take(_lights, true)
	l.t = 0.0
	l.sec = sec
	l.e = energy
	l.n.light_color = col
	l.n.light_energy = energy
	l.n.global_position = at
	l.n.visible = true

func debris(at: Vector3, dir: Vector3, mat: Material, count: int) -> void:
	for i in count:
		var m: MeshInstance3D
		if _debris.size() >= DEBRIS_MAX: m = _debris.pop_front().n # 가장 오래된 조각을 다시 쓴다
		else:
			m = MeshInstance3D.new()
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
		m.mesh = _chips.pick_random()
		m.material_override = mat
		m.position = at
		var v := dir * randf_range(1.0, 5.0) + Vector3(randf_range(-3, 3), randf_range(1.5, 6), randf_range(-2, 2))
		_debris.append({n = m, v = v, w = Vector3(randf_range(-14, 14), randf_range(-14, 14), 0), t = 3.5})

# ---------------------------------------------------------------- 매 프레임
func _take(pool: Array[Dictionary], steal: bool) -> Dictionary: # 쉬는 것을 꺼낸다. 없으면 가장 오래된 것
	var old: Dictionary = pool[0]
	for s in pool:
		if s.t >= s.sec: return s
		if s.t / s.sec > old.t / old.sec: old = s
	return old if steal else {}

func _run(pool: Array[Dictionary], dt: float, draw: Callable) -> void:
	for s in pool:
		if s.t >= s.sec: continue
		s.t += dt
		if s.t >= s.sec: s.n.visible = false
		else: draw.call(s, s.t / s.sec)

func _animate(dt: float) -> void:
	# 모양은 실제 시간으로 움직인다. 히트스톱으로 로봇이 멈춘 동안에도 충격이 퍼진다
	_run(_bursts, dt, func(b, u): b.m.set_shader_parameter("t", u))
	_run(_back, dt, func(b, u):
		_stand(b)
		b.m.set_shader_parameter("t", u)
		b.m.set_shader_parameter("power", b.p * (1.0 - smoothstep(0.35, 1.0, u))))
	_run(_rings, dt, func(r, u):
		var e := 1.0 - pow(1.0 - u, 4.0)
		r.n.basis = r.n.basis.orthonormalized().scaled_local(Vector3(r.size, r.size * 0.4, r.size) * maxf(e, 0.1))
		var c: Color = r.col * (2.0 * (1.0 - u))
		c.a = 1.0 - u
		r.m.albedo_color = c)
	_run(_shields, dt, func(s, u):
		var pop := 1.0 + 0.35 * exp(-u * 14.0)     # 크게 떴다가 제 크기로 조여든다
		s.n.global_transform = Transform3D(_face(s.out), s.at).scaled_local(Vector3.ONE * s.size * pop)
		var a := 1.0 - smoothstep(0.55, 1.0, u)
		s.m.set_shader_parameter("power", a)
		s.m.set_shader_parameter("hit", clampf(u * 1.5, 0.01, 1.0))
		s.r.set_shader_parameter("power", a))
	_run(_lights, dt, func(l, u): l.n.light_energy = l.e * (1.0 - u) * (1.0 - u))
	# 입자는 게임 시간으로 움직인다
	var gt := dt * Engine.time_scale
	_run(_sparks, gt, func(_s, _u): pass)
	_run(_smokes, gt, func(_s, _u): pass)

func _process(dt: float) -> void:
	for i in range(_debris.size() - 1, -1, -1):
		var d: Dictionary = _debris[i]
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
			_debris.remove_at(i)

func _hide_all() -> void:
	for pool in [_sparks, _smokes, _rings, _shields, _bursts, _lights, _back]:
		for s in pool:
			if s.t >= s.sec: s.n.visible = false

static func _face(out: Vector3) -> Basis: # +Z가 out을 보게 한다
	var x := Vector3.UP.cross(out)
	x = x.normalized() if x.length() > 0.05 else Vector3.RIGHT
	return Basis(x, out.cross(x), out)

# ---------------------------------------------------------------- 미리 만들기
func _idle(n: Node3D, more := {}) -> Dictionary: # 첫 프레임에는 점처럼 작게 보이는 상태로 둔다
	n.position = Vector3(0, 2.5, 0)
	n.scale = Vector3.ONE * 0.002
	add_child(n)
	var d := {n = n, t = 1.0, sec = 1.0}
	d.merge(more)
	return d

func _build_sparks() -> void:
	var b := BoxMesh.new()
	b.size = Vector3(0.03, 0.26, 0.03)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(3.5, 3.5, 3.5)
	b.material = m
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1)); sc.add_point(Vector2(1, 0))
	for i in SPARK_POOL:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.lifetime = 0.5
		p.explosiveness = 1.0
		p.spread = 38.0
		p.gravity = Vector3(0, -13, 0)
		p.damping_min = 2.0
		p.damping_max = 5.0
		p.particle_flag_align_y = true
		p.scale_amount_min = 0.4
		p.scale_amount_max = 1.3
		p.scale_amount_curve = sc
		p.mesh = b
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = Vector3(0, -0.6, 0)  # 바닥 밑에서 한 번 터뜨려 둔다
		p.amount = 2
		p.emitting = true
		add_child(p)
		_sparks.append({n = p, t = 1.0, sec = 1.0})

func _build_smokes() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0.5, 0.48, 0.45, 0.20)); g.set_color(1, Color(0.3, 0.3, 0.3, 0))
	var soft := Gradient.new()
	soft.set_color(0, Color.WHITE); soft.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = soft
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	var q := QuadMesh.new()
	q.material = m
	for i in SMOKE_POOL:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.lifetime = 1.2
		p.explosiveness = 0.95
		p.direction = Vector3.UP
		p.spread = 85.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 2.6
		p.damping_min = 2.0
		p.damping_max = 3.0
		p.gravity = Vector3(0, 0.5, 0)
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.7
		p.color_ramp = g
		p.mesh = q
		p.position = Vector3(0, -2.5, 0)
		p.amount = 1
		p.emitting = true
		add_child(p)
		_smokes.append({n = p, t = 1.0, sec = 1.0})

func _build_rings() -> void:
	var t := TorusMesh.new()
	t.inner_radius = 0.95
	t.outer_radius = 1.0
	t.rings = 36
	t.ring_segments = 4
	for i in RING_POOL:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var m := MeshInstance3D.new()
		m.mesh = t
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rings.append(_idle(m, {m = mat, size = 1.0, col = Color.WHITE}))

func _build_shields() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(2.4, 2.4)
	# 육각 테두리. 무늬만 있는 방벽은 밝은 배경에 묻혀서 두꺼운 테를 한 겹 덧댄다
	var rim := ArrayMesh.new()
	var v := PackedVector3Array()
	for i in 6:
		var a := Vector3.UP.rotated(Vector3.BACK, i * TAU / 6.0)
		var b := Vector3.UP.rotated(Vector3.BACK, (i + 1) * TAU / 6.0)
		v.append_array([a * 1.24, b * 1.24, b * 1.12, a * 1.24, b * 1.12, a * 1.12])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	rim.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var rs := Shader.new()
	rs.code = "shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(1.0);
uniform float power = 0.0;
void fragment(){ ALBEDO = tint * 2.2; ALPHA = power; }"
	for i in SHIELD_POOL:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/barrier.gdshader")
		var r := ShaderMaterial.new()
		r.shader = rs
		var n := MeshInstance3D.new()
		n.mesh = q
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var o := MeshInstance3D.new()
		o.mesh = rim
		o.material_override = r
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(o)
		_shields.append(_idle(n, {m = m, r = r, size = 1.0, at = Vector3.ZERO, out = Vector3.BACK}))

func _build_back() -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/impact_back.gdshader")
	m.render_priority = -1
	var q := QuadMesh.new()
	q.size = Vector2(34, 34)
	var n := MeshInstance3D.new()
	n.mesh = q
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_back.append(_idle(n, {m = m, p = 0.0, at = Vector3.ZERO}))

func _build_bursts() -> void:
	var sh := Shader.new()
	sh.code = BURST_SHADER
	# 가시 수, 퍼지는 각도, 길이, 굵기, 안쪽 빈 반지름(로봇이 가려지지 않게 가운데를 비운다)
	for k in [[6, 38.0, 2.1, 0.16, 0.25], [11, 60.0, 3.4, 0.22, 0.40], [18, 180.0, 4.0, 0.20, 0.75], [3, 6.0, 7.0, 0.10, 0.10]]:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.render_priority = 2
		var n := MeshInstance3D.new()
		n.mesh = _spikes(k[0], deg_to_rad(k[1]), k[2], k[3], k[4])
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bursts.append(_idle(n, {m = m}))

static func _spikes(count: int, half: float, length: float, width: float, hole: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var v := PackedVector3Array(); var nn := PackedVector3Array()
	var uv := PackedVector2Array(); var uv2 := PackedVector2Array()
	for i in count:
		var u := (i + 0.5) / count * 2.0 - 1.0
		var a := u * half + rng.randf_range(-0.5, 0.5) * half / count
		var dir := Vector3(sin(a), cos(a), 0)
		var side := Vector3(dir.y, -dir.x, 0)
		# 진행 방향 쪽 가시가 가장 길다
		var ln := length * lerpf(1.0, 0.5, absf(u)) * (1.0 if i % 2 == 0 else 0.62)
		var w := width * rng.randf_range(0.8, 1.2)
		var base := dir * hole
		var mid := dir * lerpf(hole, ln, 0.3)
		var pts := [base, mid - side * w, mid + side * w, mid - side * w, dir * ln, mid + side * w]
		var tv := [Vector2(0, 0), Vector2(-1, 0.3), Vector2(1, 0.3), Vector2(-1, 0.3), Vector2(0, 1), Vector2(1, 0.3)]
		for j in 6:
			v.append(pts[j]); nn.append(dir); uv.append(tv[j]); uv2.append(Vector2(ln, 0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
