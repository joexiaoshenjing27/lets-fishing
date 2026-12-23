class_name WorldBuilder
extends Node3D

var water_mat: ShaderMaterial = null
var interactables: Array[Dictionary] = []
var _model_cache: Dictionary = {}

func get_wave_height(x: float, z: float, t: float) -> float:
	return (
		sin(x * 0.08 + t * 1.4) * 0.22
		+ cos(z * 0.07 + t * 1.15) * 0.18
		+ sin((x + z) * 0.05 - t * 0.9) * 0.12
	)

func get_island_at(x: float, z: float) -> Dictionary:
	for isl in Config.ISLANDS:
		var p: Vector3 = isl["pos"]
		var r: float = float(isl["radius"])
		if Vector2(x - p.x, z - p.z).length() <= r + 15.0:
			return isl
	for mi in Config.MINI_ISLANDS:
		var p: Vector3 = mi["pos"]
		var r: float = float(mi["radius"])
		if Vector2(x - p.x, z - p.z).length() <= r + 8.0:
			return mi
	return {}

func get_ground_height(x: float, z: float) -> float:
	var best_y := -6.0
	for isl in Config.ISLANDS:
		var p: Vector3 = isl["pos"]
		var r: float = float(isl["radius"])
		var dx := x - p.x
		var dz := z - p.z
		var dist := sqrt(dx * dx + dz * dz)
		# Wooden Dock extending +Z
		if absf(dx) <= 3.1 and dz >= r - 6.0 and dz <= r + 10.0:
			best_y = maxf(best_y, 1.15)
		if dist < r + 7.0:
			var t := maxf(0.0, 1.0 - dist / r)
			var h := -2.2 + pow(t, 0.62) * 5.2
			var theme := str(isl["theme"])
			if theme == "cliffs" and dist < r * 0.55:
				h += (1.0 - dist / (r * 0.55)) * 5.8
			elif theme == "volcano":
				if dist < 14.0:
					h = 8.0 - (1.0 - dist / 14.0) * 4.2
				elif dist < 27.0:
					h += (1.0 - absf(dist - 17.0) / 10.0) * 5.2
			h += sin(x * 0.17) * cos(z * 0.17) * 0.35 * t
			best_y = maxf(best_y, h)
	for mi in Config.MINI_ISLANDS:
		var p: Vector3 = mi["pos"]
		var r: float = float(mi["radius"])
		var dist := Vector2(x - p.x, z - p.z).length()
		if dist < r + 4.0:
			var t := maxf(0.0, 1.0 - dist / r)
			best_y = maxf(best_y, -1.8 + pow(t, 0.65) * 4.2)
	return best_y

func load_model(rel_path: String) -> Node3D:
	var full := "res://assets/models/%s" % rel_path
	if not _model_cache.has(full):
		if ResourceLoader.exists(full):
			_model_cache[full] = load(full)
		else:
			_model_cache[full] = null
	var packed = _model_cache[full]
	if packed is PackedScene:
		return (packed as PackedScene).instantiate() as Node3D
	var fallback := MeshInstance3D.new()
	fallback.mesh = BoxMesh.new()
	return fallback

func tint_model(root: Node, hex_color: String, is_drip: bool = false) -> void:
	for child in root.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var mat := StandardMaterial3D.new()
			if is_drip:
				mat.albedo_color = Color("#FFD700")
				mat.metallic = 0.9
				mat.roughness = 0.15
				mat.emission_enabled = true
				mat.emission = Color("#9B59B6")
				mat.emission_energy_multiplier = 0.6
				mi.material_override = mat
			elif not hex_color.is_empty() and (mi.name.contains("Body") or mi.name.contains("Shell") or mi.name.contains("Carapace")):
				mat.albedo_color = Color(hex_color)
				mat.roughness = 0.55
				mi.material_override = mat
		tint_model(child, hex_color, is_drip)

func build_world() -> void:
	interactables.clear()
	_build_sky_and_sun()
	_build_ocean()
	for isl in Config.ISLANDS:
		_build_main_island(isl)
	for mi in Config.MINI_ISLANDS:
		_build_mini_island(mi)

func _build_sky_and_sun() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#39A2DB")
	sky_mat.sky_horizon_color = Color("#A8E6FA")
	sky_mat.ground_bottom_color = Color("#1B6CA8")
	sky_mat.ground_horizon_color = Color("#8ADBF5")
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.fog_enabled = true
	env.fog_light_color = Color("#8FD9F8")
	env.fog_density = 0.0012
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#FFF4D4")
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-48, 35, 0)
	add_child(sun)

func _build_ocean() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2600, 2600)
	plane.subdivide_width = 140
	plane.subdivide_depth = 140

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled;

uniform float u_time = 0.0;
uniform vec3 u_deep : source_color = vec3(0.05, 0.33, 0.50);
uniform vec3 u_shallow : source_color = vec3(0.16, 0.67, 0.79);
varying float v_wave;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wp.x * 0.08 + u_time * 1.4) * 0.22
	        + cos(wp.z * 0.07 + u_time * 1.15) * 0.18
	        + sin((wp.x + wp.z) * 0.05 - u_time * 0.9) * 0.12;
	VERTEX.y += w;
	v_wave = w;
}

void fragment() {
	float crest = smoothstep(0.18, 0.44, v_wave);
	vec3 col = mix(u_deep, u_shallow, 0.45 + v_wave * 0.85);
	col = mix(col, vec3(0.94, 0.98, 1.0), crest * 0.45);
	ALBEDO = col;
	ROUGHNESS = 0.22;
	ALPHA = 0.91;
}
"""
	water_mat = ShaderMaterial.new()
	water_mat.shader = shader
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = water_mat
	add_child(mi)

func _build_terrain_mesh(center: Vector3, radius: float, ground_col: Color, sand_col: Color, is_volcano: bool) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var span := radius * 2.3
	var step := span / float(segs)
	var rock_col := Color("#565C63")
	var lava_col := Color("#FF4A12")

	var grid: Array = []
	for iz in range(segs + 1):
		var row: Array = []
		for ix in range(segs + 1):
			var lx := -span * 0.5 + ix * step
			var lz := -span * 0.5 + iz * step
			var wx := center.x + lx
			var wz := center.z + lz
			var wy := get_ground_height(wx, wz)
			row.append(Vector3(wx, wy, wz))
		grid.append(row)

	var col_for = func(v: Vector3) -> Color:
		var d := Vector2(v.x - center.x, v.z - center.z).length()
		if is_volcano and d < 11.5:
			return lava_col
		if v.y < 1.25:
			return sand_col
		if v.y > 5.6:
			return rock_col
		return ground_col

	for iz in range(segs):
		for ix in range(segs):
			var p00: Vector3 = grid[iz][ix]
			var p10: Vector3 = grid[iz][ix + 1]
			var p01: Vector3 = grid[iz + 1][ix]
			var p11: Vector3 = grid[iz + 1][ix + 1]
			for tri in [[p00, p10, p11], [p00, p11, p01]]:
				var n: Vector3 = ((tri[2] - tri[0]).cross(tri[1] - tri[0])).normalized()
				for pt in tri:
					st.set_normal(n)
					st.set_color(col_for.call(pt))
					st.add_vertex(pt)

	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	return mi

func _place(node: Node3D, cx: float, cz: float, rot_y: float = 0.0, y_off: float = 0.0) -> Vector3:
	var wy := get_ground_height(cx, cz) + y_off
	node.position = Vector3(cx, wy, cz)
	node.rotation.y = rot_y
	add_child(node)
	return node.position

func _build_main_island(isl: Dictionary) -> void:
	var p: Vector3 = isl["pos"]
	var r: float = float(isl["radius"])
	var id: int = int(isl["id"])
	var theme := str(isl["theme"])

	add_child(_build_terrain_mesh(p, r, isl["ground"], isl["sand"], theme == "volcano"))

	# Wooden Dock (+Z)
	var dock := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(5.8, 0.48, 16.0)
	dock.mesh = bm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color("#7A512A")
	dm.roughness = 0.9
	dock.material_override = dm
	dock.position = Vector3(p.x, 0.92, p.z + r + 2.0)
	add_child(dock)

	# NPC Fisherman
	var npc := load_model("npc_fisherman.glb")
	var npc_pos := _place(npc, p.x - 6.5, p.z + r * 0.42, 0.4)
	interactables.append({
		"id": "npc_%d" % id, "kind": "npc", "island": id, "pos": npc_pos,
		"zh": "[E] 与 %s 交谈" % isl["npc_zh"], "en": "[E] Talk to %s" % isl["npc_en"],
	})

	# Shop Stall
	var shop := load_model("props/shop_stall.glb")
	var shop_pos := _place(shop, p.x + 8.5, p.z + r * 0.38, -0.45)
	interactables.append({
		"id": "shop_%d" % id, "kind": "shop", "island": id, "pos": shop_pos,
		"zh": "[E] 打开商店（钓竿/饵料/武器/配件/升级）", "en": "[E] Open Shop (Rods/Baits/Weapons/Attachments)",
	})

	# Sell Box
	var sell := load_model("props/sell_box.glb")
	var sell_pos := _place(sell, p.x + 2.5, p.z + r * 0.56, 0.0)
	interactables.append({
		"id": "sell_%d" % id, "kind": "sell", "island": id, "pos": sell_pos,
		"zh": "[E] 贩卖箱（卖出捕获的鱼）", "en": "[E] Sell Box (Sell Caught Fish)",
	})

	# Grill Box on Islands 1, 3, 5
	if id in [1, 3, 5]:
		var grill := load_model("props/grill_box.glb")
		var grill_pos := _place(grill, p.x - 11.5, p.z + r * 0.24, 0.5)
		interactables.append({
			"id": "grill_%d" % id, "kind": "grill", "island": id, "pos": grill_pos,
			"zh": "[E] 烧烤架（烤鱼售价 1.5x）", "en": "[E] Grill Box (Cook Fish 1.5x Value)",
		})

	# Slot Machine on Islands 1 & 4
	if id in [1, 4]:
		var slot := load_model("props/slot_machine.glb")
		var slot_pos := _place(slot, p.x + 13.5, p.z + r * 0.16, -0.8)
		interactables.append({
			"id": "slot_%d" % id, "kind": "slot", "island": id, "pos": slot_pos,
			"zh": "[E] 幸运老虎机（投入极品鱼抽皮肤）", "en": "[E] Reel of Fortune (Insert Drip Fish for Skins)",
		})

	# Roulette Casino on Islands 3 & 4
	if id in [3, 4]:
		var tbl := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.4
		cm.bottom_radius = 1.2
		cm.height = 1.0
		tbl.mesh = cm
		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = Color("#167A3E")
		tbl.material_override = tmat
		var cpos := _place(tbl, p.x + 14.0, p.z + 2.0, 0.0, 0.5)
		interactables.append({
			"id": "casino_%d" % id, "kind": "casino", "island": id, "pos": cpos,
			"zh": "[E] 荒岛轮盘赌（红/黑/绿 下注）", "en": "[E] Island Roulette (Bet Black/Red/Green)",
		})

	# Theme Landmarks
	if theme == "lighthouse":
		_place(load_model("props/lighthouse.glb"), p.x - 9.0, p.z - 10.0)
		for pt in [Vector2(13, -12), Vector2(-16, -4), Vector2(6, -19)]:
			_place(load_model("props/pine_tree.glb"), p.x + pt.x, p.z + pt.y, pt.x)
	elif theme == "forest":
		for i in range(14):
			var ang := float(i) / 14.0 * TAU
			var rad := 11.0 + float(i % 3) * 7.5
			_place(load_model("props/pine_tree.glb"), p.x + cos(ang) * rad, p.z + sin(ang) * rad, ang)
	elif theme == "desert":
		for i in range(10):
			var ang := float(i) / 10.0 * TAU
			var rad := 14.0 + float(i % 2) * 8.0
			_place(load_model("props/palm_tree.glb"), p.x + cos(ang) * rad, p.z + sin(ang) * rad, ang)
	elif theme == "volcano":
		var lava := MeshInstance3D.new()
		var lc := CylinderMesh.new()
		lc.top_radius = 10.5
		lc.bottom_radius = 10.5
		lc.height = 0.2
		lava.mesh = lc
		var lmat := StandardMaterial3D.new()
		lmat.albedo_color = Color("#FF4500")
		lmat.emission_enabled = true
		lmat.emission = Color("#FF5500")
		lmat.emission_energy_multiplier = 2.2
		lava.material_override = lmat
		lava.position = Vector3(p.x, 4.3, p.z)
		add_child(lava)
		interactables.append({
			"id": "volcano_crater", "kind": "volcano", "island": 5, "pos": Vector3(p.x, 5.0, p.z),
			"zh": "[E] 火山口祭坛（击败变异弓头鲸后通关！）", "en": "[E] Volcano Crater (Finish Game after Whale!)",
		})

func _build_mini_island(mi: Dictionary) -> void:
	var p: Vector3 = mi["pos"]
	var r: float = float(mi["radius"])
	add_child(_build_terrain_mesh(p, r, Color("#62A84D"), Color("#E6CF8B"), false))
	_place(load_model("props/palm_tree.glb"), p.x + 2.0, p.z - 1.5, 0.8)
