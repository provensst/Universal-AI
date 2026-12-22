extends Control

const SETTINGS_PATH := "user://settings.json"
const BG_DARK := Color(0.05, 0.08, 0.14)
const CARD_BG := Color(0.10, 0.14, 0.22)
const USER_BUBBLE := Color(0.14, 0.34, 0.58)
const AI_BUBBLE := Color(0.11, 0.16, 0.25)
const ACCENT := Color(0.22, 0.74, 0.97)
const TEXT_MAIN := Color(0.95, 0.97, 1.0)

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

var _settings_overlay: PanelContainer
var _mode_select: OptionButton
var _live_url_edit: LineEdit

var _models_overlay: PanelContainer
var _models_disk_label: Label
var _models_list: VBoxContainer
var _hf_url_edit: LineEdit
var _hf_task_select: OptionButton
var _models_status_label: Label

var _consent_overlay: PanelContainer
var _consent_text: Label
var _consent_options: OptionButton
var _pending_task: Dictionary = {}
var _pending_alts: Array = []


func _ready() -> void:
	_client = KaggleClient.new()
	add_child(_client)
	_client.progress_changed.connect(_on_progress)
	_client.task_completed.connect(_on_completed)
	_client.task_consent_required.connect(_on_consent)
	_client.task_failed.connect(_on_failed)
	_client.models_updated.connect(_on_models_updated)
	_build_ui()
	_load_settings()
	_add_ai_message("Привет! Выберите модель в списке ниже (или оставьте «Авто — MASTER AI»). Нажмите «Модели», чтобы посмотреть скачанные модели, удалить лишние или скачать любую модель по ссылке Hugging Face.", PackedByteArray())


func _style_box(color: Color, radius: int = 16, pad: int = 14, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	if border.a > 0.0:
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_top = 1
		sb.border_width_bottom = 1
		sb.border_color = border
	return sb


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = BG_DARK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _style_box(CARD_BG, 16, 12, Color(0.22, 0.74, 0.97, 0.25)))
	col.add_child(header)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	header.add_child(hrow)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(title_col)
	var title := Label.new()
	title.text = "Universal AI"
	title.add_theme_font_size_override("font_size", 26)
	title_col.add_child(title)
	_mode_badge = Label.new()
	_mode_badge.add_theme_font_size_override("font_size", 14)
	_mode_badge.add_theme_color_override("font_color", ACCENT)
	title_col.add_child(_mode_badge)

	var models_btn := Button.new()
	models_btn.text = "Модели"
	models_btn.pressed.connect(func():
		_models_overlay.visible = true
		_client.request_models_action({"action": "list"})
	)
	hrow.add_child(models_btn)

	var settings_btn := Button.new()
	settings_btn.text = "⚙"
	settings_btn.pressed.connect(func(): _settings_overlay.visible = true)
	hrow.add_child(settings_btn)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_scroll)
	_chat_list = VBoxContainer.new()
	_chat_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_list.add_theme_constant_override("separation", 10)
	_scroll.add_child(_chat_list)

	var prog := PanelContainer.new()
	prog.add_theme_stylebox_override("panel", _style_box(CARD_BG, 12, 10))
	col.add_child(prog)
	var pcol := VBoxContainer.new()
	prog.add_child(pcol)
	var srow := HBoxContainer.new()
	pcol.add_child(srow)
	_status_label = Label.new()
	_status_label.text = "Готов к работе"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srow.add_child(_status_label)
	_stop_btn = Button.new()
	_stop_btn.text = "Стоп"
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
	pcol.add_child(_progress_bar)

	_model_picker = OptionButton.new()
	_model_picker.add_item("Авто (MASTER AI)")
	_model_picker.set_item_metadata(0, "auto")
	col.add_child(_model_picker)

	var irow := HBoxContainer.new()
	irow.add_theme_constant_override("separation", 8)
	col.add_child(irow)
	_query_input = TextEdit.new()
	_query_input.placeholder_text = "Например: «Нарисуй кота в космосе» или «Объясни...»"
	_query_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_query_input.custom_minimum_size = Vector2(0, 84)
	_query_input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	irow.add_child(_query_input)
	_send_btn = Button.new()
	_send_btn.text = "Отправить"
	_send_btn.custom_minimum_size = Vector2(130, 84)
	_send_btn.pressed.connect(_on_send)
	irow.add_child(_send_btn)

	_build_settings_modal()
	_build_models_modal()
	_build_consent_modal()


func _build_settings_modal() -> void:
	_settings_overlay = PanelContainer.new()
	_settings_overlay.visible = false
	_settings_overlay.set_anchors_preset(Control.PRESET_CENTER)
	_settings_overlay.custom_minimum_size = Vector2(620, 0)
	_settings_overlay.add_theme_stylebox_override("panel", _style_box(CARD_BG, 18, 20, ACCENT))
	add_child(_settings_overlay)
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", 10)
	_settings_overlay.add_child(c)
	var h := Label.new()
	h.text = "Настройки подключения"
	h.add_theme_font_size_override("font_size", 22)
	c.add_child(h)
	_mode_select = OptionButton.new()
	_mode_select.add_item("Живой сервер (Live URL)")
	_mode_select.add_item("Демо-режим (тест без Kaggle)")
	c.add_child(_mode_select)
	_live_url_edit = LineEdit.new()
	_live_url_edit.placeholder_text = "https://xxxx.gradio.live"
	c.add_child(_live_url_edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	c.add_child(row)
	var save_btn := Button.new()
	save_btn.text = "Сохранить"
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.pressed.connect(_on_save_settings)
	row.add_child(save_btn)
	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.pressed.connect(func(): _settings_overlay.visible = false)
	row.add_child(close_btn)


func _build_models_modal() -> void:
	_models_overlay = PanelContainer.new()
	_models_overlay.visible = false
	_models_overlay.set_anchors_preset(Control.PRESET_CENTER)
	_models_overlay.custom_minimum_size = Vector2(650, 560)
	_models_overlay.add_theme_stylebox_override("panel", _style_box(CARD_BG, 18, 18, ACCENT))
	add_child(_models_overlay)
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", 10)
	_models_overlay.add_child(c)

	var h := Label.new()
	h.text = "Модели на сервере (Hugging Face)"
	h.add_theme_font_size_override("font_size", 22)
	c.add_child(h)
	_models_disk_label = Label.new()
	_models_disk_label.text = "Свободно на диске: ..."
	c.add_child(_models_disk_label)

	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 220)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.add_child(sc)
	_models_list = VBoxContainer.new()
	_models_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_models_list.add_theme_constant_override("separation", 8)
	sc.add_child(_models_list)

	_hf_url_edit = LineEdit.new()
	_hf_url_edit.placeholder_text = "Вставьте ссылку Hugging Face или owner/repo"
	c.add_child(_hf_url_edit)
	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	c.add_child(add_row)
	_hf_task_select = OptionButton.new()
	for t in ["auto", "text", "code", "image", "video", "audio"]:
		_hf_task_select.add_item(t)
	add_row.add_child(_hf_task_select)
	var dl_btn := Button.new()
	dl_btn.text = "Скачать модель"
	dl_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dl_btn.pressed.connect(func():
		_models_status_label.text = "Скачиваю модель с Hugging Face..."
		_client.request_models_action({
			"action": "download",
			"url_or_id": _hf_url_edit.text.strip_edges(),
			"task": _hf_task_select.get_item_text(_hf_task_select.selected),
		})
	)
	add_row.add_child(dl_btn)

	_models_status_label = Label.new()
	_models_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.add_child(_models_status_label)

	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	c.add_child(brow)
	var ref_btn := Button.new()
	ref_btn.text = "Обновить"
	ref_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ref_btn.pressed.connect(func(): _client.request_models_action({"action": "list"}))
	brow.add_child(ref_btn)
	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.pressed.connect(func(): _models_overlay.visible = false)
	brow.add_child(close_btn)


func _build_consent_modal() -> void:
	_consent_overlay = PanelContainer.new()
	_consent_overlay.visible = false
	_consent_overlay.set_anchors_preset(Control.PRESET_CENTER)
	_consent_overlay.custom_minimum_size = Vector2(620, 0)
	_consent_overlay.add_theme_stylebox_override("panel", _style_box(CARD_BG, 18, 20, Color(0.98, 0.75, 0.14)))
	add_child(_consent_overlay)
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", 12)
	_consent_overlay.add_child(c)
	_consent_text = Label.new()
	_consent_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.add_child(_consent_text)
	_consent_options = OptionButton.new()
	c.add_child(_consent_options)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	c.add_child(row)
	var ok_btn := Button.new()
	ok_btn.text = "Разрешить замену"
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.pressed.connect(func():
		_consent_overlay.visible = false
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
	no_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no_btn.pressed.connect(func(): _consent_overlay.visible = false)
	row.add_child(no_btn)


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
		_models_list.add_child(empty_lbl)
	else:
		for item in cached:
			var mid := str(item.get("model_id", ""))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var lbl := Label.new()
			lbl.text = "%s  (%.2f ГБ, %s%s)" % [mid, float(item.get("size_gb", 0.0)), str(item.get("task", "")), ", В VRAM" if bool(item.get("in_vram", false)) else ""]
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(lbl)
			var del_btn := Button.new()
			del_btn.text = "Удалить"
			del_btn.pressed.connect(func():
				_models_status_label.text = "Удаляю %s..." % mid
				_client.request_models_action({"action": "delete", "model_id": mid})
			)
			row.add_child(del_btn)
			_models_list.add_child(row)

	var selectable: Array = payload.get("selectable_models", [])
	if not selectable.is_empty():
		var prev_id := str(_model_picker.get_item_metadata(_model_picker.selected)) if _model_picker.selected >= 0 else "auto"
		_model_picker.clear()
		_model_picker.add_item("Авто (MASTER AI)")
		_model_picker.set_item_metadata(0, "auto")
		var restore_idx := 0
		for s in selectable:
			var sid := str(s.get("model_id", ""))
			var mark := " [на сервере]" if bool(s.get("downloaded", false)) else ""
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
	_add_user_message(q)
	_query_input.text = ""
	_send_btn.disabled = true
	_stop_btn.visible = true
	var sel_id := str(_model_picker.get_item_metadata(_model_picker.selected)) if _model_picker.selected >= 0 else "auto"
	var cfg := {
		"task_id": "req-%d" % int(Time.get_unix_time_from_system()),
		"query": q,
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
	var header := "Модель: %s\n\n" % str(res.get("model_used", "")) if res.has("model_used") else ""
	_add_ai_message(header + str(res.get("answer", "")), img_bytes)
	_status_label.text = "Готово!"


func _on_consent(res: Dictionary) -> void:
	_send_btn.disabled = false
	_stop_btn.visible = false
	_pending_alts = res.get("alternatives", [])
	_consent_text.text = "Модель %s недоступна. Выберите замену:" % str(res.get("preferred_model", ""))
	_consent_options.clear()
	for a in _pending_alts:
		_consent_options.add_item("%s (%s)" % [str(a.get("display_name", "")), str(a.get("model_id", ""))])
	_consent_overlay.visible = true


func _on_failed(err: String) -> void:
	_send_btn.disabled = false
	_stop_btn.visible = false
	_status_label.text = "Ошибка"
	_progress_bar.value = 0
	_add_ai_message("Ошибка: " + err, PackedByteArray())


func _add_user_message(text: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style_box(USER_BUBBLE, 14, 12))
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", TEXT_MAIN)
	p.add_child(l)
	_chat_list.add_child(p)
	_scroll_to_bottom()


func _add_ai_message(text: String, img_bytes: PackedByteArray) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style_box(AI_BUBBLE, 14, 12, Color(0.22, 0.74, 0.97, 0.25)))
	var c := VBoxContainer.new()
	p.add_child(c)
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", TEXT_MAIN)
	c.add_child(l)
	if img_bytes.size() > 0:
		var img := Image.new()
		if img.load_png_from_buffer(img_bytes) == OK:
			var r := TextureRect.new()
			r.texture = ImageTexture.create_from_image(img)
			r.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
			r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			r.custom_minimum_size = Vector2(0, 260)
			c.add_child(r)
	_chat_list.add_child(p)
	_scroll_to_bottom()


func _scroll_to_bottom() -> void:
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _on_save_settings() -> void:
	var m := "live" if _mode_select.selected == 0 else "demo"
	var cfg := {"mode": m, "live_url": _live_url_edit.text.strip_edges()}
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(cfg))
		f.close()
	_apply_settings(cfg)
	_settings_overlay.visible = false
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
	_client.configure(m, _live_url_edit.text)
	_mode_badge.text = "Живой сервер (Live URL)" if m == "live" else "Демо-режим (нажмите ⚙)"
