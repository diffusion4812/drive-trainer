extends Node

@onready var plot = $LivePlotPanel

var time: float = 0.0
var motor_rpm: float = 0.0
var target_rpm: float = 1500.0

func _ready():
    # 1. Setup the signals
    plot.add_signal("Target RPM", Color.YELLOW)
    plot.add_signal("Actual RPM", Color.CYAN)
    plot.add_signal("Current (Amps)", Color.RED)
    
    # Optional: Set max data points to show (horizontal zoom)
    plot.max_points = 200

func _process(delta):
    time += delta
    
    # 2. Simulate some motor logic (Simple P-control logic for demo)
    var error = target_rpm - motor_rpm
    motor_rpm += error * delta * 4.0 # Motor lag
    
    # Add some "noise" to the current signal
    var motor_current = (error * 0.1) + randf_range(-0.2, 0.2)
    
    # 3. Push data to the plot
    plot.push_data("Target RPM", target_rpm)
    plot.push_data("Actual RPM", motor_rpm)
    plot.push_data("Current (Amps)", motor_current * 100) # Scaled for visibility

# UI Interaction example:
func _on_toggle_current_view(button_pressed: bool):
    plot.set_signal_enabled("Current (Amps)", button_pressed)
