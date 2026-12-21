# Simulation signals in Lua

Each scenario defines a shared signal catalog (`ScenarioDefinition.signals`).
Signals specify the diagnostic field name, unit, description, and whether Lua
may read them. Plot entries reference those same signal resources; title,
color, axis, and initial visibility remain plot settings. A catalog signal
does not need a plot entry. Strings can be exposed to Lua but cannot be plotted.
The plot's top-right overlay legend shows enabled signals with their current
colors. It follows visibility/color changes without intercepting plot zoom input.

SimHub publishes an initial snapshot after the scenario and its model are ready.
Each physics tick runs Lua's `step(dt)` using the previous completed snapshot,
applies command writes, advances physics, and publishes the next snapshot.
Plot capture samples that same snapshot using simulation time. Simulation pause
and single-step therefore also control automation; plot pause only stops capture.
Changing scenarios discards the snapshot and compiled Lua state.

The Automation tab includes a collapsible **Available signals** browser with
current values and units. Hover a row for its type and description; double-click
it (or select it and press Enter) to insert `sim.read("name")` at the editor caret.
The list refreshes when scenarios change and only shows automation-visible signals.

Both scenarios include starter scripts. Select **Automation**, then enable
**automation control** to run them:

- **Flywheel:** a sine-wave speed reference with actual-speed feedback that latches
  a simulated overspeed stop at 150 rpm. Recompile to clear the trip.
- **Rolling mill:** commands a 5 rpm millstand ramp and compensates the coiler
  motor reference for actual coil diameter and gear ratio, with bounded
  strip-tension feedback toward 100 N. This is a teaching example, not a tuned
  production tension controller; it sets the mill acceleration to 2 rpm/s on
  its first tick.

```lua
function step(dt)
    local tension = sim.read("strip_tension_n")    -- N, rolling mill
    local motor_rpm = sim.read("speed_act")        -- rpm
    local diameter = sim.read("coil_diameter_m")   -- m, rolling mill
    sim.write("Drive.Interface.SpdRef", 100.0)     -- rpm
end

for name, metadata in pairs(sim.signals()) do
    print(name, metadata.unit, metadata.description, metadata.type)
end
```

- `sim.read(name)` reads an automation-visible diagnostic. Unknown or restricted
  names raise a Lua error, surfaced by the automation editor.
- `sim.write(address, value)` writes an existing simulation store parameter.
  Diagnostics are read-only. Unknown tags, incompatible types, and non-finite
  numeric values raise a Lua error; numeric limits use the store's clamping.
- `sim.signals()` returns a Lua table containing the available signal metadata.
  Changing this table cannot change the catalog.

Simulation objects remain authoritative for physics state. SimHub's `diagnostics`
property and `get_diagnostic_catalog()` return copies, not writable backing data.
Legacy direct SimHub/store access still works, but bypasses the new Lua API's
validation; this API is not a Lua sandbox.

Run the focused tests with Godot 4.8 and the bundled Lua extension:

```powershell
godot --headless --path . res://tests/shared_signals_test.tscn
```
