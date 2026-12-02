// Xuất hằng số tính chỉ số nhân vật (calcStats của web) -> data/calc.json
//   node D:\Source\AnPhong-App\tools\export\export_calc.js
const fs = require('fs');
const G = require('D:/Source/AnPhong/shared');
const perks = {};
for (const [k, v] of Object.entries(G.PERKS)) perks[k] = { mul: v.mul || null, add: v.add || null, name: v.name, desc: v.desc };
const ky = {};
const kyfx = {};
for (const [k, v] of Object.entries(G.ITEMS)) if (v.kyNguyen) { ky[k] = v.stats || {}; if (v.fx) kyfx[k] = v.fx; }
const sx = {};
for (const [k, v] of Object.entries(G.SCHOOLS)) if (v.skillPower || v.skillCost) sx[k] = { skillPower: v.skillPower || null, skillCost: v.skillCost || null };
// Bóng ma: bảng cấp + hạng của từng quái (shadowStats / dung hợp tính từ shared/balance.js, không còn đường cong quái)
const fmon = {};
for (const [k, v] of Object.entries(G.MONSTERS)) fmon[k] = { level: v.level || 1, grade: G.gradeOf(v), speed: v.speed || 0 };
// Bảng cân bằng (shared/balance.js): chỉ số chuẩn, nâng cấp, vàng, đá, thú, bóng ma. Phần theo bộ đồ tính sẵn để app khỏi port hàm.
const setLv = (set) => set * 10 - 5;
const BALANCE = {
  REF: G.REF, BASE_FRAC: G.BASE_FRAC, POINT: G.POINT, GRADE: G.GRADE, FINAL: G.FINAL, GRADE_RAMP: G.GRADE_RAMP, EXP_POW: G.EXP_POW,
  UPGRADE_PER_PLUS: Array.from({ length: 10 }, (_, i) => G.upgradePerPlus(setLv(i + 1))),
  STONE_MUL: Array.from({ length: 10 }, (_, i) => G.stoneMul(setLv(i + 1))),
  UPGRADE_KILLS: G.UPGRADE_KILLS, UPGRADE_FAIL_FACTOR: G.UPGRADE_FAIL_FACTOR, GOLD: G.GOLD, STONE_VALUE: G.STONE_VALUE,
  COMPANION_FRAC: G.COMPANION_FRAC, SHADOW_FRAC: G.SHADOW_FRAC, COMPANION_EXP: G.COMPANION_EXP,
  SHADOW_COST: G.SHADOW_COST, SUMMON_RECALL: G.SUMMON_RECALL, PET_RECALL: G.PET_RECALL,
  RESET_KILLS: 50, TELEPORT_KILLS: 8, CRIT_DMG_CAP: 120,
};
// Chỉ số khai báo của từng loài thú đồng hành (hệ số loài = chỉ số / trung bình các loài)
const mountStats = {};
for (const [k, v] of Object.entries(G.MOUNTS)) mountStats[k] = v.stats;
// Trang bị thú: chỉ số cộng thêm theo từng món
const pgear = {};
for (const [k, v] of Object.entries(G.ITEMS)) if (v.kind === 'pet_gear') pgear[k] = G.petGearBonusOf(v);
const mountAtk = {};
for (const [k, v] of Object.entries(G.MOUNTS)) mountAtk[k] = v.atk || 1;
// Thú đồng hành: tỉ lệ đỡ thay chủ và nội tại theo loài
const mountInfo = {};
for (const [k, v] of Object.entries(G.MOUNTS)) mountInfo[k] = { guard: v.guard || 0, passive: v.passive || {}, passiveText: v.passiveText || '' };
const out = { MOUNT_INFO: mountInfo, PET_CURVE: G.PET_CURVE, PET_SKILLS: G.PET_SKILLS, SUMMONS: G.SUMMONS, SUMMON_SKILLS: G.SUMMON_SKILLS, MOUNT_ATK: mountAtk, WEAPON_TYPES: G.WEAPON_TYPES, FUSION_MON: fmon, FUSION: G.FUSION, BALANCE, MOUNT_STATS: mountStats, PET_GEAR: pgear, SCHOOL_EXTRA: sx,
  QUALITY_MUL: G.QUALITY_MUL, SET_LEVELS: G.SET_LEVELS, SET_BONUS: G.SET_BONUS, SET_TIER_LOW: G.SET_TIER_LOW, SET_TIER_HIGH: G.SET_TIER_HIGH,
  SETS: G.SETS.map(s => ({ id: s.id, min: s.min, max: s.max, name: s.name })), PERKS: perks, KY_NGUYEN: ky, KY_FX: kyfx, REGEN: G.REGEN,
  NOVICE_CURVE: G.NOVICE_CURVE, EVOLUTION_MUL: G.EVOLUTION_MUL, STAMINA: G.STAMINA, SLOTS: G.SLOTS,
  NHIEM_STAT_MULS: G.NHIEM_STAT_MULS, NHIEM_HP_PENALTY: G.NHIEM_HP_PENALTY,
};
require('./lib').writeJson('D:/Source/AnPhong-App/data/calc.json', out);
console.log('calc ok', Object.keys(perks).length, 'perks', Object.keys(ky).length, 'ky nguyen');
