extends Control
## Main scene: builds the whole interface in code, connects the battlefield
## signals, saves progress locally and runs the optional automated playtest.

const SAVE_PATH := "user://save.json"
const TOP_BAR_H := 132.0
const BOTTOM_PANEL_H := 392.0

const COL_PANEL := Color(0.09, 0.19, 0.25, 0.96)
const COL_TEXT := Color("FFF8EC")
const COL_TITLE := Color("FFE08A")
const COL_INFO := Color("CFE3EE")
const COL_GREEN := Color("3E9E62")
const COL_BLUE := Color("3B7FB5")
const COL_SLATE := Color("3B6C83")
const COL_ORANGE := Color("D98A3A")
const COL_RED := Color("C8554A")

var audio: GameAudio
var battle: Battlefield
var font_regular: Font
var font_bold: Font

var top_bar: Panel
var bottom_panel: Panel
var overlay: ColorRect
var overlay_box: VBoxContainer
var hp_label: Label
var wave_label: Label
var coin_label: Label
var panel_title: Label
var panel_info: Label
var panel_buttons: VBoxContainer
var toast: Label
var toast_tween: Tween

var save_data: Dictionary = {"best_wave": 0, "wins": 0, "sound": true}
var overlay_kind: String = ""
var selected: int = -1
var _panel_mode: String = ""
var _panel_refresh_queued: bool = false
var _build_buttons: Array = []
var _upgrade_btn: Button = null
var _start_btn: Button = null
var _sound_btn: Button = null
var _end_shown: bool = false
var _end_won: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_save()
	font_regular = load("res://assets/fonts/Vazirmatn-Medium.ttf")
	font_bold = load("res://assets/fonts/Vazirmatn-Bold.ttf")
	var th := Theme.new()
	th.default_font = font_regular
	th.default_font_size = 28
	theme = th
	layout_direction = Control.LAYOUT_DIRECTION_RTL

	audio = GameAudio.new()
	audio.name = "GameAudio"
	add_child(audio)
	audio.sound_on = bool(save_data["sound"])

	battle = Battlefield.new()
	battle.name = "Battlefield"
	add_child(battle)
	battle.anchor_left = 0.0
	battle.anchor_top = 0.0
	battle.anchor_right = 1.0
	battle.anchor_bottom = 1.0
	battle.offset_left = 0.0
	battle.offset_top = TOP_BAR_H
	battle.offset_right = 0.0
	battle.offset_bottom = -BOTTOM_PANEL_H
	battle.process_mode = Node.PROCESS_MODE_PAUSABLE

	_build_top_bar()
	_build_bottom_panel()
	_build_toast()
	_build_overlay()

	battle.slot_selected.connect(_on_slot_selected)
	battle.stats_changed.connect(_on_stats_changed)
	battle.wave_started.connect(_on_wave_started)
	battle.wave_cleared.connect(_on_wave_cleared)
	battle.game_won.connect(_on_game_won)
	battle.game_lost.connect(_on_game_lost)
	battle.sfx_requested.connect(_on_sfx_requested)

	_show_start()
	var args := OS.get_cmdline_user_args()
	if "--autotest" in args:
		call_deferred("_run_autotest")
	elif "--autotest-lose" in args:
		call_deferred("_run_autotest_lose")


# ---------------------------------------------------------------------------
# Saving
# ---------------------------------------------------------------------------

func _load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	save_data["best_wave"] = int(d.get("best_wave", 0))
	save_data["wins"] = int(d.get("wins", 0))
	save_data["sound"] = bool(d.get("sound", true))


func _save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(save_data))


# ---------------------------------------------------------------------------
# UI construction
# ---------------------------------------------------------------------------

func _sb(bg: Color, radius: int = 24, border: Color = Color(0, 0, 0, 0), border_w: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border_w)
	s.border_color = border
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 12.0
	s.content_margin_bottom = 12.0
	s.anti_aliasing = true
	return s


func _make_label(text: String, font_size: int, color: Color, bold: bool = false, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_font_override("font", font_bold if bold else font_regular)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	l.text_direction = Control.TEXT_DIRECTION_RTL
	return l


func _make_button(text: String, color: Color, font_size: int = 32, min_height: float = 100.0, use_bold: bool = true) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0.0, min_height)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_font_override("font", font_bold if use_bold else font_regular)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", _sb(color, 24, color.lightened(0.3), 3))
	b.add_theme_stylebox_override("hover", _sb(color.lightened(0.1), 24, color.lightened(0.45), 3))
	b.add_theme_stylebox_override("pressed", _sb(color.darkened(0.14), 24, color.darkened(0.2), 3))
	b.add_theme_stylebox_override("disabled", _sb(Color(0.35, 0.42, 0.46, 0.75), 24, Color(0.5, 0.58, 0.62, 0.4), 2))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_color_override("font_hover_color", Color("FFFFFF"))
	b.add_theme_color_override("font_pressed_color", Color("FFFFFF"))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))
	b.pressed.connect(_on_any_button_pressed)
	return b


func _tower_color(type: String) -> Color:
	match type:
		"archer":
			return Color("4A8E58")
		"frost":
			return Color("3E86B8")
		"stone":
			return Color("7A6A8E")
	return COL_BLUE


func _build_top_bar() -> void:
	top_bar = Panel.new()
	top_bar.name = "TopBar"
	add_child(top_bar)
	top_bar.anchor_left = 0.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 0.0
	top_bar.offset_top = 0.0
	top_bar.offset_right = 0.0
	top_bar.offset_bottom = TOP_BAR_H
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.17, 0.23, 0.96)
	sb.border_color = Color(0.42, 0.66, 0.75, 0.55)
	sb.border_width_bottom = 3
	sb.shadow_color = Color(0, 0, 0, 0.28)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	top_bar.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 10)
	top_bar.add_child(margin)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.layout_direction = Control.LAYOUT_DIRECTION_RTL
	margin.add_child(hb)

	hp_label = _make_label("جان قلعه: ۲۰", 26, Color("FFC7BD"), true)
	wave_label = _make_label("موج ۱ از ۱۰", 26, Color("DDF1FF"), true)
	coin_label = _make_label("سکه: ۱۲۰", 26, COL_TITLE, true)
	for l in [hp_label, wave_label, coin_label]:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(l)

	var menu_btn := _make_button("منو", COL_SLATE, 26, 82.0)
	menu_btn.custom_minimum_size.x = 104.0
	menu_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	menu_btn.pressed.connect(_on_menu_pressed)
	hb.add_child(menu_btn)


func _build_bottom_panel() -> void:
	bottom_panel = Panel.new()
	bottom_panel.name = "BottomPanel"
	add_child(bottom_panel)
	bottom_panel.anchor_left = 0.0
	bottom_panel.anchor_top = 1.0
	bottom_panel.anchor_right = 1.0
	bottom_panel.anchor_bottom = 1.0
	bottom_panel.offset_left = 0.0
	bottom_panel.offset_top = -BOTTOM_PANEL_H
	bottom_panel.offset_right = 0.0
	bottom_panel.offset_bottom = 0.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_PANEL
	sb.corner_radius_top_left = 28
	sb.corner_radius_top_right = 28
	sb.border_color = Color(0.42, 0.66, 0.75, 0.55)
	sb.border_width_top = 3
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, -3)
	bottom_panel.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	bottom_panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)

	panel_title = _make_label("", 32, COL_TITLE, true)
	panel_info = _make_label("", 24, COL_INFO, false)
	panel_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(panel_title)
	vb.add_child(panel_info)

	panel_buttons = VBoxContainer.new()
	panel_buttons.add_theme_constant_override("separation", 10)
	panel_buttons.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(panel_buttons)


func _build_toast() -> void:
	toast = _make_label("", 34, COL_TITLE, true)
	toast.name = "Toast"
	add_child(toast)
	toast.anchor_left = 0.0
	toast.anchor_top = 0.0
	toast.anchor_right = 1.0
	toast.anchor_bottom = 0.0
	toast.offset_left = 16.0
	toast.offset_right = -16.0
	toast.offset_top = TOP_BAR_H + 16.0
	toast.offset_bottom = TOP_BAR_H + 76.0
	toast.add_theme_constant_override("outline_size", 10)
	toast.add_theme_color_override("font_outline_color", Color(0.07, 0.14, 0.19, 0.95))
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.modulate.a = 0.0


func _build_overlay() -> void:
	overlay = ColorRect.new()
	overlay.name = "Overlay"
	overlay.color = Color(0.05, 0.11, 0.16, 0.8)
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var card := PanelContainer.new()
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color(0.11, 0.23, 0.3, 0.99)
	card_sb.set_corner_radius_all(36)
	card_sb.set_border_width_all(3)
	card_sb.border_color = Color(0.5, 0.75, 0.85, 0.6)
	card_sb.shadow_color = Color(0, 0, 0, 0.35)
	card_sb.shadow_size = 16
	card_sb.shadow_offset = Vector2(0, 6)
	card.add_theme_stylebox_override("panel", card_sb)
	card.custom_minimum_size = Vector2(632, 0)
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	card.add_child(margin)

	overlay_box = VBoxContainer.new()
	overlay_box.add_theme_constant_override("separation", 14)
	margin.add_child(overlay_box)


# ---------------------------------------------------------------------------
# Overlays
# ---------------------------------------------------------------------------

func _overlay_clear() -> void:
	for c in overlay_box.get_children():
		overlay_box.remove_child(c)
		c.queue_free()
	_build_buttons.clear()
	_upgrade_btn = null
	_start_btn = null
	_sound_btn = null


func _ol_title(text: String, font_size: int = 46) -> Label:
	var l := _make_label(text, font_size, COL_TITLE, true)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.13, 0.18, 0.9))
	return l


func _ol_text(text: String, font_size: int = 27, color: Color = COL_INFO) -> Label:
	var l := _make_label(text, font_size, color, false)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _hide_overlay() -> void:
	overlay.visible = false
	overlay_kind = ""


func _show_start() -> void:
	overlay_kind = "start"
	overlay.visible = true
	_overlay_clear()
	overlay_box.add_child(_ol_title("دفاع از قلعه", 62))
	var sub := _ol_text("برند روویا", 27, Color("BFE3F2"))
	overlay_box.add_child(sub)
	var best: int = int(save_data["best_wave"])
	var wins: int = int(save_data["wins"])
	var rec_text := ""
	if best <= 0:
		rec_text = "هنوز رکوردی ثبت نشده است"
	else:
		rec_text = "بهترین رکورد: موج %s" % Fa.num(best)
		if wins > 0:
			rec_text += " • بردها: %s" % Fa.num(wins)
	var rec := _ol_text(rec_text, 26, COL_TITLE)
	overlay_box.add_child(rec)

	var start_btn := _make_button("شروع بازی", COL_GREEN, 42, 116.0)
	start_btn.pressed.connect(_on_start_pressed)
	overlay_box.add_child(start_btn)

	var help_btn := _make_button("راهنمای بازی", COL_BLUE, 32, 98.0)
	help_btn.pressed.connect(_show_help)
	overlay_box.add_child(help_btn)

	_sound_btn = _make_button("", COL_SLATE, 30, 94.0)
	_sound_btn.pressed.connect(_on_sound_pressed)
	overlay_box.add_child(_sound_btn)
	_update_sound_button()

	var footer := _ol_text("نسخهٔ ۱٫۰٫۰ • ساختهٔ احسان", 21, Color(1, 1, 1, 0.65))
	overlay_box.add_child(footer)


func _update_sound_button() -> void:
	if _sound_btn != null and is_instance_valid(_sound_btn):
		_sound_btn.text = "صدا: روشن" if bool(save_data["sound"]) else "صدا: خاموش"


func _show_help() -> void:
	overlay_kind = "help"
	overlay.visible = true
	_overlay_clear()
	overlay_box.add_child(_ol_title("راهنمای بازی", 44))
	var lines := [
		"۱. دشمن‌ها از راهِ خاکی به سمت قلعه می‌آیند.",
		"۲. روی جای خالی ضربه بزن و یک نگهبان بساز.",
		"۳. روی نگهبان ضربه بزن تا ارتقا بدهی یا بفروشی.",
		"۴. هر دشمنِ شکست‌خورده سکه می‌دهد؛ با آن نگهبان بیشتری بساز.",
		"۵. ده موج را پشت سر بگذار تا قلعه نجات پیدا کند.",
		"۶. اگر جان قلعه صفر شود، بازی تمام می‌شود.",
	]
	for line in lines:
		var l := _ol_text(line, 26, COL_TEXT)
		overlay_box.add_child(l)
	var ok := _make_button("فهمیدم", COL_GREEN, 34, 100.0)
	ok.pressed.connect(_show_start)
	overlay_box.add_child(ok)


func _show_pause() -> void:
	overlay_kind = "pause"
	overlay.visible = true
	_overlay_clear()
	overlay_box.add_child(_ol_title("بازی متوقف شد", 44))
	overlay_box.add_child(_ol_text("برای ادامه دکمهٔ «ادامه» را بزن.", 26))
	var resume := _make_button("ادامه", COL_GREEN, 36, 106.0)
	resume.pressed.connect(_resume)
	overlay_box.add_child(resume)
	var restart := _make_button("شروع دوباره", COL_BLUE, 32, 98.0)
	restart.pressed.connect(_on_restart_pressed)
	overlay_box.add_child(restart)
	var menu := _make_button("بازگشت به منو", COL_ORANGE, 32, 98.0)
	menu.pressed.connect(_on_back_to_menu)
	overlay_box.add_child(menu)


func _show_end(won: bool) -> void:
	overlay_kind = "end"
	_end_shown = true
	_end_won = won
	bottom_panel.visible = false
	overlay.visible = true
	_overlay_clear()
	if won:
		overlay_box.add_child(_ol_title("پیروزی!", 56))
		overlay_box.add_child(_ol_text(
			"قلعه را تا موج ۱۰ نگه داشتی!\nجانِ باقی‌مانده: %s • سکهٔ باقی‌مانده: %s" % [Fa.num(battle.castle_hp), Fa.num(battle.gold)],
			27, COL_TEXT
		))
	else:
		overlay_box.add_child(_ol_title("قلعه سقوط کرد", 50))
		var cleared := maxi(0, battle.wave - 1)
		overlay_box.add_child(_ol_text(
			"دشمن‌ها در موج %s به قلعه رسیدند.\nتا موج %s پیش رفتی. دوباره تلاش کن!" % [Fa.num(battle.wave), Fa.num(cleared)],
			27, COL_TEXT
		))
	overlay_box.add_child(_ol_text("بهترین رکورد تو: موج %s" % Fa.num(int(save_data["best_wave"])), 27, COL_TITLE))
	var again := _make_button("بازی دوباره", COL_GREEN, 38, 112.0)
	again.pressed.connect(_on_restart_pressed)
	overlay_box.add_child(again)
	var menu := _make_button("بازگشت به منو", COL_BLUE, 32, 98.0)
	menu.pressed.connect(_on_back_to_menu)
	overlay_box.add_child(menu)


# ---------------------------------------------------------------------------
# Buttons and game actions
# ---------------------------------------------------------------------------

func _on_any_button_pressed() -> void:
	audio.play("tap")


func _on_start_pressed() -> void:
	_hide_overlay()
	get_tree().paused = false
	_end_shown = false
	bottom_panel.visible = true
	battle.reset()
	audio.start_music()
	_show_toast("موج ۱ آماده است!")
	_schedule_panel_refresh()


func _resume() -> void:
	get_tree().paused = false
	_hide_overlay()


func _on_restart_pressed() -> void:
	get_tree().paused = false
	_on_start_pressed()


func _on_back_to_menu() -> void:
	get_tree().paused = false
	_end_shown = false
	battle.reset()
	_schedule_panel_refresh()
	_show_start()


func _on_menu_pressed() -> void:
	if overlay_kind != "":
		return
	if battle.state == "won" or battle.state == "lost":
		return
	get_tree().paused = true
	_show_pause()


func _on_sound_pressed() -> void:
	var on := not bool(save_data["sound"])
	save_data["sound"] = on
	audio.set_sound(on)
	_save()
	_update_sound_button()


func _on_slot_selected(index: int) -> void:
	selected = index
	_schedule_panel_refresh()


func _on_build_pressed(type: String) -> void:
	if selected < 0:
		return
	if battle.build_tower(selected, type):
		audio.play("build")
		_schedule_panel_refresh()
	else:
		_show_toast("سکه کافی نیست!")


func _on_upgrade_pressed() -> void:
	if selected < 0:
		return
	var cost := battle.upgrade_cost(selected)
	if cost < 0:
		return
	if battle.upgrade_tower(selected):
		audio.play("upgrade")
		_schedule_panel_refresh()
	else:
		_show_toast("سکه کافی نیست!")


func _on_sell_pressed() -> void:
	if selected < 0:
		return
	if battle.sell_tower(selected):
		audio.play("sell")
		_schedule_panel_refresh()


func _on_close_slot() -> void:
	battle.select_slot(-1)


func _on_start_wave_pressed() -> void:
	if battle.can_start_wave():
		battle.start_wave()


func _on_sfx_requested(sfx_name: String) -> void:
	match sfx_name:
		"shoot_archer":
			audio.play(sfx_name, -15.0)
		"shoot_frost":
			audio.play(sfx_name, -13.0)
		"shoot_stone":
			audio.play(sfx_name, -9.0)
		"poof":
			audio.play(sfx_name, -11.0)
		"hit":
			audio.play(sfx_name, -14.0)
		_:
			audio.play(sfx_name, -8.0)


func _on_stats_changed() -> void:
	_refresh_hud()
	_update_panel_state()


func _on_wave_started(wave_num: int) -> void:
	audio.play("wave", -6.0)
	_show_toast("موج %s شروع شد!" % Fa.num(wave_num))
	_schedule_panel_refresh()


func _on_wave_cleared(cleared: int, bonus: int) -> void:
	audio.play("coin", -5.0)
	_show_toast("موج %s تمام شد! پاداش: +%s سکه" % [Fa.num(cleared), Fa.num(bonus)])
	_schedule_panel_refresh()


func _on_game_won() -> void:
	save_data["wins"] = int(save_data["wins"]) + 1
	save_data["best_wave"] = maxi(int(save_data["best_wave"]), Battlefield.TOTAL_WAVES)
	_save()
	_schedule_panel_refresh()
	audio.play("win", -4.0)
	_show_end(true)


func _on_game_lost() -> void:
	var cleared := maxi(0, battle.wave - 1)
	save_data["best_wave"] = maxi(int(save_data["best_wave"]), cleared)
	_save()
	_schedule_panel_refresh()
	audio.play("lose", -4.0)
	_show_end(false)


# ---------------------------------------------------------------------------
# HUD and bottom panel
# ---------------------------------------------------------------------------

func _refresh_hud() -> void:
	hp_label.text = "جان قلعه: %s" % Fa.num(battle.castle_hp)
	wave_label.text = "موج %s از %s" % [Fa.num(battle.wave), Fa.num(Battlefield.TOTAL_WAVES)]
	coin_label.text = "سکه: %s" % Fa.num(battle.gold)


func _show_toast(text: String) -> void:
	toast.text = text
	if toast_tween != null and toast_tween.is_valid():
		toast_tween.kill()
	toast.modulate.a = 1.0
	toast_tween = create_tween()
	toast_tween.tween_interval(1.7)
	toast_tween.tween_property(toast, "modulate:a", 0.0, 0.5)


func _clear_buttons() -> void:
	for c in panel_buttons.get_children():
		panel_buttons.remove_child(c)
		c.queue_free()
	_build_buttons.clear()
	_upgrade_btn = null
	_start_btn = null


func _schedule_panel_refresh() -> void:
	if _panel_refresh_queued:
		return
	_panel_refresh_queued = true
	call_deferred("_refresh_panel")


func _refresh_panel() -> void:
	_panel_refresh_queued = false
	if battle.state == "won" or battle.state == "lost":
		_panel_mode = "none"
		_clear_buttons()
		panel_title.text = "پایان بازی"
		panel_info.text = ""
		return
	if selected >= 0:
		var tower = battle.tower_at(selected)
		if tower == null:
			_build_empty_panel()
		else:
			_build_tower_panel(selected, tower)
	elif battle.state == "prep":
		_build_prep_panel()
	else:
		_build_wave_panel()
	_update_panel_state()


func _build_empty_panel() -> void:
	_panel_mode = "slot_empty"
	_clear_buttons()
	panel_title.text = "جای خالی"
	panel_info.text = "یک نگهبان انتخاب کن:"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.layout_direction = Control.LAYOUT_DIRECTION_RTL
	for type in Battlefield.TOWER_ORDER:
		var def: Dictionary = Battlefield.TOWER_DEFS[type]
		var cost: int = def["cost"]
		var b := _make_button("%s\n%s سکه\n%s" % [def["name"], Fa.num(cost), def["desc"]], _tower_color(type), 24, 158.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var t: String = type
		b.pressed.connect(func(): _on_build_pressed(t))
		row.add_child(b)
		_build_buttons.append([b, cost])
	panel_buttons.add_child(row)
	var close := _make_button("بستن", COL_SLATE, 26, 54.0)
	close.pressed.connect(_on_close_slot)
	panel_buttons.add_child(close)


func _build_tower_panel(index: int, tower: Dictionary) -> void:
	_panel_mode = "slot_built"
	_clear_buttons()
	var def: Dictionary = Battlefield.TOWER_DEFS[tower["type"]]
	var level: int = tower["level"]
	var stats: Dictionary = def["levels"][clampi(level - 1, 0, def["levels"].size() - 1)]
	panel_title.text = "%s • سطح %s" % [def["name"], Fa.num(level)]
	var info := "آسیب: %s • برد: %s • هر %s ثانیه" % [
		Fa.dec(stats["damage"], 1), Fa.num(int(stats["range"])), Fa.dec(stats["cooldown"], 2)
	]
	if stats.has("slow"):
		info += " • کندی: %s٪" % Fa.num(int(round(float(stats["slow"]) * 100.0)))
	if stats.has("splash"):
		info += " • شعاع: %s" % Fa.num(int(stats["splash"]))
	panel_info.text = info
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_upgrade_btn = _make_button("", COL_GREEN, 28, 130.0)
	_upgrade_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upgrade_btn.size_flags_stretch_ratio = 1.35
	_upgrade_btn.pressed.connect(_on_upgrade_pressed)
	row.add_child(_upgrade_btn)
	var sell := _make_button("فروش\n+%s سکه" % Fa.num(battle.sell_value(index)), COL_ORANGE, 28, 130.0)
	sell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sell.pressed.connect(_on_sell_pressed)
	row.add_child(sell)
	var close := _make_button("بستن", COL_SLATE, 28, 130.0)
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.pressed.connect(_on_close_slot)
	row.add_child(close)
	panel_buttons.add_child(row)


func _build_prep_panel() -> void:
	_panel_mode = "prep"
	_clear_buttons()
	panel_title.text = "آماده‌ای؟"
	panel_info.text = "موج بعدی (موج %s): %s\nروی جای خالی ضربه بزن و نگهبان بساز." % [Fa.num(battle.wave), battle.wave_summary(battle.wave)]
	_start_btn = _make_button("شروع موج %s" % Fa.num(battle.wave), COL_GREEN, 38, 114.0)
	_start_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_start_btn.pressed.connect(_on_start_wave_pressed)
	panel_buttons.add_child(_start_btn)


func _build_wave_panel() -> void:
	_panel_mode = "wave"
	_clear_buttons()
	panel_title.text = "حمله در جریان است!"
	panel_info.text = ""
	var b := _make_button("موج %s در جریان است…" % Fa.num(battle.wave), COL_SLATE, 30, 100.0)
	b.disabled = true
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel_buttons.add_child(b)


func _update_panel_state() -> void:
	match _panel_mode:
		"slot_empty":
			for pair in _build_buttons:
				var b: Button = pair[0]
				if is_instance_valid(b):
					b.disabled = battle.gold < int(pair[1])
		"slot_built":
			if _upgrade_btn != null and is_instance_valid(_upgrade_btn):
				var cost := battle.upgrade_cost(selected)
				if cost < 0:
					_upgrade_btn.text = "حداکثر سطح"
					_upgrade_btn.disabled = true
				else:
					_upgrade_btn.text = "ارتقا به سطح %s\n%s سکه" % [Fa.num(int(battle.tower_at(selected)["level"]) + 1), Fa.num(cost)]
					_upgrade_btn.disabled = battle.gold < cost
		"wave":
			panel_info.text = "دشمنان باقی‌مانده: %s" % Fa.num(battle.enemies_left_total())
		"prep":
			if _start_btn != null and is_instance_valid(_start_btn):
				_start_btn.text = "شروع موج %s" % Fa.num(battle.wave)


# ---------------------------------------------------------------------------
# Automated playtest and screenshots (run with:  -- --autotest)
# ---------------------------------------------------------------------------

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _wait_game(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, false).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://docs/screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(shot_name)
	var err := img.save_png(path)
	print("[shot] %s err=%d" % [path, err])


func _autoplay_build() -> void:
	var order := [2, 4, 0, 5, 3, 1, 6]
	var progress := true
	while progress:
		progress = false
		for i in order:
			if battle.tower_at(i) != null:
				continue
			var type := _autoplay_pick_type()
			var cost: int = Battlefield.TOWER_DEFS[type]["cost"]
			if battle.gold >= cost:
				if battle.build_tower(i, type):
					print("[auto] wave %d build %s at slot %d (gold left %d)" % [battle.wave, type, i, battle.gold])
					progress = true
			break
		if progress:
			continue
		var best_i := -1
		for i in order:
			var t = battle.tower_at(i)
			if t == null:
				continue
			var c := battle.upgrade_cost(i)
			if c >= 0 and battle.gold >= c:
				if best_i < 0 or int(t["level"]) < int(battle.tower_at(best_i)["level"]):
					best_i = i
		if best_i >= 0 and battle.upgrade_tower(best_i):
			print("[auto] wave %d upgrade slot %d (gold left %d)" % [battle.wave, best_i, battle.gold])
			progress = true


func _autoplay_pick_type() -> String:
	var counts := {"archer": 0, "frost": 0, "stone": 0}
	for i in Battlefield.SLOT_POSITIONS.size():
		var t = battle.tower_at(i)
		if t != null:
			counts[t["type"]] = int(counts[t["type"]]) + 1
	if int(counts["stone"]) == 0 and int(counts["archer"]) >= 2:
		return "stone"
	if int(counts["frost"]) == 0 and int(counts["archer"]) >= 2:
		return "frost"
	return "archer"


func _run_autotest() -> void:
	print("[auto] autotest start")
	await _wait(0.8)
	await _shot("01_start.png")
	_on_start_pressed()
	await _wait(0.5)
	await _shot("02_prep.png")

	battle.select_slot(2)
	await _wait(0.3)
	await _shot("03_build_panel.png")
	_on_build_pressed("archer")
	await _wait(0.4)
	await _shot("04_tower_panel.png")
	battle.select_slot(0)
	await _wait(0.15)
	_on_build_pressed("archer")
	await _wait(0.15)
	battle.select_slot(-1)
	await _wait(0.3)
	_on_start_wave_pressed()
	await _wait_game(4.2)
	await _shot("05_wave_1.png")
	var shot_wave4 := false
	var shot_wave2_panel := false
	Engine.time_scale = 5.0
	var guard := 0
	while not _end_shown and guard < 6000:
		guard += 1
		if battle.state == "prep":
			_autoplay_build()
			battle.select_slot(-1)
			await _wait(0.4)
			if battle.wave == 2 and not shot_wave2_panel:
				shot_wave2_panel = true
				Engine.time_scale = 1.0
				battle.select_slot(5)
				await _wait(0.3)
				_on_build_pressed("archer")
				await _wait(0.3)
				await _shot("06_build_panel_2.png")
				battle.select_slot(-1)
				await _wait(0.3)
				Engine.time_scale = 5.0
			_on_start_wave_pressed()
			await _wait(0.5)
		elif battle.state == "wave":
			if battle.wave == 4 and not shot_wave4 and battle.enemies.size() >= 6:
				shot_wave4 = true
				Engine.time_scale = 1.0
				await _wait(0.1)
				await _shot("07_wave_4.png")
				Engine.time_scale = 5.0
			await _wait(0.2)
		else:
			await _wait(0.2)
		if guard % 20 == 0:
			print("[auto] t=%d wave=%d state=%s hp=%d gold=%d enemies=%d" % [guard, battle.wave, battle.state, battle.castle_hp, battle.gold, battle.enemies.size()])
	Engine.time_scale = 1.0
	await _wait(0.8)
	await _shot("08_end.png")
	print("[auto] autotest end: state=%s wave=%d hp=%d gold=%d" % [battle.state, battle.wave, battle.castle_hp, battle.gold])
	# Return to menu to capture the start screen with the saved record.
	_on_back_to_menu()
	await _wait(0.5)
	await _shot("09_menu_record.png")
	await _wait(0.3)
	get_tree().quit()


func _run_autotest_lose() -> void:
	print("[auto] lose-test start")
	await _wait(0.6)
	_show_help()
	await _wait(0.4)
	await _shot("11_help.png")
	_show_start()
	await _wait(0.3)
	_on_start_pressed()
	await _wait(0.4)
	# Simulated mouse tap on slot 2, to exercise the real input path.
	var logical := Vector2(290, 225)
	var s := minf(battle.size.x / Battlefield.LOGICAL_SIZE.x, battle.size.y / Battlefield.LOGICAL_SIZE.y)
	var off := (battle.size - Battlefield.LOGICAL_SIZE * s) * 0.5
	var pos := battle.global_position + off + logical * s
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)
		await _wait(0.15)
	print("[auto] tap test: selected=%d (expected 2) mode=%s" % [selected, _panel_mode])
	battle.select_slot(-1)
	await _wait(0.2)
	_on_menu_pressed()
	await _wait(0.4)
	await _shot("12_pause.png")
	_resume()
	await _wait(0.3)
	battle.castle_hp = 2
	_on_start_wave_pressed()
	Engine.time_scale = 4.0
	var guard := 0
	while not _end_shown and guard < 400:
		await _wait(0.2)
		guard += 1
	Engine.time_scale = 1.0
	await _wait(0.8)
	await _shot("10_defeat.png")
	print("[auto] lose-test end: state=%s hp=%d" % [battle.state, battle.castle_hp])
	await _wait(0.3)
	get_tree().quit()
