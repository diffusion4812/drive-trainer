class_name PlotSignalDefinition
extends Resource

@export var signal_definition: ScenarioSignalDefinition
@export var title: String
@export var color: Color = Color.WHITE
## Signals on the same axis share a scale, so group compatible units together.
@export_range(0, 100, 1, "or_greater") var axis: int = 0
@export var enabled: bool = true
