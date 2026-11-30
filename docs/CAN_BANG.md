# Cân bằng: app đọc từ đâu

Từ nhánh web `can-bang-thong-nhat`, mọi chỉ số quái, trang bị, thú, bóng ma, vàng và đá đều **sinh từ `shared/balance.js` của web**.
App không tự tính các số này; nó đọc dữ liệu đã xuất và port đúng các công thức bên dưới (`src/logic/Formulas.gd`).

## Quy trình đồng bộ khi web đổi cân bằng

```powershell
node D:\Source\AnPhong\server\tools\export-gamedata.js
node D:\Source\AnPhong-App\tools\export\split_gamedata.js
node D:\Source\AnPhong-App\tools\export\export_calc.js
node D:\Source\AnPhong-App\tools\export\export_quests.js
node D:\Source\AnPhong-App\tools\tests\gen_calc_cases.js
node D:\Source\AnPhong-App\tools\tests\gen_balance_cases.js
godot --headless --path D:\Source\AnPhong-App --script res://tools/tests/calc_check.gd
godot --headless --path D:\Source\AnPhong-App --script res://tools/tests/balance_check.gd
```

Cả hai script Godot phải báo `lech=0`. `calc_check` so `Game.recalc_stats` với `G.calcStats` (125 ca); `balance_check` so các hàm trong bảng dưới với web (219 phép so).

## Dữ liệu và hàm tương ứng

| Việc | Hàm GDScript | Nguồn dữ liệu |
|---|---|---|
| Chỉ số chuẩn theo cấp | `Formulas.ref(key, lv)` | `calc.BALANCE.REF` |
| Chỉ số nhân vật | `Game.recalc_stats` (gốc = REF × BASE_FRAC × `SCHOOLS[...].role`; điểm tiềm năng = `POINT` × REF) | `SCHOOLS`, `calc.BALANCE` |
| Sát thương chí mạng | `stats.critDmg`, `CombatSystem` (hệ số + critDmg/100) | dòng phụ `critdmg` |
| Đồ sau nâng cấp | `Formulas.upgrade_mul(item_level, plus)` | `calc.BALANCE.UPGRADE_PER_PLUS` |
| Phí nâng cấp, đá | `Formulas.upgrade_cost`, `stone_total`, `stone_shop_price` | `UPGRADE_KILLS`, `STONE_MUL`, `STONE_VALUE`, `GOLD` |
| Phí dịch chuyển, tẩy điểm | `Formulas.teleport_cost`, `reset_cost` | `GOLD` |
| Máu thật và kinh nghiệm quái | `Formulas.mon_hp_total`, `mon_exp` | `MONSTERS` (đã sinh), `GRADE`, `GRADE_RAMP`, `EXP_POW` |
| Thú đồng hành | `Formulas.companion_base` | `PET_CURVE`, `COMPANION_FRAC`, `calc.MOUNT_STATS` |
| Bóng ma, dung hợp | `Formulas.shadow_stats`, `Game._fusion_bonus` | `SHADOW_FRAC`, `calc.FUSION_MON` |
| Biến hình | `FormSystem._mp_drain`, hồi chiêu `player.formCdUntil` | `AWAKENS[*].drainPct`, `cd` |

`MONSTERS`, `ITEMS`, `SCHOOLS` đã chứa số liệu sinh sẵn; app chỉ đọc, không tự tính lại chỉ số quái hay chỉ số đồ.

## Chiến đấu do server tính

Khi server báo `combat: 2` trong `hello` (`Socket.combat`), app chỉ gửi ý định (`swing`, `cast`, `hit` không mang sát thương) và dựng
trạng thái từ `ps`, `pb`, `php`, `pdie`, `pheal`, `ast`, `pslow`, `form_end` (xử lý ở `LifeSystem.on_server_msg`).
Chi tiết giao thức: `D:\Source\AnPhong\docs\chien-dau-server.md`. Kiểm thử: `tools/tests/svcombat_test.gd`.
