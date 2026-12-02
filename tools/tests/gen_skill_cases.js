// Sinh .skill_cases.json: kết quả của các luật kỹ năng ở server (shared/) để tools/tests/skill_rules_check.gd đối chiếu với Data.gd.
//   node D:\Source\AnPhong-App\tools\tests\gen_skill_cases.js
// Phủ: giới hạn học (skill_cap / used_skill_slots), kỹ năng mượn từ trang bị (gear_skill), nhiệm vụ học kỹ năng (side_available),
// điều kiện khảm / tháo và phí (smith_*).
const fs = require('fs');
const G = require('D:/Source/AnPhong/shared');

const stepOf = (id) => G.QUESTS.findIndex((q) => q.id === id);
const mkPlayer = (school, level, extra = {}) => Object.assign({
  school, level, quest: { step: stepOf('c5q1'), state: 'none', progress: {} }, side: { done: [], active: {} },
  skills: {}, skillExpand: { normal: 0, ult: 0 }, equip: {}, bag: [],
}, extra);
const normals = (school) => Object.keys(G.SKILLS).filter((id) => { const s = G.SKILLS[id]; return !s.ult && !s.superUlt && (s.evolutionKey ? s.evolutionKey === school : s.school === school); })
  .sort((a, b) => G.SKILLS[a].level - G.SKILLS[b].level);
const ults = (school) => Object.keys(G.SKILLS).filter((id) => { const s = G.SKILLS[id]; return s.ult && !s.superUlt && G.ultFits({ school }, s); });

const out = { gear: [], caps: [], side: [], block: [], cost: [], reward: [], gate: [], streak: [] };

// ---- Giới hạn học
for (const [expN, expU] of [[0, 0], [1, 0], [2, 1], [9, 9], [0, 1]]) {
  const p = mkPlayer('phap_su', 50, { skillExpand: { normal: expN, ult: expU } });
  const learnedN = normals('phap_su').slice(0, 4);
  const learnedU = ults('phap_su').slice(0, 2);
  for (const id of learnedN.concat(learnedU)) p.skills[id] = 3;
  out.caps.push({ player: p, capN: G.skillCap(p, false), capU: G.skillCap(p, true), usedN: G.usedSkillSlots(p, false), usedU: G.usedSkillSlots(p, true) });
}

// ---- Kỹ năng mượn từ trang bị
const gear = (id, extra = {}) => Object.assign({ id, q: 3, roll: 1, aff: [], plus: 0 }, extra);
const hat = Object.keys(G.ITEMS).find((id) => G.ITEMS[id].slot === 'mu' && !G.ITEMS[id].desc);
const ao = Object.keys(G.ITEMS).find((id) => G.ITEMS[id].slot === 'ao' && !G.ITEMS[id].desc);
const gearCases = [
  ['không có gì', {}, 40],
  ['khảm hl1 ở mũ', { mu: gear(hat, { socketSkill: 'hl1' }) }, 40],
  ['khảm hl1 ở mũ cấp 7 (cấp mượn tối thiểu 1)', { mu: gear(hat, { socketSkill: 'hl1' }) }, 7],
  ['khảm ở mũ và áo: món đầu theo thứ tự ô thắng', { ao: gear(ao, { socketSkill: 'st1' }), mu: gear(hat, { socketSkill: 'hl1' }) }, 90],
  ['món độc nhất cũ chưa chuẩn hóa (grantsSkill)', { weapon: { id: 'thuong_bang_suong', q: 4, roll: 1, aff: [], plus: 0 } }, 56],
  ['khảm tuyệt kỹ bị bỏ qua', { mu: gear(hat, { socketSkill: ults('kiem_si')[0] }) }, 40],
  ['khảm id không tồn tại', { mu: gear(hat, { socketSkill: 'khong_co_that' }) }, 40],
  ['món hỏng không cho kỹ năng', { mu: gear(hat, { socketSkill: 'hl1', dur: 0 }), ao: gear(ao, { socketSkill: 'st1' }) }, 40],
];
for (const [name, equip, level] of gearCases) {
  const p = mkPlayer('phap_su', level, { equip });
  out.gear.push({ name, player: p, expected: G.gearSkill(p) });
}

// ---- Nhiệm vụ học kỹ năng khả dụng
const sideCase = (name, p) => out.side.push({ name, player: p, expected: G.SIDE_QUESTS.filter((q) => (q.skill || q.teaches) && G.sideAvailable(p, q.id)).map((q) => q.id).sort() });
sideCase('Pháp Sư cấp 12', mkPlayer('phap_su', 12));
sideCase('Pháp Sư cấp 45', mkPlayer('phap_su', 45));
sideCase('Pháp Sư cấp 45 đã học 2 chiêu', mkPlayer('phap_su', 45, { skills: { tn1: 2, tn2: 1 } }));
sideCase('Pháp Sư cấp 45 đã làm xong sk-tn8', mkPlayer('phap_su', 45, { side: { done: ['sk-tn8'], active: {} } }));
sideCase('Pháp Sư cấp 45 đang làm sk-tn4', mkPlayer('phap_su', 45, { side: { done: [], active: { 'sk-tn4': { progress: {} } } } }));
sideCase('Kiếm Sĩ cấp 30', mkPlayer('kiem_si', 30));
sideCase('Toàn Năng cấp 45 (mọi kỹ năng thường)', mkPlayer('toan_nang', 45));
sideCase('chưa chọn class', mkPlayer('', 45));
sideCase('chưa qua q6', mkPlayer('phap_su', 45, { quest: { step: stepOf('q5'), state: 'none', progress: {} } }));
sideCase('Pháp Sư cấp 45 đầy ô học vẫn thấy nhiệm vụ', mkPlayer('phap_su', 45, { skills: Object.fromEntries(normals('phap_su').slice(0, 5).map((id) => [id, 1])) }));

// ---- Khảo hạch tuyệt kỹ ở Sư phụ: cấp, class, đã học, chuỗi
const late = (level, extra = {}) => mkPlayer('phap_su', level, Object.assign({ quest: { step: stepOf('c6q8') + 1, state: 'none', progress: {} } }, extra));
const done = (...ids) => ({ side: { done: ids, active: {} } });
sideCase('khảo hạch: cấp 24 chưa đủ', late(24));
sideCase('khảo hạch: cấp 25', late(25));
sideCase('khảo hạch: đã học tuyệt kỹ I', late(60, { skills: { ulChung1: 1 } }));
sideCase('khảo hạch: xong I', late(60, done('ut-1')));
sideCase('khảo hạch: xong I, II', late(60, done('ut-1', 'ut-2')));
sideCase('khảo hạch: xong cả ba', late(60, done('ut-1', 'ut-2', 'ut-3')));
sideCase('khảo hạch: học I, II bằng đường khác', late(60, { skills: { ulChung1: 1, ulChung2: 1 } }));
sideCase('khảo hạch: chưa có class', mkPlayer('', 60, { quest: { step: stepOf('c6q8') + 1, state: 'none', progress: {} } }));
sideCase('khảo hạch: chưa tới chương', mkPlayer('phap_su', 60, { quest: { step: stepOf('c3q10'), state: 'none', progress: {} } }));

// ---- Điều kiện khảm / tháo
const inst = (id, extra = {}) => Object.assign({ id, q: 3, roll: 1, aff: [], plus: 0 }, extra);
const blockCases = [
  ['đồ Tốt, kỹ năng thường', inst(hat), 'hl1'],
  ['đồ Thường', inst(hat, { q: 1 }), 'hl1'],
  ['đã khảm', inst(hat, { socketSkill: 'st1' }), 'hl1'],
  ['tuyệt kỹ', inst(hat), ults('phap_su')[0]],
  ['kỹ năng không tồn tại', inst(hat), 'khong_co'],
  ['không phải trang bị', { id: 'binh_mau_nho', qty: 1 }, 'hl1'],
  ['món độc nhất đã có kỹ năng', inst('thuong_bang_suong', { q: 4, socketSkill: 'tn3' }), 'hl1'],
];
for (const [name, it, skill] of blockCases) out.block.push({ name, inst: it, skill, socket: G.socketBlock(it, skill) || '', unsocket: G.unsocketBlock(it) || '' });

// ---- Phí
for (const [lv, q] of [[5, 2], [31, 3], [91, 4]]) {
  const it = inst(Object.keys(G.ITEMS).find((id) => G.ITEMS[id].slot === 'ao' && (G.ITEMS[id].level || 1) >= lv && !G.ITEMS[id].desc), { q });
  out.cost.push({ inst: it, socket: G.socketCost(it), unsocket: G.unsocketCost(it) });
}

// ---- Thưởng nhiệm vụ ngày / tuần theo làng
for (const map of Object.keys(G.MAPS).filter((m) => G.MAPS[m].village)) {
  for (const level of [10, 50, 100]) out.reward.push({ map, level, daily: G.dailyReward(level, map), weekly: G.weeklyReward(level, map) });
}

// ---- Người Gác Màn: điều kiện giới thiệu, NPC ẩn hiện / mở
const met = () => ({ day: { last: null, streak: 30, done: true }, week: { last: null, streak: 4, done: true } });
const gateCase = (name, mod) => {
  const p = mkPlayer('phap_su', 20, { rank: 'A', side: { done: ['p1-1', 'p1-2', 'p1-3', 'p7-1'], active: {} }, diligence: met(), advancement: { unlocked: {} } });
  p.quest.step = stepOf('c2q12') + 1;
  mod(p);
  out.gate.push({ name, player: p, lines: G.sideGateLines(p, G.sideById('bm-1')),
    available: ['bm-1', 'bm-2'].filter((id) => G.sideAvailable(p, id)),
    unlocked: G.hiddenNpcUnlocked(p), here: G.npcHere(p, 'lang', 'npc_an'), elsewhere: G.npcHere(p, 'rung', 'npc_an') });
};
gateCase('đủ điều kiện', () => {});
gateCase('cấp 19', (p) => { p.level = 19; });
gateCase('hạng B', (p) => { p.rank = 'B'; });
gateCase('chưa có hạng', (p) => { delete p.rank; });
gateCase('chưa xong chương 2', (p) => { p.quest.step = stepOf('c2q12'); });
gateCase('thiếu phụ tuyến', (p) => { p.side.done = ['p1-1']; });
gateCase('chưa đủ chuỗi', (p) => { p.diligence = { day: { last: null, streak: 29, done: false } }; });
gateCase('xong bm-1', (p) => { p.side.done.push('bm-1'); });
gateCase('đang làm bm-2', (p) => { p.side.done.push('bm-1'); p.side.active['bm-2'] = { progress: {} }; });
gateCase('đã mở', (p) => { p.advancement.unlocked.npc_an = true; });

// ---- Chuỗi chăm chỉ: qua nửa đêm giờ Việt Nam, qua tuần và qua năm
const stamps = ['2026-03-01T16:59:00Z', '2026-03-01T17:01:00Z', '2026-12-31T05:00:00Z', '2027-01-03T16:59:00Z', '2027-01-03T17:01:00Z', '2027-01-11T05:00:00Z', '2024-12-30T05:00:00Z', '2021-01-01T05:00:00Z'].map((s) => Date.parse(s));
for (const kind of ['day', 'week']) {
  const span = kind === 'day' ? 86400000 : 7 * 86400000;
  for (const now of stamps) {
    for (const back of [0, 1, 2]) {
      const p = { diligence: {} };
      const rec = G.streakRecord(p, kind, now - back * span);
      if (!rec) throw new Error('không ghi được chuỗi');
      p.diligence[kind].streak = 3;
      out.streak.push({ kind, now, player: p, key: kind === 'day' ? G.dailyDate(now) : G.weekKey(now), expected: G.streakState(p, kind, now) });
    }
  }
}

fs.writeFileSync(__dirname + '/../../.skill_cases.json', JSON.stringify(out));
console.log('skill cases:', Object.fromEntries(Object.entries(out).map(([k, v]) => [k, v.length])));
