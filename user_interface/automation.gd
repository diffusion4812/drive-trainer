class_name AutomationEditor
extends Control

@onready var lua_editor: LuaCodeEdit = $VBoxContainer/LuaCodeEdit
@onready var compile_button: Button = $VBoxContainer/HBoxContainer/Button
@onready var status_label: Label = $VBoxContainer/HBoxContainer/Label

var lua: LuaState
var step_fn: LuaFunction = null
var is_compiled := false
var _error_line: int = -1

var is_running := false:
	set(v):
		if v and not is_compiled:
			if not compile(lua_editor.text):
				is_running = false
				return
		is_running = v
		if _error_line == -1 and is_node_ready():
			if is_running and step_fn != null:
				_set_status("Running", Color.LIGHT_GREEN)
			elif is_compiled:
				_set_status("Compiled (paused)", Color.KHAKI)
			else:
				_set_status("Stopped", Color.WHITE)

func _ready() -> void:
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	compile_button.pressed.connect(_on_compile_pressed)

func _process(delta: float) -> void:
	if not is_running or step_fn == null:
		return

	var result = step_fn.invoke(delta)
	if result is LuaError:
		_set_status("Runtime Error: " + result.message, Color.INDIAN_RED)
		_highlight_error_from_message(result.message)
		is_running = false # _error_line is now >= 0, so the setter won't overwrite the error


func _on_compile_pressed() -> void:
	var was_running := is_running
	if compile(lua_editor.text):
		# Resume automatically if the simulation was already running when recompiled
		is_running = was_running

func _set_status(msg: String, color: Color) -> void:
	status_label.text = msg
	status_label.tooltip_text = msg # Hovering reveals the full, untruncated error
	status_label.modulate = color

func _clear_error_highlight() -> void:
	if _error_line >= 0 and _error_line < lua_editor.get_line_count():
		lua_editor.set_line_background_color(_error_line, Color.TRANSPARENT)
	_error_line = -1

func _highlight_error_from_message(error_msg: String) -> void:
	_clear_error_highlight()
	
	var regex := RegEx.new()
	regex.compile(":(\\d+):")
	var result := regex.search(error_msg)
	if result:
		var line_idx := int(result.get_string(1)) - 1 # CodeEdit lines are 0-indexed
		if line_idx >= 0 and line_idx < lua_editor.get_line_count():
			_error_line = line_idx
			lua_editor.set_line_background_color(line_idx, Color(0.7, 0.15, 0.15, 0.35))
			lua_editor.set_caret_line(line_idx)

func compile(code: String) -> bool:
	_clear_error_highlight()
	step_fn = null
	is_compiled = false
	
	lua = LuaState.new()
	lua.open_libraries()

	if code.strip_edges().is_empty():
		_set_status("Ready (empty script)", Color.WHITE)
		return true

	var compiled = lua.load_string(code)
	if compiled is LuaError:
		_set_status("Syntax Error: " + compiled.message, Color.INDIAN_RED)
		_highlight_error_from_message(compiled.message)
		return false

	var exec_result = compiled.invoke()
	if exec_result is LuaError:
		_set_status("Init Error: " + exec_result.message, Color.INDIAN_RED)
		_highlight_error_from_message(exec_result.message)
		return false

	is_compiled = true
	var fn = lua.globals["step"]
	if fn is LuaFunction:
		step_fn = fn
		_set_status("Running" if is_running else "Compiled", Color.LIGHT_GREEN)
	else:
		_set_status("Compiled (no step(dt) function found)", Color.KHAKI)

	return true
