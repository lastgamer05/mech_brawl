class_name SelectView
extends Control
## 시작 화면: 로봇 유형 고르기와 조작 설명. 로봇이 주인공이라 빈 자리(오른쪽과 아래)만 쓴다.
## 입력은 game.gd가 받는다. 고를 때마다 로봇이 새로 만들어지므로 매번 game.me를 읽는다.

const STATS := [["힘", "power"], ["맷집", "tough"], ["속도", "speed"]]
const KEYS := [["좌클릭", "약공격"], ["우클릭", "강공격"], ["WASD", "이동"], ["스페이스", "대시"],
	["F", "팔 줍기, 던지기"], ["H", "방향 표시"], ["R", "다시 하기"], ["Esc", "마우스 풀기"]]
const CARD := 236.0                  # 유형 한 칸의 너비

var hud: Hud
var k := 1.0                         # 세로로 긴 창에서는 화면이 통째로 줄어드니 그만큼 키운다
var _clock := 0.0
var _pick := ""
var _go: Control                     # "클릭해서 시작". 이것만 깜빡이므로 따로 둔다
var _seen := []                      # 마지막으로 그린 내용. 바뀔 때만 다시 그린다
var _pts := PackedVector2Array()     # 막대 조각은 모아서 한 번에 그린다
var _cols := PackedColorArray()
var _idx := PackedInt32Array()
var _snap := 0.0                     # 고른 순간 괄호가 조여 든다

func _init(h: Hud) -> void:
	hud = h
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_go = Control.new()
	_go.set_anchors_preset(Control.PRESET_FULL_RECT)
	_go.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_go.draw.connect(func(): _put(_go_at(), "클릭해서 시작", 19, Hud.BONE, 0, _go))
	add_child(_go)

func tick(dt: float) -> void:
	visible = not hud.game.started
	if not visible: return
	_clock += dt
	_snap = move_toward(_snap, 0.0, dt * 4.0)
	if _pick != hud.game.me.kind:
		_pick = hud.game.me.kind
		_snap = 1.0
	_go.modulate.a = 0.75 + 0.25 * sin(_clock * 4.0)
	var now := [_pick, hud.game.foe.kind, size, _snap]
	if now == _seen: return
	_seen = now
	queue_redraw()
	_go.queue_redraw()

func _go_at() -> Vector2: return Vector2(size.x - 30.0 - CARD * 1.5 * k + 20.0 * k, size.y - 18.0 * k)

func _draw() -> void:
	k = clampf(size.y / 850.0, 1.0, 1.6)
	var tall := k > 1.25
	var right := size.x - 30.0
	# 유형 고르기
	var x := right - CARD * 3.0 * k
	var y := size.y - 158.0 * k
	var fade := 320.0 if tall else 90.0   # 긴 창에서는 내 로봇 다리 위라서 더 넓고 어둡게 깐다
	_shade(Rect2(x - fade, y - 34.0 * k, size.x - x + fade, 192.0 * k), 0.85 if tall else 0.6)
	for i in Kinds.ORDER.size():
		_card(Vector2(x + i * CARD * k, y), Kinds.ORDER[i], str(i + 1), Kinds.ORDER[i] == _pick)
	var mid := x + CARD * 1.5 * k
	_put(Vector2(mid - 20.0 * k, size.y - 18.0 * k), "A  D  유형 바꾸기", 15, Color(Hud.BONE, 0.7), 1)
	# 상대
	var foe := Vector2(size.x - 138.0 - 218.0 * k, 66.0)
	_card(foe, hud.game.foe.kind, "상대", true, false)
	# 조작 설명
	var tips := Vector2(150.0, 66.0) if tall else Vector2(right - 372.0, 206.0)
	if not tall: _shade(Rect2(tips.x - 60.0, tips.y - 26.0, size.x - tips.x + 60.0, 310.0), 0.6)
	else: _shade(Rect2(right - 250.0 * k, 430.0, 250.0 * k + 30.0, 250.0 * k), 0.6)
	_tip(tips, "막기", "버튼 없이 마우스 방향만 맞춘다", 0)
	_tip(tips + Vector2(0, 52.0 * k), "받아치기", "강공격 호가 노란색일 때 같은 쪽으로 우클릭", 1)
	_tip(tips + Vector2(0, 104.0 * k), "뜯기", "망가진 부위를 겨누고 E, 뜯은 팔은 무기", 2)
	for i in KEYS.size():
		var at := Vector2(right - 190.0 * k, 470.0 + i * 25.0 * k) if tall else tips + Vector2(i % 2 * 180.0, 184.0 + i / 2 * 25.0)
		_put(at, KEYS[i][0], 14, Hud.BONE)
		_put(at + Vector2(68.0 * k, 0), KEYS[i][1], 14, Color(Hud.BONE, 0.62))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _idx, _pts, _cols)
	_pts.clear(); _cols.clear(); _idx.clear()

## 유형 한 칸: 이름, 한 줄 설명, 막대 셋. 고른 칸만 밝고 조준 괄호가 걸린다
func _card(p: Vector2, kind: String, mark: String, on: bool, frame := true) -> void:
	var d: Dictionary = Kinds.of(kind)
	var a := 1.0 if on else 0.55
	var o := p + Vector2(14, 0) * k
	_put(o + Vector2(0, 22) * k, mark, 15, Color(Hud.BONE, a * 0.7))
	_put(o + Vector2(16 if frame else 38, 22) * k, d.name, 23, Color(Hud.BONE, a))
	_put(o + Vector2(0, 45) * k, d.line, 14, Color(Hud.BONE, a * 0.85))
	for i in STATS.size():
		var q := o + Vector2(0, 58 + i * 17) * k
		_put(q + Vector2(0, 10) * k, STATS[i][0], 13, Color(Hud.BONE, a * 0.8))
		_bar(q + Vector2(40, 1) * k, 150.0 * k, 8.0 * k, clampf((d[STATS[i][1]] - 0.6) / 0.8, 0.08, 1.0), Color(Hud.BONE, a))
	if not on or not frame: return
	var r := Rect2(p + Vector2(1, -6) * k, Vector2(CARD - 12.0, 122.0) * k).grow(10.0 * _snap * k)
	var c := Hud.BONE.lerp(Hud.ICE, _snap)
	for s in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var corner: Vector2 = r.position + r.size * s
		var dir: Vector2 = Vector2.ONE - s * 2.0
		_line(corner, corner + Vector2(22.0 * dir.x, 0) * k, c, 2.5)
		_line(corner, corner + Vector2(0, 14.0 * dir.y) * k, c, 2.5)

## 전투 중 방향 표시와 같은 모양을 작게 그려서 말과 그림을 잇는다
func _tip(p: Vector2, title: String, text: String, icon: int) -> void:
	var c := p + Vector2(40, 21) * k         # 원의 중심. 왼쪽에서 공격이 들어오는 그림
	if icon == 2:
		for s in [0.0, PI]:
			_arc(c + Vector2(-28, 0) * k, 17.0, s, 0.8, Hud.AMBER, 3.0)
	else:
		var hot := Hud.HOT if icon == 0 else Hud.AMBER
		_arc(c, 24.0, PI, 0.75, Hud.ICE if icon == 0 else Hud.BONE, 3.0)
		_arc(c, 34.0, PI, 0.55, hot, 4.0 if icon == 1 else 2.5)
		if icon == 1: _arc(c, 41.0, PI, 0.4, hot, 2.0)
	_put(p + Vector2(50, 17) * k, title, 18, Hud.AMBER if icon == 1 else Hud.BONE)
	_put(p + Vector2(50, 37) * k, text, 14, Color(Hud.BONE, 0.8))

# ---------------------------------------------------------------- 그리기 도구
## align 0은 왼쪽 맞춤, 1은 오른쪽 맞춤
func _put(p: Vector2, t: String, s: int, c: Color, align := 0, on: Control = self) -> void:
	var px := int(s * k)
	if align == 1: p.x -= hud.bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	on.draw_string_outline(hud.bold, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color(0.01, 0.015, 0.025, 0.6 * c.a))
	on.draw_string(hud.bold, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)

func _bar(p: Vector2, w: float, h: float, r: float, col: Color) -> void:
	var n := 10
	var cw := w / n
	for i in n:
		var fill := clampf(r * n - i, 0.0, 1.0)
		var at := p + Vector2(i * cw, 0)
		_slab(at, cw - 2.5 * k, h, Color(0.5, 0.55, 0.62, 0.22 * col.a))
		if fill > 0.05: _slab(at, (cw - 2.5 * k) * fill, h, col)

func _slab(p: Vector2, w: float, h: float, col: Color) -> void:
	var lean := Vector2(-h * 0.45, h)
	var n := _pts.size()
	_pts.append_array([p, p + Vector2(w, 0), p + Vector2(w, 0) + lean, p + lean])
	_cols.append_array([col, col, col, col])
	_idx.append_array([n, n + 1, n + 2, n, n + 2, n + 3])

func _line(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	draw_line(a, b, Color(col, col.a * 0.16), w * 3.6 * k)
	draw_line(a, b, col, w * k, true)

func _arc(c: Vector2, r: float, a: float, half: float, col: Color, w: float) -> void:
	draw_arc(c, r * k, a - half, a + half, 12, Color(col, 0.16), w * 3.0 * k)
	draw_arc(c, r * k, a - half, a + half, 20, col, w * k, true)

## 글자 뒤를 은근히 어둡게. 왼쪽과 위쪽 끝은 풀어서 판처럼 보이지 않게 한다
func _shade(r: Rect2, a: float) -> void:
	var dark := Color(0.01, 0.015, 0.025, a)
	var none := Color(dark, 0.0)
	var xs := [r.position.x, r.position.x + r.size.x * 0.2, r.end.x]
	var ys := [r.position.y, r.position.y + r.size.y * 0.2, r.position.y + r.size.y * 0.8, r.end.y]
	var foot := dark if r.end.y >= size.y - 1.0 else none
	var row := [none, dark, dark, foot]
	for i in 2:
		for j in 3:
			draw_polygon(PackedVector2Array([Vector2(xs[i], ys[j]), Vector2(xs[i + 1], ys[j]), Vector2(xs[i + 1], ys[j + 1]), Vector2(xs[i], ys[j + 1])]),
				PackedColorArray([none if i == 0 else row[j], row[j], row[j + 1], none if i == 0 else row[j + 1]]))
