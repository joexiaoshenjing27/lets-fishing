extends SceneTree

const RIP_JSON := "c:/Users/xiaos/Documents/※Game/lets-fishing/rip/json"
const GAME_RIPPED := "res://ripped"
const LightmapSetScript := preload("res://runtime/lightmap_set.gd")

var asset_by_guid: Dictionary = {}
var asset_by_rel: Dictionary = {}
var lm_overrides: Dictionary = {}
var current_scene_name: String = ""
var current_scene_lm_lights: Array = []
var current_scene_lm_dirs: Array = []
var mesh_cache: Dictionary = {}
var mesh_bindposes_cache: Dictionary = {}
var mat_cache: Dictionary = {}
var shader_cache: Dictionary = {}
var collider_cache: Dictionary = {}

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	print("=== HTF Godot 4.8 Importer START ===")
	_ensure_dirs()
	var ap: Dictionary = _load_json(RIP_JSON + "/asset_paths.json")
	asset_by_guid = ap.get("byGuid", {})
	asset_by_rel = ap.get("byRel", {})
	lm_overrides = _load_json(RIP_JSON + "/lightmap_overrides.json")

	_import_meshes()
	_import_materials()
	_import_anims()
	_import_scenes()
	_import_prefabs()
	_import_ui()

	print("=== HTF Godot 4.8 Importer DONE in %.1fs ===" % [(Time.get_ticks_msec() - t0) / 1000.0])
	quit(0)

func _ensure_dirs() -> void:
	for sub in ["meshes", "materials", "anims", "scenes", "prefabs", "ui", "colliders"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GAME_RIPPED + "/" + sub))

func _load_json(abs_path: String) -> Variant:
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(txt) != OK:
		printerr("JSON parse error: ", abs_path, " -> ", j.get_error_message())
		return {}
	return j.data

func _shader_for_unity_name(sname: String) -> Shader:
	var map := {
		"Universal Render Pipeline/Lit": "res://shaders/ported/URP_Lit.gdshader",
		"Universal Render Pipeline/Unlit": "res://shaders/ported/URP_Unlit.gdshader",
		"Shader Graphs/DefaultShader": "res://shaders/ported/DefaultShader.gdshader",
		"Shader Graphs/LevelShader": "res://shaders/ported/LevelShader.gdshader",
		"Shader Graphs/CharacterShader": "res://shaders/ported/CharacterShader.gdshader",
		"Shader Graphs/WaterShader": "res://shaders/ported/WaterShader.gdshader",
		"Shader Graphs/SkyboxShader": "res://shaders/ported/SkyboxShader.gdshader",
		"Shader Graphs/CloudSphereShader": "res://shaders/ported/CloudSphereShader.gdshader",
		"Shader Graphs/Outline Shader": "res://shaders/ported/Outline_Shader.gdshader",
		"Shader Graphs/Grass": "res://shaders/ported/Grass.gdshader",
		"Shader Graphs/WindyDefault": "res://shaders/ported/WindyDefault.gdshader",
		"Shader Graphs/WindyDecorations": "res://shaders/ported/WindyDefault.gdshader",
		"Shader Graphs/BoatShader": "res://shaders/ported/BoatShader.gdshader",
		"Shader Graphs/FlagShader": "res://shaders/ported/FlagShader.gdshader",
		"Shader Graphs/DefaultMoving": "res://shaders/ported/DefaultShader.gdshader",
		"Shader Graphs/GlassShader": "res://shaders/ported/GlassShader.gdshader",
		"Shader Graphs/CookableGlassShader": "res://shaders/ported/GlassShader.gdshader",
		"Custom/DepthMaskShader": "res://shaders/ported/DepthMask.gdshader",
		"Shader Graphs/LavaShader": "res://shaders/ported/LavaShader.gdshader",
		"Shader Graphs/LavaballShader": "res://shaders/ported/LavaShader.gdshader",
	}
	var path: String = map.get(sname, "res://shaders/ported/Placeholder.gdshader")
	if not shader_cache.has(path):
		shader_cache[path] = load(path)
	return shader_cache[path]

func _import_meshes() -> void:
	var dir_path := RIP_JSON + "/meshes_opt"
	if not DirAccess.dir_exists_absolute(dir_path):
		dir_path = RIP_JSON + "/meshes"
	var idx: Dictionary = _load_json(dir_path + "/_index.json")
	var count := 0
	var errs := 0
	for key in idx.keys():
		var meta: Dictionary = _load_json("%s/%s.json" % [dir_path, key])
		if meta.is_empty():
			continue
		var bin_f := FileAccess.open("%s/%s" % [dir_path, str(meta["bin"])], FileAccess.READ)
		if bin_f == null:
			errs += 1
			continue
		var raw: PackedByteArray = bin_f.get_buffer(bin_f.get_length())
		bin_f.close()

		var segs: Dictionary = meta.get("segments", {})
		if not segs.has("pos") or not segs.has("indices"):
			continue

		var pos_arr := _read_vec3(raw, segs["pos"])
		var norm_arr := _read_vec3(raw, segs["normal"]) if segs.has("normal") else PackedVector3Array()
		var tan_arr := _read_f32(raw, segs["tangent"]) if segs.has("tangent") else PackedFloat32Array()
		var col_arr := _read_color(raw, segs["color"]) if segs.has("color") else PackedColorArray()
		var uv0_arr := _read_vec2(raw, segs["uv0"]) if segs.has("uv0") else PackedVector2Array()
		var uv1_arr := _read_vec2(raw, segs["uv1"]) if segs.has("uv1") else PackedVector2Array()
		var joints_arr := _read_i32(raw, segs["joints"]) if segs.has("joints") else PackedInt32Array()
		var weights_arr := _read_f32(raw, segs["weights"]) if segs.has("weights") else PackedFloat32Array()
		var all_idx := _read_i32(raw, segs["indices"])

		var vcount_pre := pos_arr.size()
		if joints_arr.size() == vcount_pre * 4 and weights_arr.is_empty():
			weights_arr.resize(vcount_pre * 4)
			for wi in range(vcount_pre):
				weights_arr[wi * 4] = 1.0
				weights_arr[wi * 4 + 1] = 0.0
				weights_arr[wi * 4 + 2] = 0.0
				weights_arr[wi * 4 + 3] = 0.0

		var raw_bps: Array = meta.get("bindPoses", [])
		if not raw_bps.is_empty():
			var bp_list: Array = []
			for a in raw_bps:
				if a is Array and a.size() >= 12:
					var bx := Vector3(float(a[0]), float(a[4]), float(a[8]))
					var by := Vector3(float(a[1]), float(a[5]), float(a[9]))
					var bz := Vector3(float(a[2]), float(a[6]), float(a[10]))
					var org := Vector3(float(a[3]), float(a[7]), float(a[11]))
					bp_list.append(Transform3D(Basis(bx, by, bz), org))
				else:
					bp_list.append(Transform3D.IDENTITY)
			mesh_bindposes_cache[key] = bp_list

		var am := ArrayMesh.new()
		am.resource_name = str(meta.get("name", key))
		var submeshes: Array = meta.get("subMeshes", [])
		if submeshes.is_empty():
			submeshes = [{"firstIndex": 0, "indexCount": all_idx.size(), "topology": 0}]

		var vcount := pos_arr.size()
		# Godot 4 front faces are CW: cross(v1-v0, v2-v0).dot(normal) < 0.
		# Flip any CCW triangles so every mesh renders right-side-out under cull_back!
		if all_idx.size() >= 3:
			var tri_total := all_idx.size() / 3
			var need_flip := false
			if norm_arr.size() == vcount:
				var step := maxi(1, tri_total / 2048)
				var ccw_votes := 0
				var cw_votes := 0
				var ti := 0
				while ti < tri_total:
					var i0 := all_idx[ti * 3]
					var i1 := all_idx[ti * 3 + 1]
					var i2 := all_idx[ti * 3 + 2]
					if i0 < vcount and i1 < vcount and i2 < vcount:
						var fn := (pos_arr[i1] - pos_arr[i0]).cross(pos_arr[i2] - pos_arr[i0])
						var vn := norm_arr[i0] + norm_arr[i1] + norm_arr[i2]
						var d := fn.dot(vn)
						if d > 1e-8:
							ccw_votes += 1
						elif d < -1e-8:
							cw_votes += 1
					ti += step
				need_flip = ccw_votes >= cw_votes
			else:
				# All rip/json meshes are exported in right-handed CCW; flip to Godot CW
				need_flip = true
			if need_flip:
				for ti in range(tri_total):
					var tmp := all_idx[ti * 3 + 1]
					all_idx[ti * 3 + 1] = all_idx[ti * 3 + 2]
					all_idx[ti * 3 + 2] = tmp

		var multi_sm := submeshes.size() > 1
		for sm in submeshes:
			if int(sm.get("topology", 0)) != 0:
				continue
			var first_i := int(sm.get("firstIndex", 0))
			var icount := int(sm.get("indexCount", 0))
			if icount <= 0 or first_i + icount > all_idx.size():
				continue
			var sub_idx := all_idx.slice(first_i, first_i + icount)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = pos_arr
			if norm_arr.size() == vcount:
				arrays[Mesh.ARRAY_NORMAL] = norm_arr
			if col_arr.size() == vcount:
				arrays[Mesh.ARRAY_COLOR] = col_arr
			if uv0_arr.size() == vcount:
				arrays[Mesh.ARRAY_TEX_UV] = uv0_arr
			if uv1_arr.size() == vcount:
				arrays[Mesh.ARRAY_TEX_UV2] = uv1_arr
			if joints_arr.size() == vcount * 4 and weights_arr.size() == vcount * 4:
				arrays[Mesh.ARRAY_BONES] = joints_arr
				arrays[Mesh.ARRAY_WEIGHTS] = weights_arr
			arrays[Mesh.ARRAY_INDEX] = sub_idx
			if multi_sm:
				# Compact vertices per surface so 113-submesh Combined Meshes don't duplicate 42 MB!
				arrays = _compact_surface_arrays(arrays)
				if arrays.is_empty():
					continue
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

		if am.get_surface_count() > 0:
			var out_p := "%s/meshes/%s.res" % [GAME_RIPPED, key]
			if ResourceSaver.save(am, out_p, ResourceSaver.FLAG_COMPRESS) == OK:
				mesh_cache[key] = out_p
				count += 1
			else:
				errs += 1
	print("Imported meshes: %d (errors: %d)" % [count, errs])

func _read_f32(raw: PackedByteArray, seg: Dictionary) -> PackedFloat32Array:
	var off := int(seg["offset"])
	var bsz := int(seg["bytes"])
	return raw.slice(off, off + bsz).to_float32_array()

func _read_i32(raw: PackedByteArray, seg: Dictionary) -> PackedInt32Array:
	var off := int(seg["offset"])
	var bsz := int(seg["bytes"])
	return raw.slice(off, off + bsz).to_int32_array()

func _read_vec2(raw: PackedByteArray, seg: Dictionary) -> PackedVector2Array:
	var f := _read_f32(raw, seg)
	var n := f.size() / 2
	var out := PackedVector2Array()
	out.resize(n)
	for i in range(n):
		out[i] = Vector2(f[i * 2], f[i * 2 + 1])
	return out

func _read_vec3(raw: PackedByteArray, seg: Dictionary) -> PackedVector3Array:
	var f := _read_f32(raw, seg)
	var n := f.size() / 3
	var out := PackedVector3Array()
	out.resize(n)
	for i in range(n):
		out[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	return out

func _read_color(raw: PackedByteArray, seg: Dictionary) -> PackedColorArray:
	var f := _read_f32(raw, seg)
	var n := f.size() / 4
	var out := PackedColorArray()
	out.resize(n)
	for i in range(n):
		out[i] = Color(f[i * 4], f[i * 4 + 1], f[i * 4 + 2], f[i * 4 + 3])
	return out

func _strip_u(name: String) -> String:
	return name.substr(1) if name.begins_with("_") else name

func _import_materials() -> void:
	var dir_path := RIP_JSON + "/materials"
	var idx: Dictionary = _load_json(dir_path + "/_index.json")
	var count := 0
	for guid in idx.keys():
		var md: Dictionary = _load_json("%s/%s.json" % [dir_path, guid])
		if md.is_empty():
			continue
		var sname: String = str(md.get("shaderName", ""))
		var sm := ShaderMaterial.new()
		sm.resource_name = str(md.get("name", guid))
		sm.shader = _shader_for_unity_name(sname)

		var kws: Array = md.get("keywords", [])
		var is_trans := kws.has("_SURFACE_TYPE_TRANSPARENT") or int(md.get("renderQueue", -1)) >= 3000
		if is_trans:
			sm.set_shader_parameter("Surface", 1.0)
		if kws.has("_ALPHATEST_ON"):
			sm.set_shader_parameter("AlphaClip", 1.0)

		var has_emission_kw := kws.has("_EMISSION")
		var floats: Dictionary = md.get("floats", {})
		for k in floats.keys():
			var uname := _strip_u(str(k))
			if uname == "Emission" and not has_emission_kw:
				sm.set_shader_parameter(uname, 0.0)
				continue
			sm.set_shader_parameter(uname, float(floats[k]))

		var colors: Dictionary = md.get("colors", {})
		for k in colors.keys():
			var uname := _strip_u(str(k))
			if floats.has(k):
				continue
			if uname == "EmissionColor" and not has_emission_kw:
				sm.set_shader_parameter(uname, Color(0, 0, 0, 1))
				continue
			var c: Array = colors[k]
			if c.size() >= 4:
				sm.set_shader_parameter(uname, Color(c[0], c[1], c[2], c[3]))

		var texs: Dictionary = md.get("texEnvs", {})
		for k in texs.keys():
			var tv: Dictionary = texs[k]
			var uname := _strip_u(str(k))
			var sc: Array = tv.get("scale", [1.0, 1.0])
			var of: Array = tv.get("offset", [0.0, 0.0])
			sm.set_shader_parameter(uname + "_ST", Vector4(sc[0], sc[1], of[0], of[1]))
			var tref = tv.get("texture")
			if tref is Dictionary:
				var tres := _resolve_asset(tref)
				if tres != "" and ResourceLoader.exists(tres):
					sm.set_shader_parameter(uname, load(tres))

		var out_p := "%s/materials/%s.tres" % [GAME_RIPPED, guid]
		if ResourceSaver.save(sm, out_p) == OK:
			mat_cache[guid] = out_p
			count += 1
	print("Imported materials: %d" % count)

func _resolve_asset(ref: Variant) -> String:
	if not (ref is Dictionary):
		return ""
	var g := str(ref.get("guid", ""))
	if g != "" and asset_by_guid.has(g):
		return str(asset_by_guid[g])
	var p := str(ref.get("path", ""))
	if p != "" and asset_by_rel.has(p):
		return str(asset_by_rel[p])
	return ""

func _import_anims() -> void:
	var dir_path := RIP_JSON + "/anims"
	var idx: Dictionary = _load_json(dir_path + "/_index.json")
	var count := 0
	for guid in idx.keys():
		var ad: Dictionary = _load_json("%s/%s.json" % [dir_path, guid])
		if ad.is_empty():
			continue
		var anim := Animation.new()
		anim.resource_name = str(ad.get("name", guid))
		anim.length = max(0.01, float(ad.get("length", 0.01)))
		anim.loop_mode = Animation.LOOP_LINEAR if bool(ad.get("loop", false)) else Animation.LOOP_NONE
		for c in ad.get("positions", []):
			var tidx := anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(tidx, NodePath(str(c["path"])))
			for k in c.get("keys", []):
				var v: Array = k["value"]
				anim.position_track_insert_key(tidx, float(k["time"]), Vector3(v[0], v[1], v[2]))
		for c in ad.get("rotations", []):
			var tidx := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(tidx, NodePath(str(c["path"])))
			for k in c.get("keys", []):
				var v: Array = k["value"]
				anim.rotation_track_insert_key(tidx, float(k["time"]), Quaternion(v[0], v[1], v[2], v[3]).normalized())
		for c in ad.get("scales", []):
			var tidx := anim.add_track(Animation.TYPE_SCALE_3D)
			anim.track_set_path(tidx, NodePath(str(c["path"])))
			for k in c.get("keys", []):
				var v: Array = k["value"]
				anim.scale_track_insert_key(tidx, float(k["time"]), Vector3(v[0], v[1], v[2]))
		if ResourceSaver.save(anim, "%s/anims/%s.res" % [GAME_RIPPED, guid]) == OK:
			count += 1
	print("Imported anims: %d" % count)

func _import_scenes() -> void:
	var dir_path := RIP_JSON + "/scenes"
	var idx: Dictionary = _load_json(dir_path + "/_index.json")
	var count := 0
	for sname in idx.keys():
		current_scene_name = str(sname)
		var sd: Dictionary = _load_json("%s/%s.json" % [dir_path, sname])
		if sd.is_empty():
			continue
		var root := _build_node_tree(sd, true)
		var ps := PackedScene.new()
		if ps.pack(root) == OK:
			if ResourceSaver.save(ps, "%s/scenes/%s.tscn" % [GAME_RIPPED, sname]) == OK:
				count += 1
		root.free()
	current_scene_name = ""
	current_scene_lm_lights.clear()
	current_scene_lm_dirs.clear()
	print("Imported scenes: %d" % count)

func _import_prefabs() -> void:
	var dir_path := RIP_JSON + "/prefabs"
	var idx: Dictionary = _load_json(dir_path + "/_index.json")
	var count := 0
	for guid in idx.keys():
		var pinfo: Dictionary = idx[guid]
		var fname: String = str(pinfo["file"])
		var pd: Dictionary = _load_json("%s/%s" % [dir_path, fname])
		if pd.is_empty():
			continue
		var root := _build_node_tree(pd, false)
		var ps := PackedScene.new()
		if ps.pack(root) == OK:
			var out_name := fname.get_basename()
			if ResourceSaver.save(ps, "%s/prefabs/%s.tscn" % [GAME_RIPPED, out_name]) == OK:
				count += 1
		root.free()
	print("Imported prefabs: %d" % count)

func _is_junk_scene_node(nd: Dictionary) -> bool:
	var nm := str(nd.get("name", ""))
	var tag := str(nd.get("tag", ""))
	if tag == "EditorOnly":
		return true
	if nm in ["BakeWater", "BakingStuff", "DevLayout", "CloudSphereTop", "CloudSphereFar",
			"DevIsland", "Island1Source", "Island2Source", "Island3Source",
			"Island4Source", "Island5Source", "BoatMask"]:
		return true
	if nm.begins_with("ParkourTestingSource"):
		return true
	return false

func _build_node_tree(data: Dictionary, is_scene: bool) -> Node3D:
	var root := Node3D.new()
	root.name = str(data.get("name", "Root"))
	var nodes_map: Dictionary = data.get("nodes", {})
	var created: Dictionary = {}

	if is_scene:
		_add_scene_environment(root, data)

	# Precompute hierarchy activity & junk-subtree flags so inactive nodes disable colliders
	# and scene editor/baking/cloud/source junk subtrees are stripped cleanly.
	var active_in_hier: Dictionary = {}
	var skip_node: Dictionary = {}
	for tf_id_str in nodes_map.keys():
		var cur := str(tf_id_str)
		var act := true
		var junk := false
		var depth := 0
		while cur != "" and cur != "0" and nodes_map.has(cur) and depth < 64:
			var cnd: Dictionary = nodes_map[cur]
			if not bool(cnd.get("active", true)):
				act = false
			if (is_scene and _is_junk_scene_node(cnd)) or str(cnd.get("name", "")) == "BoatMask":
				junk = true
				break
			cur = str(int(cnd.get("fatherID", 0)))
			depth += 1
		active_in_hier[str(tf_id_str)] = act
		skip_node[str(tf_id_str)] = junk

	var pending_smrs: Array = []
	var pending_iks: Array = []

	for tf_id_str in nodes_map.keys():
		if bool(skip_node.get(str(tf_id_str), false)):
			continue
		var nd: Dictionary = nodes_map[tf_id_str]
		var n := Node3D.new()
		n.name = _safe_node_name(str(nd.get("name", "Node")))
		var fid := str(int(nd.get("fatherID", 0)))
		var is_top_level := (fid == "0" or not nodes_map.has(fid))
		var lp: Array = nd.get("localPosition", [0, 0, 0])
		var lr: Array = nd.get("localRotation", [0, 0, 0, 1])
		var ls: Array = nd.get("localScale", [1, 1, 1])
		if not is_scene and is_top_level:
			# Unity Instantiate(prefab, pos, rot) overwrites the prefab root's serialized scene pos/rot.
			# Zeroing root pos/rot fixes Boat (was +10.75,0,+52.84 & rotated 90 deg!) and 110 other prefabs!
			n.position = Vector3.ZERO
			n.quaternion = Quaternion.IDENTITY
		else:
			n.position = Vector3(lp[0], lp[1], lp[2])
			n.quaternion = Quaternion(lr[0], lr[1], lr[2], lr[3]).normalized()
		n.scale = Vector3(ls[0], ls[1], ls[2])
		n.visible = bool(nd.get("active", true))
		n.set_meta("unity_tf_id", int(nd.get("tfID", 0)))
		n.set_meta("unity_layer", int(nd.get("layer", 0)))
		n.set_meta("unity_tag", str(nd.get("tag", "Untagged")))
		_attach_components(n, nd, bool(active_in_hier.get(str(tf_id_str), true)), is_scene, pending_smrs, pending_iks)
		created[str(tf_id_str)] = n

	# Link hierarchy
	for tf_id_str in created.keys():
		var nd: Dictionary = nodes_map[tf_id_str]
		var n: Node = created[str(tf_id_str)]
		var fid := str(int(nd.get("fatherID", 0)))
		if fid != "0" and created.has(fid):
			created[fid].add_child(n)
		else:
			root.add_child(n)

	# Pass 1: Resolve Unity IK.cs FABRIK chains (bends NPC arms from T-pose to HandLeft/HandRight!)
	for ik_entry in pending_iks:
		_resolve_unity_ik(ik_entry["node"], ik_entry["fields"], created, root)

	# Pass 2: Bind every SkinnedMeshRenderer to a Skeleton3D + Skin with posed bone transforms
	for smr_entry in pending_smrs:
		_bind_skinned_mesh(smr_entry["node"], smr_entry["mi"], smr_entry["skinned"], created, root)

	_set_owner_recursive(root, root)
	return root

func _add_scene_environment(root: Node3D, data: Dictionary) -> void:
	var rs: Dictionary = data.get("renderSettings", {})
	var lm_set: Node = LightmapSetScript.new()
	lm_set.name = "LightmapSet"
	lm_set.fog_enabled = bool(rs.get("fog", true))
	lm_set.fog_mode = int(rs.get("fogMode", 3))
	var fc: Array = rs.get("fogColor", [0.545, 0.78, 1.0, 1.0])
	lm_set.fog_color = Color(fc[0], fc[1], fc[2], fc[3])
	lm_set.fog_density = float(rs.get("fogDensity", 0.01))
	lm_set.fog_start = float(rs.get("linearFogStart", 0.0))
	lm_set.fog_end = float(rs.get("linearFogEnd", 300.0))
	var ambient_mode := int(rs.get("ambientMode", 0))
	if ambient_mode == 0:
		# Unity Skybox GI produces bright sky-tinted ambient light
		lm_set.ambient_sky = Color(0.42, 0.64, 0.92, 1.0)
		lm_set.ambient_equator = Color(0.50, 0.66, 0.82, 1.0)
		lm_set.ambient_ground = Color(0.28, 0.34, 0.38, 1.0)
	else:
		var asky: Array = rs.get("ambientSkyColor", [0.212, 0.227, 0.259, 1.0])
		var aeq: Array = rs.get("ambientEquatorColor", [0.114, 0.125, 0.133, 1.0])
		var agr: Array = rs.get("ambientGroundColor", [0.047, 0.043, 0.035, 1.0])
		lm_set.ambient_sky = Color(asky[0], asky[1], asky[2], asky[3])
		lm_set.ambient_equator = Color(aeq[0], aeq[1], aeq[2], aeq[3])
		lm_set.ambient_ground = Color(agr[0], agr[1], agr[2], agr[3])
	lm_set.ambient_intensity = float(rs.get("ambientIntensity", 1.0))

	current_scene_lm_lights.clear()
	current_scene_lm_dirs.clear()
	var lms: Array = data.get("lightmaps", [])
	for lm in lms:
		var lp_rel := str(lm.get("light", ""))
		var dp_rel := str(lm.get("dir", ""))
		var lt_res: String = str(asset_by_rel.get(lp_rel, ""))
		var dt_res: String = str(asset_by_rel.get(dp_rel, ""))
		var lt: Texture2D = load(lt_res) if lt_res != "" and ResourceLoader.exists(lt_res) else null
		var dt: Texture2D = load(dt_res) if dt_res != "" and ResourceLoader.exists(dt_res) else null
		lm_set.lightmap_lights.append(lt)
		lm_set.lightmap_dirs.append(dt)
		current_scene_lm_lights.append(lt)
		current_scene_lm_dirs.append(dt)
	root.add_child(lm_set)

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sb_ref = rs.get("skyboxMaterial")
	if sb_ref is Dictionary and mat_cache.has(str(sb_ref.get("guid", ""))):
		sky.sky_material = load(mat_cache[str(sb_ref["guid"])])
	else:
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/ported/SkyboxShader.gdshader")
		sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_energy = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = false
	we.environment = env
	root.add_child(we)

func _attach_components(n: Node3D, nd: Dictionary, is_active_hier: bool = true, is_scene: bool = true, pending_smrs: Array = [], pending_iks: Array = []) -> void:
	var comps: Array = nd.get("components", [])
	var mesh_filter: Dictionary = {}
	var mesh_renderer: Dictionary = {}
	var skinned: Dictionary = {}
	var monos: Array = []
	var unity_layer: int = clampi(int(nd.get("layer", 0)), 0, 31)
	var layer_bit: int = 1 << unity_layer

	for c in comps:
		var cid := int(c.get("classID", 0))
		if cid == 33:
			mesh_filter = c
		elif cid == 23:
			mesh_renderer = c
		elif cid == 137:
			skinned = c
		elif cid == 114:
			monos.append(c)
			if str(c.get("scriptName", "")) == "IK":
				var flds: Dictionary = c.get("fields", {})
				if int(flds.get("m_Enabled", 1)) != 0:
					pending_iks.append({"node": n, "fields": flds})
		elif cid == 108:
			_add_light(n, c)
		elif cid == 20:
			_add_camera(n, c)
		elif cid == 82:
			_add_audio(n, c)
		elif cid in [65, 135, 136]:
			_add_simple_collider(n, c, layer_bit, unity_layer, is_active_hier)
		elif cid == 64:
			_add_mesh_collider(n, c, layer_bit, is_active_hier)

	if not mesh_filter.is_empty() and not mesh_renderer.is_empty():
		var mi := _make_mesh_instance(mesh_filter.get("mesh"), mesh_renderer, str(nd.get("name", "")), is_scene)
		if mi != null:
			n.add_child(mi)
	elif not skinned.is_empty():
		var mi := _make_mesh_instance(skinned.get("mesh"), skinned, str(nd.get("name", "")), is_scene)
		if mi != null:
			n.add_child(mi)
			pending_smrs.append({"node": n, "mi": mi, "skinned": skinned})

	if not monos.is_empty():
		n.set_meta("unity_components", monos)

func _get_tree_transform(n: Node3D, stop_root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != stop_root and cur is Node3D:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _set_tree_transform(n: Node3D, world_xf: Transform3D, stop_root: Node3D) -> void:
	var p := n.get_parent()
	if p != null and p != stop_root and p is Node3D:
		var p_xf := _get_tree_transform(p as Node3D, stop_root)
		n.transform = p_xf.affine_inverse() * world_xf
	else:
		n.transform = world_xf

func _quat_from_to(from_dir: Vector3, to_dir: Vector3) -> Quaternion:
	var f := from_dir.normalized()
	var t := to_dir.normalized()
	var d := f.dot(t)
	if d > 0.999999:
		return Quaternion.IDENTITY
	if d < -0.999999:
		var axis := Vector3.UP.cross(f)
		if axis.length_squared() < 1e-6:
			axis = Vector3.RIGHT.cross(f)
		return Quaternion(axis.normalized(), PI)
	return Quaternion(f, t)

func _resolve_unity_ik(end_bone: Node3D, fields: Dictionary, created: Dictionary, stop_root: Node3D) -> void:
	var target_ref = fields.get("Target")
	if not (target_ref is Dictionary):
		return
	var target_id := str(int(target_ref.get("fileID", 0)))
	if not created.has(target_id):
		return
	var target_node: Node3D = created[target_id]
	var chain_len := maxi(1, int(fields.get("_chainLength", 2)))
	var iterations := clampi(int(fields.get("_iterations", 5)), 1, 16)
	var delta_tol := maxf(0.0001, float(fields.get("_delta", 0.001)))

	# Gather bone chain [root_bone .. end_bone]
	var bones: Array[Node3D] = []
	bones.resize(chain_len + 1)
	var cur: Node = end_bone
	for i in range(chain_len, -1, -1):
		if not (cur is Node3D) or cur == stop_root:
			return
		bones[i] = cur as Node3D
		cur = cur.get_parent()

	var positions: Array[Vector3] = []
	positions.resize(chain_len + 1)
	for i in range(chain_len + 1):
		positions[i] = _get_tree_transform(bones[i], stop_root).origin

	var bone_lens: Array[float] = []
	bone_lens.resize(chain_len)
	var total_len := 0.0
	for i in range(chain_len):
		var bl := positions[i].distance_to(positions[i + 1])
		if bl < 1e-5:
			return
		bone_lens[i] = bl
		total_len += bl

	var target_xf := _get_tree_transform(target_node, stop_root)
	var off_d = fields.get("_targetOffset")
	var off_v := Vector3.ZERO
	if off_d is Dictionary:
		# Unity LHS -> Godot RHS Z-mirror
		off_v = Vector3(float(off_d.get("x", 0.0)), float(off_d.get("y", 0.0)), -float(off_d.get("z", 0.0)))
	var target_pos := target_xf.origin + target_xf.basis.orthonormalized() * off_v

	var pole_node: Node3D = null
	var pole_ref = fields.get("_pole")
	if pole_ref is Dictionary:
		var pole_id := str(int(pole_ref.get("fileID", 0)))
		if created.has(pole_id):
			pole_node = created[pole_id]

	# Solve FABRIK in scene-root space
	if positions[0].distance_to(target_pos) >= total_len:
		var dir := (target_pos - positions[0]).normalized()
		for j in range(1, chain_len + 1):
			positions[j] = positions[j - 1] + dir * bone_lens[j - 1]
	else:
		# Nudge mid-joints slightly toward pole if chain starts perfectly straight & collinear with target
		if pole_node != null and chain_len >= 2:
			var pole_pos_init := _get_tree_transform(pole_node, stop_root).origin
			for j in range(1, chain_len):
				var to_pole := (pole_pos_init - positions[j])
				if to_pole.length_squared() > 1e-6:
					positions[j] += to_pole.normalized() * 0.02
		for _it in range(iterations):
			# Backward pass
			positions[chain_len] = target_pos
			for j in range(chain_len - 1, 0, -1):
				var d := positions[j] - positions[j + 1]
				if d.length_squared() > 1e-10:
					positions[j] = positions[j + 1] + d.normalized() * bone_lens[j]
			# Forward pass
			for j in range(1, chain_len + 1):
				var d := positions[j] - positions[j - 1]
				if d.length_squared() > 1e-10:
					positions[j] = positions[j - 1] + d.normalized() * bone_lens[j - 1]
			if positions[chain_len].distance_to(target_pos) < delta_tol:
				break

	# Pole constraint (rotates elbow toward LeftPole / RightPole)
	if pole_node != null:
		var pole_pos := _get_tree_transform(pole_node, stop_root).origin
		for i in range(1, chain_len):
			var axis := positions[i + 1] - positions[i - 1]
			if axis.length_squared() > 1e-8:
				var nrm := axis.normalized()
				var rel_cur := positions[i] - positions[i - 1]
				var proj_cur := rel_cur - nrm * rel_cur.dot(nrm)
				var rel_pole := pole_pos - positions[i - 1]
				var proj_pole := rel_pole - nrm * rel_pole.dot(nrm)
				if proj_cur.length_squared() > 1e-8 and proj_pole.length_squared() > 1e-8:
					var ang := proj_cur.normalized().signed_angle_to(proj_pole.normalized(), nrm)
					positions[i] = positions[i - 1] + rel_cur.rotated(nrm, ang)

	# Apply solved bone rotations down the chain
	for i in range(chain_len):
		var wxf := _get_tree_transform(bones[i], stop_root)
		var child_wxf := _get_tree_transform(bones[i + 1], stop_root)
		var cur_dir := child_wxf.origin - wxf.origin
		var des_dir := positions[i + 1] - wxf.origin
		if cur_dir.length_squared() > 1e-10 and des_dir.length_squared() > 1e-10:
			var dq := _quat_from_to(cur_dir, des_dir)
			var new_basis := Basis(dq) * wxf.basis
			_set_tree_transform(bones[i], Transform3D(new_basis, wxf.origin), stop_root)

func _bind_skinned_mesh(n: Node3D, mi: MeshInstance3D, skinned: Dictionary, created: Dictionary, stop_root: Node3D) -> void:
	var mesh_ref = skinned.get("mesh")
	if not (mesh_ref is Dictionary):
		return
	var key := "%s_%d" % [str(mesh_ref.get("guid", "")), int(mesh_ref.get("fileID", 0))]
	var bind_poses: Array = mesh_bindposes_cache.get(key, [])
	var bones_arr: Array = skinned.get("bones", [])
	if bind_poses.is_empty() or bones_arr.is_empty():
		return

	var skel := Skeleton3D.new()
	skel.name = "Skeleton"
	n.remove_child(mi)
	n.add_child(skel)
	skel.add_child(mi)
	mi.transform = Transform3D.IDENTITY
	mi.skeleton = NodePath("..")
	mi.extra_cull_margin = 1.0

	var skin := Skin.new()
	var skel_world := _get_tree_transform(n, stop_root)
	var skel_inv := skel_world.affine_inverse()

	for bi in range(bones_arr.size()):
		var bref = bones_arr[bi]
		var btid := str(int(bref.get("fileID", 0))) if bref is Dictionary else "0"
		var b_in_skel := Transform3D.IDENTITY
		if created.has(btid):
			b_in_skel = skel_inv * _get_tree_transform(created[btid], stop_root)
		skel.add_bone("b_%d" % bi)
		skel.set_bone_rest(bi, b_in_skel)
		skel.set_bone_pose_position(bi, b_in_skel.origin)
		skel.set_bone_pose_rotation(bi, b_in_skel.basis.orthonormalized().get_rotation_quaternion())
		skel.set_bone_pose_scale(bi, b_in_skel.basis.get_scale())
		var bp: Transform3D = bind_poses[bi] if bi < bind_poses.size() else Transform3D.IDENTITY
		skin.add_bind(bi, bp)

	mi.skin = skin

func _is_hero_structure(node_name: String) -> bool:
	var ln := node_name.to_lower()
	for kw in ["island", "water", "dock", "lighthouse", "casino", "shop", "boat", "sliceofbice", "npc", "bridge", "pier", "volcano", "mountain", "lava", "grill"]:
		if kw in ln:
			return true
	return false

func _make_mesh_instance(mesh_ref: Variant, rend: Dictionary, node_name: String = "", is_scene: bool = true) -> MeshInstance3D:
	if node_name == "BoatMask":
		return null
	if not (mesh_ref is Dictionary):
		return null
	var key := "%s_%d" % [str(mesh_ref.get("guid", "")), int(mesh_ref.get("fileID", 0))]
	if not mesh_cache.has(key):
		return null
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	var full_mesh: ArrayMesh = load(mesh_cache[key])
	var is_combined := full_mesh.resource_name.begins_with("Combined Mesh")
	var sbi: Dictionary = rend.get("staticBatchInfo", {})
	var first_sm := int(sbi.get("firstSubMesh", 0))
	var sm_count := int(sbi.get("subMeshCount", 0))

	if is_combined and sm_count > 0 and first_sm < full_mesh.get_surface_count():
		# Save vertex-compacted sliced static-batched mesh as compressed binary .res
		var slice_key := "%s_%s_%d_%d" % [current_scene_name, _safe_node_name(node_name), first_sm, sm_count]
		var slice_path := "%s/meshes/sliced_%s.res" % [GAME_RIPPED, slice_key]
		var sliced := ArrayMesh.new()
		sliced.resource_name = node_name + "_batch"
		for si in range(first_sm, min(first_sm + sm_count, full_mesh.get_surface_count())):
			var comp := _compact_surface_arrays(full_mesh.surface_get_arrays(si))
			if not comp.is_empty():
				sliced.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, comp)
		if sliced.get_surface_count() > 0:
			ResourceSaver.save(sliced, slice_path, ResourceSaver.FLAG_COMPRESS)
			mi.mesh = load(slice_path)
		else:
			mi.mesh = full_mesh
		mi.top_level = true
		mi.transform = Transform3D.IDENTITY
	else:
		mi.mesh = full_mesh
		if is_combined:
			mi.top_level = true
			mi.transform = Transform3D.IDENTITY

	mi.visible = bool(rend.get("enabled", true))
	var cs := int(rend.get("castShadows", 1))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if cs == 0 else (GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if cs == 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)

	# Distance visibility culling for small/medium scene decorations (keeps hero islands/buildings/boats always visible)
	if is_scene and mi.mesh != null and not _is_hero_structure(node_name):
		var diag := mi.mesh.get_aabb().size.length()
		if diag < 3.0:
			mi.visibility_range_end = 95.0
			mi.visibility_range_end_margin = 10.0
		elif diag < 9.0:
			mi.visibility_range_end = 190.0
			mi.visibility_range_end_margin = 15.0

	var lm_idx := int(rend.get("lightmapIndex", -1))
	var st: Array = rend.get("lightmapST", [1, 1, 0, 0])
	if lm_idx < 0 and current_scene_name != "" and lm_overrides.has(current_scene_name):
		var smap: Dictionary = lm_overrides[current_scene_name]
		if smap.has(node_name):
			var ov: Dictionary = smap[node_name]
			lm_idx = int(ov.get("index", -1))
			st = ov.get("st", [1, 1, 0, 0])
	if is_combined:
		# Unity static-batched Combined Meshes already have lightmapST baked into UV2!
		st = [1.0, 1.0, 0.0, 0.0]

	var has_lm := lm_idx >= 0 and lm_idx < current_scene_lm_lights.size() and current_scene_lm_lights[lm_idx] != null
	var mats: Array = rend.get("materials", [])
	for i in range(min(mats.size(), mi.mesh.get_surface_count())):
		var mr = mats[i]
		if mr is Dictionary and mat_cache.has(str(mr.get("guid", ""))):
			var base_mat: Material = load(mat_cache[str(mr["guid"])])
			if has_lm and base_mat is ShaderMaterial:
				var lm_mat: ShaderMaterial = base_mat.duplicate()
				lm_mat.set_shader_parameter("has_lightmap", 1.0)
				lm_mat.set_shader_parameter("lightmap_st", Vector4(st[0], st[1], st[2], st[3]))
				lm_mat.set_shader_parameter("lm_light_tex", current_scene_lm_lights[lm_idx])
				lm_mat.set_shader_parameter("lm_dir_tex", current_scene_lm_dirs[lm_idx])
				mi.set_surface_override_material(i, lm_mat)
			else:
				mi.set_surface_override_material(i, base_mat)
	return mi

func _add_light(n: Node3D, c: Dictionary) -> void:
	var lm_mode := int(c.get("lightmapping", 4))
	# Skip Baked (2) lights since their contribution is already in EXR lightmaps
	if lm_mode == 2:
		return
	var lt := int(c.get("lightType", 2))
	var col_a: Array = c.get("color", [1, 1, 1, 1])
	var col := Color(col_a[0], col_a[1], col_a[2])
	var intensity := float(c.get("intensity", 1.0))
	var light: Light3D
	if lt == 1:
		light = DirectionalLight3D.new()
		light.light_energy = intensity * 0.85
		light.shadow_enabled = false # Disabled for Chromebook/WebGL2 60fps; baked lightmaps handle shadows
	elif lt == 0:
		var sl := SpotLight3D.new()
		sl.spot_range = float(c.get("range", 10.0))
		sl.spot_angle = float(c.get("spotAngle", 30.0)) * 0.5
		sl.light_energy = intensity
		light = sl
	else:
		var ol := OmniLight3D.new()
		ol.omni_range = float(c.get("range", 10.0))
		ol.light_energy = intensity
		light = ol
	light.name = "Light"
	light.light_color = col
	light.visible = bool(c.get("enabled", true))
	n.add_child(light)

func _add_camera(n: Node3D, c: Dictionary) -> void:
	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.fov = float(c.get("fov", 60.0))
	cam.near = max(0.05, float(c.get("near", 0.3)))
	cam.far = float(c.get("far", 1000.0))
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.current = false
	n.add_child(cam)

func _add_audio(n: Node3D, c: Dictionary) -> void:
	var asp := AudioStreamPlayer3D.new()
	asp.name = "Audio"
	var cres := _resolve_asset(c.get("clip"))
	if cres != "" and ResourceLoader.exists(cres):
		asp.stream = load(cres)
	asp.max_distance = float(c.get("maxDistance", 500.0))
	asp.autoplay = false
	n.add_child(asp)

func _add_simple_collider(n: Node3D, c: Dictionary, layer_bit: int, unity_layer: int = 0, is_active_hier: bool = true) -> void:
	if not bool(c.get("enabled", true)):
		return
	var cid := int(c.get("classID", 0))
	var is_trig := bool(c.get("isTrigger", false))
	var body: CollisionObject3D = Area3D.new() if is_trig else StaticBody3D.new()
	body.name = "Trigger" if is_trig else "Collider"
	var add_default_bit := (not is_trig) and not (unity_layer in [2, 14, 16])
	body.collision_layer = (layer_bit | 1) if add_default_bit else layer_bit
	body.collision_mask = (layer_bit | 1) if add_default_bit else layer_bit
	var cs := CollisionShape3D.new()
	cs.disabled = not is_active_hier
	var ctr: Array = c.get("center", [0, 0, 0])
	cs.position = Vector3(ctr[0], ctr[1], ctr[2])
	if cid == 65:
		var sh := BoxShape3D.new()
		var sz: Array = c.get("size", [1, 1, 1])
		sh.size = Vector3(abs(sz[0]), abs(sz[1]), abs(sz[2]))
		cs.shape = sh
	elif cid == 135:
		var sh := SphereShape3D.new()
		sh.radius = max(0.01, float(c.get("radius", 0.5)))
		cs.shape = sh
	elif cid == 136:
		var sh := CapsuleShape3D.new()
		sh.radius = max(0.01, float(c.get("radius", 0.5)))
		sh.height = max(sh.radius * 2.0, float(c.get("height", 2.0)))
		cs.shape = sh
	body.add_child(cs)
	n.add_child(body)

func _add_mesh_collider(n: Node3D, c: Dictionary, layer_bit: int, is_active_hier: bool = true) -> void:
	if not bool(c.get("enabled", true)):
		return
	var mesh_ref = c.get("mesh")
	if not (mesh_ref is Dictionary):
		return
	var key := "%s_%d" % [str(mesh_ref.get("guid", "")), int(mesh_ref.get("fileID", 0))]
	if not mesh_cache.has(key):
		return
	var m: ArrayMesh = load(mesh_cache[key])
	if m == null or m.get_surface_count() == 0:
		return
	var is_trig := bool(c.get("isTrigger", false))
	var is_convex := bool(c.get("convex", false))
	var kind_tag := "cvx" if (is_convex or is_trig) else "tri"
	var cache_key := "%s_%s" % [key, kind_tag]
	var col_path := "%s/colliders/%s.res" % [GAME_RIPPED, cache_key]
	var sh: Shape3D = null
	if collider_cache.has(cache_key):
		sh = load(collider_cache[cache_key])
	else:
		sh = m.create_convex_shape(true, true) if (is_convex or is_trig) else m.create_trimesh_shape()
		if sh is ConcavePolygonShape3D:
			sh.backface_collision = true
		if sh != null:
			ResourceSaver.save(sh, col_path, ResourceSaver.FLAG_COMPRESS)
			collider_cache[cache_key] = col_path
			sh = load(col_path)
	if sh == null:
		return
	var body: CollisionObject3D = Area3D.new() if is_trig else StaticBody3D.new()
	body.name = "MeshTrigger" if is_trig else "MeshCollider"
	body.collision_layer = layer_bit | 1
	body.collision_mask = layer_bit | 1
	if m.resource_name.begins_with("Combined Mesh"):
		body.top_level = true
		body.transform = Transform3D.IDENTITY
	var cs := CollisionShape3D.new()
	cs.disabled = not is_active_hier
	cs.shape = sh
	body.add_child(cs)
	n.add_child(body)

func _import_ui() -> void:
	var dir_path := RIP_JSON + "/ui/canvases"
	var idx: Dictionary = _load_json(dir_path + "/_index.json")
	var count := 0
	for cname in idx.keys():
		var cd: Dictionary = _load_json("%s/%s.json" % [dir_path, cname])
		if cd.is_empty():
			continue
		var root := Control.new()
		root.name = _safe_node_name(cname)
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		var nodes_map: Dictionary = cd.get("nodes", {})
		var created: Dictionary = {}
		for tid in nodes_map.keys():
			var nd: Dictionary = nodes_map[tid]
			var ctrl := Control.new()
			ctrl.name = _safe_node_name(str(nd.get("name", "UI")))
			ctrl.visible = bool(nd.get("active", true))
			var rect = nd.get("rect")
			if rect is Dictionary:
				var amin: Array = rect.get("anchorMin", [0.5, 0.5])
				var amax: Array = rect.get("anchorMax", [0.5, 0.5])
				# Unity anchor Y is bottom-up; Godot anchor Y is top-down
				ctrl.anchor_left = float(amin[0])
				ctrl.anchor_right = float(amax[0])
				ctrl.anchor_top = 1.0 - float(amax[1])
				ctrl.anchor_bottom = 1.0 - float(amin[1])
			ctrl.set_meta("unity_components", nd.get("components", []))
			created[str(tid)] = ctrl
		var root_id := str(int(cd.get("rootID", 0)))
		for tid in nodes_map.keys():
			var nd: Dictionary = nodes_map[tid]
			var fid := str(int(nd.get("fatherID", 0)))
			if tid == root_id or not created.has(fid):
				root.add_child(created[tid])
			else:
				created[fid].add_child(created[tid])
		_set_owner_recursive(root, root)
		var ps := PackedScene.new()
		if ps.pack(root) == OK:
			if ResourceSaver.save(ps, "%s/ui/%s.tscn" % [GAME_RIPPED, cname]) == OK:
				count += 1
		root.free()
	print("Imported UI canvases: %d" % count)

func _compact_surface_arrays(arr: Array) -> Array:
	if arr.size() < Mesh.ARRAY_MAX or arr[Mesh.ARRAY_VERTEX] == null or arr[Mesh.ARRAY_INDEX] == null:
		return []
	var old_idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if old_idx.is_empty():
		return []
	var remap: Dictionary = {}
	var used: PackedInt32Array = PackedInt32Array()
	var new_idx := PackedInt32Array()
	new_idx.resize(old_idx.size())
	for i in range(old_idx.size()):
		var ov := old_idx[i]
		var nv: int = remap.get(ov, -1)
		if nv == -1:
			nv = used.size()
			remap[ov] = nv
			used.append(ov)
		new_idx[i] = nv

	var n := used.size()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var old_v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var new_v := PackedVector3Array()
	new_v.resize(n)
	for i in range(n): new_v[i] = old_v[used[i]]
	out[Mesh.ARRAY_VERTEX] = new_v

	if arr[Mesh.ARRAY_NORMAL] != null:
		var old_n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var new_n := PackedVector3Array(); new_n.resize(n)
		for i in range(n): new_n[i] = old_n[used[i]]
		out[Mesh.ARRAY_NORMAL] = new_n
	if arr[Mesh.ARRAY_TANGENT] != null:
		var old_t: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
		var new_t := PackedFloat32Array(); new_t.resize(n * 4)
		for i in range(n):
			var u := used[i] * 4
			new_t[i * 4] = old_t[u]; new_t[i * 4 + 1] = old_t[u + 1]; new_t[i * 4 + 2] = old_t[u + 2]; new_t[i * 4 + 3] = old_t[u + 3]
		out[Mesh.ARRAY_TANGENT] = new_t
	if arr[Mesh.ARRAY_COLOR] != null:
		var old_c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var new_c := PackedColorArray(); new_c.resize(n)
		for i in range(n): new_c[i] = old_c[used[i]]
		out[Mesh.ARRAY_COLOR] = new_c
	if arr[Mesh.ARRAY_TEX_UV] != null:
		var old_u0: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var new_u0 := PackedVector2Array(); new_u0.resize(n)
		for i in range(n): new_u0[i] = old_u0[used[i]]
		out[Mesh.ARRAY_TEX_UV] = new_u0
	if arr[Mesh.ARRAY_TEX_UV2] != null:
		var old_u1: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
		var new_u1 := PackedVector2Array(); new_u1.resize(n)
		for i in range(n): new_u1[i] = old_u1[used[i]]
		out[Mesh.ARRAY_TEX_UV2] = new_u1
	if arr[Mesh.ARRAY_BONES] != null and arr[Mesh.ARRAY_WEIGHTS] != null:
		var old_b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var old_w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var new_b := PackedInt32Array(); new_b.resize(n * 4)
		var new_w := PackedFloat32Array(); new_w.resize(n * 4)
		for i in range(n):
			var u := used[i] * 4
			new_b[i * 4] = old_b[u]; new_b[i * 4 + 1] = old_b[u + 1]; new_b[i * 4 + 2] = old_b[u + 2]; new_b[i * 4 + 3] = old_b[u + 3]
			new_w[i * 4] = old_w[u]; new_w[i * 4 + 1] = old_w[u + 1]; new_w[i * 4 + 2] = old_w[u + 2]; new_w[i * 4 + 3] = old_w[u + 3]
		out[Mesh.ARRAY_BONES] = new_b
		out[Mesh.ARRAY_WEIGHTS] = new_w
	out[Mesh.ARRAY_INDEX] = new_idx
	return out

func _safe_node_name(s: String) -> String:
	var out := s.replace("/", "_").replace(":", "_").replace(".", "_").replace("@", "_").replace("\"", "_")
	return out if out != "" else "Node"

func _set_owner_recursive(node: Node, owner_node: Node) -> void:
	for ch in node.get_children():
		ch.owner = owner_node
		_set_owner_recursive(ch, owner_node)
