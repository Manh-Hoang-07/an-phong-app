extends SceneTree
## Đối chiếu các luật kỹ năng của app (Data.gd) với server (shared/) trên .skill_cases.json:
## giới hạn học, kỹ năng mượn từ trang bị (khảm), nhiệm vụ học kỹ năng, điều kiện và phí khảm / tháo.
##   node D:\Source\AnPhong-App\tools\tests\gen_skill_cases.js
##   godot --headless --path D:\Source\AnPhong-App --script res://tools/tests/skill_rules_check.gd
var bad := 0
var total := 0

func _check(label: String, got: Variant, want: Variant) -> void:
	total += 1
	if str(got) != str(want):
		bad += 1
		print("LECH [", label, "] app=", got, " server=", want)

func _initialize() -> void:
	var data = root.get_node("Data")
	data.load_local()
	var f := FileAccess.open("res://.skill_cases.json", FileAccess.READ)
	if f == null:
		print("Thiếu .skill_cases.json — chạy node tools/tests/gen_skill_cases.js trước")
		quit(2)
		return
	var cases: Dictionary = JSON.parse_string(f.get_as_text())
	for c in cases["caps"]:
		var p: Dictionary = c["player"]
		_check("cap thường " + str(p["skillExpand"]), data.skill_cap(p, false), int(c["capN"]))
		_check("cap tuyệt kỹ " + str(p["skillExpand"]), data.skill_cap(p, true), int(c["capU"]))
		_check("đã học thường " + str(p["skillExpand"]), data.used_skill_slots(p, false), int(c["usedN"]))
		_check("đã học tuyệt kỹ " + str(p["skillExpand"]), data.used_skill_slots(p, true), int(c["usedU"]))
	for c in cases["gear"]:
		var g: Dictionary = data.gear_skill(c["player"])
		var want: Variant = c["expected"]
		if want == null:
			_check(str(c["name"]) + " (rỗng)", g.is_empty(), true)
		else:
			_check(str(c["name"]) + " id", g.get("id", ""), want["id"])
			_check(str(c["name"]) + " cấp", int(g.get("level", 0)), int(want["level"]))
	for c in cases["side"]:
		var p2: Dictionary = c["player"]
		var got: Array = []
		for sq in data.SIDE_QUESTS:
			if typeof(sq) == TYPE_DICTIONARY and not str(sq.get("skill", "")).is_empty() and data.side_available(p2, sq):
				got.append(str(sq["id"]))
		got.sort()
		var want2: Array = []
		for w in c["expected"]: want2.append(str(w))
		_check("nhiệm vụ học kỹ năng: " + str(c["name"]), got, want2)
	for c in cases["block"]:
		_check("khảm: " + str(c["name"]), data.smith_socket_block(c["inst"], str(c["skill"])), str(c["socket"]))
		_check("tháo: " + str(c["name"]), data.smith_unsocket_block(c["inst"]), str(c["unsocket"]))
	for c in cases["cost"]:
		var sc: Dictionary = data.smith_socket_cost(c["inst"])
		var uc: Dictionary = data.smith_unsocket_cost(c["inst"])
		_check("phí khảm xu", int(sc["gold"]), int(c["socket"]["gold"]))
		_check("phí khảm đá", int(sc["stones"]), int(c["socket"]["stones"]))
		_check("phí tháo xu", int(uc["gold"]), int(c["unsocket"]["gold"]))
		_check("phí tháo đá", int(uc["stones"]), int(c["unsocket"]["stones"]))
	for c in cases["reward"]:
		var tag := "%s lv%d " % [str(c["map"]), int(c["level"])]
		var dr: Dictionary = data.daily_reward(int(c["level"]), str(c["map"]))
		for k in ["exp", "gold", "stones"]: _check("ngày " + tag + k, int(dr[k]), int(c["daily"][k]))
		var wr: Dictionary = data.weekly_reward(int(c["level"]), str(c["map"]))
		for part in ["kills", "bosses"]:
			for k in ["exp", "gold", "stones", "ngoc"]: _check("tuần " + part + " " + tag + k, int(wr[part][k]), int(c["weekly"][part][k]))
	print("skill_rules_check: ", total - bad, "/", total, " khớp", "" if bad == 0 else " — CÓ %d LỆCH" % bad)
	quit(1 if bad > 0 else 0)
