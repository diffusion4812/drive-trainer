@tool
class_name FlowBlock
extends Panel

@export var title := "":
	set(v):
		title = v
		_refresh()
@export var line1 := "":
	set(v):
		line1 = v
		_refresh()
@export var line2 := "":
	set(v):
		line2 = v
		_refresh()
@export var line3 := "":
	set(v):
		line3 = v
		_refresh()
@export var line4 := "":
	set(v):
		line4 = v
		_refresh()
@export var line5 := "":
	set(v):
		line5 = v
		_refresh()

func _ready() -> void:
	_refresh()

func _refresh() -> void:
	if not is_node_ready():
		return
	_apply(%TitleLabel, title)
	_apply(%Line1Label, line1)
	_apply(%Line2Label, line2)
	_apply(%Line3Label, line3)
	_apply(%Line4Label, line4)
	_apply(%Line5Label, line5)

func _apply(label: Label, text: String) -> void:
	label.text = text
	label.visible = text != ""   # empty lines are hidden automatically
	
func set_line(index: int, text: String) -> void:
	if get("line%d" % index) == text:
		return
	set("line%d" % index, text)   # goes through any existing setters/redraw
