class_name Hud
extends CanvasLayer

const RING := 128.0                  # 방향 원의 반지름
const TELE_SPEED := 160.0            # 예고 화살이 원으로 다가오는 속도(픽셀/초). 거리가 곧 남은 시간이다
const COL_LIGHT := Color(1.0, 0.74, 0.16)
const COL_HEAVY := Color(1.0, 0.16, 0.10)
const COL_BLOCK := Color(0.35, 1.0, 0.88)
const COL_GRAB := Color(0.93, 0.38, 1.0)
const POP_TIME := 0.38

var root: Control
var game
var bold: Font
var white: ColorRect
var noise: ColorRect
var msg: Label
var sub: Label
var help: Label
var _msg_t := 0.0
var show_ring := true
var warn := 0.0
var lag := [100.0, 100.0]
var _clock := 0.0
var _pops: Array[Dictionary] = []    # 잠깐 떴다 사라지는 막음, 타격 표시

func _ready() -> void:
	if OS.has_feature("web") or "--webfont" in OS.get_cmdline_user_args(): # 브라우저는 시스템 글꼴을 못 읽는다
		bold = load("res://fonts/NotoSansKR-Subset.ttf")
	else:
		var sys := SystemFont.new()
		sys.font_names = PackedStringArray(["Malgun Gothic", "Apple SD Gothic Neo", "Noto Sans CJK KR", "Noto Sans KR"])
		sys.font_weight = 800
		bold = sys
	noise = ColorRect.new() # 머리를 잃으면 화면이 지직거린다
	noise.set_anchors_preset(Control.PRESET_FULL_RECT)
	noise.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/static.gdshader")
	noise.material = m
	noise.visible = false
	add_child(noise)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.draw.connect(_draw)
	add_child(root)
	msg = _label(58, 0.13)
	sub = _label(21, 0.245)
	help = _label(21, 0.40)
	white = ColorRect.new()
	white.color = Color(1, 1, 1, 0)
	white.set_anchors_preset(Control.PRESET_FULL_RECT)
	white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(white)

func _label(size: int, y: float) -> Label:
	var l := Label.new()
	l.anchor_right = 1.0
	l.anchor_top = y
	l.anchor_bottom = y
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", bold)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func say(t: String, s := "", col := Color.WHITE, sec := 1.0) -> void:
	msg.text = t
	sub.text = s
	msg.add_theme_color_override("font_color", col)
	_msg_t = sec

func flash_white(a: float) -> void: white.color.a = a

func tick(dt: float) -> void:
	_clock += dt
	for p in _pops: p.t += dt
	while _pops.size() and _pops[0].t >= POP_TIME: _pops.pop_front()
	white.color.a = move_toward(white.color.a, 0.0, dt * 5.0)
	_msg_t -= dt
	if _msg_t <= 0.0: msg.text = ""; sub.text = ""
	noise.visible = game.me.gone.has("head") and not game.over
	var f := [game.me, game.foe]
	for i in 2: lag[i] = move_toward(lag[i], f[i].core, dt * 30.0)
	root.queue_redraw()

func _draw() -> void:
	var w := root.size.x
	var h := root.size.y
	_side(game.me, 34.0, 1.0, 0, Color(0.96, 0.46, 0.14), h)
	_side(game.foe, w - 34.0, -1.0, 1, Color(0.80, 0.86, 0.20), h)
	if not game.started or game.over: return
	var me: Fighter = game.me
	var foe: Fighter = game.foe
	var c: Vector2 = game.cam.unproject_position(foe.global_position + Vector3(0, 3.0, 0)) * (root.size / Vector2(get_viewport().get_visible_rect().size))
	if show_ring:
		root.draw_arc(c, RING, 0, TAU, 72, Color(1, 1, 1, 0.2), 2.0, true)
		# 내 방향: 이쪽을 막고, 이쪽을 때린다
		var can := me.guard_arm(me.aim) != ""
		_wedge(c, RING, me.aim, Fighter.GUARD_WIDTH, Color(0, 0, 0, 0.45), 12.0)
		_wedge(c, RING, me.aim, Fighter.GUARD_WIDTH, Color(0.3, 0.95, 0.82, 0.9) if can else Color(0.6, 0.6, 0.6, 0.45), 7.0)
		var d := _out(me.aim)
		root.draw_line(c + d * (RING - 16), c + d * (RING + 12), Color(1, 1, 1, 0.95), 4.0, true)
		# 지금 겨눈 부위를 뜯을 수 있으면 알려준다
		var z := Fighter.zone(Fighter.mirror(me.aim))
		if foe.tearable(z) and not foe.state in ["held", "attack", "grab"]:
			_text(c + d * (RING + 46), "E 뜯기", 22, Color(1.0, 0.75, 0.2))
	_telegraph(c, me, foe)
	for p in _pops: _draw_pop(c, p)
	if me.state == "wrench" or me.state == "held":
		var v: float = me.wrench if me.state == "wrench" else foe.wrench
		var p := Vector2(w * 0.5, h * 0.74)
		root.draw_rect(Rect2(p - Vector2(170, 0), Vector2(340, 16)), Color(0, 0, 0, 0.75))
		root.draw_rect(Rect2(p - Vector2(170, 0), Vector2(340 * clampf(v, 0, 1), 16)), Color(1.0, 0.7, 0.15) if me.state == "wrench" else Color(1.0, 0.2, 0.1))
		_text(p + Vector2(0, -14), "마우스를 바깥으로 확 당겨!" if me.state == "wrench" else "마우스를 마구 흔들어 버텨!", 24, Color.WHITE)
	if me.club == null and me.state == "free" and game.nearest_arm(me.global_position, 2.6): _text(Vector2(w * 0.5, h * 0.80), "F 팔 줍기", 22, Color(0.9, 0.92, 0.95))
	elif me.club: _text(Vector2(w * 0.5, h * 0.93), "팔 몽둥이  남은 횟수 %d   F 던지기" % me.club.uses, 18, Color(0.9, 0.92, 0.95))

# ---------------------------------------------------------------- 공격 예고
## 상대 동작에서 타격 순간까지 남은 시간. 이미 때렸거나 때리는 동작이 아니면 -1.
func _time_to(f: Fighter, events: Array) -> float:
	if not f.busy: return -1.0
	var left := maxf(f._dur - f._t, 0.0)
	if f._event in events: return left
	for k in f._seq:
		left += k[0]
		if k[3] in events: return left
	return -1.0

func _telegraph(c: Vector2, me: Fighter, foe: Fighter) -> void:
	if foe.state == "grab":
		var left := _time_to(foe, ["grab"])
		if left >= 0.0: _draw_grab(c, left)
		return
	if foe.state != "attack": return
	var left := _time_to(foe, ["strike", "throw"])
	if left < 0.0: return
	if me.gone.has("head") and int(_clock / 0.09) % 3 != 0: return # 머리를 잃으면 예고가 깜빡인다
	var throwing := _time_to(foe, ["throw"]) >= 0.0
	# 던지기는 놓는 순간의 조준으로 날아오고, 막는 쪽에는 강공격으로 친다
	var inc := Fighter.mirror(foe.aim if throwing else foe.swing_aim)
	_draw_attack(c, inc, left, foe.heavy or throwing, me.guard_arm(inc) != "")
	if me.state == "free" and Fighter.diff(me.aim, inc) <= Fighter.GUARD_WIDTH and me.guard_arm(inc) == "":
		_text(c + _out(inc) * (RING - 44) + Vector2(0, 8), "막을 팔 없음", 20, Color(1.0, 0.6, 0.5))

## 들어오는 방향에서 원으로 날아드는 화살. 끝이 원에 닿는 순간 맞는다.
## 약공격은 작은 화살 하나, 강공격은 큰 화살에 꺾쇠 두 줄. 막을 수 있으면 속이 비고 방패가 선다.
func _draw_attack(c: Vector2, inc: float, left: float, strong: bool, blocked: bool) -> void:
	var base := COL_HEAVY if strong else COL_LIGHT
	var col := COL_BLOCK if blocked else base
	var size := 1.1 if strong else 0.8
	var tip := RING + 10.0 + left * TELE_SPEED
	if not blocked: # 맞을 자리를 원 위에 짚어 준다
		_wedge(c, RING, inc, 22.0 if strong else 13.0, Color(0, 0, 0, 0.6), 20.0 if strong else 14.0)
		_wedge(c, RING, inc, 21.0 if strong else 12.0, col, 13.0 if strong else 8.0)
	# 화살이 지나올 길. 짧아질수록 곧 맞는다
	root.draw_colored_polygon(_shape(c, inc, 0.0, 1.0, [Vector2(RING + 8.0, 9), Vector2(tip + 20.0, 24 * size), Vector2(tip + 20.0, -24 * size), Vector2(RING + 8.0, -9)]), Color(col, 0.38))
	var head := _shape(c, inc, tip, size, [Vector2(0, 0), Vector2(66, 54), Vector2(50, 0), Vector2(66, -54)])
	_plate(head, col, not blocked, 5.0 if strong else 3.5)
	if strong:
		for i in 2:
			var x := tip + 26.0 + i * 24.0
			_plate(_shape(c, inc, x, size, [Vector2(35, 0), Vector2(50, 50 - i * 9), Vector2(64, 50 - i * 9), Vector2(49, 0), Vector2(64, i * 9 - 50), Vector2(50, i * 9 - 50)]), col, not blocked, 4.0)
	if blocked:
		_draw_shield(c, inc, RING, 1.15 if strong else 0.95, 1.0)
		_text(c + _out(inc) * (RING - 48) + Vector2(0, 9), "막는 중", 24, COL_BLOCK)

## 잡기는 방향이 아니라 양옆에서 조여 오는 집게로 보여 준다. 막기로는 못 막는다.
func _draw_grab(c: Vector2, left: float) -> void:
	var r := RING + 14.0 + left * TELE_SPEED * 1.5
	for s in [0.0, 180.0]:
		_wedge(c, r, s, 46.0, Color(0, 0, 0, 0.7), 26.0)
		_wedge(c, r, s, 45.0, COL_GRAB, 18.0)
		for k in [-44.0, -15.0, 15.0, 44.0]: # 안쪽을 향한 이빨
			_plate(_shape(c, s + k, r - 34.0, 1.0, [Vector2(0, 0), Vector2(30, 13), Vector2(30, -13)]), COL_GRAB, true, 3.0)
	_text(c + Vector2(0, -RING - 46), "잡기!", 40, COL_GRAB)
	_text(c + Vector2(0, -RING - 18), "못 막는다  스페이스로 피하기", 22, Color.WHITE)

# ---------------------------------------------------------------- 막음, 타격 표시
## 원 위 angle 방향에 방패가 번쩍인다. angle은 사용자 화면 기준(오른쪽 0, 위 90).
func block_pop(angle: float, strong: bool) -> void:
	_pops.append({block = true, angle = angle, strong = strong, mine = false, t = 0.0})

## 원 위 angle 방향에 타격 자국이 터진다. mine이 true면 내가 맞은 것이다.
func hit_pop(angle: float, strong: bool, mine: bool) -> void:
	_pops.append({block = false, angle = angle, strong = strong, mine = mine, t = 0.0})

func _draw_pop(c: Vector2, p: Dictionary) -> void:
	var u := clampf(p.t / POP_TIME, 0.0, 1.0)
	var grow := 1.0 - pow(1.0 - u, 3.0)
	var fade := 1.0 - u * u
	var big := 1.35 if p.strong else 1.0
	if p.block:
		_draw_shield(c, p.angle, RING + 10.0 * grow, big * (1.0 + 0.35 * grow), fade)
		_wedge(c, RING + 20.0 + 60.0 * grow * big, p.angle, 34.0, Color(COL_BLOCK, fade * 0.8), 8.0 * (1.0 - u) + 1.0)
		return
	var col := Color(1.0, 0.14, 0.08, fade) if p.mine else Color(1.0, 0.93, 0.62, fade)
	var at := c + _out(p.angle) * RING
	var burst := PackedVector2Array()
	for i in 16: # 뾰족한 별
		var r := (58.0 if i % 2 == 0 else 22.0) * big * (0.55 + 0.6 * grow)
		burst.append(at + _out(p.angle + i * 22.5) * r)
	_plate(burst, col, true, 4.0)
	if p.mine: # 내가 맞으면 안쪽으로 파고드는 금을 덧그린다
		_wedge(c, RING - 18.0, p.angle, 40.0, col, 12.0 * (1.0 - u) + 2.0)
		for k in [-24.0, 0.0, 24.0]:
			root.draw_line(c + _out(p.angle + k) * (RING - 26.0), c + _out(p.angle + k) * (RING - 26.0 - 55.0 * grow * big), col, 6.0, true)

# ---------------------------------------------------------------- 그리기 도구
func _out(a: float) -> Vector2: return Vector2(cos(deg_to_rad(a)), -sin(deg_to_rad(a)))

## 원 중심에서 a 방향으로 dist만큼 나간 곳에 도형을 놓는다. 점의 x는 바깥쪽, y는 옆쪽.
func _shape(c: Vector2, a: float, dist: float, scale: float, pts: Array) -> PackedVector2Array:
	var d := _out(a)
	var n := d.orthogonal()
	var out := PackedVector2Array()
	for p in pts: out.append(c + d * (dist + p.x * scale) + n * p.y * scale)
	return out

## 어두운 테두리를 두른 판. filled가 false면 속이 빈 윤곽만 남는다.
func _plate(pts: PackedVector2Array, col: Color, filled: bool, edge: float) -> void:
	var line := pts.duplicate()
	line.append(pts[0])
	line.append(pts[1]) # 이음매가 벌어지지 않게 한 변을 겹친다
	root.draw_polyline(line, Color(0, 0, 0, 0.8 * col.a), edge * 2.0 + 3.0, true)
	if filled:
		root.draw_colored_polygon(pts, col)
		root.draw_polyline(line, Color(col.lerp(Color.WHITE, 0.6), col.a), edge * 0.6, true)
	else:
		root.draw_colored_polygon(pts, Color(0.02, 0.10, 0.10, 0.6 * col.a))
		root.draw_polyline(line, col, edge, true)

func _draw_shield(c: Vector2, a: float, r: float, size: float, alpha: float) -> void:
	var half := 20.0 * size
	_wedge(c, r, a, half + 2.0, Color(0, 0, 0, 0.7 * alpha), 30.0 * size)
	_wedge(c, r, a, half, Color(COL_BLOCK, alpha), 22.0 * size)
	_wedge(c, r + 5.0 * size, a, half - 3.0, Color(1, 1, 1, alpha), 6.0 * size)

func _text(p: Vector2, t: String, s: int, c: Color) -> void:
	var o := p - Vector2(200, 0)
	root.draw_string_outline(bold, o, t, HORIZONTAL_ALIGNMENT_CENTER, 400, s, 8, Color(0, 0, 0, 0.85))
	root.draw_string(bold, o, t, HORIZONTAL_ALIGNMENT_CENTER, 400, s, c)

func _wedge(c: Vector2, r: float, a: float, half: float, col: Color, width: float) -> void:
	root.draw_arc(c, r, deg_to_rad(-a - half), deg_to_rad(-a + half), 24, col, width, true)

func _side(f: Fighter, x: float, d: float, i: int, col: Color, _h: float) -> void:
	var bw := minf(root.size.x * 0.33, 460.0)
	_bar(x, 30, d, bw, 1.0, 20, Color(0.02, 0.025, 0.03, 0.8))
	_bar(x, 30, d, bw, lag[i] / 100.0, 20, Color(1, 0.95, 0.85))
	_bar(x, 30, d, bw, f.core / 100.0, 20, col)
	_bar(x, 55, d, bw * 0.7, 1.0, 6, Color(0.02, 0.025, 0.03, 0.8))
	_bar(x, 55, d, bw * 0.7, f.stamina / 100.0, 6, Color(0.75, 0.85, 0.95) if f.stamina > 25 else Color(1, 0.3, 0.2))
	# 부위 상태 인형. 내 것은 뒷모습, 상대는 마주 본 모습이라 화면의 좌우와 같다
	var o := Vector2(x + d * 46.0, 78)
	var fl := 1.0 if i == 0 else -1.0
	_piece(o + Vector2(-9, 0), Vector2(18, 16), f, "head")
	root.draw_rect(Rect2(o + Vector2(-16, 19), Vector2(32, 36)), col.lerp(Color(0.25, 0.05, 0.03), 1.0 - f.core / 100.0))
	_piece(o + Vector2(26 * fl - 6.5, 19), Vector2(13, 42), f, "arm_r")
	_piece(o + Vector2(-26 * fl - 6.5, 19), Vector2(13, 42), f, "arm_l")
	_piece(o + Vector2(8.5 * fl - 7, 58), Vector2(14, 38), f, "leg_r")
	_piece(o + Vector2(-8.5 * fl - 7, 58), Vector2(14, 38), f, "leg_l")

func _piece(p: Vector2, s: Vector2, f: Fighter, k: String) -> void:
	var r := f.ratio(k)
	if f.gone.has(k):
		root.draw_rect(Rect2(p, s), Color(1.0, 0.25, 0.12, 0.8), false, 1.5)
		return
	var c := Color(0.72, 0.80, 0.84).lerp(Color(1.0, 0.62, 0.12), clampf((1.0 - r) / 0.55, 0, 1))
	if r <= Fighter.TEAR_AT: c = Color(1.0, 0.25, 0.1).lerp(Color(1, 0.7, 0.2), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.014))
	root.draw_rect(Rect2(p, s), c)

func _bar(x: float, y: float, d: float, w: float, r: float, h: float, c: Color) -> void:
	var l := w * clampf(r, 0, 1)
	if l < 1.0: return
	root.draw_rect(Rect2(Vector2(x if d > 0 else x - l, y), Vector2(l, h)), c)
