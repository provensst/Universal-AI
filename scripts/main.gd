extends Control

const SETTINGS_PATH := "user://settings.json"
const CHATS_PATH := "user://chats.json"

# Современная тёмная палитра
const BG_DARK := Color(0.04, 0.06, 0.12)
const CARD_BG := Color(0.08, 0.11, 0.19)
const SURFACE_BG := Color(0.11, 0.15, 0.25)
const BORDER_SUBTLE := Color(0.24, 0.33, 0.50, 0.45)
const USER_BUBBLE := Color(0.13, 0.35, 0.72)
const AI_BUBBLE := Color(0.09, 0.13, 0.22)
const ACCENT := Color(0.22, 0.74, 0.97)
const ACCENT_DARK := Color(0.09, 0.46, 0.72)
const DANGER := Color(0.82, 0.20, 0.30)
const SUCCESS := Color(0.14, 0.78, 0.52)
const TEXT_MAIN := Color(0.95, 0.97, 1.0)
const TEXT_MUTED := Color(0.66, 0.74, 0.87)

var _client: KaggleClient
var _chat_list: VBoxContainer
var _scroll: ScrollContainer
var _query_input: TextEdit
var _model_picker: OptionButton
var _send_btn: Button
var _stop_btn: Button
var _progress_bar: ProgressBar
var _status_label: Label
var _mode_badge: Label
var _chat_title_label: Label

# Состояние чатов и памяти контекста
var _chats_store: Dictionary = {"active_chat_id": "", "chats": []}

# Модальные окна (каждое — полноэкранный backdrop, строго по центру!)
var _settings_backdrop: Control
var _mode_select: OptionButton
var _live_url_edit: LineEdit
var _beacon_edit: LineEdit
var _notebook_url_edit: LineEdit
var _autoping_check: CheckBox
var _heartbeat_timer: Timer
var _beacon_poll_timer: Timer
var _beacon_polls_left: int = 0
var _beacon_topic: String = ""
var _notebook_url: String = ""
var _auto_ping_enabled: bool = true

var _chats_backdrop: Control
var _chats_mem_label: Label
var _chats_list_box: VBoxContainer

var _models_backdrop: Control
var _models_disk_label: Label
var _models_list: VBoxContainer
var _hf_url_edit: LineEdit
var _hf_task_select: OptionButton
var _models_status_label: Label

var _consent_backdrop: Control
var _consent_text: Label
var _consent_options: OptionButton
var _pending_task: Dictionary = {}
var _pending_alts: Array = []


func _ready() -> void:
	theme = _build_theme()
	_client = KaggleClient.new()
	add_child(_client)
	_client.progress_changed.connect(_on_progress)
	_client.task_completed.connect(_on_completed)
	_client.task_consent_required.connect(_on_consent)
	_client.task_failed.connect(_on_failed)
	_client.models_updated.connect(_on_models_updated)
	_client.power_updated.connect(_on_power_updated)
	_client.beacon_url_found.connect(_on_beacon_url_found)

	_heartbeat_timer = Timer.new()
	_heartbeat_timer.wait_time = 240.0
	_heartbeat_timer.autostart = true
	_heartbeat_timer.timeout.connect(_on_heartbeat_tick)
	add_child(_heartbeat_timer)

	_beacon_poll_timer = Timer.new()
	_beacon_poll_timer.wait_time = 10.0
	_beacon_poll_timer.one_shot = false
	_beacon_poll_timer.timeout.connect(_on_beacon_poll_tick)
	add_child(_beacon_poll_timer)

	_build_ui()
	_load_settings()
	_load_chats()
	_render_active_chat()


func _style_box(color: Color, radius: int = 16, pad_x: int = 14, pad_y: int = 10, border: Color = Color(0, 0, 0, 0), border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	if border.a > 0.0:
		sb.border_width_left = border_w
		sb.border_width_right = border_w
		sb.border_width_top = border_w
		sb.border_width_bottom = border_w
		sb.border_color = border
	return sb


func _build_theme() -> Theme:
	var th := Theme.new()
	# Крупный читаемый базовый шрифт для телефона
	th.default_font_size = 24

	th.set_color("font_color", "Label", TEXT_MAIN)
	th.set_color("font_color", "Button", TEXT_MAIN)
	th.set_color("font_hover_color", "Button", TEXT_MAIN)
	th.set_color("font_pressed_color", "Button", TEXT_MAIN)
	th.set_color("font_disabled_color", "Button", TEXT_MUTED)
	th.set_stylebox("normal", "Button", _style_box(SURFACE_BG, 14, 16, 12, BORDER_SUBTLE))
	th.set_stylebox("hover", "Button", _style_box(Color(0.15, 0.21, 0.34), 14, 16, 12, ACCENT))
	th.set_stylebox("pressed", "Button", _style_box(ACCENT_DARK, 14, 16, 12, ACCENT))
	th.set_stylebox("disabled", "Button", _style_box(Color(0.08, 0.11, 0.18), 14, 16, 12, Color(0.2, 0.25, 0.35, 0.3)))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())

	th.set_color("font_color", "LineEdit", TEXT_MAIN)
	th.set_color("font_placeholder_color", "LineEdit", TEXT_MUTED)
	th.set_stylebox("normal", "LineEdit", _style_box(SURFACE_BG, 14, 14, 12, BORDER_SUBTLE))
	th.set_stylebox("focus", "LineEdit", _style_box(SURFACE_BG, 14, 14, 12, ACCENT, 2))

	th.set_color("font_color", "TextEdit", TEXT_MAIN)
	th.set_color("font_placeholder_color", "TextEdit", TEXT_MUTED)
	th.set_stylebox("normal", "TextEdit", _style_box(SURFACE_BG, 16, 14, 12, BORDER_SUBTLE))
	th.set_stylebox("focus", "TextEdit", _style_box(SURFACE_BG, 16, 14, 12, ACCENT, 2))

	th.set_stylebox("background", "ProgressBar", _style_box(Color(0.05, 0.08, 0.14), 8, 0, 0))
	th.set_stylebox("fill", "ProgressBar", _style_box(ACCENT, 8, 0, 0))
	th.set_color("font_color", "ProgressBar", TEXT_MAIN)
	th.set_font_size("font_size", "ProgressBar", 18)

	th.set_font_size("font_size", "PopupMenu", 24)
	th.set_color("font_color", "PopupMenu", TEXT_MAIN)
	th.set_stylebox("panel", "PopupMenu", _style_box(CARD_BG, 14, 12, 10, ACCENT))
	th.set_stylebox("hover", "PopupMenu", _style_box(ACCENT_DARK, 10, 10, 8))
	return th


func _make_primary_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 58)
	b.add_theme_stylebox_override("normal", _style_box(ACCENT_DARK, 14, 16, 12, ACCENT))
	b.add_theme_stylebox_override("hover", _style_box(Color(0.14, 0.56, 0.84), 14, 16, 12, ACCENT))
	b.add_theme_stylebox_override("pressed", _style_box(Color(0.08, 0.36, 0.58), 14, 16, 12, ACCENT))
	return b


func _make_danger_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_stylebox_override("normal", _style_box(DANGER, 12, 14, 10))
	b.add_theme_stylebox_override("hover", _style_box(Color(0.92, 0.28, 0.38), 12, 14, 10))
	b.add_theme_stylebox_override("pressed", _style_box(Color(0.65, 0.14, 0.22), 12, 14, 10))
	return b


func _make_modal_shell(border_color: Color = ACCENT, expand_vert: bool = false) -> Dictionary:
	var backdrop := ColorRect.new()
	backdrop.visible = false
	backdrop.color = Color(0.02, 0.04, 0.09, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var outer := MarginContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("margin_left", 24)
	outer.add_theme_constant_override("margin_right", 24)
	outer.add_theme_constant_override("margin_top", 54)
	outer.add_theme_constant_override("margin_bottom", 54)
	backdrop.add_child(outer)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL if expand_vert else Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", _style_box(CARD_BG, 22, 22, 22, border_color, 2))
	outer.add_child(panel)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	panel.add_child(body)

	return {"backdrop": backdrop, "body": body}


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = BG_DARK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	# Шапка
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _style_box(CARD_BG, 18, 16, 14, BORDER_SUBTLE))
	col.add_child(header)
	var hbox := VBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	header.add_child(hbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	hbox.add_child(top_row)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	top_row.add_child(title_col)

	var title := Label.new()
	title.text = "Universal AI"
	title.add_theme_font_size_override("font_size", 30)
	title_col.add_child(title)

	_mode_badge = Label.new()
	_mode_badge.add_theme_font_size_override("font_size", 19)
	_mode_badge.add_theme_color_override("font_color", ACCENT)
	title_col.add_child(_mode_badge)

	var settings_btn := Button.new()
	settings_btn.text = "⚙"
	settings_btn.custom_minimum_size = Vector2(64, 56)
	settings_btn.add_theme_font_size_override("font_size", 28)
	settings_btn.pressed.connect(func(): _settings_backdrop.visible = true)
	top_row.add_child(settings_btn)

	# Вторая строка шапки: название чата + быстрые кнопки
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 8)
	hbox.add_child(nav_row)

	var chats_btn := Button.new()
	chats_btn.text = "Чаты"
	chats_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chats_btn.custom_minimum_size = Vector2(0, 52)
	chats_btn.pressed.connect(func():
		_refresh_chats_modal()
		_chats_backdrop.visible = true
	)
	nav_row.add_child(chats_btn)

	var new_chat_btn := _make_primary_btn("+ Новый")
	new_chat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_chat_btn.custom_minimum_size = Vector2(0, 52)
	new_chat_btn.pressed.connect(func():
		_create_new_chat()
	)
	nav_row.add_child(new_chat_btn)

	var models_btn := Button.new()
	models_btn.text = "Модели"
	models_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	models_btn.custom_minimum_size = Vector2(0, 52)
	models_btn.pressed.connect(func():
		_models_backdrop.visible = true
		_models_status_label.text = "Загружаю список с сервера..."
		_client.request_models_action({"action": "list"})
	)
	nav_row.add_child(models_btn)

	# Панель быстрого управления сервером Kaggle
	var pwr_row := HBoxContainer.new()
	pwr_row.add_theme_constant_override("separation", 8)
	hbox.add_child(pwr_row)

	var start_btn := _make_primary_btn("▶ Запуск")
	start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_btn.custom_minimum_size = Vector2(0, 48)
	start_btn.add_theme_font_size_override("font_size", 21)
	start_btn.pressed.connect(_on_start_server_pressed)
	pwr_row.add_child(start_btn)

	var catch_btn := Button.new()
	catch_btn.text = "Поймать URL"
	catch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catch_btn.custom_minimum_size = Vector2(0, 48)
	catch_btn.add_theme_font_size_override("font_size", 20)
	catch_btn.pressed.connect(func():
		if _beacon_topic.is_empty():
			_status_label.text = "Укажите канал маячка ntfy.sh в ⚙ Настройках"
		else:
			_status_label.text = "Ищу свежую ссылку в маячке..."
			_client.fetch_beacon_url(_beacon_topic)
	)
	pwr_row.add_child(catch_btn)

	var off_btn := _make_danger_btn("■ Выкл")
	off_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	off_btn.custom_minimum_size = Vector2(0, 48)
	off_btn.add_theme_font_size_override("font_size", 21)
	off_btn.pressed.connect(func():
		_status_label.text = "Отправляю команду выключения сервера..."
		_client.send_power_action("shutdown")
	)
	pwr_row.add_child(off_btn)

	_chat_title_label = Label.new()
	_chat_title_label.text = "Чат: Новый чат"
	_chat_title_label.add_theme_font_size_override("font_size", 20)
	_chat_title_label.add_theme_color_override("font_color", TEXT_MUTED)
	_chat_title_label.clip_text = true
	col.add_child(_chat_title_label)

	# Лента сообщений
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)
	_chat_list = VBoxContainer.new()
	_chat_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_list.add_theme_constant_override("separation", 12)
	_scroll.add_child(_chat_list)

	# Статус и прогресс
	var prog := PanelContainer.new()
	prog.add_theme_stylebox_override("panel", _style_box(CARD_BG, 14, 14, 10, BORDER_SUBTLE))
	col.add_child(prog)
	var pcol := VBoxContainer.new()
	pcol.add_theme_constant_override("separation", 6)
	prog.add_child(pcol)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	pcol.add_child(srow)
	_status_label = Label.new()
	_status_label.text = "Готов к работе"
	_status_label.add_theme_font_size_override("font_size", 20)
	_status_label.add_theme_color_override("font_color", TEXT_MUTED)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	srow.add_child(_status_label)
	_stop_btn = _make_danger_btn("Стоп")
	_stop_btn.custom_minimum_size = Vector2(100, 44)
	_stop_btn.visible = false
	_stop_btn.pressed.connect(func():
		_client.cancel_current()
		_send_btn.disabled = false
		_stop_btn.visible = false
	)
	srow.add_child(_stop_btn)
	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0
	_progress_bar.max_value = 100
	_progress_bar.value = 0
	_progress_bar.custom_minimum_size = Vector2(0, 18)
	pcol.add_child(_progress_bar)

	# Выбор модели
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 10)
	col.add_child(mrow)
	var mlbl := Label.new()
	mlbl.text = "Модель:"
	mlbl.add_theme_font_size_override("font_size", 22)
	mlbl.add_theme_color_override("font_color", TEXT_MUTED)
	mrow.add_child(mlbl)
	_model_picker = OptionButton.new()
	_model_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_picker.custom_minimum_size = Vector2(0, 52)
	_model_picker.clip_text = true
	_model_picker.add_item("Авто (MASTER AI)")
	_model_picker.set_item_metadata(0, "auto")
	mrow.add_child(_model_picker)

	# Поле ввода
	var irow := HBoxContainer.new()
	irow.add_theme_constant_override("separation", 10)
	col.add_child(irow)
	_query_input = TextEdit.new()
	_query_input.placeholder_text = "Напишите сообщение или «Нарисуй...»"
	_query_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_query_input.custom_minimum_size = Vector2(0, 100)
	_query_input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	irow.add_child(_query_input)
	_send_btn = _make_primary_btn("Отпр.")
	_send_btn.custom_minimum_size = Vector2(126, 100)
	_send_btn.pressed.connect(_on_send)
	irow.add_child(_send_btn)

	_build_settings_modal()
	_build_chats_modal()
	_build_models_modal()
	_build_consent_modal()


func _build_settings_modal() -> void:
	var shell := _make_modal_shell(ACCENT, false)
	_settings_backdrop = shell["backdrop"]
	var c: VBoxContainer = shell["body"]

	var h := Label.new()
	h.text = "Настройки подключения"
	h.add_theme_font_size_override("font_size", 28)
	c.add_child(h)

	var l1 := Label.new()
	l1.text = "Режим работы:"
	l1.add_theme_font_size_override("font_size", 21)
	l1.add_theme_color_override("font_color", TEXT_MUTED)
	c.add_child(l1)

	_mode_select = OptionButton.new()
	_mode_select.custom_minimum_size = Vector2(0, 56)
	_mode_select.add_item("Живой сервер (Live URL)")
	_mode_select.add_item("Демо-режим (без Kaggle)")
	c.add_child(_mode_select)

	var l2 := Label.new()
	l2.text = "Ссылка Gradio Live:"
	l2.add_theme_font_size_override("font_size", 21)
	l2.add_theme_color_override("font_color", TEXT_MUTED)
	c.add_child(l2)

	_live_url_edit = LineEdit.new()
	_live_url_edit.custom_minimum_size = Vector2(0, 56)
	_live_url_edit.placeholder_text = "https://xxxx.gradio.live"
	c.add_child(_live_url_edit)

	var l3 := Label.new()
	l3.text = "Канал маячка ntfy.sh (авто-ссылка):"
	l3.add_theme_font_size_override("font_size", 20)
	l3.add_theme_color_override("font_color", TEXT_MUTED)
	c.add_child(l3)
	_beacon_edit = LineEdit.new()
	_beacon_edit.custom_minimum_size = Vector2(0, 54)
	_beacon_edit.placeholder_text = "например: my-uai-secret-7391"
	c.add_child(_beacon_edit)

	var l4 := Label.new()
	l4.text = "Ссылка на ваш ноутбук Kaggle:"
	l4.add_theme_font_size_override("font_size", 20)
	l4.add_theme_color_override("font_color", TEXT_MUTED)
	c.add_child(l4)
	_notebook_url_edit = LineEdit.new()
	_notebook_url_edit.custom_minimum_size = Vector2(0, 54)
	_notebook_url_edit.placeholder_text = "https://www.kaggle.com/code/ЛОГИН/ИМЯ/edit"
	c.add_child(_notebook_url_edit)

	_autoping_check = CheckBox.new()
	_autoping_check.text = "Авто-пинг (не давать Kaggle уснуть)"
	_autoping_check.button_pressed = true
	_autoping_check.add_theme_font_size_override("font_size", 21)
	c.add_child(_autoping_check)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	c.add_child(row)
	var save_btn := _make_primary_btn("Сохранить")
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.pressed.connect(_on_save_settings)
	row.add_child(save_btn)
	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 58)
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.pressed.connect(func(): _settings_backdrop.visible = false)
	row.add_child(close_btn)


func _build_chats_modal() -> void:
	var shell := _make_modal_shell(ACCENT, true)
	_chats_backdrop = shell["backdrop"]
	var c: VBoxContainer = shell["body"]

	var h := Label.new()
	h.text = "Чаты и память контекста"
	h.add_theme_font_size_override("font_size", 28)
	c.add_child(h)

	_chats_mem_label = Label.new()
	_chats_mem_label.text = "Занято памятью: 0.00 МБ"
	_chats_mem_label.add_theme_font_size_override("font_size", 20)
	_chats_mem_label.add_theme_color_override("font_color", TEXT_MUTED)
	c.add_child(_chats_mem_label)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	c.add_child(sc)
	_chats_list_box = VBoxContainer.new()
	_chats_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chats_list_box.add_theme_constant_override("separation", 10)
	sc.add_child(_chats_list_box)

	var top_btns := HBoxContainer.new()
	top_btns.add_theme_constant_override("separation", 10)
	c.add_child(top_btns)
	var add_btn := _make_primary_btn("+ Новый чат")
	add_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_btn.pressed.connect(func():
		_create_new_chat()
		_chats_backdrop.visible = false
	)
	top_btns.add_child(add_btn)
	var clear_btn := _make_danger_btn("Удалить все")
	clear_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_btn.pressed.connect(func():
		_chats_store = {"active_chat_id": "", "chats": []}
		_ensure_active_chat()
		_save_chats()
		_render_active_chat()
		_refresh_chats_modal()
	)
	top_btns.add_child(clear_btn)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 56)
	close_btn.pressed.connect(func(): _chats_backdrop.visible = false)
	c.add_child(close_btn)


func _build_models_modal() -> void:
	var shell := _make_modal_shell(ACCENT, true)
	_models_backdrop = shell["backdrop"]
	var c: VBoxContainer = shell["body"]

	var h := Label.new()
	h.text = "Модели на сервере"
	h.add_theme_font_size_override("font_size", 28)
	c.add_child(h)

	_models_disk_label = Label.new()
	_models_disk_label.text = "Свободно на диске: ..."
	_models_disk_label.add_theme_font_size_override("font_size", 21)
	_models_disk_label.add_theme_color_override("font_color", ACCENT)
	c.add_child(_models_disk_label)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	c.add_child(sc)
	_models_list = VBoxContainer.new()
	_models_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_models_list.add_theme_constant_override("separation", 10)
	sc.add_child(_models_list)

	var dl_lbl := Label.new()
	dl_lbl.text = "Hugging Face (safetensors или GGUF, автоподбор кванта):"
	dl_lbl.add_theme_font_size_override("font_size", 20)
	dl_lbl.add_theme_color_override("font_color", TEXT_MUTED)
	c.add_child(dl_lbl)

	_hf_url_edit = LineEdit.new()
	_hf_url_edit.custom_minimum_size = Vector2(0, 56)
	_hf_url_edit.placeholder_text = "owner/repo или ссылка HF"
	c.add_child(_hf_url_edit)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 10)
	c.add_child(add_row)
	_hf_task_select = OptionButton.new()
	_hf_task_select.custom_minimum_size = Vector2(140, 56)
	for t in ["auto", "text", "code", "image", "video", "audio"]:
		_hf_task_select.add_item(t)
	add_row.add_child(_hf_task_select)
	var dl_btn := _make_primary_btn("Скачать")
	dl_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dl_btn.pressed.connect(func():
		_models_status_label.text = "Проверяю размер и скачиваю..."
		_client.request_models_action({
			"action": "download",
			"url_or_id": _hf_url_edit.text.strip_edges(),
			"task": _hf_task_select.get_item_text(_hf_task_select.selected),
		})
	)
	add_row.add_child(dl_btn)

	_models_status_label = Label.new()
	_models_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_models_status_label.add_theme_font_size_override("font_size", 20)
	_models_status_label.add_theme_color_override("font_color", TEXT_MUTED)
	c.add_child(_models_status_label)

	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 10)
	c.add_child(brow)
	var ref_btn := Button.new()
	ref_btn.text = "Обновить"
	ref_btn.custom_minimum_size = Vector2(0, 56)
	ref_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ref_btn.pressed.connect(func(): _client.request_models_action({"action": "list"}))
	brow.add_child(ref_btn)
	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(0, 56)
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.pressed.connect(func(): _models_backdrop.visible = false)
	brow.add_child(close_btn)


func _build_consent_modal() -> void:
	var shell := _make_modal_shell(Color(0.98, 0.75, 0.14), false)
	_consent_backdrop = shell["backdrop"]
	var c: VBoxContainer = shell["body"]

	var h := Label.new()
	h.text = "Подтвердите замену модели"
	h.add_theme_font_size_override("font_size", 26)
	c.add_child(h)

	_consent_text = Label.new()
	_consent_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_consent_text.add_theme_font_size_override("font_size", 22)
	c.add_child(_consent_text)

	_consent_options = OptionButton.new()
	_consent_options.custom_minimum_size = Vector2(0, 56)
	c.add_child(_consent_options)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	c.add_child(row)
	var ok_btn := _make_primary_btn("Заменить")
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.pressed.connect(func():
		_consent_backdrop.visible = false
		var idx := _consent_options.selected
		if idx >= 0 and idx < _pending_alts.size():
			var retry := _pending_task.duplicate(true)
			retry["approved_model_id"] = str(_pending_alts[idx].get("model_id", ""))
			retry["allow_substitution"] = true
			_send_btn.disabled = true
			_stop_btn.visible = true
			_client.submit_task(retry)
	)
	row.add_child(ok_btn)
	var no_btn := Button.new()
	no_btn.text = "Отменить"
	no_btn.custom_minimum_size = Vector2(0, 58)
	no_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no_btn.pressed.connect(func(): _consent_backdrop.visible = false)
	row.add_child(no_btn)


# ---------- Управление чатами и памятью ----------

func _load_chats() -> void:
	if FileAccess.file_exists(CHATS_PATH):
		var f := FileAccess.open(CHATS_PATH, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(parsed) == TYPE_DICTIONARY and parsed.has("chats"):
			_chats_store = parsed
	_ensure_active_chat()


func _save_chats() -> void:
	var f := FileAccess.open(CHATS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_chats_store))
		f.close()


func _ensure_active_chat() -> void:
	var chats: Array = _chats_store.get("chats", [])
	if chats.is_empty():
		var cid := "chat-%d" % int(Time.get_unix_time_from_system())
		chats.append({
			"id": cid,
			"title": "Новый чат",
			"updated_at": int(Time.get_unix_time_from_system()),
			"messages": [],
		})
		_chats_store["chats"] = chats
		_chats_store["active_chat_id"] = cid
		_save_chats()
		return
	var aid := str(_chats_store.get("active_chat_id", ""))
	for ch in chats:
		if str(ch.get("id", "")) == aid:
			return
	_chats_store["active_chat_id"] = str(chats[0].get("id", ""))


func _get_active_chat() -> Dictionary:
	_ensure_active_chat()
	var aid := str(_chats_store.get("active_chat_id", ""))
	for ch in _chats_store.get("chats", []):
		if str(ch.get("id", "")) == aid:
			return ch
	return _chats_store["chats"][0]


func _create_new_chat() -> void:
	var chats: Array = _chats_store.get("chats", [])
	var cid := "chat-%d-%d" % [int(Time.get_unix_time_from_system()), chats.size() + 1]
	chats.push_front({
		"id": cid,
		"title": "Новый чат",
		"updated_at": int(Time.get_unix_time_from_system()),
		"messages": [],
	})
	_chats_store["chats"] = chats
	_chats_store["active_chat_id"] = cid
	_save_chats()
	_render_active_chat()


func _delete_chat(chat_id: String) -> void:
	var chats: Array = _chats_store.get("chats", [])
	var next_chats: Array = []
	for ch in chats:
		if str(ch.get("id", "")) != chat_id:
			next_chats.append(ch)
	_chats_store["chats"] = next_chats
	if str(_chats_store.get("active_chat_id", "")) == chat_id:
		_chats_store["active_chat_id"] = ""
	_ensure_active_chat()
	_save_chats()
	_render_active_chat()
	_refresh_chats_modal()


func _get_chats_memory_mb() -> float:
	if not FileAccess.file_exists(CHATS_PATH):
		return 0.0
	var f := FileAccess.open(CHATS_PATH, FileAccess.READ)
	var sz := float(f.get_length())
	f.close()
	return sz / (1024.0 * 1024.0)


func _refresh_chats_modal() -> void:
	_chats_mem_label.text = "Занято памятью чатов: %.2f МБ (%d шт.)" % [_get_chats_memory_mb(), _chats_store.get("chats", []).size()]
	for child in _chats_list_box.get_children():
		child.queue_free()
	var aid := str(_chats_store.get("active_chat_id", ""))
	for ch in _chats_store.get("chats", []):
		var cid := str(ch.get("id", ""))
		var title := str(ch.get("title", "Чат"))
		var msgs: Array = ch.get("messages", [])
		var is_active := cid == aid

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style_box(SURFACE_BG, 14, 12, 10, ACCENT if is_active else BORDER_SUBTLE, 2 if is_active else 1))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var open_btn := Button.new()
		open_btn.text = "%s (%d сообщ.)" % [title, msgs.size()]
		open_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		open_btn.clip_text = true
		open_btn.custom_minimum_size = Vector2(0, 52)
		open_btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		open_btn.pressed.connect(func():
			_chats_store["active_chat_id"] = cid
			_save_chats()
			_render_active_chat()
			_chats_backdrop.visible = false
		)
		row.add_child(open_btn)

		var del_btn := _make_danger_btn("Удалить")
		del_btn.custom_minimum_size = Vector2(126, 48)
		del_btn.pressed.connect(func(): _delete_chat(cid))
		row.add_child(del_btn)

		_chats_list_box.add_child(card)


func _render_active_chat() -> void:
	for child in _chat_list.get_children():
		child.queue_free()
	var ch := _get_active_chat()
	var msgs: Array = ch.get("messages", [])
	_chat_title_label.text = "Чат: %s  (%d сообщ.)" % [str(ch.get("title", "Новый чат")), msgs.size()]

	if msgs.is_empty():
		_render_bubble("assistant", "Привет! Этот чат запоминает контекст переписки. Чтобы очистить память — нажмите «Чаты» и удалите ненужные диалоги.", "Universal AI", PackedByteArray())
		return

	for m in msgs:
		var role := str(m.get("role", "assistant"))
		var text := str(m.get("text", ""))
		var model_name := str(m.get("model", ""))
		var b64 := str(m.get("image_b64", ""))
		var bytes := Marshalls.base64_to_raw(b64) if not b64.is_empty() else PackedByteArray()
		var atts: Array = m.get("attachments", [])
		_render_bubble(role, text, model_name, bytes, atts)
	_scroll_to_bottom()


func _build_context_history(max_msgs: int = 12) -> Array:
	var ch := _get_active_chat()
	var msgs: Array = ch.get("messages", [])
	var out: Array = []
	for m in msgs:
		var r := str(m.get("role", ""))
		var t := str(m.get("text", "")).strip_edges()
		if (r == "user" or r == "assistant") and not t.is_empty():
			out.append({"role": r, "content": t.left(1800)})
	if out.size() > max_msgs:
		out = out.slice(out.size() - max_msgs, out.size())
	return out


func _append_chat_message(role: String, text: String, model_name: String, img_bytes: PackedByteArray, attachments: Array = []) -> void:
	var ch := _get_active_chat()
	var msgs: Array = ch.get("messages", [])
	if role == "user" and str(ch.get("title", "Новый чат")) == "Новый чат":
		var short_t := text.replace("\n", " ").strip_edges()
		ch["title"] = short_t.left(30) + ("…" if short_t.length() > 30 else "")
	var entry := {
		"role": role,
		"text": text,
		"model": model_name,
		"image_b64": Marshalls.raw_to_base64(img_bytes) if img_bytes.size() > 0 else "",
		"attachments": attachments,
	}
	msgs.append(entry)
	ch["messages"] = msgs
	ch["updated_at"] = int(Time.get_unix_time_from_system())
	_save_chats()
	_chat_title_label.text = "Чат: %s  (%d сообщ.)" % [str(ch.get("title", "Новый чат")), msgs.size()]
	_render_bubble(role, text, model_name, img_bytes, attachments)
	_scroll_to_bottom()


func _save_attachment_to_device(orig_name: String, kind: String, data_bytes: PackedByteArray) -> String:
	if data_bytes.is_empty():
		_status_label.text = "Файл пуст или слишком большой для скачивания."
		return ""
	var target_dir := ""
	if kind == "image":
		target_dir = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if target_dir.is_empty():
		target_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if target_dir.is_empty():
		target_dir = "user://downloads"
	DirAccess.make_dir_recursive_absolute(target_dir)
	var safe_name := orig_name.get_file().strip_edges()
	if safe_name.is_empty():
		safe_name = "file.bin"
	var stamp := str(int(Time.get_unix_time_from_system()))
	var full_path := target_dir.path_join("UniversalAI_%s_%s" % [stamp, safe_name])
	var f := FileAccess.open(full_path, FileAccess.WRITE)
	if f == null:
		var fallback_dir := "user://downloads"
		DirAccess.make_dir_recursive_absolute(fallback_dir)
		full_path = fallback_dir.path_join("UniversalAI_%s_%s" % [stamp, safe_name])
		f = FileAccess.open(full_path, FileAccess.WRITE)
	if f == null:
		_status_label.text = "Не удалось сохранить файл."
		return ""
	f.store_buffer(data_bytes)
	f.close()
	_status_label.text = "Сохранено: " + full_path.get_file()
	return full_path


func _render_bubble(role: String, text: String, model_name: String, img_bytes: PackedByteArray, attachments: Array = []) -> void:
	var is_user := role == "user"
	var wrap := HBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	if is_user:
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(44, 0)
		wrap.add_child(spacer)

	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bubble_col := USER_BUBBLE if is_user else AI_BUBBLE
	var border := Color(0.38, 0.65, 0.98, 0.45) if is_user else BORDER_SUBTLE
	p.add_theme_stylebox_override("panel", _style_box(bubble_col, 18, 14, 12, border))
	wrap.add_child(p)

	if not is_user:
		var spacer_r := Control.new()
		spacer_r.custom_minimum_size = Vector2(36, 0)
		wrap.add_child(spacer_r)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)

	# Верхняя строка пузыря: имя модели/отправителя + кнопка «Копировать» всё
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	var tag := Label.new()
	tag.text = "Вы" if is_user else (model_name if not model_name.is_empty() else "Universal AI")
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag.add_theme_font_size_override("font_size", 18)
	tag.add_theme_color_override("font_color", Color(0.82, 0.91, 1.0) if is_user else ACCENT)
	head.add_child(tag)

	var copy_btn := Button.new()
	copy_btn.text = "Копировать"
	copy_btn.custom_minimum_size = Vector2(0, 38)
	copy_btn.add_theme_font_size_override("font_size", 17)
	copy_btn.add_theme_stylebox_override("normal", _style_box(Color(1, 1, 1, 0.10), 10, 10, 4))
	copy_btn.add_theme_stylebox_override("hover", _style_box(Color(1, 1, 1, 0.20), 10, 10, 4))
	copy_btn.pressed.connect(func():
		DisplayServer.clipboard_set(text)
		copy_btn.text = "Скопировано!"
		_status_label.text = "Текст скопирован в буфер обмена"
	)
	head.add_child(copy_btn)

	# Выделяемый read-only TextEdit — можно копировать любую часть текста!
	var msg_box := TextEdit.new()
	msg_box.text = text
	msg_box.editable = false
	msg_box.selecting_enabled = true
	msg_box.context_menu_enabled = true
	msg_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	msg_box.scroll_fit_content_height = true
	msg_box.scroll_past_end_of_file = false
	msg_box.highlight_current_line = false
	msg_box.add_theme_font_size_override("font_size", 24)
	msg_box.add_theme_color_override("font_color", TEXT_MAIN)
	msg_box.add_theme_color_override("font_readonly_color", TEXT_MAIN)
	msg_box.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	msg_box.add_theme_stylebox_override("read_only", StyleBoxEmpty.new())
	msg_box.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	v.add_child(msg_box)

	# Фото-превью + кнопка «Сохранить фото»
	if img_bytes.size() > 0:
		var img := Image.new()
		if img.load_png_from_buffer(img_bytes) == OK:
			var r := TextureRect.new()
			r.texture = ImageTexture.create_from_image(img)
			r.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
			r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			r.custom_minimum_size = Vector2(0, 300)
			v.add_child(r)
		var save_img_btn := _make_primary_btn("Сохранить фото")
		save_img_btn.custom_minimum_size = Vector2(0, 48)
		save_img_btn.add_theme_font_size_override("font_size", 20)
		save_img_btn.pressed.connect(func():
			var saved := _save_attachment_to_device("image.png", "image", img_bytes)
			if not saved.is_empty():
				save_img_btn.text = "Сохранено ✓"
		)
		v.add_child(save_img_btn)

	# Остальные вложения: видео, аудио, файлы
	for att in attachments:
		if typeof(att) != TYPE_DICTIONARY:
			continue
		var fname := str(att.get("filename", "file.bin"))
		var kind := str(att.get("kind", "file"))
		if kind == "image" and img_bytes.size() > 0 and fname == "result.png":
			continue
		var b64 := str(att.get("data_base64", ""))
		var sz_kb := float(att.get("size_bytes", 0)) / 1024.0
		var kind_ru := "Видео" if kind == "video" else ("Аудио" if kind == "audio" else ("Фото" if kind == "image" else "Файл"))
		var att_row := HBoxContainer.new()
		att_row.add_theme_constant_override("separation", 8)
		var att_lbl := Label.new()
		att_lbl.text = "%s: %s (%.1f КБ)" % [kind_ru, fname, sz_kb]
		att_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		att_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		att_lbl.add_theme_font_size_override("font_size", 19)
		att_row.add_child(att_lbl)
		var dl_btn := _make_primary_btn("Скачать")
		dl_btn.custom_minimum_size = Vector2(130, 46)
		dl_btn.add_theme_font_size_override("font_size", 19)
		dl_btn.disabled = b64.is_empty()
		dl_btn.pressed.connect(func():
			var bytes := Marshalls.base64_to_raw(b64)
			var saved := _save_attachment_to_device(fname, kind, bytes)
			if not saved.is_empty():
				dl_btn.text = "Сохранено ✓"
		)
		att_row.add_child(dl_btn)
		v.add_child(att_row)

	_chat_list.add_child(wrap)


# ---------- Обработчики моделей и отправки ----------

func _on_models_updated(payload: Dictionary) -> void:
	_models_status_label.text = str(payload.get("message", ""))
	if payload.has("free_disk_gb"):
		_models_disk_label.text = "Свободно на диске: %.2f ГБ" % float(payload.get("free_disk_gb", 0.0))

	for child in _models_list.get_children():
		child.queue_free()
	var cached: Array = payload.get("cached_models", [])
	if cached.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "На сервере пока нет скачанных моделей."
		empty_lbl.add_theme_font_size_override("font_size", 22)
		empty_lbl.add_theme_color_override("font_color", TEXT_MUTED)
		_models_list.add_child(empty_lbl)
	else:
		for item in cached:
			var mid := str(item.get("model_id", ""))
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", _style_box(SURFACE_BG, 14, 12, 10, BORDER_SUBTLE))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			card.add_child(row)
			var lbl := Label.new()
			lbl.text = "%s\n%.2f ГБ • %s%s" % [
				mid,
				float(item.get("size_gb", 0.0)),
				str(item.get("task", "")),
				" • В VRAM" if bool(item.get("in_vram", false)) else "",
			]
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.add_theme_font_size_override("font_size", 20)
			row.add_child(lbl)
			var del_btn := _make_danger_btn("Удалить")
			del_btn.custom_minimum_size = Vector2(126, 48)
			del_btn.pressed.connect(func():
				_models_status_label.text = "Удаляю %s..." % mid
				_client.request_models_action({"action": "delete", "model_id": mid})
			)
			row.add_child(del_btn)
			_models_list.add_child(card)

	var selectable: Array = payload.get("selectable_models", [])
	if not selectable.is_empty():
		var prev_id := str(_model_picker.get_item_metadata(_model_picker.selected)) if _model_picker.selected >= 0 else "auto"
		_model_picker.clear()
		_model_picker.add_item("Авто (MASTER AI)")
		_model_picker.set_item_metadata(0, "auto")
		var restore_idx := 0
		for s in selectable:
			var sid := str(s.get("model_id", ""))
			var mark := " [скачана]" if bool(s.get("downloaded", false)) else ""
			_model_picker.add_item("%s (%s)%s" % [str(s.get("display_name", sid)), str(s.get("task", "")), mark])
			var new_idx := _model_picker.item_count - 1
			_model_picker.set_item_metadata(new_idx, sid)
			if sid == prev_id:
				restore_idx = new_idx
		_model_picker.selected = restore_idx


func _on_send() -> void:
	var q := _query_input.text.strip_edges()
	if q.is_empty() or _client.is_busy():
		return
	var history := _build_context_history(12)
	_append_chat_message("user", q, "", PackedByteArray())
	_query_input.text = ""
	_send_btn.disabled = true
	_stop_btn.visible = true
	var sel_id := str(_model_picker.get_item_metadata(_model_picker.selected)) if _model_picker.selected >= 0 else "auto"
	var cfg := {
		"task_id": "req-%d" % int(Time.get_unix_time_from_system()),
		"query": q,
		"history": history,
		"selected_model_id": sel_id,
		"allow_substitution": false,
		"approved_model_id": null,
	}
	_pending_task = cfg
	_client.submit_task(cfg)


func _on_progress(pct: int, txt: String) -> void:
	_progress_bar.value = pct
	_status_label.text = txt


func _on_completed(res: Dictionary, img_bytes: PackedByteArray) -> void:
	_send_btn.disabled = false
	_stop_btn.visible = false
	var model_used := str(res.get("model_used", "Universal AI"))
	var atts: Array = res.get("attachments", [])
	_append_chat_message("assistant", str(res.get("answer", "")), model_used, img_bytes, atts)
	_status_label.text = "Готово!"


func _on_consent(res: Dictionary) -> void:
	_send_btn.disabled = false
	_stop_btn.visible = false
	_pending_alts = res.get("alternatives", [])
	_consent_text.text = "Модель %s недоступна. Выберите замену:" % str(res.get("preferred_model", ""))
	_consent_options.clear()
	for a in _pending_alts:
		_consent_options.add_item("%s (%s)" % [str(a.get("display_name", "")), str(a.get("model_id", ""))])
	_consent_backdrop.visible = true


func _on_failed(err: String) -> void:
	_send_btn.disabled = false
	_stop_btn.visible = false
	_status_label.text = "Ошибка"
	_progress_bar.value = 0
	_append_chat_message("assistant", "Ошибка: " + err, "Система", PackedByteArray())


func _scroll_to_bottom() -> void:
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _on_start_server_pressed() -> void:
	if not _notebook_url.is_empty():
		OS.shell_open(_notebook_url)
		_status_label.text = "Открыл Kaggle. Нажмите Run All — жду ссылку..."
	else:
		_status_label.text = "Укажите ссылку на ноутбук Kaggle в ⚙ Настройках."
	if not _beacon_topic.is_empty():
		_beacon_polls_left = 30
		_beacon_poll_timer.start()
		_client.fetch_beacon_url(_beacon_topic)


func _on_beacon_poll_tick() -> void:
	_beacon_polls_left -= 1
	if _beacon_polls_left <= 0 or _beacon_topic.is_empty():
		_beacon_poll_timer.stop()
		return
	_client.fetch_beacon_url(_beacon_topic)


func _on_beacon_url_found(found_url: String) -> void:
	_beacon_poll_timer.stop()
	if found_url == _live_url_edit.text.strip_edges() and _mode_select.selected == 0:
		_status_label.text = "Live URL актуален!"
		return
	_live_url_edit.text = found_url
	_mode_select.selected = 0
	_on_save_settings()
	_status_label.text = "Новый Live URL пойман автоматически!"


func _on_heartbeat_tick() -> void:
	if _auto_ping_enabled and _client.mode == "live" and not _client.live_url.is_empty() and not _client.is_busy():
		_client.send_power_action("ping")


func _on_power_updated(payload: Dictionary) -> void:
	var st := str(payload.get("status", ""))
	if st == "shutting_down":
		_status_label.text = "Сервер выключен! Квота GPU остановлена."
		_mode_badge.text = "● Сервер выключен"
		_mode_badge.add_theme_color_override("font_color", DANGER)
	elif st == "alive":
		var gb := float(payload.get("free_disk_gb", 0.0))
		_mode_badge.text = "● Онлайн (свободно %.1f ГБ)" % gb
		_mode_badge.add_theme_color_override("font_color", SUCCESS)
	elif payload.has("message"):
		_status_label.text = str(payload.get("message", ""))


func _on_save_settings() -> void:
	var m := "live" if _mode_select.selected == 0 else "demo"
	var cfg := {
		"mode": m,
		"live_url": _live_url_edit.text.strip_edges(),
		"beacon_topic": _beacon_edit.text.strip_edges(),
		"notebook_url": _notebook_url_edit.text.strip_edges(),
		"auto_ping": _autoping_check.button_pressed,
	}
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(cfg))
		f.close()
	_apply_settings(cfg)
	_settings_backdrop.visible = false
	if m == "live":
		_client.request_models_action({"action": "list"})


func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		_apply_settings({"mode": "demo", "live_url": ""})
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) == TYPE_DICTIONARY:
		_apply_settings(data)


func _apply_settings(cfg: Dictionary) -> void:
	var m := str(cfg.get("mode", "demo"))
	_mode_select.selected = 0 if m == "live" else 1
	_live_url_edit.text = str(cfg.get("live_url", ""))
	_beacon_topic = str(cfg.get("beacon_topic", ""))
	_beacon_edit.text = _beacon_topic
	_notebook_url = str(cfg.get("notebook_url", ""))
	_notebook_url_edit.text = _notebook_url
	_auto_ping_enabled = bool(cfg.get("auto_ping", true))
	_autoping_check.button_pressed = _auto_ping_enabled
	_client.configure(m, _live_url_edit.text)
	if m == "live":
		_mode_badge.text = "● Живой сервер подключён"
		_mode_badge.add_theme_color_override("font_color", SUCCESS)
	else:
		_mode_badge.text = "● Демо-режим (нажмите ⚙)"
		_mode_badge.add_theme_color_override("font_color", ACCENT)
