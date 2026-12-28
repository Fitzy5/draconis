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


## A line `thickness` wide around these tiles together, just inside their outer edge. `origin`: the point that becomes (0, 0).
static func outline(area: Array[Vector2i], width: float, thickness: float, origin := Vector2.ZERO) -> ArrayMesh:
	var inside: Dictionary[Vector2i, bool] = {}
	for tile in area:
		inside[tile] = true
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var corners := Hex.corners()
	var inset := thickness / width / sin(PI / 3.0) # along a side or towards the centre: both leave the edge at 60 degrees
	for tile in inside:
		var open: Array[bool] = [] # which sides are on the outer edge; side i goes from corner i to corner i + 1
		for i in 6:
			open.append(not inside.has(tile + Hex.STEPS[tile.y & 1][(i + 5) % 6])) # side 0 faces the last step
		for i in 6:
			if not open[i]:
				continue
			var from := corners[i]
			var to := corners[(i + 1) % 6]
			# The line bends at the centre when the next side is open too, and else runs on into the next tile.
			var from_inner := from + (-from if open[(i + 5) % 6] else corners[(i + 5) % 6] - from).normalized() * inset
			var to_inner := to + (-to if open[(i + 1) % 6] else corners[(i + 2) % 6] - to).normalized() * inset
			for point: Vector2 in [from, to, to_inner, from, to_inner, from_inner]:
				var at := (Hex.center(tile) + point) * width - origin
				tool.add_vertex(Vector3(at.x, 0.0, at.y))
	return tool.commit()
