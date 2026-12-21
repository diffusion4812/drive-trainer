# About dialog

The embedded About window has an overview, credits, and a searchable license
browser. It uses the configured application name and optional
`application/config/version`, plus the running Godot version.

Appearance comes from the [shared project theme](../../resources/project_theme.tres),
including the card, heading, notice-text, and About-tab variations. There is no
separate dialog theme; common controls follow the same styling as the simulator.

Godot component notices are assembled from `Engine.get_copyright_info()` and
`Engine.get_license_info()`, preserving full license texts and copyright holders.
The Lua GDExtension notice is read from the addon's existing `LICENSE` file.
Both export presets explicitly include that non-resource file.

The app's own license and asset authors are not assumed. Add verified project
credits and any additional dependency notices when they become available.

Run the focused dialog tests with:

```powershell
godot --headless --path . res://tests/about_dialog_test.tscn
```
