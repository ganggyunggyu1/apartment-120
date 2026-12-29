extends Node3D
## 천장 집게. 기계를 내려놓고, 치운 기계와 집은 물건을 들고 올라가고, 옮기는 기계를 붙들고 간다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")

enum Job { DROP, LIFT, CARRY }

var job := Job.DROP
var cargo: Node3D = null      ## 들고 올라갈 것. 올라가면 같이 사라진다
var follow: Node3D = null     ## 옮기는 기계(BuildingVisual). 내려놓을 때까지 붙어 간다
var rest_y := 0.0
var time := 0.0

static var _meshes: Dictionary = {}


func setup(width: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _mesh(width)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## 끝났으면 true.
func advance(delta: float) -> bool:
	time += delta
	if job == Job.CARRY:
		if follow != null and is_instance_valid(follow) and follow.is_moving():
			position = follow.grip() + Vector3(0, rest_y, 0)
			time = 0.0
			return false
		position.y = rest_y + 26.0 * time * time
		return time > 0.65
	if job == Job.DROP:
		var fall := clampf(time / 0.28, 0.0, 1.0)
		var up := maxf(0.0, time - 0.30)
		position.y = rest_y + 1.1 * (1.0 - fall) * (1.0 - fall) + 26.0 * up * up
		return time > 0.95
	var rise := maxf(0.0, time - 0.05)
	position.y = rest_y + 24.0 * rise * rise
	if cargo != null:
		cargo.position.y = position.y - rest_y
	return time > 0.70


static func _mesh(width: float) -> ArrayMesh:
	if _meshes.has(width):
		return _meshes[width]
	var k := Kit.new()
	var r := width * 0.5
	k.move(Vector3(0, 0.20, 0)).paint(Look.STEEL_DARK, Kit.STEEL).rod(0.014, 16.0, 0.002, 8)
	k.move(Vector3(0, 0.10, 0)).paint(Look.OCHRE, Kit.PAINT).rod(r * 0.36, 0.14, 0.03, 18)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var out := Vector3(cos(a), 0, sin(a))
		k.home().paint(Look.STEEL_DARK, Kit.CAST)
		k.tube(PackedVector3Array([out * r * 0.25 + Vector3(0, 0.15, 0), out * r * 0.9 + Vector3(0, 0.10, 0), out * r + Vector3(0, -0.06, 0), out * r * 0.86 + Vector3(0, -0.20, 0)]), 0.035 * (0.6 + width * 0.4), 8)
	_meshes[width] = k.build(Look.paint())
	return _meshes[width]
