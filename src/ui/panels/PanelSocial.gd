extends "res://src/ui/panels/PanelBase.gd"
## Đội, khu, chợ người chơi, giao dịch (build_social, build_trade). Dùng chung trạng thái/hàm trợ giúp qua PanelBase; hub = GamePanels.gd.

var social_tab := "near"

var _social_data_requested := false   # chợ/khu: gửi request đúng 1 lần mỗi lần mở từ NPC
var _khu_scroll := -1                 # vị trí cuộn của bảng khu; panel dựng lại thì khôi phục (-1 = cuộn tới khu đang ở)

var market_tab := "buy"

var market_sel_uid := ""


var market_q := ""

var market_sort := "price_asc"

var market_page := 0

func _class_name(sc: String) -> String:
	var d: Dictionary = Data.school(sc)
	return str(d.get("name", "Tập sự")) if not d.is_empty() else "Tập sự"

func _player_row(info: Dictionary, buttons: Array) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var col := _vb(0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(T.label(str(info.get("name", "?")), T.FS_M, T.C_TEXT, true))
	col.add_child(T.label("Lv %d · %s" % [int(info.get("lv", 1)), _class_name(str(info.get("sc", "")))], T.FS_S, T.C_MUTED))
	h.add_child(col)
	for b in buttons: h.add_child(b)
	# Hang phang: khong vien vang, khong nen xanh cho o bat/tat.
	return h

func _soc_tab(t: String) -> void:
	social_tab = t
	if t == "khu": Socket.send_chlist()
	if t == "market": _market_refresh()
	refresh()

func _market_refresh() -> void:
	if market_tab == "buy":
		Net.action("market_browse", {"q": market_q, "sort": market_sort, "page": market_page})
	elif market_tab == "mine":
		Net.action("market_mine", {})

func build_social() -> Control:
	var vb := _vb(8)
	# Chợ / chọn khu chỉ mở từ NPC (NpcDialog truyền tab qua ctx_extra). Menu Xã hội
	# tự nó chỉ có Quanh đây / Đội, nên mọi refresh không có extra thì về lại "near".
	if ctx_extra.has("tab"):
		var wanted := str(ctx_extra["tab"])
		ctx_extra.erase("tab")
		social_tab = wanted if wanted in ["near", "party", "khu", "market"] else "near"
		_social_data_requested = false   # NPC vừa mở panel: cho gửi request dữ liệu lần đầu
	else:
		if social_tab not in ["near", "party"]: social_tab = "near"
	# Tab khu/chợ là NPC-only: hiện nội dung tương ứng nhưng không đưa vào thanh segmented.
	if social_tab == "khu":
		if not _social_data_requested:
			Socket.send_chlist()
			_social_data_requested = true
			_khu_scroll = -1   # mở mới từ NPC: cuộn tới khu đang ở
		return _build_khu()
	if social_tab == "market":
		if not _social_data_requested:
			_market_refresh()
			_social_data_requested = true
		vb.add_child(T.heading("Chợ người chơi", T.C_GOLD))
		_social_market(vb)
		return W.fill(vb)
	vb.add_child(W.segmented([["near", "Quanh đây"], ["party", "Đội"]], social_tab, _soc_tab))
	if social_tab == "party": _social_party(vb)
	else: _social_near(vb)
	return vb

func _social_near(vb: VBoxContainer) -> void:
	if Social.nearby.is_empty():
		vb.add_child(_empty("Chưa có người chơi nào cùng bản đồ.", "social"))
		return
	for id in Social.nearby.keys():
		var info: Dictionary = Social.nearby[id]
		var pid: int = int(id)
		var btns: Array = []
		if not _is_mate(pid):
			btns.append(W.action_button("Mời đội", func(): Socket.send_party("inv", {"to": pid}); host.toast("Đã gửi lời mời đội")))
		btns.append(W.action_button("Giao dịch", func(): Socket.send_trade("inv", {"to": pid}); host.toast("Đã gửi lời mời giao dịch")))
		vb.add_child(_player_row(info, btns))

func _is_mate(pid: int) -> bool:
	for m in Social.party.get("members", []):
		if typeof(m) == TYPE_DICTIONARY and int(m.get("id", 0)) == pid: return true
	return false

func _social_party(vb: VBoxContainer) -> void:
	if not Social.in_party():
		vb.add_child(_empty("Bạn chưa ở trong đội.\nMời người chơi ở tab Quanh đây. Chat đội: /p nội dung.", "social"))
		return
	var members: Array = Social.party.get("members", [])
	var lead: int = int(Social.party.get("leader", 0))
	var iam_lead := lead == Socket.my_id
	vb.add_child(W.chip_row([["%d/5 thành viên" % members.size(), T.C_GOLD]]))
	for m in members:
		if typeof(m) != TYPE_DICTIONARY: continue
		var mid: int = int(m.get("id", 0))
		var inner := _vb(4)
		var head := HBoxContainer.new()
		var nm := T.label(("★ " if mid == lead else "") + str(m.get("name", "?")), T.FS_M, T.C_GOLD if mid == lead else T.C_TEXT, true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(nm)
		var st := "Lv %d · %s" % [int(m.get("lv", 1)), _class_name(str(m.get("sc", "")))]
		if not bool(m.get("on", true)): st += " · mất kết nối"
		if bool(m.get("dead", false)): st += " · đã gục"
		head.add_child(T.label(st, T.FS_S, T.C_MUTED))
		inner.add_child(head)
		inner.add_child(W.bar("HP", int(m.get("hp", 0)) if bool(m.get("on", true)) else 0, 100, T.C_RED))
		if iam_lead and mid != Socket.my_id:
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 8)
			var b1 := W.action_button("Nhường trưởng", func(): Socket.send_party("lead", {"id": mid}))
			var b2 := W.action_button("Đuổi", func(): Socket.send_party("kick", {"id": mid}))
			b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb.add_child(b1); hb.add_child(b2)
			inner.add_child(hb)
		vb.add_child(W.card_row(inner))
	vb.add_child(W.action_button("Rời đội", func(): Socket.send_party("leave")))

# ---------------------------------------------------------------- Chọn khu (NPC Dẫn khu)
# Bố cục: thẻ "đang ở khu nào" + hai nút vào nhanh + chú giải màu + lưới 5 cột (mỗi ô một khu, có thanh đông đúc) trong vùng cuộn.
# Ô nhỏ gọn nên 30 khu chỉ cần cuộn nhẹ; vị trí cuộn được giữ qua mỗi lần dựng lại panel.
const KHU_COLS := 5
const KHU_CELL_H := 46

## Trạng thái đông đúc: [nhãn, màu]. Đầy: đỏ; đông (>= 70%): vàng; còn chỗ: xanh lá; vắng: xanh dương.
func _khu_state(n: int, cap: int) -> Array:
	if n >= cap: return ["Đầy", T.C_RED]
	if float(n) >= float(cap) * 0.7: return ["Đông", T.C_GOLD]
	if n > 0: return ["Còn chỗ", T.C_GREEN]
	return ["Vắng", T.C_BLUE]

func _khu_pick(n: int) -> void:
	Socket.send_channel(n)
	host.toast("Đang chuyển sang Khu %d…" % n)
	host.close_panel()

## Một ô khu: nút phẳng, bên trong tên khu, thanh đông đúc và số người. mouse_filter của phần tử con = bỏ qua để kéo cuộn không bị nuốt.
func _khu_cell(n: int, c: int, cap: int, here: bool) -> Button:
	var st := _khu_state(c, cap)
	var col: Color = st[1]
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, KHU_CELL_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	b.focus_mode = Control.FOCUS_NONE
	var full := c >= cap
	var bg := Color(col, 0.20) if here else Color(0.098, 0.121, 0.184, 0.96)
	var border := T.C_GOLD if here else Color(col, 0.55 if not full else 0.35)
	var sb := T.sb(bg, border, 2 if here else 1, T.R_M, 4)
	for k in ["normal", "hover", "pressed", "disabled", "focus"]: b.add_theme_stylebox_override(k, sb)
	var pressed_sb := T.sb(Color(col, 0.30), T.C_GOLD, 2, T.R_M, 4)
	b.add_theme_stylebox_override("pressed", pressed_sb)
	b.disabled = here or full
	b.pressed.connect(func(): _khu_pick(n))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := T.label("Khu %d" % n, T.FS_S, T.C_GOLD if here else (T.C_MUTED if full else T.C_TEXT), true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(t)
	var bar := ProgressBar.new()
	bar.min_value = 0.0; bar.max_value = float(maxi(1, cap)); bar.value = float(c)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 5)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", T.sb(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 2, 0))
	bar.add_theme_stylebox_override("fill", T.sb(col, Color(0, 0, 0, 0), 0, 2, 0))
	var bw := MarginContainer.new()
	bw.add_theme_constant_override("margin_left", 8); bw.add_theme_constant_override("margin_right", 8)
	bw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bw.add_child(bar)
	v.add_child(bw)
	var cnt := T.label("%d/%d" % [c, cap], 11, T.C_GOLD if here else T.C_MUTED)
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(cnt)
	b.add_child(v)
	return b

func _khu_legend() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	for e in [["Vắng", T.C_BLUE], ["Còn chỗ", T.C_GREEN], ["Đông", T.C_GOLD], ["Đầy", T.C_RED]]:
		var dot := ColorRect.new()
		dot.color = e[1]
		dot.custom_minimum_size = Vector2(9, 9)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		item.add_child(dot)
		var lt := T.label(str(e[0]), 11, T.C_MUTED)
		lt.autowrap_mode = TextServer.AUTOWRAP_OFF
		item.add_child(lt)
		h.add_child(item)
	return h

func _build_khu() -> Control:
	var vb := _vb(8)
	var ch: Dictionary = Social.channels
	if ch.is_empty():
		vb.add_child(T.heading("Chọn khu", T.C_GOLD))
		vb.add_child(_empty("Đang tải danh sách khu…", "map"))
		return vb
	var cur: int = int(ch.get("cur", 1))
	var cap: int = maxi(1, int(ch.get("cap", 20)))
	var entries: Array = []   # [n, c]
	for e in ch.get("list", []):
		if typeof(e) == TYPE_ARRAY and (e as Array).size() >= 2: entries.append([int(e[0]), int(e[1])])
	var cur_n := 0
	for e in entries:
		if int(e[0]) == cur: cur_n = int(e[1])
	# --- Thẻ khu hiện tại + hai nút vào nhanh (cố định, không cuộn)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var info := _vb(0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := T.label("Khu %d" % cur, T.FS_L, T.C_GOLD, true)
	head.autowrap_mode = TextServer.AUTOWRAP_OFF
	info.add_child(head)
	var mname := str(ch.get("map", ""))
	var sub := T.label("%s%d/%d người" % [(W.map_name(mname) + " · ") if not mname.is_empty() else "", cur_n, cap], 12, T.C_MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_OFF
	sub.clip_text = true
	info.add_child(sub)
	top.add_child(info)
	# Vào nhanh: khu vắng nhất còn chỗ (ưu tiên số nhỏ) / khu đông nhất còn chỗ (để gặp người khác)
	var quiet := -1; var quiet_c := 1 << 30
	var busy := -1; var busy_c := -1
	for e in entries:
		var n2: int = e[0]; var c2: int = e[1]
		if n2 == cur or c2 >= cap: continue
		if c2 < quiet_c: quiet_c = c2; quiet = n2
		if c2 > busy_c: busy_c = c2; busy = n2
	var bq := T.button("Khu vắng" if quiet < 0 else "Khu vắng · %d" % quiet, Vector2(0, 38))
	bq.disabled = quiet < 0
	bq.pressed.connect(func(): _khu_pick(quiet))
	var bb := T.button("Khu đông" if busy < 0 else "Khu đông · %d" % busy, Vector2(0, 38))
	bb.disabled = busy < 0
	bb.pressed.connect(func(): _khu_pick(busy))
	top.add_child(bq)
	top.add_child(bb)
	vb.add_child(W.card_row(top))
	# --- Lưới các khu trong vùng cuộn
	var sc := TouchScroll.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var body := _vb(8)
	var g := _grid(KHU_COLS)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for e in entries:
		g.add_child(_khu_cell(int(e[0]), int(e[1]), cap, int(e[0]) == cur))
	body.add_child(g)
	# Chú giải màu + ghi chú nằm cuối vùng cuộn để lưới các khu chiếm tối đa chỗ nhìn
	body.add_child(_khu_legend())
	var note := T.label("Mỗi khu tối đa %d người, có quái riêng. Cùng đội muốn đi chung thì vào cùng một khu." % cap, 11, T.C_FAINT)
	body.add_child(note)
	sc.add_child(body)
	vb.add_child(sc)
	# Khôi phục / đặt vị trí cuộn sau khi bố cục xong (panel dựng lại mỗi khi có gói mới, không được nhảy về đầu)
	var row_h := float(KHU_CELL_H + 6)
	var want := _khu_scroll
	if want < 0:
		var idx := 0
		for i in range(entries.size()):
			if int(entries[i][0]) == cur: idx = i
		want = maxi(0, int(floorf(float(idx) / float(KHU_COLS)) * row_h - row_h))
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null:
		for _i in 2:
			await_frame_then(loop, func():
				if is_instance_valid(sc): sc.scroll_vertical = want)
	sc.get_v_scroll_bar().value_changed.connect(func(v: float): _khu_scroll = int(v))
	return W.fill(vb)

## Chạy cb ở khung kế tiếp (RefCounted không có get_tree).
func await_frame_then(loop: SceneTree, cb: Callable) -> void:
	loop.process_frame.connect(cb, CONNECT_ONE_SHOT)
func _time_left(ms: float) -> String:
	var h := int(ms / 3600000.0)
	var m := int(fmod(ms, 3600000.0) / 60000.0)
	return "%dg%dp" % [h, m] if h > 0 else "%dp" % m

func _listing_row(l: Dictionary, mine: bool) -> Control:
	var inst: Dictionary = l.get("inst", {}) if typeof(l.get("inst", {})) == TYPE_DICTIONARY else {}
	var iid := str(inst.get("id", l.get("item", "")))
	var d: Dictionary = Data.item(iid)
	var now := Time.get_unix_time_from_system() * 1000.0
	var left: String
	if bool(l.get("expired", false)): left = "hết hạn"
	elif str(l.get("status", "")) == "sold": left = "đã bán"
	else: left = "còn " + _time_left(maxf(0.0, float(l.get("expires", now)) - now))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(W.item_cell(iid, int(inst.get("qty", 1)), false, Callable(), ("+%d" % int(inst.get("plus", 0))) if int(inst.get("plus", 0)) > 0 else ""))
	var col := _vb(0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_child(T.label(str(d.get("name", iid)), T.FS_M, T.C_TEXT, true))
	var sub := "Cấp %d · %s" % [int(l.get("level", 1)), left]
	if not mine: sub = "%s · %s" % [str(l.get("seller", "")), sub]
	col.add_child(T.label(sub, T.FS_S, T.C_MUTED))
	h.add_child(col)
	var price := T.label("%s xu" % W.fmt_num(int(l.get("price", 0))), T.FS_M, T.C_GOLD, true)
	price.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(price)
	var lid: int = int(l.get("id", 0))
	if mine:
		if str(l.get("status", "")) == "active":
			h.add_child(W.action_button("Lấy lại" if bool(l.get("expired", false)) else "Huỷ", func(): Net.action("market_cancel", {"id": lid}); Net.action("market_mine", {})))
	else:
		var key := "L%d" % lid
		if confirm_buy == key:
			h.add_child(W.action_button("Chắc chắn?", func(): confirm_buy = ""; Net.action("market_buy", {"id": lid}); _market_refresh()))
		else:
			h.add_child(W.action_button("Mua", func(): confirm_buy = key; refresh()))
	# Hang phang: khong vien vang, khong nen xanh cho o bat/tat.
	return h

func _social_market(vb: VBoxContainer) -> void:
	vb.add_child(_gold_row(p(), false))
	vb.add_child(W.segmented([["buy", "Mua"], ["sell", "Đăng bán"], ["mine", "Tin của tôi"]], market_tab, func(t): market_tab = t; market_sel_uid = ""; confirm_buy = ""; _market_refresh(); refresh()))
	match market_tab:
		"buy":
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var le := LineEdit.new()
			le.placeholder_text = "Tìm theo tên"
			le.text = market_q
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			le.custom_minimum_size = Vector2(0, 40)
			le.text_submitted.connect(func(t): market_q = t; market_page = 0; _market_refresh())
			row.add_child(le)
			row.add_child(W.action_button("Tìm", func(): market_q = le.text; market_page = 0; _market_refresh()))
			var sort_btn := W.action_button("Giá ↑" if market_sort == "price_asc" else ("Giá ↓" if market_sort == "price_desc" else "Mới"), func():
				market_sort = "price_desc" if market_sort == "price_asc" else ("new" if market_sort == "price_desc" else "price_asc")
				market_page = 0; _market_refresh(); refresh())
			row.add_child(sort_btn)
			vb.add_child(row)
			var br: Dictionary = Social.browse
			var list: Array = br.get("list", [])
			if list.is_empty(): vb.add_child(_empty("Chưa có món nào đang bán.\nChợ chỉ mở khi bạn đứng trong làng.", "shop"))
			for l in list:
				if typeof(l) == TYPE_DICTIONARY: vb.add_child(_listing_row(l, false))
			var per: int = maxi(1, int(br.get("per", 20)))
			var pages: int = maxi(1, int(ceil(float(int(br.get("total", 0))) / float(per))))
			var pg := HBoxContainer.new()
			pg.add_theme_constant_override("separation", 8)
			var prev := W.action_button("‹", func(): market_page = maxi(0, market_page - 1); _market_refresh(), market_page <= 0)
			var nxt := W.action_button("›", func(): market_page += 1; _market_refresh(), market_page + 1 >= pages)
			prev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pg.add_child(prev)
			var pl := T.label("Trang %d/%d" % [market_page + 1, pages], T.FS_S, T.C_MUTED)
			pl.autowrap_mode = TextServer.AUTOWRAP_OFF
			pg.add_child(pl)
			pg.add_child(nxt)
			vb.add_child(pg)
		"sell":
			vb.add_child(T.label("Chạm một món trong túi rồi đặt giá. Thuế 5% khi bán được, tin tồn tại 48 giờ.", T.FS_S, T.C_MUTED))
			var g := _grid(7)
			for e in p().get("bag", []):
				if typeof(e) != TYPE_DICTIONARY: continue
				var d: Dictionary = Data.item(str(e.get("id", "")))
				if str(d.get("kind", "")) == "quest": continue
				var uid := str(e.get("uid", ""))
				g.add_child(W.item_cell(str(e.get("id", "")), int(e.get("n", e.get("qty", 1))), market_sel_uid == uid, func(): market_sel_uid = uid; refresh()))
			vb.add_child(g)
			if market_sel_uid != "":
				var e2 := _bag_entry(market_sel_uid)
				if not e2.is_empty():
					var inner := _vb(6)
					inner.add_child(T.label("Đăng bán: " + W.item_name(str(e2.get("id", ""))), T.FS_M, T.C_GOLD, true))
					var pr := HBoxContainer.new()
					pr.add_theme_constant_override("separation", 8)
					var price_le := LineEdit.new()
					price_le.placeholder_text = "Giá (xu)"
					price_le.custom_minimum_size = Vector2(0, 40)
					price_le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					price_le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
					pr.add_child(price_le)
					var qty_all: int = int(e2.get("qty", e2.get("n", 1)))
					var is_stack := bool(Data.item(str(e2.get("id", ""))).get("stack", false))
					if is_stack and qty_all > 1:
						var qty_le := LineEdit.new()
						qty_le.text = str(qty_all)
						qty_le.placeholder_text = "Số lượng"
						qty_le.custom_minimum_size = Vector2(90, 40)
						qty_le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
						pr.add_child(qty_le)
						pr.set_meta("qty_le", qty_le)
					pr.add_child(W.action_button("Đăng bán", func():
						var pv := int(price_le.text.to_int())
						if pv < 1: host.toast("Nhập giá hợp lệ", "warn"); return
						var sq := qty_all
						if pr.has_meta("qty_le"):
							sq = mini(maxi(1, (pr.get_meta("qty_le") as LineEdit).text.to_int()), qty_all)
						Net.action("market_list", {"uid": int(market_sel_uid), "qty": sq, "price": pv})
						market_sel_uid = ""; refresh()))
					inner.add_child(pr)
					vb.add_child(W.card_row(inner))
		_:
			var ml: Array = Social.mine.get("list", [])
			if ml.is_empty(): vb.add_child(_empty("Bạn chưa đăng bán món nào.", "shop"))
			for l2 in ml:
				if typeof(l2) == TYPE_DICTIONARY: vb.add_child(_listing_row(l2, true))

func _trade_side(s: Dictionary, title: String, mine: bool) -> Control:
	var inner := _vb(6)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ttl := T.label(title + ("  [đã khoá]" if bool(s.get("locked", false)) else ""), T.FS_M, T.C_GREEN if bool(s.get("locked", false)) else T.C_GOLD, true)
	ttl.autowrap_mode = TextServer.AUTOWRAP_OFF
	ttl.clip_text = true
	inner.add_child(ttl)
	var g := _grid(4)
	var items: Array = s.get("items", [])
	for e in items:
		if typeof(e) != TYPE_DICTIONARY: continue
		var uid: int = int(e.get("uid", 0))
		g.add_child(W.item_cell(str(e.get("id", "")), int(e.get("qty", 1)), false, func(): if mine: _trade_unset(uid), ("+%d" % int(e.get("plus", 0))) if int(e.get("plus", 0)) > 0 else ""))
	if items.is_empty(): inner.add_child(T.label("Chưa đặt gì", T.FS_S, T.C_MUTED))
	inner.add_child(g)
	if mine:
		var gr := HBoxContainer.new()
		gr.add_theme_constant_override("separation", 6)
		var xl := T.label("Xu", T.FS_S, T.C_MUTED)
		xl.autowrap_mode = TextServer.AUTOWRAP_OFF
		gr.add_child(xl)
		var le := LineEdit.new()
		le.text = str(int(s.get("gold", 0)))
		le.custom_minimum_size = Vector2(0, 38)
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
		le.text_submitted.connect(func(t): _trade_push(_trade_items(), maxi(0, t.to_int())))
		le.focus_exited.connect(func(): if le.text.to_int() != int(s.get("gold", 0)): _trade_push(_trade_items(), maxi(0, le.text.to_int())))
		gr.add_child(le)
		inner.add_child(gr)
	else:
		inner.add_child(T.label("Xu: %s" % W.fmt_num(int(s.get("gold", 0))), T.FS_S, T.C_GOLD))
	var card := W.card_row(inner)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(230, 0)
	return card

func _trade_items() -> Array:
	var out: Array = []
	for e in (Social.trade.get("me", {}) as Dictionary).get("items", []):
		if typeof(e) == TYPE_DICTIONARY: out.append({"uid": int(e.get("uid", 0)), "qty": int(e.get("qty", 1))})
	return out

func _trade_push(items: Array, gold: int) -> void:
	Socket.send_trade("set", {"items": items, "gold": gold})

func _trade_unset(uid: int) -> void:
	var items := _trade_items().filter(func(i): return int(i["uid"]) != uid)
	_trade_push(items, int((Social.trade.get("me", {}) as Dictionary).get("gold", 0)))

func build_trade() -> Control:
	var vb := _vb(8)
	if not Social.in_trade():
		vb.add_child(_empty("Không có giao dịch nào đang mở.", "bag"))
		return vb
	var me: Dictionary = Social.trade.get("me", {})
	var them: Dictionary = Social.trade.get("them", {})
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 8)
	cols.add_child(_trade_side(me, "Bạn đưa", true))
	cols.add_child(_trade_side(them, "%s đưa" % str(them.get("name", "?")), false))
	vb.add_child(cols)
	var locked := bool(me.get("locked", false))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var lk := W.action_button("Bỏ khoá" if locked else "Khoá", func(): Socket.send_trade("lock", {"on": not locked}))
	lk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(lk)
	var cn := W.action_button("Huỷ giao dịch", func(): Socket.send_trade("cancel"))
	cn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(cn)
	vb.add_child(hb)
	vb.add_child(T.label("Mọi thay đổi bỏ khoá cả hai bên. Khi cả hai cùng khoá, giao dịch được thực hiện.", T.FS_S, T.C_MUTED))
	vb.add_child(W.section_label("Túi của bạn (chạm để đặt vào, tối đa 8 món)"))
	var offered := {}
	for i in _trade_items(): offered[int(i["uid"])] = true
	var g := _grid(8)
	for e in p().get("bag", []):
		if typeof(e) != TYPE_DICTIONARY: continue
		var d: Dictionary = Data.item(str(e.get("id", "")))
		var uid: int = int(e.get("uid", 0))
		if offered.has(uid) or str(d.get("kind", "")) == "quest": continue
		var qty: int = int(e.get("n", e.get("qty", 1)))
		g.add_child(W.item_cell(str(e.get("id", "")), qty, false, func():
			var items := _trade_items()
			if items.size() >= 8: host.toast("Tối đa 8 món", "warn"); return
			items.append({"uid": uid, "qty": qty})
			_trade_push(items, int(me.get("gold", 0)))))
	vb.add_child(g)
	return vb
