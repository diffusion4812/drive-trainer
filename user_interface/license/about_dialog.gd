extends AcceptDialog

const LUA_LICENSE_PATH := "res://addons/lua-gdextension/LICENSE"

@onready var app_name: Label = %AppName
@onready var subtitle: Label = %Subtitle
@onready var search: LineEdit = %Search
@onready var components: ItemList = %Components
@onready var notice_title: Label = %NoticeTitle
@onready var notice_text: RichTextLabel = %NoticeText
@onready var copy_button: Button = %CopyNotice
@onready var copy_status: Label = %CopyStatus

var _notices: Dictionary[String, String] = {}
var _selected_component: String = "Godot Engine"

func _ready() -> void:
	confirmed.connect(queue_free)
	close_requested.connect(queue_free)
	search.text_changed.connect(_filter_components)
	components.item_selected.connect(_select_component)
	copy_button.pressed.connect(_copy_notice)
	app_name.text = ProjectSettings.get_setting("application/config/name")
	var engine_version: String = Engine.get_version_info()["string"]
	var app_version: String = ProjectSettings.get_setting("application/config/version", "")
	subtitle.text = "Powered by Godot %s" % engine_version
	if not app_version.strip_edges().is_empty():
		subtitle.text = "Version %s  |  %s" % [app_version, subtitle.text]
	_load_notices()
	_filter_components("")

func _load_notices() -> void:
	var license_texts: Dictionary = Engine.get_license_info()
	for component: Dictionary in Engine.get_copyright_info():
		_notices[component["name"]] = _component_notice(component, license_texts)
	_notices["Godot Engine"] = Engine.get_license_text()
	var file := FileAccess.open(LUA_LICENSE_PATH, FileAccess.READ)
	if file == null:
		var message := "Unable to load the Lua GDExtension license: %s" % error_string(FileAccess.get_open_error())
		push_error(message)
		_notices["Lua GDExtension"] = message
	else:
		_notices["Lua GDExtension"] = file.get_as_text()

func _component_notice(component: Dictionary, license_texts: Dictionary) -> String:
	var sections := PackedStringArray([String(component["name"])])
	var used_licenses: Dictionary[String, bool] = {}
	for part: Dictionary in component["parts"]:
		sections.append("")
		for holder: String in part["copyright"]:
			sections.append("Copyright " + holder)
		var expression: String = part["license"]
		sections.append("License: " + expression)
		for identifier: String in expression.replace("(", " ").replace(")", " ").split(" ", false):
			if identifier in ["and", "or"]:
				continue
			if not license_texts.has(identifier):
				var message := "License text unavailable for '%s' in '%s'." % [identifier, component["name"]]
				push_error(message)
				sections.append(message)
			else:
				used_licenses[identifier] = true
	for identifier: String in used_licenses:
		sections.append("\n%s\n\n%s" % [identifier, license_texts[identifier]])
	return "\n".join(sections)

func _filter_components(query: String) -> void:
	components.clear()
	copy_status.text = ""
	var names: Array[String] = _notices.keys()
	names.sort()
	var selected_index := -1
	var filter := query.strip_edges().to_lower()
	for name: String in names:
		if not filter.is_empty() and not name.to_lower().contains(filter):
			continue
		var index := components.add_item(name)
		if name == _selected_component:
			selected_index = index
	if components.item_count == 0:
		notice_title.text = "No matching components"
		notice_text.text = "No components match your search."
		copy_button.disabled = true
		return
	if selected_index < 0:
		selected_index = 0
	components.select(selected_index)
	_select_component(selected_index)

func _select_component(index: int) -> void:
	_selected_component = components.get_item_text(index)
	notice_title.text = _selected_component
	notice_text.text = _notices[_selected_component]
	notice_text.scroll_to_line(0)
	copy_button.disabled = false
	copy_status.text = ""

func _copy_notice() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		copy_status.text = "Clipboard unavailable on this platform."
		push_warning(copy_status.text)
		return
	DisplayServer.clipboard_set(notice_text.get_parsed_text())
	copy_status.text = "Notice copied."
