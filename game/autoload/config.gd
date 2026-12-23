extends Node

const TITLE := "How to Fish"
const VERSION := "1.0.0"

# Cloudflare Realtime TURN 443 + MQTT-over-WSS signaling (same proven stack as sharks-paradise)
const NET := {
	"max_players": 8,
	"room_code_len": 6,
	"room_alphabet": "ABCDEFGHJKLMNPQRSTUVWXYZ23456789",
	"topic_prefix": "htf_web_v1_",
	"signal_mqtt_urls": [
		"wss://broker.hivemq.com:8884/mqtt",
		"wss://broker.emqx.io:8084/mqtt",
	],
	"turn_endpoint": "https://sp-turn-relay.joexiaoshenjing.workers.dev/api/turn",
	"heartbeat_sec": 2.0,
	"guest_timeout_sec": 12.0,
	"join_timeout_sec": 25.0,
	"pose_hz": 15.0,
}

const ICE_SERVERS := [
	{"urls": ["stun:stun.l.google.com:19302"]},
	{"urls": ["stun:stun1.l.google.com:19302"]},
	{"urls": ["stun:stun.cloudflare.com:3478"]},
]

const PLAYER_COLORS := [
	{"hex": "#F2BF24", "zh": "金黄", "en": "Gold"},
	{"hex": "#2E73D1", "zh": "海蓝", "en": "Ocean"},
	{"hex": "#E84A5F", "zh": "珊瑚红", "en": "Coral"},
	{"hex": "#2ECC71", "zh": "翡翠绿", "en": "Emerald"},
	{"hex": "#9B59B6", "zh": "紫罗兰", "en": "Violet"},
	{"hex": "#FF8C42", "zh": "日落橙", "en": "Sunset"},
	{"hex": "#4FD1C5", "zh": "薄荷青", "en": "Mint"},
	{"hex": "#F2F0EB", "zh": "白豆子", "en": "Bean White"},
]

const ISLANDS := [
	{
		"id": 1, "zh": "1号岛：灯塔岛", "en": "Island 1: The Lighthouse",
		"pos": Vector3(0, 0, 0), "radius": 38.0,
		"ground": Color("#5CA844"), "sand": Color("#E6CF8B"),
		"theme": "lighthouse", "boss": "spider_crab", "boss_bait": "empty_beer_can",
		"npc_zh": "灯塔嗜酒渔夫", "npc_en": "Lighthouse Fisherman",
	},
	{
		"id": 2, "zh": "2号岛：森林岛", "en": "Island 2: The Forest",
		"pos": Vector3(210, 0, -155), "radius": 42.0,
		"ground": Color("#357A38"), "sand": Color("#C2B280"),
		"theme": "forest", "boss": "giant_piranha", "boss_bait": "leech_bait",
		"npc_zh": "沼泽女孩", "npc_en": "Swamp Daughter",
	},
	{
		"id": 3, "zh": "3号岛：热带荒漠岛", "en": "Island 3: Tropical Desert",
		"pos": Vector3(-225, 0, -260), "radius": 44.0,
		"ground": Color("#E8C468"), "sand": Color("#F4DCA0"),
		"theme": "desert", "boss": "pufferfish", "boss_bait": "carrot",
		"npc_zh": "烧烤大师与游客", "npc_en": "Grillmaster & Tourist",
	},
	{
		"id": 4, "zh": "4号岛：悬崖赌场岛", "en": "Island 4: The Cliffs & Casino",
		"pos": Vector3(70, 0, -445), "radius": 44.0,
		"ground": Color("#6F7A85"), "sand": Color("#A49E8E"),
		"theme": "cliffs", "boss": "albatross", "boss_bait": "pro_boss_lure",
		"npc_zh": "赌场荷官", "npc_en": "Casino Dealer",
	},
	{
		"id": 5, "zh": "5号岛：最终火山岛", "en": "Island 5: The Volcano",
		"pos": Vector3(-165, 0, -670), "radius": 52.0,
		"ground": Color("#3A2E33"), "sand": Color("#594A4E"),
		"theme": "volcano", "boss": "bowhead_whale", "boss_bait": "sci_boss_lure",
		"npc_zh": "军方鲸鱼科学家", "npc_en": "Military Whale Scientist",
	},
]

const MINI_ISLANDS := [
	{"id": 101, "pos": Vector3(95, 0, -60), "radius": 13.0, "zh": "迷你岛 A（弓箭岛）", "en": "Mini Island A (Bow)"},
	{"id": 102, "pos": Vector3(-105, 0, -110), "radius": 14.0, "zh": "迷你岛 B（礁石）", "en": "Mini Island B (Reef)"},
	{"id": 103, "pos": Vector3(135, 0, -310), "radius": 14.0, "zh": "迷你岛 C（沉船）", "en": "Mini Island C (Wreck)"},
	{"id": 104, "pos": Vector3(-90, 0, -455), "radius": 15.0, "zh": "迷你岛 D（海鸥岩）", "en": "Mini Island D (Gull Rock)"},
	{"id": 105, "pos": Vector3(15, 0, -600), "radius": 15.0, "zh": "迷你岛 E（熔岩礁）", "en": "Mini Island E (Lava Reef)"},
]

# Complete 1:1 creature roster from local How to Fish (49 species including 5 main bosses)
const CREATURES := {
	"clam": {"zh": "肉蚌", "en": "Clam", "model": "clam", "color": "#D8C8AE", "scale": 1.0, "hp": 10, "worth": 6, "wmin": 0.2, "wmax": 0.6, "rarity": "Common", "full": 18, "heal": 6},
	"brown_crab": {"zh": "棕蟹", "en": "Brown Crab", "model": "crab", "color": "#C2542B", "scale": 1.0, "hp": 22, "worth": 14, "wmin": 0.5, "wmax": 1.8, "rarity": "Common", "full": 24, "heal": 8},
	"rock_crab": {"zh": "岩蟹", "en": "Rock Crab", "model": "crab", "color": "#7C6A5C", "scale": 1.15, "hp": 30, "worth": 20, "wmin": 0.8, "wmax": 2.2, "rarity": "Common", "full": 26, "heal": 10},
	"hermit_crab": {"zh": "寄居蟹", "en": "Hermit Crab", "model": "crab", "color": "#D68A4F", "scale": 0.9, "hp": 20, "worth": 18, "wmin": 0.4, "wmax": 1.2, "rarity": "Common", "full": 20, "heal": 8},
	"shrimp": {"zh": "虾子", "en": "Shrimp", "model": "fish", "color": "#FF8C69", "scale": 0.55, "hp": 12, "worth": 10, "wmin": 0.1, "wmax": 0.4, "rarity": "Common", "full": 15, "heal": 5},
	"lobster": {"zh": "龙虾", "en": "Lobster", "model": "crab", "color": "#D9261C", "scale": 1.35, "hp": 45, "worth": 38, "wmin": 1.2, "wmax": 3.8, "rarity": "Rare", "full": 35, "heal": 14},
	"oyster": {"zh": "牡蛎", "en": "Oyster", "model": "clam", "color": "#A3A8B0", "scale": 1.1, "hp": 12, "worth": 16, "wmin": 0.3, "wmax": 0.8, "rarity": "Common", "full": 18, "heal": 8},
	"starfish": {"zh": "海星", "en": "Starfish", "model": "crab", "color": "#FF6B6B", "scale": 0.85, "hp": 18, "worth": 22, "wmin": 0.3, "wmax": 0.9, "rarity": "Common", "full": 15, "heal": 6},
	"leech": {"zh": "蚂蟥", "en": "Leech", "model": "fish", "color": "#3B2A36", "scale": 0.6, "hp": 15, "worth": 12, "wmin": 0.2, "wmax": 0.5, "rarity": "Common", "full": 10, "heal": 4},
	"bluegill": {"zh": "蓝鳃太阳鱼", "en": "Bluegill", "model": "fish", "color": "#4EA8DE", "scale": 0.9, "hp": 20, "worth": 18, "wmin": 0.4, "wmax": 1.5, "rarity": "Common", "full": 20, "heal": 8},
	"cod": {"zh": "鳕鱼", "en": "Cod", "model": "fish", "color": "#8EA69B", "scale": 1.15, "hp": 28, "worth": 22, "wmin": 1.5, "wmax": 5.5, "rarity": "Common", "full": 28, "heal": 10},
	"mackerel": {"zh": "鲭鱼", "en": "Mackerel", "model": "fish", "color": "#3B7AA3", "scale": 1.05, "hp": 26, "worth": 25, "wmin": 0.8, "wmax": 2.8, "rarity": "Common", "full": 25, "heal": 10},
	"clownfish": {"zh": "小丑鱼", "en": "Clownfish", "model": "fish", "color": "#FF6B1A", "scale": 0.8, "hp": 18, "worth": 28, "wmin": 0.2, "wmax": 0.8, "rarity": "Rare", "full": 18, "heal": 8},
	"angelfish": {"zh": "神仙鱼", "en": "Angelfish", "model": "fish", "color": "#F7D046", "scale": 0.95, "hp": 24, "worth": 32, "wmin": 0.3, "wmax": 1.1, "rarity": "Rare", "full": 20, "heal": 8},
	"goldfish": {"zh": "金鱼", "en": "Goldfish", "model": "fish", "color": "#FFA502", "scale": 0.75, "hp": 16, "worth": 30, "wmin": 0.2, "wmax": 0.7, "rarity": "Rare", "full": 16, "heal": 8},
	"perch": {"zh": "河鲈", "en": "Perch", "model": "fish", "color": "#7CA655", "scale": 1.0, "hp": 28, "worth": 26, "wmin": 0.6, "wmax": 2.2, "rarity": "Common", "full": 24, "heal": 10},
	"bass": {"zh": "鲈鱼", "en": "Bass", "model": "fish", "color": "#4E7A42", "scale": 1.25, "hp": 36, "worth": 34, "wmin": 1.5, "wmax": 5.5, "rarity": "Common", "full": 30, "heal": 12},
	"carp": {"zh": "鲤鱼", "en": "Carp", "model": "fish", "color": "#C98A4B", "scale": 1.3, "hp": 40, "worth": 36, "wmin": 2.0, "wmax": 7.5, "rarity": "Common", "full": 32, "heal": 12},
	"koi": {"zh": "锦鲤", "en": "Koi Fish", "model": "fish", "color": "#FF4757", "scale": 1.25, "hp": 38, "worth": 68, "wmin": 1.8, "wmax": 6.0, "rarity": "Rare", "full": 34, "heal": 15},
	"salmon": {"zh": "三文鱼", "en": "Salmon", "model": "fish", "color": "#E66A65", "scale": 1.35, "hp": 45, "worth": 42, "wmin": 2.5, "wmax": 8.0, "rarity": "Common", "full": 38, "heal": 16},
	"pike": {"zh": "狗鱼", "en": "Pike", "model": "fish", "color": "#527D42", "scale": 1.55, "hp": 60, "worth": 55, "wmin": 3.0, "wmax": 11.0, "rarity": "Rare", "full": 40, "heal": 16},
	"piranha": {"zh": "食人鲳", "en": "Piranha", "model": "fish", "color": "#BD2D2D", "scale": 1.0, "hp": 50, "worth": 48, "wmin": 0.8, "wmax": 2.6, "rarity": "Common", "full": 28, "heal": 10, "aggro": true, "dmg": 8},
	"catfish": {"zh": "鲶鱼", "en": "Catfish", "model": "fish", "color": "#5C584E", "scale": 1.6, "hp": 70, "worth": 62, "wmin": 4.0, "wmax": 16.0, "rarity": "Common", "full": 45, "heal": 18},
	"gar": {"zh": "雀鳝", "en": "Gar", "model": "fish", "color": "#6E8558", "scale": 1.7, "hp": 75, "worth": 66, "wmin": 3.5, "wmax": 12.0, "rarity": "Rare", "full": 42, "heal": 16},
	"flying_fish": {"zh": "飞鱼", "en": "Flying Fish", "model": "fish", "color": "#57C4E5", "scale": 1.05, "hp": 32, "worth": 52, "wmin": 0.6, "wmax": 1.8, "rarity": "Rare", "full": 25, "heal": 12},
	"parrotfish": {"zh": "鹦嘴鱼", "en": "Parrotfish", "model": "fish", "color": "#26D9B8", "scale": 1.25, "hp": 55, "worth": 70, "wmin": 1.8, "wmax": 6.0, "rarity": "Rare", "full": 35, "heal": 15},
	"red_snapper": {"zh": "红鲷鱼", "en": "Red Snapper", "model": "fish", "color": "#E83B3B", "scale": 1.3, "hp": 62, "worth": 78, "wmin": 2.0, "wmax": 7.5, "rarity": "Common", "full": 38, "heal": 15},
	"triggerfish": {"zh": "引金鱼", "en": "Triggerfish", "model": "fish", "color": "#F2B705", "scale": 1.15, "hp": 52, "worth": 64, "wmin": 1.2, "wmax": 4.0, "rarity": "Common", "full": 30, "heal": 12},
	"yellow_boxfish": {"zh": "黄箱鲀", "en": "Yellow Boxfish", "model": "fish", "color": "#FFE600", "scale": 0.95, "hp": 42, "worth": 74, "wmin": 0.7, "wmax": 2.1, "rarity": "Rare", "full": 24, "heal": 12},
	"eel": {"zh": "鳗鱼", "en": "Eel", "model": "fish", "color": "#456B45", "scale": 1.55, "hp": 68, "worth": 85, "wmin": 1.5, "wmax": 5.5, "rarity": "Rare", "full": 34, "heal": 14},
	"seahorse": {"zh": "海马", "en": "Seahorse", "model": "fish", "color": "#FF9F43", "scale": 0.75, "hp": 20, "worth": 80, "wmin": 0.1, "wmax": 0.4, "rarity": "Rare", "full": 15, "heal": 10},
	"squid": {"zh": "鱿鱼", "en": "Squid", "model": "fish", "color": "#F5A3B7", "scale": 1.35, "hp": 65, "worth": 92, "wmin": 2.0, "wmax": 7.5, "rarity": "Rare", "full": 38, "heal": 16},
	"halibut": {"zh": "比目鱼", "en": "Halibut", "model": "fish", "color": "#94846F", "scale": 1.65, "hp": 85, "worth": 98, "wmin": 5.0, "wmax": 18.0, "rarity": "Common", "full": 48, "heal": 20},
	"mahi_mahi": {"zh": "鲯鳅", "en": "Mahi-mahi", "model": "fish", "color": "#2ED573", "scale": 1.75, "hp": 95, "worth": 115, "wmin": 6.0, "wmax": 22.0, "rarity": "Rare", "full": 52, "heal": 22},
	"sailfish": {"zh": "旗鱼", "en": "Sailfish", "model": "shark", "color": "#1E90FF", "scale": 1.05, "hp": 120, "worth": 155, "wmin": 18.0, "wmax": 52.0, "rarity": "Rare", "full": 60, "heal": 25},
	"stonefish": {"zh": "石头鱼", "en": "Stonefish", "model": "crab", "color": "#635D56", "scale": 1.15, "hp": 88, "worth": 110, "wmin": 1.5, "wmax": 4.5, "rarity": "Rare", "full": 28, "heal": 10, "aggro": true, "dmg": 12},
	"tigerfish": {"zh": "虎鱼", "en": "Tigerfish", "model": "fish", "color": "#D49B35", "scale": 1.6, "hp": 110, "worth": 125, "wmin": 4.0, "wmax": 15.0, "rarity": "Rare", "full": 45, "heal": 18, "aggro": true, "dmg": 14},
	"tuna": {"zh": "金枪鱼", "en": "Tuna", "model": "fish", "color": "#2C4B82", "scale": 2.1, "hp": 135, "worth": 145, "wmin": 15.0, "wmax": 55.0, "rarity": "Rare", "full": 60, "heal": 25},
	"blue_shark": {"zh": "蓝鲨", "en": "Blue Shark", "model": "shark", "color": "#3B74B8", "scale": 1.15, "hp": 185, "worth": 195, "wmin": 30.0, "wmax": 95.0, "rarity": "Rare", "full": 70, "heal": 30, "aggro": true, "dmg": 16},
	"hammerhead": {"zh": "锤头鲨", "en": "Hammerhead Shark", "model": "shark", "color": "#607D8B", "scale": 1.3, "hp": 230, "worth": 265, "wmin": 40.0, "wmax": 120.0, "rarity": "Legendary", "full": 78, "heal": 34, "aggro": true, "dmg": 20},
	"anglerfish": {"zh": "鮟鱇", "en": "Anglerfish", "model": "fish", "color": "#3C2E4A", "scale": 1.5, "hp": 140, "worth": 180, "wmin": 4.0, "wmax": 14.0, "rarity": "Rare", "full": 45, "heal": 20, "aggro": true, "dmg": 14},
	"manta": {"zh": "魔鬼鱼", "en": "Manta", "model": "albatross", "color": "#2F3E46", "scale": 0.75, "hp": 195, "worth": 235, "wmin": 35.0, "wmax": 110.0, "rarity": "Legendary", "full": 70, "heal": 32},
	"sunfish": {"zh": "翻车鱼", "en": "Sunfish", "model": "fish", "color": "#8EA4B8", "scale": 2.4, "hp": 220, "worth": 250, "wmin": 40.0, "wmax": 120.0, "rarity": "Legendary", "full": 80, "heal": 35},
	"narwhal": {"zh": "独角鲸", "en": "Narwhal", "model": "shark", "color": "#8FA7BF", "scale": 1.45, "hp": 270, "worth": 320, "wmin": 55.0, "wmax": 160.0, "rarity": "Legendary", "full": 85, "heal": 40},
	"goblin_shark": {"zh": "哥布林鲨", "en": "Goblin Shark", "model": "shark", "color": "#D98FA6", "scale": 1.35, "hp": 260, "worth": 310, "wmin": 45.0, "wmax": 130.0, "rarity": "Legendary", "full": 80, "heal": 35, "aggro": true, "dmg": 22},
	"oarfish": {"zh": "皇带鱼", "en": "Oarfish", "model": "fish", "color": "#DBE6F0", "scale": 2.5, "hp": 240, "worth": 360, "wmin": 25.0, "wmax": 90.0, "rarity": "Legendary", "full": 75, "heal": 30},
	"blobfish": {"zh": "水滴鱼", "en": "Blobfish", "model": "fish", "color": "#F0B2B8", "scale": 1.2, "hp": 90, "worth": 225, "wmin": 2.0, "wmax": 7.0, "rarity": "Rare", "full": 40, "heal": 20},
	"bing_bong": {"zh": "Bing Bong", "en": "Bing Bong", "model": "fish", "color": "#FF4DFF", "scale": 1.4, "hp": 150, "worth": 420, "wmin": 5.0, "wmax": 15.0, "rarity": "Legendary", "full": 90, "heal": 50},

	# === 5 MAIN ISLAND BOSSES ===
	"spider_crab": {"zh": "蜘蛛蟹", "en": "Spider Crab", "model": "spider_crab", "color": "#DC3C24", "scale": 1.25, "hp": 240, "worth": 280, "wmin": 45.0, "wmax": 68.0, "rarity": "Boss", "full": 90, "heal": 50, "boss": true, "boss_time": 160, "aggro": true, "dmg": 15},
	"giant_piranha": {"zh": "大食人鲳", "en": "Giant Piranha", "model": "giant_piranha", "color": "#388E60", "scale": 1.3, "hp": 440, "worth": 500, "wmin": 80.0, "wmax": 115.0, "rarity": "Boss", "full": 100, "heal": 60, "boss": true, "boss_time": 180, "aggro": true, "dmg": 20},
	"pufferfish": {"zh": "河鲀首领", "en": "Pufferfish Boss", "model": "pufferfish", "color": "#F0C747", "scale": 1.3, "hp": 640, "worth": 750, "wmin": 95.0, "wmax": 145.0, "rarity": "Boss", "full": 100, "heal": 60, "boss": true, "boss_time": 180, "aggro": true, "dmg": 24},
	"albatross": {"zh": "信天翁首领", "en": "Albatross Boss", "model": "albatross", "color": "#F2F2F5", "scale": 1.25, "hp": 880, "worth": 1020, "wmin": 60.0, "wmax": 95.0, "rarity": "Boss", "full": 100, "heal": 70, "boss": true, "boss_time": 200, "aggro": true, "dmg": 26},
	"bowhead_whale": {"zh": "变异弓头鲸", "en": "Mutated Bowhead Whale", "model": "bowhead_whale", "color": "#2B364D", "scale": 1.15, "hp": 1600, "worth": 2200, "wmin": 500.0, "wmax": 850.0, "rarity": "Boss", "full": 100, "heal": 100, "boss": true, "boss_time": 240, "aggro": true, "dmg": 34},
}

const BAITS := {
	"crab_bait": {"zh": "螃蟹饵", "en": "Crab Bait", "desc_zh": "诱捕螃蟹与贝类", "desc_en": "Catches crabs & crustaceans", "cost": 0, "tmin": 2.2, "tmax": 4.5, "pool": ["brown_crab", "rock_crab", "hermit_crab", "shrimp", "oyster", "starfish", "lobster"]},
	"empty_beer_can": {"zh": "空酒罐", "en": "Empty Beer Can", "desc_zh": "激怒并钓出1号岛首领：蜘蛛蟹！", "desc_en": "Ragebaits Island 1 Spider Crab Boss!", "cost": 40, "tmin": 2.8, "tmax": 4.5, "pool": ["spider_crab"]},
	"beginner_lure": {"zh": "新手鱼饵", "en": "Beginner Lure", "desc_zh": "捕获新手鱼类", "desc_en": "Catches beginner fish", "cost": 25, "tmin": 2.5, "tmax": 5.0, "pool": ["cod", "bluegill", "mackerel", "clownfish", "angelfish", "goldfish", "perch", "bass", "carp"]},
	"beginner_boss_lure": {"zh": "新手首领饵", "en": "Beginner Boss Lure", "desc_zh": "捕获强力大鱼与锦鲤", "desc_en": "Catches strong beginner fish", "cost": 90, "tmin": 3.0, "tmax": 5.5, "pool": ["koi", "salmon", "pike", "lobster", "tuna"]},
	"leech_bait": {"zh": "蚂蟥饵", "en": "Leech Bait", "desc_zh": "诱捕2号岛首领：大食人鲳！", "desc_en": "Bait for Island 2 Giant Piranha Boss!", "cost": 120, "tmin": 2.8, "tmax": 4.8, "pool": ["giant_piranha"]},
	"standard_lure": {"zh": "标准鱼饵", "en": "Standard Lure", "desc_zh": "捕获森林与珊瑚礁鱼类", "desc_en": "Catches standard reef & forest fish", "cost": 80, "tmin": 2.8, "tmax": 5.2, "pool": ["salmon", "pike", "piranha", "catfish", "gar", "flying_fish", "parrotfish", "red_snapper", "triggerfish", "yellow_boxfish"]},
	"standard_boss_lure": {"zh": "标准首领饵", "en": "Standard Boss Lure", "desc_zh": "捕获鲨鱼、旗鱼与金枪鱼", "desc_en": "Catches sharks, sailfish & tuna", "cost": 180, "tmin": 3.2, "tmax": 5.8, "pool": ["blue_shark", "sailfish", "tuna", "mahi_mahi", "halibut", "tigerfish"]},
	"carrot": {"zh": "胡萝卜", "en": "Carrot", "desc_zh": "诱捕3号岛首领：河鲀！", "desc_en": "Bait for Island 3 Pufferfish Boss!", "cost": 220, "tmin": 2.8, "tmax": 4.8, "pool": ["pufferfish"]},
	"pro_lure": {"zh": "专业鱼饵", "en": "Professional Lure", "desc_zh": "捕获深海稀有生物", "desc_en": "Catches professional deep-sea fish", "cost": 200, "tmin": 3.0, "tmax": 5.6, "pool": ["eel", "seahorse", "squid", "stonefish", "anglerfish", "blue_shark", "hammerhead", "manta"]},
	"pro_boss_lure": {"zh": "专业首领饵", "en": "Professional Boss Lure", "desc_zh": "召唤4号岛首领：信天翁！", "desc_en": "Summons Island 4 Albatross Boss!", "cost": 380, "tmin": 3.2, "tmax": 5.2, "pool": ["albatross"]},
	"sci_lure": {"zh": "科技鱼饵", "en": "Scientific Lure", "desc_zh": "捕获传说科技级深海巨兽", "desc_en": "Catches legendary scientific fish", "cost": 420, "tmin": 3.0, "tmax": 5.8, "pool": ["sunfish", "narwhal", "goblin_shark", "oarfish", "blobfish", "bing_bong"]},
	"sci_boss_lure": {"zh": "科技首领饵", "en": "Scientific Boss Lure", "desc_zh": "召唤5号岛最终首领：变异弓头鲸！", "desc_en": "Summons Island 5 Final Boss: Whale!", "cost": 650, "tmin": 3.2, "tmax": 5.2, "pool": ["bowhead_whale"]},
}

const WEAPONS := {
	"brass_knuckles": {"zh": "铜指虎", "en": "Brass Knuckles", "model": "brass_knuckles", "kind": "melee", "cost": 45, "dmg": 24, "rate": 2.6, "mag": 0, "pellets": 1, "spread": 0.0, "range": 3.4, "recoil": 0.04, "ads": 74.0},
	"knife": {"zh": "小刀", "en": "Knife", "model": "knife", "kind": "melee", "cost": 90, "dmg": 38, "rate": 2.2, "mag": 0, "pellets": 1, "spread": 0.0, "range": 3.8, "recoil": 0.05, "ads": 74.0},
	"pistol": {"zh": "手枪", "en": "Pistol", "model": "pistol", "kind": "ranged", "cost": 140, "dmg": 36, "rate": 4.2, "mag": 12, "pellets": 1, "spread": 0.014, "range": 95.0, "recoil": 0.08, "ads": 58.0},
	"bow": {"zh": "弓", "en": "Bow", "model": "bow", "kind": "bow", "cost": 220, "dmg": 82, "rate": 1.5, "mag": 1, "pellets": 1, "spread": 0.004, "range": 120.0, "recoil": 0.05, "ads": 50.0},
	"shotgun": {"zh": "霰弹枪", "en": "Shotgun", "model": "shotgun", "kind": "ranged", "cost": 280, "dmg": 22, "rate": 1.25, "mag": 6, "pellets": 7, "spread": 0.072, "range": 48.0, "recoil": 0.22, "ads": 60.0},
	"smg": {"zh": "冲锋枪", "en": "SMG", "model": "smg", "kind": "ranged", "cost": 340, "dmg": 24, "rate": 10.5, "mag": 30, "pellets": 1, "spread": 0.032, "range": 80.0, "recoil": 0.05, "ads": 56.0, "auto": true},
	"assault_rifle": {"zh": "突击步枪", "en": "Assault Rifle", "model": "assault_rifle", "kind": "ranged", "cost": 540, "dmg": 40, "rate": 7.8, "mag": 30, "pellets": 1, "spread": 0.018, "range": 130.0, "recoil": 0.07, "ads": 52.0, "auto": true},
	"sniper_rifle": {"zh": "狙击枪", "en": "Sniper Rifle", "model": "sniper_rifle", "kind": "ranged", "cost": 720, "dmg": 175, "rate": 0.9, "mag": 5, "pellets": 1, "spread": 0.002, "range": 240.0, "recoil": 0.25, "ads": 20.0, "sniper": true},
	"dynamite": {"zh": "炸药", "en": "Dynamite", "model": "dynamite", "kind": "explosive", "cost": 85, "dmg": 240, "rate": 1.0, "mag": 3, "pellets": 1, "spread": 0.0, "range": 30.0, "recoil": 0.04, "ads": 74.0},
}

const ATTACHMENTS := {
	"red_dot": {"zh": "红点瞄具", "en": "Red Dot Sight", "desc_zh": "瞄准视野更清晰，散布 -25%", "desc_en": "Cleaner ADS, -25% spread", "cost": 95},
	"sniper_scope": {"zh": "狙击镜", "en": "Sniper Scope", "desc_zh": "高倍瞄准缩放", "desc_en": "High-zoom scope ADS", "cost": 160},
	"laser_sight": {"zh": "激光瞄具", "en": "Laser Sight", "desc_zh": "腰射精准度 +35%", "desc_en": "+35% hipfire accuracy", "cost": 110},
	"compensator": {"zh": "制退器", "en": "Compensator", "desc_zh": "适度降低后坐力 -30%", "desc_en": "-30% recoil", "cost": 90},
	"suppressor": {"zh": "消音器", "en": "Suppressor", "desc_zh": "极大降低后坐力 -50%", "desc_en": "-50% recoil", "cost": 150},
	"extended_mag": {"zh": "扩容弹匣", "en": "Extended Mag", "desc_zh": "所有枪械弹匣容量 +50%", "desc_en": "+50% magazine capacity", "cost": 135},
}

const KILL_BONUSES := {
	"headshot": {"zh": "爆头", "en": "Headshot", "mult": 0.35},
	"spin360": {"zh": "360度转体击杀", "en": "360", "mult": 0.75},
	"noscope": {"zh": "无瞄具", "en": "No Scope", "mult": 0.50},
	"quickscope": {"zh": "瞬镜击杀", "en": "Quick Scope", "mult": 0.45},
	"longshot": {"zh": "远距离", "en": "Longshot", "mult": 0.35},
	"aerial": {"zh": "凌空制敌", "en": "Aerial", "mult": 0.40},
	"flyfishing": {"zh": "打飞靶", "en": "Fly Fishing", "mult": 0.50},
	"oneshot": {"zh": "一枪一个", "en": "One Shot One Kill", "mult": 0.25},
	"pointblank": {"zh": "近距离射击", "en": "Point Blank", "mult": 0.20},
	"lastbullet": {"zh": "尾弹击杀", "en": "Last Bullet", "mult": 0.30},
	"melee": {"zh": "近战", "en": "Melee", "mult": 0.25},
	"explosion": {"zh": "爆炸", "en": "Explosion", "mult": 0.20},
	"archery": {"zh": "弓箭击杀", "en": "Archery", "mult": 0.35},
	"double_kill": {"zh": "双杀", "en": "Double Kill", "mult": 0.30},
	"triple_kill": {"zh": "三杀", "en": "Triple Kill", "mult": 0.50},
}

func get_ice_servers() -> Array:
	return ICE_SERVERS.duplicate(true)
