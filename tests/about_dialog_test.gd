extends Node

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _select_component(list: ItemList, name: String) -> void:
	for index in range(list.item_count):
		if list.get_item_text(index) == name:
			list.select(index)
			list.item_selected.emit(index)
			return
	_check(false, "Missing license component: %s" % name)

func _run() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var main: Control = scene.instantiate()
	get_tree().root.add_child(main)
	main.call("_show_license")
	var dialog: AcceptDialog = main.get("_about_dialog")
	main.call("_show_license")
	_check(main.get("_about_dialog") == dialog, "Repeated About clicks reuse one dialog")
	_check(dialog.is_embedded(), "About dialog uses the app's embedded window styling")
	var tabs: TabContainer = dialog.get_node("%Tabs")
	var search: LineEdit = dialog.get_node("%Search")
	var list: ItemList = dialog.get_node("%Components")
	var title: Label = dialog.get_node("%NoticeTitle")
	var text: RichTextLabel = dialog.get_node("%NoticeText")
	var copy_button: Button = dialog.get_node("%CopyNotice")
	var subtitle: Label = dialog.get_node("%Subtitle")
	var ui_theme: Theme = load("res://resources/project_theme.tres")
	var panel: PanelContainer = main.get_node("MarginContainer/HSplitContainer/VSplitContainer/PanelContainer")
	var card: PanelContainer = dialog.get_node("Content/Tabs/About/Scenarios")
	_check(panel.get_theme_stylebox("panel") == ui_theme.get_stylebox("panel", "PanelContainer")
		and dialog.get_theme_stylebox("panel") == ui_theme.get_stylebox("panel", "AcceptDialog")
		and copy_button.get_theme_stylebox("normal") == ui_theme.get_stylebox("normal", "Button"),
		"Main panels and embedded dialog controls resolve the shared project theme")
	_check(card.get_theme_stylebox("panel") == ui_theme.get_stylebox("panel", "InfoCard")
		and tabs.get_theme_stylebox("panel") == ui_theme.get_stylebox("panel", "AboutTabs"),
		"About uses shared card and tab variations instead of local overrides")
	_check(text.get_theme_font_size("normal_font_size") == 12
		and subtitle.get_theme_color("font_color") == ui_theme.get_color("font_color", "MutedLabel"),
		"About variations preserve readable notice typography and secondary text styling")
	_check(tabs.get_tab_count() == 3 and tabs.current_tab == 0, "About opens on its overview")
	_check(subtitle.text.contains(Engine.get_version_info()["string"]), "About displays the real engine version")
	_check(title.text == "Godot Engine" and text.text == Engine.get_license_text(),
		"Godot's complete license is available by default")
	_check(text.selection_enabled and not text.bbcode_enabled, "Legal text is selectable and not interpreted as markup")
	search.text = "  LUA GDEXTENSION  "
	search.text_changed.emit(search.text)
	_check(list.item_count == 1 and title.text == "Lua GDExtension",
		"Component search ignores case and surrounding whitespace")
	_check(text.text == FileAccess.get_file_as_string("res://addons/lua-gdextension/LICENSE"),
		"Lua GDExtension's entire bundled notice is displayed")
	search.text = "no-such-component"
	search.text_changed.emit(search.text)
	_check(list.item_count == 0 and copy_button.disabled
		and title.text == "No matching components", "Empty searches have an explicit empty state")
	search.text = ""
	search.text_changed.emit(search.text)
	var license_texts: Dictionary = Engine.get_license_info()
	var checked_multi_license := false
	for component: Dictionary in Engine.get_copyright_info():
		var has_multiple := false
		for part: Dictionary in component["parts"]:
			if String(part["license"]).contains(" and "):
				has_multiple = true
		if not has_multiple:
			continue
		_select_component(list, component["name"])
		for part: Dictionary in component["parts"]:
			for holder: String in part["copyright"]:
				_check(text.text.contains(holder), "Engine component copyright is preserved")
			for identifier: String in String(part["license"]).split(" ", false):
				if identifier in ["and", "or"]:
					continue
				_check(text.text.contains(license_texts[identifier]),
					"Each license in a combined expression is included in full")
		checked_multi_license = true
		break
	_check(checked_multi_license, "Tested an engine component with multiple licenses")
	tabs.current_tab = 2
	dialog.size = Vector2i(660, 500)
	await get_tree().process_frame
	await get_tree().process_frame
	var window_rect := Rect2(Vector2.ZERO, Vector2(dialog.size))
	_check(window_rect.encloses(list.get_global_rect()) and window_rect.encloses(text.get_global_rect()),
		"Resized license browser stays within the dialog")
	_check(text.size.x >= 250.0 and text.size.y >= 180.0,
		"License text remains readable after resizing (size=%s)" % text.size)
	await _capture_previews(dialog)
	dialog.confirmed.emit()
	await get_tree().process_frame
	_check(not is_instance_valid(dialog), "Close confirmation frees the dialog")
	main.call("_show_license")
	dialog = main.get("_about_dialog")
	_check(is_instance_valid(dialog), "About can reopen after confirmation")
	dialog.close_requested.emit()
	await get_tree().process_frame
	_check(not is_instance_valid(dialog), "Window close frees the dialog")
	main.call("_show_license")
	dialog = main.get("_about_dialog")
	main.free()
	_check(not is_instance_valid(dialog), "Freeing the main scene also frees its About dialog")
	if _failures == 0:
		print("About dialog tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _capture_previews(dialog: AcceptDialog) -> void:
	for argument: String in OS.get_cmdline_user_args():
		if not argument.begins_with("--preview-dir="):
			continue
		var directory := argument.trim_prefix("--preview-dir=")
		var tabs: TabContainer = dialog.get_node("%Tabs")
		var search: LineEdit = dialog.get_node("%Search")
		dialog.popup_centered_clamped(Vector2i(760, 560), 0.9)
		for index in [0, 2]:
			tabs.current_tab = index
			if index == 2:
				search.text = "Lua GDExtension"
				search.text_changed.emit(search.text)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := get_tree().root.get_texture().get_image()
			var error := image.save_png(directory.path_join("about-%d.png" % index))
			_check(error == OK, "Save About dialog visual preview")
