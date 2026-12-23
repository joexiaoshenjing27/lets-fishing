extends Node

var _players: Dictionary = {}
var muted: bool = false

func _ready() -> void:
	var names := ["cast", "splash", "reel", "bite", "pistol", "shotgun", "sniper", "melee", "explosion", "cash", "eat", "hit", "boss_roar"]
	for n in names:
		var path := "res://assets/sfx/%s.wav" % n
		if ResourceLoader.exists(path):
			var asp := AudioStreamPlayer.new()
			asp.stream = load(path)
			asp.volume_db = -6.0
			add_child(asp)
			_players[n] = asp

func play(sfx_name: String, pitch_var: float = 0.06) -> void:
	if muted or not _players.has(sfx_name):
		return
	var asp: AudioStreamPlayer = _players[sfx_name]
	asp.pitch_scale = randf_range(1.0 - pitch_var, 1.0 + pitch_var)
	asp.play()
