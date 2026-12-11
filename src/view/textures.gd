extends RefCounted
## Shared procedural textures (seamless noise and a normal map made from it).

static var _noise: NoiseTexture2D
static var _normal: NoiseTexture2D


static func _make(seed_value: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.011
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 5
	n.seed = seed_value
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = n
	return tex


static func noise() -> NoiseTexture2D:
	if _noise == null:
		_noise = _make(7)
	return _noise


static func normal_map() -> NoiseTexture2D:
	if _normal == null:
		_normal = _make(23)
		_normal.as_normal_map = true
		_normal.bump_strength = 5.0
	return _normal
