class_name HexMesh
extends RefCounted
## Flat meshes in the shape of hexes, for marks on the ground of a battle. Tiles that touch share their edges exactly, so
## a marked area shows no lines between its tiles.


## One mesh over these tiles (centres in world units, x and z), each `width` wide.
static func tiles(centres: PackedVector2Array, width: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var corners := Hex.corners()
	for centre in centres:
		for i in 6:
			for point: Vector2 in [centre, centre + corners[i] * width, centre + corners[(i + 1) % 6] * width]:
				tool.add_vertex(Vector3(point.x, 0.0, point.y))
	return tool.commit()


## The shape a unit of this size covers, around its middle. `fill` shrinks the whole shape.
static func footprint(size: int, width: float, fill := 1.0) -> ArrayMesh:
	var centres := PackedVector2Array()
	var middle := Grid.footprint_center(Vector2i.ZERO, size)
	for tile in Grid.new().footprint_tiles(Vector2i.ZERO, size):
		centres.append((Hex.center(tile) - middle) * width * fill)
	return tiles(centres, width * fill)
