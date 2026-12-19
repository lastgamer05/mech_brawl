class_name Hud
extends CanvasLayer

## 색 규칙(효과도 같다): 뜨거운 주황 = 피해, 차가운 흰빛 = 막음, 뼈색 = 평소 UI.
## 검은 테두리나 속을 채운 만화 모양은 쓰지 않는다. 조준경처럼 가는 빛줄기로만 그린다.

const RING := 128.0                  # 방향 원의 반지름
const TELE_SPEED := 190.0            # 예고가 원으로 조여 오는 속도(픽셀/초). 거리가 곧 남은 시간이다
const BONE := Color(0.93, 0.90, 0.82)
const HOT := Color(1.0, 0.50, 0.14)
const HOT_HEAVY := Color(1.0, 0.20, 0.06)
const ICE := Color(0.74, 0.91, 1.0)
const AMBER := Color(1.0, 0.80, 0.25)

var root: Control
var game
var bold: Font
var lines: Control                   # 빛을 더해서 그리는 층
var edge: ShaderMaterial
var white: ColorRect
var noise: ColorRect
var msg: Label
var sub: Label
var help: Label                      # 예전 조작 설명. 지금은 SelectView가 대신하므로 보이지 않는다
var select: SelectView
var _msg_t := 0.0
var show_ring := true
var warn := 0.0
var lag := [100.0, 100.0]
var _clock := 0.0
var _edge_power := 0.0
var _jolt := [0.0, 0.0]              # 맞으면 체력 막대가 덜컥 흔들린다
var _glitch := 0.0                   # 강하게 맞으면 내 화면이 잠깐 지직거린다
var _lock := 0.0                     # 막은 순간 방향 표시가 번쩍인다
var _pts := PackedVector2Array()     # 막대와 인형은 조각이 많아서 삼각형으로 모아 한 번에 그린다
var _cols := PackedColorArray()
var _idx := PackedInt32Array()
var _tag := {}                       # 충격 지점에 잠깐 뜨는 짧은 글자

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
	var er := ColorRect.new()
	er.set_anchors_preset(Control.PRESET_FULL_RECT)
	er.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge = ShaderMaterial.new()
	edge.shader = load("res://shaders/hud_edge.gdshader")
	er.material = edge
	er.name = "Edge"
	add_child(er)
	lines = Control.new()
	lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	lines.material = add
	lines.draw.connect(_draw_lines)
	add_child(lines)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.draw.connect(_draw)
	add_child(root)
	msg = _label(58, 0.13)
	sub = _label(21, 0.245)
	help = _label(21, 0.40)
	help.visible = false
	select = SelectView.new(self)
	add_child(select)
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
	l.add_theme_color_override("font_outline_color", Color(0.01, 0.015, 0.025, 0.7))
	l.add_theme_constant_override("outline_size", 6)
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
	_edge_power = move_toward(_edge_power, 0.0, dt * 2.6)
	edge.set_shader_parameter("power", _edge_power)
	get_node("Edge").visible = _edge_power > 0.0
	_lock = move_toward(_lock, 0.0, dt * 3.2)
	if _tag:
		_tag.t += dt
		if _tag.t > _tag.sec: _tag = {}
	white.color.a = move_toward(white.color.a, 0.0, dt * 5.0)
	_msg_t -= dt
	if _msg_t <= 0.0: msg.text = ""; sub.text = ""
	_glitch -= dt
	noise.visible = (game.me.gone.has("head") or (_glitch > 0.0 and Engine.time_scale >= 0.1)) and not game.over
	var f := [game.me, game.foe]
	for i in 2:
		lag[i] = move_toward(lag[i], f[i].core, dt * 30.0)
		_jolt[i] = move_toward(_jolt[i], 0.0, dt * 3.5)
	select.tick(dt)
	root.queue_redraw()
	lines.queue_redraw()

func _center() -> Vector2: return _screen(game.foe.global_position + Vector3(0, 3.0, 0))
func _screen(at: Vector3) -> Vector2: return game.cam.unproject_position(at) * (root.size / Vector2(get_viewport().get_visible_rect().size))

func _draw() -> void:
	var w := root.size.x
	var h := root.size.y
	_side(game.me, 34.0, 1.0, 0, Color(0.98, 0.52, 0.18))
	_side(game.foe, w - 34.0, -1.0, 1, Color(0.84, 0.86, 0.36))
	_flush()
	if not game.started or game.over: return
	var me: Fighter = game.me
	var foe: Fighter = game.foe
	var c := _center()
	if _tag:
		var u: float = _tag.t / _tag.sec
		var pop := 1.0 + 0.6 * exp(-u * 16.0)
		_text(_screen(_tag.at) + Vector2(0, -_tag.up - 18 * u), _tag.text, int(_tag.size * pop), Color(_tag.col, 1.0 - smoothstep(0.6, 1.0, u)))
	var z := Fighter.zone(Fighter.mirror(me.aim))
	if show_ring and me.state == "free" and foe.exposed(z) and not foe.state in ["held", "attack", "grab"]: # 지금 겨눈 부위를 뜯을 수 있다
		_text(c + _out(me.aim) * (RING + 46) + Vector2(0, 8), "E 뜯기", 22, AMBER)
	if foe.state == "grab" and foe.time_to(["grab"]) >= 0.0:
		_text(c + Vector2(0, -RING - 40), "잡기", 30, AMBER)
		_text(c + Vector2(0, -RING - 16), "스페이스로 피하기", 18, BONE)
	elif foe.state == "attack" and me.state == "free" and foe.time_to(["strike"]) >= 0.0:
		var inc := Fighter.mirror(foe.swing_aim)
		if Fighter.diff(me.aim, inc) <= Fighter.GUARD_WIDTH and me.guard_arm(inc) == "": _text(c + _out(inc) * (RING - 44) + Vector2(0, 8), "막을 팔 없음", 18, HOT)
	if me.state == "wrench" or me.state == "held":
		var v := clampf(me.wrench if me.state == "wrench" else foe.wrench, 0.0, 1.0)
		var p := Vector2(w * 0.5, h * 0.74)
		_cells(Vector2(p.x - 190, p.y), 1.0, 380, 14, v, AMBER if me.state == "wrench" else HOT_HEAVY, 19)
		_flush()
		_text(p + Vector2(0, -16), "마우스를 바깥으로 확 당겨!" if me.state == "wrench" else "마우스를 마구 흔들어 버텨!", 24, BONE)
	if me.club == null and me.state == "free" and game.nearest_arm(me.global_position, 2.6): _text(Vector2(w * 0.5, h * 0.80), "F 팔 줍기", 22, BONE)
	elif me.club: _text(Vector2(w * 0.5, h * 0.93), "팔 몽둥이  남은 횟수 %d   F 던지기" % me.club.uses, 18, BONE)

# ---------------------------------------------------------------- 조준경
func _draw_lines() -> void:
	if not game.started or game.over: return
	var me: Fighter = game.me
	var foe: Fighter = game.foe
	var c := _center()
	if show_ring:
		lines.draw_arc(c, RING, 0, TAU, 72, Color(BONE, 0.10), 1.5, true)
		# 내 방향: 이쪽을 막고, 이쪽을 때린다. 양 끝이 꺾인 괄호 하나
		var can := me.guard_arm(me.aim) != ""
		var col := BONE.lerp(ICE, _lock)
		var a := 0.95 if can else 0.28
		var half := Fighter.GUARD_WIDTH
		_beam(c, RING, me.aim, half, Color(col, a), 2.5 + 5.0 * _lock)
		for k in [-half, half]: _ray(c, me.aim + k, RING - 11.0, RING + 1.0, Color(col, a), 2.5)
		_ray(c, me.aim, RING - 6.0, RING + 13.0, Color(col, a), 3.5)
		for k in [-30.0, -15.0, 15.0, 30.0]: _ray(c, me.aim + k, RING - 5.0, RING, Color(col, a * 0.5), 1.5)
	_telegraph(c, me, foe)

# ---------------------------------------------------------------- 공격 예고
func _telegraph(c: Vector2, me: Fighter, foe: Fighter) -> void:
	if foe.state == "grab":
		var left := foe.time_to(["grab"])
		if left >= 0.0: _draw_grab(c, left)
		return
	if foe.state != "attack": return
	var left := foe.time_to(["strike", "throw"])
	if left < 0.0: return
	if me.gone.has("head") and int(_clock / 0.09) % 3 != 0: return # 머리를 잃으면 예고가 깜빡인다
	var throwing := foe.time_to(["throw"]) >= 0.0
	# 던지기는 놓는 순간의 조준으로 날아오고, 막는 쪽에는 강공격으로 친다
	var inc := Fighter.mirror(foe.aim if throwing else foe.swing_aim)
	_draw_attack(c, inc, left, foe.heavy or throwing, me.guard_arm(inc) != "", foe.heavy and not throwing and me.arms() > 0)

## 들어오는 방향에서 달아오른 호가 원으로 조여 온다. 원에 닿는 순간 맞는다.
## 약공격은 좁은 호 하나, 강공격은 넓고 굵은 호 세 겹. 막을 수 있으면 차갑게 식고 원에 빗장이 걸린다.
func _draw_attack(c: Vector2, inc: float, left: float, strong: bool, blocked: bool, parry: bool) -> void:
	var col := ICE if blocked else (HOT_HEAVY if strong else HOT)
	var half := 36.0 if strong else 21.0
	var r := RING + 6.0 + left * TELE_SPEED
	if parry: # 받아치는 선: 호가 이 안에 들어온 동안 우클릭하면 받아친다
		var now := left <= Fighter.PARRY
		if now: col = AMBER
		_beam(c, RING + 6.0 + Fighter.PARRY * TELE_SPEED, inc, half + 6.0, Color(AMBER, 1.0 if now else 0.6), 5.0 if now else 2.0)
	var near := 1.0 - clampf(left / 0.5, 0.0, 1.0)      # 가까울수록 밝다
	_sector(c, inc, half, RING, r, Color(col, 0.10 if blocked else 0.50), Color(col, 0.0 if blocked else 0.14))
	_beam(c, r, inc, half, Color(col, 0.75 + 0.25 * near), 8.0 if strong else 5.0)
	if strong:
		for i in 2: _beam(c, r + 15.0 + i * 13.0, inc, half * (0.72 - i * 0.26), Color(col, 0.8 - i * 0.25), 4.5 - i)
	if blocked: # 빗장: 원 위에 두 줄이 맞물린다
		_beam(c, RING, inc, half, Color(ICE, 0.95), 7.0)
		_beam(c, RING - 10.0, inc, half * 0.7, Color(ICE, 0.8), 3.0)
	else:
		_beam(c, RING, inc, half, Color(col, 0.55 + 0.45 * near), 4.0)
		for k in [-half, half]: _ray(c, inc + k, RING, r, Color(col, 0.45), 1.5)

## 잡기는 방향이 아니라 양옆에서 조여 오는 집게로 보여 준다. 막기로는 못 막는다.
func _draw_grab(c: Vector2, left: float) -> void:
	var r := RING + 10.0 + left * TELE_SPEED * 1.4
	for s in [0.0, 180.0]:
		_beam(c, r, s, 40.0, Color(AMBER, 0.95), 7.0)
		_beam(c, r + 13.0, s, 28.0, Color(AMBER, 0.5), 3.0)
		for k in [-40.0, 0.0, 40.0]: _ray(c, s + k, r - 26.0, r, Color(AMBER, 0.95), 5.0)

# ---------------------------------------------------------------- 판정에 대한 반응
## 막았다: 방향 표시가 차갑게 번쩍인다. 상대가 막았을 때는 충격 지점의 효과와 글자로 충분하다
func block_pop(_angle: float, strong: bool, mine: bool) -> void:
	if mine: _lock = 1.0 if strong else 0.8

## 맞았다: 맞은 쪽 체력 막대가 흔들리고, 내가 맞으면 그 방향 화면 가장자리가 달아오른다
func hit_pop(angle: float, strong: bool, mine: bool) -> void:
	_jolt[0 if mine else 1] = 1.0 if strong else 0.55
	if mine:
		edge.set_shader_parameter("from", _out(angle))
		if strong: _glitch = 0.36   # 앞의 0.18초는 화면이 멈춰 있어 보이지 않는다
		_edge_power = 0.65 if strong else 0.45

func tag(at: Vector3, t: String, col: Color, size := 26, sec := 0.55, up := 46.0) -> void:
	_tag = {at = at, text = t, col = col, size = size, sec = sec, up = up, t = 0.0}

# ---------------------------------------------------------------- 그리기 도구
func _out(a: float) -> Vector2: return Vector2(cos(deg_to_rad(a)), -sin(deg_to_rad(a)))

## 번짐을 흉내 낸 빛줄기 호: 넓고 흐린 줄 위에 가는 밝은 줄
func _beam(c: Vector2, r: float, a: float, half: float, col: Color, width: float) -> void:
	var from := deg_to_rad(-a - half)
	var to := deg_to_rad(-a + half)
	lines.draw_arc(c, r, from, to, 16, Color(col, col.a * 0.16), width * 3.6)
	lines.draw_arc(c, r, from, to, 28, col, width, true)

func _ray(c: Vector2, a: float, r0: float, r1: float, col: Color, width: float) -> void:
	var d := _out(a)
	lines.draw_line(c + d * r0, c + d * r1, col, width, true)

func _sector(c: Vector2, a: float, half: float, r0: float, r1: float, inner: Color, outer: Color) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	if r1 - r0 < 2.0: return
	for i in 13:
		pts.append(c + _out(a + lerpf(-half, half, i / 12.0)) * r0); cols.append(inner)
	for i in 13:
		pts.append(c + _out(a + lerpf(half, -half, i / 12.0)) * r1); cols.append(outer)
	lines.draw_polygon(pts, cols)

func _text(p: Vector2, t: String, s: int, c: Color) -> void:
	var o := p - Vector2(200, 0)
	root.draw_string_outline(bold, o, t, HORIZONTAL_ALIGNMENT_CENTER, 400, s, 5, Color(0.01, 0.015, 0.025, 0.6 * c.a))
	root.draw_string(bold, o, t, HORIZONTAL_ALIGNMENT_CENTER, 400, s, c)

## 로봇 장갑처럼 비스듬히 잘린 칸으로 나눈 막대. x는 바깥쪽 끝, d는 뻗는 방향
func _cells(p: Vector2, d: float, w: float, h: float, r: float, col: Color, n: int, back := true) -> void:
	var gap := 3.0
	var cw := (w - gap * (n - 1)) / n
	var lean := h * 0.45 * d
	for i in n:
		var x := i * (cw + gap)
		var fill := clampf((r * w - x) / cw, 0.0, 1.0)
		if back: _slab(p + Vector2(x * d, 0), d * cw, h, lean, Color(0.03, 0.04, 0.055, 0.72))
		if fill > 0.02: _slab(p + Vector2(x * d, 0), d * cw * fill, h, lean, col)

func _slab(p: Vector2, w: float, h: float, lean: float, col: Color) -> void:
	_push([p, p + Vector2(w, 0), p + Vector2(w - lean, h), p + Vector2(-lean, h)], Vector2.ZERO, col)

func _push(pts: Array, o: Vector2, col: Color) -> void: # 볼록한 조각 하나를 모아 둔다
	var first := _pts.size()
	for q in pts:
		_pts.append(o + q)
		_cols.append(col)
	for i in range(1, pts.size() - 1): _idx.append_array([first, first + i, first + i + 1])

func _flush() -> void:
	if _idx.size(): RenderingServer.canvas_item_add_triangle_array(root.get_canvas_item(), _idx, _pts, _cols)
	_pts.clear(); _cols.clear(); _idx.clear()

func _side(f: Fighter, x: float, d: float, i: int, col: Color) -> void:
	var bw := minf(root.size.x * 0.33, 440.0)
	var j: float = _jolt[i]
	var at := Vector2(x + d * 8.0 + sin(_clock * 90.0) * 7.0 * j, 26.0 + cos(_clock * 71.0) * 5.0 * j)
	_cells(at, d, bw, 18, lag[i] / 100.0, Color(1.0, 0.95, 0.85), 10)
	_cells(at, d, bw, 18, f.core / 100.0, col.lerp(Color(1.0, 0.95, 0.9), j * 0.8), 10, false)
	_cells(at + Vector2(-d * 9.0, 23), d, bw * 0.62, 5, f.stamina / 100.0, Color(BONE, 0.85) if f.stamina > 25 else HOT_HEAVY, 1)
	var kind: String = Kinds.of(f.kind).name # 체력 막대 안쪽 끝 아래에 작게
	var px := int(15 * clampf(root.size.y / 850.0, 1.0, 1.6))
	var tw := bold.get_string_size(kind, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if game.started: root.draw_string(bold, Vector2(x + d * bw - (tw if d > 0.0 else 0.0), 47.0 + px), kind, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(BONE, 0.85))
	# 부위 상태 인형. 내 것은 뒷모습, 상대는 마주 본 모습이라 화면의 좌우와 같다
	var o := Vector2(x + d * 44.0, 70)
	var fl := 1.0 if i == 0 else -1.0
	_piece(o, [Vector2(-7, 0), Vector2(7, 0), Vector2(9, 11), Vector2(4, 15), Vector2(-4, 15), Vector2(-9, 11)], f, "head")
	_fill(o, [Vector2(-19, 19), Vector2(19, 19), Vector2(16, 37), Vector2(9, 52), Vector2(-9, 52), Vector2(-16, 37)], col.darkened(0.25).lerp(Color(0.25, 0.05, 0.03), 1.0 - f.core / 100.0))
	for s in [1.0, -1.0]:
		var n := "r" if s == fl else "l"
		_piece(o, [Vector2(22 * s, 18), Vector2(33 * s, 22), Vector2(36 * s, 50), Vector2(33 * s, 62), Vector2(26 * s, 62), Vector2(24 * s, 40)], f, "arm_" + n)
		_piece(o, [Vector2(2 * s, 56), Vector2(12 * s, 56), Vector2(16 * s, 78), Vector2(18 * s, 95), Vector2(7 * s, 95), Vector2(6 * s, 78)], f, "leg_" + n)

func _fill(o: Vector2, pts: Array, col: Color, line := false) -> void:
	if not line:
		_push(pts, o, col)
		return
	var q := PackedVector2Array()
	for p in pts: q.append(o + p)
	q.append(q[0])
	root.draw_polyline(q, col, 1.5, true)

func _piece(o: Vector2, pts: Array, f: Fighter, k: String) -> void:
	var r := f.ratio(k)
	if f.gone.has(k):
		_fill(o, pts, Color(HOT_HEAVY, 0.7), true)
		return
	var c := Color(0.62, 0.68, 0.74).lerp(HOT, clampf((1.0 - r) / 0.55, 0, 1))
	if r <= Fighter.TEAR_AT: c = HOT_HEAVY.lerp(AMBER, 0.5 + 0.5 * sin(_clock * 14.0))
	_fill(o, pts, c)
