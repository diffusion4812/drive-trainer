extends Tree

@export var memory: SimMemory

func _ready():
	# Configure Columns
	columns = 3
	set_column_title(0, "Name")
	set_column_title(1, "Type")
	set_column_title(2, "Value")
	column_titles_visible = true
	
	# Visual Settings
	hide_root = true
	
	# Signals
	connect("item_edited", _on_item_edited)
	
	# Load Data
	var root = create_item()
	var full_schema = CommissioningUDT.get_full_schema()
	_generate_tree(full_schema, root)

func _get_default_for_type(type: String) -> Variant:
	match type:
		"Bool":
			return false
		
		"Real":
			return 0.0
		
		"Int", "UDInt", "DInt", "UInt":
			return 0
		
		"Byte":
			# In TIA, Byte is usually represented in Hex, 
			# but for simulation logic, an integer is easier.
			return 0 
			
		"DWord", "Word":
			return 0
		
		"Time":
			return 0.0 # Represented as seconds in Godot
			
		_:
			# Default fallback for unknown types or Structs
			return 0

func _generate_tree(data: Dictionary, parent_item: TreeItem, current_path: String = ""):
	for key in data:
		var prop = data[key]
		var item = create_item(parent_item)
		var full_path = key if current_path == "" else current_path + "." + key
		
		item.set_text(0, key)
		item.set_text(1, prop.type)
		
		# STORE METADATA: 
		# Column 0: Full Path (String)
		# Column 1: Data Type (String)
		item.set_metadata(0, full_path)
		item.set_metadata(1, prop.type) 
		
		if prop.has("fields"):
			item.set_collapsed(true)
			_generate_tree(prop.fields, item, full_path)
		else:
			_configure_value_cell(item, prop.type)

func _on_item_edited():
	var item = get_edited()
	var column = get_edited_column()
	if column != 2: return # Only care about the Value column

	var path = item.get_metadata(0)
	var type = item.get_metadata(1)
	var raw_text = item.get_text(2)
	var final_value: Variant

	match type:
		"Bool":
			final_value = item.is_checked(2)
		
		"Real":
			# Converts "1.5" string to float 1.5
			final_value = float(raw_text)
			# Clean up visual: format it back to 1.500
			item.set_text(2, "%.3f" % final_value)
		
		"Int", "UDInt", "DInt":
			final_value = int(raw_text)
		
		"Byte", "Word", "DWord":
			# Handle TIA Hex format (16#FF -> 255)
			final_value = _parse_tia_hex(raw_text)
			# Clean up visual: format back to 16#FF
			item.set_text(2, _format_to_tia_hex(final_value, type))
			
		_:
			final_value = raw_text

	# Store the ACTUAL typed value (float/int/bool) in memory
	memory.set_value(path, final_value)

# Helper to turn "16#0A" into integer 10
func _parse_tia_hex(text: String) -> int:
	if "16#" in text:
		return ("0x" + text.split("#")[1]).hex_to_int()
	return int(text)

# Helper to turn integer 10 back into "16#0A"
func _format_to_tia_hex(val: int, type: String) -> String:
	var pad = 2 if type == "Byte" else 4 if type == "Word" else 8
	return "16#%0*X" % [pad, val]

func _configure_value_cell(item: TreeItem, type: String):
	item.set_editable(2, true)
	match type:
		"Bool":
			item.set_cell_mode(2, TreeItem.CELL_MODE_CHECK)
			item.set_text(2, "") # Text isn't needed for checkbox
		"Real", "UDInt", "DWord":
			item.set_cell_mode(2, TreeItem.CELL_MODE_STRING)
			item.set_text(2, "0.0")
			item.set_text_alignment(2, HORIZONTAL_ALIGNMENT_RIGHT)
		"Byte":
			item.set_cell_mode(2, TreeItem.CELL_MODE_STRING)
			item.set_text(2, "16#00")
