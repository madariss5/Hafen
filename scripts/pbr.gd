class_name Pbr
extends RefCounted

static var _cache := {}
static var _texture_cache:Dictionary = {}

static func material(kind: String, tint: Color = Color.WHITE, triplanar: bool = true) -> StandardMaterial3D:
	var key := kind + tint.to_html() + str(triplanar)
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	var diff := _tex(kind, "diff")
	var nor := _tex(kind, "nor_gl")
	var rough := _tex(kind, "rough")
	if diff:
		mat.albedo_texture = diff
		mat.albedo_color = tint
	else:
		mat.albedo_color = tint
	if nor:
		mat.normal_enabled = true
		mat.normal_texture = nor
		mat.normal_scale = 0.72
	if rough:
		mat.roughness_texture = rough
		mat.roughness = 1.0
	else:
		mat.roughness = 0.82
	mat.metallic = 0.0
	if triplanar:
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		# Sharper axis selection reduces visible blending across planar faces.
		mat.uv1_triplanar_sharpness = 8.0
		mat.uv1_scale = Vector3.ONE * (0.32 if kind in ["brick","concrete","plaster"] else 0.19)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat

static func _tex(kind: String, channel: String) -> Texture2D:
	var key:=kind+":"+channel
	if _texture_cache.has(key):
		return _texture_cache[key] as Texture2D
	var res := "4k" if kind in ["asphalt", "concrete", "brick"] else "2k"
	for ext in ["jpg", "png"]:
		var path := "res://assets/textures/%s_%s_%s.%s" % [kind, channel, res, ext]
		if ResourceLoader.exists(path):
			var texture:=load(path) as Texture2D
			_texture_cache[key]=texture
			return texture
	_texture_cache[key]=null
	return null
