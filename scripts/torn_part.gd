class_name TornPart
extends Node3D
## 뜯겨 나온 팔(또는 머리). 바닥에 굴러다니다가, 팔은 주워서 휘두르거나 던질 수 있다.

var is_arm := true
var uses := 5               # 무기로 쓸 수 있는 횟수
var holder: Node3D = null
var vel := Vector3.ZERO
var spin := Vector3.ZERO
var thrown_by: Node3D = null
var resting := false

static func from(m: Mech, what: String) -> TornPart:
	var t := TornPart.new()
	t.is_arm = what != "head"
	var list := {"head": Vector3.ZERO}
	if t.is_arm:
		var n := what.right(1)
		list = {"pauldron_" + n: Vector3.ZERO, "upper_" + n: Vector3.ZERO, "fore_" + n: Vector3(0, -Mech.UPPER, 0), "fist_" + n: Vector3(0, -Mech.UPPER - Mech.FORE, 0)}
	for k in list:
		var c := Node3D.new()
		c.position = list[k]
		t.add_child(c)
		for o in m.part[k].get_children():
			var d: Node3D = o.duplicate()
			c.add_child(d)
	return t

func launch(at: Transform3D, v: Vector3) -> void:
	global_transform = at.orthonormalized()
	vel = v
	spin = Vector3(randf_range(-7, 7), randf_range(-3, 3), randf_range(-7, 7))
	resting = false

func _physics_process(dt: float) -> void:
	if holder or resting: return
	vel.y -= 13.0 * dt
	position += vel * dt
	if spin.length() > 0.01: rotate(spin.normalized(), spin.length() * dt)
	var r := Vector2(position.x, position.z)
	if r.length() > 10.0:
		r = r.normalized() * 10.0
		position.x = r.x; position.z = r.y
		vel.x *= -0.3; vel.z *= -0.3
	if position.y < 0.42 and vel.y < 0.0:
		position.y = 0.42
		vel = Vector3(vel.x * 0.55, -vel.y * 0.3, vel.z * 0.55)
		spin *= 0.45
		thrown_by = null
		if absf(vel.y) < 0.8:
			vel = Vector3.ZERO
			resting = true
			# 눕힌다
			var flat := basis.y; flat.y = 0.0
			if flat.length() < 0.1: flat = Vector3(1, 0, 0)
			flat = flat.normalized()
			var b := Basis(flat.cross(Vector3.UP), flat, flat.cross(Vector3.UP).cross(flat)).orthonormalized()
			create_tween().tween_property(self, "quaternion", b.get_rotation_quaternion(), 0.18)
