@tool
class_name Mech
extends Node3D
## 코드로 조립한 로봇. robot.tscn을 열면 에디터에서 바로 보인다.
## 정면은 +Z. 손과 발은 목표 위치만 주면 팔꿈치/무릎이 알아서 굽는다(2관절 IK).

signal impact(move: StringName)

@export_enum("std", "swift", "heavy") var kind := "std"   # 생김새. 트리에 넣기 전에 정한다
@export var paint_main := Color(0.66, 0.25, 0.04):
	set(v):
		paint_main = v
		_repaint()
@export var paint_sub := Color(0.72, 0.68, 0.58):
	set(v):
		paint_sub = v
		_repaint()
@export var glow := Color(0.25, 0.95, 0.80):
	set(v):
		glow = v
		_repaint()
@export_range(0, 1) var wear := 0.55:
	set(v):
		wear = v
		_repaint()

const UPPER := 0.92
const FORE := 1.0
const THIGH := 1.12
const SHIN := 1.18

# ---------------------------------------------------------------- 자세
# hips 골반 위치 / hr 골반 회전 / cr 상체 회전 / head 머리 회전
# l, r 손 위치 / fl, fr 발목 위치 / el, er 팔꿈치가 향할 쪽
const IDLE := {
	hips = Vector3(0, 2.12, 0), hr = Vector3(0.05, -0.30, 0), cr = Vector3(0.14, -0.22, 0), head = Vector3(0.05, 0, 0),
	l = Vector3(0.62, 3.45, 1.40), r = Vector3(-0.62, 3.30, 0.95), fl = Vector3(0.62, 0.34, 0.62), fr = Vector3(-0.72, 0.34, -0.62),
	el = Vector3(0.9, -1, -0.2), er = Vector3(-0.9, -1, -0.2)}

static func pose(o: Dictionary) -> Dictionary:
	var p := IDLE.duplicate()
	p.merge(o, true)
	return p

# 동작 = [시간, 이징, 자세, 이벤트] 목록. 이징: "in" 가속, "out" 감속, "io" 부드럽게, "snap" 확 꽂히기
static var MOVES := {
	&"attack": [
		[0.40, "out", {hips = Vector3(-0.12, 1.92, -0.35), hr = Vector3(0, -0.65, 0), cr = Vector3(0.05, -0.60, -0.06), l = Vector3(0.55, 3.45, 1.15), r = Vector3(-1.35, 3.10, -0.75), er = Vector3(-0.6, 0.1, -1)}, ""],
		[0.10, "in", {hips = Vector3(0.05, 1.95, 0.95), hr = Vector3(0.10, 0.35, 0), cr = Vector3(0.22, 0.55, 0.05), l = Vector3(0.95, 3.05, 0.65), r = Vector3(-0.05, 3.42, 2.95), fl = Vector3(0.62, 0.34, 1.35), er = Vector3(-1, -0.2, 0)}, "impact"],
		[0.22, "out", {hips = Vector3(0.10, 1.90, 1.10), hr = Vector3(0.12, 0.45, 0), cr = Vector3(0.26, 0.65, 0.05), l = Vector3(1.0, 3.0, 0.6), r = Vector3(0.10, 3.32, 3.05), fl = Vector3(0.62, 0.34, 1.35), er = Vector3(-1, -0.2, 0)}, ""],
		[0.50, "io", {}, ""]],
	&"guard": [
		[0.16, "out", {hips = Vector3(0, 1.88, -0.10), hr = Vector3(0.10, -0.1, 0), cr = Vector3(0.22, -0.05, 0), head = Vector3(0.22, 0, 0), l = Vector3(0.30, 4.05, 1.12), r = Vector3(-0.30, 3.95, 1.22), el = Vector3(0.25, -1, 0.3), er = Vector3(-0.25, -1, 0.3)}, "guard"],
		[0.75, "io", {hips = Vector3(0, 1.84, -0.12), hr = Vector3(0.10, -0.1, 0), cr = Vector3(0.24, -0.05, 0), head = Vector3(0.22, 0, 0), l = Vector3(0.30, 4.05, 1.12), r = Vector3(-0.30, 3.95, 1.22), el = Vector3(0.25, -1, 0.3), er = Vector3(-0.25, -1, 0.3)}, "guard_off"],
		[0.40, "io", {}, ""]],
	&"break": [
		[0.55, "out", {hips = Vector3(0, 2.20, -0.30), hr = Vector3(-0.16, -0.1, 0), cr = Vector3(-0.32, 0, 0), head = Vector3(0.0, 0, 0), l = Vector3(0.36, 5.35, -0.10), r = Vector3(-0.36, 5.35, -0.10), el = Vector3(1, 0.1, 0.3), er = Vector3(-1, 0.1, 0.3)}, ""],
		[0.10, "in", {hips = Vector3(0, 1.80, 1.00), hr = Vector3(0.28, 0, 0), cr = Vector3(0.52, 0, 0), head = Vector3(0.1, 0, 0), l = Vector3(0.32, 3.15, 2.85), r = Vector3(-0.32, 3.15, 2.85), fl = Vector3(0.66, 0.34, 1.40), el = Vector3(1, 0, 0), er = Vector3(-1, 0, 0)}, "impact"],
		[0.30, "out", {hips = Vector3(0, 1.65, 1.10), hr = Vector3(0.34, 0, 0), cr = Vector3(0.62, 0, 0), head = Vector3(0.0, 0, 0), l = Vector3(0.34, 2.15, 2.65), r = Vector3(-0.34, 2.15, 2.65), fl = Vector3(0.66, 0.34, 1.40), el = Vector3(1, 0, 0), er = Vector3(-1, 0, 0)}, ""],
		[0.55, "io", {}, ""]],
	&"hit": [
		[0.07, "out", {hips = Vector3(0.12, 2.0, -0.65), hr = Vector3(-0.22, 0.25, 0.05), cr = Vector3(-0.38, 0.45, 0.12), head = Vector3(-0.45, 0.6, 0.2), l = Vector3(1.55, 3.0, 0.55), r = Vector3(-1.45, 2.7, 0.35)}, ""],
		[0.28, "out", {hips = Vector3(0.12, 1.88, -0.80), hr = Vector3(-0.10, 0.2, 0.05), cr = Vector3(-0.15, 0.35, 0.10), head = Vector3(0.1, 0.4, 0.1), l = Vector3(1.35, 2.6, 0.7), r = Vector3(-1.35, 2.5, 0.6)}, ""],
		[0.45, "io", {}, ""]],
	&"blocked": [
		[0.10, "out", {hips = Vector3(0, 2.1, 0.15), hr = Vector3(-0.12, -0.3, 0), cr = Vector3(-0.22, -0.45, 0), r = Vector3(-1.5, 3.9, 0.3), l = Vector3(1.0, 3.2, 0.9)}, ""],
		[0.45, "io", {}, ""]],
	&"stagger": [
		[0.08, "out", {hips = Vector3(0, 1.75, -0.60), hr = Vector3(-0.15, 0, 0), cr = Vector3(-0.35, 0, 0), head = Vector3(0.35, 0, 0), l = Vector3(1.75, 2.5, 0.5), r = Vector3(-1.75, 2.5, 0.5)}, ""],
		[0.60, "io", {hips = Vector3(0, 1.60, -0.70), hr = Vector3(0.15, 0, 0), cr = Vector3(0.35, 0, 0), head = Vector3(0.4, 0.1, 0), l = Vector3(1.1, 1.9, 0.6), r = Vector3(-1.1, 1.9, 0.6)}, ""],
		[0.50, "io", {}, ""]],
	&"counter": [
		[0.10, "out", {hips = Vector3(0, 1.9, 0), cr = Vector3(0.1, 0.45, 0), l = Vector3(1.1, 3.1, -0.1), el = Vector3(1, 0, -0.6)}, ""],
		[0.08, "in", {hips = Vector3(0, 1.95, 0.85), hr = Vector3(0.05, -0.5, 0), cr = Vector3(0.2, -0.55, 0), l = Vector3(0.05, 3.5, 2.85), fl = Vector3(0.62, 0.34, 1.2)}, "impact"],
		[0.16, "out", {hips = Vector3(0, 1.95, 0.9), hr = Vector3(0.05, -0.5, 0), cr = Vector3(0.2, -0.6, 0), l = Vector3(0.05, 3.5, 2.95), fl = Vector3(0.62, 0.34, 1.2)}, ""],
		[0.40, "io", {}, ""]],
	&"ko": [
		[0.10, "out", {hips = Vector3(0, 2.1, -0.70), hr = Vector3(-0.3, 0.2, 0.1), cr = Vector3(-0.5, 0.4, 0.1), head = Vector3(-0.7, 0.4, 0.2), l = Vector3(1.6, 3.6, 0.4), r = Vector3(-1.6, 3.4, 0.3)}, ""],
		[0.70, "in", {hips = Vector3(0, 1.10, -0.55), hr = Vector3(0.10, 0.05, 0), cr = Vector3(0.30, 0.05, 0.05), head = Vector3(0.5, 0.1, 0.1), l = Vector3(1.15, 1.2, 0.3), r = Vector3(-1.15, 1.2, 0.2)}, "thud"],
		[0.50, "out", {hips = Vector3(0, 1.02, -0.50), hr = Vector3(0.22, 0.05, 0.03), cr = Vector3(0.62, 0.05, 0.10), head = Vector3(1.05, 0.1, 0.15), l = Vector3(1.0, 0.75, 0.55), r = Vector3(-1.0, 0.75, 0.45)}, "dead"]],
}

var cur := IDLE.duplicate()
var _from := IDLE
var _to := IDLE
var _seq: Array = []
var _t := 0.0
var _dur := 0.0
var _ease := "io"
var _event := ""
var _time := randf() * 9.0
var busy := false
var dead := false
var slide := 0.0              # 밀려난 거리(스프링으로 복귀)
var _slide_v := 0.0
var flash := 0.0
var _barrier := 0.0
var _barrier_on := false
var _barrier_hit := 1.0
var _eye := 1.0

var part := {}
var m_main: ShaderMaterial
var m_sub: ShaderMaterial
var m_frame: StandardMaterial3D
var m_steel: StandardMaterial3D
var m_glow: StandardMaterial3D
var m_barrier: ShaderMaterial
var jets: Array[MeshInstance3D] = []
var core_light: OmniLight3D
var home := Vector3.ZERO
var free_move := false

func _ready() -> void:
	home = position
	for c in get_children(true):
		if c.has_meta("mech"): c.free()
	_make_materials()
	_build()
	_apply()

func play(move: StringName) -> void:
	if dead: return
	_seq = MOVES[move].duplicate()
	busy = true
	_next()

func play_seq(s: Array) -> void:
	if dead: return
	_seq = s.duplicate()
	busy = true
	_next()

func stop_seq() -> void:
	_seq = []
	busy = false

func _pre_apply(_dt: float) -> void: pass # 자식 클래스가 자세를 마지막에 손볼 때 쓴다

func _next() -> void:
	if _seq.is_empty():
		busy = false
		_dur = 0.0
		return
	var k: Array = _seq.pop_front()
	_from = cur.duplicate()
	_to = pose(k[2])
	_dur = k[0]
	_ease = k[1]
	_event = k[3]
	_t = 0.0

func shove(v: float) -> void: _slide_v += v
func hit_flash() -> void: flash = 1.0
func barrier_hit() -> void: _barrier_hit = 0.0

func _process(dt: float) -> void:
	_time += dt
	if busy:
		_t += dt
		var u := clampf(_t / _dur, 0, 1)
		match _ease:
			"in": u = u * u * u
			"out": u = 1.0 - pow(1.0 - u, 3.0)
			_: u = u * u * (3.0 - 2.0 * u)
		for k in cur: cur[k] = _from[k].lerp(_to[k], u)
		if _t >= _dur:
			match _event:
				"impact": impact.emit(&"impact")
				"thud": impact.emit(&"thud")
				"guard": _barrier_on = true
				"guard_off": _barrier_on = false
				"dead": dead = true
				"": pass
				_: impact.emit(StringName(_event))
			_next()
	if not Engine.is_editor_hint() and not free_move:
		_slide_v += (-slide * 26.0 - _slide_v * 7.0) * dt
		slide += _slide_v * dt
		position = home - basis.z * slide
	flash = move_toward(flash, 0.0, dt * 9.0)
	_barrier = move_toward(_barrier, 1.0 if _barrier_on else 0.0, dt * (12.0 if _barrier_on else 4.0))
	_barrier_hit = minf(_barrier_hit + dt * 2.6, 1.0)
	_eye = move_toward(_eye, 0.0 if dead else 1.0, dt * 1.5)
	m_main.set_shader_parameter("flash", flash)
	m_sub.set_shader_parameter("flash", flash)
	m_barrier.set_shader_parameter("power", _barrier)
	m_barrier.set_shader_parameter("hit", _barrier_hit if _barrier_hit < 1.0 else 0.0)
	part.shield.visible = _barrier > 0.01
	part.shield.scale = Vector3.ONE * (0.8 + 0.2 * _barrier)
	m_glow.emission_energy_multiplier = (3.2 + sin(_time * 2.4) * 0.5) * _eye + flash * 4.0
	core_light.light_energy = 1.1 * _eye
	var thrust := 0.25 if not busy else (1.0 if _ease == "in" else 0.45)
	for j in jets:
		j.scale = Vector3.ONE * (thrust * _eye * randf_range(0.8, 1.15) + 0.001)
	_pre_apply(dt)
	_apply()

# ---------------------------------------------------------------- 뼈대 계산
func _apply() -> void:
	var p := cur
	var calm := 0.0 if dead else 1.0
	var br := sin(_time * 2.0) * 0.035 * calm
	var sway := sin(_time * 1.3) * 0.03 * calm
	var hips := Transform3D(Basis.from_euler(p.hr), p.hips + Vector3(sway, br, 0))
	var chest := hips * Transform3D(Basis.from_euler(p.cr), Vector3(0, 0.50, 0))
	part.hips.transform = hips
	part.waist.transform = hips * Transform3D(Basis.from_euler(p.cr * 0.5), Vector3(0, 0.26, 0))
	part.chest.transform = chest
	part.head.transform = Transform3D(Basis.from_euler(p.head + p.cr * 0.25), chest * Vector3(0, 1.36, 0.16))
	for s in [1, -1]:
		var n := "l" if s > 0 else "r"
		var sh := chest * Vector3(1.10 * s, 0.98, 0)
		var hand: Vector3 = p[n] + Vector3(0, br * 1.6, 0)
		var e := _ik(sh, hand, UPPER, FORE, p["e" + n])
		hand = e + (hand - e).normalized() * FORE
		var ub := _limb(e - sh, -Vector3(p["e" + n]) * 0.4 + chest.basis.z)
		part["upper_" + n].transform = Transform3D(ub, sh)
		part["pauldron_" + n].transform = Transform3D(chest.basis.orthonormalized().slerp(ub, 0.35), sh)
		var fb := _limb(hand - e, chest.basis.z + Vector3(0, 0.4, 0))
		part["fore_" + n].transform = Transform3D(fb, e)
		part["fist_" + n].transform = Transform3D(fb, hand)
		var hj := hips * Vector3(0.46 * s, -0.12, 0)
		var foot: Vector3 = p["f" + n]
		var k := _ik(hj, foot, THIGH, SHIN, Vector3(0.28 * s, 0.1, 1))
		foot = k + (foot - k).normalized() * SHIN
		part["thigh_" + n].transform = Transform3D(_limb(k - hj, Vector3(0.28 * s, 0, 1)), hj)
		part["shin_" + n].transform = Transform3D(_limb(foot - k, Vector3(0.28 * s, 0, 1)), k)
		part["foot_" + n].transform = Transform3D(Basis(Vector3.UP, 0.28 * s), foot)

func _ik(a: Vector3, t: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var d := clampf(a.distance_to(t), absf(l1 - l2) + 0.05, l1 + l2 - 0.01)
	var dir := (t - a).normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var side := (pole - dir * pole.dot(dir)).normalized()
	return a + dir * x + side * sqrt(maxf(l1 * l1 - x * x, 0.0))

func _limb(dir: Vector3, front: Vector3) -> Basis:
	var y := -dir.normalized()
	var x := y.cross(front).normalized()
	return Basis(x, y, x.cross(y))

# ---------------------------------------------------------------- 재질
func _make_materials() -> void:
	m_main = ShaderMaterial.new()
	m_main.shader = load("res://shaders/armor.gdshader")
	m_sub = m_main.duplicate()
	m_frame = StandardMaterial3D.new()
	m_frame.albedo_color = Color(0.10, 0.105, 0.12)
	m_frame.metallic = 0.5
	m_frame.roughness = 0.45
	m_steel = StandardMaterial3D.new()
	m_steel.albedo_color = Color(0.62, 0.62, 0.64)
	m_steel.metallic = 1.0
	m_steel.roughness = 0.2
	m_glow = StandardMaterial3D.new()
	m_glow.emission_enabled = true
	m_barrier = ShaderMaterial.new()
	m_barrier.shader = load("res://shaders/barrier.gdshader")
	_repaint()

func _repaint() -> void: # export 값이 바뀔 때마다 다시 칠한다
	if m_main == null: return
	m_main.set_shader_parameter("paint", paint_main)
	m_sub.set_shader_parameter("paint", paint_sub)
	m_main.set_shader_parameter("wear", wear)
	m_sub.set_shader_parameter("wear", wear)
	m_main.set_shader_parameter("paint2", paint_sub)
	m_sub.set_shader_parameter("paint2", paint_sub)
	# 윤곽 빛은 눈 색을 섞어서 두 로봇이 서로 다르게 빛나게 한다
	for m in [m_main, m_sub]: m.set_shader_parameter("rim", glow.lerp(Color(0.70, 0.84, 1.0), 0.65))
	if RenderingServer.get_current_rendering_method() != "gl_compatibility": # Forward+는 어두운 쪽이 더 밝게 나온다
		for m in [m_main, m_sub]: m.set_shader_parameter("rim_power", 0.22)
	m_glow.albedo_color = glow * 0.4
	m_glow.emission = glow
	m_barrier.set_shader_parameter("tint", glow)
	if core_light: core_light.light_color = glow

# ---------------------------------------------------------------- 조립
# 작은 판 수백 개를 부위마다 두 메시(장갑, 발광)로 합친다. 합친 메시는 로봇끼리 나눠 쓴다.
# 장갑 메시는 부위 노드의 직계 자식이고 material_override가 m_main이다(fighter.gd의 show_harm이 여기에 harm을 넣는다).
static var _baked_kinds := {}    # 유형 -> 부위 이름 -> [장갑 메시, 발광 메시]
var _baked := {}                 # 내 유형의 메시. 비어 있으면 새로 굽는다
var _batch := {}                 # 부위 노드 -> [장갑 Batch, 발광 Batch]

func _part(n: String) -> Node3D:
	var x := Node3D.new()
	x.name = n
	x.set_meta("mech", true)
	add_child(x, false, Node.INTERNAL_MODE_FRONT)
	part[n] = x
	return x

func _add(to: Node3D, mesh: Mesh, mat: Material, pos: Vector3, deg := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = deg
	to.add_child(m)
	return m

func _merge(to: Node3D, mesh: Mesh, mat: Material, pos: Vector3, deg: Vector3) -> void:
	if not _batch.has(to): _batch[to] = [MechMesh.Batch.new(), MechMesh.Batch.new()]
	var at := Transform3D(Basis.from_euler(deg * PI / 180.0), pos)
	if mat == m_glow: _batch[to][1].add(mesh, at)
	else: _batch[to][0].add(mesh, at, [m_main, m_sub, m_frame, m_steel].find(mat) / 3.0)

func _box(to: Node3D, mat: Material, size: Vector3, pos: Vector3, deg := Vector3.ZERO, bev := 0.04, taper := Vector2.ONE, shift := Vector2.ZERO) -> void:
	if _baked.is_empty(): _merge(to, MechMesh.plate(size, bev, taper, shift), mat, pos, deg)

func _rod(to: Node3D, mat: Material, r: float, h: float, pos: Vector3, deg := Vector3.ZERO, r2 := -1.0, seg := 20) -> void:
	if _baked.is_empty(): _merge(to, MechMesh.tube(r, h, r2, seg), mat, pos, deg)

func _joint(to: Node3D, r: float, w: float, pos: Vector3) -> void:
	# 관절: 짙은 원통 + 밝은 축 + 안쪽 홈
	_rod(to, m_frame, r, w, pos, Vector3(0, 0, 90))
	_rod(to, m_steel, r * 0.62, w + 0.05, pos, Vector3(0, 0, 90))
	_rod(to, m_frame, r * 0.34, w + 0.08, pos, Vector3(0, 0, 90), -1.0, 6)

func _build() -> void:
	_baked = _baked_kinds.get(kind, {})
	# 유형마다 겉모양만 다르다. 관절 위치와 뼈 길이는 _apply()가 정하므로 어느 유형이나 같다.
	var pre: String = {"swift": "_swift_", "heavy": "_heavy_"}.get(kind, "_build_")
	for n in ["hips", "chest", "head"]: call(pre + n)
	for s in [1, -1]:
		call(pre + "arm", s, "l" if s > 0 else "r")
		call(pre + "leg", s, "l" if s > 0 else "r")
	if _baked.is_empty():
		var made := {}
		for x in _batch: made[String(x.name)] = _batch[x].map(func(b): return b.commit() if b.v.size() else null)
		_baked = made
		_baked_kinds[kind] = made
		_batch.clear()
	for k in _baked:
		if _baked[k][0]: _add(part[k], _baked[k][0], m_main, Vector3.ZERO)
		if _baked[k][1]: _add(part[k], _baked[k][1], m_glow, Vector3.ZERO).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _lights(c: Node3D) -> void: # 가슴 코어 불빛과 방어막. 합치지 않고 따로 둔다
	core_light = OmniLight3D.new()
	core_light.position = Vector3(0, 0.74, 0.95)
	core_light.omni_range = 2.2
	core_light.light_color = glow
	c.add_child(core_light)
	var q := QuadMesh.new()
	q.size = Vector2(2.9, 2.9)
	var shield := _add(self, q, m_barrier, Vector3(0, 3.3, 1.85))
	shield.set_meta("mech", true)
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part["shield"] = shield

func _jet(c: Node3D, r: float, h: float, pos: Vector3, deg: Vector3) -> void: # 추진 불꽃. 매 프레임 크기가 변한다
	var j := _add(c, MechMesh.tube(r * 0.2, h, r), m_glow, pos, deg)
	j.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jets.append(j)

# ---- 표준형
func _build_hips() -> void:
	var h := _part("hips")
	_box(h, m_frame, Vector3(0.78, 0.34, 0.52), Vector3(0, 0.02, 0), Vector3.ZERO, 0.06)
	_box(h, m_main, Vector3(0.40, 0.52, 0.16), Vector3(0, -0.10, 0.32), Vector3(8, 0, 0), 0.04, Vector2(1.7, 1.2))
	_box(h, m_sub, Vector3(0.16, 0.30, 0.06), Vector3(0, -0.08, 0.42), Vector3(8, 0, 0), 0.02, Vector2(1.6, 1))
	_box(h, m_main, Vector3(0.60, 0.40, 0.14), Vector3(0, -0.06, -0.32), Vector3(-10, 0, 0), 0.04, Vector2(1.25, 1))
	for s in [1, -1]:
		_box(h, m_main, Vector3(0.12, 0.56, 0.50), Vector3(0.80 * s, -0.12, 0), Vector3(0, 0, 13 * s), 0.04, Vector2(1, 0.75))
		_box(h, m_frame, Vector3(0.04, 0.30, 0.22), Vector3(0.875 * s, -0.14, 0), Vector3(0, 0, 13 * s), 0.015)
		_box(h, m_main, Vector3(0.30, 0.50, 0.12), Vector3(0.40 * s, -0.16, 0.36), Vector3(14, 6 * s, 6 * s), 0.035, Vector2(1.15, 1))
	var w := _part("waist")
	for i in 3:
		_box(w, m_frame, Vector3(0.66 - i * 0.03, 0.10, 0.46), Vector3(0, -0.08 + i * 0.13, 0), Vector3.ZERO, 0.03)
	for s in [1, -1]:
		_rod(w, m_steel, 0.045, 0.52, Vector3(0.36 * s, 0.08, 0.12), Vector3(0, 0, -10 * s))
		_rod(w, m_frame, 0.075, 0.26, Vector3(0.38 * s, -0.04, 0.12), Vector3(0, 0, -10 * s))

func _build_chest() -> void:
	var c := _part("chest")
	_box(c, m_frame, Vector3(1.10, 0.95, 0.72), Vector3(0, 0.58, 0), Vector3.ZERO, 0.08, Vector2(1.35, 1.1))
	# 복부 판
	_box(c, m_main, Vector3(0.44, 0.26, 0.14), Vector3(0, 0.16, 0.40), Vector3(-14, 0, 0), 0.03, Vector2(1.25, 1))
	_box(c, m_sub, Vector3(0.60, 0.18, 0.12), Vector3(0, 0.36, 0.46), Vector3(-14, 0, 0), 0.03, Vector2(1.15, 1))
	# 코어
	_rod(c, m_frame, 0.25, 0.22, Vector3(0, 0.74, 0.50), Vector3(82, 0, 0), -1, 6)
	_rod(c, m_steel, 0.20, 0.25, Vector3(0, 0.74, 0.51), Vector3(82, 0, 0), -1, 6)
	_rod(c, m_glow, 0.145, 0.28, Vector3(0, 0.74, 0.52), Vector3(82, 0, 0), -1, 6)
	_lights(c)
	for s in [1, -1]:
		# 가슴 장갑: 안쪽으로 깎여 V자로 모인다
		_box(c, m_main, Vector3(0.62, 0.56, 0.34), Vector3(0.54 * s, 0.80, 0.42), Vector3(-10, 20 * s, 7 * s), 0.07, Vector2(1.22, 0.72), Vector2(0.06 * s, -0.10))
		_box(c, m_sub, Vector3(0.50, 0.09, 0.10), Vector3(0.52 * s, 0.50, 0.55), Vector3(-10, 20 * s, 13 * s), 0.025)
		for i in 3: # 흡기구
			_box(c, m_frame, Vector3(0.26, 0.032, 0.05), Vector3((0.62 + i * 0.012) * s, 0.74 + i * 0.075, 0.600 - i * 0.030), Vector3(-10, 20 * s, 7 * s), 0.01)
		_box(c, m_frame, Vector3(0.30, 0.50, 0.50), Vector3(0.70 * s, 0.40, 0.0), Vector3(0, 0, -14 * s), 0.05)
		_box(c, m_main, Vector3(0.10, 0.42, 0.42), Vector3(0.80 * s, 0.42, 0.04), Vector3(0, 0, -14 * s), 0.03)
		# 승모 장갑
		_box(c, m_main, Vector3(0.52, 0.18, 0.60), Vector3(0.50 * s, 1.18, -0.02), Vector3(0, 0, -20 * s), 0.05, Vector2(0.85, 0.8))
		_box(c, m_sub, Vector3(0.12, 0.06, 0.46), Vector3(0.56 * s, 1.27, -0.02), Vector3(0, 0, -20 * s), 0.02)
		# 등 추진기와 배기통
		_box(c, m_main, Vector3(0.42, 0.72, 0.34), Vector3(0.34 * s, 0.80, -0.56), Vector3(10, 0, 0), 0.06, Vector2(0.85, 0.8))
		_rod(c, m_frame, 0.17, 0.26, Vector3(0.34 * s, 0.34, -0.66), Vector3(22, 0, 0), 0.12)
		_rod(c, m_glow, 0.10, 0.27, Vector3(0.34 * s, 0.335, -0.665), Vector3(22, 0, 0))
		_jet(c, 0.10, 0.7, Vector3(0.34 * s, -0.02, -0.84), Vector3(22, 0, 0))
		_rod(c, m_steel, 0.075, 0.62, Vector3(0.60 * s, 1.36, -0.50), Vector3(-16, 0, -10 * s))
		_rod(c, m_frame, 0.09, 0.14, Vector3(0.655 * s, 1.64, -0.58), Vector3(-16, 0, -10 * s))
		# 어깨 축
		_rod(c, m_frame, 0.24, 0.34, Vector3(0.90 * s, 0.98, 0), Vector3(0, 0, 90))
	_box(c, m_frame, Vector3(0.22, 0.80, 0.24), Vector3(0, 0.80, -0.50), Vector3.ZERO, 0.04)
	# 목깃
	_box(c, m_frame, Vector3(0.50, 0.20, 0.46), Vector3(0, 1.18, 0.06), Vector3.ZERO, 0.05, Vector2(0.8, 0.8))
	_box(c, m_sub, Vector3(0.54, 0.16, 0.12), Vector3(0, 1.10, 0.36), Vector3(-24, 0, 0), 0.03, Vector2(1.2, 1))

func _build_head() -> void:
	# 용접 마스크처럼 앞이 뾰족한 낮은 머리 + 한쪽으로 치우친 외눈 렌즈
	var h := _part("head")
	_rod(h, m_frame, 0.15, 0.22, Vector3(0, -0.06, -0.04))
	_box(h, m_frame, Vector3(0.42, 0.30, 0.46), Vector3(0, 0.12, -0.02), Vector3.ZERO, 0.06)
	_box(h, m_main, Vector3(0.50, 0.16, 0.62), Vector3(0, 0.30, 0.0), Vector3(9, 0, 0), 0.05, Vector2(0.62, 0.72), Vector2(0, -0.10))
	for s in [1, -1]: # 좌우 마스크 판이 가운데 능선에서 만난다
		_box(h, m_main, Vector3(0.28, 0.20, 0.08), Vector3(0.115 * s, 0.015, 0.215), Vector3(14, 34 * s, 0), 0.02, Vector2(1.12, 1))
		_box(h, m_frame, Vector3(0.27, 0.075, 0.06), Vector3(0.115 * s, 0.165, 0.225), Vector3(0, 34 * s, 0), 0.012)
		_box(h, m_main, Vector3(0.07, 0.30, 0.40), Vector3(0.245 * s, 0.11, -0.06), Vector3(0, 0, 5 * s), 0.025, Vector2(0.9, 0.8))
		_rod(h, m_steel, 0.075, 0.07, Vector3(0.275 * s, 0.10, -0.08), Vector3(0, 0, 90), -1.0, 6)
	_box(h, m_glow, Vector3(0.20, 0.022, 0.05), Vector3(-0.115, 0.165, 0.234), Vector3(0, -34, 0), 0.006)
	_rod(h, m_steel, 0.072, 0.07, Vector3(0.125, 0.170, 0.245), Vector3(90, 34, 0))
	_rod(h, m_glow, 0.050, 0.09, Vector3(0.128, 0.170, 0.248), Vector3(90, 34, 0))
	_box(h, m_sub, Vector3(0.10, 0.035, 0.46), Vector3(0.10, 0.395, -0.07), Vector3(5, 0, 0), 0.012, Vector2(0.8, 0.9))
	_rod(h, m_steel, 0.011, 0.46, Vector3(-0.20, 0.50, -0.20), Vector3(-14, 0, 5))

func _build_arm(s: int, n: String) -> void:
	var pa := _part("pauldron_" + n)
	_box(pa, m_main, Vector3(0.66, 0.50, 0.84), Vector3(0.20 * s, 0.18, 0), Vector3(0, 0, -10 * s), 0.10, Vector2(0.70, 0.72), Vector2(-0.06 * s, 0))
	_box(pa, m_sub, Vector3(0.16, 0.34, 0.62), Vector3(0.50 * s, 0.10, 0), Vector3(0, 0, 12 * s), 0.05, Vector2(0.8, 0.8))
	_box(pa, m_main, Vector3(0.12, 0.24, 0.74), Vector3(0.48 * s, -0.16, 0), Vector3(0, 0, 14 * s), 0.035)
	_box(pa, m_frame, Vector3(0.40, 0.05, 0.16), Vector3(0.14 * s, 0.440, 0), Vector3(0, 0, -10 * s), 0.02)
	for z in [-0.26, 0.26]:
		_rod(pa, m_steel, 0.035, 0.05, Vector3(0.590 * s, 0.10, z), Vector3(0, 0, 90 + 12 * s), -1, 6)
	var u := _part("upper_" + n)
	_joint(u, 0.22, 0.36, Vector3.ZERO)
	_rod(u, m_frame, 0.15, 0.70, Vector3(0, -0.45, 0))
	_box(u, m_main, Vector3(0.30, 0.42, 0.36), Vector3(0.05 * s, -0.46, 0), Vector3.ZERO, 0.05, Vector2(1.15, 1.1))
	_rod(u, m_steel, 0.04, 0.5, Vector3(-0.13 * s, -0.55, 0.16))
	var f := _part("fore_" + n)
	_joint(f, 0.19, 0.40, Vector3.ZERO)
	_rod(f, m_frame, 0.16, 0.80, Vector3(0, -0.45, 0))
	# 큰 전완 장갑: 손목 쪽이 더 두껍다
	_box(f, m_main, Vector3(0.56, 0.66, 0.58), Vector3(0.03 * s, -0.46, 0), Vector3.ZERO, 0.09, Vector2(0.72, 0.72))
	_box(f, m_sub, Vector3(0.12, 0.60, 0.36), Vector3(0.29 * s, -0.47, 0), Vector3(0, 0, -6 * s), 0.04, Vector2(1, 0.6))
	_box(f, m_main, Vector3(0.36, 0.36, 0.10), Vector3(0.03 * s, 0.04, -0.22), Vector3(12, 0, 0), 0.03, Vector2(0.6, 1))
	_box(f, m_glow, Vector3(0.02, 0.34, 0.045), Vector3(0.352 * s, -0.50, 0), Vector3(0, 0, -6 * s), 0.006)
	for z in [-0.20, 0.20]: # 펀치 피스톤
		_rod(f, m_frame, 0.075, 0.46, Vector3(-0.22 * s, -0.38, z))
		_rod(f, m_steel, 0.045, 0.56, Vector3(-0.22 * s, -0.62, z))
	_box(f, m_frame, Vector3(0.46, 0.08, 0.48), Vector3(0.03 * s, -0.82, 0), Vector3.ZERO, 0.03)
	var h := _part("fist_" + n)
	_box(h, m_frame, Vector3(0.36, 0.34, 0.44), Vector3(0, -0.05, 0), Vector3.ZERO, 0.06)
	_box(h, m_main, Vector3(0.14, 0.34, 0.46), Vector3(0.19 * s, -0.07, 0), Vector3.ZERO, 0.04)
	for i in 4:
		var z := -0.172 + i * 0.115
		_box(h, m_steel, Vector3(0.22, 0.13, 0.100), Vector3(0.06 * s, -0.27, z), Vector3.ZERO, 0.03)
		_box(h, m_frame, Vector3(0.13, 0.20, 0.095), Vector3(-0.10 * s, -0.20, z), Vector3.ZERO, 0.03)
		_box(h, m_frame, Vector3(0.10, 0.15, 0.090), Vector3(-0.20 * s, -0.08, z), Vector3.ZERO, 0.03)
	_box(h, m_frame, Vector3(0.16, 0.22, 0.12), Vector3(-0.14 * s, -0.10, 0.25), Vector3(30, 0, 0), 0.035)
	_box(h, m_sub, Vector3(0.12, 0.12, 0.50), Vector3(0.23 * s, -0.26, 0), Vector3.ZERO, 0.04)

func _build_leg(s: int, n: String) -> void:
	var t := _part("thigh_" + n)
	_joint(t, 0.23, 0.36, Vector3.ZERO)
	_rod(t, m_frame, 0.17, 0.90, Vector3(0, -0.55, 0))
	_box(t, m_main, Vector3(0.46, 0.74, 0.50), Vector3(0.03 * s, -0.50, 0.03), Vector3.ZERO, 0.08, Vector2(1.18, 1.12))
	_box(t, m_sub, Vector3(0.20, 0.44, 0.06), Vector3(0.03 * s, -0.46, 0.30), Vector3(-3, 0, 0), 0.02, Vector2(1.3, 1))
	_box(t, m_frame, Vector3(0.05, 0.40, 0.22), Vector3(0.275 * s, -0.48, 0.0), Vector3(0, 0, 4 * s), 0.02)
	for x in [-0.12, 0.12]:
		_rod(t, m_steel, 0.04, 0.52, Vector3(x, -0.86, -0.17), Vector3(6, 0, 0))
	var k := _part("shin_" + n)
	_joint(k, 0.21, 0.44, Vector3.ZERO)
	_box(k, m_main, Vector3(0.34, 0.34, 0.18), Vector3(0, 0.02, 0.25), Vector3(-6, 0, 0), 0.06, Vector2(0.72, 0.7))     # 무릎
	_box(k, m_sub, Vector3(0.16, 0.16, 0.06), Vector3(0, 0.02, 0.345), Vector3(-6, 0, 0), 0.025, Vector2(0.7, 1))
	_rod(k, m_frame, 0.16, 1.0, Vector3(0, -0.58, 0))
	_box(k, m_main, Vector3(0.50, 0.82, 0.52), Vector3(0, -0.66, 0.05), Vector3.ZERO, 0.09, Vector2(0.78, 0.82))
	_box(k, m_main, Vector3(0.22, 0.74, 0.12), Vector3(0, -0.62, 0.32), Vector3(-3, 0, 0), 0.04, Vector2(1.2, 1))
	_box(k, m_glow, Vector3(0.05, 0.26, 0.02), Vector3(0, -0.62, 0.385), Vector3(-3, 0, 0), 0.006)
	_box(k, m_frame, Vector3(0.30, 0.50, 0.20), Vector3(0, -0.50, -0.24), Vector3.ZERO, 0.05, Vector2(0.9, 1.2))
	_box(k, m_sub, Vector3(0.07, 0.54, 0.30), Vector3(0.255 * s, -0.66, 0.04), Vector3(0, 0, 3 * s), 0.025, Vector2(1, 0.6))
	for x in [-0.15, 0.15]:
		_rod(k, m_steel, 0.035, 0.5, Vector3(x, -0.96, -0.20))
	var f := _part("foot_" + n)
	_joint(f, 0.15, 0.40, Vector3.ZERO)
	_box(f, m_frame, Vector3(0.50, 0.12, 0.98), Vector3(0, -0.28, 0.14), Vector3.ZERO, 0.03)
	_box(f, m_main, Vector3(0.46, 0.24, 0.52), Vector3(0, -0.12, 0.30), Vector3(0, 0, 0), 0.06, Vector2(0.75, 0.55), Vector2(0, -0.14))
	for x in [-0.13, 0.13]:
		_box(f, m_main, Vector3(0.22, 0.15, 0.28), Vector3(x, -0.21, 0.66), Vector3.ZERO, 0.05, Vector2(0.9, 0.6), Vector2(0, -0.05))
	_box(f, m_main, Vector3(0.38, 0.28, 0.26), Vector3(0, -0.14, -0.28), Vector3.ZERO, 0.06, Vector2(0.8, 0.7))
	for q in [1, -1]:
		_box(f, m_sub, Vector3(0.06, 0.28, 0.32), Vector3(0.24 * q, -0.06, 0), Vector3.ZERO, 0.025, Vector2(1, 0.6))

# ---- 속도형: 말벌 허리, 드러난 관절, 바깥으로 뻗은 뾰족한 어깨, 등 뒤로 길게 나온 추진기
func _swift_hips() -> void:
	var h := _part("hips")
	_box(h, m_frame, Vector3(0.56, 0.24, 0.36), Vector3(0, 0.0, 0), Vector3.ZERO, 0.05)
	_box(h, m_main, Vector3(0.10, 0.58, 0.16), Vector3(0, -0.12, 0.26), Vector3(10, 0, 0), 0.03, Vector2(3.2, 1.3))
	_box(h, m_sub, Vector3(0.05, 0.34, 0.05), Vector3(0, -0.06, 0.37), Vector3(10, 0, 0), 0.015, Vector2(2.4, 1))
	for s in [1, -1]:
		# 뒤로 젖혀진 얇은 허리 날개
		_box(h, m_main, Vector3(0.07, 0.74, 0.16), Vector3(0.70 * s, -0.16, -0.20), Vector3(26, 0, 10 * s), 0.025, Vector2(1, 2.6))
		_rod(h, m_frame, 0.11, 0.22, Vector3(0.36 * s, -0.10, 0), Vector3(0, 0, 90))
	var w := _part("waist")
	_rod(w, m_frame, 0.13, 0.56, Vector3(0, 0.06, -0.02), Vector3.ZERO, -1.0, 12)
	for i in 4:
		_rod(w, m_steel if i % 2 else m_frame, 0.20 - i * 0.008, 0.055, Vector3(0, -0.12 + i * 0.11, -0.02), Vector3.ZERO, -1.0, 12)
	for s in [1, -1]: _rod(w, m_steel, 0.03, 0.50, Vector3(0.22 * s, 0.07, 0.04), Vector3(0, 0, -14 * s), -1.0, 10)

func _swift_chest() -> void:
	var c := _part("chest")
	_lights(c)
	_box(c, m_frame, Vector3(0.52, 0.84, 0.46), Vector3(0, 0.64, 0), Vector3.ZERO, 0.07, Vector2(1.7, 1.15))
	_box(c, m_main, Vector3(0.20, 0.40, 0.12), Vector3(0, 0.26, 0.30), Vector3(-18, 0, 0), 0.03, Vector2(1.9, 1.2))
	# 코어: 세로로 긴 마름모
	_rod(c, m_frame, 0.20, 0.20, Vector3(0, 0.78, 0.50), Vector3(82, 0, 0), -1.0, 4)
	_rod(c, m_glow, 0.12, 0.26, Vector3(0, 0.78, 0.51), Vector3(82, 0, 0), -1.0, 4)
	_box(c, m_sub, Vector3(0.08, 0.24, 0.12), Vector3(0, 1.06, 0.46), Vector3(-30, 0, 0), 0.025, Vector2(2.4, 1))
	for s in [1, -1]:
		# 뱃머리처럼 앞으로 모이는 가슴판
		_box(c, m_main, Vector3(0.50, 0.46, 0.14), Vector3(0.34 * s, 0.88, 0.36), Vector3(-8, 40 * s, 16 * s), 0.04, Vector2(1.25, 0.7), Vector2(0.08 * s, -0.05))
		_box(c, m_main, Vector3(0.34, 0.30, 0.08), Vector3(0.29 * s, 0.53, 0.32), Vector3(-16, 38 * s, 26 * s), 0.025, Vector2(1.4, 1))
		_box(c, m_sub, Vector3(0.42, 0.05, 0.06), Vector3(0.36 * s, 0.655, 0.42), Vector3(-8, 40 * s, 20 * s), 0.015)
		# 어깨까지는 살을 덜어낸 버팀대만 있다
		_rod(c, m_frame, 0.10, 0.66, Vector3(0.74 * s, 0.98, 0), Vector3(0, 0, 90))
		_rod(c, m_steel, 0.045, 0.62, Vector3(0.66 * s, 0.76, 0.02), Vector3(0, 0, -52 * s), -1.0, 10)
		_rod(c, m_frame, 0.16, 0.12, Vector3(0.94 * s, 0.98, 0), Vector3(0, 0, 90))
		_box(c, m_main, Vector3(0.40, 0.08, 0.34), Vector3(0.38 * s, 1.16, -0.06), Vector3(0, 0, -16 * s), 0.025, Vector2(0.8, 0.7))
		# 길게 뒤로 빠진 추진기
		_box(c, m_main, Vector3(0.26, 1.02, 0.34), Vector3(0.28 * s, 0.70, -0.62), Vector3(34, 0, 6 * s), 0.06, Vector2(0.55, 0.45))
		_box(c, m_sub, Vector3(0.05, 0.70, 0.10), Vector3(0.28 * s, 0.80, -0.78), Vector3(34, 0, 6 * s), 0.02, Vector2(0.8, 0.6))
		_rod(c, m_frame, 0.20, 0.30, Vector3(0.335 * s, 0.22, -0.94), Vector3(34, 0, 6 * s), 0.13, 16)
		_rod(c, m_steel, 0.165, 0.31, Vector3(0.335 * s, 0.215, -0.945), Vector3(34, 0, 6 * s), 0.10, 16)
		_rod(c, m_glow, 0.14, 0.32, Vector3(0.335 * s, 0.21, -0.95), Vector3(34, 0, 6 * s), 0.10, 16)
		_jet(c, 0.15, 1.05, Vector3(0.39 * s, -0.36, -1.33), Vector3(34, 0, 6 * s))
		# 방열 날: 위로 벌어진 두 줄
		_box(c, m_frame, Vector3(0.035, 0.66, 0.24), Vector3(0.50 * s, 1.24, -0.56), Vector3(-34, 0, -30 * s), 0.012, Vector2(1, 0.3), Vector2(0, -0.08))

func _swift_head() -> void:
	# 앞으로 뾰족한 쐐기 머리. 가운데 능선을 따라 세로 틈 하나만 빛난다
	var h := _part("head")
	_rod(h, m_frame, 0.085, 0.26, Vector3(0, -0.06, -0.06), Vector3.ZERO, -1.0, 12)
	_box(h, m_frame, Vector3(0.24, 0.26, 0.40), Vector3(0, 0.14, -0.02), Vector3.ZERO, 0.05, Vector2(0.9, 0.9))
	for s in [1, -1]:
		_box(h, m_main, Vector3(0.10, 0.30, 0.46), Vector3(0.115 * s, 0.15, 0.06), Vector3(6, -20 * s, 4 * s), 0.03, Vector2(0.7, 0.75), Vector2(-0.02 * s, -0.10))
		_box(h, m_sub, Vector3(0.025, 0.07, 0.62), Vector3(0.155 * s, 0.30, -0.28), Vector3(16, 8 * s, 0), 0.01, Vector2(0.8, 0.7))
	_box(h, m_main, Vector3(0.10, 0.10, 0.62), Vector3(0, 0.315, -0.08), Vector3(12, 0, 0), 0.03, Vector2(0.4, 0.8), Vector2(0, -0.06))
	_box(h, m_glow, Vector3(0.036, 0.22, 0.05), Vector3(0, 0.16, 0.262), Vector3(-14, 0, 0), 0.01)

func _swift_arm(s: int, n: String) -> void:
	var pa := _part("pauldron_" + n)
	# 바깥 위로 뻗은 가시 어깨
	_box(pa, m_main, Vector3(0.26, 0.98, 0.52), Vector3(0.30 * s, 0.22, -0.04), Vector3(0, 0, -56 * s), 0.05, Vector2(0.16, 0.12), Vector2(0, -0.16))
	_box(pa, m_sub, Vector3(0.05, 0.62, 0.16), Vector3(0.24 * s, 0.34, 0.0), Vector3(0, 0, -56 * s), 0.02, Vector2(0.5, 0.3), Vector2(0, -0.10))
	_box(pa, m_main, Vector3(0.08, 0.34, 0.34), Vector3(0.23 * s, -0.10, 0), Vector3(0, 0, 10 * s), 0.025, Vector2(1, 1.3))
	var u := _part("upper_" + n)
	_joint(u, 0.17, 0.26, Vector3.ZERO)
	_rod(u, m_frame, 0.085, 0.80, Vector3(0, -0.45, 0), Vector3.ZERO, -1.0, 12)
	_rod(u, m_steel, 0.035, 0.62, Vector3(-0.10 * s, -0.48, 0.09), Vector3.ZERO, -1.0, 10)
	_box(u, m_main, Vector3(0.09, 0.44, 0.22), Vector3(0.12 * s, -0.44, 0), Vector3.ZERO, 0.03, Vector2(1, 1.25))
	var f := _part("fore_" + n)
	_joint(f, 0.16, 0.28, Vector3.ZERO)
	_rod(f, m_frame, 0.095, 0.88, Vector3(0, -0.46, 0), Vector3.ZERO, -1.0, 12)
	_box(f, m_main, Vector3(0.26, 0.66, 0.28), Vector3(0.05 * s, -0.50, 0.02), Vector3.ZERO, 0.05, Vector2(1.35, 1.3))
	# 팔꿈치 뒤로 길게 빠지는 날
	_box(f, m_sub, Vector3(0.05, 0.92, 0.20), Vector3(0.12 * s, -0.10, -0.24), Vector3(-12, 0, 0), 0.02, Vector2(0.8, 0.2), Vector2(0, -0.10))
	_box(f, m_glow, Vector3(0.02, 0.40, 0.03), Vector3(0.205 * s, -0.48, 0.03), Vector3(0, 0, 4 * s), 0.006)
	_rod(f, m_steel, 0.03, 0.52, Vector3(-0.12 * s, -0.62, 0.06), Vector3.ZERO, -1.0, 10)
	_hand(_part("fist_" + n), s, 0.84)

func _swift_leg(s: int, n: String) -> void:
	var t := _part("thigh_" + n)
	_joint(t, 0.18, 0.28, Vector3.ZERO)
	_rod(t, m_frame, 0.10, 1.0, Vector3(0, -0.56, 0), Vector3.ZERO, -1.0, 12)
	_box(t, m_main, Vector3(0.22, 0.68, 0.28), Vector3(0.05 * s, -0.46, 0.06), Vector3(-3, 0, 0), 0.05, Vector2(1.55, 1.45))
	_box(t, m_sub, Vector3(0.11, 0.46, 0.04), Vector3(0.05 * s, -0.44, 0.255), Vector3(-9, 0, 0), 0.015, Vector2(1.8, 1))
	_rod(t, m_steel, 0.035, 0.66, Vector3(0, -0.74, -0.15), Vector3(8, 0, 0), -1.0, 10)
	var k := _part("shin_" + n)
	_joint(k, 0.17, 0.32, Vector3.ZERO)
	# 무릎에서 위로 솟는 창날
	_box(k, m_main, Vector3(0.22, 0.56, 0.13), Vector3(0, 0.10, 0.23), Vector3(6, 0, 0), 0.04, Vector2(0.18, 0.4))
	_rod(k, m_frame, 0.10, 1.06, Vector3(0, -0.58, 0), Vector3.ZERO, -1.0, 12)
	_box(k, m_main, Vector3(0.20, 0.88, 0.22), Vector3(0, -0.60, 0.10), Vector3(-2, 0, 0), 0.05, Vector2(1.6, 1.4))
	_box(k, m_glow, Vector3(0.03, 0.36, 0.02), Vector3(0, -0.52, 0.243), Vector3(-5, 0, 0), 0.006)
	# 종아리 보조 추진기
	_box(k, m_main, Vector3(0.18, 0.54, 0.22), Vector3(0, -0.36, -0.24), Vector3(16, 0, 0), 0.05, Vector2(0.8, 0.5))
	_rod(k, m_frame, 0.10, 0.14, Vector3(0, -0.66, -0.34), Vector3(16, 0, 0), 0.07, 12)
	_rod(k, m_glow, 0.065, 0.15, Vector3(0, -0.665, -0.342), Vector3(16, 0, 0), 0.05, 12)
	_box(k, m_sub, Vector3(0.035, 0.66, 0.24), Vector3(0.15 * s, -0.46, -0.08), Vector3(14, 0, 0), 0.012, Vector2(1, 0.4))
	var f := _part("foot_" + n)
	_joint(f, 0.12, 0.26, Vector3.ZERO)
	# 앞코가 길고 뒤꿈치가 들린 발
	_box(f, m_frame, Vector3(0.24, 0.10, 0.66), Vector3(0, -0.29, 0.30), Vector3.ZERO, 0.03, Vector2(0.9, 0.9))
	_box(f, m_main, Vector3(0.28, 0.26, 0.74), Vector3(0, -0.14, 0.26), Vector3(10, 0, 0), 0.05, Vector2(0.5, 0.35), Vector2(0, -0.20))
	_box(f, m_sub, Vector3(0.10, 0.08, 0.34), Vector3(0, -0.27, 0.70), Vector3.ZERO, 0.025, Vector2(0.5, 0.5), Vector2(0, -0.06))
	_box(f, m_main, Vector3(0.05, 0.40, 0.10), Vector3(0, -0.14, -0.22), Vector3(-18, 0, 0), 0.02, Vector2(2.4, 1.5))

# ---- 중장형: 어깨가 머리보다 높은 떡 벌어진 몸통, 통나무 같은 팔다리, 등에는 가로 보일러
func _heavy_hips() -> void:
	var h := _part("hips")
	_box(h, m_frame, Vector3(1.00, 0.44, 0.70), Vector3(0, 0.02, 0), Vector3.ZERO, 0.08)
	_box(h, m_main, Vector3(0.46, 0.60, 0.22), Vector3(0, -0.12, 0.44), Vector3(6, 0, 0), 0.06, Vector2(1.5, 1.1))
	_box(h, m_sub, Vector3(0.40, 0.12, 0.08), Vector3(0, 0.06, 0.565), Vector3(6, 0, 0), 0.025)
	_box(h, m_main, Vector3(0.90, 0.48, 0.20), Vector3(0, -0.08, -0.42), Vector3(-8, 0, 0), 0.06, Vector2(1.15, 1))
	for s in [1, -1]:
		_box(h, m_main, Vector3(0.20, 0.60, 0.74), Vector3(0.92 * s, -0.10, 0), Vector3(0, 0, 14 * s), 0.06, Vector2(1, 0.85))
		for z in [-0.22, 0.22]: _rod(h, m_steel, 0.05, 0.05, Vector3(1.03 * s, -0.02, z), Vector3(0, 0, 90 + 14 * s), -1.0, 6)
	var w := _part("waist")
	for i in 3: _box(w, m_frame, Vector3(1.02 + i * 0.05, 0.13, 0.74), Vector3(0, -0.08 + i * 0.15, 0), Vector3.ZERO, 0.045)
	for s in [1, -1]: _rod(w, m_steel, 0.075, 0.50, Vector3(0.40 * s, 0.08, 0.36), Vector3(0, 0, -6 * s))

func _heavy_chest() -> void:
	var c := _part("chest")
	_lights(c)
	_box(c, m_frame, Vector3(1.34, 1.04, 1.00), Vector3(0, 0.60, -0.02), Vector3.ZERO, 0.12, Vector2(1.2, 1.0))
	# 전차 앞면 같은 한 장짜리 경사 장갑. 코어는 그 안쪽 깊이 박혀 있다
	_box(c, m_main, Vector3(1.30, 0.40, 0.30), Vector3(0, 0.30, 0.48), Vector3(16, 0, 0), 0.07, Vector2(1.12, 1))
	_box(c, m_sub, Vector3(0.90, 0.10, 0.10), Vector3(0, 0.30, 0.645), Vector3(16, 0, 0), 0.03)
	_rod(c, m_frame, 0.33, 0.26, Vector3(0, 0.80, 0.54), Vector3(86, 0, 0), -1.0, 8)
	_rod(c, m_steel, 0.27, 0.28, Vector3(0, 0.80, 0.55), Vector3(86, 0, 0), -1.0, 8)
	_rod(c, m_glow, 0.17, 0.30, Vector3(0, 0.80, 0.55), Vector3(86, 0, 0), -1.0, 8)
	for x in [-0.10, 0.10]: _box(c, m_frame, Vector3(0.05, 0.52, 0.05), Vector3(x, 0.80, 0.72), Vector3(-4, 0, 0), 0.015)
	_box(c, m_main, Vector3(1.10, 0.20, 0.42), Vector3(0, 1.16, 0.40), Vector3(22, 0, 0), 0.06, Vector2(0.9, 0.8))
	for s in [1, -1]:
		_box(c, m_main, Vector3(0.50, 0.62, 0.36), Vector3(0.60 * s, 0.80, 0.48), Vector3(-5, 12 * s, 0), 0.09, Vector2(1.05, 0.8))
		for y in [0.62, 0.98]: _rod(c, m_steel, 0.045, 0.05, Vector3(0.66 * s, y, 0.665 - (y - 0.62) * 0.12), Vector3(85, 12 * s, 0), -1.0, 6)
		_box(c, m_main, Vector3(0.16, 0.56, 0.66), Vector3(0.80 * s, 0.36, 0.0), Vector3(0, 0, -8 * s), 0.05)
		_rod(c, m_frame, 0.32, 0.30, Vector3(0.88 * s, 0.98, 0), Vector3(0, 0, 90))
		# 굵고 짧은 배기통
		_rod(c, m_frame, 0.15, 0.44, Vector3(0.34 * s, 1.30, -0.66), Vector3(-12, 0, 0), 0.17, 14)
		_rod(c, m_steel, 0.12, 0.46, Vector3(0.34 * s, 1.31, -0.66), Vector3(-12, 0, 0), -1.0, 14)
		# 작은 추진기
		_rod(c, m_frame, 0.17, 0.24, Vector3(0.40 * s, 0.22, -0.70), Vector3(20, 0, 0), 0.13, 14)
		_rod(c, m_glow, 0.11, 0.25, Vector3(0.40 * s, 0.215, -0.705), Vector3(20, 0, 0), -1.0, 14)
		_jet(c, 0.11, 0.55, Vector3(0.40 * s, -0.10, -0.83), Vector3(20, 0, 0))
	# 가로로 얹힌 보일러
	_rod(c, m_main, 0.34, 1.10, Vector3(0, 0.82, -0.66), Vector3(0, 0, 90), -1.0, 16)
	for x in [-0.58, 0.58]: _rod(c, m_frame, 0.28, 0.14, Vector3(x, 0.82, -0.66), Vector3(0, 0, 90), -1.0, 16)
	for x in [-0.30, 0.30]: _rod(c, m_sub, 0.355, 0.09, Vector3(x, 0.82, -0.66), Vector3(0, 0, 90), -1.0, 16)

func _heavy_head() -> void:
	# 목 없이 어깨 사이에 파묻힌 납작한 머리. 두꺼운 챙 밑에 작은 등이 세 개
	var h := _part("head")
	_box(h, m_frame, Vector3(0.62, 0.26, 0.56), Vector3(0, -0.06, -0.02), Vector3.ZERO, 0.07)
	_box(h, m_main, Vector3(0.78, 0.18, 0.74), Vector3(0, 0.13, 0.0), Vector3(5, 0, 0), 0.06, Vector2(0.66, 0.62), Vector2(0, -0.08))
	_box(h, m_main, Vector3(0.64, 0.13, 0.12), Vector3(0, -0.155, 0.26), Vector3(-8, 0, 0), 0.04, Vector2(1.05, 1))
	for x in [-0.17, 0.0, 0.17]:
		_rod(h, m_steel, 0.062, 0.06, Vector3(x, -0.02, 0.26), Vector3(90, 0, 0), -1.0, 12)
		_rod(h, m_glow, 0.043, 0.08, Vector3(x, -0.02, 0.265), Vector3(90, 0, 0), -1.0, 12)
	_box(h, m_sub, Vector3(0.16, 0.05, 0.48), Vector3(0, 0.235, -0.04), Vector3(5, 0, 0), 0.02, Vector2(0.8, 0.8))

func _heavy_arm(s: int, n: String) -> void:
	var pa := _part("pauldron_" + n)
	# 귀까지 올라오는 벽돌 어깨
	_box(pa, m_main, Vector3(0.88, 0.74, 1.00), Vector3(0.28 * s, 0.20, -0.14), Vector3(0, 0, -6 * s), 0.14, Vector2(0.74, 0.76), Vector2(-0.04 * s, 0))
	_box(pa, m_main, Vector3(0.20, 0.40, 0.84), Vector3(0.70 * s, -0.14, -0.14), Vector3(0, 0, 10 * s), 0.06)
	_box(pa, m_sub, Vector3(0.10, 0.24, 0.58), Vector3(0.80 * s, -0.12, -0.14), Vector3(0, 0, 10 * s), 0.035)
	_box(pa, m_frame, Vector3(0.46, 0.07, 0.54), Vector3(0.20 * s, 0.565, -0.14), Vector3(0, 0, -6 * s), 0.025)
	for z in [-0.44, 0.16]: _rod(pa, m_steel, 0.055, 0.06, Vector3(0.655 * s, 0.17, z), Vector3(0, 0, 90 + 10 * s), -1.0, 6)
	var u := _part("upper_" + n)
	_joint(u, 0.28, 0.46, Vector3.ZERO)
	_rod(u, m_frame, 0.23, 0.74, Vector3(0, -0.46, 0))
	_box(u, m_main, Vector3(0.50, 0.42, 0.54), Vector3(0.05 * s, -0.50, 0), Vector3.ZERO, 0.08, Vector2(1.08, 1.08))
	var f := _part("fore_" + n)
	_joint(f, 0.26, 0.56, Vector3.ZERO)
	_rod(f, m_frame, 0.24, 0.84, Vector3(0, -0.46, 0))
	# 손목으로 갈수록 굵어지는 말뚝박기 팔
	_box(f, m_main, Vector3(0.84, 0.62, 0.84), Vector3(0.04 * s, -0.50, 0), Vector3.ZERO, 0.13, Vector2(0.72, 0.72))
	_box(f, m_sub, Vector3(0.14, 0.40, 0.52), Vector3(0.42 * s, -0.50, 0), Vector3(0, 0, -11 * s), 0.045, Vector2(1, 0.75))
	_box(f, m_glow, Vector3(0.03, 0.05, 0.36), Vector3(0.495 * s, -0.56, 0), Vector3(0, 0, -11 * s), 0.008)
	for z in [-0.28, 0.28]:
		_rod(f, m_frame, 0.11, 0.44, Vector3(-0.32 * s, -0.32, z), Vector3.ZERO, -1.0, 14)
		_rod(f, m_steel, 0.07, 0.60, Vector3(-0.32 * s, -0.56, z), Vector3.ZERO, -1.0, 12)
	_box(f, m_frame, Vector3(0.66, 0.10, 0.68), Vector3(0.03 * s, -0.84, 0), Vector3.ZERO, 0.035)
	_hand(_part("fist_" + n), s, 1.42)

func _heavy_leg(s: int, n: String) -> void:
	var t := _part("thigh_" + n)
	_joint(t, 0.30, 0.50, Vector3.ZERO)
	_rod(t, m_frame, 0.24, 0.94, Vector3(0, -0.56, 0))
	_box(t, m_main, Vector3(0.66, 0.72, 0.70), Vector3(0.06 * s, -0.50, 0.03), Vector3.ZERO, 0.11, Vector2(1.06, 1.04))
	_box(t, m_sub, Vector3(0.34, 0.30, 0.07), Vector3(0.06 * s, -0.50, 0.395), Vector3.ZERO, 0.025)
	var k := _part("shin_" + n)
	_joint(k, 0.28, 0.60, Vector3.ZERO)
	_box(k, m_main, Vector3(0.52, 0.44, 0.24), Vector3(0, 0.02, 0.35), Vector3(-4, 0, 0), 0.08, Vector2(0.82, 0.8))
	_box(k, m_sub, Vector3(0.26, 0.14, 0.06), Vector3(0, 0.03, 0.475), Vector3(-4, 0, 0), 0.025)
	_rod(k, m_frame, 0.24, 1.0, Vector3(0, -0.58, 0))
	_box(k, m_main, Vector3(0.82, 0.80, 0.84), Vector3(0.02 * s, -0.70, 0.02), Vector3.ZERO, 0.13, Vector2(0.76, 0.78))
	_box(k, m_main, Vector3(0.40, 0.66, 0.16), Vector3(0.02 * s, -0.68, 0.42), Vector3(-7, 0, 0), 0.05, Vector2(0.9, 1))
	_box(k, m_glow, Vector3(0.22, 0.05, 0.02), Vector3(0.02 * s, -0.56, 0.492), Vector3(-7, 0, 0), 0.006)
	for x in [-0.26, 0.26]: _rod(k, m_steel, 0.065, 0.50, Vector3(x, -0.40, -0.34), Vector3(-6, 0, 0), -1.0, 12)
	var f := _part("foot_" + n)
	_joint(f, 0.20, 0.56, Vector3.ZERO)
	_box(f, m_frame, Vector3(0.84, 0.14, 1.20), Vector3(0, -0.27, 0.10), Vector3.ZERO, 0.035)
	_box(f, m_main, Vector3(0.80, 0.28, 0.56), Vector3(0, -0.10, 0.28), Vector3.ZERO, 0.08, Vector2(0.8, 0.6), Vector2(0, -0.12))
	for x in [-0.27, 0.0, 0.27]: _box(f, m_main, Vector3(0.25, 0.20, 0.30), Vector3(x, -0.20, 0.66), Vector3.ZERO, 0.06, Vector2(0.9, 0.6), Vector2(0, -0.05))
	_box(f, m_main, Vector3(0.66, 0.30, 0.30), Vector3(0, -0.14, -0.36), Vector3.ZERO, 0.08, Vector2(0.85, 0.75))
	_box(f, m_sub, Vector3(0.09, 0.20, 0.50), Vector3(0.42 * s, -0.12, 0.02), Vector3.ZERO, 0.03, Vector2(1, 0.7))

## 크기만 다른 주먹. 손 관절이 원점이고 k는 표준형 주먹에 대한 배율이다
func _hand(h: Node3D, s: int, k: float) -> void:
	_box(h, m_frame, Vector3(0.36, 0.34, 0.44) * k, Vector3(0, -0.05, 0) * k, Vector3.ZERO, 0.06 * k)
	_box(h, m_main, Vector3(0.14, 0.34, 0.46) * k, Vector3(0.19 * s, -0.07, 0) * k, Vector3.ZERO, 0.04 * k)
	for i in 4:
		var z := -0.172 + i * 0.115
		_box(h, m_steel, Vector3(0.22, 0.13, 0.100) * k, Vector3(0.06 * s, -0.27, z) * k, Vector3.ZERO, 0.03 * k)
		_box(h, m_frame, Vector3(0.13, 0.20, 0.095) * k, Vector3(-0.10 * s, -0.20, z) * k, Vector3.ZERO, 0.03 * k)
		_box(h, m_frame, Vector3(0.10, 0.15, 0.090) * k, Vector3(-0.20 * s, -0.08, z) * k, Vector3.ZERO, 0.03 * k)
	_box(h, m_frame, Vector3(0.16, 0.22, 0.12) * k, Vector3(-0.14 * s, -0.10, 0.25) * k, Vector3(30, 0, 0), 0.035 * k)
	_box(h, m_sub, Vector3(0.12, 0.12, 0.50) * k, Vector3(0.23 * s, -0.26, 0) * k, Vector3.ZERO, 0.04 * k)
