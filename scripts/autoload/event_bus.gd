extends Node

signal money_changed(new_amount: int, delta: int)
signal rating_changed(new_rating: float)
signal shop_open_changed(is_open: bool)
signal stations_changed()
signal queue_changed()
signal comfort_changed(comfort: float)
signal day_changed(day: int)
signal time_updated(hour: int, minute: int, normalized_day: float)
signal day_ended(summary: Dictionary)
signal toast_requested(message: String, kind: String)
signal operator_os_requested(open: bool)
signal delivery_ordered(item_id: String)
signal nav_grid_dirty()
signal lighting_toggled(is_on: bool)
signal internet_upgraded(new_tier: int)


func _ready() -> void:
	_ensure_input_actions()


func _ensure_input_actions() -> void:
	var key_map: Dictionary = {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT],
		"jump": [KEY_SPACE],
		"interact": [KEY_E],
		"relocate": [KEY_G],
		"rotate_item": [KEY_R],
		"cancel_action": [KEY_Q],
	}
	for action_name in key_map.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		var existing: Array[InputEvent] = InputMap.action_get_events(action_name)
		if existing.is_empty():
			for keycode in key_map[action_name]:
				var ev := InputEventKey.new()
				ev.physical_keycode = keycode
				InputMap.action_add_event(action_name, ev)

