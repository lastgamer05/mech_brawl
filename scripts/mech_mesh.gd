@tool
class_name MechMesh
## 모서리가 깎인 장갑판 메시를 만든다. 이 한 가지 모양을 늘리고 좁혀서 로봇 전체를 조립한다.
## taper = 윗면 크기 비율(x, z), shift = 윗면을 미는 거리(x, z)

static func plate(size: Vector3, bev := 0.04, taper := Vector2.ONE, shift := Vector2.ZERO) -> ArrayMesh:
	var hs := size * 0.5
	bev = min(bev, min(hs.x, min(hs.y, hs.z)) * 0.9)
	var pts := {}
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				for a in 3:
					var v := Vector3(sx * (hs.x - bev), sy * (hs.y - bev), sz * (hs.z - bev))
					v[a] = [sx, sy, sz][a] * hs[a]
					var t: float = v.y / size.y + 0.5
					v.x = v.x * lerpf(1.0, taper.x, t) + shift.x * t
					v.z = v.z * lerpf(1.0, taper.y, t) + shift.y * t
					pts[[sx, sy, sz, a]] = v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid := Vector3(shift.x * 0.5, 0, shift.y * 0.5)
	for a in 3:
		var b := (a + 1) % 3
		var c := (a + 2) % 3
		for s in [-1, 1]:
			var f := []
			for e in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var k := [0, 0, 0, a]
				k[a] = s; k[b] = e[0]; k[c] = e[1]
				f.append(pts[k])
			_poly(st, f, mid, 0.0)
		# c축과 나란한 모서리: a면과 b면을 잇는다
		for s in [-1, 1]:
			for t in [-1, 1]:
				var f := []
				for e in [[a, -1], [a, 1], [b, 1], [b, -1]]:
					var k := [0, 0, 0, e[0]]
					k[a] = s; k[b] = t; k[c] = e[1]
					f.append(pts[k])
				_poly(st, f, mid, 1.0)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				_poly(st, [pts[[sx, sy, sz, 0]], pts[[sx, sy, sz, 1]], pts[[sx, sy, sz, 2]]], mid, 1.0)
	return st.commit()

static func _poly(st: SurfaceTool, p: Array, mid: Vector3, wear: float) -> void:
	var n: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
	var cen := Vector3.ZERO
	for v in p: cen += v
	if n.dot(cen / p.size() - mid) < 0.0:
		n = -n
	else:
		p.reverse() # Godot는 시계 방향이 앞면
	for i in range(1, p.size() - 1):
		for v in [p[0], p[i], p[i + 1]]:
			st.set_normal(n)
			st.set_color(Color(wear, 0, 0))
			st.add_vertex(v)

static func tube(r: float, h: float, r2 := -1.0, seg := 20) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r if r2 < 0 else r2
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	return m
