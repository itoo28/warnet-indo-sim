class_name CustomerManager
extends Node

const QUEUE_SLOTS: Array[Vector3] = [
	Vector3(-2.05, 0.0, 3.25),
	Vector3(-1.35, 0.0, 3.85),
	Vector3(-0.65, 0.0, 4.40),
]

const SPAWN_POINTS: Array[Vector3] = [
	Vector3(-11.0, 0.0, 10.1),
	Vector3(11.0, 0.0, 10.1),
]

var npc_scene: PackedScene = preload("res://scenes/npc/customer_npc.tscn")
var spawn_timer: float = 3.0


func _ready() -> void:
	EventBus.shop_open_changed.connect(_on_shop_open_changed)


func _on_shop_open_changed(is_open: bool) -> void:
	if is_open:
		spawn_timer = minf(spawn_timer, 2.2)


func _process(delta: float) -> void:
	if not GameState.is_shop_open or GameState.is_ui_open or TimeManager.is_late_for_new_customers():
		return
	if not GameState.has_any_ready_station():
		return

	spawn_timer -= delta
	if spawn_timer <= 0.0:
		_try_spawn_customer()
		spawn_timer = _compute_next_interval()


func _compute_next_interval() -> float:
	var net_mult: float = float(ItemCatalog.get_internet_info(GameState.internet_tier)["spawn_mult"])
	var rating_mult: float = clampf(GameState.rating / 3.0, 0.65, 1.75)
	var base: float = 11.0 / (net_mult * rating_mult)
	return clampf(randf_range(base * 0.75, base * 1.25), 4.0, 15.0)


func _try_spawn_customer() -> void:
	var ready_pcs: int = GameState.get_complete_station_count()
	var max_allowed: int = ready_pcs + 2
	if GameState.active_customers.size() >= max_allowed:
		return

	var counter_bound: int = 0
	for c in GameState.active_customers:
		if is_instance_valid(c) and (c.state == CustomerNPC.State.WALK_TO_COUNTER or c.state == CustomerNPC.State.WAIT_BILLING):
			counter_bound += 1
	if counter_bound >= QUEUE_SLOTS.size():
		return

	var queue_idx: int = clampi(counter_bound, 0, QUEUE_SLOTS.size() - 1)
	var spawn_pos: Vector3 = SPAWN_POINTS.pick_random()
	var exit_pos: Vector3 = SPAWN_POINTS[1] if spawn_pos == SPAWN_POINTS[0] else SPAWN_POINTS[0]

	var npc := npc_scene.instantiate() as CustomerNPC
	npc.setup_profile(QUEUE_SLOTS[queue_idx], exit_pos)
	var container: Node = get_tree().current_scene.get_node_or_null("Customers")
	if container == null:
		container = get_tree().current_scene
	container.add_child(npc)
	npc.global_position = spawn_pos
