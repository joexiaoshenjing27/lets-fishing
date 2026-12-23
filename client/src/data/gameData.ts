export type Lang = 'zh' | 'en';
export type Rarity = 'Common' | 'Rare' | 'Legendary' | 'Boss';
export type BaitId =
  | 'crab_bait'
  | 'empty_beer_can'
  | 'beginner_lure'
  | 'beginner_boss_lure'
  | 'leech_bait'
  | 'standard_lure'
  | 'standard_boss_lure'
  | 'carrot'
  | 'pro_lure'
  | 'pro_boss_lure'
  | 'sci_lure'
  | 'sci_boss_lure';

export interface CreatureDef {
  id: string;
  en: string;
  zh: string;
  model: string;
  color: number;
  scale: number;
  maxHp: number;
  worth: number;
  weightMin: number;
  weightMax: number;
  rarity: Rarity;
  fullness: number;
  hpRestore: number;
  islandMin: number;
  isBoss?: boolean;
  bossTimeSec?: number;
  aggressive?: boolean;
  attackDmg?: number;
  trophyId?: string;
}

export interface BaitDef {
  id: BaitId;
  en: string;
  zh: string;
  descEn: string;
  descZh: string;
  cost: number;
  catchTimeMin: number;
  catchTimeMax: number;
  islandMin: number;
  questOnly?: boolean;
  pool: string[]; // creature IDs
}

export interface WeaponDef {
  id: string;
  en: string;
  zh: string;
  model: string;
  kind: 'melee' | 'ranged' | 'bow' | 'explosive';
  cost: number;
  damage: number;
  fireRate: number; // shots/swings per sec
  magSize: number;
  pellets: number;
  spread: number;
  range: number;
  recoil: number;
  adsFov?: number;
  isSniper?: boolean;
  islandMin: number;
}

export interface IslandDef {
  id: number;
  en: string;
  zh: string;
  x: number;
  z: number;
  radius: number;
  groundColor: number;
  sandColor: number;
  theme: 'lighthouse' | 'forest' | 'desert' | 'cliffs' | 'volcano';
  bossId: string;
  bossBait: BaitId;
  npcNameEn: string;
  npcNameZh: string;
}

export const ISLANDS: IslandDef[] = [
  {
    id: 1,
    en: 'Island 1: The Lighthouse',
    zh: '1号岛：灯塔岛',
    x: 0,
    z: 0,
    radius: 34,
    groundColor: 0x5ca844,
    sandColor: 0xe6cf8b,
    theme: 'lighthouse',
    bossId: 'spider_crab',
    bossBait: 'empty_beer_can',
    npcNameEn: 'Drunk Fisherman',
    npcNameZh: '嗜酒渔夫',
  },
  {
    id: 2,
    en: 'Island 2: The Forest',
    zh: '2号岛：森林岛',
    x: 190,
    z: -140,
    radius: 38,
    groundColor: 0x357a38,
    sandColor: 0xc2b280,
    theme: 'forest',
    bossId: 'giant_piranha',
    bossBait: 'leech_bait',
    npcNameEn: 'Swamp Daughter',
    npcNameZh: '沼泽女孩',
  },
  {
    id: 3,
    en: 'Island 3: Tropical Desert',
    zh: '3号岛：热带荒漠岛',
    x: -210,
    z: -240,
    radius: 40,
    groundColor: 0xe8c468,
    sandColor: 0xf4dca0,
    theme: 'desert',
    bossId: 'pufferfish',
    bossBait: 'carrot',
    npcNameEn: 'Grillmaster & Tourist',
    npcNameZh: '烧烤大师与游客',
  },
  {
    id: 4,
    en: 'Island 4: The Cliffs',
    zh: '4号岛：悬崖岛',
    x: 60,
    z: -410,
    radius: 38,
    groundColor: 0x6f7a85,
    sandColor: 0xa49e8e,
    theme: 'cliffs',
    bossId: 'albatross',
    bossBait: 'pro_boss_lure',
    npcNameEn: 'Casino Dealer',
    npcNameZh: '赌场荷官',
  },
  {
    id: 5,
    en: 'Island 5: The Volcano',
    zh: '5号岛：火山岛',
    x: -150,
    z: -620,
    radius: 46,
    groundColor: 0x3a2e33,
    sandColor: 0x594a4e,
    theme: 'volcano',
    bossId: 'bowhead_whale',
    bossBait: 'sci_boss_lure',
    npcNameEn: 'Whale Scientist',
    npcNameZh: '鲸鱼科学家',
  },
];

export const CREATURES: Record<string, CreatureDef> = {
  clam: { id: 'clam', en: 'Clam', zh: '肉蚌', model: 'creatures/clam.glb', color: 0xd8c8ae, scale: 1.0, maxHp: 10, worth: 6, weightMin: 0.2, weightMax: 0.6, rarity: 'Common', fullness: 18, hpRestore: 6, islandMin: 1 },
  brown_crab: { id: 'brown_crab', en: 'Brown Crab', zh: '棕蟹', model: 'creatures/crab.glb', color: 0xc2542b, scale: 1.0, maxHp: 22, worth: 14, weightMin: 0.5, weightMax: 1.8, rarity: 'Common', fullness: 24, hpRestore: 8, islandMin: 1 },
  rock_crab: { id: 'rock_crab', en: 'Rock Crab', zh: '岩蟹', model: 'creatures/crab.glb', color: 0x7c6a5c, scale: 1.15, maxHp: 30, worth: 20, weightMin: 0.8, weightMax: 2.2, rarity: 'Common', fullness: 26, hpRestore: 10, islandMin: 1 },
  shrimp: { id: 'shrimp', en: 'Shrimp', zh: '虾子', model: 'creatures/fish_generic.glb', color: 0xff8c69, scale: 0.65, maxHp: 12, worth: 10, weightMin: 0.1, weightMax: 0.4, rarity: 'Common', fullness: 15, hpRestore: 5, islandMin: 1 },
  lobster: { id: 'lobster', en: 'Lobster', zh: '龙虾', model: 'creatures/crab.glb', color: 0xd9261c, scale: 1.35, maxHp: 45, worth: 36, weightMin: 1.2, weightMax: 3.8, rarity: 'Rare', fullness: 35, hpRestore: 14, islandMin: 1 },
  leech: { id: 'leech', en: 'Leech', zh: '蚂蟥', model: 'creatures/fish_generic.glb', color: 0x3b2a36, scale: 0.6, maxHp: 15, worth: 12, weightMin: 0.2, weightMax: 0.5, rarity: 'Common', fullness: 10, hpRestore: 4, islandMin: 2 },
  cod: { id: 'cod', en: 'Cod', zh: '鳕鱼', model: 'creatures/fish_generic.glb', color: 0x8ea69b, scale: 1.15, maxHp: 28, worth: 22, weightMin: 1.5, weightMax: 5.5, rarity: 'Common', fullness: 28, hpRestore: 10, islandMin: 1 },
  bluegill: { id: 'bluegill', en: 'Bluegill', zh: '蓝鳃太阳鱼', model: 'creatures/fish_generic.glb', color: 0x4ea8de, scale: 0.9, maxHp: 20, worth: 18, weightMin: 0.4, weightMax: 1.5, rarity: 'Common', fullness: 20, hpRestore: 8, islandMin: 1 },
  mackerel: { id: 'mackerel', en: 'Mackerel', zh: '鲭鱼', model: 'creatures/fish_generic.glb', color: 0x3b7aa3, scale: 1.05, maxHp: 26, worth: 25, weightMin: 0.8, weightMax: 2.8, rarity: 'Common', fullness: 25, hpRestore: 10, islandMin: 1 },
  clownfish: { id: 'clownfish', en: 'Clownfish', zh: '小丑鱼', model: 'creatures/fish_generic.glb', color: 0xff6b1a, scale: 0.8, maxHp: 18, worth: 28, weightMin: 0.2, weightMax: 0.8, rarity: 'Rare', fullness: 18, hpRestore: 8, islandMin: 1 },
  salmon: { id: 'salmon', en: 'Salmon', zh: '三文鱼', model: 'creatures/fish_generic.glb', color: 0xe66a65, scale: 1.35, maxHp: 45, worth: 42, weightMin: 2.5, weightMax: 8.0, rarity: 'Common', fullness: 38, hpRestore: 16, islandMin: 2 },
  pike: { id: 'pike', en: 'Pike', zh: '狗鱼', model: 'creatures/fish_generic.glb', color: 0x527d42, scale: 1.55, maxHp: 60, worth: 55, weightMin: 3.0, weightMax: 11.0, rarity: 'Rare', fullness: 40, hpRestore: 16, islandMin: 2 },
  piranha: { id: 'piranha', en: 'Piranha', zh: '食人鲳', model: 'creatures/fish_generic.glb', color: 0xbd2d2d, scale: 1.0, maxHp: 50, worth: 48, weightMin: 0.8, weightMax: 2.6, rarity: 'Common', fullness: 28, hpRestore: 10, islandMin: 2, aggressive: true, attackDmg: 8 },
  catfish: { id: 'catfish', en: 'Catfish', zh: '鲶鱼', model: 'creatures/fish_generic.glb', color: 0x5c584e, scale: 1.6, maxHp: 70, worth: 62, weightMin: 4.0, weightMax: 16.0, rarity: 'Common', fullness: 45, hpRestore: 18, islandMin: 2 },
  parrotfish: { id: 'parrotfish', en: 'Parrotfish', zh: '鹦嘴鱼', model: 'creatures/fish_generic.glb', color: 0x26d9b8, scale: 1.25, maxHp: 55, worth: 70, weightMin: 1.8, weightMax: 6.0, rarity: 'Rare', fullness: 35, hpRestore: 15, islandMin: 3 },
  red_snapper: { id: 'red_snapper', en: 'Red Snapper', zh: '红鲷鱼', model: 'creatures/fish_generic.glb', color: 0xe83b3b, scale: 1.3, maxHp: 62, worth: 78, weightMin: 2.0, weightMax: 7.5, rarity: 'Common', fullness: 38, hpRestore: 15, islandMin: 3 },
  eel: { id: 'eel', en: 'Eel', zh: '鳗鱼', model: 'creatures/fish_generic.glb', color: 0x456b45, scale: 1.5, maxHp: 68, worth: 85, weightMin: 1.5, weightMax: 5.5, rarity: 'Rare', fullness: 34, hpRestore: 14, islandMin: 3 },
  tuna: { id: 'tuna', en: 'Tuna', zh: '金枪鱼', model: 'creatures/fish_generic.glb', color: 0x2c4b82, scale: 2.1, maxHp: 130, worth: 140, weightMin: 15.0, weightMax: 55.0, rarity: 'Rare', fullness: 60, hpRestore: 25, islandMin: 3 },
  blue_shark: { id: 'blue_shark', en: 'Blue Shark', zh: '蓝鲨', model: 'creatures/shark.glb', color: 0x3b74b8, scale: 1.2, maxHp: 180, worth: 190, weightMin: 30.0, weightMax: 95.0, rarity: 'Rare', fullness: 70, hpRestore: 30, islandMin: 3, aggressive: true, attackDmg: 16 },
  anglerfish: { id: 'anglerfish', en: 'Anglerfish', zh: '鮟鱇', model: 'creatures/fish_generic.glb', color: 0x3c2e4a, scale: 1.5, maxHp: 140, worth: 175, weightMin: 4.0, weightMax: 14.0, rarity: 'Rare', fullness: 45, hpRestore: 20, islandMin: 4, aggressive: true, attackDmg: 14 },
  sunfish: { id: 'sunfish', en: 'Sunfish', zh: '翻车鱼', model: 'creatures/fish_generic.glb', color: 0x8ea4b8, scale: 2.4, maxHp: 220, worth: 240, weightMin: 40.0, weightMax: 120.0, rarity: 'Legendary', fullness: 80, hpRestore: 35, islandMin: 4 },
  goblin_shark: { id: 'goblin_shark', en: 'Goblin Shark', zh: '哥布林鲨', model: 'creatures/shark.glb', color: 0xd98fa6, scale: 1.4, maxHp: 260, worth: 310, weightMin: 45.0, weightMax: 130.0, rarity: 'Legendary', fullness: 80, hpRestore: 35, islandMin: 4, aggressive: true, attackDmg: 22 },
  oarfish: { id: 'oarfish', en: 'Oarfish', zh: '皇带鱼', model: 'creatures/fish_generic.glb', color: 0xdbe6f0, scale: 2.5, maxHp: 240, worth: 350, weightMin: 25.0, weightMax: 90.0, rarity: 'Legendary', fullness: 75, hpRestore: 30, islandMin: 5 },
  blobfish: { id: 'blobfish', en: 'Blobfish', zh: '水滴鱼', model: 'creatures/fish_generic.glb', color: 0xf0b2b8, scale: 1.2, maxHp: 90, worth: 220, weightMin: 2.0, weightMax: 7.0, rarity: 'Rare', fullness: 40, hpRestore: 20, islandMin: 5 },

  // === 5 MAIN BOSSES ===
  spider_crab: {
    id: 'spider_crab', en: 'Spider Crab', zh: '蜘蛛蟹',
    model: 'creatures/spider_crab.glb', color: 0xdc3c24, scale: 1.2,
    maxHp: 220, worth: 260, weightMin: 45, weightMax: 65, rarity: 'Boss',
    fullness: 90, hpRestore: 50, islandMin: 1, isBoss: true, bossTimeSec: 150, aggressive: true, attackDmg: 15, trophyId: 'spider_crab_shell',
  },
  giant_piranha: {
    id: 'giant_piranha', en: 'Giant Piranha', zh: '大食人鲳',
    model: 'creatures/giant_piranha.glb', color: 0x388e60, scale: 1.25,
    maxHp: 420, worth: 480, weightMin: 80, weightMax: 110, rarity: 'Boss',
    fullness: 100, hpRestore: 60, islandMin: 2, isBoss: true, bossTimeSec: 180, aggressive: true, attackDmg: 20, trophyId: 'giant_piranha_skeleton',
  },
  pufferfish: {
    id: 'pufferfish', en: 'Pufferfish', zh: '河鲀',
    model: 'creatures/pufferfish.glb', color: 0xf0c747, scale: 1.25,
    maxHp: 620, worth: 720, weightMin: 95, weightMax: 140, rarity: 'Boss',
    fullness: 100, hpRestore: 60, islandMin: 3, isBoss: true, bossTimeSec: 180, aggressive: true, attackDmg: 24, trophyId: 'pufferfish_fin',
  },
  albatross: {
    id: 'albatross', en: 'Albatross', zh: '信天翁',
    model: 'creatures/albatross.glb', color: 0xf2f2f5, scale: 1.2,
    maxHp: 850, worth: 980, weightMin: 60, weightMax: 90, rarity: 'Boss',
    fullness: 100, hpRestore: 70, islandMin: 4, isBoss: true, bossTimeSec: 200, aggressive: true, attackDmg: 26, trophyId: 'albatross_head',
  },
  bowhead_whale: {
    id: 'bowhead_whale', en: 'Mutated Bowhead Whale', zh: '变异弓头鲸',
    model: 'creatures/bowhead_whale.glb', color: 0x2b364d, scale: 1.15,
    maxHp: 1500, worth: 2000, weightMin: 500, weightMax: 850, rarity: 'Boss',
    fullness: 100, hpRestore: 100, islandMin: 5, isBoss: true, bossTimeSec: 240, aggressive: true, attackDmg: 34, trophyId: 'whale_fin',
  },
};

export const BAITS: Record<BaitId, BaitDef> = {
  crab_bait: {
    id: 'crab_bait', en: 'Crab Bait', zh: '螃蟹饵',
    descEn: 'Catches crabs & crustaceans', descZh: '诱捕螃蟹和甲壳类',
    cost: 0, catchTimeMin: 2.5, catchTimeMax: 5.0, islandMin: 1,
    pool: ['brown_crab', 'rock_crab', 'shrimp', 'lobster'],
  },
  empty_beer_can: {
    id: 'empty_beer_can', en: 'Empty Beer Can', zh: '空酒罐',
    descEn: 'Ragebaits the Island 1 Spider Crab Boss!', descZh: '激怒并钓出1号岛首领：蜘蛛蟹！',
    cost: 40, catchTimeMin: 3.0, catchTimeMax: 5.0, islandMin: 1,
    pool: ['spider_crab'],
  },
  beginner_lure: {
    id: 'beginner_lure', en: 'Beginner Lure', zh: '新手鱼饵',
    descEn: 'Catches beginner fish', descZh: '能捕获新手鱼类',
    cost: 25, catchTimeMin: 2.8, catchTimeMax: 5.5, islandMin: 1,
    pool: ['cod', 'bluegill', 'mackerel', 'clownfish', 'salmon'],
  },
  beginner_boss_lure: {
    id: 'beginner_boss_lure', en: 'Beginner Boss Lure', zh: '新手首领饵',
    descEn: 'Catches strong beginner fish', descZh: '捕获强力新手大鱼',
    cost: 90, catchTimeMin: 3.5, catchTimeMax: 6.0, islandMin: 1,
    pool: ['pike', 'lobster', 'tuna'],
  },
  leech_bait: {
    id: 'leech_bait', en: 'Leech Bait', zh: '蚂蟥饵',
    descEn: 'Bait for Island 2 Giant Piranha Boss!', descZh: '诱捕2号岛首领：大食人鲳！',
    cost: 120, catchTimeMin: 3.0, catchTimeMax: 5.0, islandMin: 2,
    pool: ['giant_piranha'],
  },
  standard_lure: {
    id: 'standard_lure', en: 'Standard Lure', zh: '标准鱼饵',
    descEn: 'Catches forest & reef fish', descZh: '捕获标准中级鱼类',
    cost: 80, catchTimeMin: 3.0, catchTimeMax: 5.8, islandMin: 2,
    pool: ['salmon', 'pike', 'piranha', 'catfish', 'parrotfish', 'red_snapper'],
  },
  standard_boss_lure: {
    id: 'standard_boss_lure', en: 'Standard Boss Lure', zh: '标准首领饵',
    descEn: 'Catches sharks & tuna', descZh: '捕获鲨鱼与金枪鱼',
    cost: 180, catchTimeMin: 3.5, catchTimeMax: 6.2, islandMin: 2,
    pool: ['blue_shark', 'tuna', 'eel'],
  },
  carrot: {
    id: 'carrot', en: 'Carrot', zh: '胡萝卜',
    descEn: 'Bait for Island 3 Pufferfish Boss!', descZh: '诱捕3号岛首领：河鲀！',
    cost: 220, catchTimeMin: 3.0, catchTimeMax: 5.0, islandMin: 3,
    pool: ['pufferfish'],
  },
  pro_lure: {
    id: 'pro_lure', en: 'Professional Lure', zh: '专业鱼饵',
    descEn: 'Catches deep-sea fish', descZh: '捕获专业深海鱼',
    cost: 200, catchTimeMin: 3.2, catchTimeMax: 6.0, islandMin: 3,
    pool: ['red_snapper', 'eel', 'tuna', 'blue_shark', 'anglerfish'],
  },
  pro_boss_lure: {
    id: 'pro_boss_lure', en: 'Professional Boss Lure', zh: '专业首领饵',
    descEn: 'Summons Island 4 Albatross Boss!', descZh: '召唤4号岛首领：信天翁！',
    cost: 380, catchTimeMin: 3.5, catchTimeMax: 5.5, islandMin: 4,
    pool: ['albatross'],
  },
  sci_lure: {
    id: 'sci_lure', en: 'Scientific Lure', zh: '科技鱼饵',
    descEn: 'Catches legendary deep creatures', descZh: '捕获传说科技级深海生物',
    cost: 420, catchTimeMin: 3.2, catchTimeMax: 6.0, islandMin: 4,
    pool: ['sunfish', 'goblin_shark', 'oarfish', 'blobfish'],
  },
  sci_boss_lure: {
    id: 'sci_boss_lure', en: 'Scientific Boss Lure', zh: '科技首领饵',
    descEn: 'Summons Island 5 Final Boss: Bowhead Whale!', descZh: '召唤5号岛最终首领：变异弓头鲸！',
    cost: 650, catchTimeMin: 3.5, catchTimeMax: 5.5, islandMin: 5,
    pool: ['bowhead_whale'],
  },
};

export const WEAPONS: Record<string, WeaponDef> = {
  brass_knuckles: { id: 'brass_knuckles', en: 'Brass Knuckles', zh: '铜指虎', model: 'weapons/brass_knuckles.glb', kind: 'melee', cost: 45, damage: 22, fireRate: 2.6, magSize: 0, pellets: 1, spread: 0, range: 3.2, recoil: 0.04, islandMin: 1 },
  knife: { id: 'knife', en: 'Knife', zh: '小刀', model: 'weapons/knife.glb', kind: 'melee', cost: 90, damage: 36, fireRate: 2.2, magSize: 0, pellets: 1, spread: 0, range: 3.6, recoil: 0.05, islandMin: 1 },
  pistol: { id: 'pistol', en: 'Pistol', zh: '手枪', model: 'weapons/pistol.glb', kind: 'ranged', cost: 140, damage: 34, fireRate: 4.0, magSize: 12, pellets: 1, spread: 0.015, range: 90, recoil: 0.08, adsFov: 58, islandMin: 1 },
  shotgun: { id: 'shotgun', en: 'Shotgun', zh: '霰弹枪', model: 'weapons/shotgun.glb', kind: 'ranged', cost: 280, damage: 20, fireRate: 1.2, magSize: 6, pellets: 7, spread: 0.075, range: 45, recoil: 0.22, adsFov: 60, islandMin: 2 },
  smg: { id: 'smg', en: 'SMG', zh: '冲锋枪', model: 'weapons/smg.glb', kind: 'ranged', cost: 340, damage: 22, fireRate: 10.5, magSize: 30, pellets: 1, spread: 0.035, range: 75, recoil: 0.055, adsFov: 56, islandMin: 2 },
  bow: { id: 'bow', en: 'Bow', zh: '弓', model: 'weapons/bow.glb', kind: 'bow', cost: 220, damage: 78, fireRate: 1.4, magSize: 1, pellets: 1, spread: 0.005, range: 110, recoil: 0.06, adsFov: 50, islandMin: 2 },
  assault_rifle: { id: 'assault_rifle', en: 'Assault Rifle', zh: '突击步枪', model: 'weapons/assault_rifle.glb', kind: 'ranged', cost: 540, damage: 38, fireRate: 7.5, magSize: 30, pellets: 1, spread: 0.02, range: 120, recoil: 0.075, adsFov: 52, islandMin: 3 },
  sniper_rifle: { id: 'sniper_rifle', en: 'Sniper Rifle', zh: '狙击枪', model: 'weapons/sniper_rifle.glb', kind: 'ranged', cost: 720, damage: 165, fireRate: 0.85, magSize: 5, pellets: 1, spread: 0.002, range: 220, recoil: 0.26, adsFov: 22, isSniper: true, islandMin: 3 },
  dynamite: { id: 'dynamite', en: 'Dynamite', zh: '炸药', model: 'weapons/dynamite.glb', kind: 'explosive', cost: 85, damage: 220, fireRate: 1.0, magSize: 3, pellets: 1, spread: 0, range: 30, recoil: 0.04, islandMin: 2 },
};

export interface KillBonus {
  id: string;
  en: string;
  zh: string;
  mult: number;
}

export const KILL_BONUSES: Record<string, KillBonus> = {
  headshot: { id: 'headshot', en: 'Headshot', zh: '爆头', mult: 0.35 },
  spin360: { id: 'spin360', en: '360° Trickshot', zh: '360度转体击杀', mult: 0.75 },
  noscope: { id: 'noscope', en: 'No Scope', zh: '无瞄具狙杀', mult: 0.5 },
  quickscope: { id: 'quickscope', en: 'Quick Scope', zh: '瞬镜击杀', mult: 0.45 },
  aerial: { id: 'aerial', en: 'Aerial', zh: '凌空制敌', mult: 0.4 },
  flyfishing: { id: 'flyfishing', en: 'Fly Fishing', zh: '打飞靶', mult: 0.5 },
  longshot: { id: 'longshot', en: 'Longshot', zh: '远距离', mult: 0.35 },
  pointblank: { id: 'pointblank', en: 'Point Blank', zh: '贴脸击杀', mult: 0.2 },
  oneshot: { id: 'oneshot', en: 'One Shot One Kill', zh: '一枪一个', mult: 0.25 },
  explosion: { id: 'explosion', en: 'Explosion', zh: '爆炸', mult: 0.2 },
  melee: { id: 'melee', en: 'Melee', zh: '近战', mult: 0.25 },
  archery: { id: 'archery', en: 'Archery', zh: '弓箭击杀', mult: 0.35 },
  lastbullet: { id: 'lastbullet', en: 'Last Bullet', zh: '尾弹击杀', mult: 0.3 },
};

export function t(lang: Lang, zh: string, en: string): string {
  return lang === 'zh' ? zh : en;
}
