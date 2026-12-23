extends Node
class_name KaggleClient

signal progress_changed(percent: int, stage_text: String)
signal task_completed(result: Dictionary, image_bytes: PackedByteArray)
signal task_consent_required(result: Dictionary)
signal task_failed(error_message: String)
signal models_updated(payload: Dictionary)
signal power_updated(payload: Dictionary)
signal beacon_url_found(url: String)

var mode: String = "demo"
var live_url: String = ""

var _http_post: HTTPRequest
var _http_get: HTTPRequest
var _http_models_post: HTTPRequest
var _http_models_get: HTTPRequest
var _http_power_post: HTTPRequest
var _http_power_get: HTTPRequest
var _http_beacon: HTTPRequest
var _timer: Timer
var _is_busy: bool = false
var _demo_step: int = 0
var _current_task: Dictionary = {}


func _ready() -> void:
	_http_post = HTTPRequest.new()
	_http_get = HTTPRequest.new()
	_http_models_post = HTTPRequest.new()
	_http_models_get = HTTPRequest.new()
	_http_power_post = HTTPRequest.new()
	_http_power_get = HTTPRequest.new()
	_http_beacon = HTTPRequest.new()
	_timer = Timer.new()
	_timer.one_shot = true
	for n in [_http_post, _http_get, _http_models_post, _http_models_get, _http_power_post, _http_power_get, _http_beacon, _timer]:
		add_child(n)
	_http_post.request_completed.connect(_on_ask_post)
	_http_get.request_completed.connect(_on_ask_get)
	_http_models_post.request_completed.connect(_on_models_post)
	_http_models_get.request_completed.connect(_on_models_get)
	_http_power_post.request_completed.connect(_on_power_post)
	_http_power_get.request_completed.connect(_on_power_get)
	_http_beacon.request_completed.connect(_on_beacon_get)
	_timer.timeout.connect(_advance_demo)


func configure(p_mode: String, p_live_url: String) -> void:
	mode = p_mode
	live_url = p_live_url.strip_edges().trim_suffix("/")


func is_busy() -> bool:
	return _is_busy


func cancel_current() -> void:
	_timer.stop()
	for h in [_http_post, _http_get, _http_models_post, _http_models_get]:
		h.cancel_request()
	_is_busy = false
	progress_changed.emit(0, "Отменено")


func submit_task(task_cfg: Dictionary) -> void:
	if _is_busy:
		return
	_is_busy = true
	_current_task = task_cfg.duplicate(true)
	if mode == "demo":
		_demo_step = 0
		progress_changed.emit(20, "Демо: отправляю запрос... 20%")
		_timer.wait_time = 0.45
		_timer.start()
		return
	if live_url.is_empty():
		_is_busy = false
		task_failed.emit("Вставьте Live URL (https://xxxx.gradio.live) в ⚙ Настройках.")
		return
	progress_changed.emit(25, "Отправляю запрос на сервер... 25%")
	var payload := {"data": [JSON.stringify(_current_task)]}
	var err := _http_post.request(
		live_url + "/gradio_api/call/ask",
		PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if err != OK:
		_is_busy = false
		task_failed.emit("Ошибка соединения с Live URL (код %d)." % err)


func request_models_action(req: Dictionary) -> void:
	if mode == "demo":
		models_updated.emit({
			"ok": true,
			"message": "Демо-режим: показаны примеры моделей (подключите Live URL для реального списка).",
			"free_disk_gb": 19.5,
			"cached_models": [{"model_id": "Qwen/Qwen2.5-7B-Instruct", "size_gb": 14.2, "task": "text", "in_vram": true}],
			"selectable_models": [
				{"model_id": "Qwen/Qwen2.5-7B-Instruct", "display_name": "Qwen 2.5 7B Instruct", "task": "text", "downloaded": true},
				{"model_id": "stabilityai/sdxl-turbo", "display_name": "SDXL Turbo", "task": "image", "downloaded": false},
			],
		})
		return
	if live_url.is_empty():
		models_updated.emit({"ok": false, "message": "Сначала вставьте Live URL в ⚙ Настройках.", "cached_models": [], "selectable_models": []})
		return
	var payload := {"data": [JSON.stringify(req)]}
	_http_models_post.request(
		live_url + "/gradio_api/call/models",
		PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)


func _extract_sse_first_string(sse_text: String) -> String:
	var last_event := ""
	var out := ""
	for line in sse_text.split("\n"):
		var t := line.strip_edges()
		if t.begins_with("event:"):
			last_event = t.substr(6).strip_edges()
		elif t.begins_with("data:") and last_event != "error":
			var arr = JSON.parse_string(t.substr(5).strip_edges())
			if typeof(arr) == TYPE_ARRAY and arr.size() > 0:
				out = str(arr[0])
	return out


func _on_ask_post(result_code: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		_is_busy = false
		task_failed.emit("Live-сервер недоступен (HTTP %d)." % response_code)
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	var event_id := str(data.get("event_id", "")) if typeof(data) == TYPE_DICTIONARY else ""
	if event_id.is_empty():
		_is_busy = false
		task_failed.emit("Сервер не вернул event_id.")
		return
	progress_changed.emit(60, "Думаю... 60% (GPU / контекст чата)")
	_http_get.request(
		live_url + "/gradio_api/call/ask/" + event_id,
		PackedStringArray(["Accept: text/event-stream"]),
		HTTPClient.METHOD_GET
	)


func _on_ask_get(result_code: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_is_busy = false
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		task_failed.emit("Ошибка получения ответа (HTTP %d)." % response_code)
		return
	var raw_json := _extract_sse_first_string(body.get_string_from_utf8())
	var res = JSON.parse_string(raw_json)
	if typeof(res) != TYPE_DICTIONARY:
		task_failed.emit("Некорректный JSON ответа от сервера.")
		return
	var img_bytes := PackedByteArray()
	var b64 = res.get("image_base64", null)
	if typeof(b64) == TYPE_STRING and not str(b64).is_empty():
		img_bytes = Marshalls.base64_to_raw(str(b64))
	progress_changed.emit(100, "Готово! 100%")
	if bool(res.get("consent_required", false)):
		task_consent_required.emit(res)
	else:
		task_completed.emit(res, img_bytes)


func _on_models_post(result_code: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		models_updated.emit({"ok": false, "message": "Ошибка API /models (HTTP %d)." % response_code, "cached_models": [], "selectable_models": []})
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	var event_id := str(data.get("event_id", "")) if typeof(data) == TYPE_DICTIONARY else ""
	if event_id.is_empty():
		models_updated.emit({"ok": false, "message": "Нет event_id от /models.", "cached_models": [], "selectable_models": []})
		return
	_http_models_get.request(
		live_url + "/gradio_api/call/models/" + event_id,
		PackedStringArray(["Accept: text/event-stream"]),
		HTTPClient.METHOD_GET
	)


func _on_models_get(result_code: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		models_updated.emit({"ok": false, "message": "Ошибка чтения ответа /models.", "cached_models": [], "selectable_models": []})
		return
	var res = JSON.parse_string(_extract_sse_first_string(body.get_string_from_utf8()))
	if typeof(res) == TYPE_DICTIONARY:
		models_updated.emit(res)
	else:
		models_updated.emit({"ok": false, "message": "Неверный JSON от /models.", "cached_models": [], "selectable_models": []})


func send_power_action(action: String) -> void:
	if mode == "demo":
		power_updated.emit({"ok": true, "status": "shutting_down" if action == "shutdown" else "alive", "message": "Демо-режим: команда %s выполнена." % action})
		return
	if live_url.is_empty():
		return
	var payload := {"data": [JSON.stringify({"action": action})]}
	_http_power_post.request(
		live_url + "/gradio_api/call/power",
		PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)


func fetch_beacon_url(topic: String) -> void:
	var t := topic.strip_edges()
	if t.is_empty():
		return
	_http_beacon.request("https://ntfy.sh/" + t + "/json?poll=1&since=30m", PackedStringArray(), HTTPClient.METHOD_GET)


func _on_power_post(result_code: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		power_updated.emit({"ok": false, "status": "offline", "message": "Сервер не отвечает (HTTP %d)." % response_code})
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	var event_id := str(data.get("event_id", "")) if typeof(data) == TYPE_DICTIONARY else ""
	if event_id.is_empty():
		return
	_http_power_get.request(live_url + "/gradio_api/call/power/" + event_id, PackedStringArray(["Accept: text/event-stream"]), HTTPClient.METHOD_GET)


func _on_power_get(result_code: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		power_updated.emit({"ok": false, "status": "offline", "message": "Нет ответа от /power."})
		return
	var res = JSON.parse_string(_extract_sse_first_string(body.get_string_from_utf8()))
	if typeof(res) == TYPE_DICTIONARY:
		power_updated.emit(res)


func _on_beacon_get(result_code: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return
	var text := body.get_string_from_utf8()
	var latest_url := ""
	for line in text.split("
"):
		var l := line.strip_edges()
		if l.is_empty():
			continue
		var obj = JSON.parse_string(l)
		if typeof(obj) == TYPE_DICTIONARY and str(obj.get("event", "")) == "message":
			var msg := str(obj.get("message", "")).strip_edges()
			if msg.begins_with("https://") and msg.contains("gradio.live"):
				latest_url = msg
	if not latest_url.is_empty():
		beacon_url_found.emit(latest_url)


func _advance_demo() -> void:
	_demo_step += 1
	if _demo_step == 1:
		progress_changed.emit(65, "Думаю... 65%")
		_timer.wait_time = 0.45
		_timer.start()
		return
	_is_busy = false
	progress_changed.emit(100, "Готово! 100%")
	var q := str(_current_task.get("query", ""))
	var ql := q.to_lower()
	var hist: Array = _current_task.get("history", [])
	var want_img := ql.contains("нарис") or ql.contains("картинк") or ql.contains("изображен") or ql.contains("фото")
	var img_bytes := PackedByteArray()
	if want_img:
		var img := Image.create(640, 360, false, Image.FORMAT_RGB8)
		for y in range(360):
			for x in range(640):
				img.set_pixel(x, y, Color(0.12 + 0.35 * float(y) / 360.0, 0.22, 0.58))
		img_bytes = img.save_png_to_buffer()
	task_completed.emit({
		"status": "completed",
		"model_used": "stabilityai/sdxl-turbo" if want_img else "Qwen/Qwen2.5-7B-Instruct",
		"answer": "Демо-ответ готов! Запрос: «%s» (в памяти контекста: %d сообщ.)" % [q, hist.size()],
		"attachments": [{"filename": "demo_image.png", "kind": "image", "size_bytes": img_bytes.size(), "data_base64": Marshalls.raw_to_base64(img_bytes)}] if img_bytes.size() > 0 else [],
	}, img_bytes)
