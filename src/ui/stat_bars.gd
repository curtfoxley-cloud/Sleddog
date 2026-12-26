class_name StatBars
extends Control
## Rows of labelled bars from 0 to 100. A thin mark shows a ceiling or an average.

const ROW := 27.0

## Each row: {name, value, mark, color}. `mark` is optional.
var rows: Array[Dictionary] = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_horizontal = SIZE_EXPAND_FILL


func show_rows(value: Array[Dictionary]) -> void:
	rows = value
	custom_minimum_size.y = rows.size() * ROW
	queue_redraw()


func _draw() -> void:
	var label := minf(size.x * 0.4, 150.0)
	for i in rows.size():
		var row := rows[i]
		var y := i * ROW
		var middle := y + ROW * 0.5
		draw_string(UiKit.MEDIUM, Vector2(0, middle + 8), row["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 23, UiKit.SNOW)
		var wide := size.x - label - 40.0
		draw_rect(Rect2(label, middle - 5, wide, 10), Color(UiKit.SNOW, 0.16))
		draw_rect(Rect2(label, middle - 5, wide * clampf(row["value"] / 100.0, 0.0, 1.0), 10), row.get("color", UiKit.ICE))
		if row.has("mark"):
			var x: float = label + wide * clampf(row["mark"] / 100.0, 0.0, 1.0)
			draw_rect(Rect2(x - 1, middle - 9, 3, 18), Color(UiKit.SNOW, 0.75))
		draw_string(UiKit.BOLD, Vector2(size.x - 34, middle + 8), str(roundi(row["value"])), HORIZONTAL_ALIGNMENT_RIGHT, 34, 23, UiKit.SNOW)
