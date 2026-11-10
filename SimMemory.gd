class_name SimMemory extends Node

# This dictionary holds the "Live" values
var values = {}

## Helper to get a value using a TIA-style path (e.g. "Cmd.Inv.SwOn")
func get_value(path: String, default = null):
	return values.get(path, default)

## Helper to set a value
func set_value(path: String, value):
	values[path] = value
