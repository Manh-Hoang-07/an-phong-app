extends SceneTree
## Test chiến đấu do SERVER tính (Socket.combat = 2) chạy thật trong scene World, không cần server:
##   godot --path . --rendering-driver opengl3 --script res://tools/tests/svcombat_test.gd
## Kiểm: app chỉ gửi ý định (swing / hit không có sát thương), không tự trừ máu khi quái đánh, và dựng lại
## máu / buff / bị đánh / chết từ các gói ps / pb / php / pdie của server.

var _w: Node2D = null
var _frames := 0
var _fails := 0
var _mob_id := ""
var _began := false

func _begin() -> void:
	var st = root.get_node("Settings")
	st.token = ""
	st.session = ""
	st.server_url = "http://127.0.0.1:9"
	Engine.max_fps = 60
	root.get_node("Data").load_local()
	var d: Dictionary = root.get_node("Data").MONSTERS
	for k in d.keys():
		var m: Dictionary = d[k]
		if not bool(m.get("boss", false)) and not bool(m.get("passive", false)) and int(m.get("atk", 0)) > 0:
			_mob_id = str(k); break
	root.get_node("Game").set_player(_player())
	change_scene_to_file("res://src/scenes/World.tscn")

func _player() -> Dictionary:
	var skills := {}
	for sid in root.get_node("Data").SKILLS.keys(): skills[sid] = 10
	return {
		"name": "Test", "level": 60, "rank": "D", "school": "kiem_si", "map": "lang", "x": 640, "y": 300, "hp": 2000, "mp": 900, "sta": 500, "exp": 0,
		"gold": 0, "perks": [], "titles": [], "kyNguyen": {"owned": [], "active": []}, "points": {"str": 20, "vit": 20, "agi": 20, "spi": 20}, "freePoints": 0,
		"skillSlots": [null, null, null, null, null, null, null, null], "superUlts": {}, "skills": skills,
		"mounts": {"active": null, "owned": [], "skill": "bite", "skills": {}, "summoned": []},
		"summons": {"enabled": false, "states": {}}, "shadows": {"roster": [], "active": [], "enabled": false},
		"bag": [], "equip": {"weapon": {"id": "kiem_sat", "plus": 0}}, "quest": {"step": 2, "state": "active", "progress": {}},
	}

func _sent() -> Array:
	var out: Array = []
	for s in root.get_node("Socket")._outbox:
		var j = JSON.parse_string(str(s))
		if typeof(j) == TYPE_DICTIONARY: out.append(j)
	return out

func _of(t: String) -> Array:
	var out: Array = []
	for j in _sent():
		if str(j.get("t", "")) == t: out.append(j)
	return out

func _check(name: String, ok: bool, detail: String = "") -> void:
	if not ok: _fails += 1
	print(("OK   " if ok else "FAIL ") + name + ("  " + detail if detail != "" else ""))

func _mob_at(u: int, dx: float) -> Node2D:
	var p: Vector2 = _w._player.position
	_w.net._spawn_mob({"u": u, "id": _mob_id, "x": p.x + dx, "y": p.y + 30.0, "f": 1, "hp": 99999, "mh": 99999, "al": 1, "st": 0, "fl": 0}, false)
	var n: Node2D = _w._mobs[u]
	n.position = Vector2(p.x + dx, p.y + 30.0)
	return n

func _msg(m: Dictionary) -> void:
	_w.net._on_players(m)

func _process(_d: float) -> bool:
	if not _began:
		_began = true
		_begin()
		_frames = 0
		return false
	_frames += 1
	match _frames:
		2: root.get_node("Socket").stop()
		30:
			_w = current_scene
			root.get_node("Socket").stop()
			root.get_node("Socket").combat = 2   # như hello của server mới
			_t_intent()
		60: _t_state()
		62: _t_boss_fx()
		90:
			print("svcombat_test xong, fail=", _fails)
			root.get_node("Socket").combat = 0
			quit(1 if _fails > 0 else 0)
	return false

func _t_intent() -> void:
	print("--- đòn đánh: chỉ gửi ý định")
	var G = root.get_node("Game")
	G.sta = 500; G.sta_locked = false
	_w._dead = false
	for u in _w._mobs.keys():
		var n: Node = _w._mobs[u]
		if is_instance_valid(n): n.queue_free()
	_w._mobs.clear()
	root.get_node("Socket")._outbox.clear()
	_mob_at(70, 40.0)
	_w._facing = 1
	_w.combat._next_attack = 0
	_w.combat._on_attack()
	var sw := _of("swing")
	var hits := _of("hit")
	_check("vung vũ khí gửi gói swing", sw.size() == 1, str(sw.size()))
	_check("đòn trúng gửi gói hit", hits.size() >= 1, str(hits.size()))
	var no_dmg := true
	for h in hits:
		if h.has("d") or h.has("c"): no_dmg = false
	_check("gói hit KHÔNG mang sát thương / chí mạng (server tự tính)", no_dmg)
	# Quái đánh trúng người: client không tự trừ máu
	var hp0: int = G.hp
	_w.life._invuln_until = 0
	_w.life._hurt_player(_w._mobs[70], 1.0, false)
	_check("client không tự trừ máu khi bị quái đánh", G.hp == hp0, "%d → %d" % [hp0, G.hp])
	# Thuốc: không gửi máu / MP của máy khách
	var pots := _of("action")
	_check("không gửi hurt (độ bền do server tự tính)", _of("hurt").size() == 0)
	void_use(pots)

func void_use(_p: Array) -> void:
	pass

func _t_boss_fx() -> void:
	print("--- đòn trùm và hoạt ảnh quái")
	var bf: Node2D = _w._boss_fx
	bf.clear()
	var m := _mob_at(71, 200.0)
	_msg({"t": "bsh", "u": 71, "l": [{"id": 5, "x": 100, "y": 200, "vx": 430, "vy": 0, "life": 3, "k": "proj_orb", "tint": 0x9b5cff}]})
	_check("bsh dựng đạn trùm", bf.shots.size() == 1)
	bf._process(0.1)
	_check("đạn bay theo vận tốc server", absf((bf.shots[5]["p"] as Vector2).x - 143.0) < 0.5)
	_msg({"t": "bsx", "l": [5]})
	_check("bsx gỡ đạn", bf.shots.is_empty())
	_msg({"t": "bfx", "u": 71, "a": "ice", "sp": [100, 250, 400]})
	_msg({"t": "bfx", "u": 71, "a": "moon3", "px": 300, "py": 330})
	_check("bfx dựng vùng cảnh báo (3 băng + 1 nổ)", bf.zones.size() == 4, str(bf.zones.size()))
	bf.clear()
	m.enraged = true
	_w.net._on_mob_packet({"t": "mact", "u": 71, "a": "slam"})
	_check("giậm đất có vùng cảnh báo", bf.zones.size() == 1)
	bf.zones[0]["until"] = 0
	bf._process(0.016)
	_check("trùm phẫn nộ: nổ xong có hai sóng đá", bf.waves.size() == 2 and bf.zones.is_empty(), str(bf.waves.size()))
	bf.clear()
	m.mob_style = "water"
	_w.net._on_mob_packet({"t": "mact", "u": 71, "a": "special"})
	_check("nước dâng có vùng cảnh báo toàn sàn", bf.zones.size() == 1 and float(bf.zones[0]["hw"]) * 2.0 >= float(_w._cols) * 32.0 - 1.0)
	m.die()
	bf._process(0.016)
	_check("trùm chết thì huỷ cảnh báo", bf.zones.is_empty())
	var n := _mob_at(72, 80.0)
	n.set_state(1)
	_check("gồng đòn hiện dấu !", n._warn != null and n._warn.visible)
	if n._anim != null:
		var sf: SpriteFrames = n._anim.sprite_frames
		var dur: float = float(sf.get_frame_count("attack")) / sf.get_animation_speed("attack") / n._anim.get_playing_speed()
		_check("hoạt ảnh đánh dài bằng gồng + lao", absf(dur - (n._windup_sec() + n._lunge_sec())) < 0.02, "%.2f" % dur)
	n.set_state(2)
	_check("lao tới thì tắt dấu !", not n._warn.visible)
	n.set_state(0)
	# Quái đi bộ mượn hình bay không được chìm vào đất: hộp thân nằm trên mốc chân
	var sunk: Array = []
	var uid := 200
	for id in root.get_node("Data").MONSTERS.keys():
		var def: Dictionary = root.get_node("Data").MONSTERS[id]
		if id not in ["bong_do", "tan_du_tinh_van", "tan_du_than_mong"]: continue
		uid += 1
		_w.net._spawn_mob({"u": uid, "id": id, "x": 500, "y": 400, "hp": 10, "mh": 10, "al": 1}, false)
		var q: Node2D = _w._mobs[uid]
		if q.fly or q.body_rect().end.y > 400.5 or q._anim.offset.y > -float(q.mob_def["cy"]) - 1.0: sunk.append(id)
	_check("quái đi bộ mượn hình bay đứng trên mặt đất", uid == 203 and sunk.is_empty(), str(sunk))

func _t_state() -> void:
	print("--- dựng lại trạng thái từ gói server")
	var G = root.get_node("Game")
	_msg({"t": "ps", "hp": 777, "mp": 123, "sta": 45, "mh": 2000, "mm": 900, "ms": 200, "lk": 1, "dead": 0})
	_check("ps ghi máu / MP / thể lực thật", G.hp == 777 and G.mp == 123 and G.sta == 45, "%d/%d/%d" % [G.hp, G.mp, G.sta])
	_check("ps ghi cờ kiệt sức", G.sta_locked)
	_msg({"t": "pb", "l": [{"id": "x1", "name": "guard", "left": 5000, "dur": 8000, "atk": 0.2, "crit": 0, "speed": 0, "reduce": 0.4, "reflect": 0, "absorb": 0, "regen": 0, "exec": null}]})
	_check("pb thay bảng buff bằng buff của server", _w._buffs.has("x1") and absf(float(_w.life._buff_sum_of("guard", "reduce")) - 0.4) < 0.001)
	var hp1: int = G.hp
	_msg({"t": "php", "k": "hit", "d": 100, "hp": 677, "dir": 1, "push": 260})
	_check("php cập nhật máu thật và dựng hiệu ứng bị đánh", G.hp == 677 and _w.life._invuln_until > Time.get_ticks_msec(), "%d → %d" % [hp1, G.hp])
	_msg({"t": "pslow", "ms": 2000})
	_check("pslow làm chậm người chơi", _w._slow_until > Time.get_ticks_msec())
	_msg({"t": "pdie"})
	_check("pdie đánh dấu đã gục", _w._dead)
