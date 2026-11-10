extends VBoxContainer

# Preload the row component
const PARAM_ROW = preload("res://ui/ParameterRow.tscn")

@export var drive_node : Drive

# We define a map: "Variable Name in Motor Script" -> "User Friendly Label"
var tracked_params = {
    speed_ref_rpm    : float = 0.0
    torque_ref_nm    : float = 0.0     # Additive torque feedforward

    state            : State = State.IDLE
    iq_output        : float = 0.0     # Torque current commanded to motor (A)
    stator_omega     : float = 0.0     # ω_s passed to motor (rad/s)
    ramped_ref_rpm   : float = 0.0     # Internal ramped reference (exposed for display)
}

# Dictionary to hold references to the created labels for fast updates
var row_references = {}

func _ready():
    # 1. Clear any placeholder editor nodes
    for child in get_children():
        child.queue_free()
    
    # 2. Build the UI based on the dictionary
    for var_name in tracked_params:
        var row = PARAM_ROW.instantiate()
        add_child(row)
        
        # Set the left-side name
        row.get_node("NameLabel").text = tracked_params[var_name]
        
        # Store the ValueLabel reference so we can update it in _process
        row_references[var_name] = row.get_node("ValueLabel")

func _process(_delta):
    # 3. Update all values every frame
    for var_name in tracked_params:
        if var_name in drive_node:
            var value = drive_node.get(var_name)
            
            # Formatting logic based on the value type
            if value is float:
                row_references[var_name].text = str(snapped(value, 0.001))
            else:
                row_references[var_name].text = str(value)
