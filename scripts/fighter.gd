class_name Fighter
extends Mech
## 실시간으로 싸우는 로봇. 사람이든 AI든 같은 함수(attack, grab, dash, use)를 부른다.
##
## aim: 내가 본 화면 기준 각도. 오른쪽 0, 위 90도, 왼쪽 180도. 막는 방향이자 때리는 방향이다.
## 마주 보고 있으므로 내가 각도 A로 때리면 상대에게는 (180도 - A)에서 날아온다.

signal struck(who: Fighter)          # 주먹이 닿을 타이밍
signal grabbed(who: Fighter)
signal stepped(who: Fighter, at: Vector3)
signal dashed(who: Fighter)

# ---- 밸런스 값은 전부 여기 ----
const PART_HP := {head = 85.0, arm_l = 80.0, arm_r = 80.0, leg_l = 110.0, leg_r = 110.0}
const ZONES := {head = 90.0, arm_r = 18.0, leg_r = -54.0, leg_l = -126.0, arm_l = 162.0}
const TEAR_AT := 0.55                # 남은 내구도가 이 비율 이하면 뜯을 수 있다
const GUARD_WIDTH := 43.0            # 이 각도 안이면 막는다
const COST := {light = 13.0, heavy = 24.0, grab = 16.0, dash = 20.0}
const PARRY := 0.30                  # 강공격이 닿기 전 이 시간 안에 같은 방향으로 강공격을 누르면 받아친다
const PARRY_STUN := 1.0              # 받아쳐진 쪽이 휘청이는 시간
const OPEN_TIME := 1.2               # 받아쳐진 팔을 뜯을 수 있는 시간. 멀쩡한 팔도 뜯긴다
const FRESH_GRIP := 0.75             # 멀쩡한 팔을 뜯을 때의 힘. 1보다 작을수록 버티기 쉽다
const SPEED := 3.6
const REACH := 4.1
const CLUB_REACH := 5.2

var foe: Fighter
var st := Kinds.of("std")             # 내 유형의 능력치 배율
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
var grip := 1.0                      # 지금 뜯는 힘
var open_part := ""                  # 받아쳐져서 잠깐 뜯길 수 있는 팔
var open_t := 0.0
var swing_t := 0.0                   # 휘두르기 시작한 뒤 지난 시간
var trail: Trail
var charge := 0.0

var _foot := {l = Vector3.ZERO, r = Vector3.ZERO}
var _step := {l = 1.0, r = 1.0}
var _from_f := {l = Vector3.ZERO, r = Vector3.ZERO}
var _to_f := {l = Vector3.ZERO, r = Vector3.ZERO}
var _kick := ""
var _drip := 0.0
# ---- 연출 전용. 판정에는 쓰지 않는다 ----
var ghost: Trail                     # 대시할 때 몸이 남기는 빛
var near_cam := false                # 카메라 바로 앞에 선 내 로봇. 오른팔이 상대를 가리지 않게 뒤로 뺀다
var gush := 0.0                      # 막 뜯긴 자리에서 불꽃이 쏟아지는 시간
var _winding := false                # 힘을 모으는 중
var _at_strike := false              # 타격 순간의 신호를 처리하는 중
var _brace := 0.0                    # 막고 버티는 자세의 남은 정도
var _brace_hard := 1.0
var _brace_arm := "r"
var _brace_dir := Vector2.ZERO
var _swept := {}                     # 멈춘 화면이 풀리면 밀려날 다리
var _rattle := 0.0                   # 히트스톱 동안 맞은 몸이 부르르 떠는 세기
var _hot := 0.0
var _hot_sec := 0.1
var _hot_nodes: Array[MeshInstance3D] = []
var _wind_nodes: Array[MeshInstance3D] = []
var _m_hot := _overlay_mat()
var _m_wind := _overlay_mat()

func _ready() -> void:
	st = Kinds.of(kind)
	free_move = true
	super()
	part.shield.queue_free()
	part.shield = Node3D.new()
	add_child(part.shield)
	trail = Trail.new()
	add_child(trail)
	ghost = Trail.new()
	ghost.fade = 4.0
	add_child(ghost)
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
func exposed(p: String) -> bool: return tearable(p) or (open_part == p and not gone.has(p))
func reach() -> float: return CLUB_REACH if club else REACH
func dist() -> float: return Vector2(global_position.x - foe.global_position.x, global_position.z - foe.global_position.z).length()

## 이 각도로 들어오는 강공격을 받아칠 수 있는 순간인가
func parrying(incoming: float) -> bool:
	return state == "attack" and heavy and swing_t <= PARRY and arms() > 0 and diff(swing_aim, incoming) <= GUARD_WIDTH

## 다음 타격까지 남은 시간. 때리는 동작이 아니거나 이미 때렸으면 -1.
func time_to(events: Array) -> float:
	if not busy: return -1.0
	var left := maxf(_dur - _t, 0.0)
	if _event in events: return left
	for k in _seq:
		left += k[0]
		if k[3] in events: return left
	return -1.0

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
	swing_t = 0.0
	swing_aim = aim
	play_seq(_swing_seq())
	_wind_up()
	return true

func grab() -> bool:
	if state != "free" or arms() == 0 or not _pay("grab"): return false
	state = "grab"
	swing_aim = aim
	var d := _dir(aim)
	var reachy := Vector3(d.x * 0.5, 3.2 + d.y * 0.8, 2.6)
	play_seq([
		[0.26 * st.tempo, "out", pose({"hips": Vector3(0, 1.95, -0.1), "cr": Vector3(0.05, 0, 0), "l": Vector3(1.3, 3.5, 0.5), "r": Vector3(-1.3, 3.5, 0.5)}), "lunge"],
		[0.12, "in", pose({"hips": Vector3(0, 1.9, 0.6), "cr": Vector3(0.35, 0, 0), "l": reachy + Vector3(0.45, 0, 0), "r": reachy - Vector3(0.45, 0, 0)}), "grab"],
		[0.45, "io", pose({}), ""]])
	return true

func dash(dir: Vector2) -> bool:
	if state != "free" or limping() or not _pay("dash"): return false
	state = "dash"
	dash_t = 0.30
	if dir.length() < 0.1: dir = Vector2(0, -1)
	dash_dir = global_basis * Vector3(-dir.x, 0, dir.y).normalized()
	dashed.emit(self)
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
	heavy = false                        # 던지는 동작으로는 받아칠 수 없다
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
static func _dir(a: float) -> Vector2: # 로봇 좌표에서는 왼쪽이 +X
	return Vector2(-cos(deg_to_rad(a)), sin(deg_to_rad(a)))

func _swing_seq() -> Array:
	var d := _dir(swing_aim)
	var slow := 1.0
	var w := 0.60 if heavy else 0.36
	var rec: float = (0.34 if heavy else 0.20) * st.tempo
	if club: slow = 1.2
	slow *= st.tempo
	_kick = ""
	var want := "r" if cos(deg_to_rad(swing_aim)) >= -0.05 else "l"
	if d.y < -0.4 and not club or arms() == 0:
		# 아래쪽은 발차기
		if arms() == 0 and d.y > 0.4: want = "r"
		_kick = want
		swing_side = want
		var s := -1.0 if want == "r" else 1.0
		var other_hand := "l" if want == "r" else "r"
		var high := lerpf(1.0, 2.5, clampf((d.y + 1.0) * 0.5, 0, 1))
		if ratio("leg_" + want) <= 0.0: slow = 1.4 * st.tempo
		return [
			[w * slow, "out", pose({"hips": Vector3(-0.50 * s, 2.15, -0.25), "hr": Vector3(-0.1, 0.7 * s, 0.22 * s), "cr": Vector3(0.15, -0.5 * s, 0.35 * s), "head": Vector3(0.1, 0, -0.2 * s), "f" + want: Vector3(1.65 * s, 1.45, -0.7), want: Vector3(1.9 * s, 3.9, 0.3), other_hand: Vector3(-1.5 * s, 2.7, 1.0)}), "lunge"],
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
	# 준비 자세는 실루엣만 보고 읽을 수 있어야 한다. 옆은 팔을 바깥으로 활짝, 위는 머리 위로 높이, 반대 손은 상대를 겨눈다
	var up := maxf(d.y, 0.0)
	var far := 2.35 if heavy else 2.0
	var a := {"hips": Vector3(0.22 * s * lift * big, 1.82 + 0.40 * up, -0.45 * big), "hr": Vector3(-0.15 * up, 0.55 * s * lift, 0), "cr": Vector3(0.10 - 0.55 * up * big, 0.80 * s * lift * big, -0.22 * s * lift * big), "head": Vector3(0.1, -0.6 * s * lift, 0), "el": Vector3(1, 0, -0.5), "er": Vector3(-1, 0, -0.5),
		want: Vector3(d.x * far + 0.30 * s, 3.35 + d.y * 2.1 + 0.35 * lift * float(d.y > -0.1), -0.75 + 0.2 * up), other: Vector3(-0.45 * s, 3.5, 1.6)}
	var b := {"hips": Vector3(0, 1.95 - 0.1 * d.y, 0.65), "hr": Vector3(0.1 + 0.1 * d.y, -0.3 * s * lift, 0), "cr": Vector3(0.2 + 0.2 * d.y, -0.5 * s * lift, 0), "el": Vector3(1, -0.2, 0), "er": Vector3(-1, -0.2, 0),
		want: Vector3(d.x * 0.3, 3.3 + d.y * 0.7, 2.75), other: Vector3(-0.9 * s, 3.1, 0.5)}
	var c := {"hips": Vector3(0, 1.85, 0.7), "hr": Vector3(0.12, -0.45 * s * lift, 0), "cr": Vector3(0.25 + 0.25 * d.y, -0.75 * s * lift, 0), "el": Vector3(1, -0.2, 0), "er": Vector3(-1, -0.2, 0),
		want: Vector3(-d.x * 0.9, 3.1 - d.y * 0.9, 2.2), other: Vector3(-0.95 * s, 3.0, 0.4)}
	if near_cam and d.x < 0.0:
		a[want] += Vector3(0.75, -0.35, -0.95) * lift
		a.cr.y *= 1.2
	if both:
		for q in [a, b, c]: q[other] = Vector3(-q[want].x, q[want].y, q[want].z) + Vector3(-0.35 * s, 0, 0)
	return [[w * slow, "out", pose(a), "lunge"], [0.11, "in", pose(b), "strike"], [rec, "out", pose(c), "follow"], [0.20 * slow, "io", pose({}), ""]]

## 주먹이 상대 몸이나 막은 팔에 실제로 닿게 한다. 정해진 자세로만 뻗으면 1m쯤 앞 허공에서 멈춘다.
func _reach_for_contact() -> void:
	if state != "attack" or _event != "strike" or club or foe.state in ["dash", "ko"] or dist() > reach(): return
	var inc := mirror(swing_aim)
	var z := zone(inc)
	var arm := foe.guard_arm(inc)
	var from := foe.global_basis * Vector3(_dir(inc).x, _dir(inc).y, 0)     # 공격이 들어오는 쪽
	var at: Vector3
	if arm != "": at = foe.part["fist_" + arm].global_position.lerp(foe.part["fore_" + arm].global_position, 0.4)
	else: at = foe.anchor("core" if foe.gone.has(z) and not z.begins_with("leg") else z) + from * 0.22
	at += (global_position - foe.global_position).normalized() * (0.30 + st.knuckle)   # 장갑 겉면
	var to := to_local(at)
	var key: String = ("f" if _kick != "" else "") + swing_side
	_to[key] = to
	# 팔이나 다리가 모자라면 몸을 던진다
	var s := 1.0 if swing_side == "l" else -1.0
	var hips := Transform3D(Basis.from_euler(_to.hr), _to.hips)
	var root: Vector3 = hips * Vector3(0.46 * s, -0.12, 0)
	var length := THIGH + SHIN
	if _kick == "":
		root = hips * Transform3D(Basis.from_euler(_to.cr), Vector3(0, 0.50, 0)) * Vector3(1.10 * s, 0.98, 0)
		length = UPPER + FORE
	var lack := root.distance_to(to) - length * 0.97
	if lack > 0.0: _to.hips += (to - root).normalized() * minf(lack, 0.25)    # 매 프레임 조금씩 다가간다
	_to.hips.z = minf(_to.hips.z, 1.7)
	_to.hips.y = clampf(_to.hips.y, 1.55, 2.3)

func _on_event(e: StringName) -> void:
	match e:
		&"lunge":
			lunge = 1.0
			_wind_down()
			if state == "attack": trail.begin()
		&"strike":
			_at_strike = true
			struck.emit(self)
			_at_strike = false
		&"grab": grabbed.emit(self)
		&"throw": struck.emit(self)
		&"follow": trail.on = false
		&"kick_end":
			_foot[_kick] = part["foot_" + _kick].global_position
			_foot[_kick].y = 0.34
			_kick = ""

# ---------------------------------------------------------------- 맞았을 때
## power: 몸이 꺾이는 정도. 약공격 1, 강공격 1.6, 뜯기 2
func hurt(incoming: float, sec: float, push: float, power := 1.0) -> void:
	_end_action()
	state = "stun"
	stun = sec
	knock += -global_basis.z * push / st.weight
	var d := _dir(incoming)
	var k := power
	var down := smoothstep(0.35, 1.0, d.y)      # 위에서 맞으면 짓눌리고
	var low := smoothstep(0.4, 0.9, -d.y)       # 아래를 맞으면 주저앉고
	var side := d.x * (1.0 - 0.4 * low)         # 옆에서 맞으면 반대쪽으로 꺾인다
	var bend := -0.30 + 0.75 * down + 0.70 * low
	if low > 0.0: _sweep("l" if d.x > 0.0 else "r", d, k)
	var snap := pose({
		"hips": Vector3(-side * 0.38 * k, 2.05 - (0.28 * down + 0.36 * low) * k, -0.30 * k * (1.0 - low)),
		"hr": Vector3(-0.10 * k, -side * 0.28 * k, side * 0.14 * k),
		"cr": Vector3(bend * minf(k, 1.5), -side * 0.50 * k, side * 0.36 * k),
		"head": Vector3((bend - 0.2) * k * 0.6, -side * 0.55 * k, side * 0.30 * k),
		"l": Vector3(1.45 - side * 0.65 * k, 3.0 + 0.45 * absf(side) * k - 0.4 * down, 0.7 - 0.3 * k),
		"r": Vector3(-1.45 - side * 0.65 * k, 2.9 + 0.45 * absf(side) * k - 0.4 * down, 0.6 - 0.3 * k)})
	var limp := pose({
		"hips": Vector3(-side * 0.30 * k, 1.85 - 0.15 * low * k, -0.25 * k),
		"cr": Vector3(0.10 + bend * 0.5, -side * 0.30 * k, side * 0.22 * k),
		"head": Vector3(0.25, -side * 0.3, side * 0.2 * k),
		"l": Vector3(1.15 - side * 0.35 * k, 2.6, 0.8), "r": Vector3(-1.15 - side * 0.35 * k, 2.5, 0.7)})
	# 멈춘 화면에서는 주먹이 파고든 채 살짝 찌그러져 있고, 풀리는 순간 튕겨 나간다
	for q in cur: cur[q] = cur[q].lerp(snap[q], 0.14)
	_rattle = k
	play_seq([[0.06, "out", snap, ""], [sec * 0.45, "out", limp, ""],
		[sec * 0.45, "io", pose({"hips": Vector3(0, 1.95, -0.1), "cr": Vector3(0.15, -side * 0.1, 0), "l": Vector3(0.9, 3.0, 1.0), "r": Vector3(-0.9, 2.9, 0.9)}), ""]])

func _sweep(n: String, d: Vector2, k: float) -> void: # 맞은 다리가 밀려난다
	_swept = {leg = n, by = global_basis * Vector3(-d.x * 0.35 * k, 0, -0.55 * k)}

## 막혀서 튕겨 나온다. 휘두른 길을 거꾸로 되돌아간다.
func bounce(sec: float, push: float) -> void: # 약공격: 잠깐 굳는다
	var back := _recoil()
	_end_action()
	state = "stun"
	stun = sec
	knock += -global_basis.z * push
	var s: Array = [[sec * 0.45, "out", back, ""], [sec * 0.45, "io", pose({}), ""]]
	if _at_strike: s.push_front([0.01, "out", cur.duplicate(), ""])   # 화면이 멈추는 동안은 닿은 자세를 유지한다
	play_seq(s)

## 받아쳤다. 하던 강공격을 거두고 들어온 팔을 쳐낸 뒤 바로 움직일 수 있다.
func deflect(incoming: float) -> void:
	_end_action()
	state = "free"
	stamina = minf(stamina + COST.heavy, 100.0)
	var d := _dir(incoming)
	var n := "l" if d.x > 0.0 else "r"
	if not has_arm(n): n = "r" if n == "l" else "l"
	var s := 1.0 if n == "l" else -1.0
	play_seq([
		[0.05, "out", pose({"hips": Vector3(0, 1.95, 0.35), "cr": Vector3(0.1, -0.5 * s, 0), n: Vector3(d.x * 0.9, 3.4 + d.y * 0.9, 2.0)}), ""],
		[0.16, "out", pose({"hips": Vector3(0, 2.0, 0.4), "cr": Vector3(0.05, 0.6 * s, 0), n: Vector3(d.x * 2.0 + 0.4 * s, 3.5 + d.y * 1.2, 1.2)}), ""]])

## 받아쳐졌다. 휘두른 팔이 활짝 열려 잠깐 뜯길 수 있다. 발차기였으면 같은 쪽 팔이 열린다.
func parried() -> void:
	var n := swing_side
	if not has_arm(n): n = "r" if n == "l" else "l"
	bounce(PARRY_STUN, 1.0)
	open_part = "arm_" + n if has_arm(n) else ""
	open_t = OPEN_TIME

func rebound() -> void: # 강공격: 남은 동작의 길이는 그대로 두고 자세만 바꾼다
	if not _at_strike or _seq.is_empty(): return
	_seq[0] = [_seq[0][0], "out", _recoil(), _seq[0][3]]
	trail.on = false

func _recoil() -> Dictionary:
	var d := _dir(swing_aim)
	var s := -1.0 if swing_side == "r" else 1.0
	var other := "l" if swing_side == "r" else "r"
	var p := {"hips": Vector3(0.1 * s, 2.0, -0.40), "hr": Vector3(-0.15, 0.3 * s, 0), "cr": Vector3(-0.42, 0.65 * s, -0.15 * s), "head": Vector3(-0.25, -0.3 * s, 0),
		swing_side: Vector3(d.x * 1.9 + 0.5 * s, 3.9 + d.y * 1.1, -0.1), other: Vector3(-1.5 * s, 3.0, 0.6)}
	if _kick != "":
		p[swing_side] = Vector3(1.6 * s, 3.6, 0.3)
		p["f" + _kick] = Vector3(0.9 * s, 1.1, 0.9)
	return pose(p)

## 허공을 쳤다. 남은 동작의 길이는 그대로 두고 몸이 앞으로 쏠린다.
func whiff() -> void:
	trail.miss()
	if not _at_strike or _seq.is_empty(): return
	var p: Dictionary = _seq[0][2].duplicate()
	var s := -1.0 if swing_side == "r" else 1.0
	p.hips += Vector3(-0.15 * s, -0.15, 0.25)
	p.cr += Vector3(0.22, -0.25 * s, 0.12 * s)
	p.head = Vector3(-0.3, 0.3 * s, 0)
	_seq[0] = [_seq[0][0], "out", p, _seq[0][3]]

## 막고 버틴다. 상태는 free 그대로라 바로 움직이거나 반격할 수 있다.
func brace(arm: String, incoming: float, strong: bool) -> void:
	_brace = 1.0
	_brace_hard = 1.5 if strong else 1.0
	_brace_arm = arm
	_brace_dir = _dir(incoming)

# ---------------------------------------------------------------- 번쩍임
static func _overlay_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD   # 더하기라서 달아올라도 장갑의 모양이 남는다
	return m

func _limb_nodes(p: String) -> Array[MeshInstance3D]: # 부품 안의 메시가 몇 개든 상관없다
	var keys: Array = {head = ["head"], core = ["chest"]}.get(p, [])
	if p.begins_with("arm"): keys = ["pauldron_" + p.right(1), "upper_" + p.right(1), "fore_" + p.right(1), "fist_" + p.right(1)]
	if p.begins_with("leg"): keys = ["thigh_" + p.right(1), "shin_" + p.right(1), "foot_" + p.right(1)]
	if p.begins_with("tip"): keys = ["fist_" + p.right(1)] if near_cam else ["fore_" + p.right(1), "fist_" + p.right(1)]
	if p.begins_with("toe"): keys = ["foot_" + p.right(1)] if near_cam else ["shin_" + p.right(1), "foot_" + p.right(1)]
	var out: Array[MeshInstance3D] = []
	for k in keys:
		for n in part[k].find_children("*", "MeshInstance3D", true, false):
			if club == null or not club.is_ancestor_of(n): out.append(n)   # 손에 든 팔은 내 몸이 아니다
	return out

func _overlay(list: Array[MeshInstance3D], m: Material) -> void:
	for n in list:
		if is_instance_valid(n): n.material_overlay = m

func flash_part(p: String, col: Color, sec: float) -> void:
	_overlay(_hot_nodes, null)
	_hot_nodes = _limb_nodes(p)
	_hot = 1.0
	_hot_sec = sec
	_m_hot.albedo_color = col
	_overlay(_hot_nodes, _m_hot)

func _wind_up() -> void: # 때리려는 팔이나 다리가 달아오른다
	_winding = true
	_overlay(_wind_nodes, null)
	_wind_nodes = _limb_nodes(("toe_" if _kick != "" else "tip_") + swing_side)
	if heavy and _kick == "" and club == null and arms() == 2 and _dir(swing_aim).y > 0.6: _wind_nodes += _limb_nodes("tip_" + ("l" if swing_side == "r" else "r"))
	_m_wind.albedo_color = Color(glow.lerp(Color(1.0, 0.5, 0.1), 0.6 if heavy else 0.0), 0.0)
	_overlay(_wind_nodes, _m_wind)

func _wind_down() -> void:
	_winding = false
	_overlay(_wind_nodes, null)
	_wind_nodes = []

func _clear_overlays() -> void: # 부품을 떼어 내면 메시가 복제되므로 그 전에 지운다
	_wind_down()
	_overlay(_hot_nodes, null)
	_hot_nodes = []
	_hot = 0.0

func _end_action() -> void:
	stop_seq()
	trail.on = false
	_wind_down()
	_brace = 0.0
	if _kick != "": # 들고 있던 발은 그 자리에서 걸어서 내려놓는다
		_foot[_kick] = part["foot_" + _kick].global_position
		_from_f[_kick] = _foot[_kick]
		_to_f[_kick] = Vector3(_foot[_kick].x, 0.34, _foot[_kick].z)
		_step[_kick] = 0.0
	_kick = ""
	lunge = 0.0
	if state == "wrench" and foe.state == "held": foe.state = "free"
	if state == "held" and foe.state == "wrench": foe.state = "free"

func lose(p: String) -> TornPart:
	_clear_overlays()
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
	if Engine.time_scale < 0.1: dt = minf(dt, 0.001)   # 이번 프레임에 막 멈췄다면 delta는 아직 길다
	var to := foe.global_position - global_position
	to.y = 0.0
	if state != "ko": rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 1.0 - exp(-dt * 9.0))
	if state == "attack": swing_t += dt
	if open_part != "":
		open_t -= dt
		if open_t <= 0.0: open_part = ""
	var light := 1.0 + 0.14 * (2 - arms())                     # 팔을 잃으면 가벼워진다
	var want := Vector3.ZERO
	match state:
		"free":
			want = global_basis * Vector3(-move.x, 0, move.y).limit_length(1.0) * SPEED * st.speed * light
			if move.y < 0.0: want *= 0.8
			if limping(): want *= 0.55
			stamina = minf(stamina + dt * 27.0 * st.regen * light, 100.0)
		"dash":
			want = dash_dir * 12.5 * lerpf(1.0, st.speed, 0.6)
			dash_t -= dt
			if dash_t <= 0.0: state = "free"
		"attack", "grab":
			if lunge > 0.0:
				var gap := dist() - 3.25
				want = global_basis.z * clampf(gap / 0.11, 0.0, 13.0)
				lunge -= dt * 6.5
			if not busy:
				state = "free"
				trail.on = false
				_wind_down()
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
	charge = move_toward(charge, 1.0 if _winding else 0.0, dt * (3.0 if _winding else 8.0))
	_brace = move_toward(_brace, 0.0, dt * (2.2 if _brace_hard > 1.0 else 3.2))
	gush = maxf(gush - dt, 0.0)
	if _hot > 0.0:
		_hot = move_toward(_hot, 0.0, dt / _hot_sec)
		_m_hot.albedo_color.a = _hot * 0.9
		if _hot <= 0.0:
			_overlay(_hot_nodes, null)
			_hot_nodes = []
	if _winding: _m_wind.albedo_color.a = charge * (0.5 if heavy else 0.35) * (0.5 if near_cam else 1.0)
	_reach_for_contact()
	super(dt)
	if not foe: return
	m_glow.emission_energy_multiplier += charge * (9.0 if heavy else 3.0)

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
		var rate := 13.0
		if _brace > 0.0: # 막은 팔이 몸 쪽으로 밀리고 무릎을 굽혀 버틴다
			var b := smoothstep(0.0, 0.6, _brace) * _brace_hard
			var other := "l" if _brace_arm == "r" else "r"
			if _brace > 0.5: rate = 34.0
			t.hips += Vector3(-_brace_dir.x * 0.16, -0.26, -0.28) * b
			t.cr += Vector3(0.22, -_brace_dir.x * 0.22, _brace_dir.x * 0.12) * b
			t.head += Vector3(0.22, 0, 0) * b
			t[_brace_arm] += Vector3(-_brace_dir.x * 0.18, 0.12 - _brace_dir.y * 0.15, -0.30) * b
			if has_arm(other) and not (club and club_hand == other): t[other] = t[other].lerp(t[_brace_arm] + Vector3(0.35 if other == "l" else -0.35, -0.3, -0.15), 0.6)
		for k in cur: cur[k] = cur[k].lerp(t[k], 1.0 - exp(-dt * rate))
	if _rattle > 0.0:
		if Engine.time_scale < 0.1:
			var ms := Time.get_ticks_msec()
			cur.hips += Vector3(sin(ms * 0.19), cos(ms * 0.23) * 0.5, sin(ms * 0.17)) * 0.075 * _rattle
		else: _rattle = move_toward(_rattle, 0.0, dt * 12.0)
	# 망가진 팔은 떨린다
	for n in ["l", "r"]:
		if has_arm(n) and ratio("arm_" + n) <= TEAR_AT: cur[n] += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.018
	if limping() and state == "free" and vel.length() > 0.5: cur.hips.y -= absf(sin(_time * 5.0)) * 0.12
	if _swept and Engine.time_scale >= 0.1:
		var n: String = _swept.leg
		_foot[n] += _swept.by
		_from_f[n] = _foot[n]
		_to_f[n] = _foot[n]
		_swept = {}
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
	trail.feed(tip, tip.lerp(tail, 0.85 if heavy else 0.45), glow.lerp(Color(1.0, 0.6, 0.2), 0.75 if heavy else 0.15), dt)
	ghost.on = state == "dash"
	ghost.feed(part.head.global_position, part.hips.global_position, glow * 0.35, dt)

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
