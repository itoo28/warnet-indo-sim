class_name NavGridManager
extends Node

const CELL_SIZE: float = 0.5
const ORIGIN_X: float = -7.0
const ORIGIN_Z: float = -6.0
const GRID_W: int = 28 # -7.0 .. +7.0
const GRID_H: int = 38 # -6.0 .. +13.0

var astar := AStarGrid2D.new()


func _ready() -> void:
	add_to_group("nav_grid")
	astar.region = Rect2i(0, 0, GRID_W, GRID_H)
	astar.cell_size = Vector2(CELL_SIZE, CELL_SIZE)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	EventBus.nav_grid_dirty.connect(rebuild_grid)
	call_deferred("rebuild_grid")


func world_to_cell(pos: Vector3) -> Vector2i:
	var cx: int = int(floor((pos.x - ORIGIN_X) / CELL_SIZE))
	var cz: int = int(floor((pos.z - ORIGIN_Z) / CELL_SIZE))
	return Vector2i(clampi(cx, 0, GRID_W - 1), clampi(cz, 0, GRID_H - 1))


func cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3(
		ORIGIN_X + (float(cell.x) + 0.5) * CELL_SIZE,
		0.0,
		ORIGIN_Z + (float(cell.y) + 0.5) * CELL_SIZE
	)


func rebuild_grid() -> void:
	astar.fill_solid_region(astar.region, false)

	# Interior ruko perimeter walls: X = -6, X = +6, Z = -6, Z = +6 (doorway X = -1.2..+1.2)
	for x in range(GRID_W):
		for z in range(GRID_H):
			var w: Vector3 = cell_to_world(Vector2i(x, z))
			# Side walls for interior depth
			if w.z >= -6.0 and w.z <= 6.25:
				if w.x <= -5.75 or w.x >= 5.75:
					astar.set_point_solid(Vector2i(x, z), true)
			# Back wall
			if w.z <= -5.5:
				astar.set_point_solid(Vector2i(x, z), true)
			# Front shopfront glass wall except entrance doorway
			if absf(w.z - 6.0) < 0.35 and absf(w.x) > 1.05:
				astar.set_point_solid(Vector2i(x, z), true)
			# Back bedroom partition wall
			if w.x <= -2.4 and w.z <= -2.75:
				astar.set_point_solid(Vector2i(x, z), true)

	# Block operator desk footprint: center (-3.8, 3.3), approx X: -5.2..-2.5, Z: 2.3..4.3
	_mark_world_rect_solid(Rect2(-5.2, 2.3, 2.7, 2.0))

	# Block all placed PC stations & cooling units (leave seat access point open!)
	for station in GameState.stations:
		if is_instance_valid(station):
			var p: Vector3 = station.global_position
			_mark_world_rect_solid(Rect2(p.x - 0.55, p.z - 0.55, 1.1, 1.1))

	for unit in GameState.cooling_units:
		if is_instance_valid(unit):
			var p: Vector3 = unit.global_position
			_mark_world_rect_solid(Rect2(p.x - 0.35, p.z - 0.35, 0.7, 0.7))


func _mark_world_rect_solid(rect: Rect2) -> void:
	var min_c: Vector2i = world_to_cell(Vector3(rect.position.x, 0.0, rect.position.y))
	var max_c: Vector2i = world_to_cell(Vector3(rect.end.x, 0.0, rect.end.y))
	for x in range(min_c.x, max_c.x + 1):
		for z in range(min_c.y, max_c.y + 1):
			astar.set_point_solid(Vector2i(x, z), true)


func get_world_path(from_pos: Vector3, to_pos: Vector3) -> PackedVector3Array:
	var start_c: Vector2i = _find_nearest_walkable(world_to_cell(from_pos))
	var end_c: Vector2i = _find_nearest_walkable(world_to_cell(to_pos))
	var id_path: Array[Vector2i] = astar.get_id_path(start_c, end_c)
	var result := PackedVector3Array()
	for c in id_path:
		result.append(cell_to_world(c))
	if result.is_empty():
		result.append(to_pos)
	else:
		result[result.size() - 1] = Vector3(to_pos.x, 0.0, to_pos.z)
	return result


func _find_nearest_walkable(cell: Vector2i) -> Vector2i:
	if not astar.is_point_solid(cell):
		return cell
	for radius in range(1, 6):
		for dx in range(-radius, radius + 1):
			for dz in range(-radius, radius + 1):
				var candidate := Vector2i(clampi(cell.x + dx, 0, GRID_W - 1), clampi(cell.y + dz, 0, GRID_H - 1))
				if not astar.is_point_solid(candidate):
					return candidate
	return cell
