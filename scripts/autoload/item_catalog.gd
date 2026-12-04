extends Node

# Categories: "desk", "monitor", "cpu", "peripherals", "chair", "cooling"
# Placement mode:
#   "floor" -> placed on the ruko floor via PlacementController ghost
#   "slot"  -> snapped onto a placed PCStation desk slot

const SLOT_ORDER: Array[String] = ["monitor", "cpu", "peripherals", "chair"]

const SLOT_LABELS: Dictionary = {
	"monitor": "Monitor",
	"cpu": "Unit CPU/PC",
	"peripherals": "Keyboard & Mouse",
	"chair": "Kursi",
}

const ITEMS: Dictionary = {
	# --- MEJA BILIK (FLOOR) ---
	"desk_bilik_kayu": {
		"id": "desk_bilik_kayu",
		"name": "Meja Bilik Triplek Klasik",
		"category": "desk",
		"place_mode": "floor",
		"slot": "",
		"price": 650000,
		"daily_power_cost": 0,
		"rate_bonus": 1000,
		"comfort_bonus": 0.0,
		"spec_score": 1,
		"footprint": Vector2(1.4, 1.55),
		"description": "Meja bilik sekat triplek + stop kontak khas warnet Indo. Pasang Monitor, CPU, Keyboard/Mouse, & Kursi di atasnya.",
		"scene_path": "res://scenes/props/pc_station.tscn",
	},
	"desk_gaming_carbon": {
		"id": "desk_gaming_carbon",
		"name": "Meja Gaming Carbon LED",
		"category": "desk",
		"place_mode": "floor",
		"slot": "",
		"price": 1350000,
		"daily_power_cost": 4000,
		"rate_bonus": 1800,
		"comfort_bonus": 4.0,
		"spec_score": 2,
		"footprint": Vector2(1.5, 1.65),
		"description": "Meja baja karbon modern dengan strip LED biru dan manajemen kabel rapi. Cocok untuk bilik VIP Gaming.",
		"scene_path": "res://scenes/props/pc_station.tscn",
	},

	# --- MONITOR (SLOT: monitor) ---
	"monitor_lcd_19": {
		"id": "monitor_lcd_19",
		"name": "Monitor LED 19\" 60Hz",
		"category": "monitor",
		"place_mode": "slot",
		"slot": "monitor",
		"price": 650000,
		"daily_power_cost": 6000,
		"rate_bonus": 1000,
		"comfort_bonus": 0.0,
		"spec_score": 1,
		"description": "Monitor standar warnet 19 inci hemat listrik. Pasang di meja bilik.",
	},
	"monitor_gaming_27": {
		"id": "monitor_gaming_27",
		"name": "Monitor Gaming 27\" 165Hz",
		"category": "monitor",
		"place_mode": "slot",
		"slot": "monitor",
		"price": 1850000,
		"daily_power_cost": 11000,
		"rate_bonus": 2200,
		"comfort_bonus": 2.0,
		"spec_score": 3,
		"description": "Layar lebar frameless 165Hz super mulus untuk FPS & MOBA kompetitif.",
	},

	# --- UNIT CPU / PC (SLOT: cpu) ---
	"cpu_office": {
		"id": "cpu_office",
		"name": "PC Rakitan Standar (i3 / GTX 1050)",
		"category": "cpu",
		"place_mode": "slot",
		"slot": "cpu",
		"price": 1400000,
		"daily_power_cost": 16000,
		"rate_bonus": 1500,
		"comfort_bonus": 0.0,
		"spec_score": 1,
		"description": "Casing mid-tower hitam standar. Kuat main game online ringan & browsing.",
	},
	"cpu_gaming_rgb": {
		"id": "cpu_gaming_rgb",
		"name": "PC Gaming Sultan (i7 / RTX 4070 RGB)",
		"category": "cpu",
		"place_mode": "slot",
		"slot": "cpu",
		"price": 3200000,
		"daily_power_cost": 28000,
		"rate_bonus": 3500,
		"comfort_bonus": 2.0,
		"spec_score": 3,
		"description": "Casing tempered glass transparan dengan dual-fan GPU & kipas RGB menyala. Tarif sewa tinggi!",
	},

	# --- KEYBOARD, MOUSE & HEADSET (SLOT: peripherals) ---
	"periph_std": {
		"id": "periph_std",
		"name": "Paket Keyboard + Mouse Warnet",
		"category": "peripherals",
		"place_mode": "slot",
		"slot": "peripherals",
		"price": 220000,
		"daily_power_cost": 1000,
		"rate_bonus": 500,
		"comfort_bonus": 0.0,
		"spec_score": 1,
		"description": "Keyboard membran tahan banting + mouse optik + mousepad standar.",
	},
	"periph_gaming": {
		"id": "periph_gaming",
		"name": "Set Mechanical RGB + Headset Gaming",
		"category": "peripherals",
		"place_mode": "slot",
		"slot": "peripherals",
		"price": 680000,
		"daily_power_cost": 2000,
		"rate_bonus": 1200,
		"comfort_bonus": 2.0,
		"spec_score": 2,
		"description": "Keyboard mekanik RGB, mouse gaming DPI tinggi, deskmat lebar, dan headset di stand.",
	},

	# --- KURSI (SLOT: chair) ---
	"chair_plastik": {
		"id": "chair_plastik",
		"name": "Kursi Warnet Plastik / Kantor",
		"category": "chair",
		"place_mode": "slot",
		"slot": "chair",
		"price": 180000,
		"daily_power_cost": 0,
		"rate_bonus": 500,
		"comfort_bonus": 0.0,
		"spec_score": 1,
		"description": "Kursi kantor ergonomis standar roda 5 yang awet & ekonomis.",
	},
	"chair_gaming": {
		"id": "chair_gaming",
		"name": "Kursi Gaming Kulit Recliner",
		"category": "chair",
		"place_mode": "slot",
		"slot": "chair",
		"price": 950000,
		"daily_power_cost": 0,
		"rate_bonus": 1000,
		"comfort_bonus": 4.0,
		"spec_score": 2,
		"description": "Kursi gaming berbalut kulit sintetis merah-hitam dengan bantal kepala & sandaran tangan.",
	},

	# --- PENDINGIN RUANGAN (FLOOR) ---
	"kipas_angin": {
		"id": "kipas_angin",
		"name": "Kipas Angin Berdiri 16\"",
		"category": "cooling",
		"place_mode": "floor",
		"slot": "",
		"price": 350000,
		"daily_power_cost": 8000,
		"rate_bonus": 0,
		"comfort_bonus": 18.0,
		"spec_score": 1,
		"footprint": Vector2(0.75, 0.75),
		"description": "Biar ruko tidak pengap. Kenyamanan ruangan +18%, listrik sangat hemat.",
		"scene_path": "res://scenes/props/cooling_unit.tscn",
	},
	"ac_split": {
		"id": "ac_split",
		"name": "AC Standing 1.5 PK Inverter",
		"category": "cooling",
		"place_mode": "floor",
		"slot": "",
		"price": 2400000,
		"daily_power_cost": 55000,
		"rate_bonus": 0,
		"comfort_bonus": 45.0,
		"spec_score": 2,
		"footprint": Vector2(0.9, 0.65),
		"description": "Warnet ber-AC dingin maksimal! Kenyamanan +45%, bikin pelanggan betah & rating cepat naik.",
		"scene_path": "res://scenes/props/cooling_unit.tscn",
	},
}

const CATEGORY_TABS: Array[Dictionary] = [
	{"id": "all", "label": "Semua"},
	{"id": "desk", "label": "Meja Bilik"},
	{"id": "monitor", "label": "Monitor"},
	{"id": "cpu", "label": "CPU / PC"},
	{"id": "peripherals", "label": "Keyboard & Mouse"},
	{"id": "chair", "label": "Kursi"},
	{"id": "cooling", "label": "Pendingin"},
]

const INTERNET_TIERS: Array[Dictionary] = [
	{
		"tier": 0,
		"name": "IndiSpeed 20 Mbps",
		"price": 0,
		"daily_cost": 35000,
		"spawn_mult": 1.0,
		"satisfaction_bonus": 0.0,
		"description": "Koneksi standar ruko. Kadang agak ngelag kalau ramai.",
	},
	{
		"tier": 1,
		"name": "IndiSpeed 50 Mbps Fiber",
		"price": 1200000,
		"daily_cost": 55000,
		"spawn_mult": 1.35,
		"satisfaction_bonus": 0.15,
		"description": "Ping hijau stabil! Pelanggan datang lebih sering & lebih puas.",
	},
	{
		"tier": 2,
		"name": "BizNet Pro 150 Mbps Anti-Lag",
		"price": 2800000,
		"daily_cost": 90000,
		"spawn_mult": 1.8,
		"satisfaction_bonus": 0.35,
		"description": "Koneksi sultan buat turnamen! Warnet jadi incaran utama sekampung.",
	},
]

const BILLING_PACKAGES: Array[Dictionary] = [
	{
		"id": "1h",
		"label": "Personal 1 Jam",
		"hours": 1.0,
		"real_seconds": 36.0,
		"discount": 1.0,
	},
	{
		"id": "3h",
		"label": "Paket 3 Jam",
		"hours": 3.0,
		"real_seconds": 66.0,
		"discount": 0.88,
	},
	{
		"id": "5h",
		"label": "Paket Begadang 5 Jam",
		"hours": 5.0,
		"real_seconds": 96.0,
		"discount": 0.80,
	},
]

const CUSTOMER_PROFILES: Array[Dictionary] = [
	{
		"archetype": "Bocil Warnet",
		"names": ["Budi", "Rafi", "Dika", "Aldi", "Rizky", "Fajar"],
		"prefer_gaming_chance": 0.25,
		"shirt_colors": [Color(0.80, 0.20, 0.20), Color(0.16, 0.48, 0.80), Color(0.86, 0.66, 0.16)],
		"trash_chance": 0.50,
		"height_scale": 0.85,
	},
	{
		"archetype": "Anak SMA",
		"names": ["Dimas", "Bagas", "Reza", "Ilham", "Salsa", "Nadia"],
		"prefer_gaming_chance": 0.45,
		"shirt_colors": [Color(0.90, 0.92, 0.95), Color(0.22, 0.30, 0.46)],
		"trash_chance": 0.35,
		"height_scale": 0.96,
	},
	{
		"archetype": "Mahasiswa",
		"names": ["Mas Hendra", "Mas Yogi", "Mbak Tiara", "Bang Galih", "Mas Rian"],
		"prefer_gaming_chance": 0.65,
		"shirt_colors": [Color(0.16, 0.18, 0.22), Color(0.20, 0.38, 0.28), Color(0.46, 0.19, 0.21)],
		"trash_chance": 0.25,
		"height_scale": 1.02,
	},
	{
		"archetype": "Pro Gamer Lokal",
		"names": ["Bang Daus", "Bang Fikri", "Bang Ardi", "Kak Naufal"],
		"prefer_gaming_chance": 0.85,
		"shirt_colors": [Color(0.11, 0.11, 0.15), Color(0.28, 0.14, 0.48)],
		"trash_chance": 0.30,
		"height_scale": 1.04,
	},
]


func get_item(item_id: String) -> Dictionary:
	return ITEMS.get(item_id, {})


func is_slot_part(item_id: String) -> bool:
	var item: Dictionary = get_item(item_id)
	return item.get("place_mode", "floor") == "slot"


func get_slot_name(slot_key: String) -> String:
	return SLOT_LABELS.get(slot_key, slot_key)


func get_internet_info(tier: int) -> Dictionary:
	var clamped: int = clampi(tier, 0, INTERNET_TIERS.size() - 1)
	return INTERNET_TIERS[clamped]


func calculate_package_price(hourly_rate: int, package_data: Dictionary) -> int:
	var raw: float = float(hourly_rate) * float(package_data["hours"]) * float(package_data["discount"])
	return int(round(raw / 500.0) * 500.0)


func format_rupiah(amount: int) -> String:
	var is_negative: bool = amount < 0
	var digits: String = str(absi(amount))
	var out: String = ""
	var count: int = 0
	for i in range(digits.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "." + out
		out = digits[i] + out
		count += 1
	return ("-Rp " if is_negative else "Rp ") + out
