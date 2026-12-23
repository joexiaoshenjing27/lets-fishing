extends Node

signal status_changed(msg: String)
signal players_changed
signal remote_pose_received(peer_id: int, pos: Vector3, yaw: float, held_id: String, has_bait: bool, bait_pos: Vector3)
signal boat_synced(pos: Vector3, yaw: float, driver_id: int)
signal boss_broadcasted(boss_id: String, pos: Vector3)
signal pvp_damage_received(attacker_name: String, dmg: float)

var _ws: WebSocketPeer = null
var _ws_open: bool = false
var _mqtt_ready: bool = false
var _mqtt_broker_idx: int = 0
var _mqtt_ping_timer: float = 0.0
var _mqtt_connect_timer: float = 0.0
var _mqtt_reconnect_timer: float = 0.0

var _guest_offer_sdp: String = ""
var _guest_got_answer: bool = false
var _guest_offer_retry_timer: float = 0.0
var _guest_waiting_turn: bool = false
var _guest_waiting_turn_timer: float = 0.0
var _cached_turn_servers: Array = []
var _cached_turn_expires_ms: int = 0
var _fetching_turn: bool = false

var _sig_topic: String = ""
var _my_sig_id: String = ""
var _target_host_sig_id: String = "host"
var _out_cand_batches: Dictionary = {}
var _cand_flush_timer: float = 0.0
var _rtc_peer: WebRTCMultiplayerPeer = null
var _rtc_conns: Dictionary = {}
var _host_answers: Dictionary = {}
var _sig_to_godot: Dictionary = {}
var _godot_to_sig: Dictionary = {}
var _pending_candidates: Dictionary = {}
var _joining: bool = false
var _join_timer: float = 0.0

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	if OS.has_feature("web"):
		_refresh_turn_credentials()

func _refresh_turn_credentials() -> void:
	var ep := str(Config.NET.get("turn_endpoint", ""))
	if ep.is_empty() or _fetching_turn:
		return
	var now_ms := Time.get_ticks_msec()
	if not _cached_turn_servers.is_empty() and now_ms < _cached_turn_expires_ms:
		return
	_fetching_turn = true
	var req := HTTPRequest.new()
	req.timeout = 4.0
	add_child(req)
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		_fetching_turn = false
		req.queue_free()
		if code == 200 and body.size() > 0:
			var parsed = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY and parsed.has("iceServers") and typeof(parsed["iceServers"]) == TYPE_ARRAY:
				var arr: Array = parsed["iceServers"]
				if not arr.is_empty():
					_cached_turn_servers = arr.duplicate(true)
					var ttl_sec := int(parsed.get("ttl", 3600))
					_cached_turn_expires_ms = Time.get_ticks_msec() + int(ttl_sec * 750)
	)
	var err := req.request(ep, PackedStringArray(), HTTPClient.METHOD_GET)
	if err != OK:
		_fetching_turn = false
		req.queue_free()

func _get_active_ice_servers() -> Array:
	var out := Config.get_ice_servers()
	for entry in _cached_turn_servers:
		if typeof(entry) == TYPE_DICTIONARY and entry.has("urls"):
			out.append(entry.duplicate(true))
	return out

func _generate_room_code() -> String:
	var alpha: String = str(Config.NET["room_alphabet"])
	var code := ""
	for _i in range(int(Config.NET["room_code_len"])):
		code += alpha[randi() % alpha.length()]
	return code

func _random_token(n: int = 8) -> String:
	var alpha := "abcdefghijklmnopqrstuvwxyz0123456789"
	var out := ""
	for _i in range(n):
		out += alpha[randi() % alpha.length()]
	return out

func host_room() -> void:
	leave_room()
	GameState.network_role = "host"
	GameState.local_peer_id = 1
	GameState.room_code = _generate_room_code()
	GameState.players = {
		1: {"id": 1, "name": GameState.player_name, "hat": GameState.hat_color, "outfit": GameState.outfit_color}
	}
	if OS.has_feature("web"):
		_rtc_peer = WebRTCMultiplayerPeer.new()
		_rtc_peer.create_server()
		multiplayer.multiplayer_peer = _rtc_peer
		_my_sig_id = "host"
		_sig_topic = "htf/v1/room/" + GameState.room_code
		_mqtt_broker_idx = 0
		_refresh_turn_credentials()
		_connect_signaling(_sig_topic)
		status_changed.emit(I18n.t("房间 %s 创建成功（Cloudflare TURN 已就绪）" % GameState.room_code, "Room %s created (Cloudflare TURN ready)" % GameState.room_code))
	else:
		status_changed.emit(I18n.t("本地主机模式（Web 端自动启用 Cloudflare TURN 联机）", "Local host mode (WebRTCMultiplayer on Web)"))
	get_tree().change_scene_to_file("res://scenes/world.tscn")

func join_room(code: String) -> void:
	var clean := code.strip_edges().to_upper()
	if clean.is_empty():
		status_changed.emit(I18n.t("请输入 6 位房间码", "Enter a 6-character room code"))
		return
	if not OS.has_feature("web"):
		status_changed.emit(I18n.t("WebRTC 联机请在网页版中使用", "WebRTC multiplayer runs in Web build"))
		return
	leave_room()
	GameState.network_role = "guest"
	GameState.room_code = clean
	var gid := randi_range(2, 2147483000)
	GameState.local_peer_id = gid

	_rtc_peer = WebRTCMultiplayerPeer.new()
	_rtc_peer.create_client(gid)
	multiplayer.multiplayer_peer = _rtc_peer

	_my_sig_id = "g_" + _random_token(8)
	_target_host_sig_id = "host"
	_sig_topic = "htf/v1/room/" + GameState.room_code
	_mqtt_broker_idx = 0
	_refresh_turn_credentials()
	_joining = true
	_join_timer = float(Config.NET["join_timeout_sec"])
	_connect_signaling(_sig_topic)
	status_changed.emit(I18n.t("正在通过 Cloudflare TURN 连接房间 %s ..." % clean, "Connecting to room %s via Cloudflare TURN..." % clean))

func leave_room() -> void:
	_joining = false
	_out_cand_batches.clear()
	if _ws != null:
		_ws.close()
		_ws = null
	_ws_open = false
	_mqtt_ready = false
	_guest_offer_sdp = ""
	_guest_got_answer = false
	_guest_waiting_turn = false
	for pc in _rtc_conns.values():
		if pc is WebRTCPeerConnection:
			(pc as WebRTCPeerConnection).close()
	_rtc_conns.clear()
	_host_answers.clear()
	_sig_to_godot.clear()
	_godot_to_sig.clear()
	_pending_candidates.clear()
	if _rtc_peer != null:
		_rtc_peer.close()
		_rtc_peer = null
	multiplayer.multiplayer_peer = null
	GameState.network_role = "solo"
	GameState.local_peer_id = 1
	GameState.room_code = ""
	GameState.players.clear()

# ---------------- MQTT-over-WSS SIGNALING ----------------
func _connect_signaling(topic: String) -> void:
	if _ws != null:
		_ws.close()
	_ws = WebSocketPeer.new()
	_ws.supported_protocols = PackedStringArray(["mqtt"])
	var urls: Array = Config.NET.get("signal_mqtt_urls", ["wss://broker.hivemq.com:8884/mqtt"])
	_ws.connect_to_url(str(urls[_mqtt_broker_idx % urls.size()]))
	_sig_topic = topic
	_ws_open = false
	_mqtt_ready = false
	_mqtt_connect_timer = 6.0
	_mqtt_reconnect_timer = 0.0

func _mqtt_str(s: String) -> PackedByteArray:
	var b := s.to_utf8_buffer()
	var out := PackedByteArray([(b.size() >> 8) & 0xFF, b.size() & 0xFF])
	out.append_array(b)
	return out

func _mqtt_rem(n: int) -> PackedByteArray:
	var out := PackedByteArray()
	var v := n
	while true:
		var d := v % 128
		v = int(v / 128)
		if v > 0:
			d = d | 128
		out.append(d)
		if v == 0:
			break
	return out

func _mqtt_send_connect() -> void:
	var body := PackedByteArray()
	body.append_array(_mqtt_str("MQTT"))
	body.append_array(PackedByteArray([4, 2, 0, 60]))
	body.append_array(_mqtt_str("htf_" + _my_sig_id + "_" + _random_token(4)))
	var pkt := PackedByteArray([0x10])
	pkt.append_array(_mqtt_rem(body.size()))
	pkt.append_array(body)
	_ws.send(pkt, WebSocketPeer.WRITE_MODE_BINARY)

func _mqtt_send_subscribe(topic: String) -> void:
	var body := PackedByteArray([0x00, 0x01])
	body.append_array(_mqtt_str(topic))
	body.append(0)
	var pkt := PackedByteArray([0x82])
	pkt.append_array(_mqtt_rem(body.size()))
	pkt.append_array(body)
	_ws.send(pkt, WebSocketPeer.WRITE_MODE_BINARY)

func _sig_post(mtype: String, dst: String, payload: Variant) -> void:
	if _sig_topic.is_empty() or _ws == null or not _mqtt_ready or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var env := {"type": mtype, "src": _my_sig_id, "dst": dst, "payload": payload}
	var body := PackedByteArray()
	body.append_array(_mqtt_str(_sig_topic))
	body.append_array(JSON.stringify(env).to_utf8_buffer())
	var pkt := PackedByteArray([0x30])
	pkt.append_array(_mqtt_rem(body.size()))
	pkt.append_array(body)
	_ws.send(pkt, WebSocketPeer.WRITE_MODE_BINARY)

func _process(delta: float) -> void:
	if _ws != null:
		_ws.poll()
		var st := _ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			if not _ws_open:
				_ws_open = true
				_mqtt_send_connect()
			while _ws.get_available_packet_count() > 0:
				_handle_mqtt_frame(_ws.get_packet())
			if _mqtt_ready:
				_mqtt_ping_timer += delta
				if _mqtt_ping_timer >= 25.0:
					_mqtt_ping_timer = 0.0
					_ws.send(PackedByteArray([0xC0, 0x00]), WebSocketPeer.WRITE_MODE_BINARY)
		elif st == WebSocketPeer.STATE_CLOSED:
			_ws_open = false
			_mqtt_ready = false
			if GameState.network_role in ["host", "guest"] and not _sig_topic.is_empty() and _mqtt_reconnect_timer <= 0.0:
				_mqtt_broker_idx += 1
				_mqtt_reconnect_timer = 1.5
		if not _mqtt_ready and _mqtt_connect_timer > 0.0 and _mqtt_reconnect_timer <= 0.0:
			_mqtt_connect_timer -= delta
			if _mqtt_connect_timer <= 0.0:
				_mqtt_broker_idx += 1
				_connect_signaling(_sig_topic)
	if _mqtt_reconnect_timer > 0.0:
		_mqtt_reconnect_timer -= delta
		if _mqtt_reconnect_timer <= 0.0 and GameState.network_role in ["host", "guest"]:
			_connect_signaling(_sig_topic)

	if _guest_waiting_turn:
		_guest_waiting_turn_timer -= delta
		if (not _fetching_turn) or (not _cached_turn_servers.is_empty()) or _guest_waiting_turn_timer <= 0.0:
			_guest_waiting_turn = false
			if _joining and GameState.network_role == "guest" and _mqtt_ready:
				_guest_start_offer()

	if _joining and GameState.network_role == "guest" and _mqtt_ready and not _guest_got_answer and not _guest_offer_sdp.is_empty():
		_guest_offer_retry_timer -= delta
		if _guest_offer_retry_timer <= 0.0:
			_guest_offer_retry_timer = 6.0
			_sig_post("OFFER", _target_host_sig_id, {"sdp": _guest_offer_sdp, "godot_id": GameState.local_peer_id})

	if not _out_cand_batches.is_empty():
		_cand_flush_timer += delta
		if _cand_flush_timer >= 0.15:
			_cand_flush_timer = 0.0
			for dst in _out_cand_batches.keys():
				_sig_post("CANDIDATES", str(dst), _out_cand_batches[dst])
			_out_cand_batches.clear()

	for pc in _rtc_conns.values():
		if pc is WebRTCPeerConnection:
			(pc as WebRTCPeerConnection).poll()

	if _joining:
		_join_timer -= delta
		if _join_timer <= 0.0:
			_joining = false
			status_changed.emit(I18n.t("连接超时，请检查房间码是否正确", "Connection timed out. Check room code."))
			leave_room()

func _handle_mqtt_frame(pkt: PackedByteArray) -> void:
	var offset := 0
	var total := pkt.size()
	while offset < total:
		if offset + 2 > total:
			break
		var hdr := pkt[offset]
		var ptype := (hdr >> 4) & 0x0F
		var idx := offset + 1
		var mult := 1
		var rem := 0
		while idx < total:
			var b := pkt[idx]
			idx += 1
			rem += (b & 127) * mult
			if (b & 128) == 0:
				break
			mult *= 128
		var pkt_end := idx + rem
		if pkt_end > total:
			break
		if ptype == 2:
			_mqtt_send_subscribe(_sig_topic)
		elif ptype == 9:
			if not _mqtt_ready:
				_mqtt_ready = true
				if GameState.network_role == "guest" and not _rtc_conns.has(1):
					if _fetching_turn and _cached_turn_servers.is_empty():
						_guest_waiting_turn = true
						_guest_waiting_turn_timer = 2.5
					else:
						_guest_start_offer()
		elif ptype == 3 and idx + 2 <= pkt_end:
			var tlen := (pkt[idx] << 8) | pkt[idx + 1]
			var pstart := idx + 2 + tlen + (2 if ((hdr >> 1) & 0x03) > 0 else 0)
			if pstart <= pkt_end:
				_handle_sig_json(pkt.slice(pstart, pkt_end).get_string_from_utf8())
		offset = pkt_end

func _handle_sig_json(raw: String) -> void:
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var src := str(parsed.get("src", ""))
	var dst := str(parsed.get("dst", ""))
	if src == _my_sig_id or (not dst.is_empty() and dst != _my_sig_id):
		return
	match str(parsed.get("type", "")):
		"OFFER":
			if GameState.network_role == "host":
				_host_handle_offer(src, parsed.get("payload", {}))
		"ANSWER":
			if GameState.network_role == "guest":
				_guest_handle_answer(parsed.get("payload", {}))
		"CANDIDATES":
			var arr = parsed.get("payload", [])
			if typeof(arr) == TYPE_ARRAY:
				for c in arr:
					if typeof(c) == TYPE_DICTIONARY:
						_add_ice(src, c)

func _guest_start_offer() -> void:
	var pc := WebRTCPeerConnection.new()
	pc.initialize({"iceServers": _get_active_ice_servers()})
	pc.session_description_created.connect(func(sdp_type: String, sdp: String):
		pc.set_local_description(sdp_type, sdp)
		_guest_offer_sdp = sdp
		_guest_got_answer = false
		_guest_offer_retry_timer = 6.0
		_sig_post("OFFER", _target_host_sig_id, {"sdp": sdp, "godot_id": GameState.local_peer_id})
	)
	pc.ice_candidate_created.connect(func(media: String, index: int, cand_name: String):
		if not _out_cand_batches.has(_target_host_sig_id):
			_out_cand_batches[_target_host_sig_id] = []
		(_out_cand_batches[_target_host_sig_id] as Array).append({"media": media, "index": index, "name": cand_name})
	)
	_rtc_conns[1] = pc
	_sig_to_godot[_target_host_sig_id] = 1
	_godot_to_sig[1] = _target_host_sig_id
	_rtc_peer.add_peer(pc, 1)
	pc.create_offer()

func _host_handle_offer(src_id: String, payload: Dictionary) -> void:
	if GameState.players.size() >= int(Config.NET["max_players"]):
		_sig_post("ANSWER", src_id, {"reject": "full"})
		return
	var gid := int(payload.get("godot_id", 0))
	var sdp := str(payload.get("sdp", ""))
	if gid <= 1 or sdp.is_empty():
		return
	if _rtc_conns.has(gid) and _host_answers.has(gid):
		_sig_post("ANSWER", src_id, {"sdp": str(_host_answers[gid])})
		return
	var pc := WebRTCPeerConnection.new()
	pc.initialize({"iceServers": _get_active_ice_servers()})
	pc.session_description_created.connect(func(sdp_type: String, ans_sdp: String):
		pc.set_local_description(sdp_type, ans_sdp)
		_host_answers[gid] = ans_sdp
		_sig_post("ANSWER", src_id, {"sdp": ans_sdp})
	)
	pc.ice_candidate_created.connect(func(media: String, index: int, cand_name: String):
		if not _out_cand_batches.has(src_id):
			_out_cand_batches[src_id] = []
		(_out_cand_batches[src_id] as Array).append({"media": media, "index": index, "name": cand_name})
	)
	_rtc_conns[gid] = pc
	_sig_to_godot[src_id] = gid
	_godot_to_sig[gid] = src_id
	_rtc_peer.add_peer(pc, gid)
	pc.set_remote_description("offer", sdp)
	if _pending_candidates.has(src_id):
		for c in _pending_candidates[src_id]:
			pc.add_ice_candidate(str(c["media"]), int(c["index"]), str(c["name"]))
		_pending_candidates.erase(src_id)

func _guest_handle_answer(payload: Dictionary) -> void:
	if str(payload.get("reject", "")) == "full":
		_joining = false
		status_changed.emit(I18n.t("房间已满（最多 8 人）", "Room full (max 8 players)"))
		leave_room()
		return
	var sdp := str(payload.get("sdp", ""))
	if sdp.is_empty() or _guest_got_answer or not _rtc_conns.has(1):
		return
	_guest_got_answer = true
	(_rtc_conns[1] as WebRTCPeerConnection).set_remote_description("answer", sdp)

func _add_ice(src: String, c: Dictionary) -> void:
	if _sig_to_godot.has(src):
		var gid: int = int(_sig_to_godot[src])
		if _rtc_conns.has(gid):
			(_rtc_conns[gid] as WebRTCPeerConnection).add_ice_candidate(str(c["media"]), int(c["index"]), str(c["name"]))
			return
	if not _pending_candidates.has(src):
		_pending_candidates[src] = []
	(_pending_candidates[src] as Array).append(c)

# ---------------- GAMEPLAY RPCs ----------------
func _on_connected_to_server() -> void:
	_joining = false
	rpc_id(1, "req_join_info", GameState.player_name, GameState.hat_color, GameState.outfit_color)
	get_tree().change_scene_to_file("res://scenes/world.tscn")

func _on_peer_connected(_pid: int) -> void:
	pass

func _on_peer_disconnected(pid: int) -> void:
	GameState.players.erase(pid)
	players_changed.emit()

func _on_server_disconnected() -> void:
	GameState.toast_requested.emit(I18n.t("与房主断开连接", "Disconnected from host"))

@rpc("any_peer", "reliable")
func req_join_info(pname: String, hat: String, outfit: String) -> void:
	if not GameState.is_authority():
		return
	var pid := multiplayer.get_remote_sender_id()
	GameState.players[pid] = {"id": pid, "name": pname, "hat": hat, "outfit": outfit}
	rpc("cl_players_sync", GameState.players)
	rpc_id(pid, "cl_state_snapshot", GameState.export_snapshot())
	rpc("cl_chat", "SYSTEM", "%s joined the island!" % pname)
	players_changed.emit()

@rpc("authority", "call_local", "reliable")
func cl_players_sync(plist: Dictionary) -> void:
	GameState.players = plist
	players_changed.emit()

@rpc("authority", "reliable")
func cl_state_snapshot(snap: Dictionary) -> void:
	GameState.apply_snapshot(snap)

func broadcast_pose(pos: Vector3, yaw: float, held_id: String, has_bait: bool, bait_pos: Vector3) -> void:
	if GameState.network_role == "solo" or multiplayer.multiplayer_peer == null:
		return
	rpc("cl_pose", GameState.local_peer_id, pos, yaw, held_id, has_bait, bait_pos)

@rpc("any_peer", "unreliable_ordered")
func cl_pose(pid: int, pos: Vector3, yaw: float, held_id: String, has_bait: bool, bait_pos: Vector3) -> void:
	if pid == GameState.local_peer_id:
		return
	remote_pose_received.emit(pid, pos, yaw, held_id, has_bait, bait_pos)

func broadcast_boat(pos: Vector3, yaw: float, driver_id: int) -> void:
	if GameState.network_role == "solo" or multiplayer.multiplayer_peer == null:
		return
	rpc("cl_boat", pos, yaw, driver_id)

@rpc("any_peer", "unreliable_ordered")
func cl_boat(pos: Vector3, yaw: float, driver_id: int) -> void:
	boat_synced.emit(pos, yaw, driver_id)

func broadcast_money_delta(delta: int) -> void:
	if GameState.network_role == "solo" or not GameState.shared_money or multiplayer.multiplayer_peer == null:
		return
	if GameState.is_authority():
		rpc("cl_state_snapshot", GameState.export_snapshot())
	else:
		rpc_id(1, "req_money_delta", delta)

@rpc("any_peer", "reliable")
func req_money_delta(delta: int) -> void:
	if not GameState.is_authority():
		return
	GameState.add_money(delta)
	rpc("cl_state_snapshot", GameState.export_snapshot())

func broadcast_unlock(island_id: int, boat_too: bool = false) -> void:
	if GameState.network_role == "solo" or multiplayer.multiplayer_peer == null:
		return
	if GameState.is_authority():
		rpc("cl_state_snapshot", GameState.export_snapshot())
	else:
		rpc_id(1, "req_unlock", island_id, boat_too)

@rpc("any_peer", "reliable")
func req_unlock(island_id: int, boat_too: bool) -> void:
	if not GameState.is_authority():
		return
	GameState.unlock_island(island_id)
	if boat_too:
		GameState.boat_unlocked = true
	rpc("cl_state_snapshot", GameState.export_snapshot())

func send_chat(text: String) -> void:
	var clean := text.strip_edges().substr(0, 120)
	if clean.is_empty():
		return
	if GameState.network_role == "solo" or multiplayer.multiplayer_peer == null:
		GameState.chat_received.emit(GameState.player_name, clean)
		return
	rpc("cl_chat", GameState.player_name, clean)

@rpc("any_peer", "call_local", "reliable")
func cl_chat(sender: String, text: String) -> void:
	GameState.chat_received.emit(sender, text)

func send_pvp_hit(target_pid: int, dmg: float) -> void:
	if GameState.network_role == "solo" or not GameState.friendly_fire or multiplayer.multiplayer_peer == null:
		return
	rpc_id(target_pid, "cl_pvp_hit", GameState.player_name, dmg)

@rpc("any_peer", "reliable")
func cl_pvp_hit(attacker_name: String, dmg: float) -> void:
	pvp_damage_received.emit(attacker_name, dmg)

func broadcast_boss(boss_id: String, pos: Vector3) -> void:
	if GameState.network_role == "solo" or multiplayer.multiplayer_peer == null:
		return
	rpc("cl_boss_spawn", boss_id, pos)

@rpc("any_peer", "reliable")
func cl_boss_spawn(boss_id: String, pos: Vector3) -> void:
	boss_broadcasted.emit(boss_id, pos)
