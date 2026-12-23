extends Node3D

var wb: WorldBuilder
var cam: Camera3D
var vm_holder: Node3D
var vm_key: String = ""
var vm_recoil: float = 0.0
var vm_swing: float = 0.0

# Player
var player_pos: Vector3 = Vector3(0, 3.2, 24)
var player_vel: Vector3 = Vector3.ZERO
var yaw: float = PI
var pitch: float = 0.0
var grounded: bool = false
var hp: float = 100.0
var max_hp: float = 100.0
var hunger: float = 100.0
var is_ads: bool = false
var ads_start_time: float = 0.0
var fire_cd: float = 0.0
var eat_hold: float = 0.0
var yaw_history: Array[Dictionary] = []
var recent_yaw_delta: float = 0.0
var recent_kills: Array[float] = []

# Boat
var boat_node: Node3D
var boat_pos: Vector3 = Vector3(0, 0.3, 41)
var boat_yaw: float = 0.0
var boat_speed: float = 0.0
var driving_boat: bool = false
var boat_driver_id: int = 0

# Fishing
var fish_state: String = "idle" # idle|charging|casting|waiting|biting|reeling
var cast_charge: float = 0.0
var bait_pos: Vector3 = Vector3.ZERO
var bait_vel: Vector3 = Vector3.ZERO
var bait_mesh: MeshInstance3D
var line_mesh: ImmediateMesh
var line_inst: MeshInstance3D
var bite_timer: float = 0.0
var hooked_creature: Dictionary = {}

# Entities
var creatures: Array[Dictionary] = []
var dynamites: Array[Dictionary] = []
var tracers: Array[Dictionary] = []
var remote_players: Dictionary = {} # pid -> {node, line_mesh, target_pos, target_yaw, has_bait, bait_pos}

# Timers & UI
var elapsed: float = 0.0
var net_timer: float = 0.0
var clam_timer: float = 0.0
var modal_open: bool = false
var mouse_l: bool = false
var mouse_r: bool = false

# HUD Controls
var hud_layer: CanvasLayer
var lbl_island: Label
var lbl_room: Label
var lbl_money: Label
var bar_hp: ProgressBar
var bar_hunger: ProgressBar
var hotbar_box: HBoxContainer
var lbl_bait: Label
var lbl_ammo: Label
var lbl_interact: Label
var lbl_fishing: Label
var bar_cast: ProgressBar
var boss_panel: PanelContainer
var lbl_boss_name: Label
var bar_boss_hp: ProgressBar
var lbl_boss_time: Label
var lbl_hitmarker: Label
var scope_overlay: Control
var toast_box: VBoxContainer
var ks_box: VBoxContainer
var chat_log: VBoxContainer
var chat_input: LineEdit
var radar: RadarView
var modal_bg: ColorRect
var modal_title: Label
var modal_body: VBoxContainer

func _ready() -> void:
	wb = WorldBuilder.new()
	add_child(wb)
	wb.build_world()

	cam = Camera3D.new()
	cam.fov = 74.0
	cam.far = 1500.0
	add_child(cam)

	vm_holder = Node3D.new()
	cam.add_child(vm_holder)

	boat_node = wb.load_model("boat.glb")
	boat_node.position = boat_pos
	add_child(boat_node)

	# Bait bobber & 3D fishing line
	bait_mesh = MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.15
	sp.height = 0.30
	bait_mesh.mesh = sp
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color("#FF3B30")
	bait_mesh.material_override = bm
	bait_mesh.visible = false
	add_child(bait_mesh)

	line_mesh = ImmediateMesh.new()
	line_inst = MeshInstance3D.new()
	line_inst.mesh = line_mesh
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color.WHITE
	line_inst.material_override = lm
	add_child(line_inst)

	_build_hud()
	_spawn_beach_pickups()
	_connect_signals()
	_refresh_hud()

	if not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_show_toast(I18n.t("欢迎来到《How to Fish 渔力全开》！点击画面锁定视角，按 E 与渔夫交谈，面向大海长按左键甩竿！", "Welcome to How to Fish! Click screen to look, E to talk to Fisherman, hold LMB to cast!"))

func _connect_signals() -> void:
	GameState.state_changed.connect(_refresh_hud)
	GameState.toast_requested.connect(_show_toast)
	GameState.chat_received.connect(_add_chat_line)
	Net.remote_pose_received.connect(_on_remote_pose)
	Net.boat_synced.connect(func(p: Vector3, y: float, did: int):
		if not driving_boat:
			boat_pos = p
			boat_yaw = y
			boat_driver_id = did
	)
	Net.pvp_damage_received.connect(func(attacker: String, dmg: float):
		if GameState.friendly_fire:
			_take_player_damage(dmg, attacker)
	)
	Net.boss_broadcasted.connect(func(bid: String, p: Vector3):
		if Config.CREATURES.has(bid):
			_spawn_creature(bid, p, false, false)
	)

func _spawn_beach_pickups() -> void:
	for i in range(6):
		var ang := float(i) / 6.0 * TAU
		var r := 26.0 + float(i % 2) * 3.0
		var x := cos(ang) * r
		var z := sin(ang) * r
		_spawn_creature("clam", Vector3(x, wb.get_ground_height(x, z) + 0.3, z), false, true)
	var isl2: Vector3 = Config.ISLANDS[1]["pos"]
	for i in range(6):
		var ang := float(i) / 6.0 * TAU
		var x := isl2.x + cos(ang) * 20.0
		var z := isl2.z + sin(ang) * 20.0
		_spawn_creature("leech", Vector3(x, wb.get_ground_height(x, z) + 0.3, z), false, true)

# ---------------- INPUT ----------------
func _input(event: InputEvent) -> void:
	if chat_input != null and chat_input.visible:
		if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
			chat_input.visible = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not modal_open:
		var mm := event as InputEventMouseMotion
		var sens := 0.0012 if is_ads else 0.0022
		var dy := -mm.relative.x * sens
		yaw += dy
		pitch = clampf(pitch - mm.relative.y * sens, -1.42, 1.42)
		yaw_history.append({"t": elapsed, "dy": dy})

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if modal_open:
			return
		if mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			mouse_l = mb.pressed
			if mb.pressed:
				_on_primary_down()
			else:
				_on_primary_up()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			mouse_r = mb.pressed
			if mb.pressed:
				_on_secondary_down()
			else:
				_on_secondary_up()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_select_slot((GameState.active_slot - 1 + GameState.max_slots) % GameState.max_slots)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_select_slot((GameState.active_slot + 1) % GameState.max_slots)

	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			if modal_open:
				_close_modal()
			else:
				_open_pause_modal()
			return
		if ke.keycode == KEY_TAB:
			if modal_open:
				_close_modal()
			else:
				_open_journal_modal()
			return
		if modal_open:
			return
		if ke.keycode == KEY_T:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			chat_input.visible = true
			chat_input.grab_focus()
			return
		if ke.keycode >= KEY_1 and ke.keycode <= KEY_8:
			var idx := ke.keycode - KEY_1
			if idx < GameState.max_slots:
				_select_slot(idx)
		elif ke.keycode == KEY_E:
			_handle_interact()
		elif ke.keycode == KEY_Q:
			_drop_current_item()
		elif ke.keycode == KEY_B:
			_cycle_bait()
		elif ke.keycode == KEY_R:
			_reload_weapon()
		elif ke.keycode == KEY_SPACE and grounded and not driving_boat:
			player_vel.y = 8.4
			grounded = false

func _select_slot(idx: int) -> void:
	if fish_state != "idle":
		_cancel_fishing()
	GameState.active_slot = idx
	is_ads = false
	_refresh_hud()

func _cycle_bait() -> void:
	if GameState.owned_baits.is_empty():
		return
	var i := GameState.owned_baits.find(GameState.active_bait)
	GameState.active_bait = GameState.owned_baits[(i + 1) % GameState.owned_baits.size()]
	var b: Dictionary = Config.BAITS[GameState.active_bait]
	_show_toast(I18n.t("切换鱼饵：%s" % b["zh"], "Switched Bait: %s" % b["en"]))
	_refresh_hud()

func _reload_weapon() -> void:
	var it = GameState.get_held_item()
	if it == null or str(it["kind"]) != "weapon":
		return
	var max_m := GameState.get_effective_mag(str(it["id"]))
	if max_m <= 0:
		return
	it["ammo"] = max_m
	it["max_ammo"] = max_m
	Audio.play("reel")
	_show_toast(I18n.t("装填完成！", "Reloaded!"))
	_refresh_hud()

func _drop_current_item() -> void:
	var it = GameState.get_held_item()
	if it == null:
		return
	if str(it["kind"]) == "rod":
		_show_toast(I18n.t("钓竿不可丢弃！", "Cannot drop your fishing rod!"))
		return
	if str(it["kind"]) == "creature":
		var fwd := -cam.global_transform.basis.z
		var pos := player_pos + Vector3(0, 1.3, 0) + fwd * 2.2
		var c := _spawn_creature(str(it["id"]), pos, bool(it.get("drip", false)), true)
		c["weight"] = float(it.get("weight", 1.0))
		c["kill_mult"] = float(it.get("kill_mult", 1.0))
		c["vel"] = fwd * 8.0 + Vector3(0, 3.0, 0)
	GameState.inventory[GameState.active_slot] = null
	_refresh_hud()

# ---------------- FISHING & COMBAT ----------------
func _on_primary_down() -> void:
	if driving_boat:
		return
	var it = GameState.get_held_item()
	if it != null and str(it["kind"]) == "rod":
		if fish_state == "idle":
			fish_state = "charging"
			cast_charge = 0.0
		elif fish_state in ["waiting", "biting"]:
			_reel_step()
		return
	if it != null and str(it["kind"]) == "weapon":
		_fire_weapon(it)
		return
	_melee_attack(14.0 + GameState.melee_level * 8.0, 3.0)

func _on_primary_up() -> void:
	if fish_state == "charging":
		_cast_line()

func _on_secondary_down() -> void:
	if driving_boat:
		return
	var it = GameState.get_held_item()
	if it != null and str(it["kind"]) == "rod":
		if fish_state in ["waiting", "biting", "reeling"]:
			_reel_step()
		return
	if it != null and str(it["kind"]) == "weapon":
		var w: Dictionary = Config.WEAPONS.get(str(it["id"]), {})
		if float(w.get("ads", 74.0)) < 70.0 or GameState.owned_attachments.has("red_dot") or GameState.owned_attachments.has("sniper_scope"):
			is_ads = true
			ads_start_time = elapsed

func _on_secondary_up() -> void:
	is_ads = false
	eat_hold = 0.0

func _cast_line() -> void:
	Audio.play("cast")
	fish_state = "casting"
	var power := 13.0 + cast_charge * 22.0
	var fwd := -cam.global_transform.basis.z
	bait_pos = player_pos + Vector3(0, 1.5, 0) + fwd * 1.3
	bait_vel = fwd * power + Vector3(0, 5.5, 0)
	bait_mesh.visible = true
	cast_charge = 0.0

func _cancel_fishing() -> void:
	fish_state = "idle"
	bait_mesh.visible = false
	line_mesh.clear_surfaces()
	if not hooked_creature.is_empty():
		hooked_creature["hooked"] = false
		hooked_creature = {}

func _reel_step() -> void:
	Audio.play("reel")
	if fish_state == "waiting":
		_cancel_fishing()
		return
	if fish_state == "biting":
		fish_state = "reeling"
		var b: Dictionary = Config.BAITS[GameState.active_bait]
		var pool: Array = b["pool"]
		var cid: String = str(pool[randi() % pool.size()])
		var cdef: Dictionary = Config.CREATURES[cid]
		var drip_chance := 0.0 if bool(cdef.get("boss", false)) else (0.08 + GameState.wishbone_level * 0.06)
		var is_drip := randf() < drip_chance
		var c := _spawn_creature(cid, bait_pos + Vector3(0, 0.6, 0), is_drip, false)
		c["hooked"] = true
		hooked_creature = c
		if bool(cdef.get("boss", false)):
			Audio.play("boss_roar")
			_show_toast(I18n.t("⚠️ 首领出现：%s！快切武器击杀！" % cdef["zh"], "⚠️ BOSS SPAWNED: %s! Kill it!" % cdef["en"]))
			Net.broadcast_boss(cid, c["pos"])
		else:
			_show_toast(I18n.t("上钩了：%s%s！右键收线拉上岸！" % ["✨极品 " if is_drip else "", cdef["zh"]], "Hooked: %s%s! Reel it in!" % ["✨DRIP " if is_drip else "", cdef["en"]]))

	if fish_state == "reeling" and not hooked_creature.is_empty():
		var cpos: Vector3 = hooked_creature["pos"]
		var to_p := player_pos - cpos
		var dist := to_p.length()
		var dir := to_p.normalized()
		var pull := 8.0 if bool(hooked_creature["def"].get("boss", false)) else 14.0
		var v: Vector3 = hooked_creature["vel"]
		v += dir * (pull * 0.45)
		v.y = maxf(v.y, 3.6 if bool(hooked_creature["def"].get("boss", false)) else 7.8)
		hooked_creature["vel"] = v
		if dist < 4.8:
			_cancel_fishing()

func _fire_weapon(it: Dictionary) -> void:
	if fire_cd > 0.0:
		return
	var wid := str(it["id"])
	var w: Dictionary = Config.WEAPONS.get(wid, {})
	if w.is_empty():
		return
	fire_cd = 1.0 / float(w["rate"])

	var kind := str(w["kind"])
	if kind == "melee":
		_melee_attack(float(w["dmg"]) + GameState.melee_level * 12.0, float(w["range"]))
		return
	if kind == "explosive":
		var ammo := int(it.get("ammo", 0))
		if ammo <= 0:
			_show_toast(I18n.t("炸药已用完，去商店补充！", "Out of Dynamite! Buy more at Shop"))
			return
		it["ammo"] = ammo - 1
		_throw_dynamite()
		_refresh_hud()
		return

	var max_m := GameState.get_effective_mag(wid)
	if max_m > 0:
		var ammo := int(it.get("ammo", max_m))
		if ammo <= 0:
			_reload_weapon()
			return
		it["ammo"] = ammo - 1

	var is_last := max_m > 1 and int(it.get("ammo", 0)) == 0
	var snd := "sniper" if bool(w.get("sniper", false)) else ("shotgun" if wid == "shotgun" else "pistol")
	Audio.play(snd)

	var recoil_mult := 1.0
	if GameState.owned_attachments.has("suppressor"):
		recoil_mult = 0.5
	elif GameState.owned_attachments.has("compensator"):
		recoil_mult = 0.7
	var rec := float(w["recoil"]) * recoil_mult
	vm_recoil = minf(0.28, vm_recoil + rec)
	pitch = clampf(pitch + rec * 0.25, -1.42, 1.42)

	var dmg := float(w["dmg"]) * (1.0 + GameState.bullet_level * 0.25)
	var origin := cam.global_position
	var spread := float(w["spread"])
	if is_ads:
		spread *= 0.22
		if GameState.owned_attachments.has("red_dot"):
			spread *= 0.75
	elif GameState.owned_attachments.has("laser_sight"):
		spread *= 0.65

	for _p in range(int(w["pellets"])):
		var local_dir := Vector3(randf_range(-spread, spread), randf_range(-spread, spread), -1.0).normalized()
		var dir := (cam.global_transform.basis * local_dir).normalized()
		_raycast_shot(origin, dir, float(w["range"]), dmg, kind, bool(w.get("sniper", false)), is_last)
	_refresh_hud()

func _melee_attack(dmg: float, rng: float) -> void:
	Audio.play("melee")
	vm_swing = 1.0
	_raycast_shot(cam.global_position, -cam.global_transform.basis.z, rng, dmg, "melee", false, false)

func _raycast_shot(origin: Vector3, dir: Vector3, rng: float, dmg: float, kind: String, is_sniper: bool, is_last: bool) -> void:
	var best_dist := rng
	var hit_c: Dictionary = {}
	var is_head := false

	for c in creatures:
		if bool(c["dead"]):
			continue
		var cdef: Dictionary = c["def"]
		var rad := (2.2 if bool(cdef.get("boss", false)) else 0.78) * float(cdef["scale"])
		var center: Vector3 = c["pos"] + Vector3(0, rad * 0.45, 0)
		var to_c := center - origin
		var proj := to_c.dot(dir)
		if proj < 0.0 or proj > best_dist:
			continue
		var closest := origin + dir * proj
		if closest.distance_to(center) <= rad:
			best_dist = proj
			hit_c = c
			is_head = closest.y > (c["pos"] as Vector3).y + rad * 0.65

	# Friendly Fire on remote players
	if hit_c.is_empty() and GameState.friendly_fire:
		for pid in remote_players.keys():
			var rp: Dictionary = remote_players[pid]
			var rpos: Vector3 = (rp["node"] as Node3D).position + Vector3(0, 1.1, 0)
			var proj := (rpos - origin).dot(dir)
			if proj > 0.0 and proj < best_dist:
				if (origin + dir * proj).distance_to(rpos) < 0.8:
					Net.send_pvp_hit(int(pid), dmg * 0.5)
					_flash_hitmarker(false)
					best_dist = proj
					break

	if kind != "melee":
		_spawn_tracer(origin + dir * 0.8 + Vector3(0, -0.1, 0), origin + dir * best_dist)

	if not hit_c.is_empty():
		_damage_creature(hit_c, dmg * (1.6 if is_head else 1.0), dir, is_head, best_dist, kind, is_sniper, is_last)

func _spawn_tracer(a: Vector3, b: Vector3) -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_add_vertex(a)
	im.surface_add_vertex(b)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#FFE066")
	mi.material_override = mat
	add_child(mi)
	tracers.append({"node": mi, "ttl": 0.065})

func _throw_dynamite() -> void:
	var node := wb.load_model("weapons/dynamite.glb")
	var fwd := -cam.global_transform.basis.z
	var p := player_pos + Vector3(0, 1.4, 0) + fwd * 1.1
	node.position = p
	add_child(node)
	dynamites.append({"node": node, "pos": p, "vel": fwd * 17.5 + Vector3(0, 5.5, 0), "fuse": 2.2})

func _explode_at(pos: Vector3) -> void:
	Audio.play("explosion")
	var flash := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 4.5
	sp.height = 9.0
	flash.mesh = sp
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color("#FF6B1A")
	flash.material_override = fm
	flash.position = pos
	add_child(flash)
	get_tree().create_timer(0.22).timeout.connect(func(): flash.queue_free())

	for c in creatures:
		if bool(c["dead"]):
			continue
		var d := (c["pos"] as Vector3).distance_to(pos)
		if d < 11.0:
			var dir := ((c["pos"] as Vector3) - pos).normalized()
			_damage_creature(c, 250.0 * (1.0 - d / 12.5), dir, false, d, "explosive", false, false)

func _flash_hitmarker(headshot: bool) -> void:
	Audio.play("hit")
	lbl_hitmarker.visible = true
	lbl_hitmarker.add_theme_color_override("font_color", Color("#FFEF4D") if headshot else Color("#FF4747"))
	get_tree().create_timer(0.11).timeout.connect(func(): lbl_hitmarker.visible = false)

func _damage_creature(c: Dictionary, dmg: float, dir: Vector3, is_head: bool, dist: float, kind: String, is_sniper: bool, is_last: bool) -> void:
	var cdef: Dictionary = c["def"]
	var was_full := float(c["hp"]) >= float(c["max_hp"])
	c["hp"] = maxf(0.0, float(c["hp"]) - dmg)
	var kb := 2.5 if bool(cdef.get("boss", false)) else 8.8
	c["vel"] = (c["vel"] as Vector3) + dir * kb + Vector3(0, 1.5 if bool(cdef.get("boss", false)) else 4.2, 0)
	_flash_hitmarker(is_head)

	if float(c["hp"]) <= 0.0 and not bool(c["dead"]):
		c["dead"] = true
		c["hooked"] = false
		if hooked_creature == c:
			_cancel_fishing()

		# Calculate authentic Killscore Trickshot Bonuses!
		var bonuses: Array[String] = []
		var mult := 1.0
		var add_b = func(bk: String):
			var b: Dictionary = Config.KILL_BONUSES[bk]
			bonuses.append("%s +%d%%" % [I18n.t(b["zh"], b["en"]), int(round(float(b["mult"]) * 100.0))])
			mult += float(b["mult"])

		if is_head: add_b.call("headshot")
		if absf(recent_yaw_delta) >= PI * 1.55: add_b.call("spin360")
		if is_sniper and not is_ads: add_b.call("noscope")
		if is_sniper and is_ads and (elapsed - ads_start_time) < 0.55: add_b.call("quickscope")
		if not grounded: add_b.call("aerial")
		var cpos: Vector3 = c["pos"]
		if cpos.y > maxf(0.5, wb.get_ground_height(cpos.x, cpos.z)) + 1.4: add_b.call("flyfishing")
		if dist > 28.0: add_b.call("longshot")
		if dist < 3.6 and kind == "ranged": add_b.call("pointblank")
		if was_full: add_b.call("oneshot")
		if kind == "explosive": add_b.call("explosion")
		if kind == "melee": add_b.call("melee")
		if kind == "bow": add_b.call("archery")
		if is_last: add_b.call("lastbullet")

		recent_kills.append(elapsed)
		recent_kills = recent_kills.filter(func(kt: float): return elapsed - kt < 4.0)
		if recent_kills.size() == 2: add_b.call("double_kill")
		elif recent_kills.size() >= 3: add_b.call("triple_kill")

		c["kill_mult"] = snappedf(mult, 0.01)
		_show_killscore(I18n.t(cdef["zh"], cdef["en"]), bonuses, float(c["kill_mult"]))
		GameState.record_catch(str(c["id"]), float(c["weight"]), bool(c["drip"]))

		if bool(cdef.get("boss", false)):
			_on_boss_defeated(str(c["id"]))

func _on_boss_defeated(bid: String) -> void:
	Audio.play("cash")
	match bid:
		"spider_crab":
			GameState.quests["i1_boss_done"] = true
			GameState.boat_unlocked = true
			GameState.unlock_island(2)
			Net.broadcast_unlock(2, true)
			_show_toast(I18n.t("🏆 击败蜘蛛蟹！获得船钥匙 & 解锁 2号森林岛！", "🏆 Spider Crab Defeated! Boat Keys & Island 2 Unlocked!"))
		"giant_piranha":
			GameState.quests["i2_boss_done"] = true
			GameState.unlock_island(3)
			Net.broadcast_unlock(3)
			_show_toast(I18n.t("🏆 击败大食人鲳！解锁 3号热带荒漠岛！", "🏆 Giant Piranha Defeated! Island 3 Unlocked!"))
		"pufferfish":
			GameState.quests["i3_boss_done"] = true
			GameState.unlock_island(4)
			Net.broadcast_unlock(4)
			_show_toast(I18n.t("🏆 击败河鲀！解锁 4号悬崖赌场岛！", "🏆 Pufferfish Defeated! Island 4 Unlocked!"))
		"albatross":
			GameState.quests["i4_boss_done"] = true
			GameState.unlock_island(5)
			Net.broadcast_unlock(5)
			_show_toast(I18n.t("🏆 击败信天翁！解锁 5号最终火山岛！", "🏆 Albatross Defeated! Island 5 (Volcano) Unlocked!"))
		"bowhead_whale":
			GameState.quests["i5_boss_done"] = true
			_show_toast(I18n.t("🌋 击败变异弓头鲸！前往火山口祭坛完成逃生通关！", "🌋 Mutated Bowhead Whale Defeated! Visit Volcano Crater to win!"))

func _spawn_creature(cid: String, pos: Vector3, is_drip: bool, start_dead: bool) -> Dictionary:
	var cdef: Dictionary = Config.CREATURES[cid]
	var node := wb.load_model("creatures/%s.glb" % cdef["model"])
	wb.tint_model(node, str(cdef["color"]), is_drip)
	node.scale = Vector3.ONE * float(cdef["scale"])
	node.position = pos
	add_child(node)
	var w := snappedf(randf_range(float(cdef["wmin"]), float(cdef["wmax"])), 0.01)
	var c := {
		"uid": "%s_%d" % [cid, randi()],
		"id": cid, "def": cdef, "node": node,
		"pos": pos, "vel": Vector3(randf_range(-2, 2), 2.0, randf_range(-2, 2)),
		"hp": 0.0 if start_dead else float(cdef["hp"]),
		"max_hp": float(cdef["hp"]),
		"weight": w, "drip": is_drip, "dead": start_dead, "kill_mult": 1.0,
		"flop_t": randf_range(0.4, 1.4), "atk_cd": 1.2,
		"boss_t": float(cdef.get("boss_time", 180)), "hooked": false,
	}
	creatures.append(c)
	return c

# ---------------- INTERACTIONS ----------------
func _get_nearest_interactable() -> Dictionary:
	if driving_boat:
		return {"type": "boat"}
	if player_pos.distance_to(boat_pos) < 6.2:
		return {"type": "boat"}
	var best_c: Dictionary = {}
	var best_cd := 4.4
	for c in creatures:
		if not bool(c["dead"]):
			continue
		var d := player_pos.distance_to(c["pos"])
		if d < best_cd:
			best_cd = d
			best_c = c
	if not best_c.is_empty():
		return {"type": "creature", "c": best_c}
	var best_s: Dictionary = {}
	var best_sd := 5.6
	for s in wb.interactables:
		var d := player_pos.distance_to(s["pos"])
		if d < best_sd:
			best_sd = d
			best_s = s
	if not best_s.is_empty():
		return {"type": "station", "s": best_s}
	return {}

func _handle_interact() -> void:
	var target := _get_nearest_interactable()
	if target.is_empty():
		return
	match str(target["type"]):
		"boat":
			if driving_boat:
				driving_boat = false
				boat_driver_id = 0
				player_pos = boat_pos + Vector3(0, 2.2, 0)
				Net.broadcast_boat(boat_pos, boat_yaw, 0)
				return
			if not GameState.boat_unlocked:
				_show_toast(I18n.t("🔒 还没有船钥匙！在 1号岛用空酒罐钓出并击败蜘蛛蟹即可解锁！", "🔒 No Boat Keys! Defeat Island 1 Spider Crab first!"))
				return
			if fish_state != "idle":
				_cancel_fishing()
			driving_boat = true
			boat_driver_id = GameState.local_peer_id
			_show_toast(I18n.t("🚤 已登船！WASD 驾驶，E 下船，看右下角绿色雷达导航", "🚤 Driving Boat! WASD steer, E exit, check Radar"))
		"creature":
			var c: Dictionary = target["c"]
			var cdef: Dictionary = c["def"]
			if GameState.add_inventory_item({
				"uid": c["uid"], "kind": "creature", "id": c["id"],
				"zh": cdef["zh"], "en": cdef["en"],
				"weight": c["weight"], "worth": cdef["worth"],
				"drip": c["drip"], "grilled": false, "kill_mult": c["kill_mult"],
			}):
				(c["node"] as Node3D).queue_free()
				creatures.erase(c)
				Audio.play("reel")
				GameState.record_catch(str(c["id"]), float(c["weight"]), bool(c["drip"]))
		"station":
			var s: Dictionary = target["s"]
			var k := str(s["kind"])
			var iid := int(s["island"])
			if k == "sell":
				_sell_all_creatures()
			elif k == "grill":
				_grill_held_creature()
			elif k == "volcano":
				if bool(GameState.quests["i5_boss_done"]):
					_open_victory_modal()
				else:
					_show_toast(I18n.t("请先用科技首领饵钓出并击败变异弓头鲸！", "Defeat the Mutated Bowhead Whale first!"))
			elif k == "shop":
				_open_shop_modal(iid)
			elif k == "npc":
				_open_npc_modal(iid)
			elif k == "casino":
				_open_casino_modal()
			elif k == "slot":
				_open_slot_modal()

func _sell_all_creatures() -> void:
	var total := 0
	var cnt := 0
	for i in range(GameState.inventory.size()):
		var it = GameState.inventory[i]
		if it != null and str(it["kind"]) == "creature":
			var val := int(round(
				float(it["worth"]) * float(it.get("kill_mult", 1.0))
				* (1.5 if bool(it.get("grilled", false)) else 1.0)
				* (2.5 if bool(it.get("drip", false)) else 1.0)
			))
			total += val
			cnt += 1
			GameState.inventory[i] = null
	if cnt == 0:
		_show_toast(I18n.t("背包里没有可售卖的动物！", "No creatures in inventory to sell!"))
		return
	GameState.add_money(total)
	Net.broadcast_money_delta(total)
	Audio.play("cash")
	_show_toast(I18n.t("💰 卖出 %d 只动物，获得 $%d！" % [cnt, total], "💰 Sold %d creature(s) for $%d!" % [cnt, total]))

func _grill_held_creature() -> void:
	var it = GameState.get_held_item()
	if it == null or str(it["kind"]) != "creature":
		_show_toast(I18n.t("请先手持一条鱼再进行烧烤！", "Hold a creature to grill it!"))
		return
	if bool(it.get("grilled", false)):
		_show_toast(I18n.t("这条鱼已经烤熟了！", "Already grilled!"))
		return
	it["grilled"] = true
	Audio.play("splash")
	_show_toast(I18n.t("🔥 烤熟了 %s！售价提升 1.5 倍！" % it["zh"], "🔥 Grilled %s! Sell value 1.5x!" % it["en"]))
	_refresh_hud()

func _take_player_damage(dmg: float, src: String) -> void:
	hp = maxf(0.0, hp - dmg)
	_show_toast(I18n.t("受到 %s 攻击 -%d HP" % [src, int(round(dmg))], "Hit by %s -%d HP" % [src, int(round(dmg))]))
	if hp <= 0.0:
		hp = max_hp
		hunger = 80.0
		var isl := wb.get_island_at(player_pos.x, player_pos.z)
		var base: Vector3 = isl["pos"] if not isl.is_empty() else Vector3.ZERO
		player_pos = Vector3(base.x, wb.get_ground_height(base.x, base.z + 20.0) + 2.0, base.z + 20.0)
		player_vel = Vector3.ZERO
		_show_toast(I18n.t("💀 你阵亡了！已在岛屿岸边复活", "💀 You died! Respawned on shore"))
	_refresh_hud()

# ---------------- MAIN PROCESS ----------------
func _process(delta: float) -> void:
	var dt := minf(0.05, delta)
	elapsed += dt
	if wb.water_mat != null:
		wb.water_mat.set_shader_parameter("u_time", elapsed)

	if not modal_open:
		_update_player(dt)
		_update_boat(dt)
		_update_fishing(dt)
		_update_creatures(dt)
		_update_dynamites(dt)
		_update_viewmodel(dt)
		_update_network(dt)

	_update_remote_players(dt)
	_update_tracers(dt)
	_update_radar()

func _update_player(dt: float) -> void:
	if fire_cd > 0.0:
		fire_cd -= dt

	yaw_history = yaw_history.filter(func(h: Dictionary): return elapsed - float(h["t"]) < 0.75)
	recent_yaw_delta = 0.0
	for h in yaw_history:
		recent_yaw_delta += float(h["dy"])

	hunger = maxf(0.0, hunger - dt * 0.22)
	if hunger <= 0.0:
		hp = maxf(1.0, hp - dt * 1.2)
	bar_hp.value = hp
	bar_hunger.value = hunger

	var held = GameState.get_held_item()
	if mouse_r and held != null and str(held["kind"]) == "creature":
		eat_hold += dt
		if eat_hold >= 0.75:
			var cdef: Dictionary = Config.CREATURES.get(str(held["id"]), {})
			hunger = minf(100.0, hunger + float(cdef.get("full", 25)))
			hp = minf(max_hp, hp + float(cdef.get("heal", 10)))
			GameState.inventory[GameState.active_slot] = null
			eat_hold = 0.0
			Audio.play("eat")
			_show_toast(I18n.t("😋 吃掉了 %s，恢复体力和饱食！" % held["zh"], "😋 Ate %s!" % held["en"]))
			_refresh_hud()
	else:
		eat_hold = 0.0

	var target_fov := 74.0
	var show_scope := false
	if is_ads and held != null and str(held["kind"]) == "weapon":
		var w: Dictionary = Config.WEAPONS.get(str(held["id"]), {})
		target_fov = 20.0 if (bool(w.get("sniper", false)) or GameState.owned_attachments.has("sniper_scope")) else float(w.get("ads", 56.0))
		show_scope = bool(w.get("sniper", false)) or GameState.owned_attachments.has("sniper_scope")
	cam.fov = lerpf(cam.fov, target_fov, minf(1.0, dt * 14.0))
	scope_overlay.visible = show_scope

	if mouse_l and held != null and str(held["kind"]) == "weapon":
		var w: Dictionary = Config.WEAPONS.get(str(held["id"]), {})
		if bool(w.get("auto", false)):
			_fire_weapon(held)

	if driving_boat:
		player_pos = boat_pos + Vector3(0, 1.4, 0)
		cam.position = player_pos + Vector3(0, 1.2, 0)
		cam.rotation = Vector3(pitch, yaw, 0.0)
		return

	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): move.z -= 1.0
	if Input.is_key_pressed(KEY_S): move.z += 1.0
	if Input.is_key_pressed(KEY_A): move.x -= 1.0
	if Input.is_key_pressed(KEY_D): move.x += 1.0
	if move.length_squared() > 0.0:
		move = move.normalized()

	var spd := 10.8 if Input.is_key_pressed(KEY_SHIFT) else 6.6
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var wish := (fwd * move.z + right * move.x) * spd
	player_vel.x = lerpf(player_vel.x, wish.x, minf(1.0, dt * 10.0))
	player_vel.z = lerpf(player_vel.z, wish.z, minf(1.0, dt * 10.0))

	var wy := wb.get_wave_height(player_pos.x, player_pos.z, elapsed)
	var gy := wb.get_ground_height(player_pos.x, player_pos.z)
	if player_pos.y < wy - 0.3 and gy < wy - 0.5:
		player_vel.y += (wy - 0.25 - player_pos.y) * 18.0 * dt
		player_vel.y *= 0.9
		if Input.is_key_pressed(KEY_SPACE):
			player_vel.y = 4.4
		grounded = false
	else:
		player_vel.y -= 22.0 * dt

	player_pos += player_vel * dt
	if player_pos.y <= gy:
		player_pos.y = gy
		player_vel.y = 0.0
		grounded = true
	else:
		grounded = false

	cam.position = player_pos + Vector3(0, 1.68, 0)
	cam.rotation = Vector3(pitch, yaw, 0.0)

	# Prompts
	var near := _get_nearest_interactable()
	if near.is_empty():
		lbl_interact.visible = false
	else:
		lbl_interact.visible = true
		if str(near["type"]) == "boat":
			lbl_interact.text = I18n.t("[E] 驾驶摩托艇", "[E] Drive Boat") if GameState.boat_unlocked else I18n.t("🔒 摩托艇（击败 1号岛蜘蛛蟹解锁）", "🔒 Boat (Defeat Island 1 Spider Crab)")
		elif str(near["type"]) == "creature":
			var c: Dictionary = near["c"]
			var cd: Dictionary = c["def"]
			lbl_interact.text = I18n.t("[E] 拾取 %s%s (%.2fkg)" % ["✨极品 " if c["drip"] else "", cd["zh"], c["weight"]], "[E] Pick up %s%s (%.2fkg)" % ["✨DRIP " if c["drip"] else "", cd["en"], c["weight"]])
		else:
			var s: Dictionary = near["s"]
			lbl_interact.text = I18n.t(s["zh"], s["en"])

	var isl := wb.get_island_at(player_pos.x, player_pos.z)
	lbl_island.text = I18n.t(isl["zh"], isl["en"]) if not isl.is_empty() else I18n.t("🌊 开放海域 (Open Sea)", "🌊 Open Sea")

func _update_boat(dt: float) -> void:
	if driving_boat:
		var max_spd := 24.0 + GameState.motor_level * 13.0
		var accel := (1.0 if Input.is_key_pressed(KEY_W) else 0.0) - (0.6 if Input.is_key_pressed(KEY_S) else 0.0)
		var steer := (1.0 if Input.is_key_pressed(KEY_A) else 0.0) - (1.0 if Input.is_key_pressed(KEY_D) else 0.0)
		boat_speed = lerpf(boat_speed, accel * max_spd, minf(1.0, dt * 2.5))
		boat_yaw += steer * 1.65 * dt
		var nx := boat_pos.x - sin(boat_yaw) * boat_speed * dt
		var nz := boat_pos.z - cos(boat_yaw) * boat_speed * dt
		if wb.get_ground_height(nx, nz) < 0.7:
			boat_pos.x = nx
			boat_pos.z = nz
		else:
			boat_speed *= -0.35
	else:
		boat_speed *= maxf(0.0, 1.0 - dt * 2.0)

	boat_pos.y = wb.get_wave_height(boat_pos.x, boat_pos.z, elapsed) + 0.18
	boat_node.position = boat_pos
	boat_node.rotation = Vector3(cos(elapsed * 1.4) * 0.03, boat_yaw, sin(elapsed * 1.8) * 0.04)

func _update_fishing(dt: float) -> void:
	var held = GameState.get_held_item()
	if held == null or str(held["kind"]) != "rod":
		if fish_state != "idle":
			_cancel_fishing()
		lbl_fishing.visible = false
		bar_cast.visible = false
		return

	lbl_fishing.visible = true
	bar_cast.visible = (fish_state == "charging")
	match fish_state:
		"charging":
			cast_charge = minf(1.0, cast_charge + dt * 1.15)
			lbl_fishing.text = I18n.t("松开左键甩竿！", "Release LMB to Cast!")
			bar_cast.value = cast_charge * 100.0
		"casting":
			bait_vel.y -= 18.0 * dt
			bait_pos += bait_vel * dt
			var wy := wb.get_wave_height(bait_pos.x, bait_pos.z, elapsed)
			var gy := wb.get_ground_height(bait_pos.x, bait_pos.z)
			if bait_pos.y <= wy and gy < wy:
				bait_pos.y = wy
				fish_state = "waiting"
				var b: Dictionary = Config.BAITS[GameState.active_bait]
				bite_timer = randf_range(float(b["tmin"]), float(b["tmax"]))
				Audio.play("splash")
			elif bait_pos.y <= gy:
				_cancel_fishing()
				_show_toast(I18n.t("鱼饵落在了陆地上！请面向大海甩竿", "Bait hit ground! Cast into the ocean"))
		"waiting":
			bait_pos.y = wb.get_wave_height(bait_pos.x, bait_pos.z, elapsed)
			bite_timer -= dt
			lbl_fishing.text = I18n.t("等待鱼儿咬钩... (右键收回)", "Waiting for bite... (RMB cancel)")
			if bite_timer <= 0.0:
				fish_state = "biting"
				Audio.play("bite")
		"biting":
			bait_pos.y = wb.get_wave_height(bait_pos.x, bait_pos.z, elapsed) - 0.25 + sin(elapsed * 26.0) * 0.18
			lbl_fishing.text = I18n.t("❗ 咬钩了！狂按右键收线！", "❗ BITE! Spam RMB to Reel In!")
		"reeling":
			if not hooked_creature.is_empty():
				bait_pos = hooked_creature["pos"]
				if mouse_r:
					var dir := (player_pos - bait_pos).normalized()
					hooked_creature["vel"] = (hooked_creature["vel"] as Vector3) + dir * (dt * 16.0)
			lbl_fishing.text = I18n.t("右键拉上岸，然后切武器击杀！", "Reel to shore, then switch weapon to kill!")
		_:
			lbl_fishing.text = I18n.t("长按左键蓄力甩竿 | [B] 切换鱼饵", "Hold LMB to Cast | [B] Switch Bait")

	line_mesh.clear_surfaces()
	if bait_mesh.visible:
		bait_mesh.position = bait_pos
		var tip := cam.global_transform * Vector3(0.32, -0.08, -2.3)
		var mid := tip.lerp(bait_pos, 0.5) - Vector3(0, 0.45, 0)
		line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		line_mesh.surface_add_vertex(tip)
		line_mesh.surface_add_vertex(mid)
		line_mesh.surface_add_vertex(bait_pos)
		line_mesh.surface_end()

func _update_creatures(dt: float) -> void:
	var active_boss: Dictionary = {}
	clam_timer += dt
	if clam_timer > 30.0 and creatures.size() < 20:
		clam_timer = 0.0
		var ang := randf() * TAU
		var x := cos(ang) * 26.0
		var z := sin(ang) * 26.0
		_spawn_creature("clam", Vector3(x, wb.get_ground_height(x, z) + 0.3, z), false, true)

	for i in range(creatures.size() - 1, -1, -1):
		var c: Dictionary = creatures[i]
		var cdef: Dictionary = c["def"]
		var node: Node3D = c["node"]
		var pos: Vector3 = c["pos"]
		var vel: Vector3 = c["vel"]
		var gy := wb.get_ground_height(pos.x, pos.z)
		var wy := wb.get_wave_height(pos.x, pos.z, elapsed)
		var in_water := pos.y <= wy and gy < wy

		if bool(cdef.get("boss", false)) and not bool(c["dead"]):
			active_boss = c
			c["boss_t"] = float(c["boss_t"]) - dt
			if float(c["boss_t"]) <= 0.0:
				node.queue_free()
				creatures.remove_at(i)
				_show_toast(I18n.t("首领已离开海域！", "Boss left the area!"))
				continue

		if not bool(c["dead"]):
			c["flop_t"] = float(c["flop_t"]) - dt
			if bool(cdef.get("aggro", false)):
				var to_p := player_pos - pos
				var dist := to_p.length()
				to_p.y = 0.0
				var dir := to_p.normalized() if to_p.length_squared() > 0.01 else Vector3.ZERO
				var spd := 9.5 if str(c["id"]) == "albatross" else (5.4 if bool(cdef.get("boss", false)) else 4.2)
				vel.x = lerpf(vel.x, dir.x * spd, dt * 2.5)
				vel.z = lerpf(vel.z, dir.z * spd, dt * 2.5)
				node.look_at(Vector3(player_pos.x, pos.y, player_pos.z))
				if str(c["id"]) == "albatross":
					pos.y = lerpf(pos.y, maxf(gy, wy) + 4.8 + sin(elapsed * 3.0) * 1.5, dt * 2.0)
				c["atk_cd"] = float(c["atk_cd"]) - dt
				if dist < (4.0 if bool(cdef.get("boss", false)) else 2.2) and float(c["atk_cd"]) <= 0.0 and not driving_boat:
					c["atk_cd"] = 1.6
					_take_player_damage(float(cdef.get("dmg", 12)), I18n.t(cdef["zh"], cdef["en"]))
			elif float(c["flop_t"]) <= 0.0 and pos.y <= maxf(gy, wy) + 0.45:
				c["flop_t"] = randf_range(0.6, 1.6)
				vel.y = randf_range(4.2, 7.6)
				vel.x += randf_range(-4.5, 4.5)
				vel.z += randf_range(-4.5, 4.5)
				node.rotation.y += randf_range(-2.4, 2.4)
		else:
			node.rotation.z = lerpf(node.rotation.z, PI * 0.5, dt * 8.0)

		if str(c["id"]) != "albatross" or bool(c["dead"]):
			if in_water:
				vel.y += (wy - pos.y) * 10.0 * dt
				vel *= 0.95
			else:
				vel.y -= 18.0 * dt

		pos += vel * dt
		if pos.y < gy + 0.18:
			pos.y = gy + 0.18
			vel.y = maxf(0.0, vel.y)
			vel.x *= 0.84
			vel.z *= 0.84
		c["pos"] = pos
		c["vel"] = vel
		node.position = pos

	if not active_boss.is_empty():
		boss_panel.visible = true
		var bd: Dictionary = active_boss["def"]
		lbl_boss_name.text = "☠️ %s" % I18n.t(bd["zh"], bd["en"])
		bar_boss_hp.value = (float(active_boss["hp"]) / float(active_boss["max_hp"])) * 100.0
		var sec := int(active_boss["boss_t"])
		lbl_boss_time.text = "%02d:%02d" % [sec / 60, sec % 60]
	else:
		boss_panel.visible = false

func _update_dynamites(dt: float) -> void:
	for i in range(dynamites.size() - 1, -1, -1):
		var d: Dictionary = dynamites[i]
		d["fuse"] = float(d["fuse"]) - dt
		var v: Vector3 = d["vel"]
		v.y -= 18.0 * dt
		var p: Vector3 = (d["pos"] as Vector3) + v * dt
		var gy := wb.get_ground_height(p.x, p.z)
		if p.y < gy + 0.15:
			p.y = gy + 0.15
			v *= 0.5
		d["pos"] = p
		d["vel"] = v
		var node: Node3D = d["node"]
		node.position = p
		node.rotation.x += dt * 7.0
		if float(d["fuse"]) <= 0.0:
			node.queue_free()
			dynamites.remove_at(i)
			_explode_at(p)

func _update_viewmodel(dt: float) -> void:
	var held = GameState.get_held_item()
	var key := "empty" if held == null else "%s:%s:%s" % [held["kind"], held["id"], str(held.get("drip", false))]
	if key != vm_key:
		vm_key = key
		for ch in vm_holder.get_children():
			ch.queue_free()
		if held != null:
			var path := ""
			var tint := ""
			var sc := 1.0
			if str(held["kind"]) == "rod":
				path = "crab_rod.glb" if str(held["id"]) == "crab_rod" else "fishing_rod.glb"
			elif str(held["kind"]) == "weapon":
				path = "weapons/%s.glb" % Config.WEAPONS[str(held["id"])]["model"]
			elif str(held["kind"]) == "creature":
				var cd: Dictionary = Config.CREATURES[str(held["id"])]
				path = "creatures/%s.glb" % cd["model"]
				tint = str(cd["color"])
				sc = minf(0.8, float(cd["scale"]) * 0.55)
			if not path.is_empty():
				var m := wb.load_model(path)
				if not tint.is_empty() or bool(held.get("drip", false)):
					wb.tint_model(m, tint, bool(held.get("drip", false)))
				m.scale = Vector3.ONE * sc
				vm_holder.add_child(m)

	vm_recoil = maxf(0.0, vm_recoil - dt * 1.4)
	vm_swing = maxf(0.0, vm_swing - dt * 5.0)
	var moving := grounded and (Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D))
	var bob := sin(elapsed * 10.0) * 0.025 if moving else 0.0
	var target := Vector3(0.0 if is_ads else 0.34, (-0.18 if is_ads else -0.30) + bob, -0.58 + vm_recoil)
	vm_holder.position = vm_holder.position.lerp(target, minf(1.0, dt * 16.0))
	vm_holder.rotation = Vector3(cast_charge * 0.85 + vm_recoil * 1.2 - sin(vm_swing * PI) * 0.9, vm_swing * 0.4, 0.0)

func _update_network(dt: float) -> void:
	if GameState.network_role == "solo":
		return
	net_timer += dt
	if net_timer >= 0.066:
		net_timer = 0.0
		var held = GameState.get_held_item()
		Net.broadcast_pose(player_pos, yaw, str(held["id"]) if held != null else "", bait_mesh.visible, bait_pos)
		if driving_boat:
			Net.broadcast_boat(boat_pos, boat_yaw, GameState.local_peer_id)

func _on_remote_pose(pid: int, pos: Vector3, ryaw: float, _held_id: String, has_bait: bool, bpos: Vector3) -> void:
	if not remote_players.has(pid):
		var node := wb.load_model("player_bean.glb")
		add_child(node)
		var lm := ImmediateMesh.new()
		var li := MeshInstance3D.new()
		li.mesh = lm
		add_child(li)
		remote_players[pid] = {"node": node, "line_mesh": lm, "target_pos": pos, "target_yaw": ryaw, "has_bait": has_bait, "bait_pos": bpos}
	var rp: Dictionary = remote_players[pid]
	rp["target_pos"] = pos
	rp["target_yaw"] = ryaw
	rp["has_bait"] = has_bait
	rp["bait_pos"] = bpos

func _update_remote_players(dt: float) -> void:
	for pid in remote_players.keys():
		var rp: Dictionary = remote_players[pid]
		var node: Node3D = rp["node"]
		node.position = node.position.lerp(rp["target_pos"], minf(1.0, dt * 12.0))
		node.rotation.y = float(rp["target_yaw"])
		var lm: ImmediateMesh = rp["line_mesh"]
		lm.clear_surfaces()
		if bool(rp["has_bait"]):
			lm.surface_begin(Mesh.PRIMITIVE_LINES)
			lm.surface_add_vertex(node.position + Vector3(0, 1.4, 0))
			lm.surface_add_vertex(rp["bait_pos"])
			lm.surface_end()

func _update_tracers(dt: float) -> void:
	for i in range(tracers.size() - 1, -1, -1):
		tracers[i]["ttl"] = float(tracers[i]["ttl"]) - dt
		if float(tracers[i]["ttl"]) <= 0.0:
			(tracers[i]["node"] as Node3D).queue_free()
			tracers.remove_at(i)

func _update_radar() -> void:
	if radar == null:
		return
	radar.player_pos = player_pos
	radar.player_yaw = yaw
	radar.boat_pos = boat_pos
	var pts: Array[Vector3] = []
	for rp in remote_players.values():
		pts.append((rp["node"] as Node3D).position)
	radar.remote_positions = pts
	radar.queue_redraw()

# ---------------- HUD & MODALS ----------------
func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)

	# Crosshair + Hitmarker
	var ch := CenterContainer.new()
	ch.set_anchors_preset(Control.PRESET_FULL_RECT)
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(ch)
	var dot := Label.new()
	dot.text = "•"
	dot.add_theme_font_size_override("font_size", 22)
	ch.add_child(dot)

	lbl_hitmarker = Label.new()
	lbl_hitmarker.text = "✕"
	lbl_hitmarker.add_theme_font_size_override("font_size", 28)
	lbl_hitmarker.visible = false
	ch.add_child(lbl_hitmarker)

	# Sniper Scope Overlay
	scope_overlay = ColorRect.new()
	scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_overlay.color = Color(0, 0, 0, 0.35)
	scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope_overlay.visible = false
	hud_layer.add_child(scope_overlay)

	# Top Left: Island & Room Code
	var tl := VBoxContainer.new()
	tl.position = Vector2(18, 14)
	hud_layer.add_child(tl)
	lbl_island = Label.new()
	lbl_island.add_theme_font_size_override("font_size", 20)
	lbl_island.add_theme_color_override("font_color", Color("#FFEF4D"))
	tl.add_child(lbl_island)
	lbl_room = Label.new()
	lbl_room.add_theme_font_size_override("font_size", 14)
	lbl_room.add_theme_color_override("font_color", Color("#9AD8FF"))
	lbl_room.text = ("ROOM: %s (Cloudflare TURN)" % GameState.room_code) if not GameState.room_code.is_empty() else "SOLO"
	tl.add_child(lbl_room)

	# Top Right: Money
	lbl_money = Label.new()
	lbl_money.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lbl_money.offset_left = -200
	lbl_money.offset_top = 14
	lbl_money.offset_right = -20
	lbl_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_money.add_theme_font_size_override("font_size", 30)
	lbl_money.add_theme_color_override("font_color", Color("#FFEF4D"))
	hud_layer.add_child(lbl_money)

	# Top Center: Boss Bar
	boss_panel = PanelContainer.new()
	boss_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	boss_panel.offset_left = 360
	boss_panel.offset_right = -360
	boss_panel.offset_top = 14
	boss_panel.visible = false
	hud_layer.add_child(boss_panel)
	var bvb := VBoxContainer.new()
	boss_panel.add_child(bvb)
	lbl_boss_name = Label.new()
	lbl_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_boss_name.add_theme_color_override("font_color", Color("#FF6B6B"))
	bvb.add_child(lbl_boss_name)
	bar_boss_hp = ProgressBar.new()
	bar_boss_hp.show_percentage = false
	bvb.add_child(bar_boss_hp)
	lbl_boss_time = Label.new()
	lbl_boss_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bvb.add_child(lbl_boss_time)

	# Toasts & Killscore Feed
	toast_box = VBoxContainer.new()
	toast_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toast_box.offset_top = 74
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(toast_box)

	ks_box = VBoxContainer.new()
	ks_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	ks_box.offset_left = -360
	ks_box.offset_right = -18
	ks_box.offset_top = 80
	ks_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(ks_box)

	# Center Prompts
	lbl_interact = Label.new()
	lbl_interact.set_anchors_preset(Control.PRESET_CENTER)
	lbl_interact.offset_left = -220
	lbl_interact.offset_right = 220
	lbl_interact.offset_top = 42
	lbl_interact.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_interact.add_theme_color_override("font_color", Color("#FFEF4D"))
	lbl_interact.visible = false
	hud_layer.add_child(lbl_interact)

	lbl_fishing = Label.new()
	lbl_fishing.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lbl_fishing.offset_top = -132
	lbl_fishing.offset_bottom = -104
	lbl_fishing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_fishing.add_theme_color_override("font_color", Color("#8BE0FF"))
	hud_layer.add_child(lbl_fishing)

	bar_cast = ProgressBar.new()
	bar_cast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar_cast.offset_left = -110
	bar_cast.offset_right = 110
	bar_cast.offset_top = -104
	bar_cast.offset_bottom = -88
	bar_cast.show_percentage = false
	bar_cast.visible = false
	hud_layer.add_child(bar_cast)

	# Bottom Left: Vitals
	var vit := VBoxContainer.new()
	vit.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vit.offset_left = 18
	vit.offset_top = -82
	vit.offset_right = 220
	hud_layer.add_child(vit)
	bar_hp = ProgressBar.new()
	bar_hp.value = 100
	vit.add_child(bar_hp)
	bar_hunger = ProgressBar.new()
	bar_hunger.value = 100
	vit.add_child(bar_hunger)

	# Bottom Center: Hotbar
	hotbar_box = HBoxContainer.new()
	hotbar_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar_box.offset_left = -280
	hotbar_box.offset_right = 280
	hotbar_box.offset_top = -86
	hotbar_box.offset_bottom = -14
	hotbar_box.alignment = BoxContainer.ALIGNMENT_CENTER
	hud_layer.add_child(hotbar_box)

	# Bottom Right: Bait & Ammo + Radar
	var br := VBoxContainer.new()
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.offset_left = -220
	br.offset_right = -18
	br.offset_top = -82
	hud_layer.add_child(br)
	lbl_bait = Label.new()
	lbl_bait.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_bait.add_theme_color_override("font_color", Color("#FFEF4D"))
	br.add_child(lbl_bait)
	lbl_ammo = Label.new()
	lbl_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_ammo.add_theme_color_override("font_color", Color("#7BED9F"))
	br.add_child(lbl_ammo)

	radar = RadarView.new()
	radar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	radar.offset_left = -174
	radar.offset_right = -18
	radar.offset_top = -256
	radar.offset_bottom = -100
	hud_layer.add_child(radar)

	# Chat Box
	var chat_wrap := VBoxContainer.new()
	chat_wrap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	chat_wrap.offset_left = 18
	chat_wrap.offset_top = -260
	chat_wrap.offset_right = 330
	hud_layer.add_child(chat_wrap)
	chat_log = VBoxContainer.new()
	chat_wrap.add_child(chat_log)
	chat_input = LineEdit.new()
	chat_input.visible = false
	chat_input.placeholder_text = I18n.t("按 Enter 发送消息...", "Press Enter to send...")
	chat_input.text_submitted.connect(func(txt: String):
		Net.send_chat(txt)
		chat_input.text = ""
		chat_input.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	chat_wrap.add_child(chat_input)

	# Modal Overlay
	modal_bg = ColorRect.new()
	modal_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_bg.color = Color(0.04, 0.08, 0.14, 0.78)
	modal_bg.visible = false
	hud_layer.add_child(modal_bg)

	var mc := CenterContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_bg.add_child(mc)

	var mpanel := PanelContainer.new()
	mpanel.custom_minimum_size = Vector2(760, 520)
	var msb := StyleBoxFlat.new()
	msb.bg_color = Color("#142538")
	msb.border_color = Color("#FFEF4D")
	msb.set_border_width_all(2)
	msb.set_corner_radius_all(14)
	msb.set_content_margin_all(18)
	mpanel.add_theme_stylebox_override("panel", msb)
	mc.add_child(mpanel)

	var mvb := VBoxContainer.new()
	mpanel.add_child(mvb)
	var mhdr := HBoxContainer.new()
	mvb.add_child(mhdr)
	modal_title = Label.new()
	modal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_title.add_theme_font_size_override("font_size", 22)
	modal_title.add_theme_color_override("font_color", Color("#FFEF4D"))
	mhdr.add_child(modal_title)
	var btn_x := Button.new()
	btn_x.text = "✕"
	btn_x.pressed.connect(_close_modal)
	mhdr.add_child(btn_x)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mvb.add_child(scroll)
	modal_body = VBoxContainer.new()
	modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 10)
	scroll.add_child(modal_body)

func _refresh_hud() -> void:
	if lbl_money == null:
		return
	lbl_money.text = "$%d" % GameState.money
	var b: Dictionary = Config.BAITS.get(GameState.active_bait, {})
	lbl_bait.text = "%s [B]: %s" % [I18n.t("饵料", "Bait"), I18n.t(str(b.get("zh", "")), str(b.get("en", "")))]

	var held = GameState.get_held_item()
	if held != null and str(held["kind"]) == "weapon" and int(held.get("max_ammo", 0)) > 0:
		lbl_ammo.visible = true
		lbl_ammo.text = "%s [R]: %d/%d" % [I18n.t("弹药", "Ammo"), int(held["ammo"]), int(held["max_ammo"])]
	else:
		lbl_ammo.visible = false

	for ch in hotbar_box.get_children():
		ch.queue_free()
	for i in range(GameState.max_slots):
		var it = GameState.inventory[i] if i < GameState.inventory.size() else null
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(78, 68)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#264466") if i == GameState.active_slot else Color(0.06, 0.12, 0.20, 0.8)
		sb.border_color = Color("#FFEF4D") if i == GameState.active_slot else (Color("#FF79C6") if (it != null and bool(it.get("drip", false))) else Color(1, 1, 1, 0.25))
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		p.add_theme_stylebox_override("panel", sb)
		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		lbl.add_theme_font_size_override("font_size", 12)
		if it != null:
			var prefix := ("✨" if bool(it.get("drip", false)) else "") + ("🔥" if bool(it.get("grilled", false)) else "")
			lbl.text = "%d\n%s%s" % [i + 1, prefix, I18n.t(it["zh"], it["en"])]
		else:
			lbl.text = str(i + 1)
		p.add_child(lbl)
		hotbar_box.add_child(p)

func _show_toast(msg: String) -> void:
	if toast_box == null:
		return
	var l := Label.new()
	l.text = msg
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color.WHITE)
	toast_box.add_child(l)
	get_tree().create_timer(3.6).timeout.connect(func(): l.queue_free())

func _show_killscore(cname: String, bonuses: Array[String], mult: float) -> void:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_color_override("font_color", Color("#FFEF4D"))
	l.text = "💀 %s · %.2fx\n%s" % [cname, mult, " · ".join(bonuses)]
	ks_box.add_child(l)
	get_tree().create_timer(4.2).timeout.connect(func(): l.queue_free())

func _add_chat_line(sender: String, text: String) -> void:
	var l := Label.new()
	l.text = "[%s] %s" % [sender, text]
	l.add_theme_font_size_override("font_size", 14)
	chat_log.add_child(l)
	while chat_log.get_child_count() > 6:
		chat_log.get_child(0).queue_free()

func _open_modal(title: String) -> void:
	modal_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	modal_title.text = title
	for ch in modal_body.get_children():
		ch.queue_free()
	modal_bg.visible = true

func _close_modal() -> void:
	modal_bg.visible = false
	modal_open = false
	if not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _open_shop_modal(island_id: int) -> void:
	_open_modal(I18n.t("商店 · %d号岛 ($%d)" % [island_id, GameState.money], "Shop · Island %d ($%d)" % [island_id, GameState.money]))
	var buy = func(cost: int, on_ok: Callable):
		if GameState.money < cost:
			_show_toast(I18n.t("金钱不足！", "Not enough money!"))
			return
		GameState.add_money(-cost)
		Net.broadcast_money_delta(-cost)
		Audio.play("cash")
		on_ok.call()
		_open_shop_modal(island_id)

	var add_row = func(title: String, cost: int, disabled: bool, cb: Callable):
		var b := Button.new()
		b.disabled = disabled
		b.text = "%s — $%d %s" % [title, cost, I18n.t("(已拥有)", "(Owned)") if disabled else ""]
		b.pressed.connect(cb)
		modal_body.add_child(b)

	# Rods & Upgrades
	var has_rod := GameState.inventory.any(func(x): return x != null and str(x["id"]) == "fishing_rod")
	add_row.call(I18n.t("🎣 标准钓竿 (更长抛竿距离)", "🎣 Fishing Rod (Longer Cast)"), 75, has_rod, func():
		buy.call(75, func():
			var rod := {"uid": "full_rod", "kind": "rod", "id": "fishing_rod", "zh": "钓竿", "en": "Fishing Rod"}
			var replaced := false
			for i in range(GameState.inventory.size()):
				if GameState.inventory[i] != null and str(GameState.inventory[i]["id"]) == "crab_rod":
					GameState.inventory[i] = rod
					replaced = true
					break
			if not replaced:
				GameState.add_inventory_item(rod)
		)
	)
	var slot_cost := 100 + (GameState.max_slots - 5) * 120
	add_row.call(I18n.t("🎒 额外物品栏位 (%d/8)" % GameState.max_slots, "🎒 Extra Slot (%d/8)" % GameState.max_slots), slot_cost, GameState.max_slots >= 8, func():
		buy.call(slot_cost, func():
			GameState.max_slots += 1
			GameState.inventory.append(null)
		)
	)
	var motor_cost := 180 if GameState.motor_level == 0 else 420
	add_row.call(I18n.t("🚤 船马达升级 (Lv.%d/2)" % GameState.motor_level, "🚤 Boat Motor Upgrade (Lv.%d/2)" % GameState.motor_level), motor_cost, GameState.motor_level >= 2, func():
		buy.call(motor_cost, func(): GameState.motor_level += 1)
	)
	var wish_cost := 150 + GameState.wishbone_level * 180
	add_row.call(I18n.t("✨ 许愿骨 Lv.%d (提高极品鱼概率)" % (GameState.wishbone_level + 1), "✨ Wishbone Lv.%d (More Drip Fish)" % (GameState.wishbone_level + 1)), wish_cost, GameState.wishbone_level >= 5, func():
		buy.call(wish_cost, func(): GameState.wishbone_level += 1)
	)
	var bul_cost := 140 + GameState.bullet_level * 160
	add_row.call(I18n.t("💥 升级子弹 Lv.%d (+25%%枪伤)" % (GameState.bullet_level + 1), "💥 Upgrade Bullets Lv.%d (+25%% DMG)" % (GameState.bullet_level + 1)), bul_cost, GameState.bullet_level >= 5, func():
		buy.call(bul_cost, func(): GameState.bullet_level += 1)
	)

	# Weapon Attachments
	for aid in Config.ATTACHMENTS.keys():
		var a: Dictionary = Config.ATTACHMENTS[aid]
		var owned := GameState.owned_attachments.has(aid)
		add_row.call("🔧 %s — %s" % [I18n.t(a["zh"], a["en"]), I18n.t(a["desc_zh"], a["desc_en"])], int(a["cost"]), owned, func():
			buy.call(int(a["cost"]), func(): GameState.owned_attachments.append(aid))
		)

	# Baits
	for bid in Config.BAITS.keys():
		var b: Dictionary = Config.BAITS[bid]
		if int(b["cost"]) <= 0:
			continue
		var owned := GameState.owned_baits.has(bid)
		add_row.call("🪱 %s — %s" % [I18n.t(b["zh"], b["en"]), I18n.t(b["desc_zh"], b["desc_en"])], int(b["cost"]), owned, func():
			buy.call(int(b["cost"]), func():
				GameState.owned_baits.append(bid)
				GameState.active_bait = bid
			)
		)

	# Weapons
	for wid in Config.WEAPONS.keys():
		var w: Dictionary = Config.WEAPONS[wid]
		var is_exp := str(w["kind"]) == "explosive"
		var owned := (not is_exp) and GameState.inventory.any(func(x): return x != null and str(x["id"]) == wid)
		add_row.call("🔫 %s (DMG %d)" % [I18n.t(w["zh"], w["en"]), int(w["dmg"])], int(w["cost"]), owned, func():
			buy.call(int(w["cost"]), func():
				var m := GameState.get_effective_mag(wid)
				GameState.add_inventory_item({"uid": "%s_%d" % [wid, randi()], "kind": "weapon", "id": wid, "zh": w["zh"], "en": w["en"], "ammo": m, "max_ammo": m})
			)
		)

func _open_npc_modal(island_id: int) -> void:
	var isl: Dictionary = Config.ISLANDS[island_id - 1]
	_open_modal(I18n.t(isl["npc_zh"], isl["npc_en"]))
	var lbl := Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	var btn := Button.new()
	match island_id:
		1:
			lbl.text = I18n.t("“唔，你撞船到这儿了吧？那只长腿蜘蛛蟹天天偷喝我的啤酒！拿上空酒罐挂在钓竿上把它钓出来干掉，我就把我的摩托艇钥匙和 2号岛坐标给你！”", "\"Did you crash here? A Spider Crab keeps stealing my beer! Use this Empty Beer Can to catch and defeat it, and I'll give you my Boat Keys!\"")
			var has_can := GameState.owned_baits.has("empty_beer_can")
			btn.disabled = has_can
			btn.text = I18n.t("已领取空酒罐（按 B 切换并甩竿）", "Empty Beer Can Claimed (Press B & Cast!)") if has_can else I18n.t("领取免费【空酒罐】首领饵", "Claim Free [Empty Beer Can]")
			btn.pressed.connect(func():
				GameState.owned_baits.append("empty_beer_can")
				GameState.active_bait = "empty_beer_can"
				GameState.quests["i1_beer_given"] = true
				_refresh_hud()
				_close_modal()
			)
		2:
			lbl.text = I18n.t("“请用蚂蟥饵帮我钓出大食人鲳！记得带枪，击败它我会把 3号热带荒漠岛的坐标加到你的雷达上！”", "\"Use Leech Bait to catch the Giant Piranha! Bring a gun—defeating it unlocks Island 3!\"")
			var has_b := GameState.owned_baits.has("leech_bait")
			btn.disabled = has_b
			btn.text = I18n.t("已拥有蚂蟥饵", "Have Leech Bait") if has_b else I18n.t("领取【蚂蟥饵】", "Claim [Leech Bait]")
			btn.pressed.connect(func():
				GameState.owned_baits.append("leech_bait")
				GameState.active_bait = "leech_bait"
				_refresh_hud()
				_close_modal()
			)
		3:
			lbl.text = I18n.t("“烤鱼可以卖 1.5 倍价钱！海里的河鲀首领最喜欢胡萝卜，击败它解锁 4号悬崖赌场岛！”", "\"Grilled fish sell for 1.5x! Feed a Carrot lure to summon the Pufferfish Boss and unlock Island 4!\"")
			var has_c := GameState.owned_baits.has("carrot")
			btn.disabled = has_c
			btn.text = I18n.t("已拥有胡萝卜", "Have Carrot") if has_c else I18n.t("领取【胡萝卜】首领饵", "Claim [Carrot]")
			btn.pressed.connect(func():
				GameState.owned_baits.append("carrot")
				GameState.active_bait = "carrot"
				_refresh_hud()
				_close_modal()
			)
		4:
			lbl.text = I18n.t("“欢迎来到悬崖赌场岛！用极品(Drip)鱼玩老虎机抽皮肤，在商店买专业首领饵召唤信天翁，击败它解锁 5号火山岛！”", "\"Feed Drip fish into the Slot Machine for skins, and buy Professional Boss Lure to fight the Albatross!\"")
			btn.text = I18n.t("明白！", "Got it!")
			btn.pressed.connect(_close_modal)
		_:
			lbl.text = I18n.t("“这里是 5号火山岛！用科技首领饵钓出最终首领【变异弓头鲸】，击败它后互动火山口祭坛即可通关！”", "\"This is the Volcano! Use Scientific Boss Lure for the Mutated Bowhead Whale, then visit the crater to win!\"")
			btn.text = I18n.t("决战开始！", "Let's go!")
			btn.pressed.connect(_close_modal)
	modal_body.add_child(lbl)
	modal_body.add_child(btn)

func _open_casino_modal() -> void:
	_open_modal(I18n.t("🎰 荒岛轮盘赌 ($%d)" % GameState.money, "🎰 Island Roulette ($%d)" % GameState.money))
	var spin = func(pick: String):
		if GameState.money < 50:
			_show_toast(I18n.t("至少需要 $50！", "Need $50!"))
			return
		GameState.add_money(-50)
		var r := randf()
		var res := "green" if r < 0.07 else ("red" if r < 0.535 else "black")
		if res == pick:
			var win := 700 if pick == "green" else 100
			GameState.add_money(win)
			Audio.play("cash")
			_show_toast(I18n.t("🎉 开出 %s！赢得 $%d！" % [res.to_upper(), win], "🎉 Landed %s! Won $%d!" % [res.to_upper(), win]))
		else:
			_show_toast(I18n.t("💸 开出 %s，输掉 $50" % res.to_upper(), "💸 Landed %s, lost $50" % res.to_upper()))
		_open_casino_modal()
	for pair in [["black", I18n.t("押黑色 2x ($50)", "Bet Black 2x ($50)")], ["red", I18n.t("押红色 2x ($50)", "Bet Red 2x ($50)")], ["green", I18n.t("押绿色 14x ($50)", "Bet Green 14x ($50)")]]:
		var b := Button.new()
		b.text = pair[1]
		b.pressed.connect(func(): spin.call(pair[0]))
		modal_body.add_child(b)

func _open_slot_modal() -> void:
	_open_modal(I18n.t("✨ 幸运老虎机 (Reel of Fortune)", "✨ Reel of Fortune"))
	var drip_idx := -1
	for i in range(GameState.inventory.size()):
		var it = GameState.inventory[i]
		if it != null and str(it["kind"]) == "creature" and bool(it.get("drip", false)):
			drip_idx = i
			break
	var info := Label.new()
	info.text = I18n.t("投入一只 ✨极品(Drip) 生物抽稀有皮肤 + $250！\n已解锁皮肤：%s" % ", ".join(GameState.unlocked_skins), "Insert a ✨Drip creature for Skins + $250!\nUnlocked: %s" % ", ".join(GameState.unlocked_skins))
	modal_body.add_child(info)
	var b := Button.new()
	b.disabled = drip_idx < 0
	b.text = I18n.t("投入极品鱼摇奖！", "Insert Drip Fish & SPIN!") if drip_idx >= 0 else I18n.t("背包中没有极品鱼（买许愿骨可提概率）", "No Drip fish in inventory")
	b.pressed.connect(func():
		GameState.inventory[drip_idx] = null
		var skins := ["Golden Rod", "Neon Shark Pistol", "Volcano Boat", "Cyber Sniper", "Rainbow Shotgun"]
		var won: String = skins[randi() % skins.size()]
		if not GameState.unlocked_skins.has(won):
			GameState.unlocked_skins.append(won)
		GameState.add_money(250)
		Audio.play("cash")
		_show_toast(I18n.t("🎰 中奖！解锁皮肤【%s】+ $250！" % won, "🎰 JACKPOT! Unlocked [%s] + $250!" % won))
		_open_slot_modal()
	)
	modal_body.add_child(b)

func _open_journal_modal() -> void:
	var total := Config.CREATURES.size()
	var caught := 0
	for k in Config.CREATURES.keys():
		if bool(GameState.journal.get(k, {}).get("caught", false)):
			caught += 1
	_open_modal(I18n.t("📖 鱼类图鉴 (%d/%d)" % [caught, total], "📖 Fishpedia (%d/%d)" % [caught, total]))
	for cid in Config.CREATURES.keys():
		var c: Dictionary = Config.CREATURES[cid]
		var rec: Dictionary = GameState.journal.get(cid, {})
		var ok := bool(rec.get("caught", false))
		var l := Label.new()
		l.text = "%s | %s | $%d | %s" % [
			I18n.t(c["zh"], c["en"]) if ok else "???",
			c["rarity"], int(c["worth"]),
			("最大 %.2fkg %s" % [float(rec["max_weight"]), "✨DRIP" if bool(rec["drip"]) else ""]) if ok else I18n.t("未捕获", "Undiscovered")
		]
		modal_body.add_child(l)

func _open_pause_modal() -> void:
	_open_modal(I18n.t("暂停菜单 (Paused)", "Paused"))
	var b_res := Button.new()
	b_res.text = I18n.t("继续游戏", "Resume")
	b_res.pressed.connect(_close_modal)
	modal_body.add_child(b_res)

	var b_ff := Button.new()
	b_ff.text = I18n.t("友军伤害: %s" % ("开" if GameState.friendly_fire else "关"), "Friendly Fire: %s" % ("ON" if GameState.friendly_fire else "OFF"))
	b_ff.pressed.connect(func():
		GameState.friendly_fire = not GameState.friendly_fire
		_open_pause_modal()
	)
	modal_body.add_child(b_ff)

	var b_lang := Button.new()
	b_lang.text = "切换语言 / Language: 简体中文 ↔ English"
	b_lang.pressed.connect(func():
		I18n.toggle_lang()
		_refresh_hud()
		_open_pause_modal()
	)
	modal_body.add_child(b_lang)

	var b_menu := Button.new()
	b_menu.text = I18n.t("返回主菜单", "Return to Main Menu")
	b_menu.pressed.connect(func():
		Net.leave_room()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	modal_body.add_child(b_menu)

func _open_victory_modal() -> void:
	_open_modal(I18n.t("🏆 HOW TO FISH · 通关成功！", "🏆 HOW TO FISH · VICTORY!"))
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.text = I18n.t("🎉 恭喜你征服全部 5 座岛屿与最终首领变异弓头鲸，成功学会《如何钓鱼》！\n关闭此窗口可继续自由探索 5 主岛 + 5 迷你岛、收集 49 种全图鉴与极品皮肤！", "🎉 You conquered all 5 islands and the Mutated Bowhead Whale! Close to keep exploring all 49 creatures!")
	modal_body.add_child(l)
