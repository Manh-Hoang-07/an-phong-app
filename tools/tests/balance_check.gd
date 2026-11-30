extends SceneTree
## So các công thức cân bằng của app (Formulas.gd) với shared/balance.js của web trên .balance_cases.json
## (sinh bằng node tools/tests/gen_balance_cases.js). Chạy:
##   godot --headless --path D:\Source\AnPhong-App --script res://tools/tests/balance_check.gd
var bad := 0
var total := 0

func _near(label: String, a: float, b: float, eps: float = 0.0001) -> void:
	total += 1
	if absf(a - b) > eps:
		bad += 1
		print("LECH [", label, "] app=", a, " web=", b)

func _initialize() -> void:
	var data = root.get_node("Data")
	data.load_local()
	var F = load("res://src/logic/Formulas.gd")
	var f := FileAccess.open("res://.balance_cases.json", FileAccess.READ)
	var cases: Dictionary = JSON.parse_string(f.get_as_text())
	for c in cases["upgrade"]:
		var r: Dictionary = F.upgrade_cost(int(c["plus"]), int(c["level"]))
		_near("upgrade gold +%d lv%d" % [c["plus"], c["level"]], float(r["gold"]), float(c["expected"]["gold"]), 0.5)
		_near("upgrade stones +%d lv%d" % [c["plus"], c["level"]], float(r["stones"]), float(c["expected"]["stones"]), 0.5)
	for c in cases["mul"]:
		_near("upgrade_mul +%d lv%d" % [c["plus"], c["level"]], F.upgrade_mul(int(c["level"]), int(c["plus"])), float(c["expected"]))
	for c in cases["gold"]:
		var lv := int(c["level"])
		_near("gold_per_kill lv%d" % lv, F.gold_per_kill(float(lv)), float(c["gold"]))
		_near("teleport lv%d" % lv, float(F.teleport_cost(lv)), float(c["tele"]), 0.5)
		_near("reset lv%d" % lv, float(F.reset_cost(lv)), float(c["reset"]), 0.5)
		_near("stone price lv%d" % lv, float(F.stone_shop_price("da_cuong_hoa", lv)), float(c["stone"]), 0.5)
		_near("stone cao price lv%d" % lv, float(F.stone_shop_price("da_cuong_hoa_cao", lv)), float(c["stone_cao"]), 0.5)
	for c in cases["stones"]:
		_near("stone_total", float(F.stone_total(c["bag"])), float(c["expected"]), 0.5)
	for c in cases["mon"]:
		_near("mon_hp_total " + str(c["id"]), float(F.mon_hp_total(c["def"])), float(c["hp"]), 1.0)
		_near("mon_exp " + str(c["id"]), F.mon_exp(c["def"]), float(c["exp"]), 0.01 * maxf(1.0, float(c["exp"])))
	for c in cases["shadow"]:
		var s: Dictionary = F.shadow_stats(c["mon"], int(c["lv"]))
		var e: Dictionary = c["expected"]
		var tag := "shadow %s lv%d" % [c["monster"], c["lv"]]
		_near(tag + " atk", float(s["atk"]), float(e["atk"]), 0.01)
		_near(tag + " hp", float(s["hp"]), float(e["hp"]), 1.0)
		_near(tag + " def", float(s["def"]), float(e["def"]), 1.0)
	for c in cases["companion"]:
		var s2: Dictionary = F.companion_base(str(c["id"]), int(c["level"]))
		var e2: Dictionary = c["expected"]
		var tag2 := "companion %s lv%d" % [c["id"], c["level"]]
		for k in ["maxHp", "maxMp", "maxSta", "atk", "def"]:
			_near(tag2 + " " + k, float(s2[k]), float(e2[k]), 0.01 if k == "atk" else 1.0)
	for row in cases["misc"][0]["ref"]:
		_near("ref %s lv%d" % [row[0], row[1]], F.ref(str(row[0]), float(row[1])), float(row[2]), 0.001)
	print("balance_check xong: ", total, " phép so, lech=", bad)
	quit(1 if bad > 0 else 0)
