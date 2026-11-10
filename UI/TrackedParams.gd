extends VBoxContainer

const PARAM_ROW = preload("res://ui/ParameterRow.tscn")

@export var target_node : Node

@export var tracked_params : Array[Dictionary]

var row_references = {}

func _ready():
    _build_ui()

func _build_ui():
    for child in get_children():
        child.queue_free()
    
    for item in tracked_params:
        # 1. Handle Headers
        if item.has("header"):
            var label = Label.new()
            label.text = item["header"]
            label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
            label.add_theme_font_size_override("font_size", 18) # Optional styling
            add_child(label)
            continue

        # 2. Handle Separators
        if item.has("separator"):
            add_child(HSeparator.new())
            continue
            
        # 3. Handle Rows
        var row = PARAM_ROW.instantiate()
        add_child(row)
        
        var var_name = item["name"]
        row.get_node("NameLabel").text = item["label"]
        
        row_references[var_name] = {
            "node": row.get_node("ValueLabel"),
            "unit": item.get("unit", "")
        }

func _process(_delta):
    if not target_node: return
    
    for var_name in row_references:
        if var_name in target_node:
            var value = target_node.get(var_name)
            var ref = row_references[var_name]
            
            var display_text = str(snapped(value, 0.001)) if value is float else str(value)
            
            if ref.unit != "":
                ref.node.text = display_text + " " + ref.unit
            else:
                ref.node.text = display_text
