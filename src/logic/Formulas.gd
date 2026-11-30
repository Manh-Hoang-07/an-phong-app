extends Node
## Công thức dùng chung, port từ shared/core.js. Server vẫn là nơi tính thật;
## app chỉ dùng để HIỂN THỊ chỉ số cho đúng. Có tools/tests/compare_formulas.js để so hai bên.

const DEF_REDUCE_MAX := 0.75

## Kinh nghiệm cần để lên cấp tiếp theo.
static func exp_to_next(level: int) -> int:
	return int(floor(40.0 * pow(float(level), 1.7)))

## Làm tròn 1 chữ số thập phân (khớp Math.round(v*10)/10 của JS).
static func r1(v: float) -> float:
	return float(roundi(v * 10.0)) / 10.0

## Nội suy tuyến tính theo bảng mốc [[cap, gia_tri], ...].
static func interp(points: Array, x: float) -> float:
	if points.is_empty():
		return 0.0
	var first: Array = points[0]
	if x <= float(first[0]):
		return float(first[1])
	for i in range(1, points.size()):
		var prev: Array = points[i - 1]
		var cur: Array = points[i]
		if x <= float(cur[0]):
			var x0 := float(prev[0])
			var y0 := float(prev[1])
			var x1 := float(cur[0])
			var y1 := float(cur[1])
			if x1 == x0:
				return y1
			return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
	var last: Array = points[points.size() - 1]
	return float(last[1])

## Tỉ lệ sát thương bị giáp chặn = DEF/(DEF+60+12*cấp), tối đa 75%.
static func def_reduce(def: float, level: int) -> float:
	var d := maxf(0.0, def)
	var lv := maxi(1, level)
	return minf(DEF_REDUCE_MAX, d / (d + 60.0 + 12.0 * float(lv)))

## Sát thương sau giáp, tối thiểu 1.
static func mitigate(raw: float, def: float, level: int) -> int:
	return maxi(1, int(roundf(raw * (1.0 - def_reduce(def, level)))))

# ---------------------------------------------------------------- Độ bền trang bị
# Port shared/logic/items.js (khối "Độ bền") + shared/data/equipment.js (DURABILITY). Server là nơi ghi `dur`;
# app CHỈ ĐỌC để hiển thị và loại món hỏng khỏi chỉ số. Đổi cân bằng thì sửa bên web rồi cập nhật hằng số này.
# Doc: docs/DO_BEN_TRANG_BI.md
const DURABILITY := {
	"HITS_WEAPON": 25000, "HITS_ARMOR": 400, "MOB_LEVEL_DIV": 20.0,
	"WARN_PCT": 20, "BROKEN_SELL": 0.25, "HURT_GAP_MS": 300,
}
const QUALITY_PRICE := {1: 1.0, 2: 1.5, 3: 2.0, 4: 3.0}

## Đồ vô hạn: không phải trang bị thường, đồ đặc biệt (special) hoặc Linh Ngọc (priceNgoc).
static func dur_infinite(def: Dictionary) -> bool:
	return def.is_empty() or str(def.get("slot", "")).is_empty() or bool(def.get("special", false)) or int(def.get("priceNgoc", 0)) > 0

static func _dur_mob_factor(lv: float) -> float:
	return 1.0 + maxf(1.0, lv) / float(DURABILITY["MOB_LEVEL_DIV"])

## Độ bền tối đa theo cấp giữa của bộ; -1 nếu vô hạn.
static func dur_max(def: Dictionary) -> int:
	if dur_infinite(def): return -1
	var sets: Array = Data.calc.get("SETS", [])
	var per := maxi(1, int(Data.calc.get("SET_LEVELS", 10)))
	var lv := maxi(1, int(def.get("level", 1)))
	var mid := float(lv)
	if not sets.is_empty():
		var s: Dictionary = sets[mini(sets.size() - 1, (lv - 1) / per)]
		mid = (float(s.get("min", lv)) + float(s.get("max", lv))) / 2.0
	var hits: int = DURABILITY["HITS_WEAPON"] if str(def.get("slot", "")) == "weapon" else DURABILITY["HITS_ARMOR"]
	return roundi(float(hits) * _dur_mob_factor(mid))

## Điểm hiện tại; thiếu `dur` = đầy; -1 nếu vô hạn.
static func dur_cur(inst: Dictionary) -> int:
	var mx := dur_max(Data.item(str(inst.get("id", ""))))
	if mx < 0: return -1
	var d: Variant = inst.get("dur", null)
	return mx if d == null else clampi(int(d), 0, mx)

static func is_broken(inst: Variant) -> bool:
	if typeof(inst) != TYPE_DICTIONARY: return false
	var it: Dictionary = inst
	var mx := dur_max(Data.item(str(it.get("id", ""))))
	return mx >= 0 and dur_cur(it) <= 0

## % hiển thị 0–100 (còn chút ít hiện tối thiểu 1); -1 nếu vô hạn.
static func dur_pct(inst: Dictionary) -> int:
	var mx := dur_max(Data.item(str(inst.get("id", ""))))
	if mx < 0: return -1
	var cur := dur_cur(inst)
	if cur <= 0: return 0
	return clampi(roundi(float(cur) / float(mx) * 100.0), 1, 100)

## {gold, stones, pct} hoặc {} nếu không cần sửa / vô hạn.
static func repair_cost(inst: Dictionary) -> Dictionary:
	var def: Dictionary = Data.item(str(inst.get("id", "")))
	var mx := dur_max(def)
	if mx < 0: return {}
	var missing := mx - dur_cur(inst)
	if missing <= 0: return {}
	var frac := float(missing) / float(mx)
	var lv := maxi(1, int(def.get("level", 1)))
	var sets: Array = Data.calc.get("SETS", [])
	var per := maxi(1, int(Data.calc.get("SET_LEVELS", 10)))
	var set_id := 1
	if not sets.is_empty(): set_id = int((sets[mini(sets.size() - 1, (lv - 1) / per)] as Dictionary).get("id", 1))
	var base := maxf(float(def.get("price", 0)), 40.0 * float(lv))
	var q := clampi(int(inst.get("q", 1)), 1, 4)
	return {
		"gold": maxi(1, ceili(frac * base * 0.4 * float(QUALITY_PRICE[q]))),
		"stones": maxi(1, ceili(frac * (2.0 + float(set_id) * 1.5))),
		"pct": roundi(frac * 100.0),
	}

# ---------------------------------------------------------------- Cân bằng (port shared/balance.js)
# Mọi bảng đọc từ data/calc.json -> BALANCE (tools/export/export_calc.js). Đổi cân bằng thì sửa bên web rồi xuất lại.
# Doc: docs/CAN_BANG.md

static func _dict(v: Variant) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else {}

static func bal(key: String) -> Variant:
	return _dict(Data.calc.get("BALANCE", {})).get(key, null)

## Chỉ số người chơi chuẩn (REF) theo cấp: key = hp / atk / def / mp.
static func ref(key: String, lv: float) -> float:
	var t: Variant = _dict(bal("REF")).get(key, [])
	if typeof(t) != TYPE_ARRAY: return 0.0
	return interp(t, clampf(lv, 1.0, 100.0))

## Vàng rơi mỗi quái thường cùng cấp (đường cong vàng).
static func gold_per_kill(lv: float) -> float:
	var t: Variant = bal("GOLD")
	if typeof(t) != TYPE_ARRAY: return 1.0
	return interp(t, clampf(lv, 1.0, 100.0))

## Bộ đồ (1..10) của một món theo cấp dùng.
static func set_index(item_level: int) -> int:
	return mini(10, floori(float(maxi(1, item_level) - 1) / 10.0) + 1)

## Hệ số chỉ số chính của đồ đã nâng cấp: 1 + tỉ lệ_theo_bộ × cấp +.
static func upgrade_mul(item_level: int, plus: int) -> float:
	var t: Variant = bal("UPGRADE_PER_PLUS")
	if typeof(t) != TYPE_ARRAY or (t as Array).is_empty(): return 1.0 + 0.08 * float(plus)
	var arr: Array = t
	return 1.0 + float(arr[mini(arr.size(), set_index(item_level)) - 1]) * float(maxi(0, plus))

## Phí nâng cấp từ +plus lên +(plus+1) của món cấp item_level: {gold, stones}.
static func upgrade_cost(plus: int, item_level: int) -> Dictionary:
	var lv := clampi(item_level, 1, 100)
	var kills_t: Variant = bal("UPGRADE_KILLS")
	var kills := interp(kills_t, float(lv)) if typeof(kills_t) == TYPE_ARRAY else 150.0
	var fail_f := float(bal("UPGRADE_FAIL_FACTOR") if bal("UPGRADE_FAIL_FACTOR") != null else 2.2)
	var n := plus + 1
	var gold := maxi(1, roundi(gold_per_kill(float(lv)) * kills / (fail_f * 650.0) * float(n * n)))
	var mul_t: Variant = bal("STONE_MUL")
	var smul := 1.0
	if typeof(mul_t) == TYPE_ARRAY and not (mul_t as Array).is_empty():
		var a: Array = mul_t
		smul = float(a[mini(a.size(), set_index(lv)) - 1])
	var stones := maxi(1, roundi(ceilf(float(n) / 3.0) * smul))
	return {"gold": gold, "stones": stones}

## Giá trị một viên đá quy ra đá thường (0 nếu không phải đá).
static func stone_value(id: String) -> int:
	return int(_dict(bal("STONE_VALUE")).get(id, 0))

## Tổng đá trong túi quy ra đá thường (đá trung 3, cao 9, thần thoại 27).
static func stone_total(bag: Variant) -> int:
	var n := 0
	if typeof(bag) != TYPE_ARRAY: return 0
	for e in bag:
		if typeof(e) != TYPE_DICTIONARY: continue
		var v := stone_value(str((e as Dictionary).get("id", "")))
		if v > 0: n += v * int((e as Dictionary).get("qty", (e as Dictionary).get("n", 1)))
	return n

## Giá một viên đá ở tiệm theo cấp người chơi (chỉ áp dụng cho vật phẩm có stoneId).
static func stone_shop_price(id: String, player_level: int) -> int:
	return maxi(80, roundi(gold_per_kill(float(player_level)) * 0.4)) * maxi(1, stone_value(id))

## Phí Trạm dịch chuyển (về Hiệp Hội miễn phí) và phí tẩy điểm kỹ năng theo cấp.
static func teleport_cost(player_level: int) -> int:
	return maxi(30, roundi(gold_per_kill(float(player_level)) * float(bal("TELEPORT_KILLS") if bal("TELEPORT_KILLS") != null else 8)))

static func reset_cost(player_level: int) -> int:
	return maxi(10, roundi(gold_per_kill(float(player_level)) * float(bal("RESET_KILLS") if bal("RESET_KILLS") != null else 50)))

## Hạng quái từ các cờ (như G.gradeOf).
static func grade_of(def: Dictionary) -> String:
	if bool(def.get("boss", false)) or bool(def.get("finalBoss", false)): return "boss"
	if bool(def.get("leader", false)): return "leader"
	if bool(def.get("elite", false)): return "elite"
	return "normal"

## Hệ số máu hiệu dụng của hạng (đã gồm dốc theo cấp và trùm cuối): dùng cho máu thật và kinh nghiệm.
static func grade_hp_eff(def: Dictionary) -> float:
	var g := grade_of(def)
	var gd: Dictionary = _dict(_dict(bal("GRADE")).get(g, {}))
	var ramp := 1.0
	if g == "leader" or g == "boss":
		var rt: Variant = bal("GRADE_RAMP")
		if typeof(rt) == TYPE_ARRAY: ramp = interp(rt, float(def.get("level", 1)))
	var fin := float(_dict(bal("FINAL")).get("hp", 1.0)) if bool(def.get("finalBoss", false)) else 1.0
	return float(gd.get("hp", 1.0)) * ramp * fin

static func mon_hp_total(def: Dictionary) -> int:
	return maxi(1, roundi(float(def.get("hp", 1)) * grade_hp_eff(def)))

static func mon_exp(def: Dictionary) -> float:
	return float(def.get("exp", 0)) * pow(grade_hp_eff(def), float(bal("EXP_POW") if bal("EXP_POW") != null else 0.65))

## Chỉ số một bóng ma (G.shadowStats): tỉ lệ SHADOW_FRAC của người chơi chuẩn cùng cấp bóng, nhân hệ số hạng quái gốc.
## mon = bản ghi trong calc.FUSION_MON ({level, grade}); lv = cấp bóng.
static func shadow_stats(mon: Dictionary, lv: int) -> Dictionary:
	var F: Dictionary = _dict(bal("SHADOW_FRAC"))
	var gd: Dictionary = _dict(_dict(bal("GRADE")).get(str(mon.get("grade", "normal")), {}))
	var l := float(maxi(1, lv))
	return {
		"atk": ref("atk", l) * float(F.get("atk", 0.38)) * float(gd.get("atk", 1.0)),
		"hp": maxf(1.0, roundf(ref("hp", l) * float(F.get("hp", 0.15)) * sqrt(float(gd.get("hp", 1.0))))),
		"def": roundf(ref("def", l) * float(F.get("def", 0.06)) * float(gd.get("def", 1.0))),
		"level": maxi(1, lv),
	}

## Chỉ số gốc (chưa trang bị) của thú đồng hành theo cấp CHỦ (G.companionStats): PET_CURVE × COMPANION_FRAC × hệ số loài.
static func companion_base(mount_id: String, owner_level: int) -> Dictionary:
	var ms: Dictionary = _dict(_dict(Data.calc.get("MOUNT_STATS", {})).get(mount_id, {}))
	if ms.is_empty(): ms = {"hp": 1000, "mp": 60, "sta": 100, "atk": 100, "def": 100}
	var all: Dictionary = _dict(Data.calc.get("MOUNT_STATS", {}))
	var avg := {"hp": 0.0, "atk": 0.0, "def": 0.0}
	for id in all.keys():
		var o: Dictionary = _dict(all[id])
		for k in avg.keys(): avg[k] = float(avg[k]) + float(o.get(k, 0))
	var n := float(maxi(1, all.size()))
	var pc: Dictionary = _dict(Data.calc.get("PET_CURVE", {}))
	var lv := float(maxi(1, owner_level))
	var f := float(bal("COMPANION_FRAC") if bal("COMPANION_FRAC") != null else 0.7)
	var sp := func(k: String) -> float:
		var a := float(avg[k]) / n
		return (float(ms.get(k, 0)) / a if a > 0.0 else 1.0) * f
	return {
		"maxHp": roundf(interp(pc.get("hp", []), lv) * float(sp.call("hp"))), "maxMp": float(ms.get("mp", 60)), "maxSta": float(ms.get("sta", 100)),
		"atk": interp(pc.get("atk", []), lv) * float(sp.call("atk")), "def": roundf(interp(pc.get("def", []), lv) * float(sp.call("def"))),
	}
