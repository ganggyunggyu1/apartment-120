extends RefCounted
## 모형을 코드로 쌓는 도구. 도형을 더하면 한 덩어리 메시가 된다.
## 색의 알파는 재질 번호다(shaders/surface.gdshader). UV.x는 모서리 정도(칠이 벗겨지는 자리), UV.y는 조각마다 다른 값이다.

enum { PAINT, CAST, STEEL, CHROME, COPPER, PLASTIC, RUBBER, GLASS, GLOW, PAPER, WOOD, CONCRETE, HAZARD, FOLIAGE, SOFT, CLEAR,
	## 여기부터는 기계 겉(shaders/machine.gdshader)만 안다: 마름모 무늬 철판, 글자가 흐르는 초록 화면, 달군 쇠
	TREAD, SCREEN, HOT }

# 예전 이름
const MATTE := PLASTIC
const SATIN := PLASTIC
const METAL := STEEL

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var uvs := PackedVector2Array()
var idx := PackedInt32Array()
## 멀리서 쓰는 성긴 모형. 어긋나는 크기(칸)마다 삼각형 목록 하나.
var lods: Dictionary = {}
## 성기게 하면 못 읽는 것(글자)의 삼각형 목록 자리 [처음, 끝]
var whole: Array[Vector2i] = []

## 다음 도형에 쓸 자리와 색
var at := Transform3D.IDENTITY
var base := Transform3D.IDENTITY
var ink := Color.WHITE
var rim := 0.0
var chance := 0.37
## 0보다 크면 상자 모서리에서 이만큼 안쪽까지 칠이 벗겨진다. 넓은 철판에만 켠다.
var fray := 0.0
var _stack: Array[Transform3D] = []


# ---------------------------------------------------------------- 만들어 둔 모형 다시 쓰기
# 모형을 쌓는 데 몇 초가 걸려서 한 번 만든 것은 적어 두고 다음부터 읽는다. 만드는 코드가 바뀌면 다시 만든다.

static var _stamp: Dictionary = {}


static func _folder() -> String:
	return "res://.godot/shapes" if OS.has_feature("editor") else "user://shapes"


static func _mark(file: String) -> String:
	if not _stamp.has(file):
		var all := "3"
		for f: String in [file, "res://src/view/mesh_kit.gd", "res://src/view/look.gd", "res://src/view/item_models.gd", "res://src/view/shell.gd"]:
			all += FileAccess.get_md5(f)
		_stamp[file] = (all + str(ProjectSettings.get_setting("application/config/version"))).md5_text().left(12)
	return _stamp[file]


## fill은 Kit 여러 개를 담은 배열을 돌려준다. 적어 둔 것이 있으면 부르지 않는다.
static func stored(name: String, file: String, fill: Callable) -> Array:
	var path := "%s/%s_%s.shape" % [_folder(), name, _mark(file)]
	var out := []
	var read := FileAccess.open(path, FileAccess.READ)
	if read != null:
		var raw: Variant = read.get_var()
		if raw is Array:
			for one: Array in raw:
				var k: RefCounted = new()
				k.verts = one[0]
				k.norms = one[1]
				k.cols = one[2]
				k.uvs = one[3]
				k.idx = one[4]
				k.lods = one[5]
				out.append(k)
			return out
	out = fill.call()
	var raw_out := []
	for k: RefCounted in out:
		k.thin_out()
		raw_out.append([k.verts, k.norms, k.cols, k.uvs, k.idx, k.lods])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_folder()))
	var save := FileAccess.open(path, FileAccess.WRITE)
	if save != null:
		save.store_var(raw_out)
	return out


func paint(c: Color, finish: int = PLASTIC) -> RefCounted:
	ink = Color(c.r, c.g, c.b, (finish * 8 + 4) / 255.0)
	return self


func move(pos: Vector3, euler_deg: Vector3 = Vector3.ZERO) -> RefCounted:
	at = base * Transform3D(Basis.from_euler(euler_deg * (PI / 180.0)), pos)
	chance = fposmod(chance + 0.6180339, 1.0)
	return self


func home() -> RefCounted:
	at = base
	return self


## 여기부터 만드는 것은 모두 이 자리를 원점으로 삼는다. pop으로 되돌린다.
func push(pos: Vector3, euler_deg: Vector3 = Vector3.ZERO, scale: Vector3 = Vector3.ONE) -> RefCounted:
	_stack.append(base)
	base = base * Transform3D(Basis.from_euler(euler_deg * (PI / 180.0)).scaled_local(scale), pos)
	at = base
	return self


func pop() -> RefCounted:
	base = _stack.pop_back()
	at = base
	return self


## 멀리서 볼 때 쓸 성긴 모형을 미리 만든다. 작은 삼각형이 점 하나에 몰리면 그리기가 몇 배 느려진다.
func thin_out() -> void:
	if verts.is_empty():
		return
	var thin := PackedInt32Array()
	var words := PackedInt32Array()
	var from := 0
	for span in whole:
		thin.append_array(idx.slice(from, span.x))
		words.append_array(idx.slice(span.x, span.y))
		from = span.y
	thin.append_array(idx.slice(from))
	lods = {}
	if thin.is_empty():
		return
	var arrays := _arrays()
	arrays[Mesh.ARRAY_INDEX] = thin
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	im.generate_lods(60.0, 25.0, [])
	for i in im.get_surface_lod_count(0):
		lods[im.get_surface_lod_size(0, i)] = im.get_surface_lod_indices(0, i) + words


func _arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays


func build(material: Material = null) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(), [], lods)
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh


func triangles() -> int:
	return idx.size() / 3


## 다른 도구로 만든 것을 지금 자리에 옮겨 붙인다.
func merge(other: RefCounted, xf: Transform3D = Transform3D.IDENTITY) -> RefCounted:
	var full := base * xf
	var start := verts.size()
	verts.append_array(full * other.verts)
	var turn := Transform3D(full.basis.orthonormalized(), Vector3.ZERO)
	norms.append_array(turn * other.norms)
	cols.append_array(other.cols)
	uvs.append_array(other.uvs)
	for span: Vector2i in other.whole:
		whole.append(span + Vector2i.ONE * idx.size())
	for i: int in other.idx:
		idx.append(start + i)
	return self


# ---------------------------------------------------------------- 기본 조각

func _vert(p: Vector3, n: Vector3) -> int:
	verts.append(at * p)
	norms.append((at.basis * n).normalized())
	cols.append(ink)
	uvs.append(Vector2(rim, chance))
	return verts.size() - 1


## 고도의 앞면은 시계 방향이다. 법선을 보고 알아서 뒤집는다.
func _tri(a: int, b: int, c: int) -> void:
	var face := (verts[b] - verts[a]).cross(verts[c] - verts[a])
	if face.length_squared() < 1e-14:
		return
	idx.append(a)
	if face.dot(norms[a] + norms[b] + norms[c]) > 0.0:
		idx.append(c)
		idx.append(b)
	else:
		idx.append(b)
		idx.append(c)


func _quad(a: int, b: int, c: int, d: int) -> void:
	_tri(a, b, c)
	_tri(a, c, d)


## 모서리를 둥글린 상자. r이 0이면 각진 상자.
func box(size: Vector3, r: float = 0.02, segs: int = 2) -> RefCounted:
	var half := size * 0.5
	r = minf(r, minf(half.x, minf(half.y, half.z)))
	if r <= 0.0005:
		segs = 0
	var lines: Array[PackedFloat32Array] = []
	var edge := PackedFloat32Array([0, 0, 0])   # 축마다 벗겨지는 띠의 안쪽 끝
	for axis in 3:
		var line := PackedFloat32Array()
		var inner: float = half[axis] - r
		if segs == 0:
			line = PackedFloat32Array([-half[axis], half[axis]])
		else:
			for k in range(segs, -1, -1):
				line.append(-inner - r * tan(PI / 4.0 * k / segs))
			if fray > 0.0 and inner > fray * 1.4:
				edge[axis] = inner - fray
				line.append(-edge[axis])
				line.append(edge[axis])
			for k in range(0, segs + 1):
				line.append(inner + r * tan(PI / 4.0 * k / segs))
		lines.append(line)
	var core := half - Vector3(r, r, r)
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side: float in [-1.0, 1.0]:
			var start := verts.size()
			var nu := lines[u].size()
			var nv := lines[v].size()
			for j in nv:
				for i in nu:
					var p := Vector3.ZERO
					p[axis] = half[axis] * side
					p[u] = lines[u][i]
					p[v] = lines[v][j]
					if segs == 0:
						var flat := Vector3.ZERO
						flat[axis] = side
						_vert(p, flat)
					else:
						var inside := p.clamp(-core, core)
						var n := (p - inside).normalized()
						rim = clampf((1.0 - absf(n[axis])) * 3.6, 0.0, 1.0)
						if fray > 0.0 and (absf(p[u]) > edge[u] + 0.0005 or absf(p[v]) > edge[v] + 0.0005):
							rim = maxf(rim, 0.70)
						_vert(inside + n * r, n)
			rim = 0.0
			for j in nv - 1:
				for i in nu - 1:
					var o := start + j * nu + i
					_quad(o, o + 1, o + nu + 1, o + nu)
	return self


## 옆모습(반지름, 높이)을 y축으로 돌린 모양. 꺾임이 작은 곳은 매끈하게 잇는다.
func lathe(profile: Array, sides: int = 20, smooth_deg: float = 50.0) -> RefCounted:
	var limit := cos(deg_to_rad(smooth_deg))
	var normals: Array[Vector2] = []
	for i in profile.size() - 1:
		var d: Vector2 = profile[i + 1] - profile[i]
		normals.append(Vector2(d.y, -d.x).normalized())
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var span := a.distance_squared_to(b)
		if span < 1e-10:
			continue
		var na := normals[i]
		var nb := normals[i]
		if i > 0 and normals[i - 1].dot(na) > limit:
			na = (na + normals[i - 1]).normalized()
		if i + 1 < normals.size() and normals[i + 1].dot(nb) > limit:
			nb = (nb + normals[i + 1]).normalized()
		rim = 0.9 if span < 0.0009 else 0.0
		var start := verts.size()
		for s in sides + 1:
			var t := TAU * s / sides
			var c := cos(t)
			var sn := sin(t)
			_vert(Vector3(a.x * c, a.y, a.x * sn), Vector3(na.x * c, na.y, na.x * sn))
			_vert(Vector3(b.x * c, b.y, b.x * sn), Vector3(nb.x * c, nb.y, nb.x * sn))
		rim = 0.0
		for s in sides:
			var o := start + s * 2
			_quad(o, o + 1, o + 3, o + 2)
	return self


## 모서리를 살짝 깎은 원기둥. y축으로 서고 바닥이 y=0이다.
func rod(r: float, h: float, bevel: float = 0.012, sides: int = 18) -> RefCounted:
	bevel = minf(bevel, minf(r, h * 0.5) * 0.9)
	return lathe([
		Vector2(0, 0), Vector2(r - bevel, 0), Vector2(r, bevel),
		Vector2(r, h - bevel), Vector2(r - bevel, h), Vector2(0, h),
	], sides, 50.0)


## 가운데가 뚫린 원통.
func pipe(r: float, inner: float, h: float, sides: int = 20) -> RefCounted:
	var b := minf(0.01, (r - inner) * 0.3)
	return lathe([
		Vector2(inner, 0), Vector2(r - b, 0), Vector2(r, b), Vector2(r, h - b), Vector2(r - b, h),
		Vector2(inner, h), Vector2(inner, 0),
	], sides, 50.0)


## 반구 모양 뚜껑(+y).
func dome(r: float, h: float, sides: int = 16, rings: int = 5) -> RefCounted:
	var line: Array = []
	for i in rings + 1:
		var a := PI * 0.5 * i / rings
		line.append(Vector2(cos(a) * r, sin(a) * h))
	return lathe(line, sides, 80.0)


## 육각 볼트 머리와 와셔(+y).
func bolt(r: float = 0.022) -> RefCounted:
	lathe([Vector2(0, 0.0), Vector2(r * 1.5, 0.0), Vector2(r * 1.5, r * 0.25), Vector2(0, r * 0.25)], 10, 20.0)
	lathe([Vector2(r, r * 0.25), Vector2(r, r * 0.9), Vector2(r * 0.85, r * 1.1), Vector2(0, r * 1.1)], 6, 20.0)
	return self


## 윗면(+y 쪽) 네 귀퉁이 볼트. 지금 색으로 박는다.
func bolts(center: Vector3, w: float, d: float, r: float = 0.02, euler: Vector3 = Vector3.ZERO) -> RefCounted:
	var turn := Basis.from_euler(euler * PI / 180.0)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			at = base * Transform3D(turn, center + turn * Vector3(x * w, 0, z * d))
			bolt(r)
	return self


## 점을 따라가는 관.
func tube(points: PackedVector3Array, r: float, sides: int = 6, capped: bool = true, ribs: float = 0.0) -> RefCounted:
	var count := points.size()
	var tangent := (points[1] - points[0]).normalized()
	var side := tangent.cross(Vector3.UP if absf(tangent.y) < 0.9 else Vector3.RIGHT).normalized()
	var start := verts.size()
	for i in count:
		var next := tangent
		if i == 0:
			next = (points[1] - points[0]).normalized()
		elif i == count - 1:
			next = (points[i] - points[i - 1]).normalized()
		else:
			next = (points[i + 1] - points[i - 1]).normalized()
		side = (side - next * side.dot(next)).normalized()
		var up := next.cross(side)
		tangent = next
		var rr := r * (1.0 + (ribs if i & 1 else 0.0))
		for s in sides + 1:
			var t := TAU * s / sides
			var n := side * cos(t) + up * sin(t)
			_vert(points[i] + n * rr, n)
	for i in count - 1:
		for s in sides:
			var o := start + i * (sides + 1) + s
			_quad(o, o + 1, o + sides + 2, o + sides + 1)
	if capped:
		_cap(points[0], (points[0] - points[1]).normalized(), start, sides)
		_cap(points[count - 1], (points[count - 1] - points[count - 2]).normalized(), start + (count - 1) * (sides + 1), sides)
	return self


## 점 몇 개를 부드럽게 이은 길.
static func smooth(points: PackedVector3Array, steps: int = 8) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in points.size() - 1:
		var p0 := points[maxi(i - 1, 0)]
		var p1 := points[i]
		var p2 := points[i + 1]
		var p3 := points[mini(i + 2, points.size() - 1)]
		for s in steps:
			out.append(p1.cubic_interpolate(p2, p0, p3, float(s) / steps))
	out.append(points[points.size() - 1])
	return out


## 둥근 이음이 있는 배관. 꺾이는 점마다 bend만큼 둥글게 돌고 이음쇠를 끼운다.
func duct(points: PackedVector3Array, r: float, bend: float = 0.14, sides: int = 10, collars: bool = true) -> RefCounted:
	var path := PackedVector3Array([points[0]])
	var joints: Array = []
	for i in range(1, points.size() - 1):
		var a := (points[i - 1] - points[i]).normalized()
		var b := (points[i + 1] - points[i]).normalized()
		for s in 7:
			var t := s / 6.0
			path.append(points[i] + a * bend * (1.0 - t) * (1.0 - t) + b * bend * t * t)
		joints.append([points[i] + a * bend, a])
		joints.append([points[i] + b * bend, b])
	path.append(points[points.size() - 1])
	var keep := at
	tube(path, r, sides, true)
	if collars:
		for j: Array in joints:
			at = keep * Transform3D(_facing(j[1]), j[0] - j[1] * r * 0.25)
			rod(r * 1.28, r * 0.6, r * 0.12, sides + 2)
		at = keep
	return self


## +y가 way를 보는 회전.
static func _facing(way: Vector3) -> Basis:
	var y := way.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(x, y, x.cross(y))


func _cap(center: Vector3, n: Vector3, ring_at: int, sides: int) -> void:
	var saved := at
	var edge: Array[Vector3] = []
	for s in sides:
		edge.append(verts[ring_at + s])
	var world_n := (at.basis * n).normalized()
	var mid := _vert(center, n)
	at = Transform3D.IDENTITY
	var first := verts.size()
	for p in edge:
		_vert(p, world_n)
	for s in sides:
		_tri(mid, first + s, first + (s + 1) % sides)
	at = saved


## 감긴 선. axis_len 길이의 y축 원통에 turns번 감는다.
func coil(r: float, axis_len: float, turns: float, wire: float, sides: int = 5, steps: int = 14) -> RefCounted:
	var points := PackedVector3Array()
	var total := int(turns * steps)
	for i in total + 1:
		var t := float(i) / total
		var a := t * turns * TAU
		points.append(Vector3(cos(a) * r, t * axis_len, sin(a) * r))
	return tube(points, wire, sides)


## 도넛. y축을 중심으로 돈다.
func ring(r: float, wire: float, sides: int = 8, steps: int = 24) -> RefCounted:
	var start := verts.size()
	for i in steps + 1:
		var a := TAU * i / steps
		var out := Vector3(cos(a), 0, sin(a))
		for s in sides + 1:
			var t := TAU * s / sides
			var n := out * cos(t) + Vector3.UP * sin(t)
			_vert(out * r + n * wire, n)
	for i in steps:
		for s in sides:
			var o := start + i * (sides + 1) + s
			_quad(o, o + 1, o + sides + 2, o + sides + 1)
	return self


## xz 평면의 다각형을 y0에서 y1까지 세운 판. bevel이 있으면 윗모서리를 깎는다.
func slab(poly: PackedVector2Array, y0: float, y1: float, bottom: bool = false, bevel: float = 0.0) -> RefCounted:
	var top_poly := poly
	if bevel > 0.0:
		var shrunk := Geometry2D.offset_polygon(poly, -bevel, Geometry2D.JOIN_MITER)
		if shrunk.size() == 1 and shrunk[0].size() == poly.size():
			top_poly = _aligned(shrunk[0], poly)
		else:
			bevel = 0.0
	var tris := Geometry2D.triangulate_polygon(top_poly)
	var top := verts.size()
	for p in top_poly:
		_vert(Vector3(p.x, y1, p.y), Vector3.UP)
	for i in range(0, tris.size(), 3):
		_tri(top + tris[i], top + tris[i + 1], top + tris[i + 2])
	if bottom:
		var low := verts.size()
		var low_tris := Geometry2D.triangulate_polygon(poly)
		for p in poly:
			_vert(Vector3(p.x, y0, p.y), Vector3.DOWN)
		for i in range(0, low_tris.size(), 3):
			_tri(low + low_tris[i], low + low_tris[i + 1], low + low_tris[i + 2])
	if absf(y1 - y0) < 0.0001:
		return self
	var turn := 1.0 if Geometry2D.is_polygon_clockwise(poly) else -1.0
	for i in poly.size():
		var j := (i + 1) % poly.size()
		var a := poly[i]
		var b := poly[j]
		var e := (b - a).normalized()
		var n := Vector3(-e.y, 0, e.x) * turn
		var o := verts.size()
		_vert(Vector3(a.x, y0, a.y), n)
		_vert(Vector3(b.x, y0, b.y), n)
		_vert(Vector3(b.x, y1 - bevel, b.y), n)
		_vert(Vector3(a.x, y1 - bevel, a.y), n)
		_quad(o, o + 1, o + 2, o + 3)
		if bevel > 0.0:
			var c := top_poly[i]
			var d := top_poly[j]
			var up := (n + Vector3.UP).normalized()
			o = verts.size()
			rim = 1.0
			_vert(Vector3(a.x, y1 - bevel, a.y), up)
			_vert(Vector3(b.x, y1 - bevel, b.y), up)
			_vert(Vector3(d.x, y1, d.y), up)
			_vert(Vector3(c.x, y1, c.y), up)
			rim = 0.0
			_quad(o, o + 1, o + 2, o + 3)
	return self


static func _aligned(poly: PackedVector2Array, like: PackedVector2Array) -> PackedVector2Array:
	if Geometry2D.is_polygon_clockwise(poly) != Geometry2D.is_polygon_clockwise(like):
		poly.reverse()
	var best := 0
	for i in poly.size():
		if poly[i].distance_squared_to(like[0]) < poly[best].distance_squared_to(like[0]):
			best = i
	var out := PackedVector2Array()
	for i in poly.size():
		out.append(poly[(best + i) % poly.size()])
	return out


## 옆모습(xy)을 z축으로 depth만큼 늘인 덩어리. 가운데가 z=0이고 앞뒤 모서리를 bevel만큼 깎는다.
func loaf(poly: PackedVector2Array, depth: float, bevel: float = 0.02) -> RefCounted:
	var keep := at
	var h := depth * 0.5
	at = keep * Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)), Vector3.ZERO)
	slab(poly, 0.0, h, false, bevel)
	at = keep * Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3.ZERO)
	slab(poly, 0.0, h, false, bevel)
	at = keep
	return self


## 톱니바퀴(y축, 바닥 y=0).
func gear(r: float, teeth: int, h: float, depth: float = 0.02) -> RefCounted:
	var poly := PackedVector2Array()
	for i in teeth:
		for k: Array in [[0.0, -1.0], [0.22, 0.0], [0.5, 0.0], [0.72, -1.0]]:
			var a := TAU * (i + float(k[0])) / teeth
			poly.append(Vector2.from_angle(a) * (r + depth * float(k[1])))
	return slab(poly, 0.0, h, true, minf(0.006, depth * 0.3))


## 낮은 구슬. 20면체라 가볍다.
func bead(center: Vector3, r: float) -> RefCounted:
	var g := (1.0 + sqrt(5.0)) * 0.5
	var pts := [
		Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0),
		Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g),
		Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1),
	]
	var faces := [
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1,
	]
	var start := verts.size()
	for p: Vector3 in pts:
		var n := p.normalized()
		_vert(center + n * r, n)
	for i in range(0, faces.size(), 3):
		_tri(start + faces[i], start + faces[i + 1], start + faces[i + 2])
	return self


## 울퉁불퉁한 돌. seed마다 다르다.
func rock(center: Vector3, size: Vector3, seed_value: int) -> RefCounted:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var spin := Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
	const R := 6
	const S := 9
	var start := verts.size()
	var bumps: Array[Vector3] = []
	for i in 5:
		bumps.append(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized())
	var pts: Array[Vector3] = []
	for i in R + 1:
		for s in S + 1:
			var a := PI * i / R
			var t := TAU * (s % S) / S
			var d := Vector3(sin(a) * cos(t), cos(a), sin(a) * sin(t))
			var r := 1.0
			for b in bumps:
				r -= 0.22 * smoothstep(0.55, 1.0, d.dot(b))
			pts.append(spin * (d * r) * size)
	for i in R + 1:
		for s in S + 1:
			var me := pts[i * (S + 1) + s]
			_vert(center + me, me.normalized())
	for i in R:
		for s in S:
			var o := start + i * (S + 1) + s
			_quad(o, o + 1, o + S + 2, o + S + 1)
	return self


## 글자를 얇은 판으로 세운다. xy 평면, 가운데가 원점, 앞은 +z. height는 글자 높이.
func text(words: String, height: float, depth: float = 0.004, bold: bool = true) -> RefCounted:
	var mesh := TextMesh.new()
	mesh.text = words
	mesh.font = load("res://assets/fonts/Pretendard-%s.otf" % ("Bold" if bold else "Medium"))
	mesh.font_size = 32
	mesh.pixel_size = height / 32.0
	mesh.depth = depth
	mesh.curve_step = 3.0
	var arrays := mesh.get_mesh_arrays()
	if arrays.is_empty():
		return self
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var start := verts.size()
	var from := idx.size()
	for i in v.size():
		_vert(v[i], n[i])
	for i in range(0, ids.size(), 3):
		_tri(start + ids[i], start + ids[i + 1], start + ids[i + 2])
	whole.append(Vector2i(from, idx.size()))
	return self


# ---------------------------------------------------------------- 자주 쓰는 부품

## 환기구. 앞은 +z, 가운데가 원점.
func louver(w: float, h: float, rows: int, body: Color) -> RefCounted:
	var here := at
	paint(body.darkened(0.55), CAST).box(Vector3(w, h, 0.012), 0.004, 1)
	for i in rows:
		var y := h * ((i + 0.5) / rows - 0.5)
		at = here * Transform3D(Basis.from_euler(Vector3(deg_to_rad(38), 0, 0)), Vector3(0, y, 0.012))
		paint(body, PAINT).box(Vector3(w * 0.94, h / rows * 0.78, 0.006), 0.002, 1)
	at = here
	return self


## 빗금 경고띠. 앞은 +z.
func hazard(w: float, h: float) -> RefCounted:
	return paint(Color("d9a92c"), HAZARD).box(Vector3(w, h, 0.006), 0.0)


## 계기판. 둥근 유리와 바늘. 앞은 +z.
func dial(r: float, angle: float) -> RefCounted:
	var here := at
	var flat := Transform3D(Basis.from_euler(Vector3(PI / 2, 0, 0)), Vector3.ZERO)
	at = here * flat
	paint(Color("2d3236"), CAST).pipe(r, r * 0.84, 0.03, 20)
	paint(Color("efe8d2"), PAPER).slab(circle(r * 0.86, 20), 0.0, 0.010)
	for i in 7:
		var a := deg_to_rad(-130 + i * 43.3)
		at = here * Transform3D(Basis.from_euler(Vector3(0, 0, -a)), Vector3(sin(a), cos(a), 0) * r * 0.66 + Vector3(0, 0, 0.011))
		paint(Color("24282a"), PAPER).box(Vector3(r * 0.06, r * 0.2, 0.002), 0.0)
	at = here * Transform3D(Basis.from_euler(Vector3(0, 0, -angle)), Vector3(sin(angle), cos(angle), 0) * r * 0.28 + Vector3(0, 0, 0.014))
	paint(Color("24282a"), PAPER).box(Vector3(r * 0.07, r * 0.8, 0.003), 0.0)
	at = here
	return self


## 버섯 모양 비상 단추. +y로 솟는다.
func stop_button(r: float) -> RefCounted:
	paint(Color("c9a227"), PLASTIC).rod(r * 1.5, r * 0.3, 0.004, 16)
	paint(Color("9c2f26"), PLASTIC).lathe([Vector2(r * 0.5, r * 0.3), Vector2(r * 0.5, r * 0.7), Vector2(r, r * 0.8), Vector2(r * 0.95, r * 1.1), Vector2(0, r * 1.3)], 16, 60.0)
	return self


# ---------------------------------------------------------------- 다각형

static func rounded_rect(w: float, d: float, r: float, segs: int = 4) -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner in 4:
		var sx: float = [1.0, -1.0, -1.0, 1.0][corner]
		var sy: float = [1.0, 1.0, -1.0, -1.0][corner]
		for k in segs + 1:
			var a := PI * 0.5 * (corner + float(k) / segs)
			out.append(Vector2(sx * (w * 0.5 - r) + cos(a) * r, sy * (d * 0.5 - r) + sin(a) * r))
	return out


## 꺾인 점들을 둥글려 매끈한 다각형으로.
static func round_poly(points: PackedVector2Array, r: float, segs: int = 4) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := points.size()
	for i in count:
		var p := points[i]
		var a := points[(i + count - 1) % count] - p
		var b := points[(i + 1) % count] - p
		var cut := minf(r, minf(a.length(), b.length()) * 0.48)
		var p0 := p + a.normalized() * cut
		var p1 := p + b.normalized() * cut
		for s in segs + 1:
			var t := float(s) / segs
			out.append(p0.lerp(p, t).lerp(p.lerp(p1, t), t))
	return out


static func circle(r: float, sides: int = 20) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(Vector2.from_angle(TAU * i / sides) * r)
	return out


## 두 원을 감싼 알약 모양(로봇 팔 마디).
static func capsule(a: Vector2, ra: float, b: Vector2, rb: float, segs: int = 9) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in segs * 2:
		points.append(a + Vector2.from_angle(TAU * i / (segs * 2)) * ra)
		points.append(b + Vector2.from_angle(TAU * i / (segs * 2)) * rb)
	var hull := Geometry2D.convex_hull(points)
	hull.resize(hull.size() - 1)
	return hull


## +x를 가리키는 화살표. 가운데가 원점이다.
static func arrow(length: float, width: float, stem: float = 0.42) -> PackedVector2Array:
	var h := length * 0.5
	var neck := h - length * 0.52
	var s := width * stem * 0.5
	return PackedVector2Array([
		Vector2(-h, -s), Vector2(neck, -s), Vector2(neck, -width * 0.5), Vector2(h, 0),
		Vector2(neck, width * 0.5), Vector2(neck, s), Vector2(-h, s),
	])


## +x를 가리키는 꺾쇠.
static func chevron(length: float, width: float, thick: float) -> PackedVector2Array:
	var h := length * 0.5
	return PackedVector2Array([
		Vector2(-h, -width * 0.5), Vector2(-h + thick, -width * 0.5), Vector2(h, 0),
		Vector2(-h + thick, width * 0.5), Vector2(-h, width * 0.5), Vector2(h - thick, 0),
	])
