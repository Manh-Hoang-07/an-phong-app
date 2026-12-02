extends Node
## Nạp dữ liệu game đóng sẵn trong app (data/game/*.json, tách từ gamedata.json của web bằng tools/export/split_gamedata.js);
## so hash với /api/version (dataHash).
## Expose SKILLS / ITEMS / MAPS (và SCHOOLS / MONSTERS / NPCS) cho phần còn lại.

signal loaded(ok: bool, message: String)

const DATA_DIR := "res://data/game"        # meta, skills, items, schools, monsters, npcs, maps, constants
const QUEST_DIR := "res://data/quests"    # main, side, awaken

var raw: Dictionary = {}
var SKILLS: Dictionary = {}
var ITEMS: Dictionary = {}
var MAPS: Dictionary = {}
var SCHOOLS: Dictionary = {}
var MONSTERS: Dictionary = {}
var NPCS: Dictionary = {}
var looks: Dictionary = {}       ## data/map_looks.json: diện mạo từng map + bộ nền + biến thể ô đất
var art_meta: Dictionary = {}    ## assets/art/meta.json: kích thước / hệ số HD của hình web xuất ra
var AWAKENS: Array = []          ## Ấn thức tỉnh 1-5 (biến hình)
var EVOLUTION_SCHOOLS: Array = []
var STAMINA: Dictionary = {}
var QUESTS: Array = []
var SIDE_QUESTS: Array = []
var _quest_idx: Dictionary = {}
var hash_local: String = ""
var hash_server: String = ""
var version_info: Dictionary = {}

func _ready() -> void:
	load_local()

func load_local() -> bool:
	# Autoload _ready() đã nạp một lần; Boot/Boot lại gọi thêm. Tránh parse lại ~240 KB JSON.
	# Nếu lần trước thất bại (raw rỗng) thì vẫn cho retry ở đây.
	if not raw.is_empty(): return true
	var parsed := _read_dataset(DATA_DIR)
	if parsed.is_empty():
		loaded.emit(false, "Thiếu data/game/*.json — chạy node server/tools/export-gamedata.js rồi node tools/export/split_gamedata.js")
		return false
	raw = parsed
	SKILLS = _section("SKILLS")
	ITEMS = _section("ITEMS")
	MAPS = _section("MAPS")
	SCHOOLS = _section("SCHOOLS")
	MONSTERS = _section("MONSTERS")
	NPCS = _section("NPCS")
	_fix_icons()
	hash_local = str(raw.get("dataHash", ""))
	_load_quests()
	_load_looks()
	loaded.emit(true, "")
	return true

## Đọc một file JSON; trả null nếu thiếu/lỗi.
func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path): return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return null
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed

## Đọc một bộ dữ liệu chia nhỏ: thư mục chứa nhiều file .json, mỗi file là một object; gộp các khoá lại.
func _read_dataset(dir: String) -> Dictionary:
	var out := {}
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for fn in files:
		var name := str(fn).trim_suffix(".remap")
		if not name.ends_with(".json"): continue
		var part: Variant = _read_json(dir + "/" + name)
		if typeof(part) == TYPE_DICTIONARY: out.merge(part, true)
		else: push_error("Dữ liệu lỗi: %s/%s" % [dir, name])
	return out

## Emoji trong dữ liệu -> token "@họ" (vẽ bằng GlyphArt) để không phải nạp font emoji hệ thống (crash iOS).
func _fix_icons() -> void:
	var ga = load("res://src/ui/GlyphArt.gd")
	for dict in [SKILLS, SCHOOLS]:
		for k in dict.keys():
			var d: Variant = dict[k]
			if typeof(d) == TYPE_DICTIONARY and (d as Dictionary).has("icon"):
				(d as Dictionary)["icon"] = ga.token_of(str((d as Dictionary)["icon"]))

func _section(key: String) -> Dictionary:
	var v: Variant = raw.get(key, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}

## So sánh hash dữ liệu đóng sẵn với server. Trả true nếu khớp (hoặc server chưa có /api/version).
func check_version() -> bool:
	version_info = await Net.version()
	if version_info.is_empty() or version_info.get("error") != null:
		# Server cũ chưa có /api/version: vẫn cho chơi, ghi nhận là không kiểm được
		return true
	hash_server = str(version_info.get("dataHash", ""))
	if hash_server.is_empty(): return true
	return hash_server == hash_local

func skill(id: String) -> Dictionary:
	var v: Variant = SKILLS.get(id, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}

## Thông số thực tế của kỹ năng ở một cấp — bản sao shared/logic/skills.js skillAt() của server
## (mốc m5/m10, +5% sát thương mỗi cấp, MP +4% mỗi cấp, hồi chiêu ×0.85 ở cấp 10). Tuyệt phẩm: chỉ số cố định.
func skill_at(id: String, lv: int) -> Dictionary:
	var base := skill(id)
	if base.is_empty(): return {}
	lv = clampi(lv, 1, 10)
	var s: Dictionary = base.duplicate()
	if bool(base.get("superUlt", false)):
		s["lv"] = lv
		return s
	if lv >= 5 and typeof(base.get("m5", null)) == TYPE_DICTIONARY: s.merge(base["m5"], true)
	if lv >= 10 and typeof(base.get("m10", null)) == TYPE_DICTIONARY: s.merge(base["m10"], true)
	var mul := 1.0 + 0.05 * float(lv - 1)
	for k in ["power", "after", "finisher"]:
		if s.has(k) and float(s[k]) != 0.0: s[k] = float(s[k]) * mul
	if s.has("heal") and float(s["heal"]) != 0.0: s["heal"] = minf(0.9, float(s["heal"]) * (1.0 + 0.03 * float(lv - 1)))
	if s.has("atkBuff") and float(s["atkBuff"]) != 0.0:
		s["atkBuff"] = maxf(-1.0, float(s["atkBuff"]) * (1.0 + 0.05 * float(lv - 1)))
	s["mp"] = roundi(float(base.get("mp", 0)) * (1.0 + 0.04 * float(lv - 1)))
	if lv >= 10 and s.has("cd"): s["cd"] = float(s["cd"]) * 0.85
	s["lv"] = lv
	return s

## Cấp đã học của một kỹ năng (0 nếu chưa học). Kỹ năng không có trong danh sách học (trang bị, tuyệt phẩm) trả 1.
func skill_lv(pl: Dictionary, id: String) -> int:
	var learned: Variant = pl.get("skills", {})
	if typeof(learned) == TYPE_DICTIONARY and (learned as Dictionary).has(id):
		var v: Variant = (learned as Dictionary)[id]
		return int((v as Dictionary).get("lv", 1)) if typeof(v) == TYPE_DICTIONARY else int(v)
	# Kỹ năng do trang bị cấp (khảm hoặc món độc nhất): cấp mượn = cấp nhân vật / 8 — xem gear_skill
	var g := gear_skill(pl)
	if not g.is_empty() and str(g["id"]) == id: return int(g["level"])
	return 1

## Cấp ĐÃ HỌC thuần (0 nếu chưa học), không tính kỹ năng mượn — bản sao G.skillLevel của web.
func skill_learned_lv(pl: Dictionary, id: String) -> int:
	var learned: Variant = pl.get("skills", {})
	if typeof(learned) != TYPE_DICTIONARY or not (learned as Dictionary).has(id): return 0
	var v: Variant = (learned as Dictionary)[id]
	return int((v as Dictionary).get("lv", 1)) if typeof(v) == TYPE_DICTIONARY else int(v)

## Kỹ năng do trang bị cấp ({id, level, from} hoặc {}) — bản sao G.gearSkill của web.
## Duyệt ô theo CONSTANTS.SLOTS (đúng thứ tự server: món đầu tiên có kỹ năng thắng), bỏ món hỏng.
## Kỹ năng lấy từ ổ khảm trên chính món đó (socketSkill), món độc nhất cũ vẫn đọc grantsSkill. Chỉ kỹ năng thường.
## Cấp mượn = clamp(cấp nhân vật / 8, 1, 10), như G.gearSkillLevel.
func gear_skill(pl: Dictionary) -> Dictionary:
	var eq: Variant = pl.get("equip", {})
	if typeof(eq) != TYPE_DICTIONARY: return {}
	var order := const_arr("SLOTS")
	if order.is_empty(): order = (eq as Dictionary).keys()
	for slot in order:
		var it: Variant = (eq as Dictionary).get(slot, null)
		if typeof(it) != TYPE_DICTIONARY: continue
		if Formulas.is_broken(it): continue
		var d := item(str((it as Dictionary).get("id", "")))
		if d.is_empty(): continue
		var sid := str((it as Dictionary).get("socketSkill", ""))
		if sid.is_empty(): sid = str(d.get("grantsSkill", ""))
		if sid.is_empty(): continue
		var sk := skill(sid)
		if sk.is_empty() or bool(sk.get("ult", false)) or bool(sk.get("superUlt", false)): continue
		return {"id": sid, "from": str((it as Dictionary).get("id", "")), "level": clampi(int(floor(float(int(pl.get("level", 1))) / 8.0)), 1, 10)}
	return {}

## Giới hạn số kỹ năng đã học — bản sao G.skillCap: trần gốc theo loại + số ô đã mở rộng (kẹp theo trần mở rộng).
func skill_cap(pl: Dictionary, ult: bool) -> int:
	var base := const_int("SKILL_BASE_CAP_ULT", 2) if ult else const_int("SKILL_BASE_CAP", 5)
	var mx := const_int("SKILL_EXPAND_MAX_ULT", 1) if ult else const_int("SKILL_EXPAND_MAX", 2)
	var ex: Variant = pl.get("skillExpand", {})
	var n := int((ex as Dictionary).get("ult" if ult else "normal", 0)) if typeof(ex) == TYPE_DICTIONARY else 0
	return base + mini(mx, maxi(0, n))

## Số kỹ năng đã học của loại thường / tuyệt kỹ (không tính Tuyệt Phẩm), như G.usedSkillSlots.
func used_skill_slots(pl: Dictionary, ult: bool) -> int:
	var n := 0
	var learned: Variant = pl.get("skills", {})
	if typeof(learned) != TYPE_DICTIONARY: return 0
	for id in (learned as Dictionary).keys():
		var s := skill(str(id))
		if s.is_empty() or bool(s.get("superUlt", false)): continue
		if bool(s.get("ult", false)) != ult: continue
		if skill_learned_lv(pl, str(id)) > 0: n += 1
	return n

## Thông số dùng khi bấm kỹ năng: theo cấp đã học, MP nhân hệ số tiêu hao (giống web). Hồi chiêu giữ nguyên số thực.
func skill_eff(pl: Dictionary, id: String) -> Dictionary:
	var d := skill_at(id, skill_lv(pl, id))
	if d.is_empty(): return d
	var st: Dictionary = Game.stats if not Game.stats.is_empty() else {}
	d["mp"] = roundi(float(d.get("mp", 0)) * float(st.get("costMul", 1.0)))
	return d

## Số giây hồi chiêu hiển thị: làm tròn 0,1 và bỏ ".0" thừa.
func fmt_cd(cd: float) -> String:
	var r := snappedf(cd, 0.1)
	return str(int(r)) if is_equal_approx(r, roundf(r)) else "%.1f" % r

## Thời gian hồi THỰC TẾ sau khi trừ giảm hồi chiêu (CDR) — cùng công thức World._cast_skill.
func cd_actual(cd: float) -> float:
	var cdr := float(Game.stats.get("cdr", 0.0)) if not Game.stats.is_empty() else 0.0
	return maxf(0.0, cd * (1.0 - cdr / 100.0))

## Chuỗi hiển thị: số thực tế làm chính, số gốc trong ngoặc khi CDR làm đổi số.
func cd_text(cd: float) -> String:
	var real := cd_actual(cd)
	var s := fmt_cd(real)
	if not is_equal_approx(real, cd): s += "s (gốc %ss)" % fmt_cd(cd)
	return s

func item(id: String) -> Dictionary:
	var v: Variant = ITEMS.get(id, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}

func map_def(id: String) -> Dictionary:
	var v: Variant = MAPS.get(id, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}

func school(id: String) -> Dictionary:
	var v: Variant = SCHOOLS.get(id, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}

func npc(id: String) -> Dictionary:
	var v: Variant = raw.get("NPCS", {}).get(id, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}

# ---------------------------------------------------------------- Cửa hàng
# Bản sao các hàm trong shared/logic/shop.js của web/server để app bày đúng hàng.
const SHOP_SLOT_ORDER := ["weapon", "mu", "ao", "gang_tay", "dai_lung", "quan", "giay", "nhan", "day_chuyen", "ngoc_boi"]
const SHOP_TIER_OF := {"nho": 1, "vua": 2, "lon": 3, "dac": 4, "than_thoai": 5, "trung": 2, "cao": 3}
const SHOP_TIER_CAP := {1: 1, 2: 2, 3: 3, 4: 4, 5: 4, 6: 5, 7: 5}

var _shop_gear_cache: Array = []
var _shop_book_cache: Array = []

func base_school(id: String) -> String:
	var sd := school(id)
	var b := str(sd.get("base", ""))
	return b if not b.is_empty() else id

func set_of_item(d: Dictionary) -> int:
	if str(d.get("slot", "")).is_empty(): return 0
	var lv := maxi(1, int(d.get("level", 1)))
	return mini(9, (lv - 1) / 10)

func _shop_gear() -> Array:
	if _shop_gear_cache.is_empty():
		var ids: Array = []
		for id in ITEMS.keys():
			var d: Dictionary = ITEMS[id]
			if not str(d.get("slot", "")).is_empty() and int(d.get("price", 0)) > 0 and not d.has("desc"):
				ids.append(str(id))
		ids.sort_custom(func(a, b):
			var sa := set_of_item(ITEMS[a]); var sb := set_of_item(ITEMS[b])
			if sa != sb: return sa < sb
			var oa := SHOP_SLOT_ORDER.find(str(ITEMS[a].get("slot", ""))); var ob := SHOP_SLOT_ORDER.find(str(ITEMS[b].get("slot", "")))
			if oa != ob: return oa < ob
			return int(ITEMS[a].get("level", 1)) < int(ITEMS[b].get("level", 1)))
		_shop_gear_cache = ids
	return _shop_gear_cache.duplicate()

func _book_line(id: String) -> String:
	var sk := skill(str(ITEMS[id].get("skill", "")))
	if sk.is_empty(): return ""
	return base_school(str(sk.get("evolutionKey", sk.get("school", ""))))

func _shop_book_ids() -> Array:
	if _shop_book_cache.is_empty():
		var ids: Array = []
		for id in ITEMS.keys():
			if str(ITEMS[id].get("kind", "")) == "skill_book": ids.append(str(id))
		ids.sort_custom(func(a, b):
			var la := _book_line(a); var lb := _book_line(b)
			if la != lb: return la < lb
			return int(ITEMS[a].get("level", 0)) < int(ITEMS[b].get("level", 0)))
		_shop_book_cache = ids
	return _shop_book_cache.duplicate()

func available_skills(pl: Dictionary) -> Array:
	var sch := str(pl.get("school", ""))
	if sch.is_empty(): return []
	var ids: Array = []
	var tn := base_school(sch) == "toan_nang"
	for id in SKILLS.keys():
		var s: Dictionary = SKILLS[id]
		if bool(s.get("ult", false)):
			if not tn and not bool(s.get("ultAny", false)):
				var list: Array = s.get("ultSchools", [s.get("school", "")]) if s.has("ultSchools") else [str(s.get("school", ""))]
				var schools: Array = [base_school(sch), sch]
				var ok := false
				for x in schools:
					if list.has(x): ok = true; break
				if not ok: continue
		elif tn:
			pass
		elif str(s.get("type", "")) == "shadow_toggle" and sch != "trieu_hoi_su" and sch != "tu_linh_thuat_su":
			continue
		elif s.has("evolutionKey"):
			if str(s.get("evolutionKey", "")) != sch: continue
		elif str(s.get("school", "")) != sch:
			continue
		ids.append(str(id))
	return ids

func _shop_item_tier(id: String) -> int:
	if id == "da_cuong_hoa": return 1
	var parts := id.split("_")
	if parts.size() > 0:
		var t := str(parts[parts.size() - 1])
		return int(SHOP_TIER_OF.get(t, 0))
	return 0

func _shop_cap_by_village(pl: Dictionary, list: Array) -> Array:
	var md := map_def(str(pl.get("map", "")))
	var v: Variant = md.get("village", null)
	if typeof(v) != TYPE_DICTIONARY: return list
	var cap := int((v as Dictionary).get("cap", 0))
	var n := int((v as Dictionary).get("n", 0))
	var out: Array = []
	for id in list:
		var d := item(str(id))
		if not str(d.get("slot", "")).is_empty():
			if int(d.get("level", 1)) <= cap: out.append(id)
		else:
			var t := _shop_item_tier(str(id))
			if t == 0 or t <= int(SHOP_TIER_CAP.get(n, 0)): out.append(id)
	return out

## Danh sách hàng xu của một NPC — khớp G.shopItems(player, npcId) của web.
func shop_items(pl: Dictionary, npc_id: String) -> Array:
	var nd := npc(npc_id)
	if nd.is_empty() or not nd.has("shop"): return []
	var base: Array = nd.get("shop", [])
	var list: Array = []
	if bool(nd.get("gearShop", false)):
		list = _shop_gear()
		for id in base:
			if not list.has(str(id)): list.append(str(id))
	else:
		list = base.duplicate()
	var add := func(ids: Array) -> void:
		for id in ids:
			if not item(str(id)).is_empty() and not list.has(str(id)): list.append(str(id))
	var kind := str(nd.get("shopKind", ""))
	if kind == "herb" and side_done(pl, "p5-2"): add.call(["thuoc_nhiem_do"])
	if kind == "gear" and side_done(pl, "p2-1"): add.call(["binh_mau_vua", "binh_nl_vua"])
	if kind == "gear" and side_done(pl, "p2-2"): add.call(["da_cuong_hoa_cao"])
	if kind == "gear":
		var pet_ids: Array = []
		for id in ITEMS.keys():
			if str(ITEMS[id].get("kind", "")) == "pet_gear": pet_ids.append(str(id))
		add.call(pet_ids)
		# Sách kỹ năng thường KHÔNG còn bán ở tiệm: học qua nhiệm vụ của Sư phụ kỹ năng (xem side_available)
	var out: Array = []
	for id in _shop_cap_by_village(pl, list):
		if int(item(str(id)).get("priceNgoc", 0)) <= 0: out.append(id)
	return out

## Giá mua xu sau giảm giá khách quen — khớp G.shopPrice.
func shop_price(pl: Dictionary, d: Dictionary, qty: int = 1) -> int:
	# Đá cường hóa (có stoneId): giá theo cấp người chơi (khớp G.shopPrice / balance.js)
	var base := float(d.get("price", 0))
	if d.has("stoneId"): base = float(Formulas.stone_shop_price(str(d["stoneId"]), int(pl.get("level", 1))))
	return maxi(1, roundi(base * float(qty) * (1.0 - float(pl.get("shopDiscount", 0)))))

func monster(id: String) -> Dictionary:
	var v: Variant = MONSTERS.get(id, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}

const MAP_DIR := "res://data/maps/"
var _map_cache: Dictionary = {}

## Bản đồ ký tự của một map: đọc data/maps/<id>.txt (mỗi map một file, giống shared/maps của web).
## Trả "" nếu không có.
func map_text(id: String) -> String:
	if _map_cache.has(id): return _map_cache[id]
	var text := ""
	var path := MAP_DIR + id + ".txt"
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f: text = f.get_as_text(); f.close()
	_map_cache[id] = text
	return text

func has_map_text(id: String) -> bool:
	return not map_text(id).is_empty()

func const_int(key: String, fallback: int = 0) -> int:
	var v: Variant = raw.get("CONSTANTS", {}).get(key, fallback)
	return int(v) if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT else fallback

func const_dict(key: String) -> Dictionary:
	var v: Variant = raw.get("CONSTANTS", {}).get(key, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}

func const_arr(key: String) -> Array:
	var v: Variant = raw.get("CONSTANTS", {}).get(key, [])
	return v if typeof(v) == TYPE_ARRAY else []

## Nhiệm vụ chính + phụ tuyến (data/quests/*.json, xuất bằng tools/export/export_quests.js).
func _load_quests() -> void:
	QUESTS = []; SIDE_QUESTS = []; _quest_idx = {}
	var parsed := _read_dataset(QUEST_DIR)
	if parsed.is_empty(): return
	QUESTS = parsed.get("QUESTS", [])
	SIDE_QUESTS = parsed.get("SIDE", [])
	AWAKENS = parsed.get("AWAKENS", [])
	EVOLUTION_SCHOOLS = parsed.get("EVOLUTION_SCHOOLS", [])
	STAMINA = parsed.get("STAMINA", {})
	for i in range(QUESTS.size()): _quest_idx[str((QUESTS[i] as Dictionary).get("id", ""))] = i

func quest_by_id(id: String) -> Dictionary:
	if _quest_idx.has(id): return QUESTS[int(_quest_idx[id])]
	for q in SIDE_QUESTS:
		if str((q as Dictionary).get("id", "")) == id: return q
	return {}

## Nhiệm vụ chính đã hoàn thành chưa (player.quest.step là chỉ số nhiệm vụ đang làm) — giống G.questDone của server.
func quest_done(player: Dictionary, id: String) -> bool:
	if not _quest_idx.has(id): return false
	var q: Dictionary = player.get("quest", {}) if typeof(player.get("quest", {})) == TYPE_DICTIONARY else {}
	return int(q.get("step", 0)) > int(_quest_idx[id])

func quest_current(player: Dictionary) -> Dictionary:
	var q: Dictionary = player.get("quest", {}) if typeof(player.get("quest", {})) == TYPE_DICTIONARY else {}
	var i := int(q.get("step", 0))
	return QUESTS[i] if i >= 0 and i < QUESTS.size() else {}

## Dòng mục tiêu [[mô tả, đã xong]] của một nhiệm vụ (chính hoặc phụ) — giống questLines / sideLines của web.
func quest_obj_lines(player: Dictionary, obj: Dictionary, pr: Dictionary) -> Array:
	var out: Array = []
	var kills: Variant = pr.get("kill", {})
	for m in (obj.get("kill", {}) as Dictionary).keys():
		var need := int(obj["kill"][m])
		var c: int = int((kills as Dictionary).get(m, 0)) if typeof(kills) == TYPE_DICTIONARY else 0
		out.append(["%s: %d/%d" % [str(monster(str(m)).get("name", m)), mini(c, need), need], c >= need])
	for it in (obj.get("collect", {}) as Dictionary).keys():
		var need2 := int(obj["collect"][it])
		var have := 0
		for e in player.get("bag", []):
			if typeof(e) == TYPE_DICTIONARY and str(e.get("id", "")) == str(it): have += int(e.get("n", e.get("qty", 1)))
		out.append(["%s: %d/%d" % [str(item(str(it)).get("name", it)), mini(have, need2), need2], have >= need2])
	var visit: Variant = pr.get("visit", {})
	for n in obj.get("visit", []):
		var done: bool = typeof(visit) == TYPE_DICTIONARY and bool((visit as Dictionary).get(n, false))
		out.append(["Gặp %s" % str(npc(str(n)).get("name", n)), done])
	if obj.has("level"):
		var lv := int(player.get("level", 1))
		out.append(["Đạt cấp %d (%d/%d)" % [int(obj["level"]), mini(lv, int(obj["level"])), int(obj["level"])], lv >= int(obj["level"])])
	if obj.has("school"):
		out.append(["Thức tỉnh class", not str(player.get("school", "")).is_empty()])
	return out

func quest_ready(player: Dictionary) -> bool:
	var q: Dictionary = player.get("quest", {}) if typeof(player.get("quest", {})) == TYPE_DICTIONARY else {}
	if str(q.get("state", "")) != "active": return false
	var cur := quest_current(player)
	if cur.is_empty(): return false
	for l in quest_obj_lines(player, cur.get("obj", {}), q.get("progress", {}) if typeof(q.get("progress", {})) == TYPE_DICTIONARY else {}):
		if not bool(l[1]): return false
	return true

func side_state(player: Dictionary) -> Dictionary:
	var s: Variant = player.get("side", {})
	return s if typeof(s) == TYPE_DICTIONARY else {}

func side_done(player: Dictionary, id: String) -> bool:
	return id in (side_state(player).get("done", []) as Array)

func side_active(player: Dictionary, id: String) -> bool:
	var a: Variant = side_state(player).get("active", {})
	return typeof(a) == TYPE_DICTIONARY and (a as Dictionary).has(id)

func side_ready(player: Dictionary, id: String) -> bool:
	if not side_active(player, id): return false
	var q := quest_by_id(id)
	var pr: Variant = (side_state(player)["active"][id] as Dictionary).get("progress", {})
	for l in quest_obj_lines(player, q.get("obj", {}), pr if typeof(pr) == TYPE_DICTIONARY else {}):
		if not bool(l[1]): return false
	return true

func side_available(player: Dictionary, q: Dictionary) -> bool:
	var id := str(q.get("id", ""))
	if id.is_empty() or side_done(player, id) or side_active(player, id): return false
	# Nhiệm vụ học kỹ năng (khớp G.sideAvailable): kỹ năng của class mình, chưa học, đủ cấp kỹ năng.
	# Đầy ô học vẫn nhận được (sách có thể bán / đổi), chỉ lúc đọc sách mới kiểm trần.
	var skid := str(q.get("skill", ""))
	if not skid.is_empty():
		var sk := skill(skid)
		if sk.is_empty() or str(player.get("school", "")).is_empty() or not available_skills(player).has(skid): return false
		if skill_learned_lv(player, skid) > 0 or int(player.get("level", 1)) < int(sk.get("level", 1)): return false
	# Khảo hạch tuyệt kỹ: đã có class, đủ cấp tuyệt kỹ, chưa học nó
	var ult := str(q.get("teaches", ""))
	if not ult.is_empty():
		var us := skill(ult)
		if us.is_empty() or str(player.get("school", "")).is_empty(): return false
		if skill_learned_lv(player, ult) > 0 or int(player.get("level", 1)) < int(us.get("level", 1)): return false
	if bool(q.get("secret", false)) and hidden_npc_unlocked(player): return false
	if typeof(q.get("gate", null)) == TYPE_DICTIONARY:
		for l in side_gate_lines(player, q):
			if not bool(l[1]): return false
		return true
	for r in (q.get("req", []) if typeof(q.get("req", [])) == TYPE_ARRAY else []):
		if not side_req_done(player, str(r)) and not _side_taught(player, str(r)): return false
	return true

## Mắt xích trước coi như đã qua nếu tuyệt kỹ của nó đã học bằng đường khác.
func _side_taught(player: Dictionary, id: String) -> bool:
	var ult := str(quest_by_id(id).get("teaches", ""))
	return not ult.is_empty() and skill_learned_lv(player, ult) > 0

func side_req_done(player: Dictionary, id: String) -> bool:
	return quest_done(player, id) if _quest_idx.has(id) else side_done(player, id)

## Điều kiện nhận của phụ tuyến có `gate`: [[mô tả, đã đạt]] — khớp G.sideGateLines.
func side_gate_lines(player: Dictionary, q: Dictionary, now_ms: int = -1) -> Array:
	var g: Dictionary = q.get("gate", {}) if typeof(q.get("gate", {})) == TYPE_DICTIONARY else {}
	var out: Array = []
	if g.has("level"):
		var lv := int(player.get("level", 1))
		out.append(["Đạt cấp %d (đang cấp %d)" % [int(g["level"]), lv], lv >= int(g["level"])])
	if g.has("rank"):
		var order := const_arr("RANK_ORDER")
		out.append(["Hạng thợ săn %s (đánh giá ở Hội trưởng Khải)" % str(g["rank"]), maxi(0, order.find(str(player.get("rank", "E")))) >= order.find(str(g["rank"]))])
	for r in (q.get("req", []) if typeof(q.get("req", [])) == TYPE_ARRAY else []):
		var rs := str(r)
		var rq := quest_by_id(rs)
		var text := "Xong chính tuyến \"%s\"" % str(rq.get("name", rs)) if _quest_idx.has(rs) \
			else "Xong phụ tuyến \"%s\" của %s" % [str(rq.get("name", rs)), str(npc(str(rq.get("npc", ""))).get("name", ""))]
		out.append([text, side_req_done(player, rs)])
	if bool(g.get("diligence", false)):
		for pair in [["day", "ngày liên tiếp làm đủ 3 nhiệm vụ ngày"], ["week", "tuần liên tiếp nhận đủ 2 thưởng tuần"]]:
			var s := streak_state(player, str(pair[0]), now_ms)
			var need := int(s["need"])
			out.append(["%d %s: %d/%d" % [need, str(pair[1]), need if bool(s["done"]) else int(s["streak"]), need], bool(s["done"])])
	return out

# ---------------------------------------------------------------- Người Gác Màn (NPC ẩn) và chuỗi chăm chỉ
const HIDDEN_NPC := "npc_an"
const VN_OFFSET_MS := 7 * 3600 * 1000
const DAY_MS := 86400000

func hidden_npc_unlocked(player: Dictionary) -> bool:
	var adv: Variant = player.get("advancement", {})
	if typeof(adv) != TYPE_DICTIONARY: return false
	var unl: Variant = (adv as Dictionary).get("unlocked", {})
	return typeof(unl) == TYPE_DICTIONARY and bool((unl as Dictionary).get(HIDDEN_NPC, false))

## Hiện trên bản đồ: đã mở vĩnh viễn, hoặc đang đi gặp theo lời giới thiệu.
func hidden_npc_visible(player: Dictionary) -> bool:
	return hidden_npc_unlocked(player) or side_active(player, "bm-2")

## Ngày theo giờ Việt Nam, dạng 2026-11-04 (G.dailyDate).
func daily_date(ms: int) -> String:
	return Time.get_date_string_from_unix_time(floori((ms + VN_OFFSET_MS) / 1000.0))

## Tuần ISO theo giờ Việt Nam, dạng 2026-W45 (G.weekKey).
func week_key(ms: int) -> String:
	var day_no := floori(float(ms + VN_OFFSET_MS) / DAY_MS)
	var wd := int(Time.get_date_dict_from_unix_time(day_no * 86400)["weekday"])   # 0 = Chủ nhật
	var thu := (day_no + 4 - (7 if wd == 0 else wd)) * 86400
	var y := int(Time.get_date_dict_from_unix_time(thu)["year"])
	var jan1 := int(Time.get_unix_time_from_datetime_dict({"year": y, "month": 1, "day": 1}))
	return "%d-W%02d" % [y, floori((thu - jan1) / 86400.0 / 7.0) + 1]

## Trạng thái một chuỗi chăm chỉ ("day" | "week"): {streak, need, done, counted} — khớp G.streakState.
func streak_state(player: Dictionary, kind: String, now_ms: int = -1) -> Dictionary:
	if now_ms < 0: now_ms = int(Time.get_unix_time_from_system() * 1000.0)
	var all: Variant = player.get("diligence", {})
	var raw_s: Variant = (all as Dictionary).get(kind, {}) if typeof(all) == TYPE_DICTIONARY else {}
	var s: Dictionary = raw_s if typeof(raw_s) == TYPE_DICTIONARY else {}
	var weekly := kind == "week"
	var span := DAY_MS * (7 if weekly else 1)
	var last := str(s.get("last", "")) if s.get("last", null) != null else ""
	var counted := not last.is_empty() and last == (week_key(now_ms) if weekly else daily_date(now_ms))
	var alive := counted or (not last.is_empty() and last == (week_key(now_ms - span) if weekly else daily_date(now_ms - span)))
	var need := int(const_dict("DILIGENCE").get("weeks" if weekly else "days", 4 if weekly else 30))
	return {"streak": int(s.get("streak", 0)) if alive else 0, "need": need, "done": bool(s.get("done", false)), "counted": counted}

## NPC có đang xuất hiện ở map này với tiến độ cốt truyện hiện tại không (giống G.npcHere của web).
func npc_here(player: Dictionary, map_id: String, npc_id: String) -> bool:
	var nd := npc(npc_id)
	if nd.is_empty(): return false
	if npc_id == HIDDEN_NPC:
		var here: Variant = map_def(map_id).get("npcs", {})
		return typeof(here) == TYPE_DICTIONARY and (here as Dictionary).values().has(npc_id) and hidden_npc_visible(player)
	var ap: Variant = nd.get("appear", null)
	if typeof(ap) != TYPE_DICTIONARY: return true
	var ranges: Variant = (ap as Dictionary).get(map_id, null)
	if typeof(ranges) != TYPE_ARRAY: return false
	var q: Dictionary = player.get("quest", {}) if typeof(player.get("quest", {})) == TYPE_DICTIONARY else {}
	var step := int(q.get("step", 0))
	for r in ranges:
		if typeof(r) != TYPE_ARRAY or (r as Array).size() < 2: continue
		var a: int = _quest_edge(r[0], false)
		var b: int = _quest_edge(r[1], true)
		if step >= a and step <= b: return true
	return false

## Có NPC với role/shop cụ thể đang hiện ở map này không (khớp G.npcByRole / shopHere của web).
func npc_role_here(player: Dictionary, map_id: String, role: String, require_shop: bool = false) -> bool:
	var npcs: Variant = map_def(map_id).get("npcs", {})
	if typeof(npcs) != TYPE_DICTIONARY: return false
	for key in (npcs as Dictionary).keys():
		var nid := str((npcs as Dictionary)[key])
		if not npc_here(player, map_id, nid): continue
		var nd := npc(nid)
		if str(nd.get("role", "")) != role: continue
		if require_shop and not nd.has("shop"): continue
		return true
	return false

func shop_here(player: Dictionary, map_id: String) -> bool:
	return npc_role_here(player, map_id, "shop", true)

## Có Dược sư (NPC role=shop, shopKind=herb) đang hiện ở map này không.
func herb_shop_here(player: Dictionary, map_id: String) -> bool:
	var npcs: Variant = map_def(map_id).get("npcs", {})
	if typeof(npcs) != TYPE_DICTIONARY: return false
	for key in (npcs as Dictionary).keys():
		var nid := str((npcs as Dictionary)[key])
		if not npc_here(player, map_id, nid): continue
		var nd := npc(nid)
		if str(nd.get("role", "")) == "shop" and str(nd.get("shopKind", "")) == "herb": return true
	return false

# Nội tại class (khớp shared/data/classes/passives.js của web).
const PASSIVES := {
	"kiem_si": {"icon": "@heart", "name": "Kiếm Tâm", "desc": "Mỗi lần đánh thường trúng quái hồi 0,5% máu tối đa."},
	"cung_thu": {"icon": "@target", "name": "Yếu Điểm", "desc": "Đòn chí mạng gây 180% sát thương thay vì 160%."},
	"phap_su": {"icon": "@mana", "name": "Dòng Chảy", "desc": "Hồi 0,5% năng lượng tối đa mỗi giây ngay cả khi đang chiến đấu; ngoài chiến đấu hồi gấp đôi."},
	"sat_thu": {"icon": "@shadow", "name": "Bóng Tối", "desc": "Chí mạng đầu tiên sau kỹ năng lướt gây 250% sát thương."},
	"tanker": {"icon": "@shield", "name": "Thành Đồng", "desc": "Giảm thêm 10% sát thương nhận vào khi máu dưới 50%."},
	"tri_lieu_su": {"icon": "@heal", "name": "Sinh Lực", "desc": "Kỹ năng hồi máu hồi thêm 20% lượng hồi."},
	"trieu_hoi_su": {"icon": "@pet", "name": "Liên Kết Linh Thể", "desc": "Thực thể được triệu hồi gây thêm 10% sát thương."},
	"tu_linh_thuat_su": {"icon": "@skull", "name": "Thu Hồn", "desc": "Quái thường và tinh anh do bạn kết liễu được lưu thành bóng ma. Bộ sưu tập tối đa 20 bóng."},
}

func passives_of(pl: Dictionary) -> Array:
	var school := str(pl.get("school", ""))
	if school.is_empty(): return []
	var base := base_school(school)
	if base == "toan_nang": return PASSIVES.keys()
	if PASSIVES.has(school): return [school]
	if PASSIVES.has(base): return [base]
	return []

# ---------------------------------------------------------------- Thợ rèn (khớp shared/logic/items.js + inventory.js của web)
## Hệ số chỉ số chính theo bậc nhiễm đỏ (khớp G.nhiemStatMul).
func nhiem_stat_mul(tier: int) -> float:
	var muls: Array = calc.get("NHIEM_STAT_MULS", [1.0, 1.18, 1.24, 1.3])
	return float(muls[clampi(tier, 0, muls.size() - 1)])

const SMITH_UPGRADE_MAX := 12
const SMITH_PERFECT_MIN := 80
const SMITH_UPGRADE_RATES := [1.0, 1.0, 1.0, 1.0, 0.85, 0.78, 0.7, 0.62, 0.55, 0.48, 0.4, 0.3]

## Phí nâng cấp theo cấp món đồ (khớp G.upgradeCost / balance.js): xu quy ra số lần hạ quái cùng cấp, đá tăng theo bộ đồ.
static func smith_upgrade_cost(plus: int, item_level: int = 1) -> Dictionary:
	return Formulas.upgrade_cost(plus, item_level)

func smith_reforge_cost(inst: Dictionary) -> Dictionary:
	var q := maxi(1, int(inst.get("q", 1)))
	var lv := maxi(2, int(item(str(inst.get("id", ""))).get("level", 1)))
	return {"gold": 60 * q * lv, "stones": q}

func smith_seal_cost(inst: Dictionary) -> Dictionary:
	var q := maxi(1, int(inst.get("q", 1)))
	var lv := maxi(2, int(item(str(inst.get("id", ""))).get("level", 1)))
	return {"gold": 120 * q * lv, "stones": q * 2}

## Hệ số thưởng theo làng của bảng nhiệm vụ: Tân Đô I ×0.4 … VII ×1.0 (G.villageRewardMult).
func village_reward_mult(map_id: String) -> float:
	var v: Variant = map_def(map_id).get("village", null)
	if typeof(v) != TYPE_DICTIONARY: return 1.0
	return 0.4 + 0.1 * float((v as Dictionary).get("n", 1) - 1)

## Thưởng nhiệm vụ ngày của bảng làng (G.dailyReward): xu = vàng một quái × DAILY_GOLD_KILLS × hệ số làng.
func daily_reward(level: int, map_id: String) -> Dictionary:
	var k := village_reward_mult(map_id)
	return {"exp": roundi(float(Formulas.exp_to_next(level)) * 0.22 * k), "gold": roundi(Formulas.gold_per_kill(float(level)) * float(const_int("DAILY_GOLD_KILLS", 14)) * k), "stones": 1}

## Thưởng nhiệm vụ tuần của bảng làng (G.weeklyReward). Linh Ngọc = mức làng VII (WEEKLY_NGOC) × hệ số làng bình phương.
func weekly_reward(level: int, map_id: String) -> Dictionary:
	var k := village_reward_mult(map_id)
	var wg := const_dict("WEEKLY_GOLD_KILLS")
	var wn := const_dict("WEEKLY_NGOC")
	var gpk := Formulas.gold_per_kill(float(level))
	var st := func(n: int) -> int: return maxi(1, roundi(float(n) * k))
	var ng := func(n: int) -> int: return maxi(1, roundi(float(n) * k * k))
	return {
		"kills": {"exp": roundi(float(Formulas.exp_to_next(level)) * 0.5 * k), "gold": roundi(gpk * float(wg.get("kills", 60)) * k), "stones": st.call(8), "ngoc": ng.call(int(wn.get("kills", 5)))},
		"bosses": {"exp": roundi(float(Formulas.exp_to_next(level)) * 0.6 * k), "gold": roundi(gpk * float(wg.get("bosses", 90)) * k), "stones": st.call(3), "ngoc": ng.call(int(wn.get("bosses", 15)))},
	}

## Khảm / tháo kỹ năng (khớp G.socketCost / G.unsocketCost): khảm = phí khắc ấn, tháo = phí tẩy luyện.
func smith_socket_cost(inst: Dictionary) -> Dictionary:
	return smith_seal_cost(inst)

func smith_unsocket_cost(inst: Dictionary) -> Dictionary:
	return smith_reforge_cost(inst)

## Lý do không khảm được (chuỗi) hoặc "" nếu được — khớp G.socketBlock. skill_id rỗng thì chỉ kiểm phần món đồ.
func smith_socket_block(inst: Dictionary, skill_id: String = "") -> String:
	var d := item(str(inst.get("id", "")))
	if str(d.get("slot", "")).is_empty(): return "Chỉ khảm được vào trang bị."
	if d.has("special"): return "Món đặc biệt không khảm được."
	if not str(inst.get("socketSkill", "")).is_empty(): return "Món này đã khảm kỹ năng, hãy tháo trước."
	if smith_q(inst) < const_int("SOCKET_MIN_Q", 2): return "Cần trang bị phẩm chất Tốt trở lên."
	if not skill_id.is_empty():
		var sk := skill(skill_id)
		if sk.is_empty() or bool(sk.get("ult", false)) or bool(sk.get("superUlt", false)): return "Chỉ khảm được kỹ năng thường."
	return ""

## Lý do không tháo được hoặc "" — khớp G.unsocketBlock (món độc nhất có grantsSkill gắn liền, không tháo).
func smith_unsocket_block(inst: Dictionary) -> String:
	var d := item(str(inst.get("id", "")))
	if str(d.get("slot", "")).is_empty(): return "Chỉ tháo được từ trang bị."
	if str(inst.get("socketSkill", "")).is_empty(): return "Món này chưa khảm kỹ năng."
	if not str(d.get("grantsSkill", "")).is_empty(): return "Kỹ năng của món độc nhất này gắn liền với nó, không tháo được."
	return ""

static func smith_q(inst: Dictionary) -> int:
	return maxi(1, int(inst.get("q", 1)))

static func smith_salvage_stones(inst: Dictionary) -> int:
	var base: Array = [0, 1, 3, 6]
	var q := smith_q(inst)
	var n := 0 if q <= 0 else int(base[mini(q, 4) - 1])
	if q == 1: n = 0  # Thường: 0-1 ngẫu nhiên, hiện mức thấp nhất để không hứa sai
	return n + int(inst.get("plus", 0)) / 2

func _quest_edge(v: Variant, hi: bool) -> int:
	if typeof(v) == TYPE_STRING:
		return int(_quest_idx[v]) if _quest_idx.has(v) else (1 << 30 if hi else -1)
	return int(v)

## Map có phải Tân Đô (village là object {cap,n} hoặc true).
func is_village(m: Dictionary) -> bool:
	var v: Variant = m.get("village", false)
	return typeof(v) == TYPE_DICTIONARY or (typeof(v) == TYPE_BOOL and v)

## Bảng hình quái của web (MOBS / LOOK / LOOK_TINT / MON_GRADE), xuất bằng tools/export/export_mobs.js.
var mob_art: Dictionary = {}
## Hằng số tính chỉ số (phẩm chất, bộ trang bị, nội tại, Kỳ Nguyên...), tools/export/export_calc.js.
var calc: Dictionary = {}

func _load_looks() -> void:
	looks = {}
	art_meta = {}
	# File dữ liệu tính chỉ số BẮT BUỘC: thiếu thì mất toàn bộ chỉ số trang bị/nội tại/Kỳ Nguyên
	# và app hiển thị máu thấp hơn server rất nhiều (lỗi 3k vs 15k). Báo rõ thay vì bỏ qua im lặng.
	for req in ["res://data/calc.json", "res://data/mob_art.json"]:
		if not FileAccess.file_exists(req):
			push_error("THIEU FILE DU LIEU: %s — chay: node tools/export/export_calc.js va node tools/export/export_mobs.js" % req)
			printerr("THIEU FILE DU LIEU: ", req)
	var looks_v: Variant = _read_json("res://data/map_looks.json")
	if typeof(looks_v) == TYPE_DICTIONARY: looks = looks_v
	var mob_v: Variant = _read_json("res://data/mob_art.json")
	if typeof(mob_v) == TYPE_DICTIONARY: mob_art = mob_v
	var calc_v: Variant = _read_json("res://data/calc.json")
	if typeof(calc_v) == TYPE_DICTIONARY: calc = calc_v
	var meta_v: Variant = _read_json("res://assets/art/meta.json")
	if typeof(meta_v) == TYPE_DICTIONARY: art_meta = meta_v

## Diện mạo của một map (nền, sương, ánh sáng, thời tiết, cảnh trí). Trả {} nếu không có.
func look(map_id: String) -> Dictionary:
	var m: Variant = (looks.get("maps", {}) as Dictionary).get(map_id, {})
	return m if typeof(m) == TYPE_DICTIONARY else {}

## "awaken3" -> 3 (0 nếu không hợp lệ).
func awaken_tier_of(choice: Variant) -> int:
	var t := str(choice) if choice != null else ""
	if not t.begins_with("awaken"): return 0
	return int(t.substr(6))

func awaken(tier: int) -> Dictionary:
	return AWAKENS[tier - 1] if tier >= 1 and tier <= AWAKENS.size() else {}

const ROMAN := ["I", "II", "III", "IV", "V"]
## Thú đồng hành: bảng y hệt shared/data/pets/mounts.js của web.
## Thú đồng hành lớn theo cấp CHỦ: chỉ số tính ở Formulas.companion_base (PET_CURVE × hệ số loài, loài lấy từ các chỉ số dưới đây), cộng trang bị thú.
const MOUNTS := {
	"soi_xam": {"name": "Sói Xám", "look": "wolf", "tint": 0xb8c1cc, "hp": 2400, "mp": 60, "sta": 100, "atk": 180, "def": 150,
		"desc": "Sói đồng hành nhanh nhẹn, lao vào cắn mục tiêu."},
	"than_lan": {"name": "Thằn Lằn Đầm", "look": "lizard", "tint": 0xffffff, "hp": 2800, "mp": 60, "sta": 100, "atk": 170, "def": 190,
		"desc": "Thằn lằn đồng hành, dùng vuốt cào mục tiêu."},
	"soi_tuyet": {"name": "Sói Tuyết Bạc", "look": "wolf", "tint": 0xe5f3ff, "hp": 3000, "mp": 60, "sta": 100, "atk": 210, "def": 170,
		"desc": "Sói núi tuyết khỏe hơn, chuyên tấn công áp sát."},
	"hac_may": {"name": "Hắc Long", "look": "dragon", "tint": 0xffffff, "hp": 2200, "mp": 70, "sta": 110, "atk": 200, "def": 130,
		"desc": "Hắc long đồng hành, dùng vuốt và đuôi tấn công quái."},
	"ky_lan": {"name": "Dơi Huyết", "look": "bat", "tint": 0xffffff, "hp": 3400, "mp": 80, "sta": 110, "atk": 240, "def": 200,
		"desc": "Dơi huyết đồng hành, bay lượn và cắn mục tiêu."},
}

# ------------------------------------------------------------------ Linh thú / thú đồng hành / bóng ma (khớp shared/data/pets)
func _sub(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}

## Đã gục: nằm đó tới khi chủ trả MP gọi lại.
func _is_down(state: Dictionary) -> bool:
	if state.is_empty(): return false
	return bool(state.get("dead", false)) or (state.has("hp") and state["hp"] != null and float(state["hp"]) <= 0.0)

func mount_info(id: String) -> Dictionary:
	return _sub(_sub(calc, "MOUNT_INFO"), id)

## Thú đồng hành đang theo (mỗi lần 1 con), "" nếu không có.
func active_mount(pl: Dictionary) -> String:
	var sm: Variant = _sub(pl, "mounts").get("summoned", [])
	if typeof(sm) != TYPE_ARRAY or (sm as Array).is_empty(): return ""
	var id := str((sm as Array)[0])
	return id if MOUNTS.has(id) else ""

func mount_down(pl: Dictionary, id: String) -> bool:
	return _is_down(_sub(_sub(pl, "pets"), id))

## Nội tại của thú đang theo; thú gục thì không có.
func mount_passive(pl: Dictionary) -> Dictionary:
	var id := active_mount(pl)
	if id.is_empty() or mount_down(pl, id): return {}
	return _sub(mount_info(id), "passive")

func summon_choice(pl: Dictionary) -> String:
	var table := _sub(calc, "SUMMONS")
	var c := str(_sub(pl, "summons").get("choice", ""))
	if not table.has(c) and not table.is_empty(): c = str(table.keys()[0])
	return c

func summon_down(pl: Dictionary, id: String) -> bool:
	return _is_down(_sub(_sub(_sub(pl, "summons"), "states"), id))

func _summon_unit_level(pl: Dictionary, id: String) -> int:
	var un := _sub(_sub(_sub(pl, "summons"), "units"), id)
	var lv := int(un["lv"]) if un.get("lv", null) != null else 1
	return maxi(1, mini(maxi(1, int(pl.get("level", 1))), lv))

func _recall_base(level: int, cost_mul: float) -> float:
	var r := _sub(_sub(calc, "BALANCE"), "SUMMON_RECALL")
	return maxf(float(r.get("min", 40)), Formulas.ref("mp", float(level)) * float(r.get("mp", 0.1)) * cost_mul)

func summon_recall_cost(pl: Dictionary, id: String, cost_mul: float) -> int:
	return int(roundf(_recall_base(_summon_unit_level(pl, id), cost_mul)))

func mount_recall_cost(pl: Dictionary, cost_mul: float) -> int:
	return int(roundf(_recall_base(maxi(1, int(pl.get("level", 1))), cost_mul) * float(_sub(calc, "BALANCE").get("PET_RECALL", 0.5))))

func shadow_level(soul: Dictionary) -> int:
	if soul.get("lv", null) != null: return maxi(1, int(floorf(float(soul["lv"]))))
	return maxi(1, int(_sub(soul, "stats").get("level", 1)))

func _shadow_mp(soul: Dictionary, rate_key: String, cost_mul: float) -> float:
	var mon := _sub(_sub(calc, "FUSION_MON"), str(soul.get("monster", "")))
	if mon.is_empty(): return 0.0
	var c := _sub(_sub(calc, "BALANCE"), "SHADOW_COST")
	var grade_mul := 1.0 if str(mon.get("grade", "normal")) == "normal" else float(c.get("elite", 1.5))
	return Formulas.ref("mp", float(shadow_level(soul))) * float(c.get(rate_key, 0.0)) * grade_mul * cost_mul

func shadow_summon_cost(soul: Dictionary, cost_mul: float) -> int:
	return maxi(1, int(roundf(_shadow_mp(soul, "summon", cost_mul))))

## MP duy trì mỗi giây.
func shadow_upkeep(soul: Dictionary, cost_mul: float) -> float:
	return _shadow_mp(soul, "upkeep", cost_mul)

## Các bóng trong đội hình (còn sống hoặc đã gục).
func shadow_team(pl: Dictionary) -> Array:
	var sh := _sub(pl, "shadows")
	var act: Variant = sh.get("active", [])
	var out: Array = []
	if typeof(act) != TYPE_ARRAY: return out
	for i in range(mini((act as Array).size(), 7)):
		for soul in sh.get("roster", []):
			if typeof(soul) == TYPE_DICTIONARY and int((soul as Dictionary).get("uid", -1)) == int((act as Array)[i]):
				out.append(soul)
				break
	return out

func shadow_any_down(pl: Dictionary) -> bool:
	for soul in shadow_team(pl):
		if bool((soul as Dictionary).get("dead", false)): return true
	return false

func shadow_dismiss(pl: Dictionary) -> void:
	var sh := _sub(pl, "shadows")
	if sh.is_empty(): return
	sh["enabled"] = false
	for soul in sh.get("roster", []):
		if typeof(soul) == TYPE_DICTIONARY:
			(soul as Dictionary).erase("hp")
			(soul as Dictionary).erase("dead")

## Một con thú đồng hành ({} nếu không có).
func mount(id: String) -> Dictionary:
	var v: Variant = MOUNTS.get(id, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}

## Tên hiển thị của thú; rơi về tên quái rồi mới tới mã.
func mount_name(id: String) -> String:
	var m := mount(id)
	if not m.is_empty(): return str(m.get("name", id))
	var mon := monster(id)
	if not mon.is_empty(): return str(mon.get("name", id))
	return id
