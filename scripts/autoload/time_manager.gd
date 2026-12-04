extends Node

const START_HOUR: float = 8.0
const LAST_ORDER_HOUR: float = 21.5
const END_HOUR: float = 23.0
const REAL_SECONDS_PER_GAME_HOUR: float = 24.0

var current_time_hours: float = START_HOUR
var is_paused: bool = false
var _last_emitted_minute: int = -1


func _ready() -> void:
	_emit_time()


func _process(delta: float) -> void:
	if is_paused or GameState.is_ui_open:
		return

	var prev_hour: float = current_time_hours
	current_time_hours += delta / REAL_SECONDS_PER_GAME_HOUR

	if prev_hour < LAST_ORDER_HOUR and current_time_hours >= LAST_ORDER_HOUR and GameState.is_shop_open:
		EventBus.toast_requested.emit("Sudah jam 21:30 — pelanggan baru tidak masuk lagi.", "info")

	if current_time_hours >= END_HOUR:
		current_time_hours = END_HOUR
		is_paused = true
		EventBus.toast_requested.emit("Sudah jam 23:00! Saatnya istirahat di kasur ruang belakang.", "warning")

	var minute_now: int = get_minute()
	if minute_now != _last_emitted_minute:
		_emit_time()


func reset_day() -> void:
	current_time_hours = START_HOUR
	is_paused = false
	_last_emitted_minute = -1
	_emit_time()


func get_hour() -> int:
	return int(floor(current_time_hours))


func get_minute() -> int:
	return int(floor((current_time_hours - floor(current_time_hours)) * 60.0))


func get_time_string() -> String:
	return "%02d:%02d" % [get_hour(), get_minute()]


func get_day_progress() -> float:
	return clampf((current_time_hours - START_HOUR) / (END_HOUR - START_HOUR), 0.0, 1.0)


func is_late_for_new_customers() -> bool:
	return current_time_hours >= LAST_ORDER_HOUR


func can_sleep() -> bool:
	if current_time_hours >= 18.0:
		return true
	if not GameState.is_shop_open and GameState.active_customers.is_empty():
		return true
	return false


func _emit_time() -> void:
	_last_emitted_minute = get_minute()
	EventBus.time_updated.emit(get_hour(), _last_emitted_minute, get_day_progress())
