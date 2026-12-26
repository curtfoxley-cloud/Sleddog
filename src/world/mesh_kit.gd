class_name MeshKit
extends RefCounted
## Builds smooth low-poly meshes from code. Colours are stored per vertex.

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


## Sweeps an ellipse along a path. Each ring is [center, radius_x, radius_y].
## `paint` receives (ring fraction 0..1, normal) and returns a Color. A plain
## Color also works.
func loft(rings: Array, sides: int, paint: Variant, up := Vector3.UP) -> MeshKit:
	var base := _vertices.size()
	var count := rings.size()
	for i in count:
		var center: Vector3 = rings[i][0]
		var before: Vector3 = rings[maxi(i - 1, 0)][0]
		var after: Vector3 = rings[mini(i + 1, count - 1)][0]
		var along := (after - before).normalized()
		var side := along.cross(up)
		side = Vector3.RIGHT if side.length_squared() < 0.0001 else side.normalized()
		var top := side.cross(along).normalized()
		var rx: float = maxf(rings[i][1], 0.0005)
		var ry: float = maxf(rings[i][2], 0.0005)
		var r0: float = (rings[maxi(i - 1, 0)][1] + rings[maxi(i - 1, 0)][2]) * 0.5
		var r1: float = (rings[mini(i + 1, count - 1)][1] + rings[mini(i + 1, count - 1)][2]) * 0.5
		var taper := (r0 - r1) / maxf(before.distance_to(after), 0.001)
		for j in sides:
			var a := TAU * j / sides
			var normal := (side * cos(a) / rx + top * sin(a) / ry).normalized()
			normal = (normal + along * clampf(taper, -3.0, 3.0)).normalized()
			_vertices.append(center + side * cos(a) * rx + top * sin(a) * ry)
			_normals.append(normal)
			_colors.append(paint.call(float(i) / maxi(count - 1, 1), normal) if paint is Callable else paint)
	for i in count - 1:
		for j in sides:
			var k := (j + 1) % sides
			_tri(base + i * sides + j, base + i * sides + k, base + (i + 1) * sides + j)
			_tri(base + i * sides + k, base + (i + 1) * sides + k, base + (i + 1) * sides + j)
	return self


func ball(center: Vector3, radius: Vector3, paint: Variant, rings := 6, sides := 8) -> MeshKit:
	var path := []
	for i in rings + 1:
		var a := PI * i / rings
		path.append([center + Vector3(0, 0, cos(a) * radius.z), sin(a) * radius.x, sin(a) * radius.y])
	return loft(path, sides, paint)


func rod(from: Vector3, to: Vector3, radius: float, color: Color, sides := 5) -> MeshKit:
	return loft([[from, 0.0, 0.0], [from, radius, radius], [to, radius, radius], [to, 0.0, 0.0]], sides, color, _side_up(from, to))


func box(center: Vector3, size: Vector3, color: Color) -> MeshKit:
	for axis in 3:
		for direction: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = direction
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 0.5
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = 0.5
			quad(center + (n * 0.5 - u - v) * size, center + (n * 0.5 + u - v) * size, center + (n * 0.5 + u + v) * size, center + (n * 0.5 - u + v) * size, n, color)
	return self


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> MeshKit:
	var base := _vertices.size()
	for p: Vector3 in [a, b, c, d]:
		_vertices.append(p)
		_normals.append(normal)
		_colors.append(color)
	_tri(base, base + 1, base + 2)
	_tri(base, base + 2, base + 3)
	return self


func quad_blend(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, colors: Array) -> MeshKit:
	var base := _vertices.size()
	quad(a, b, c, d, normal, Color.WHITE)
	for i in 4:
		_colors[base + i] = colors[i]
	return self


func triangle(a: Vector3, b: Vector3, c: Vector3, colors: Array, normal := Vector3.ZERO) -> MeshKit:
	var base := _vertices.size()
	var n := normal if normal != Vector3.ZERO else (c - a).cross(b - a).normalized()
	for i in 3:
		_vertices.append([a, b, c][i])
		_normals.append(n)
		_colors.append(colors[i])
	_tri(base, base + 1, base + 2)
	return self


func build(material: Material = null) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material if material else painted())
	return mesh


static var _painted: StandardMaterial3D

## Shared matte material that shows vertex colours.
static func painted() -> StandardMaterial3D:
	if _painted == null:
		_painted = StandardMaterial3D.new()
		_painted.vertex_color_use_as_albedo = true
		_painted.vertex_color_is_srgb = true
		_painted.roughness = 0.95
		_painted.metallic_specular = 0.15
	return _painted


static func _side_up(from: Vector3, to: Vector3) -> Vector3:
	return Vector3.FORWARD if absf((to - from).normalized().y) > 0.9 else Vector3.UP


## Adds a triangle and flips it if needed. Godot shows clockwise faces.
func _tri(a: int, b: int, c: int) -> void:
	var face := (_vertices[b] - _vertices[a]).cross(_vertices[c] - _vertices[a])
	if face.dot(_normals[a] + _normals[b] + _normals[c]) > 0.0:
		_indices.append_array([a, c, b])
	else:
		_indices.append_array([a, b, c])
