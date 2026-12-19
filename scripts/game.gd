extends Node3D
## 조작, 판정, 카메라

const LIGHT := {part = 20.0, core = 5.0}
const HEAVY := {part = 36.0, core = 9.0}
const PART_NAME := {head = "머리", arm_l = "왼팔", arm_r = "오른팔", leg_l = "왼다리", leg_r = "오른다리"}

var me: Fighter
var foe: Fighter
var brain: Brain
var auto: Brain                 # 자동 시연용(평소에는 없음)
var fx: Fx
var hud: Hud
var cam: Camera3D
static var my_kind := "std"     # 다시 하기(R)를 해도 고른 유형이 남는다
var started := false
var over := false
var aim_v := Vector2(0, 60)     # 마우스를 쌓아 만든 방향
var cam_at := Vector3.ZERO
var cam_to := Vector3.ZERO
var arms_on_floor: Array[TornPart] = []
var _creak := 0.0
var _zoom := 0.0
var _t := 0.0

func _ready() -> void:
	randomize()
	var arena := Arena.new()
	add_child(arena)
	brain = Brain.new()
	brain.game = self
	_line_up(my_kind, Kinds.ORDER.pick_random())
	cam = Camera3D.new()
	add_child(cam)
	fx = Fx.new()
	fx.cam = cam
	fx.arena = arena
	add_child(fx)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	_camera(1.0, true)
	if "--demo" in OS.get_cmdline_user_args(): _demo()

## 두 로봇을 새로 세운다. 시작하기 전에만 부른다
func _line_up(mine: String, theirs: String) -> void:
	for f in [me, foe]: if f: f.free()
	me = _make(mine, Vector3(0, 0, -3.2), 0.0, Color(0.66, 0.25, 0.04), Color(0.72, 0.68, 0.58), Color(0.25, 0.95, 0.80))
	foe = _make(theirs, Vector3(0, 0, 3.2), PI, Color(0.13, 0.14, 0.165), Color(0.72, 0.74, 0.08), Color(1.0, 0.16, 0.10))
	me.foe = foe
	me.near_cam = true
	foe.foe = me
	brain.me = foe

## 시작 화면에서 내 유형을 고른다
func pick(k: String) -> void:
	if started or k == my_kind: return
	my_kind = k
	_line_up(k, foe.kind)

func _make(kind: String, at: Vector3, yaw: float, a: Color, b: Color, g: Color) -> Fighter:
	var f := Fighter.new()
	f.kind = kind
	f.paint_main = a
	f.paint_sub = b
	f.glow = g
	f.position = at
	f.rotation.y = yaw
	add_child(f)
	f.struck.connect(_on_strike)
	f.grabbed.connect(_on_grab)
	f.stepped.connect(func(who, p):
		_feel("step", [who.kind, p, who == me])
		if who.state == "dash": fx.smoke(p, 5))
	f.dashed.connect(func(who): _feel("dash", [who.kind, who.global_position, who.dash_dir]))
	return f

func _feel(what: String, args: Array) -> void: # 유형마다 다른 무게감
	if fx and fx.has_method(what): fx.callv(what, args)

func begin() -> void:
	started = true
	hud.say("시작", "", Color.WHITE, 0.8)

# ---------------------------------------------------------------- 입력
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and not started:
		var i := Kinds.ORDER.find(my_kind)
		match e.physical_keycode:
			KEY_1, KEY_2, KEY_3: pick(Kinds.ORDER[e.physical_keycode - KEY_1])
			KEY_A, KEY_LEFT: pick(Kinds.ORDER[posmod(i - 1, 3)])
			KEY_D, KEY_RIGHT: pick(Kinds.ORDER[posmod(i + 1, 3)])
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_R:
				Engine.time_scale = 1.0
				get_tree().reload_current_scene()
			KEY_H: hud.show_ring = not hud.show_ring
			KEY_SPACE: if started: me.dash(_wasd())
			KEY_E: if started: me.grab()
			KEY_F: if started: _use()
	if e is InputEventMouseButton and e.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			if not started: begin()
			return
		if me.state == "wrench": me.wrench += 0.05 * me.grip
		elif e.button_index == MOUSE_BUTTON_LEFT: me.attack(false)
		elif e.button_index == MOUSE_BUTTON_RIGHT: me.attack(true)
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if me.state == "wrench":
			var out := Vector2(cos(deg_to_rad(me.swing_aim)), -sin(deg_to_rad(me.swing_aim)))
			me.wrench += maxf(e.relative.dot(out), 0.0) / 1100.0 * me.grip
		elif me.state == "held":
			foe.wrench = maxf(foe.wrench - e.relative.length() / 3200.0, 0.0)
		else:
			aim_v = (aim_v + Vector2(e.relative.x, -e.relative.y)).limit_length(90.0)
			if aim_v.length() > 12.0: me.aim = rad_to_deg(aim_v.angle())

func _wasd() -> Vector2:
	return Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))

func _use() -> void:
	if me.club: me.throw_club()
	else:
		var t := nearest_arm(me.global_position, 2.6)
		if t and me.pick_up(t):
			arms_on_floor.erase(t)
			fx.sound("servo", 1.3, -6)

func nearest_arm(at: Vector3, within: float) -> TornPart:
	var best: TornPart = null
	for t in arms_on_floor:
		if t.holder or not t.resting: continue
		var d := Vector2(t.global_position.x - at.x, t.global_position.z - at.z).length()
		if d < within:
			within = d
			best = t
	return best

# ---------------------------------------------------------------- 판정
func _on_strike(a: Fighter) -> void:
	var d := a.foe
	if a.club and not a.trail.on: # 던지기
		var dir: Vector3 = (d.anchor("core") - a.part["fist_" + a.club_hand].global_position).normalized()
		var t := a.drop_club(dir * 19.0 + Vector3(0, 1.2, 0))
		t.thrown_by = a
		arms_on_floor.append(t)
		fx.sound("whoosh", 0.7, 2)
		return
	_feel("swing", [a.kind, a.heavy])
	if d.state == "ko": return
	if a.dist() > a.reach():
		a.whiff()
		return
	if d.state == "dash":
		a.whiff()
		d.ghost.miss()           # 피한 몸의 잔상이 하얗게 남는다
		hud.say("회피!" if d == me else "피했다", "", Color(0.7, 0.9, 1.0), 0.5)
		return
	var v: Dictionary = (HEAVY if a.heavy else LIGHT).duplicate()
	for k in v: v[k] *= a.st.power
	if a.club:
		v.part *= 1.5; v.core *= 1.6
		a.club.uses -= 1
	if a._kick != "" and a.ratio("leg_" + a._kick) <= 0.0: v.part *= 0.5
	land(a, d, a.swing_aim, v, a.heavy)
	if a.club and a.club.uses <= 0:
		var c := a.club
		fx.debris(c.global_position, Vector3.UP, d.m_main, 10)
		fx.sound("break", 1.3, -3)
		a.club = null
		c.queue_free()

func land(a: Fighter, d: Fighter, aim: float, v: Dictionary, strong: bool) -> void:
	var inc := Fighter.mirror(aim)
	var z := Fighter.zone(inc)
	var dir := a.global_basis.z
	if strong and a.state == "attack" and a._at_strike and d.parrying(inc):
		_parry(a, d, inc)
		return
	var arm := d.guard_arm(inc)
	var seen := inc if d == me else aim     # 내 화면에서 본 각도
	if arm != "":
		# 막았다. 하지만 막은 팔은 조금씩 망가진다
		d.flash_part("arm_" + arm, Fx.ICE, 0.16)
		_harm(d, "arm_" + arm, v.part * (0.45 if strong else 0.30), 0.0)
		d.knock += dir * (5.0 if strong else 2.5) / d.st.weight
		if d.state != "ko": d.brace(arm, inc, strong)
		if not strong: a.bounce(0.28, 2.0)
		else: a.rebound()
		var side := Fighter._dir(inc)
		var out := (d.global_basis * Vector3(side.x * 0.9, side.y * 0.6, 1.0)).normalized()
		fx.sound("clang", 0.82 if strong else 1.12, 2 if strong else -2)
		var at_block := d.global_position + d.global_basis * Vector3(side.x * 0.95, 3.35 + side.y * 0.95, 1.55)
		fx.block(at_block, out, strong)
		hud.tag(at_block, "막았다" if d == me else "막혔다", Hud.ICE, 34 if strong else 28, 0.6, 185.0 if strong else 140.0)
		fx.hitstop(0.09 if strong else 0.06)
		fx.shake(0.35 if strong else 0.18)
		_pop("block_pop", [seen, strong, d == me])
		return
	var missing := d.gone.has(z)
	var at := d.anchor("core" if missing and not z.begins_with("leg") else z)
	if missing: v.core *= 2.0    # 부위가 없으면 속살을 맞는다
	var travel := _travel(d, inc)
	d.hurt(inc, 0.52 if strong else 0.30, 7.5 if strong else 4.0, 1.6 if strong else 1.0)
	d.flash_part("core" if missing else z, Color(1.0, 0.93, 0.75), 0.16 if strong else 0.09)
	fx.sound("hit", 0.85 if strong else 1.15, 2 if strong else 0)
	fx.sound("boom", 0.85 if strong else 1.25, 4 if strong else -3)
	fx.hit(at, travel, 1 if strong else 0)
	_feel("strike", [a.kind, at, travel, strong])
	fx.hitstop(0.18 if strong else 0.10)
	fx.shake(0.85 if strong else 0.45)
	fx.punch = 9.0 if strong else 3.5
	fx.kick = travel * (0.45 if strong else 0.15)
	fx.debris(at, travel, d.m_main, 7 if strong else 2)
	_pop("hit_pop", [seen, strong, d == me])
	_harm(d, "" if missing else z, v.part, v.core)

## 강공격을 받아쳤다. 피해는 없지만 휘두른 팔이 열려 바로 뜯을 수 있다.
func _parry(a: Fighter, d: Fighter, inc: float) -> void:
	var side := Fighter._dir(inc)
	var at := d.global_position + d.global_basis * Vector3(side.x * 0.95, 3.35 + side.y * 0.95, 1.55)
	var out := (d.global_basis * Vector3(side.x * 0.9, side.y * 0.6, 1.0)).normalized()
	d.deflect(inc)
	a.parried()
	if a.open_part != "": a.flash_part(a.open_part, Hud.AMBER, Fighter.OPEN_TIME)
	fx.sound("clang", 0.62, 5)
	fx.sound("boom", 1.5, -2)
	fx.block(at, out, true)
	fx.ring(at, out, Hud.AMBER, 3.4, 0.35)
	fx.sparks(at, out, Color(1.0, 0.85, 0.5), 22, 15.0)
	fx.hitstop(0.16)
	fx.shake(0.5)
	fx.punch = 6.0
	if d == me: hud.say("받아쳤다!", "E  팔 뜯기" if a.open_part != "" else "", Hud.AMBER, 0.9)
	else: hud.say("받아쳐졌다", "", Hud.ICE, 0.8)
	_pop("block_pop", [inc if d == me else Fighter.mirror(inc), true, d == me])

## 주먹이 지나가는 방향. 때린 쪽의 반대로, 조금은 뒤로
func _travel(d: Fighter, inc: float) -> Vector3:
	var s := Fighter._dir(inc)
	return (d.global_basis * Vector3(-s.x, -s.y * 0.8, -0.45)).normalized()

func _pop(what: String, args: Array) -> void: # UI 쪽 표시는 있으면 부른다
	if hud.has_method(what): hud.callv(what, args)

func _harm(d: Fighter, p: String, amount: float, core: float) -> void:
	amount /= d.st.tough
	core /= d.st.tough
	d.core = maxf(d.core - core, 0.0)
	if p != "" and not d.gone.has(p):
		var could := d.tearable(p)
		d.hp[p] = maxf(d.hp[p] - amount, 0.0)
		if d.tearable(p) and not could and d.hp[p] > 0.0: # 이제 뜯을 수 있다. 이 게임의 핵심이라 꼭 알려준다
			hud.tag(d.anchor(p), ("내 " if d == me else "") + PART_NAME[p] + (" 위험" if d == me else " 뜯을 수 있다"), Hud.AMBER, 26, 1.1)
		if d.hp[p] <= 0.0: _break_off(d, p)
	d.show_harm()
	if d.core <= 0.0: _finish(d)

func _break_off(d: Fighter, p: String) -> void: # 너무 맞아서 저절로 떨어진다. 바닥에 남으니 아무나 주울 수 있다
	var at := d.anchor(p)
	var gt: Transform3D = d.part["head" if p == "head" else ("pauldron_" + p.right(1))].global_transform
	var held := d.club
	var t := d.lose(p)
	_dropped(d, held)
	if t: _spill(t, gt, d.global_basis * Vector3(randf_range(-2, 2), 5, -2.5))
	fx.sound("break", 1.0, 2)
	fx.sparks(at, Vector3.UP, Color(1.0, 0.6, 0.2), 26, 12.0)
	fx.smoke(at, 6)
	fx.hitstop(0.15)
	var whose := "내 " if d == me else "상대 "
	var label: String = PART_NAME[p]
	hud.say(whose + label + (" 고장!" if p.begins_with("leg") else " 떨어짐!"), "느려지고 대시를 못 한다" if p.begins_with("leg") else "", Color(1.0, 0.6, 0.2), 1.2)

func _dropped(d: Fighter, held: TornPart) -> void: # 팔이 떨어지며 놓친 무기도 다시 주울 수 있어야 한다
	if held and d.club == null: arms_on_floor.append(held)

func _spill(t: TornPart, gt: Transform3D, v: Vector3) -> void:
	add_child(t)
	t.launch(gt, v)
	if t.is_arm: arms_on_floor.append(t)

func _on_grab(a: Fighter) -> void:
	var d := a.foe
	if a.dist() > 4.0 or d.state in ["dash", "ko", "attack", "held"]: return
	var inc := Fighter.mirror(a.swing_aim)
	var z := Fighter.zone(inc)
	if d.open_part != "": # 받아쳐서 열린 팔은 어느 쪽을 겨눠도 잡힌다
		z = d.open_part
		a.swing_aim = Fighter.mirror(Fighter.ZONES[z])
	if d.exposed(z):
		a.grip = (1.0 if d.tearable(z) else Fighter.FRESH_GRIP) * a.st.grip
		d.open_part = ""
		d._end_action()
		a.stop_seq()
		a.state = "wrench"
		a.wrench_part = z
		a.wrench = 0.0
		a.wrench_t = 2.0
		d.state = "held"
		fx.sound("block", 0.7)
		return
	# 멀쩡한 부위면 방어를 풀고 밀쳐낸다
	d.hurt(inc, 0.75, 5.0)
	fx.sound("block", 0.65)
	d.flash_part("core", Color(0.98, 0.78, 0.22), 0.14)
	fx.ring(d.anchor("core"), a.global_basis.z, Color(0.98, 0.78, 0.22), 1.3, 0.25)
	fx.sparks(d.anchor("core"), a.global_basis.z, Color(1, 0.8, 0.4), 12, 9.0)
	fx.hitstop(0.08)
	fx.shake(0.4)
	hud.say("방어 풀림!", "", Color(0.98, 0.78, 0.22), 0.6)
	_harm(d, "" if d.gone.has(z) else z, 10.0, 2.0)

func _wrench_tick(a: Fighter, dt: float) -> void:
	if a.state != "wrench": return
	var d := a.foe
	var by_hand := a == me and auto == null
	a.wrench += dt * (-0.10 if by_hand else 0.72 * a.grip)
	a.wrench = maxf(a.wrench, 0.0)
	a.wrench_t -= dt
	# 바짝 붙는다
	var gap := a.dist() - 3.2
	a.position += a.global_basis.z * gap * minf(dt * 8.0, 1.0)
	_creak -= dt
	if _creak <= 0.0:
		_creak = 0.22
		fx.sound("creak", 0.8 + a.wrench * 0.7, -3)
		fx.sparks(d.anchor(a.wrench_part), Vector3.UP, Color(1.0, 0.8, 0.4), 4 + int(a.wrench * 12), 7.0, true)
		fx.shake(0.12 + a.wrench * 0.2)
	if a.wrench >= 1.0: _tear(a, d, a.wrench_part)
	elif a.wrench_t <= 0.0:
		a.state = "free"
		d.state = "free"
		a.hurt(a.aim, 0.45, 5.0)
		d.knock += -d.global_basis.z * 3.0
		hud.say("버텼다!" if d == me else "뿌리쳤다", "", Color(0.7, 0.9, 1.0), 0.8)

func _tear(a: Fighter, d: Fighter, p: String) -> void:
	var at := d.anchor(p)
	var gt: Transform3D = d.part["head" if p == "head" else ("pauldron_" + p.right(1))].global_transform
	var dir := a.global_basis.z
	a.state = "free"
	d.state = "free"
	var held := d.club
	var t := d.lose(p)
	_dropped(d, held)
	if p == "head" or a.club: _spill(t, gt, -dir * 2.0 + Vector3(0, 7, 0))
	else: a.take(t)
	d.hurt(Fighter.ZONES[p], 1.0, 9.0, 2.0)
	d.gush = 1.4
	d.flash_part("core", Color(1.0, 0.85, 0.5), 0.12)
	var s := -1.0 if a.club_hand == "r" else 1.0
	a.play_seq([ # 뜯은 걸 치켜든다
		[0.14, "out", Mech.pose({"hips": Vector3(0, 2.2, -0.45), "cr": Vector3(-0.5, 0.6 * s, 0), a.club_hand: Vector3(1.5 * s, 4.1, 0.3)}), ""],
		[0.34, "io", Mech.pose({"hips": Vector3(0, 2.1, -0.3), "cr": Vector3(-0.2, 0.45 * s, 0), a.club_hand: Vector3(1.5 * s, 4.2, 0.5)}), ""]])
	fx.sound("tear", 1.0, 4)
	fx.sound("boom", 0.7, 6)
	var pull := (-dir * 0.4 + d.global_basis * Vector3(Fighter._dir(Fighter.ZONES[p]).x, 0.7, 0)).normalized()
	fx.tear(at, pull, d.glow)
	fx.debris(at, pull * 0.6, d.m_main, 9)
	fx.debris(at, pull * 0.6, d.m_frame, 6)
	fx.smoke(at, 8)
	fx.kick = pull * 0.8
	fx.hitstop(0.24)
	fx.slowmo(0.75)
	fx.shake(1.0)
	fx.punch = 13.0
	hud.flash_white(0.35)
	hud.say("뜯었다!" if a == me else "뜯겼다!", "", Color(1.0, 0.7, 0.15), 1.3)
	_harm(d, "", 0.0, 12.0)

func _finish(d: Fighter) -> void:
	if over: return
	over = true
	d.ko()
	d.impact.connect(func(k): if k == &"thud":
		fx.sound("hit", 0.6, -2); fx.smoke(d.position, 18); fx.shake(0.5))
	fx.slowmo(1.6)
	hud.say("승리" if d == foe else "패배", "R  다시 하기", Color.WHITE, 999.0)

# ---------------------------------------------------------------- 매 프레임
func _process(delta: float) -> void:
	var dt := delta / maxf(Engine.time_scale, 0.001)
	_t += dt
	if started and not over:
		if auto: auto.tick(delta)
		else: me.move = _wasd()
		brain.tick(delta)
		_wrench_tick(me, delta)
		_wrench_tick(foe, delta)
	else:
		me.move = Vector2.ZERO
		foe.move = Vector2.ZERO
	# 서로 겹치지 않게
	var to := foe.position - me.position
	if to.length() < 3.2 and not over:
		var push := to.normalized() * (3.2 - to.length()) * 0.5
		me.position -= push
		foe.position += push
	for t in arms_on_floor.duplicate():
		if not is_instance_valid(t) or t.holder:
			arms_on_floor.erase(t)
			continue
		if t.thrown_by: # 날아가는 팔
			var d: Fighter = t.thrown_by.foe
			if t.global_position.distance_to(d.anchor("core")) < 1.7 and d.state != "dash" and d.state != "ko":
				var by: Fighter = t.thrown_by
				t.thrown_by = null
				t.vel = -t.vel * 0.2 + Vector3(0, 5, 0)
				land(by, d, by.aim, {part = 42.0, core = 11.0}, true)
	_drip(me, delta)
	_drip(foe, delta)
	fx.tick(dt)
	hud.tick(dt)
	_camera(dt)

func _drip(f: Fighter, dt: float) -> void: # 잘린 자리와 망가진 부위에서 튀는 불꽃
	f._drip -= dt
	if f._drip > 0.0: return
	f._drip = 0.12 if f.gush > 0.0 else randf_range(0.25, 0.8)
	for p in f.hp:
		if f.gone.has(p) or f.ratio(p) <= Fighter.TEAR_AT:
			if f.gush <= 0.0 and randf() < 0.5: continue
			var at := f.anchor(p)
			if f.gone.has(p) and p.begins_with("arm"): at = f.part["upper_" + p.right(1)].global_position
			elif p == "head" and f.gone.has(p): at = f.part.head.global_position
			fx.sparks(at, Vector3.UP, Color(1.0, 0.75, 0.35), 8 if f.gush > 0.0 else 4, 8.0 if f.gush > 0.0 else 4.0, true)

func _camera(dt: float, snap := false) -> void:
	var f := foe.position - me.position
	f.y = 0.0
	var gap := f.length()
	f = f.normalized()
	var right := f.cross(Vector3.UP)
	_zoom = lerpf(_zoom, 1.0 if me.state == "wrench" or me.state == "held" or over else 0.0, 1.0 - exp(-dt * 5.0))
	var at := me.position - f * lerpf(3.9, 2.2, _zoom) + right * lerpf(4.9, 5.6, _zoom) + Vector3.UP * lerpf(3.1, 2.7, _zoom)
	var view: Vector3 = me.st.view * (1.0 - _zoom)
	var wide := get_viewport().get_visible_rect().size
	view.x *= clampf((wide.x / wide.y - 1.0) / 0.5, 0.0, 1.0)   # 좁은 창에서는 내 로봇이 화면 밖으로 밀리지 않게
	at += right * view.x + Vector3.UP * view.y - f * view.z
	var to := me.position + f * gap * lerpf(0.68, 0.5, _zoom) + right * lerpf(0.5, 0.0, _zoom) + Vector3.UP * 2.75
	var k := 1.0 if snap else 1.0 - exp(-dt * 7.0)
	cam_at = cam_at.lerp(at, k)
	cam_to = cam_to.lerp(to, k)
	var o := Vector3.ZERO if snap else fx.shake_offset()
	o += Vector3(sin(_t * 0.9), sin(_t * 1.3) * 0.7, 0) * 0.07      # 손으로 들고 찍는 듯한 흔들림
	cam.look_at_from_position(cam_at + o * 0.5 + fx.kick * 0.3, cam_to + o * 0.3 + fx.kick)
	cam.rotate_object_local(Vector3.BACK, o.x * 0.08)
	cam.fov = 56.0 - (0.0 if snap else fx.punch)

# ---------------------------------------------------------------- 자동 시연 (-- --demo)
func _demo() -> void:
	seed(11)
	auto = Brain.new()
	auto.me = me
	auto.game = self
	auto.aggression = 1.7
	auto.read = 0.6
	brain.read = 0.4
	foe.hp.arm_r = 62.0
	begin()
	while not over and _t < 19.0: await get_tree().process_frame
	await get_tree().create_timer(2.0, true, false, true).timeout
	get_tree().quit()
