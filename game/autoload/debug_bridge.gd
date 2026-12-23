extends Node

var _js_cb = null

func _ready() -> void:
	if OS.has_feature("web"):
		_js_cb = JavaScriptBridge.create_callback(_on_js_cmd)
		var win = JavaScriptBridge.get_interface("window")
		if win != null:
			win.htfDebug = _js_cb

func _on_js_cmd(args: Array) -> String:
	var cmd: String = str(args[0]) if args.size() > 0 else "status"
	match cmd:
		"status":
			return JSON.stringify({
				"scene": get_tree().current_scene.name if get_tree().current_scene else "",
				"money": GameState.money,
				"islands": GameState.unlocked_islands,
				"boat_unlocked": GameState.boat_unlocked,
				"slots": GameState.inventory.size(),
				"lang": I18n.lang,
			})
		"start_solo":
			GameState.network_role = "solo"
			get_tree().change_scene_to_file("res://scenes/world.tscn")
			return "ok"
	return "unknown"
