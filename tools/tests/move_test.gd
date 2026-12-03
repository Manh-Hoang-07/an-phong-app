extends SceneTree
## Đo độ mượt di chuyển / nhảy trong World (không cần server):
##  - tốc độ chạy mỗi khung = speed * delta (không lệch nhịp vật lý)
##  - camera bám mượt kiểu exp (k=14): độ trễ khi chạy đều ~ v/14 px, không tích lũy
##  - vòng nhảy: cao đúng, không rơi xuyên sàn, không nhảy kép
##   godot --path . --rendering-driver opengl3 --script res://tools/tests/move_test.gd

var _w: Node2D = null
var _began := false
var _frames := 0
var _fails := 0
var _prev_x := 0.0
var _prev_delta := 0.016
var _rec: Array = []      # [dx, delta]
var _cam_lag := 0.0
var _min_y := 1e9
var _start_y := 0.0
var _max_air_frames := 0
var _air_frames := 0

func _check(name: String, ok: bool, detail: String = "") -> void:
	if not ok: _fails += 1
	print(("OK   " if ok else "FAIL ") + name + ("  " + detail if detail != "" else ""))

func _process(delta: float) -> bool:
	if not _began:
		_began = true
		var st = root.get_node("Settings")
		st.token = ""; st.session = ""; st.server_url = "http://127.0.0.1:9"   # không nối server thật
		root.get_node("Data").load_local()
		root.get_node("Game").set_player({"name": "T", "level": 20, "school": "kiem_si", "map": "lang", "x": 500, "y": 300, "hp": 500, "mp": 100, "sta": 100, "exp": 0,
			"points": {"str": 5, "vit": 5, "agi": 30, "spi": 5}, "kyNguyen": {"owned": [], "active": []}, "perks": [], "equip": {}, "bag": [],
			"skillSlots": [null, null, null, null, null, null, null, null], "skills": {}, "superUlts": {}, "mounts": {"active": null, "owned": [], "summoned": []},
			"quest": {"step": 2, "state": "active", "progress": {}}})
		change_scene_to_file("res://src/scenes/World.tscn")
		return false
	_frames += 1
	if _frames == 30:
		_w = current_scene
		root.get_node("Socket").stop()
		_w._player.position.x = 500.0
		_w._facing = 1
	# 40..160: chạy phải với delta thật
	if _frames == 40:
		_prev_x = _w._player.position.x
		_start_y = _w._player.position.y
	if _frames > 40 and _frames <= 160:
		_w._move_dir = Vector2(1, 0)
		var x: float = _w._player.position.x
		_rec.append([x - _prev_x, _prev_delta])
		_prev_delta = delta
		_prev_x = x
		var cam: Camera2D = _w._cam
		_cam_lag = maxf(_cam_lag, absf(cam.position.x - x))
	if _frames == 161:
		_w._move_dir = Vector2.ZERO
		var speeds: Array = []
		for r in _rec:
			if float(r[1]) > 0.0 and float(r[0]) > 0.0: speeds.append(float(r[0]) / float(r[1]))
		var mean := 0.0
		for s in speeds: mean += s
		mean /= maxf(1.0, float(speeds.size()))
		var maxdev := 0.0
		for s in speeds: maxdev = maxf(maxdev, absf(s - mean))
		var want := float(root.get_node("Game").stats.get("speed", 190))
		print("--- chạy: tốc độ TB=%.1f px/s, lệch lớn nhất %.1f, stats.speed=%.0f, mẫu=%d" % [mean, maxdev, want, speeds.size()])
		_check("tốc độ mỗi khung đều (lệch < 3% trung bình)", maxdev < mean * 0.03, "dev=%.2f" % maxdev)
		_check("tốc độ = stats.speed", absf(mean - want) < want * 0.03, "%.1f vs %.0f" % [mean, want])
		print("--- hiệu năng: FPS=%d, thời gian xử lý khung=%.2f ms, vẽ=%.2f ms" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
		_check("camera bám mượt (trễ ổn định < v/10)", _cam_lag < want * 0.1, "lag=%.2fpx (lý thuyết v/14=%.1f)" % [_cam_lag, want / 14.0])
	if _frames == 180:
		_deterministic()
		_collision()
		_falling()
		print("move_test xong, fail=", _fails)
		quit(1 if _fails > 0 else 0)
	return false

## Va chạm thân: dựng một lưới nhỏ (sàn hàng 10, tường cột 12, trần ô cột 4-6 hàng 6).
func _collision() -> void:
	var grid: Array = []
	for r in range(14):
		var row: Array = []
		for c in range(20): row.append("#" if r >= 10 or (c == 12 and r >= 5) or (r == 6 and c >= 4 and c <= 6) else ".")
		grid.append(row)
	_w._grid = grid; _w._cols = 20; _w._rows = 14
	_w.map._bake_collision_cache()
	_w._move_dir = Vector2.ZERO
	_w._vy = 0.0; _w._knock_until = 0; _w._slow_until = 0
	_w._player.position = Vector2(300.0, 290.0)
	_w._move_dir = Vector2(1, 0)
	for i in range(120): _w.motor._move_step(1.0 / 60.0)
	var edge: float = _w._player.position.x + 9.0
	_check("đi vào tường: cạnh thân dừng ở mép tường (không lún nửa người)", edge <= 384.01 and edge > 379.0, "cạnh=%.1f tường=384" % edge)
	_w._move_dir = Vector2.ZERO
	for dt in [1.0 / 30.0, 1.0 / 60.0, 1.0 / 144.0]:
		_w._player.position = Vector2(176.0, 290.0); _w._vy = 0.0
		for i in range(10): _w.motor._move_step(dt)
		_w._jump_req = true
		var top := 1e9
		for i in range(int(1.5 / dt)):
			_w.motor._move_step(dt)
			top = minf(top, _w._player.position.y - 16.0)
		_check("nhảy dưới khối đất thì cụng đầu, không xuyên (dt=%.4f)" % dt, top >= 223.9 and absf(_w._player.position.y - 290.0) < 1.5, "đỉnh đầu=%.1f đáy khối=224, y cuối=%.1f" % [top, _w._player.position.y])
	# Đứng sát mép bục: một phần thân còn trên bục thì không rơi
	_w._player.position = Vector2(4 * 32.0 - 5.0, 6 * 32.0 - 30.0); _w._vy = 0.0
	for i in range(30): _w.motor._move_step(1.0 / 60.0)
	_check("thân còn chạm mép bục thì vẫn đứng được", absf(_w._player.position.y - 162.0) < 0.5, "y=%.1f" % _w._player.position.y)

## Rơi từ cao: lưới có bục đất cao (hàng 10), hai bục gỗ (hàng 30, 40), sàn hàng 50.
func _falling() -> void:
	var grid: Array = []
	for r in range(60):
		var row: Array = []
		for c in range(40): row.append("#" if r >= 50 or (r == 10 and c < 12) else ("=" if (r == 30 or r == 40) and c >= 20 and c < 30 else "."))
		grid.append(row)
	_w._grid = grid; _w._cols = 40; _w._rows = 60
	_w.map._bake_collision_cache()
	_w._vy = 0.0; _w._jump_req = false
	_w._player.position = Vector2(370.0, 290.0)
	_w._move_dir = Vector2(1, 0)
	var prev := 290.0
	var worst := 0.0
	var top_v := 0.0
	for i in range(180):
		_w.motor._move_step(1.0 / 60.0)
		worst = maxf(worst, _w._player.position.y - prev)
		prev = _w._player.position.y
		top_v = maxf(top_v, _w._vy)
		if i == 20: _w._move_dir = Vector2.ZERO
	_check("bước khỏi mép cao: rơi dần, không nhảy cóc", worst <= 1100.0 / 60.0 + 0.1 and absf(_w._player.position.y - 1570.0) < 0.5, "bước lớn nhất=%.1fpx y=%.1f" % [worst, _w._player.position.y])
	_check("tốc độ rơi có trần", top_v <= 1100.0, "v=%.0f" % top_v)
	var through := 0
	for k in range(40):
		_w._player.position = Vector2(780.0, 100.0 + k * 3.0); _w._vy = 0.0
		for i in range(90): _w.motor._move_step(1.0 / 30.0)
		if absf(_w._player.position.y - 930.0) > 0.5: through += 1
	_check("rơi nhanh ở 30 FPS không xuyên bục mỏng", through == 0, "xuyên %d/40" % through)
	_w._player.position = Vector2(780.0, 960.0 + 20.0 - 30.0); _w._vy = 0.0
	_w.motor._move_step(1.0 / 60.0)
	_check("đỉnh nhảy lưng chừng bục: không bị hút lên", _w._player.position.y >= 950.0, "y=%.1f" % _w._player.position.y)
	_w._player.position = Vector2(780.0, 930.0); _w._vy = 0.0
	Input.action_press("move_down")
	_w._jump_req = true
	_w.motor._move_step(1.0 / 60.0)
	Input.action_release("move_down")
	for i in range(90): _w.motor._move_step(1.0 / 60.0)
	_check("xuống + nhảy trên bục gỗ thì tụt xuống bục dưới", absf(_w._player.position.y - 1250.0) < 0.5, "y=%.1f" % _w._player.position.y)
	_w._player.position = Vector2(100.0, 290.0); _w._vy = 0.0
	OS.delay_msec(300)
	Input.action_press("move_down")
	_w._jump_req = true
	for i in range(30): _w.motor._move_step(1.0 / 60.0)
	Input.action_release("move_down")
	_check("trên đất đặc thì không tụt", absf(_w._player.position.y - 290.0) < 0.5, "y=%.1f" % _w._player.position.y)

## Mô phỏng tất định: gọi thẳng _move_step với nhiều bước thời gian khác nhau.
func _deterministic() -> void:
	_w._move_dir = Vector2.ZERO
	for dt in [1.0 / 30.0, 1.0 / 60.0, 1.0 / 90.0, 1.0 / 144.0]:
		_w._player.position.x = 300.0
		_w._facing = 1
		_w._move_dir = Vector2(1, 0)
		_w.motor._move_step(dt)  # khởi động
		var x0: float = _w._player.position.x
		for i in range(10): _w.motor._move_step(dt)
		var v: float = (_w._player.position.x - x0) / (10.0 * dt)
		_check("vận tốc không đổi theo dt (dt=%.4f)" % dt, absf(v - float(root.get_node("Game").stats.get("speed", 190))) < 2.0, "v=%.1f" % v)
	_w._move_dir = Vector2.ZERO
	# nhảy: nhiều dt, cao độ phải gần 121px và về đúng sàn (chọn x không có sàn phía trên)
	for dt in [1.0 / 30.0, 1.0 / 60.0, 1.0 / 144.0]:
		var best_rise := -1.0
		var landed := false
		for x in [200.0, 700.0, 1100.0, 1500.0, 1900.0]:
			_w._player.position = Vector2(x, 300.0)
			for i in range(120): _w.motor._move_step(1.0 / 60.0)   # rơi xuống sàn
			var y0: float = _w._player.position.y
			_w._jump_req = true
			var miny := y0
			for i in range(int(1.5 / dt)):
				_w.motor._move_step(dt)
				miny = minf(miny, _w._player.position.y)
			var back: bool = absf(_w._player.position.y - y0) < 1.5
			if back and (miny < y0 - 100.0):
				best_rise = y0 - miny; landed = true; break
		_check("nhảy dt=%.4f: cao ~121px và hạ cánh đúng sàn" % dt, landed and best_rise > 110.0 and best_rise < 130.0, "rise=%.1f" % best_rise)
