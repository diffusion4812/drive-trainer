class_name LivePlotSignalList extends ScrollContainer

@export var plot_node_path : NodePath
@onready var container : VBoxContainer = VBoxContainer.new()

var _plot : LivePlot
var _known_signals : Array = []

func _ready():
    # UI Setup
    if get_child_count() == 0:
        add_child(container)
    else:
        container = get_child(0)
        
    _plot = get_node(plot_node_path)
    
    # Periodically check for new signals added via code
    var t = Timer.new()
    add_child(t)
    t.timeout.connect(refresh)
    t.start(1.0)

func refresh():
    if not _plot: return
    var current = _plot.signals.keys()
    current.sort()
    # Only rebuild if the list of signals has actually changed
    if current != _known_signals:
        _rebuild(current)
        _known_signals = current

func _rebuild(names: Array):
    for c in container.get_children(): c.queue_free()
    
    for n in names:
        var sig = _plot.signals[n]
        var hbox = HBoxContainer.new()
        hbox.custom_minimum_size.y = 30
        
        # 1. Visibility Toggle
        var cb = CheckBox.new()
        cb.button_pressed = sig.enabled
        cb.toggled.connect(func(v): sig.enabled = v; _plot.queue_redraw())
        hbox.add_child(cb)
        
        # 2. Color Picker Button
        var cp = ColorPickerButton.new()
        cp.custom_minimum_size.x = 40
        cp.color = sig.color
        # Create a reference to the label so we can update its color too
        var label_ref = Label.new() 
        cp.color_changed.connect(func(new_color): 
            _plot.set_signal_color(n, new_color)
            label_ref.add_theme_color_override("font_color", new_color)
        )
        hbox.add_child(cp)
        
        # 3. Name Label
        label_ref.text = n
        label_ref.add_theme_color_override("font_color", sig.color)
        label_ref.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        hbox.add_child(label_ref)
        
        # 4. Axis Selector
        var spin = SpinBox.new()
        spin.prefix = "Axis "
        spin.value = sig.axis_id
        spin.allow_greater = true
        spin.custom_minimum_size.x = 80
        spin.value_changed.connect(func(v): _plot.set_signal_axis(n, int(v)))
        hbox.add_child(spin)
        
        container.add_child(hbox)
