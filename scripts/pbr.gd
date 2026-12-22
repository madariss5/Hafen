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


# Preproject static boxes into ordinary UVs once instead of performing
# three-axis texture sampling on every road/facade pixel, every frame.
static var _planar_cache:Dictionary={}

static func planar_material(source:StandardMaterial3D)->StandardMaterial3D:
	if not _planar_cache.has(source):
		var material:=source.duplicate() as StandardMaterial3D
		material.uv1_triplanar=false
		material.uv1_world_triplanar=false
		_planar_cache[source]=material
	return _planar_cache[source]

static func sync_planar(source:StandardMaterial3D)->void:
	if not _planar_cache.has(source):
		return
	var copy:StandardMaterial3D=_planar_cache[source]
	copy.albedo_texture=source.albedo_texture
	copy.albedo_color=source.albedo_color
	copy.normal_enabled=source.normal_enabled
	copy.normal_texture=source.normal_texture
	copy.roughness_texture=source.roughness_texture

static func box_uv_mesh(transforms:Array)->ArrayMesh:
	# Explicit unit-cube faces: no RenderingServer mesh readbacks on Android.
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for xf:Transform3D in transforms:
		var normal_basis:=xf.basis.inverse().transposed()
		for n:Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]:
			var u:=Vector3.RIGHT if absf(n.x)<0.5 else Vector3.FORWARD
			var v:=n.cross(u)
			var corners:=[(n-u-v)*0.5,(n+u-v)*0.5,(n+u+v)*0.5,(n-u+v)*0.5]
			var normal:Vector3=(normal_basis*n).normalized()
			var axis:=normal.abs().max_axis_index()
			for i in [0,2,1,0,3,2]:
				var p:Vector3=xf*corners[i]
				var uv:=Vector2(p.z,-p.y) if axis==Vector3.AXIS_X else (Vector2(p.x,p.z) if axis==Vector3.AXIS_Y else Vector2(p.x,-p.y))
				surface.set_normal(normal)
				surface.set_uv(uv)
				surface.add_vertex(p)
	surface.generate_tangents()
	surface.index()
	return surface.commit()
