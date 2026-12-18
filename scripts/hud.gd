class_name Hud
extends CanvasLayer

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
		var r := 128.0
		root.draw_arc(c, r, 0, TAU, 72, Color(1, 1, 1, 0.13), 2.0, true)
		# 내 방향: 이쪽을 막고, 이쪽을 때린다
		var can := me.guard_arm(me.aim) != ""
		_wedge(c, r, me.aim, Fighter.GUARD_WIDTH, Color(0.3, 0.95, 0.82, 0.9) if can else Color(0.6, 0.6, 0.6, 0.45), 6.0)
		var d := Vector2(cos(deg_to_rad(me.aim)), -sin(deg_to_rad(me.aim)))
		root.draw_line(c + d * (r - 16), c + d * (r + 12), Color(1, 1, 1, 0.95), 4.0, true)
		# 지금 겨눈 부위를 뜯을 수 있으면 알려준다
		var z := Fighter.zone(Fighter.mirror(me.aim))
		if foe.tearable(z) and foe.state != "held":
			_text(c + d * (r + 46), "E 뜯기", 22, Color(1.0, 0.75, 0.2))
	if foe.state == "attack" and not foe.has_meta("spent"):
		if not me.gone.has("head") or int(Time.get_ticks_msec() / 90) % 3 == 0:
			_wedge(c, 152.0, Fighter.mirror(foe.swing_aim), 24.0, Color(1.0, 0.18, 0.10, 0.95), 14.0 if foe.heavy else 8.0)
	if foe.state == "grab": _text(c + Vector2(0, -175), "잡기!", 26, Color(1.0, 0.75, 0.2))
	if me.state == "wrench" or me.state == "held":
		var v: float = me.wrench if me.state == "wrench" else foe.wrench
		var p := Vector2(w * 0.5, h * 0.74)
		root.draw_rect(Rect2(p - Vector2(170, 0), Vector2(340, 16)), Color(0, 0, 0, 0.75))
		root.draw_rect(Rect2(p - Vector2(170, 0), Vector2(340 * clampf(v, 0, 1), 16)), Color(1.0, 0.7, 0.15) if me.state == "wrench" else Color(1.0, 0.2, 0.1))
		_text(p + Vector2(0, -14), "마우스를 바깥으로 확 당겨!" if me.state == "wrench" else "마우스를 마구 흔들어 버텨!", 24, Color.WHITE)
	if me.club == null and me.state == "free" and game.nearest_arm(me.global_position, 2.6): _text(Vector2(w * 0.5, h * 0.80), "F 팔 줍기", 22, Color(0.9, 0.92, 0.95))
	elif me.club: _text(Vector2(w * 0.5, h * 0.93), "팔 몽둥이  남은 횟수 %d   F 던지기" % me.club.uses, 18, Color(0.9, 0.92, 0.95))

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
