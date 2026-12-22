extends RefCounted
## Split the generated road geometry into spatial batches *after* normals,
## tangents and UVs have been calculated. No mesh/texture simplification and
## no RenderingServer readback: consume SurfaceTool's CPU-side arrays.
const TILE:=160.0

static func partition(source:Array)->Dictionary:
	var vertices:PackedVector3Array=source[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=source[Mesh.ARRAY_NORMAL]
	var tangents:PackedFloat32Array=source[Mesh.ARRAY_TANGENT]
	var uvs:PackedVector2Array=source[Mesh.ARRAY_TEX_UV]
	var indices:PackedInt32Array=source[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices.resize(vertices.size())
		for i in range(indices.size()):
			indices[i]=i
	var cells:Dictionary={}
	for i in range(0,indices.size(),3):
		var center:Vector3=(vertices[indices[i]]+vertices[indices[i+1]]+vertices[indices[i+2]])/3.0
		var cell:=Vector2i(floori(center.x/TILE),floori(center.z/TILE))
		if not cells.has(cell):
			cells[cell]=[]
		cells[cell].append(indices[i])
		cells[cell].append(indices[i+1])
		cells[cell].append(indices[i+2])
	var chunks:Array[Dictionary]=[]
	var triangles:=0
	for cell in cells:
		var vert:=PackedVector3Array()
		var norm:=PackedVector3Array()
		var tan:=PackedFloat32Array()
		var uv:=PackedVector2Array()
		var ind:=PackedInt32Array()
		var remap:Dictionary={}
		for index:int in cells[cell]:
			if not remap.has(index):
				remap[index]=vert.size()
				vert.append(vertices[index])
				norm.append(normals[index])
				uv.append(uvs[index])
				for component in range(4):
					tan.append(tangents[index*4+component])
			ind.append(remap[index])
		var arrays:Array=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vert
		arrays[Mesh.ARRAY_NORMAL]=norm
		arrays[Mesh.ARRAY_TANGENT]=tan
		arrays[Mesh.ARRAY_TEX_UV]=uv
		arrays[Mesh.ARRAY_INDEX]=ind
		var bounds:=AABB(vert[0],Vector3.ZERO)
		for point in vert:
			bounds=bounds.expand(point)
		chunks.append({"tile":cell,"arrays":arrays,"bounds":bounds,"triangles":ind.size()/3})
		triangles+=ind.size()/3
	return {"chunks":chunks,"triangles":triangles,"source_triangles":indices.size()/3}

# Merge intersecting routes of the same material inside one tile. This
# retains culling precision without separate draw calls for every route.
static func mesh_for(parts:Array)->ArrayMesh:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var tangents:=PackedFloat32Array()
	var uvs:=PackedVector2Array()
	var indices:=PackedInt32Array()
	for arr:Array in parts:
		var offset:=vertices.size()
		vertices.append_array(arr[Mesh.ARRAY_VERTEX])
		normals.append_array(arr[Mesh.ARRAY_NORMAL])
		tangents.append_array(arr[Mesh.ARRAY_TANGENT])
		uvs.append_array(arr[Mesh.ARRAY_TEX_UV])
		for index:int in arr[Mesh.ARRAY_INDEX]:
			indices.append(offset+index)
	var arrays:Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TANGENT]=tangents
	arrays[Mesh.ARRAY_TEX_UV]=uvs
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func collision_faces(source:Array)->PackedVector3Array:
	var vertices:PackedVector3Array=source[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=source[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		return vertices
	var faces:=PackedVector3Array()
	faces.resize(indices.size())
	for i in range(indices.size()):
		faces[i]=vertices[indices[i]]
	return faces
