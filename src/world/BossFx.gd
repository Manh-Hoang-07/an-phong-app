extends Node2D
## Đòn đặc biệt của trùm: vùng cảnh báo, đạn, sóng đá. CHỈ VẼ — trúng hay không do server tính (server/realtime/bossatk.js).
## Mọi kích thước / thời gian dưới đây phải khớp bossatk.js, nếu không người chơi né theo hình mà vẫn mất máu.

const SLAM_R := 170.0
const SLAM_MS := 850
const SLAM_FEET := 40.0
const WATER_MS := 950
const VOID_MS := 900
const SWEEP_H := 34.0
const ICE_R := 95.0
const ICE_H := 46.0
const ICE_MS := 850
const MOON_R := 175.0
const MOON_H := 60.0
const MOON_MS := 900
const WAVE_SPEED := 330.0
const WAVE_MS := 1600
const WAVE_HALF := 22.0
const WAVE_H := 26.0

var zones: Array = []   # {"x","y","hw","h","col","from","until","owner","end"}  — y là mặt đất, vùng cao h phía trên
var shots: Dictionary = {}   # id -> {"p","v","life","col","arrow"}
var waves: Array = []   # {"x","y","dir","until","owner"}
var map_width := 4000.0

func _ready() -> void:
	z_index = 9

func clear() -> void:
	zones.clear()
	shots.clear()
	waves.clear()
	queue_redraw()

func busy() -> bool:
	return not (zones.is_empty() and shots.is_empty() and waves.is_empty())

func _zone(x: float, y: float, hw: float, h: float, ms: int, col: Color, owner: Node2D, end: String = "", oval: bool = false) -> void:
	var now := Time.get_ticks_msec()
	zones.append({"x": x, "y": y, "hw": hw, "h": h, "col": col, "from": now, "until": now + ms, "owner": owner, "end": end, "oval": oval})
	queue_redraw()

## Giậm đất: vùng bầu dục quanh trùm; trùm đang phẫn nộ thì lúc nổ có thêm hai sóng đá chạy hai bên.
func slam(boss: Node2D) -> void:
	var p: Vector2 = boss.target
	_zone(p.x, p.y, SLAM_R, SLAM_FEET, SLAM_MS, Color(1.0, 0.35, 0.1), boss, "slam", true)

## Nước dâng / tia hư không: quét toàn sàn, phải nhảy lên.
func sweep(boss: Node2D, style: String) -> void:
	var p: Vector2 = boss.target
	var water := style == "water"
	_zone(map_width * 0.5, p.y, map_width * 0.5, SWEEP_H, WATER_MS if water else VOID_MS, Color(0.25, 0.6, 1.0) if water else Color(1.0, 0.3, 1.0), boss, "sweep")

## Gói bfx của server: ba vùng băng, hoặc vùng nổ Lõi Đỏ của trùm Trăng.
func area(msg: Dictionary, boss: Node2D) -> void:
	match str(msg.get("a", "")):
		"ice":
			if boss == null: return
			for x in msg.get("sp", []):
				_zone(float(x), (boss.target as Vector2).y, ICE_R, ICE_H, ICE_MS, Color(0.5, 0.92, 1.0), boss, "ice")
		"moon3":
			# Server kiểm |chân - py| < 60: vùng trải cả trên lẫn dưới mốc
			_zone(float(msg.get("px", 0)), float(msg.get("py", 0)) + MOON_H, MOON_R, MOON_H * 2.0, MOON_MS, Color(1.0, 0.25, 0.05), boss, "moon")

## Gói bsh: đạn mới (toạ độ, vận tốc, thời gian sống do server cho).
func add_shots(list: Array) -> void:
	for s in list:
		if typeof(s) != TYPE_DICTIONARY: continue
		var tint := int(s.get("tint", 0xff7043))
		shots[int(s.get("id", 0))] = {"p": Vector2(float(s.get("x", 0)), float(s.get("y", 0))), "v": Vector2(float(s.get("vx", 0)), float(s.get("vy", 0))),
			"life": float(s.get("life", 3.0)), "col": Color.hex((tint << 8) | 0xff), "arrow": str(s.get("k", "")) == "proj_arrow"}
	queue_redraw()

## Gói bsx: đạn đã biến mất (trúng người hoặc hết tầm).
func remove_shots(ids: Array) -> void:
	for id in ids: shots.erase(int(id))
	queue_redraw()

func _process(delta: float) -> void:
	if not busy(): return
	var now := Time.get_ticks_msec()
	for id in shots.keys():
		var s: Dictionary = shots[id]
		s["p"] = (s["p"] as Vector2) + (s["v"] as Vector2) * delta
		s["life"] = float(s["life"]) - delta
		if float(s["life"]) <= 0.0: shots.erase(id)
	for i in range(zones.size() - 1, -1, -1):
		var z: Dictionary = zones[i]
		var boss: Variant = z["owner"]
		var gone: bool = boss != null and (not is_instance_valid(boss) or not boss.alive)
		if gone:
			zones.remove_at(i)   # trùm chết giữa chừng: server huỷ đòn
		elif now >= int(z["until"]):
			zones.remove_at(i)
			if str(z["end"]) == "slam":
				Audio.play("boom")
				if boss != null and boss.enraged:
					for dir in [-1, 1]: waves.append({"x": float(z["x"]), "y": float(z["y"]), "dir": dir, "until": now + WAVE_MS, "owner": boss})
			elif str(z["end"]) != "": Audio.play("boom", 1.3)
	for i in range(waves.size() - 1, -1, -1):
		var wv: Dictionary = waves[i]
		wv["x"] = float(wv["x"]) + float(wv["dir"]) * WAVE_SPEED * delta
		var owner: Variant = wv["owner"]
		if now >= int(wv["until"]) or not is_instance_valid(owner) or not owner.alive: waves.remove_at(i)
	queue_redraw()

func _draw() -> void:
	var now := Time.get_ticks_msec()
	for z in zones:
		var k := clampf(float(now - int(z["from"])) / float(maxi(1, int(z["until"]) - int(z["from"]))), 0.0, 1.0)
		var col: Color = z["col"]
		var x := float(z["x"]); var y := float(z["y"]); var hw := float(z["hw"]); var h := float(z["h"])
		var blink := 1.0 if k < 0.75 or (now / 60) % 2 == 0 else 0.4
		if bool(z["oval"]):
			draw_set_transform(Vector2(x, y), 0.0, Vector2(1.0, 25.0 / hw))
			draw_circle(Vector2.ZERO, hw * k, Color(col, 0.32))
			draw_arc(Vector2.ZERO, hw, 0.0, TAU, 48, Color(col, 0.95 * blink), 12.0)
			draw_set_transform(Vector2.ZERO)
		else:
			draw_rect(Rect2(x - hw, y - h, hw * 2.0, h), Color(col, 0.12))
			draw_rect(Rect2(x - hw, y - h * k, hw * 2.0, h * k), Color(col, 0.26))   # mực dâng đầy = đòn nổ
			draw_rect(Rect2(x - hw, y - h, hw * 2.0, h), Color(col, 0.95 * blink), false, 2.0)
	for wv in waves:
		var wx := float(wv["x"]); var wy := float(wv["y"])
		draw_colored_polygon(PackedVector2Array([Vector2(wx - WAVE_HALF, wy), Vector2(wx - 7, wy - WAVE_H * 0.75), Vector2(wx + float(wv["dir"]) * 6.0, wy - WAVE_H - 6.0),
			Vector2(wx + 9, wy - WAVE_H * 0.6), Vector2(wx + WAVE_HALF, wy)]), Color(1.0, 0.45, 0.2, 0.95))
		draw_line(Vector2(wx - WAVE_HALF, wy), Vector2(wx + WAVE_HALF, wy), Color(1.0, 0.85, 0.6), 3.0)
	for s in shots.values():
		var p: Vector2 = s["p"]
		var v: Vector2 = s["v"]
		var c: Color = s["col"]
		var back := -v.normalized()
		draw_line(p, p + back * 26.0, Color(c, 0.45), 6.0)
		if bool(s["arrow"]):
			draw_line(p + back * 18.0, p - back * 8.0, Color(0.95, 0.9, 0.75), 3.0)
			draw_circle(p - back * 8.0, 4.0, c)
		else:
			draw_circle(p, 12.0, Color(c, 0.35))
			draw_circle(p, 8.0, c)
			draw_circle(p, 3.5, Color.WHITE)
