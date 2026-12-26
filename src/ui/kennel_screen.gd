class_name KennelScreen
extends Control
## The kennel menus: every dog's profile, and the team in harness. The yard behind
## it draws the dogs. All changes go through Kennel and are saved at once.

signal closed
signal dog_picked(index: int)
signal cared(kind: StringName)

const CARE_NAMES := {&"pet": "Pet", &"feed": "Feed", &"play": "Play"}

var _on_team := false
var _dog := 0
var _slot := 0

var _dogs_tab: Button
var _team_tab: Button
var _day: Label
var _list: VBoxContainer
var _rows: Array[Dictionary] = []
var _profile: Control
var _name: Label
var _kind: Label
var _past: Label
var _traits: VBoxContainer
var _stats: StatBars
var _path: Button
var _career: Label
var _care: Control
var _care_buttons := {}
var _line: Label
var _line_box: Control
var _team: Control
var _harness: HarnessView
var _sizes: HBoxContainer
var _ratings: StatBars
var _slot_note: Label
var _start_over: Button
var _sure := false


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _ready() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	page.mouse_filter = MOUSE_FILTER_IGNORE
	margin.add_child(page)
	page.add_child(_build_header())
	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	body.mouse_filter = MOUSE_FILTER_IGNORE
	page.add_child(body)
	body.add_child(_build_list())
	body.add_child(_build_middle())
	_profile = _build_profile()
	body.add_child(_profile)
	_team = _build_team()
	body.add_child(_team)
	hide()


func open() -> void:
	show()
	_sure = false
	_fill_list()
	_show_tab(false)
	_rows[_dog]["button"].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		get_viewport().set_input_as_handled()
		_show_tab(event.button_index == JOY_BUTTON_RIGHT_SHOULDER)


func _kennel() -> Kennel:
	return KennelStore.kennel


# --- Building ---------------------------------------------------------------

func _build_header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	_dogs_tab = _press(UiKit.small_button("Dogs", false, 110), _show_tab.bind(false))
	row.add_child(_dogs_tab)
	_team_tab = _press(UiKit.small_button("Team", false, 110), _show_tab.bind(true))
	row.add_child(_team_tab)
	var plate := UiKit.panel(Color(UiKit.INK, 0.6), 0)
	plate.mouse_filter = MOUSE_FILTER_IGNORE
	_day = UiKit.label("", 28, UiKit.SNOW, UiKit.BOLD)
	_day.custom_minimum_size = Vector2(110, 0)
	_day.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_day.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plate.add_child(_day)
	row.add_child(plate)
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(gap)
	row.add_child(_press(UiKit.small_button("Rest a day"), _rest))
	row.add_child(_press(UiKit.small_button("Train a day"), _train))
	row.add_child(_press(UiKit.small_button("To the trail", true, 170), closed.emit))
	return row


func _build_list() -> Control:
	var panel := UiKit.panel(Color(UiKit.INK, 0.8), 10)
	panel.custom_minimum_size = Vector2(318, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var scroll := _scroll()
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	_start_over = _press(UiKit.small_button("New kennel"), _ask_start_over)
	column.add_child(_start_over)
	return panel


func _build_middle() -> Control:
	var holder := Control.new()
	holder.size_flags_horizontal = SIZE_EXPAND_FILL
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_END
	column.set_anchors_preset(PRESET_FULL_RECT)
	holder.add_child(column)
	_line_box = UiKit.panel(Color(UiKit.INK, 0.72), 12)
	_line_box.mouse_filter = MOUSE_FILTER_IGNORE
	_line = UiKit.label("", 25)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line_box.add_child(_line)
	column.add_child(_line_box)
	_care = VBoxContainer.new()
	_care.add_theme_constant_override("separation", 10)
	_care.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(_care)
	_path = _press(UiKit.small_button(""), _next_path)
	_care.add_child(_path)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_care.add_child(row)
	for kind: StringName in CARE_NAMES:
		var button := _press(UiKit.small_button(CARE_NAMES[kind]), _give.bind(kind))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(button)
		_care_buttons[kind] = button
	_harness = HarnessView.new()
	_harness.set_anchors_preset(PRESET_FULL_RECT)
	_harness.picked.connect(_pick_slot)
	holder.add_child(_harness)
	return holder


func _build_profile() -> Control:
	var panel := UiKit.panel(Color(UiKit.INK, 0.86), 20)
	panel.custom_minimum_size = Vector2(410, 0)
	var scroll := _scroll()
	panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 7)
	scroll.add_child(_clear_of_bar(column))
	_name = UiKit.label("", 46, UiKit.SNOW, UiKit.BOLD)
	column.add_child(_name)
	_kind = _wrapped(24)
	column.add_child(_kind)
	_past = _wrapped(23)
	column.add_child(_past)
	_traits = VBoxContainer.new()
	_traits.add_theme_constant_override("separation", 0)
	column.add_child(_traits)
	_stats = StatBars.new()
	column.add_child(_stats)
	_career = _wrapped(23)
	column.add_child(_career)
	return panel


func _build_team() -> Control:
	var panel := UiKit.panel(Color(UiKit.INK, 0.86), 20)
	panel.custom_minimum_size = Vector2(330, 0)
	var scroll := _scroll()
	panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	scroll.add_child(_clear_of_bar(column))
	column.add_child(UiKit.label("Dogs in harness", 26))
	_sizes = HBoxContainer.new()
	_sizes.add_theme_constant_override("separation", 8)
	column.add_child(_sizes)
	for size_option: int in TeamRoles.SIZES:
		var button := _press(UiKit.small_button(str(size_option)), _change_size.bind(size_option))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		_sizes.add_child(button)
	_ratings = StatBars.new()
	column.add_child(_ratings)
	var key := _wrapped(22)
	key.text = "The mark is an average team."
	column.add_child(key)
	column.add_child(_press(UiKit.small_button("Pick the best team"), _pick_best))
	_slot_note = _wrapped(24)
	column.add_child(_slot_note)
	return panel


func _scroll() -> ScrollContainer:
	var out := ScrollContainer.new()
	out.size_flags_vertical = SIZE_EXPAND_FILL
	out.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	out.follow_focus = true
	return out


## Keeps content out from under the scroll bar.
func _clear_of_bar(content: Control) -> MarginContainer:
	var out := MarginContainer.new()
	out.size_flags_horizontal = SIZE_EXPAND_FILL
	out.add_theme_constant_override("margin_right", 14)
	out.mouse_filter = MOUSE_FILTER_PASS
	out.add_child(content)
	return out


func _wrapped(font_size: int) -> Label:
	var out := UiKit.label("", font_size)
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return out


func _press(button: Button, action: Callable) -> Button:
	button.pressed.connect(action)
	return button


# --- The list ---------------------------------------------------------------

func _fill_list() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	_dog = clampi(_dog, 0, _kennel().dogs.size() - 1)
	for i in _kennel().dogs.size():
		var dog := _kennel().dogs[i]
		var button := _press(UiKit.small_button(""), _pick_dog.bind(i))
		button.custom_minimum_size = Vector2(0, 60)
		# Scrolling by finger has to work on top of the rows.
		button.mouse_filter = MOUSE_FILTER_PASS
		_list.add_child(button)
		var line := HBoxContainer.new()
		line.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 6)
		line.add_theme_constant_override("separation", 10)
		line.mouse_filter = MOUSE_FILTER_IGNORE
		button.add_child(line)
		line.add_child(DogBadge.new(dog.look, 46))
		var words := VBoxContainer.new()
		words.size_flags_horizontal = SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", -6)
		words.mouse_filter = MOUSE_FILTER_IGNORE
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_child(words)
		var title := UiKit.label(dog.dog_name, 26, UiKit.SNOW, UiKit.BOLD)
		words.add_child(title)
		var role := UiKit.label("", 21)
		words.add_child(role)
		var number := UiKit.label("", 26, UiKit.SNOW, UiKit.BOLD)
		number.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(number)
		_rows.append({"button": button, "role": role, "number": number})


func _refresh() -> void:
	var kennel := _kennel()
	_day.text = "Day %d" % kennel.day
	UiKit.mark(_dogs_tab, not _on_team)
	UiKit.mark(_team_tab, _on_team)
	_start_over.text = "Really? All dogs go." if _sure else "New kennel"
	var wanted := TeamRoles.role(_slot, kennel.lineup.size())
	for i in _rows.size():
		var dog := kennel.dogs[i]
		var place := kennel.role_of(dog)
		_rows[i]["role"].text = (TeamRoles.TABLE[place]["name"] if place else "At home") + ", " + _rest_word(dog)
		_rows[i]["role"].add_theme_color_override("font_color", UiKit.GOLD if place else Color(UiKit.SNOW, 0.85))
		_rows[i]["number"].text = str(roundi(TeamRoles.fit(dog, wanted))) if _on_team else ""
		UiKit.mark(_rows[i]["button"], kennel.lineup[_slot] == dog.id if _on_team else i == _dog)
	if _on_team:
		_refresh_team()
	else:
		_refresh_profile()


func _rest_word(dog: DogProfile) -> String:
	if dog.energy > 0.8:
		return "rested"
	return "a bit tired" if dog.energy > 0.5 else "worn out"


func _pick_dog(index: int) -> void:
	_sure = false
	if _on_team:
		_kennel().assign(_slot, _kennel().dogs[index])
		KennelStore.save()
		_refresh()
		_harness.focus(_slot)
		return
	_dog = index
	_line_box.hide()
	dog_picked.emit(index)
	_refresh()


func _show_tab(team: bool) -> void:
	_on_team = team
	_sure = false
	_profile.visible = not team
	_care.visible = not team
	_team.visible = team
	_harness.visible = team
	_slot = clampi(_slot, 0, _kennel().lineup.size() - 1)
	_say("" if team or _kennel().news.is_empty() else _kennel().news[0])
	dog_picked.emit(-1 if team else _dog)
	_refresh()


func _say(text: String) -> void:
	_line.text = text
	_line_box.visible = text != ""


# --- One dog ----------------------------------------------------------------

func _refresh_profile() -> void:
	var dog := _kennel().dogs[_dog]
	_name.text = dog.dog_name
	var title := dog.specialty()
	_kind.text = "%s, %d year%s old\n%s, %s nature" % [dog.breed_name(), dog.age, "" if dog.age == 1 else "s", title if title else dog.stage_name(), dog.temperament_name().to_lower()]
	_past.text = dog.background
	for child in _traits.get_children():
		_traits.remove_child(child)
		child.queue_free()
	for id in dog.traits:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(UiKit.label(DogTraits.title(id), 24, UiKit.GOLD, UiKit.BOLD))
		var note := _wrapped(23)
		note.text = DogTraits.note(id)
		note.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(note)
		_traits.add_child(row)
	var bars: Array[Dictionary] = []
	for key in DogProfile.STATS:
		bars.append({"name": DogProfile.STAT_NAMES[key], "value": dog.stats[key], "mark": dog.potential[key]})
	bars.append({"name": DogProfile.STAT_NAMES[&"experience"], "value": dog.experience, "color": UiKit.GOLD})
	bars.append({"name": "Bond", "value": dog.bond, "color": UiKit.ORANGE})
	bars.append({"name": "Energy", "value": dog.energy * 100.0, "color": Color("8fd6a4")})
	_stats.show_rows(bars)
	_path.text = "Training: %s" % DogProfile.PATHS[dog.path]["name"]
	_career.text = "%d race%s, %.1f km, %d under par. %s." % [dog.runs, "" if dog.runs == 1 else "s", dog.metres / 1000.0, dog.par_beaten, dog.bond_name()]
	if dog.history:
		_career.text += "\nDay %d: %s" % [dog.history[-1][0], dog.history[-1][1]]
	for kind: StringName in _care_buttons:
		_care_buttons[kind].disabled = kind in dog.cared


func _give(kind: StringName) -> void:
	var line := _kennel().care(_kennel().dogs[_dog], kind)
	if line == "":
		return
	KennelStore.save()
	cared.emit(kind)
	_say(line)
	_refresh()
	# A disabled button drops the focus, and a gamepad needs somewhere to stand.
	for each: StringName in _care_buttons:
		if not _care_buttons[each].disabled:
			_care_buttons[each].grab_focus()
			return
	_rows[_dog]["button"].grab_focus()


func _next_path() -> void:
	var dog := _kennel().dogs[_dog]
	var keys := DogProfile.PATHS.keys()
	dog.path = keys[(keys.find(dog.path) + 1) % keys.size()]
	KennelStore.save()
	_refresh()


# --- The team ---------------------------------------------------------------

func _refresh_team() -> void:
	var kennel := _kennel()
	var team := kennel.team()
	_harness.show_team(team, _slot)
	for i in TeamRoles.SIZES.size():
		var button: Button = _sizes.get_child(i)
		button.disabled = TeamRoles.SIZES[i] not in kennel.sizes()
		UiKit.mark(button, TeamRoles.SIZES[i] == team.size())
	var bars: Array[Dictionary] = []
	var ratings := TeamRoles.rate(team)
	for key: StringName in TeamRoles.RATINGS:
		bars.append({"name": TeamRoles.RATINGS[key], "value": ratings[key], "mark": 50.0})
	_ratings.show_rows(bars)
	var role := TeamRoles.role(_slot, team.size())
	var needs := []
	for key: StringName in TeamRoles.TABLE[role]["needs"]:
		needs.append(DogProfile.STAT_NAMES[key].to_lower())
	_slot_note.text = "%s: %s. Needs %s.\n\nThe list on the left shows how well each dog fits. Pick one to put it here." % [TeamRoles.TABLE[role]["name"], TeamRoles.TABLE[role]["note"].to_lower(), ", ".join(needs)]


func _pick_slot(slot: int) -> void:
	_slot = slot
	_refresh()
	if GameInput.device != GameInput.Device.TOUCH:
		_rows[_kennel().dogs.find(_kennel().find(_kennel().lineup[slot]))]["button"].grab_focus()


func _change_size(size_option: int) -> void:
	_kennel().resize_team(size_option)
	_slot = mini(_slot, size_option - 1)
	KennelStore.save()
	_refresh()


func _pick_best() -> void:
	_kennel().pick_best()
	KennelStore.save()
	_refresh()


# --- Days -------------------------------------------------------------------

func _rest() -> void:
	_kennel().rest_day()
	_new_day("Everyone slept in the straw.")


func _train() -> void:
	_kennel().training_day()
	_new_day("")


func _new_day(line: String) -> void:
	_sure = false
	KennelStore.save()
	_refresh()
	_say(line if line else _kennel().news[0])


func _ask_start_over() -> void:
	if not _sure:
		_sure = true
		_refresh()
		return
	KennelStore.start_over()
	_dog = 0
	_slot = 0
	open()
