class_name Brain
extends RefCounted
## 상대 AI. 난이도는 reaction(반응 시간)과 read(읽고 막을 확률)로 조절한다.

var me: Fighter
var game
var reaction := 0.24
var read := 0.55
var aggression := 1.0
var parry := 0.15                    # 강공격을 받아칠 확률
var _think := 0.6
var _saw := 0.0
var _block := false
var _parry := false
var _goal := 90.0
var _side := 1.0
var _wait := 1.0

func tick(dt: float) -> void:
	var foe := me.foe
	if me.state == "ko" or foe.state == "ko":
		me.move = Vector2.ZERO
		return
	# 막기: 상대가 휘두르기 시작하면 조금 뒤에 방향을 따라간다
	if foe.state == "attack":
		if _saw == 0.0:
			_block = randf() < read * (0.6 if me.gone.has("head") else 1.0)
			_parry = foe.heavy and me.arms() > 0 and randf() < parry * (0.6 if me.gone.has("head") else 1.0)
		_saw += dt
		if _saw > reaction and _block: _goal = Fighter.mirror(foe.swing_aim)
	else:
		_saw = 0.0
	me.aim = rad_to_deg(lerp_angle(deg_to_rad(me.aim), deg_to_rad(_goal), 1.0 - exp(-dt * 11.0)))
	if _parry and foe.state == "attack" and me.state == "free":
		var left := foe.time_to(["strike"])
		if left >= 0.0 and left < Fighter.PARRY * 0.6 and me.dist() < foe.reach():
			_parry = false
			me.aim = Fighter.mirror(foe.swing_aim)
			me.attack(true)
			return
	if foe.open_part != "" and foe.state == "stun" and foe.open_t < Fighter.OPEN_TIME - 0.2 and me.state == "free":
		me.grab()
		return
	_think -= dt
	_wait -= dt
	var d := me.dist()
	var want := me.reach() - 0.5
	# 무기를 잃었으면 바닥의 팔을 노린다
	var loot: TornPart = game.nearest_arm(me.global_position, 9.0) if me.club == null and me.arms() > 0 and me.arms() < 2 else null
	if loot:
		var l := me.to_local(loot.global_position)
		me.move = Vector2(-l.x, l.z).normalized()
		if Vector2(l.x, l.z).length() < 2.2: me.pick_up(loot)
	else:
		me.move = Vector2(_side * 0.45, clampf((d - want) * 1.2, -0.8, 1.0))
	if _think > 0.0 or (_parry and foe.state == "attack"): return
	_think = randf_range(0.25, 0.6)
	if randf() < 0.3: _side = -_side
	if me.state != "free": return
	if foe.state == "attack" and foe.heavy and randf() < 0.35:
		me.dash(Vector2(_side, -0.2))
		return
	if _saw == 0.0: _goal = _pick()
	if _wait > 0.0 or d > me.reach() + 0.5 or me.stamina < 25.0: return
	_wait = randf_range(0.5, 1.5) / (aggression * me.st.ai_rush)
	var z := Fighter.zone(Fighter.mirror(_goal))
	if me.diff(me.aim, _goal) > 25.0: me.aim = _goal
	if foe.tearable(z) and d < 4.1 and randf() < 0.85 or foe.guard_arm(Fighter.mirror(_goal)) != "" and randf() < 0.4: me.grab()
	else: me.attack(randf() < me.st.ai_heavy)

func _pick() -> float: # 약해진 부위와 상대가 안 막는 쪽을 좋아한다
	var best := 90.0
	var score := -1.0
	for z in Fighter.ZONES:
		var a := Fighter.mirror(Fighter.ZONES[z] + randf_range(-22, 22))
		var s := randf() + (1.0 - me.foe.ratio(z)) * 0.8 + (0.6 if me.foe.tearable(z) else 0.0)
		if me.foe.diff(me.foe.aim, Fighter.mirror(a)) > 50.0: s += 0.5
		if s > score:
			score = s
			best = a
	return best
