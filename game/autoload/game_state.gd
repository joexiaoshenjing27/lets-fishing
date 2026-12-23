extends Node

signal state_changed
signal toast_requested(msg: String)
signal chat_received(sender: String, text: String)

var network_role: String = "solo" # "solo" | "host" | "guest"
var room_code: String = ""
var local_peer_id: int = 1
var player_name: String = "BeanFisher"
var hat_color: String = "#F2BF24"
var outfit_color: String = "#2E73D1"

var friendly_fire: bool = true
var shared_money: bool = true
var money: int = 50
var max_slots: int = 5
var active_slot: int = 0
var inventory: Array = [] # Array of Dictionary or null
var owned_baits: Array[String] = ["crab_bait"]
var active_bait: String = "crab_bait"
var owned_attachments: Array[String] = []
var unlocked_islands: Array[int] = [1]
var boat_unlocked: bool = false
var grill_unlocked: bool = true
var motor_level: int = 0
var wishbone_level: int = 0
var bullet_level: int = 0
var melee_level: int = 0
var unlocked_skins: Array[String] = []

# Quest progression
var quests := {
	"i1_beer_given": false,
	"i1_boss_done": false,
	"i2_boss_done": false,
	"i3_boss_done": false,
	"i4_boss_done": false,
	"i5_boss_done": false,
}

# Fishpedia: creature_id -> {caught: bool, drip: bool, max_weight: float}
var journal: Dictionary = {}
# Players: peer_id -> {name, hat_color, outfit_color}
var players: Dictionary = {}

func _ready() -> void:
	reset_new_game()

func is_authority() -> bool:
	return network_role == "solo" or network_role == "host"

func reset_new_game() -> void:
	money = 50
	max_slots = 5
	active_slot = 0
	inventory = [
		{"uid": "start_rod", "kind": "rod", "id": "crab_rod", "zh": "钓蟹竿", "en": "Crab-Fishing Rod"},
		null, null, null, null,
	]
	owned_baits = ["crab_bait"]
	active_bait = "crab_bait"
	owned_attachments = []
	unlocked_islands = [1]
	boat_unlocked = false
	motor_level = 0
	wishbone_level = 0
	bullet_level = 0
	melee_level = 0
	unlocked_skins = []
	for k in quests.keys():
		quests[k] = false
	journal.clear()
	state_changed.emit()

func get_held_item():
	if active_slot >= 0 and active_slot < inventory.size():
		return inventory[active_slot]
	return null

func add_inventory_item(item: Dictionary) -> bool:
	for i in range(inventory.size()):
		if inventory[i] == null:
			inventory[i] = item
			state_changed.emit()
			return true
	toast_requested.emit(I18n.t("背包已满！按 Q 丢弃或在商店扩容", "Inventory full! Press Q to drop or buy extra slots"))
	return false

func add_money(delta: int) -> void:
	money = maxi(0, money + delta)
	state_changed.emit()

func unlock_island(island_id: int) -> void:
	if not unlocked_islands.has(island_id):
		unlocked_islands.append(island_id)
		state_changed.emit()

func record_catch(creature_id: String, weight: float, is_drip: bool) -> void:
	var prev: Dictionary = journal.get(creature_id, {"caught": false, "drip": false, "max_weight": 0.0})
	prev["caught"] = true
	prev["drip"] = bool(prev["drip"]) or is_drip
	prev["max_weight"] = maxf(float(prev["max_weight"]), weight)
	journal[creature_id] = prev
	state_changed.emit()

func get_effective_mag(weapon_id: String) -> int:
	var w: Dictionary = Config.WEAPONS.get(weapon_id, {})
	var base_mag: int = int(w.get("mag", 0))
	if base_mag <= 1:
		return base_mag
	if owned_attachments.has("extended_mag"):
		return int(round(base_mag * 1.5))
	return base_mag

func export_snapshot() -> Dictionary:
	return {
		"money": money,
		"unlocked_islands": unlocked_islands.duplicate(),
		"boat_unlocked": boat_unlocked,
		"quests": quests.duplicate(),
	}

func apply_snapshot(snap: Dictionary) -> void:
	if shared_money and snap.has("money"):
		money = int(snap["money"])
	if snap.has("unlocked_islands"):
		unlocked_islands.clear()
		for id in snap["unlocked_islands"]:
			unlocked_islands.append(int(id))
	if snap.has("boat_unlocked"):
		boat_unlocked = bool(snap["boat_unlocked"])
	if snap.has("quests"):
		for k in snap["quests"].keys():
			quests[k] = bool(snap["quests"][k])
	state_changed.emit()
