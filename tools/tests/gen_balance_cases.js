// Sinh .balance_cases.json: giá trị kỳ vọng của các công thức cân bằng (shared/balance.js) để tools/tests/balance_check.gd so với Formulas.gd.
//   node D:\Source\AnPhong-App\tools\tests\gen_balance_cases.js
const fs = require('fs');
const G = require('D:/Source/AnPhong/shared');

const out = { upgrade: [], mul: [], stones: [], gold: [], mon: [], shadow: [], companion: [], misc: [] };

for (const lv of [1, 10, 25, 55, 75, 100]) {
  for (const plus of [0, 3, 6, 11]) out.upgrade.push({ plus, level: lv, expected: G.upgradeCost(plus, lv) });
  for (const plus of [0, 6, 12]) out.mul.push({ plus, level: lv, expected: G.upgradeMul(lv, plus) });
  out.gold.push({ level: lv, gold: G.goldPerKill(lv), tele: G.teleportCost(lv), reset: G.resetPointsCost(lv), stone: G.stoneShopPrice('da_cuong_hoa', lv), stone_cao: G.stoneShopPrice('da_cuong_hoa_cao', lv) });
}

out.stones.push({ bag: [{ id: 'da_cuong_hoa', qty: 7 }, { id: 'da_cuong_hoa_trung', qty: 2 }, { id: 'da_cuong_hoa_cao', n: 1 }, { id: 'binh_mau_nho', qty: 99 }], expected: 7 + 6 + 9 });

// Quái: máu thật và kinh nghiệm theo hạng (thường, tinh anh, thủ lĩnh, trùm, trùm cuối)
const pick = (f) => Object.entries(G.MONSTERS).find(([, d]) => !d.passive && f(d));
for (const f of [(d) => !d.boss && !d.leader && !d.elite && d.level >= 50, (d) => d.elite && d.level < 40, (d) => d.leader && d.level < 40, (d) => d.leader && d.level > 80, (d) => d.boss && !d.finalBoss && d.level < 20, (d) => d.boss && d.level >= 90, (d) => d.finalBoss]) {
  const e = pick(f);
  if (!e) continue;
  out.mon.push({ id: e[0], def: { level: e[1].level, hp: e[1].hp, exp: e[1].exp, boss: !!e[1].boss, leader: !!e[1].leader, elite: !!e[1].elite, finalBoss: !!e[1].finalBoss }, hp: G.monHp(e[1]), exp: G.monExp(e[1]) });
}

// Bóng ma
for (const id of ['linh_giao_hn', 'bong_do', 'dai_thach_nhan']) {
  const d = G.MONSTERS[id];
  if (!d) continue;
  for (const lv of [10, 50, 100]) out.shadow.push({ monster: id, mon: { level: d.level, grade: G.gradeOf(d) }, lv, expected: G.shadowStats({ monster: id, lv, stats: {} }, null) });
}

// Thú đồng hành
for (const id of Object.keys(G.MOUNTS)) for (const lv of [1, 40, 100]) {
  const s = G.companionStats({ level: lv }, id);
  out.companion.push({ id, level: lv, expected: { maxHp: s.maxHp, maxMp: s.maxMp, maxSta: s.maxSta, atk: s.atk, def: s.def } });
}

out.misc.push({ ref: ['hp', 'atk', 'def', 'mp'].map((k) => [k, 7, G.ref(k, 7)]).concat([['hp', 100, G.ref('hp', 100)], ['atk', 250, G.ref('atk', 250)]]) });
fs.writeFileSync('D:/Source/AnPhong-App/.balance_cases.json', JSON.stringify(out));
console.log('balance cases', Object.entries(out).map(([k, v]) => k + '=' + v.length).join(' '));
