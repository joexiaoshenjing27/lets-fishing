extends SceneTree

func _init() -> void:
	var errors: Array[String] = []
	var cfg = load("res://autoload/config.gd").new()
	if cfg.CREATURES.size() < 49:
		errors.append("Expected >= 49 creatures, got %d" % cfg.CREATURES.size())
	if cfg.ISLANDS.size() != 5:
		errors.append("Expected 5 main islands, got %d" % cfg.ISLANDS.size())
	if cfg.MINI_ISLANDS.size() != 5:
		errors.append("Expected 5 mini islands, got %d" % cfg.MINI_ISLANDS.size())
	if cfg.WEAPONS.size() != 9:
		errors.append("Expected 9 weapons, got %d" % cfg.WEAPONS.size())
	if cfg.ATTACHMENTS.size() != 6:
		errors.append("Expected 6 weapon attachments, got %d" % cfg.ATTACHMENTS.size())
	if str(cfg.NET.get("turn_endpoint", "")).find("sp-turn-relay.joexiaoshenjing.workers.dev") == -1:
		errors.append("Cloudflare TURN endpoint missing")

	# Verify all bait pools reference valid creatures
	for bid in cfg.BAITS.keys():
		for cid in cfg.BAITS[bid]["pool"]:
			if not cfg.CREATURES.has(cid):
				errors.append("Bait %s references missing creature %s" % [bid, cid])

	# Verify all required GLBs exist
	for rel in [
		"player_bean.glb", "npc_fisherman.glb", "crab_rod.glb", "fishing_rod.glb", "boat.glb",
		"creatures/fish.glb", "creatures/crab.glb", "creatures/clam.glb", "creatures/shark.glb",
		"creatures/spider_crab.glb", "creatures/giant_piranha.glb", "creatures/pufferfish.glb",
		"creatures/albatross.glb", "creatures/bowhead_whale.glb",
		"props/lighthouse.glb", "props/sell_box.glb", "props/grill_box.glb", "props/slot_machine.glb", "props/shop_stall.glb",
	]:
		if not ResourceLoader.exists("res://assets/models/%s" % rel):
			errors.append("Missing model: %s" % rel)

	if errors.is_empty():
		print("ALL HTF GODOT 4.8 TESTS PASSED (%d creatures, %d islands+%d mini, %d weapons, %d attachments)" % [
			cfg.CREATURES.size(), cfg.ISLANDS.size(), cfg.MINI_ISLANDS.size(), cfg.WEAPONS.size(), cfg.ATTACHMENTS.size()
		])
		quit(0)
	else:
		for e in errors:
			printerr("TEST FAIL: " + e)
		quit(1)
