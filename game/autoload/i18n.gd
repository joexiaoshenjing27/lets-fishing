extends Node

signal lang_changed(new_lang: String)

var lang: String = "zh"
var ui_font: Font = null

func _ready() -> void:
	_setup_fonts()

func _setup_fonts() -> void:
	var en_path := "res://assets/fonts/LilitaOne-Regular.ttf"
	var zh_path := "res://assets/fonts/NotoSansSC-Black-Subset.ttf"
	var base_font: FontFile = load(en_path) if ResourceLoader.exists(en_path) else null
	var zh_font: FontFile = load(zh_path) if ResourceLoader.exists(zh_path) else null
	if base_font != null and zh_font != null:
		base_font.fallbacks = [zh_font]
		ui_font = base_font
	elif zh_font != null:
		ui_font = zh_font
	elif base_font != null:
		ui_font = base_font
	if ui_font != null:
		var theme := ThemeDB.get_project_theme()
		if theme == null:
			theme = Theme.new()
		theme.default_font = ui_font
		theme.default_font_size = 18

func toggle_lang() -> void:
	lang = "en" if lang == "zh" else "zh"
	lang_changed.emit(lang)

func t(zh: String, en: String) -> String:
	return zh if lang == "zh" else en
