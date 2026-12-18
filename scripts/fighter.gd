class_name Fighter
extends Mech
## 실시간으로 싸우는 로봇. 사람이든 AI든 같은 함수(attack, grab, dash, use)를 부른다.
##
## aim: 내가 본 화면 기준 각도. 오른쪽 0, 위 90도, 왼쪽 180도. 막는 방향이자 때리는 방향이다.
## 마주 보고 있으므로 내가 각도 A로 때리면 상대에게는 (180도 - A)에서 날아온다.

signal struck(who: Fighter)          # 주먹이 닿을 타이밍
signal grabbed(who: Fighter)
signal stepped(who: Fighter, at: Vector3)

# ---- 밸런스 값은 전부 여기 ----
const PART_HP := {head = 85.0, arm_l = 80.0, arm_r = 80.0, leg_l = 110.0, leg_r = 110.0}
const ZONES := {head = 90.0, arm_r = 18.0, leg_r = -54.0, leg_l = -126.0, arm_l = 162.0}
const TEAR_AT := 0.55                # 남은 내구도가 이 비율 이하면 뜯을 수 있다
const GUARD_WIDTH := 43.0            # 이 각도 안이면 막는다
const COST := {light = 13.0, heavy = 24.0, grab = 16.0, dash = 20.0}
const SPEED := 3.6
const REACH := 4.1
const CLUB_REACH := 5.2

var foe: Fighter
var core := 100.0
var hp := PART_HP.duplicate()
var gone := {}
var stamina := 100.0
var aim := 90.0
var state := "free"                  # free attack grab wrench held stun dash ko
var heavy := false
var swing_aim := 0.0
var swing_side := "r"
var move := Vector2.ZERO             # x 오른쪽, y 앞
var vel := Vector3.ZERO
var knock := Vector3.ZERO
var stun := 0.0
var dash_t := 0.0
var dash_dir := Vector3.ZERO
var lunge := 0.0
var club: TornPart = null
var club_hand := "r"
var club_tilt := 0.0
var wrench_part := ""
var wrench := 0.0
var wrench_t := 0.0
var trail: Trail
var charge := 0.0

var _foot := {l = Vector3.ZERO, r = Vector3.ZERO}
var _step := {l = 1.0, r = 1.0}
var _from_f := {l = Vector3.ZERO, r = Vector3.ZERO}
var _to_f := {l = Vector3.ZERO, r = Vector3.ZERO}
var _kick := ""
var _drip := 0.0

func _ready() -> void:
	free_move = true
	super()
	part.shield.queue_free()
	part.shield = Node3D.new()
	add_child(part.shield)
	trail = Trail.new()
	add_child(trail)
	for n in ["l", "r"]:
		_foot[n] = global_transform * Vector3(IDLE["f" + n])
		_to_f[n] = _foot[n]
	impact.connect(_on_event)

# ---------------------------------------------------------------- 상태 확인
static func diff(a: float, b: float) -> float: return absf(wrapf(a - b, -180.0, 180.0))
static func mirror(a: float) -> float: return wrapf(180.0 - a, -180.0, 180.0)

static func zone(a: float) -> String:
	var best := "head"
	for z in ZONES:
		if diff(a, ZONES[z]) < diff(a, ZONES[best]): best = z
	return best

func has_arm(n: String) -> bool: return not gone.has("arm_" + n)
func arms() -> int: return int(has_arm("l")) + int(has_arm("r"))
func ratio(p: String) -> float: return 0.0 if gone.has(p) else hp[p] / PART_HP[p]
func limping() -> bool: return gone.has("leg_l") or gone.has("leg_r")
func tearable(p: String) -> bool: return not gone.has(p) and not p.begins_with("leg") and ratio(p) <= TEAR_AT
func reach() -> float: return CLUB_REACH if club else REACH
func dist() -> float: return Vector2(global_position.x - foe.global_position.x, global_position.z - foe.global_position.z).length()

## 이 각도로 들어오는 공격을 막을 팔. 없으면 "".
func guard_arm(incoming: float) -> String:
	if state != "free" or diff(aim, incoming) > GUARD_WIDTH: return ""
	var c := cos(deg_to_rad(aim))
	var order := ["r", "l"] if c >= 0.0 else ["l", "r"]
	for i in 2:
		var n: String = order[i]
		if i == 1 and absf(c) > 0.45: return ""      # 옆은 그쪽 팔로만 막을 수 있다
		if has_arm(n) and not (club and club_hand == n): return n
	return ""

func anchor(p: String) -> Vector3:
	match p:
		"head": return part.head.global_transform * Vector3(0, 0.15, 0.15)
		"arm_l": return part.fore_l.global_position
		"arm_r": return part.fore_r.global_position
		"leg_l": return part.shin_l.global_position
		"leg_r": return part.shin_r.global_position
	return part.chest.global_transform * Vector3(0, 0.7, 0.5)

# ---------------------------------------------------------------- 명령
func _pay(k: String) -> bool:
	if stamina < COST[k] * 0.6: return false
	stamina = maxf(stamina - COST[k], 0.0)
	return true

func attack(is_heavy: bool) -> bool:
	if state != "free" or not _pay("heavy" if is_heavy else "light"): return false
	state = "attack"
	heavy = is_heavy
	swing_aim = aim
	play_seq(_swing_seq())
	return true

func grab() -> bool:
	if state != "free" or arms() == 0 or not _pay("grab"): return false
	state = "grab"
	swing_aim = aim
	var d := _dir(aim)
	var reachy := Vector3(d.x * 0.5, 3.2 + d.y * 0.8, 2.6)
	play_seq([
		[0.26, "out", pose({"hips": Vector3(0, 1.95, -0.1), "cr": Vector3(0.05, 0, 0), "l": Vector3(1.3, 3.5, 0.5), "r": Vector3(-1.3, 3.5, 0.5)}), "lunge"],
		[0.12, "in", pose({"hips": Vector3(0, 1.9, 0.6), "cr": Vector3(0.35, 0, 0), "l": reachy + Vector3(0.45, 0, 0), "r": reachy - Vector3(0.45, 0, 0)}), "grab"],
		[0.45, "io", pose({}), ""]])
	return true

func dash(dir: Vector2) -> bool:
	if state != "free" or limping() or not _pay("dash"): return false
	state = "dash"
	dash_t = 0.30
	if dir.length() < 0.1: dir = Vector2(0, -1)
	dash_dir = global_basis * Vector3(-dir.x, 0, dir.y).normalized()
	return true

## 바닥의 팔을 줍는다
func pick_up(t: TornPart) -> bool:
	if state != "free" or club or arms() == 0: return false
	take(t)
	return true

func take(t: TornPart) -> void:
	club = t
	club_hand = "r" if has_arm("r") else "l"
	t.holder = self
	t.resting = false
	t.thrown_by = null
	if t.get_parent(): t.get_parent().remove_child(t)
	part["fist_" + club_hand].add_child(t)

func throw_club() -> TornPart:
	if state != "free" or club == null: return null
	state = "attack"
	swing_side = club_hand
	var s := -1.0 if club_hand == "r" else 1.0
	play_seq([
		[0.22, "out", pose({"cr": Vector3(-0.15, 0.6 * s, 0), club_hand: Vector3(1.2 * s, 4.6, -0.5)}), ""],
		[0.10, "in", pose({"hips": Vector3(0, 2.0, 0.5), "cr": Vector3(0.3, -0.5 * s, 0), club_hand: Vector3(0.1 * s, 3.8, 2.6)}), "throw"],
		[0.35, "io", pose({}), ""]])
	return club

func drop_club(v: Vector3) -> TornPart:
	var t := club
	if t == null: return null
	var gt := t.global_transform
	t.get_parent().remove_child(t)
	get_parent().add_child(t)
	t.holder = null
	t.launch(gt, v)
	club = null
	return t

# ---------------------------------------------------------------- 휘두르기
func _dir(a: float) -> Vector2: # 로봇 좌표에서는 왼쪽이 +X
	return Vector2(-cos(deg_to_rad(a)), sin(deg_to_rad(a)))

func _swing_seq() -> Array:
	var d := _dir(swing_aim)
	var slow := 1.0
	var w := 0.60 if heavy else 0.36
	var rec := 0.34 if heavy else 0.20
	if club: slow = 1.2
	_kick = ""
	var want := "r" if cos(deg_to_rad(swing_aim)) >= -0.05 else "l"
	if d.y < -0.4 and not club or arms() == 0:
		# 아래쪽은 발차기
		if arms() == 0 and d.y > 0.4: want = "r"
		_kick = want
		swing_side = want
		var s := -1.0 if want == "r" else 1.0
		var high := lerpf(1.0, 2.5, clampf((d.y + 1.0) * 0.5, 0, 1))
		if ratio("leg_" + want) <= 0.0: slow = 1.4
		return [
			[w * slow, "out", pose({"hips": Vector3(-0.25 * s, 2.15, -0.25), "hr": Vector3(-0.05, 0.5 * s, 0), "cr": Vector3(0.1, -0.3 * s, 0), "f" + want: Vector3(0.9 * s, 1.2, -0.9), "l": Vector3(0.9, 3.4, 0.9), "r": Vector3(-0.9, 3.4, 0.9)}), "lunge"],
			[0.11, "in", pose({"hips": Vector3(-0.2 * s, 2.1, 0.6), "hr": Vector3(-0.22, -0.4 * s, 0.1 * s), "cr": Vector3(-0.1, 0.5 * s, 0), "f" + want: Vector3(d.x * 0.3, high, 2.7), "l": Vector3(1.3, 3.2, 0.3), "r": Vector3(-1.3, 3.2, 0.3)}), "strike"],
			[rec, "out", pose({"hips": Vector3(-0.2 * s, 2.0, 0.6), "hr": Vector3(-0.1, -0.6 * s, 0), "cr": Vector3(0, 0.4 * s, 0), "f" + want: Vector3(-d.x * 0.5, high * 0.8, 2.3), "l": Vector3(1.2, 3.1, 0.5), "r": Vector3(-1.2, 3.1, 0.5)}), "follow"],
			[0.22 * slow, "io", pose({}), "kick_end"]]
	if not has_arm(want):
		want = "l" if want == "r" else "r"
		slow *= 1.25                     # 없는 쪽은 반대 팔로 크게 돌려야 한다
	if club: want = club_hand
	swing_side = want
	var s := -1.0 if want == "r" else 1.0
	var big := 1.2 if heavy else 1.0
	var lift := absf(d.x)
	var other := "l" if want == "r" else "r"
	var both := heavy and d.y > 0.6 and arms() == 2 and club == null # 위에서 강공격 = 두 손 내려찍기
	var a := {"hips": Vector3(0.12 * s, 1.95 + 0.2 * d.y, -0.3), "hr": Vector3(-0.1 * d.y, 0.45 * s * lift, 0), "cr": Vector3(-0.25 * d.y, 0.55 * s * lift * big, 0.15 * d.x), "el": Vector3(1, 0, -0.5), "er": Vector3(-1, 0, -0.5),
		want: Vector3(d.x * 1.5 * big + 0.25 * s, 3.25 + d.y * 1.75, -0.45), other: Vector3(-0.55 * s, 3.45, 1.1)}
	var b := {"hips": Vector3(0, 1.95 - 0.1 * d.y, 0.65), "hr": Vector3(0.1 + 0.1 * d.y, -0.3 * s * lift, 0), "cr": Vector3(0.2 + 0.2 * d.y, -0.5 * s * lift, 0), "el": Vector3(1, -0.2, 0), "er": Vector3(-1, -0.2, 0),
		want: Vector3(d.x * 0.3, 3.3 + d.y * 0.7, 2.75), other: Vector3(-0.9 * s, 3.1, 0.5)}
	var c := {"hips": Vector3(0, 1.85, 0.7), "hr": Vector3(0.12, -0.45 * s * lift, 0), "cr": Vector3(0.25 + 0.25 * d.y, -0.75 * s * lift, 0), "el": Vector3(1, -0.2, 0), "er": Vector3(-1, -0.2, 0),
		want: Vector3(-d.x * 0.9, 3.1 - d.y * 0.9, 2.2), other: Vector3(-0.95 * s, 3.0, 0.4)}
	if both:
		for q in [a, b, c]: q[other] = Vector3(-q[want].x, q[want].y, q[want].z) + Vector3(-0.35 * s, 0, 0)
	return [[w * slow, "out", pose(a), "lunge"], [0.11, "in", pose(b), "strike"], [rec, "out", pose(c), "follow"], [0.20 * slow, "io", pose({}), ""]]

func _on_event(e: StringName) -> void:
	match e:
		&"lunge":
			lunge = 1.0
			trail.on = state == "attack"
		&"strike": struck.emit(self)
		&"grab": grabbed.emit(self)
		&"throw": struck.emit(self)
		&"follow": trail.on = false
		&"kick_end":
			_foot[_kick] = part["foot_" + _kick].global_position
			_foot[_kick].y = 0.34
			_kick = ""

# ---------------------------------------------------------------- 맞았을 때
func hurt(incoming: float, sec: float, push: float) -> void:
	_end_action()
	state = "stun"
	stun = sec
	knock += -global_basis.z * push
	var d := _dir(incoming)
	play_seq([
		[0.06, "out", pose({"hips": Vector3(-d.x * 0.15, 2.05, -0.35), "hr": Vector3(-0.15 * d.y, -d.x * 0.3, -d.x * 0.1), "cr": Vector3(-0.35 if d.y > -0.4 else 0.4, -d.x * 0.7, -d.x * 0.25), "head": Vector3(-0.4 * d.y, -d.x * 0.7, -d.x * 0.3), "l": Vector3(1.4, 3.0, 0.6), "r": Vector3(-1.4, 2.9, 0.5)}), ""],
		[sec * 0.9, "io", pose({"hips": Vector3(0, 1.9, -0.2), "cr": Vector3(0.15, -d.x * 0.2, 0), "head": Vector3(0.15, 0, 0), "l": Vector3(1.0, 2.8, 0.9), "r": Vector3(-1.0, 2.7, 0.8)}), ""]])

func _end_action() -> void:
	stop_seq()
	trail.on = false
	_kick = ""
	lunge = 0.0
	if state == "wrench" and foe.state == "held": foe.state = "free"
	if state == "held" and foe.state == "wrench": foe.state = "free"

func lose(p: String) -> TornPart:
	gone[p] = true
	hp[p] = 0.0
	var t: TornPart = null
	if p == "head":
		t = TornPart.from(self, "head")
		part.head.visible = false
	elif p.begins_with("arm"):
		var n := p.right(1)
		if club and club_hand == n: drop_club(Vector3(0, 3, 0))
		t = TornPart.from(self, p)
		for k in ["pauldron_", "upper_", "fore_", "fist_"]: part[k + n].visible = false
	return t

func ko() -> void:
	_end_action()
	state = "ko"
	if club: drop_club(-global_basis.z * 2.0 + Vector3(0, 3, 0))
	play_seq([
		[0.10, "out", pose({"hips": Vector3(0, 2.1, -0.4), "hr": Vector3(-0.3, 0.2, 0.1), "cr": Vector3(-0.5, 0.4, 0.1), "head": Vector3(-0.7, 0.4, 0.2), "l": Vector3(1.6, 3.6, 0.4), "r": Vector3(-1.6, 3.4, 0.3)}), ""],
		[0.70, "in", pose({"hips": Vector3(0, 1.10, -0.1), "hr": Vector3(0.1, 0.05, 0), "cr": Vector3(0.3, 0.05, 0.05), "head": Vector3(0.5, 0.1, 0.1), "l": Vector3(1.15, 1.2, 0.3), "r": Vector3(-1.15, 1.2, 0.2)}), "thud"],
		[0.50, "out", pose({"hips": Vector3(0, 1.02, -0.05), "hr": Vector3(0.22, 0.05, 0.03), "cr": Vector3(0.62, 0.05, 0.1), "head": Vector3(1.05, 0.1, 0.15), "l": Vector3(1.0, 0.75, 0.55), "r": Vector3(-1.0, 0.75, 0.45)}), "dead"]])

func show_harm() -> void:
	var map := {head = ["head"], arm_l = ["pauldron_l", "upper_l", "fore_l", "fist_l"], arm_r = ["pauldron_r", "upper_r", "fore_r", "fist_r"], leg_l = ["thigh_l", "shin_l"], leg_r = ["thigh_r", "shin_r"]}
	for p in map:
		for k in map[p]:
			for c in part[k].get_children():
				if c is MeshInstance3D and c.material_override is ShaderMaterial: c.set_instance_shader_parameter("harm", 1.0 - ratio(p))
	for k in ["chest", "hips"]:
		for c in part[k].get_children():
			if c is MeshInstance3D and c.material_override is ShaderMaterial: c.set_instance_shader_parameter("harm", (1.0 - core / 100.0) * 0.85)

# ---------------------------------------------------------------- 매 프레임
func _process(dt: float) -> void:
	if foe == null or dt <= 0.0: return
	var to := foe.global_position - global_position
	to.y = 0.0
	if state != "ko": rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 1.0 - exp(-dt * 9.0))
	var light := 1.0 + 0.14 * (2 - arms())                     # 팔을 잃으면 가벼워진다
	var want := Vector3.ZERO
	match state:
		"free":
			want = global_basis * Vector3(-move.x, 0, move.y).limit_length(1.0) * SPEED * light
			if move.y < 0.0: want *= 0.8
			if limping(): want *= 0.55
			stamina = minf(stamina + dt * 27.0 * light, 100.0)
		"dash":
			want = dash_dir * 12.5
			dash_t -= dt
			if dash_t <= 0.0: state = "free"
		"attack", "grab":
			if lunge > 0.0:
				var gap := dist() - 3.25
				want = global_basis.z * clampf(gap / 0.11, 0.0, 13.0)
				lunge -= dt * 6.5
			if not busy: state = "free"; trail.on = false
		"stun":
			stun -= dt
			if stun <= 0.0 and not busy: state = "free"
	if state != "free": stamina = minf(stamina + dt * 6.0, 100.0)
	vel = vel.lerp(want, 1.0 - exp(-dt * (30.0 if state in ["dash", "attack", "grab"] else 8.0)))
	knock *= exp(-dt * 6.0)
	if state != "ko": position += (vel + knock) * dt
	else: position += knock * dt
	position.y = 0.0
	if position.length() > 8.6: position = position.normalized() * 8.6
	charge = move_toward(charge, 1.0 if state == "attack" and heavy and lunge <= 0.0 and not trail.on else 0.0, dt * 3.0)
	super(dt)
	if not foe: return
	m_glow.emission_energy_multiplier += charge * 9.0

func _stance() -> Dictionary: # 방향에 따라 달라지는 막는 자세
	var d := _dir(aim)
	var p := {}
	var side := 1.0 if d.x > 0.0 else -1.0
	var near := "l" if d.x > 0.0 else "r"
	var far := "r" if d.x > 0.0 else "l"
	p[near] = Vector3(side * 0.30 + d.x * 0.75, 3.35 + d.y * 0.95, 1.35 - absf(d.x) * 0.2)
	p[far] = Vector3(-side * 0.5 + d.x * 0.25, 3.30 + maxf(d.y, -0.3) * 0.75, 1.05)
	p.hips = Vector3(d.x * 0.10, 2.08 + minf(d.y, 0.0) * 0.22, 0.0)
	p.cr = Vector3(0.14 - d.y * 0.08, d.x * 0.22, -d.x * 0.10)
	p.hr = Vector3(0.05, d.x * 0.12 - 0.12, 0)
	if club:
		p[club_hand] = Vector3(0.95 * (1.0 if club_hand == "l" else -1.0), 3.3 + d.y * 0.5, 0.55)
	return pose(p)

func _pre_apply(dt: float) -> void:
	if state == "wrench":
		var at := to_local(foe.anchor(wrench_part))
		var sh := Vector3(sin(_time * 47.0), cos(_time * 39.0), 0) * 0.06 * wrench
		for n in ["l", "r"]: cur[n] = cur[n].lerp(at + sh + Vector3(0.22 if n == "l" else -0.22, 0.1, -0.15), 1.0 - exp(-dt * 22.0))
		cur.hips = cur.hips.lerp(Vector3(0, 1.85, 0.25 - wrench * 0.7), 1.0 - exp(-dt * 9.0))
		cur.cr = cur.cr.lerp(Vector3(0.1 - wrench * 0.35, 0, 0), 1.0 - exp(-dt * 9.0))
	elif state == "held":
		var p: String = foe.wrench_part
		var w: float = foe.wrench
		var s := 1.0 if p == "arm_l" else (-1.0 if p == "arm_r" else 0.0)
		var sh := Vector3(sin(_time * 53.0), cos(_time * 43.0), 0) * 0.08 * w
		if s != 0.0: cur[p.right(1)] = cur[p.right(1)].lerp(Vector3(s * 1.0, 3.5, 1.9) + sh, 1.0 - exp(-dt * 16.0))
		cur.cr = cur.cr.lerp(Vector3(0.25 + w * 0.2, -s * 0.5, -s * 0.15 * w) + sh, 1.0 - exp(-dt * 10.0))
		cur.hips = cur.hips.lerp(Vector3(s * 0.1, 1.85, 0.2 + w * 0.3), 1.0 - exp(-dt * 10.0))
	elif not busy and state != "ko":
		var t := _stance()
		if state == "dash":
			t.hips += Vector3(0, -0.2, 0)
			t.cr += Vector3(0.2, 0, 0)
		for k in cur: cur[k] = cur[k].lerp(t[k], 1.0 - exp(-dt * 13.0))
	# 망가진 팔은 떨린다
	for n in ["l", "r"]:
		if has_arm(n) and ratio("arm_" + n) <= TEAR_AT: cur[n] += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.018
	if limping() and state == "free" and vel.length() > 0.5: cur.hips.y -= absf(sin(_time * 5.0)) * 0.12
	_walk(dt)
	var hand: Node3D = part["foot_" + _kick] if _kick != "" else part["fist_" + swing_side]
	var tip := hand.global_position
	var tail: Vector3 = part["shin_" + _kick].global_position if _kick != "" else part["fore_" + swing_side].global_position
	if club:
		club_tilt = lerpf(club_tilt, 1.0 if trail.on else 0.0, 1.0 - exp(-dt * 16.0))
		var ax := Vector3(0, -sin(0.5 + club_tilt * 1.0), cos(0.5 + club_tilt * 1.0)).normalized()
		club.transform = Transform3D(Basis(Vector3.RIGHT, ax, Vector3.RIGHT.cross(ax)), ax * (UPPER + FORE))
		if _kick == "":
			tip = club.global_position
			tail = club.global_transform * Vector3(0, -1.0, 0)
	trail.feed(tip, tip.lerp(tail, 0.55), glow.lerp(Color(1.0, 0.6, 0.2), 0.75 if heavy else 0.15), dt)

func _walk(dt: float) -> void: # 발은 땅에 붙어 있다가, 몸이 멀어지면 한 발씩 옮긴다
	for n in ["l", "r"]:
		var key: String = "f" + n
		if _kick == n: continue
		var want := global_transform * Vector3(cur[key])
		want.y = 0.34
		var o: String = "r" if n == "l" else "l"
		if _step[n] < 1.0:
			_step[n] = minf(_step[n] + dt * (5.2 if state == "free" else 8.5), 1.0)
			var u: float = _step[n]
			_to_f[n] = want + vel * 0.10 * (1.0 - u)
			_foot[n] = _from_f[n].lerp(_to_f[n], u * u * (3.0 - 2.0 * u)) + Vector3(0, sin(u * PI) * 0.34, 0)
			if u >= 1.0: stepped.emit(self, _foot[n])
		elif _foot[n].distance_to(want) > (0.42 if vel.length() > 0.4 else 0.22) and _step[o] >= 0.55 and state != "ko":
			_step[n] = 0.0
			_from_f[n] = _foot[n]
		cur[key] = to_local(_foot[n])
