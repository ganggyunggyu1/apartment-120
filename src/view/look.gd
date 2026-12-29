extends RefCounted
## 색, 무늬, 재질 한 벌. 모형 파일들이 여기서만 색을 가져다 쓴다. 무늬는 모두 코드로 만든다.
## 주조색은 찬 콩자갈 바닥과 밤, 보조색은 기계의 옅은 녹색과 크림, 강조색은 자홍(눈금과 이상 신호에만).

const Kit := preload("res://src/view/mesh_kit.gd")

# 공장
const CONCRETE := Color("67655f")
const CONCRETE_DARK := Color("6d675e")
const EPOXY := Color("5f7f6c")
const WALL_LOW := Color("64877b")
const WALL_HIGH := Color("d9ccad")
const SAFETY := Color("d8a42e")

# 쇠
const STEEL := Color("b4babb")
const STEEL_DARK := Color("6f777b")
const CHAR := Color("33383b")
const BLACK := Color("1a1d1f")
const COPPER := Color("d57a44")
const COPPER_DARK := Color("8e4b29")

# 기계 칠
const MINT := Color("86ae97")
const MINT_DEEP := Color("4c7564")
const IVORY := Color("e3d5ad")
const IVORY_LIGHT := Color("f1e7ca")
const IVORY_DARK := Color("b9a878")
const OCHRE := Color("d99a35")
const SLATE := Color("59707f")
const TAN := Color("9a8055")
const RUST := Color("7d4a30")

const PELLET := Color("eef0ea")
const PAPER := Color("d8c9a4")
const CARD := Color("b98f5c")
const WOODY := Color("a57c4b")

# 자홍. 기계 눈금과 이상 신호에만 쓴다.
const MAGENTA := Color("ff1f8a")
const MAGENTA_OFF := Color("6d5560")

static var _mats: Dictionary = {}
static var _tex: Dictionary = {}


# ---------------------------------------------------------------- 무늬

static func _noise(kind: int, freq: float, octaves: int, seed_value: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = kind as FastNoiseLite.NoiseType
	n.frequency = freq
	n.fractal_octaves = octaves
	n.seed = seed_value
	return n


## 무늬도 한 번 만들면 적어 두고 다시 읽는다.
static func _keep(name: String, make: Callable) -> ImageTexture:
	var path := "%s/%s_%s.png" % [Kit._folder(), name, Kit._mark("res://src/view/look.gd")]
	var img: Image = null
	if FileAccess.file_exists(path):
		img = Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		img = make.call()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Kit._folder()))
		img.save_png(path)
	img.generate_mipmaps(name.begins_with("n_"))
	_tex[name] = ImageTexture.create_from_image(img)
	return _tex[name]


## 뭉게뭉게한 얼룩
static func cloud() -> ImageTexture:
	if _tex.has("cloud"):
		return _tex.cloud
	return _keep("cloud", func() -> Image: return _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.012, 6, 1994).get_seamless_image(512, 512))


## 고운 알갱이와 점
static func speck() -> ImageTexture:
	if _tex.has("speck"):
		return _tex.speck
	return _keep("speck", func() -> Image: return _noise(FastNoiseLite.TYPE_SIMPLEX, 0.11, 4, 7).get_seamless_image(512, 512))


## 긁힌 자국. 밝을수록 깊다.
static func scratch() -> ImageTexture:
	if _tex.has("scratch"):
		return _tex.scratch
	return _keep("scratch", _draw_scratch)


static func _draw_scratch() -> Image:
	const N := 512
	var data := PackedByteArray()
	data.resize(N * N)
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	for i in 420:
		var p := Vector2(rng.randf() * N, rng.randf() * N)
		var way := Vector2.from_angle(rng.randf() * TAU)
		var bend := rng.randf_range(-0.004, 0.004)
		var length := int(rng.randf_range(20, 170))
		var deep := rng.randf_range(40, 235)
		for s in length:
			var fade := sin(PI * s / length)
			var o := (int(p.y) & (N - 1)) * N + (int(p.x) & (N - 1))
			data[o] = maxi(data[o], int(deep * fade))
			p += way
			way = way.rotated(bend)
	return Image.create_from_data(N, N, false, Image.FORMAT_L8, data)


## 콩자갈(인조석). 한 장이 두 칸이다. 색은 돌의 반사율(선형값), 알파는 돌이 박힌 정도
static func stone() -> ImageTexture:
	if _tex.has("stone"):
		return _tex.stone
	return _keep("stone", _draw_stone)


static func _draw_stone() -> Image:
	const N := 512
	var data := PackedByteArray()
	data.resize(N * N * 4)
	for i in N * N:
		data[i * 4] = 118
		data[i * 4 + 1] = 121
		data[i * 4 + 2] = 121
	var rng := RandomNumberGenerator.new()
	rng.seed = 120
	var tones: Array[Color] = [Color("8d9294"), Color("b9bcb8"), Color("5d6567"), Color("dad9d0"), Color("7a7f7c"), Color("a39a88"), Color("3f474a"), Color("8a9a97"), Color("9d8478"), Color("a8adae")]
	for i in 2600:
		var c := Vector2(rng.randf() * N, rng.randf() * N)
		var r := rng.randf_range(2.6, 5.2) if i > 500 else rng.randf_range(5.0, 9.0)
		var squash := rng.randf_range(0.68, 1.0)
		var turn := Vector2.from_angle(rng.randf() * TAU)
		var tone := tones[rng.randi() % tones.size()].darkened(rng.randf() * 0.12).lerp(Color("7b7e7d"), 0.55)
		var reach := int(r) + 1
		for y in range(-reach, reach + 1):
			for x in range(-reach, reach + 1):
				var d := Vector2(x, y)
				var q := Vector2(d.dot(turn), d.dot(turn.orthogonal()) / squash).length() / r
				if q > 1.0:
					continue
				var o := (((int(c.y) + y) & (N - 1)) * N + ((int(c.x) + x) & (N - 1))) * 4
				var shade := 1.0 - 0.22 * smoothstep(0.55, 1.0, q)
				data[o] = int(tone.r8 * shade)
				data[o + 1] = int(tone.g8 * shade)
				data[o + 2] = int(tone.b8 * shade)
				data[o + 3] = int(255.0 * (1.0 - smoothstep(0.72, 1.0, q)))
	return Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, data)


static func _bump(source: Image, strength: float) -> Image:
	source.convert(Image.FORMAT_RF)
	source.bump_map_to_normal_map(strength)
	source.convert(Image.FORMAT_RGB8)
	return source


## 주물과 두꺼운 칠의 오돌토돌함
static func normal_cast() -> ImageTexture:
	if _tex.has("n_cast"):
		return _tex.n_cast
	return _keep("n_cast", func() -> Image: return _bump(_noise(FastNoiseLite.TYPE_SIMPLEX, 0.05, 4, 21).get_seamless_image(512, 512), 5.0))


## 시멘트와 흙의 거친 겉
static func normal_rough() -> ImageTexture:
	if _tex.has("n_rough"):
		return _tex.n_rough
	return _keep("n_rough", func() -> Image: return _bump(_noise(FastNoiseLite.TYPE_CELLULAR, 0.045, 4, 5).get_seamless_image(512, 512), 9.0))


# ---------------------------------------------------------------- 재질

static func _dress(m: ShaderMaterial) -> ShaderMaterial:
	m.set_shader_parameter("cloud", cloud())
	m.set_shader_parameter("speck", speck())
	m.set_shader_parameter("scratch", scratch())
	m.set_shader_parameter("n_cast", normal_cast())
	m.set_shader_parameter("n_rough", normal_rough())
	return m


static func shader(path: String) -> ShaderMaterial:
	if not _mats.has(path):
		var m := ShaderMaterial.new()
		m.shader = load("res://src/view/shaders/%s.gdshader" % path)
		_mats[path] = _dress(m)
	return _mats[path]


## 기계. 모서리 칠이 벗겨지고 아래쪽에 때가 탄다.
static func paint() -> ShaderMaterial:
	return _surface("machine", 0.75, 0.8, 1.0)


## 물건. 새것이라 깨끗하다.
static func fresh() -> ShaderMaterial:
	return _surface("fresh", 0.0, 0.12, 1.7)


## 벽과 소품. 오래되어 때가 많다.
static func old() -> ShaderMaterial:
	return _surface("old", 0.95, 1.25, 0.55)


## 카메라를 막으면 사라지는 벽과 그 위의 것들
static func wall() -> ShaderMaterial:
	if not _mats.has("wall"):
		var m := new_surface(0.8, 1.15, 0.45)
		m.shader = preload("res://src/view/shaders/surface_fade.gdshader")
		_mats["wall"] = m
	return _mats["wall"]


static func wall_solid() -> ShaderMaterial:
	if not _mats.has("wall_solid"):
		_mats["wall_solid"] = new_surface(0.8, 1.15, 0.45)
	return _mats["wall_solid"]


static func _surface(name: String, wear: float, grime: float, scale: float) -> ShaderMaterial:
	if not _mats.has(name):
		_mats[name] = new_surface(wear, grime, scale)
	return _mats[name]


static func new_surface(wear: float, grime: float, scale: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/view/shaders/surface.gdshader")
	_dress(m)
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("grime", grime)
	m.set_shader_parameter("tex_scale", scale)
	return m


## 결말 장면 등이 따로 쓰는 새 한 벌
static func new_paint() -> ShaderMaterial:
	return new_surface(0.5, 0.8, 0.7)


static func grain() -> ImageTexture:
	return speck()


static func lamp_on() -> StandardMaterial3D:
	if not _mats.has("lamp_on"):
		var m := StandardMaterial3D.new()
		m.albedo_color = MAGENTA.darkened(0.2)
		m.roughness = 0.25
		m.emission_enabled = true
		m.emission = MAGENTA
		m.emission_energy_multiplier = 3.2
		_mats["lamp_on"] = m
	return _mats["lamp_on"]


static func lamp_off() -> StandardMaterial3D:
	if not _mats.has("lamp_off"):
		var m := StandardMaterial3D.new()
		m.albedo_color = MAGENTA_OFF
		m.roughness = 0.22
		_mats["lamp_off"] = m
	return _mats["lamp_off"]


## 책상 깔판 위의 또렷한 그림자 한 장
static func shadow() -> StandardMaterial3D:
	if not _mats.has("shadow"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.03, 0.03, 0.035, 0.72)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["shadow"] = m
	return _mats["shadow"]


## 투명한 덮개
static func glass() -> StandardMaterial3D:
	if not _mats.has("glass"):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.75, 0.88, 0.86, 0.16)
		m.roughness = 0.05
		m.metallic = 0.1
		m.metallic_specular = 0.8
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["glass"] = m
	return _mats["glass"]
