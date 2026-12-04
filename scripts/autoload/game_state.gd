extends Node

var money: int = 4000000
var day: int = 1
var rating: float = 3.2
var is_shop_open: bool = false
var is_ui_open: bool = false
var internet_tier: int = 0
var daily_rent: int = 120000
var lights_on: bool = true

var stations: Array[Node] = []
var cooling_units: Array[Node] = []
var trash_items: Array[Node] = []
var waiting_customers: Array[Node] = []
var active_customers: Array[Node] = []
var today_transactions: Array[Dictionary] = []

var today_revenue: int = 0
var today_expenses: int = 0
var today_customers_served: int = 0
var today_customers_missed: int = 0
var today_trash_cleaned: int = 0

var _next_station_number: int = 1


func add_money(amount: int, is_revenue: bool = true) -> void:
	money += amount
	if is_revenue and amount > 0:
		today_revenue += amount
	EventBus.money_changed.emit(money, amount)


func spend_money(amount: int, track_expense: bool = true) -> bool:
	if money < amount:
		EventBus.toast_requested.emit("Saldo tidak cukup! Butuh " + ItemCatalog.format_rupiah(amount), "error")
		return false
	money -= amount
	if track_expense:
		today_expenses += amount
	EventBus.money_changed.emit(money, -amount)
	return true


func adjust_rating(delta: float) -> void:
	rating = clampf(rating + delta, 1.0, 5.0)
	EventBus.rating_changed.emit(rating)


func has_any_ready_station() -> bool:
	for s in stations:
		if is_instance_valid(s) and s.is_complete():
			return true
	return false


func set_shop_open(open: bool) -> void:
	if is_shop_open == open:
		return
	if open and not has_any_ready_station():
		EventBus.toast_requested.emit("Minimal 1 bilik PC harus lengkap (Meja+Monitor+CPU+KB/Mouse+Kursi) sebelum buka!", "warning")
		return
	is_shop_open = open
	EventBus.shop_open_changed.emit(is_shop_open)
	if is_shop_open:
		EventBus.toast_requested.emit("Warnet BUKA! Pelanggan segera berdatangan.", "success")
	else:
		EventBus.toast_requested.emit("Warnet TUTUP. Pelanggan baru tidak akan masuk.", "info")


func set_ui_open(open: bool) -> void:
	is_ui_open = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func register_station(station: Node) -> String:
	if station in stations:
		return station.station_code
	var code: String = "PC-%02d" % _next_station_number
	_next_station_number += 1
	stations.append(station)
	EventBus.stations_changed.emit()
	EventBus.comfort_changed.emit(get_room_comfort())
	EventBus.nav_grid_dirty.emit()
	return code


func unregister_station(station: Node) -> void:
	if station in stations:
		stations.erase(station)
		EventBus.stations_changed.emit()
		EventBus.comfort_changed.emit(get_room_comfort())
		EventBus.nav_grid_dirty.emit()


func register_cooling(unit: Node) -> void:
	if not (unit in cooling_units):
		cooling_units.append(unit)
		EventBus.comfort_changed.emit(get_room_comfort())
		EventBus.nav_grid_dirty.emit()


func unregister_cooling(unit: Node) -> void:
	if unit in cooling_units:
		cooling_units.erase(unit)
		EventBus.comfort_changed.emit(get_room_comfort())
		EventBus.nav_grid_dirty.emit()


func register_trash(trash: Node) -> void:
	if not (trash in trash_items):
		trash_items.append(trash)
		EventBus.comfort_changed.emit(get_room_comfort())


func unregister_trash(trash: Node) -> void:
	if trash in trash_items:
		trash_items.erase(trash)
		EventBus.comfort_changed.emit(get_room_comfort())


func add_waiting_customer(npc: Node) -> void:
	if not (npc in waiting_customers):
		waiting_customers.append(npc)
		EventBus.queue_changed.emit()


func remove_waiting_customer(npc: Node) -> void:
	if npc in waiting_customers:
		waiting_customers.erase(npc)
		EventBus.queue_changed.emit()


func register_active_customer(npc: Node) -> void:
	if not (npc in active_customers):
		active_customers.append(npc)


func unregister_active_customer(npc: Node) -> void:
	if npc in active_customers:
		active_customers.erase(npc)


func get_available_stations() -> Array[Node]:
	var list: Array[Node] = []
	for s in stations:
		if is_instance_valid(s) and s.is_available():
			list.append(s)
	return list


func get_complete_station_count() -> int:
	var count: int = 0
	for s in stations:
		if is_instance_valid(s) and s.is_complete():
			count += 1
	return count


func get_active_station_count() -> int:
	var count: int = 0
	for s in stations:
		if is_instance_valid(s) and s.is_occupied:
			count += 1
	return count


func find_best_station_for(prefer_gaming: bool) -> Node:
	var avail: Array[Node] = get_available_stations()
	if avail.is_empty():
		return null
	avail.sort_custom(func(a, b):
		if prefer_gaming:
			return a.spec_score > b.spec_score
		return a.spec_score < b.spec_score
	)
	return avail[0]


func assign_customer_to_station(npc: Node, station: Node) -> bool:
	if not is_instance_valid(npc) or not is_instance_valid(station):
		return false
	if not station.is_complete():
		EventBus.toast_requested.emit(station.station_code + " belum lengkap part PC-nya!", "warning")
		return false
	if not station.is_available():
		EventBus.toast_requested.emit(station.station_code + " sedang dipakai!", "warning")
		return false

	var pkg: Dictionary = npc.requested_package
	var price: int = ItemCatalog.calculate_package_price(station.hourly_rate, pkg)
	add_money(price, true)
	today_customers_served += 1
	log_transaction(station.station_code, npc.customer_name, pkg["label"], price)

	remove_waiting_customer(npc)
	station.start_billing(npc, pkg, price)
	npc.assign_station(station)

	EventBus.toast_requested.emit(
		"%s masuk %s (%s) +%s" % [npc.customer_name, station.station_code, pkg["label"], ItemCatalog.format_rupiah(price)],
		"success"
	)
	EventBus.stations_changed.emit()
	return true


func add_extra_time_to_station(station: Node) -> bool:
	if not is_instance_valid(station) or not station.is_occupied:
		return false
	var extra_price: int = ItemCatalog.calculate_package_price(station.hourly_rate, ItemCatalog.BILLING_PACKAGES[0])
	station.extend_billing(ItemCatalog.BILLING_PACKAGES[0]["real_seconds"], extra_price)
	add_money(extra_price, true)
	var cname: String = station.current_customer.customer_name if is_instance_valid(station.current_customer) else "Pelanggan"
	log_transaction(station.station_code, cname, "+Tambah 1 Jam", extra_price)
	EventBus.toast_requested.emit("%s tambah billing +1 Jam (+%s)" % [station.station_code, ItemCatalog.format_rupiah(extra_price)], "success")
	EventBus.stations_changed.emit()
	return true


func log_transaction(station_code: String, customer_name: String, package_label: String, amount: int) -> void:
	today_transactions.push_front({
		"time": TimeManager.get_time_string(),
		"station": station_code,
		"customer": customer_name,
		"label": package_label,
		"amount": amount,
	})
	if today_transactions.size() > 30:
		today_transactions.resize(30)


func order_item(item_id: String) -> bool:
	var item: Dictionary = ItemCatalog.get_item(item_id)
	if item.is_empty():
		return false
	if not spend_money(int(item["price"]), true):
		return false
	EventBus.delivery_ordered.emit(item_id)
	EventBus.toast_requested.emit("Kurir mengantar: " + item["name"] + " ke teras depan!", "success")
	return true


func order_cart(cart_items: Array[String]) -> bool:
	if cart_items.is_empty():
		return false
	var total: int = 0
	for id in cart_items:
		var item: Dictionary = ItemCatalog.get_item(id)
		if not item.is_empty():
			total += int(item["price"])
	if not spend_money(total, true):
		return false
	for id in cart_items:
		EventBus.delivery_ordered.emit(id)
	EventBus.toast_requested.emit("Checkout berhasil! %d paket kardus diantar kurir ke Zona Kurir!" % cart_items.size(), "success")
	return true


func upgrade_internet() -> bool:
	var next_tier: int = internet_tier + 1
	if next_tier >= ItemCatalog.INTERNET_TIERS.size():
		EventBus.toast_requested.emit("Paket internet sudah level maksimal!", "info")
		return false
	var info: Dictionary = ItemCatalog.INTERNET_TIERS[next_tier]
	if not spend_money(int(info["price"]), true):
		return false
	internet_tier = next_tier
	EventBus.internet_upgraded.emit(internet_tier)
	EventBus.toast_requested.emit("Internet di-upgrade ke " + info["name"] + "!", "success")
	return true


func get_room_comfort() -> float:
	var base: float = 42.0
	for c in cooling_units:
		if is_instance_valid(c):
			base += float(c.comfort_bonus)
	for s in stations:
		if is_instance_valid(s):
			base += float(s.comfort_bonus)
	var trash_penalty: float = float(trash_items.size()) * 7.5
	return clampf(base - trash_penalty, 5.0, 100.0)


func get_daily_electricity_cost() -> int:
	var total: int = 20000
	for s in stations:
		if is_instance_valid(s):
			total += int(s.daily_power_cost)
	for c in cooling_units:
		if is_instance_valid(c):
			total += int(c.daily_power_cost)
	return total


func get_daily_internet_cost() -> int:
	return int(ItemCatalog.get_internet_info(internet_tier)["daily_cost"])


func end_current_day() -> Dictionary:
	is_shop_open = false
	EventBus.shop_open_changed.emit(false)

	var electricity: int = get_daily_electricity_cost()
	var internet_bill: int = get_daily_internet_cost()
	var total_bills: int = electricity + internet_bill + daily_rent

	money -= total_bills
	EventBus.money_changed.emit(money, -total_bills)

	var summary: Dictionary = {
		"day": day,
		"revenue": today_revenue,
		"shopping_expenses": today_expenses,
		"electricity": electricity,
		"internet": internet_bill,
		"rent": daily_rent,
		"total_bills": total_bills,
		"net_profit": today_revenue - total_bills,
		"customers_served": today_customers_served,
		"customers_missed": today_customers_missed,
		"trash_cleaned": today_trash_cleaned,
		"rating": rating,
		"ending_balance": money,
	}
	TimeManager.is_paused = true
	set_ui_open(true)
	EventBus.day_ended.emit(summary)
	return summary


func start_next_day() -> void:
	for npc in active_customers.duplicate():
		if is_instance_valid(npc):
			npc.queue_free()
	active_customers.clear()
	waiting_customers.clear()
	for s in stations:
		if is_instance_valid(s):
			s.force_clear()

	day += 1
	today_revenue = 0
	today_expenses = 0
	today_customers_served = 0
	today_customers_missed = 0
	today_trash_cleaned = 0
	today_transactions.clear()

	TimeManager.reset_day()
	set_ui_open(false)
	EventBus.day_changed.emit(day)
	EventBus.queue_changed.emit()
	EventBus.stations_changed.emit()
	EventBus.toast_requested.emit("Selamat pagi! Hari ke-%d dimulai." % day, "info")
