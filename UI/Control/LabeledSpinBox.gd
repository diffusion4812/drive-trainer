@tool
class_name LabeledSpinBox
extends HBoxContainer

signal value_changed(new_value: float)

@export var label_text: String = "Label":
	set(v):
		label_text = v
		if is_node_ready():
			$Label.text = v

@export var editable: bool = true:
	set(v):
		editable = v
		if is_node_ready():
			$SpinBox.editable = v

@export var suffix: String = "":
	set(v):
		suffix = v
		if is_node_ready():
			$SpinBox.suffix = v

@export var min_value: float = 0.0:
	set(v):
		min_value = v
		if is_node_ready():
			$SpinBox.min_value = v

@export var max_value: float = 100.0:
	set(v):
		max_value = v
		if is_node_ready():
			$SpinBox.max_value = v

@export var step: float = 1.0:
	set(v):
		step = v
		if is_node_ready():
			$SpinBox.step = v

@export var value: float = 0.0:
	set(v):
		value = v
		if is_node_ready():
			$SpinBox.value = v

func _ready() -> void:
	$Label.text = label_text
	$SpinBox.editable = editable
	$SpinBox.suffix = suffix
	$SpinBox.min_value = min_value
	$SpinBox.max_value = max_value
	$SpinBox.step = step
	$SpinBox.value = value
	$SpinBox.value_changed.connect(_on_spin_changed)

func _on_spin_changed(v: float) -> void:
	value = v
	value_changed.emit(v)
