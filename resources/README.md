# Project theme

[project_theme.tres](project_theme.tres) is the global GUI theme, configured through
`gui/theme/custom` in [project.godot](../project.godot). Existing scenes and
dynamically created controls inherit it without assigning a theme individually.

The theme uses dark surfaces, rounded controls, neutral text, and orange
selection/focus accents. The default text size is 14; heading and license-notice
variations provide their own sizes. Native Godot icons remain available through
the built-in theme fallback.

Edit this resource in Godot's Theme editor to change shared styling. Reuse its
StyleBoxes for related states and set a control's **Theme Type Variation** for
special-purpose styling:

- `InfoCard` and `InsetPanel`: raised cards and recessed display panels.
- `AboutTabs`: overview tabs with extra space above their content.
- `PlotLegend`: translucent overlay; plot sizing reads its content margins.
- `AppTitleLabel`, `SectionHeadingLabel`, `NoticeTitleLabel`, and `NoticeText`:
  heading and legal-notice typography.
- `AccentLabel`, `SecondaryLabel`, and `MutedLabel`: text emphasis.
- `InfoIconLabel` and `InfoLabel`: information icons and hover panels.

Plot trace colors, simulation state colors, diagrams, 3D materials, and custom
plot backgrounds remain scenario/component properties. Layout-specific spacing
and intentionally transparent overlays also stay local.

Theme inheritance, automation layout, legend behavior, and the About window are
covered by the existing test scenes:

```powershell
godot --headless --path . res://tests/shared_signals_test.tscn
godot --headless --path . res://tests/about_dialog_test.tscn
```
