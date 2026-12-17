--[[
	MafiaConfig (ModuleScript)
	置き場所: ReplicatedStorage > MafiaConfig

	Life as a Japanese Mafia（仮）試作品の設定。
	お金・階級・店・武器・NPCの強さなど、数字はすべてここで調整できます。
	サーバーとクライアントの両方から読まれます。
]]

local Config = {}

--------------------------------------------------------------------------------
-- テスト用
--------------------------------------------------------------------------------
-- 用心棒代を何倍にするか（テストで早く進めるため）。本番は 1 にする
Config.DEMO_INCOME_MULTIPLIER = 10
-- 対人戦（プレイヤー同士の攻撃）をありにするか
Config.PVP_ENABLED = true
-- ピストルを買える最低階級（設計では 3 = 幹部。テスト用に 1 = 見習いから）
Config.PISTOL_MIN_RANK = 1

--------------------------------------------------------------------------------
-- 組（プレイヤー1人 = 1つの組。試作品は事務所の土地が2つ）
--------------------------------------------------------------------------------
Config.FAMILIES = {
	{ name = "Sakurai-gumi", kanji = "桜井組", boss = "桜井", color = Color3.fromRGB(215, 45, 55) },
	{ name = "Tatsumi-gumi", kanji = "辰巳組", boss = "辰巳", color = Color3.fromRGB(235, 175, 45) },
	{ name = "Hayase-gumi", kanji = "早瀬組", boss = "早瀬", color = Color3.fromRGB(70, 180, 95) },
	{ name = "Washio-gumi", kanji = "鷲尾組", boss = "鷲尾", color = Color3.fromRGB(160, 85, 210) },
	{ name = "Himuro-gumi", kanji = "氷室組", boss = "氷室", color = Color3.fromRGB(225, 228, 235) },
	{ name = "Owada-gumi", kanji = "大和田組", boss = "大和田", color = Color3.fromRGB(240, 115, 40) },
}
-- 敵のNPCの組
Config.RIVAL = { name = "Kurogane-gumi", kanji = "黒鉄組", boss = "黒鉄", color = Color3.fromRGB(70, 150, 235) }

-- 階級。mentor = その階級に上がるための試練を出す上の人
-- （mentor.name が nil のときは自分の組の組長の名前になる）
Config.Ranks = {
	{ id = "Minarai", kanji = "見習い", mult = 1.0, hq = 1 },
	{
		id = "Aniki",
		kanji = "兄貴分",
		mult = 1.2,
		hq = 2,
		cost = 5000,
		mentor = {
			title = "兄貴分",
			name = "松本",
			line = "Talk is cheap, kid. Take two shops off those street punks and the family will notice you.",
		},
		trial = { kind = "claimShops", count = 2, text = "Take over 2 shops as turf" },
	},
	{
		id = "Kanbu",
		kanji = "幹部",
		mult = 1.5,
		hq = 3,
		cost = 30000,
		mentor = {
			title = "幹部",
			name = "鬼塚",
			line = "Turf is nice. Now hit the Kurogane-gumi where it hurts. Crack their safe and bring the money home.",
		},
		trial = { kind = "raidVault", count = 1, text = "Steal from the Kurogane-gumi safe" },
	},
	{
		id = "Wakagashira",
		kanji = "若頭",
		mult = 2.0,
		hq = 3,
		cost = 100000,
		mentor = {
			title = "若頭",
			name = "黒田",
			line = "You're climbing fast. Come back when the family has more work for you.",
		},
		comingSoon = true,
	},
	{
		id = "Kumicho",
		kanji = "組長",
		mult = 3.0,
		hq = 3,
		cost = 300000,
		mentor = { title = "組長", name = nil, line = "One day this chair could be yours." },
		comingSoon = true,
	},
}

--------------------------------------------------------------------------------
-- 店（fee = 1分あたりの用心棒代）
--------------------------------------------------------------------------------
-- home = true は「地元の店」（事務所の前。その組しか取れない・奪われない）
-- それ以外は激戦区の店（宣戦布告して奪い合う）。grade = 抗争ラウンドの点数（1分あたり）
Config.ShopTypes = {
	TakoyakiStall = { name = "Takoyaki Stall", kanji = "たこ焼き", fee = 50, minRank = 1, thugs = 0, home = true },
	YakisobaStall = { name = "Yakisoba Stall", kanji = "焼きそば", fee = 40, minRank = 1, thugs = 0, home = true },
	RamenStall = { name = "Ramen Stall", kanji = "屋台ラーメン", fee = 90, minRank = 1, thugs = 1, grade = 2 },
	YakitoriStall = { name = "Yakitori Stall", kanji = "焼き鳥", fee = 70, minRank = 1, thugs = 1, grade = 1 },
	OdenStall = { name = "Oden Stall", kanji = "おでん", fee = 70, minRank = 1, thugs = 2, grade = 1 },
	Izakaya = { name = "Izakaya", kanji = "居酒屋", fee = 150, minRank = 2, thugs = 2, grade = 3 },
}
-- 用心棒代は何分ぶんまで貯まるか（取りに行かないと止まる）
Config.FEE_CAP_MINUTES = 10

--------------------------------------------------------------------------------
-- 激戦区の抗争（他の組の店を奪うには宣戦布告が要る）
--------------------------------------------------------------------------------
Config.WAR_WARNING = 60 -- 宣戦布告から攻め始められるまで（秒）。持ち主が戻って守る時間
Config.WAR_WINDOW = 120 -- 攻めていられる時間（秒）。この間に奪えなければ守り切ったことになる
Config.WAR_CAPTURE = 20 -- 店の近くに居続けて奪い取るまでの時間（秒）。守る側が近くにいると止まる
Config.WAR_RADIUS = 14 -- 「店の近く」の距離
Config.WAR_DECLARE_HOLD = 1.5 -- 宣戦布告の長押し
Config.PROTECT_AFTER_TAKEOVER = 600 -- 奪われた店はしばらく誰も攻められない（秒）
Config.PROTECT_AFTER_DEFENSE = 300 -- 守り切った店も少しの間は攻められない（秒）
Config.RETAKE_LOCK = 900 -- 奪われた人は同じ店をこの間は奪い返せない（秒）
Config.CUSTODY_TIME = 1800 -- 持ち主が抜けた店は「預かり」になり、この間は誰も取れない（秒）。戻れば返ってくる
-- 抗争ラウンド：激戦区の店を持っていた時間 × 店の格で点数。区切りごとに上位の組に賞金
Config.TURF_ROUND = 3600
Config.WAR_DEFEND_REWARD = 800 -- 守り切った時のごほうび（階級の倍率がかかる）
Config.TURF_ROUND_PRIZES = { 6000, 3000, 1500 }

--------------------------------------------------------------------------------
-- 武器
--------------------------------------------------------------------------------
Config.Weapons = {
	Fists = {
		name = "Fists",
		kanji = "素手",
		melee = true,
		damage = { 7, 7, 7, 7, 12 }, -- 左・右・左・右、5発目はしめの蹴り（連打すると左右交互に殴る）
		range = 5.5,
		cooldown = 0.38,
		stagger = 0.35, -- 相手がよろける時間（よろけ中は銃を撃てない）
		knockback = 3,
		hint = "Click / tap to punch",
	},
	Bokuto = {
		name = "Bokuto",
		kanji = "木刀",
		price = 500,
		melee = true,
		damage = { 13, 13, 22 },
		range = 7.5,
		cooldown = 0.48,
		stagger = 0.6,
		knockback = 5,
		dash = true, -- 踏み込み（Qキー / スマホはDASHボタン）
		ownAttr = "OwnsBokuto",
		hint = "Q: dash in",
	},
	Katana = {
		name = "Katana",
		kanji = "日本刀",
		price = 8000,
		melee = true,
		damage = { 20, 20, 36 },
		range = 8.5,
		cooldown = 0.6,
		stagger = 0.75,
		knockback = 6,
		dash = true,
		parry = true, -- 受け流し（Fキー / スマホはGUARDボタン）
		ownAttr = "OwnsKatana",
		hint = "Q: dash in   F: parry",
	},
	Pistol = {
		name = "Pistol",
		kanji = "拳銃",
		price = 20000,
		melee = false,
		damage = 15,
		range = 90,
		cooldown = 0.35,
		drawTime = 0.3, -- 構えの時間（1.5秒以上撃っていないと、最初の1発の前にかかる）
		magazine = 8,
		reloadTime = 1.4,
		ammoPrice = 100, -- 1発の値段
		knockback = 1.5,
		stagger = 0.15,
		-- 距離ごとの命中率 { この距離まで, 命中率 }
		accuracy = { { 30, 0.95 }, { 60, 0.75 }, { 90, 0.5 } },
		-- 近すぎると狙いにくい（刀の間合いでは刀が強い）
		closeRange = 8,
		closeMult = 0.6,
		gun = true,
		ownAttr = "OwnsPistol",
		magAttr = "Mag",
		ammoAttr = "Ammo",
		hint = "R: reload",
	},
	Revolver = {
		name = "Revolver",
		kanji = "リボルバー",
		price = 50000,
		melee = false,
		damage = 34,
		range = 100,
		cooldown = 0.8,
		drawTime = 0.35,
		magazine = 6,
		reloadTime = 2.2,
		ammoPrice = 250,
		knockback = 4,
		stagger = 0.45,
		accuracy = { { 35, 0.95 }, { 70, 0.8 }, { 100, 0.55 } },
		closeRange = 8,
		closeMult = 0.6,
		gun = true,
		ownAttr = "OwnsRevolver",
		magAttr = "RMag",
		ammoAttr = "RAmmo",
		hint = "R: reload   (heavy hits)",
	},
}
-- 受け流し（日本刀）
Config.PARRY_WINDOW = 0.45 -- 押してからこの秒数の間に殴られると受け流す
Config.PARRY_COOLDOWN = 1.2
Config.PARRY_STAGGER = 1.3 -- 受け流された相手がよろける時間
Config.DASH_COOLDOWN = 2.5
Config.DASH_SPEED = 85
Config.COMBO_RESET = 0.9 -- この秒数あくと連続技が1発目に戻る

--------------------------------------------------------------------------------
-- 店で買える物
--------------------------------------------------------------------------------
Config.Items = {
	Bokuto = {
		name = "Bokuto",
		kanji = "木刀",
		price = Config.Weapons.Bokuto.price,
		grants = "Bokuto",
		desc = "Fast 3-hit combo. Q to dash in.",
	},
	Katana = {
		name = "Katana",
		kanji = "日本刀",
		price = Config.Weapons.Katana.price,
		grants = "Katana",
		minRank = 2,
		desc = "Heavy cuts. F to parry a blow and stagger the attacker.",
	},
	Pistol = {
		name = "Pistol",
		kanji = "拳銃",
		price = Config.Weapons.Pistol.price,
		grants = "Pistol",
		minRank = Config.PISTOL_MIN_RANK,
		desc = "Strong at range, weak up close. Comes with 1 magazine.",
	},
	Ammo10 = {
		name = "Ammo x10",
		kanji = "弾 ×10",
		price = Config.Weapons.Pistol.ammoPrice * 10,
		ammoFor = "Pistol",
		count = 10,
		desc = "Pistol rounds. Every shot costs money. Lost when you die.",
	},
	Revolver = {
		name = "Revolver",
		kanji = "リボルバー",
		price = Config.Weapons.Revolver.price,
		grants = "Revolver",
		minRank = 3,
		desc = "Slow, loud, hits hard. Comes with 1 cylinder.",
	},
	RevAmmo6 = {
		name = "Rounds x6",
		kanji = "弾 ×6",
		price = Config.Weapons.Revolver.ammoPrice * 6,
		ammoFor = "Revolver",
		count = 6,
		desc = "Revolver rounds. Lost when you die.",
	},
}
Config.Catalogs = {
	-- 骨董屋：表の品（刀）と、店主が奥から出す裏の品（銃と弾）。カウンターでも店主でも同じ品ぞろえ
	antique = {
		title = "Antique Shop",
		kanji = "骨董屋",
		items = { "Bokuto", "Katana", "Pistol", "Ammo10", "Revolver", "RevAmmo6" },
	},
}

--------------------------------------------------------------------------------
-- NPC
--------------------------------------------------------------------------------
Config.NPC = {
	Thug = { hp = 45, damage = 6, cooldown = 1.3, speed = 13, aggro = 22, leash = 45, reward = 150 },
	-- 縄張りになった店の見張り（その組と兄弟分以外が近づくと向かってくる）
	ShopGuard = { hp = 55, damage = 6, cooldown = 1.3, speed = 13, aggro = 12, leash = 26, reward = 150 },
	Guard = { hp = 70, damage = 8, cooldown = 1.2, speed = 14, aggro = 30, leash = 55, reward = 250 },
	Raider = { hp = 60, damage = 7, cooldown = 1.2, speed = 15, aggro = 14, leash = 999, reward = 300 },
	-- 子分（自分についてきて一緒に戦う）
	Henchman = { hp = 90, damage = 7, cooldown = 1.1, speed = 18, aggro = 16, leash = 40, reward = 120 },
	-- 依頼の取り立てで、払わずに逆らってくる男
	Debtor = { hp = 55, damage = 6, cooldown = 1.2, speed = 15, aggro = 10, leash = 70, reward = 0 },
}
-- 依頼（駅前の仲介屋から受ける自分だけの仕事。縄張りがなくても稼げる）
-- reward は階級の倍率がかかる。time = 制限時間（秒）
Config.Jobs = {
	Courier = { title = "Courier 運び屋", reward = 650, time = 120 },
	Collect = { title = "Debt collection 取り立て", reward = 850, time = 150, payChance = 0.5 },
	Patrol = { title = "Patrol 見回り", reward = 500, time = 120, stops = 3, radius = 7 },
}
Config.JOB_COOLDOWN = 12 -- 次の依頼を受けられるまで（秒）
Config.DEBTOR_NAMES = { "田中", "佐々木", "山口", "小林", "吉田", "松井", "大野", "石川" }

Config.HENCHMAN_COST = 2500 -- 1人雇う値段
Config.HENCHMAN_MAX = { 0, 1, 2, 3, 3 } -- 階級ごとの最大人数（見習いは0）
Config.HENCHMAN_RESPAWN = 30 -- やられた子分が事務所に戻ってくるまで（秒）

-- 子分を育てる（子分パネル：画面左の HENCHMEN ボタン）
Config.HENCH_LEVEL_MAX = 5
Config.HENCH_HP = { 90, 120, 155, 195, 240 } -- 体力（レベル1〜5）
Config.HENCH_POWER = { 1.0, 1.2, 1.4, 1.65, 1.9 } -- 腕っぷし（与えるダメージの倍率）
Config.HENCH_UPGRADE_COST = { 0, 1500, 3500, 7000, 12000 } -- そのレベルに上げる値段
Config.HENCH_NAME_MAX = 12 -- 名前の最大文字数
-- 子分に持たせる武器（順番に強くなる。買うと前の武器と入れ替わる）
Config.HenchWeapons = {
	{ id = "Fists", name = "Bare fists", kanji = "素手", price = 0, damage = 7, cooldown = 1.1, minRank = 1 },
	{
		id = "Bat",
		name = "Metal bat",
		kanji = "金属バット",
		price = 3000,
		damage = 10,
		cooldown = 1.25,
		minRank = 2,
	},
	{ id = "Dosu", name = "Dosu", kanji = "ドス", price = 8000, damage = 13, cooldown = 0.85, minRank = 2 },
	{ id = "Katana", name = "Katana", kanji = "日本刀", price = 18000, damage = 19, cooldown = 1.1, minRank = 3 },
}
-- 名前を付けるまでの仮の名前
Config.HENCH_NAMES = {
	"テツ",
	"リュウ",
	"マサ",
	"ゲン",
	"カズ",
	"シン",
	"タカ",
	"ヤス",
	"ジロー",
	"サブ",
	"ケン",
	"ショウ",
}
-- 見た目の格（体力と腕っぷしのレベルの合計がこれ以上で、アロハ → 組のスーツ）
Config.HENCH_TIER_AT = { 5, 8 }
-- チンピラは「どこかの組が縄張りにした店」にだけ立つ見張り。空いている店には誰もいない
-- （数は ShopTypes の thugs。地元の店は他の組が取れないので置かない）
Config.THUG_RESPAWN = 40 -- 倒された見張りが戻ってくるまで（秒）
Config.THUG_ARRIVE = 4 -- 店を取ってから見張りが来るまで（秒）
Config.GUARD_RESPAWN = 45
Config.RIVAL_GUARDS = 3

--------------------------------------------------------------------------------
-- 突撃（NPCの組の金庫を奪う／自分の事務所が襲われる）
--------------------------------------------------------------------------------
Config.RIVAL_VAULT_LOOT = 4000 -- 奪える金額（階級の倍率がかかる）
Config.RIVAL_VAULT_COOLDOWN = 180 -- 金庫がまた満タンになるまで（秒）
Config.CRACK_TIME = 3 -- 金庫をこじ開けるのにかかる時間
Config.CARRY_WALKSPEED = 12 -- 金を担いでいる間の速さ
Config.WALKSPEED = 16 -- 普通に歩く速さ
Config.SPRINT_WALKSPEED = 25 -- Shift で走る速さ（金を担いでいる間は走れない）

Config.RAID_FIRST_DELAY = { 150, 210 } -- 最初の突撃が来るまで（秒、この間のランダム）
Config.RAID_INTERVAL = { 240, 360 } -- 2回目以降
Config.RAID_WARNING = 12 -- 警報が鳴ってから来るまで（秒）
Config.RAID_RAIDERS = 2
Config.RAID_TIMEOUT = 120 -- この秒数で突撃班は帰る
Config.RAID_STEAL_TIME = 4 -- 金庫の前に何秒いられると盗まれるか
Config.RAID_STEAL_RATIO = 0.1 -- 盗まれる割合
Config.RAID_DEFEND_REWARD = 500

--------------------------------------------------------------------------------
-- その他
--------------------------------------------------------------------------------
-- セーブ（お金・階級・武器・実績・子分の数）。Studioで試すときは
-- 「Game Settings > Security > Enable Studio Access to API Services」をオンにすると保存される
Config.SAVE_ENABLED = true
Config.SAVE_KEY = "MafiaProto_v1" -- 変えると全員のデータがリセットされる
Config.AUTOSAVE_INTERVAL = 60
Config.START_MONEY = 300
Config.RESPAWN_TIME = 4
Config.SAFE_ZONE_Z = 2 -- これより北（駅前広場）は安全地帯

--------------------------------------------------------------------------------
-- 音
-- 効果音は Higgsfield（Mirelo）、BGM は Stable Audio で作った。音のファイルは assets/audio/、
-- 作り方は dev-tools/audio/。Roblox にアップロードしたら、その音の ID（数字）をここに書く。
-- 効果音は sfx_sheet.ogg（全部を1本につないだもの）を1回アップロードするだけでよい。
-- 1つずつ上げた音の ID があれば、そちらが優先。
-- どれも 0 のあいだ、効果音は Roblox に最初から入っている音で代わりに鳴り、BGM は鳴らない。
--------------------------------------------------------------------------------
Config.AudioIds = {
	sfx_sheet = 0, -- assets/audio/sfx_sheet.ogg（効果音ぜんぶ）
	-- 効果音を1つずつ上げた時だけ（assets/audio/sfx/*.ogg）
	fist_swing = 0, -- 素手の振り・ダッシュ
	fist_hit = 0, -- 素手が当たった
	heavy_hit = 0, -- しめの一撃・裏切られた
	blade_swing = 0, -- 木刀・刀の振り
	blade_hit = 0, -- 木刀・刀が当たった
	parry = 0, -- 受け流し
	draw = 0, -- 刀を抜く・構える
	pistol = 0,
	revolver = 0,
	reload = 0, -- 弾込め・銃を抜く
	cash = 0, -- お金が入った・買った
	alarm = 0, -- 突撃の警報・店の非常ベル
	ui = 0,
	ko = 0, -- 倒れた
	claim = 0, -- 店を取った・突撃を守り切った・盃
	rankup = 0, -- 昇格
	hyoshigi = 0, -- 街のできごと・盃の誘い
	-- BGM（assets/audio/music/*.ogg）
	bgm_city = 0, -- 夜の街（いつもの曲）
	bgm_war = 0, -- 突撃・危ないできごと・ケンカの最中
	bgm_hq = 0, -- 自分の事務所の中
}

-- sfx_sheet.ogg の中のどこにどの音があるか（秒）。dev-tools/audio/process.py が作る
-- assets/audio/sfx_sheet.json と同じ値（run_all.sh が食い違いを調べる）
Config.SfxSheet = {
	fist_swing = { 0.25, 0.566 },
	fist_hit = { 0.816, 1.204 },
	heavy_hit = { 1.454, 2.004 },
	blade_swing = { 2.254, 2.624 },
	blade_hit = { 2.874, 3.162 },
	parry = { 3.412, 4.362 },
	draw = { 4.612, 5.407 },
	pistol = { 5.657, 6.507 },
	revolver = { 6.757, 7.843 },
	reload = { 8.093, 9.543 },
	cash = { 9.793, 10.793 },
	alarm = { 11.043, 14.043 },
	ui = { 14.293, 14.413 },
	ko = { 14.663, 15.963 },
	claim = { 16.213, 19.207 },
	rankup = { 19.457, 23.257 },
	hyoshigi = { 23.507, 24.057 },
}

-- ID がまだ無い効果音の代わり：{ 標準の音, その時の高さ }
-- （それぞれ元のゲームで鳴っていた音と高さ。新しい音は高さ 1 がそのままの音）
Config.SoundFallback = {
	fist_swing = { "rbxasset://sounds/swordslash.wav", 1.5 },
	fist_hit = { "rbxasset://sounds/swordlunge.wav", 1.1 },
	heavy_hit = { "rbxasset://sounds/swordlunge.wav", 0.8 },
	blade_swing = { "rbxasset://sounds/swordslash.wav", 1 },
	blade_hit = { "rbxasset://sounds/swordlunge.wav", 1.1 },
	parry = { "rbxasset://sounds/swordlunge.wav", 1.9 },
	draw = { "rbxasset://sounds/unsheath.wav", 1 },
	pistol = { "rbxasset://sounds/Rocket shot.wav", 1.6 },
	revolver = { "rbxasset://sounds/Rocket shot.wav", 1.05 },
	reload = { "rbxasset://sounds/clickfast.wav", 0.9 },
	cash = { "rbxasset://sounds/electronicpingshort.wav", 1.2 },
	alarm = { "rbxasset://sounds/electronicpingshort.wav", 0.7 },
	ui = { "rbxasset://sounds/button.wav", 1 },
	ko = { "rbxasset://sounds/uuhhh.mp3", 1 },
	claim = { "rbxasset://sounds/unsheath.wav", 0.9 },
	rankup = { "rbxasset://sounds/unsheath.wav", 0.8 },
	hyoshigi = { "rbxasset://sounds/unsheath.wav", 1.1 },
}

-- BGM のループ（秒）。曲の頭は一度だけ流れ、そのあとはこの範囲をくり返す
-- （dev-tools/audio/process.py が拍に合わせて決めた値。assets/audio/music_loops.json と同じ）
Config.MusicLoops = {
	bgm_city = { 15.0, 100.333 },
	bgm_war = { 9.0, 79.294 },
	bgm_hq = { 9.0, 105.0 },
}
Config.MUSIC_VOLUME = 0.3
Config.MUSIC_FADE = 1.6 -- 曲の切り替えにかける秒数
Config.MUSIC_COMBAT_HOLD = 10 -- 最後に殴った・殴られてからこの秒数はケンカの曲
Config.HQ_MUSIC_RADIUS = 34 -- 自分の金庫からこの距離までは事務所の曲

local function assetUrl(id)
	if type(id) == "number" and id > 0 then
		return "rbxassetid://" .. string.format("%d", id)
	end
	return nil
end

-- 音の ID、そのまま鳴らす時の高さ、アップロード済みの音か、シートの中の範囲（秒）を返す
-- （ID が無い BGM は nil）
function Config.SoundFor(name)
	local own = assetUrl(Config.AudioIds[name])
	if own then
		return own, 1, true, nil
	end
	local sheet = assetUrl(Config.AudioIds.sfx_sheet)
	local region = Config.SfxSheet[name]
	if sheet and region then
		return sheet, 1, true, region
	end
	local fb = Config.SoundFallback[name]
	if fb then
		return fb[1], fb[2], false, nil
	end
	return nil, 1, false, nil
end

--------------------------------------------------------------------------------
-- 画面の文字（日本語にしたいときはここを書き換える）
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- 盃（同盟）: 2つの組まで。裏切ると「裏切り者」の肩書きがつく
--------------------------------------------------------------------------------
Config.ALLY_INVITE_TIME = 15 -- 返事を待つ秒数
Config.ALLY_JOINT_RANGE = 45 -- 金庫破りのとき、兄弟分がこの距離にいれば合同の仕事
Config.ALLY_JOINT_BONUS = 0.3 -- 合同の仕事は取り分 +30%（兄弟分にも30%）
Config.TRAITOR_TIME = 600 -- 裏切り者の肩書きが消えるまで（秒）
Config.ALLY_REFORM_COOLDOWN = 180 -- 裏切った人が次に盃を交わせるまで（秒）

--------------------------------------------------------------------------------
-- 街のイベント（数分ごとにどれかが起きる）
--------------------------------------------------------------------------------
Config.EVENT_FIRST = { 240, 330 } -- 最初のイベントまで（秒）
Config.EVENT_INTERVAL = { 300, 450 } -- その後の間隔
Config.Events = {
	Festival = {
		kanji = "祭",
		title = "MATSURI",
		desc = "Festival night! Protection money ×2.",
		time = 90,
		mult = 2,
	},
	BlackSale = {
		kanji = "闇市",
		title = "BLACK MARKET SALE",
		desc = "Ammo is half price at the antique shop.",
		time = 120,
		mult = 0.5,
	},
	ShopRaid = {
		kanji = "殴込",
		title = "KUROGANE ATTACK",
		desc = "The Kurogane-gumi are coming for %s's turf: %s!",
		time = 100, -- この時間で引き上げる
		warning = 15, -- 予告してから来るまで（秒）
		raiders = 3,
		hold = 12, -- 店の前にこの秒数いられると縄張りを取られる
		reward = 800,
		minRank = 2, -- 見習い（階級1）の縄張りは狙われない
	},
}

Config.Text = {
	money = "¥%s",
	nextGoal = "Next: %s",
	collect = "Collect",
	claim = "Claim turf",
	takeOver = "Take over turf",
	talk = "Talk",
	browse = "Browse",
	crack = "Crack safe",
	stash = "Stash loot",
	promote = "Get promoted  (¥%s)",
	raidWarning = "RAID INCOMING  %d",
	raidStarted = "The Kurogane-gumi are here! Protect your safe!",
	raidDefended = "Raid repelled! +¥%s",
	raidStolen = "They stole ¥%s from your safe...",
	raidLeft = "The raiders gave up and left.",
	promoted = "PROMOTED",
	turfTaken = "%s is now your turf!",
	turfLost = "%s was taken by %s!",
	noTurf = "No one's turf",
	declareWar = "Declare war",
	homeTag = "HOME",
	homeStatus = "Home turf of %s",
	homeClosed = "準備中  CLOSED",
	homeOnly = "That's %s's home turf. Only they can run it.",
	warDeclared = "You declared war on %s's %s! The attack starts in %ds.",
	warIncoming = "%s (%s) declared war on your %s! They attack in %ds. Get back and hold it!",
	warIncomingAlly = "Your sworn brother %s's %s is under a war declaration!",
	warNews = "%s declared war over %s!",
	warOpenAttacker = "War at %s! Stay near the shop for %ds to take it.",
	warOpenDefender = "War at %s! Stand by your shop to stop them.",
	warDefended = "You held %s! +¥%s",
	warFailed = "The attack on %s failed.",
	warStatusWarn = "WAR DECLARED  %s",
	warStatusOpen = "WAR  %d%%  ·  %s",
	protectStatus = "PROTECTED  %s",
	protectedFor = "%s is protected for %s.",
	retakeLock = "You can't retake %s for %s.",
	oneWar = "You're already fighting a war.",
	custodyStatus = "HELD (owner away)  %s",
	custodyBack = "%s was kept for you while you were away.",
	roundOver = "Turf round over! Top family: %s",
	takeJob = "Take a job",
	brokerName = "仲介屋 Broker",
	jobBusy = "You're on a job. Talk again to drop it.",
	jobDropped = "Job dropped.",
	jobWait = "No work right now. Come back in %ds.",
	jobStart = "Job: %s. Follow the marker!",
	jobDone = "Job done! +¥%s",
	jobFailed = "Job failed: %s",
	jobTimeUp = "time's up",
	jobDied = "you went down",
	pickUp = "Pick up the package",
	handOver = "Hand over the package",
	collectDebt = "Collect the debt",
	stepPickUp = "Pick up the package",
	stepDeliver = "Deliver the package (don't go down!)",
	stepCollect = "Find %s and collect the debt",
	stepFight = "%s won't pay. Rough him up!",
	stepPatrol = "Walk the beat: stop %d of %d",
	debtorPaid = "%s paid up.",
	roundPrize = "Turf round #%d place! +¥%s",
	rankTooLow = "You need to be %s for this.",
	notEnoughMoney = "Not enough money.",
	lootTaken = "You grabbed ¥%s! Bring it back to your office safe!",
	lootStashed = "Stashed ¥%s!",
	lootLost = "You dropped the loot...",
	carrying = "Carry the loot (¥%s) to your office safe!",
	ammoLost = "You lost your ammo.",
	safeEmpty = "The safe is empty. Come back in %ds.",
	noShootHere = "You can't shoot here.",
	outOfAmmo = "Out of ammo. The antique shop in the alley sells more.",
	comingSoon = "Not in this prototype yet.",
	noPlot = "All offices are taken. You're a guest for now.",
	safeZone = "SAFE ZONE",
	offerSakazuki = "Offer Sakazuki",
	sakazukiSent = "You offered the sakazuki to %s.",
	sakazukiDeclined = "%s declined the sakazuki.",
	sakazukiFormed = "%s and %s shared the sakazuki. They are sworn brothers now.",
	sakazukiBroken = "%s broke the sakazuki with %s!",
	betrayed = "%s betrayed you! The sakazuki is broken.",
	allyTurf = "That's your sworn brother's turf.",
	allyRaid = "Your sworn brother's office (%s) is being raided!",
	allyLeft = "Your sworn brother left the city.",
	jointJob = "Joint job with %s: +%d%%!",
	allyShare = "Your sworn brother %s pulled a job: +¥%s",
	cantAllyYet = "Nobody trusts a traitor yet. Wait %ds.",
	alreadyAllied = "Already has a sworn brother.",
	needFamily = "Both of you need your own family first.",
	traitor = "裏切り者",
	recruit = "Recruit kobun",
	recruited = "A new kobun joined you. (%d/%d)",
	henchFull = "You can't lead more kobun at your rank. (%d/%d)",
	henchLocked = "Become 兄貴分 (Aniki) to lead kobun.",
	henchDown = "Your kobun went down. He'll be back at the office in %ds.",
	shopRaidDefended = "You drove them off %s! +¥%s",
	shopRaidLost = "The Kurogane-gumi took %s from you...",
	shopRaidLeft = "The Kurogane-gumi gave up on %s.",
	shopUnderAttack = "%s is under attack! Defend it!",
}

--------------------------------------------------------------------------------
-- 共通の計算（サーバーとクライアントで同じ結果にするため、ここに置く）
--------------------------------------------------------------------------------
function Config.IsSafeZone(pos)
	return pos.Z > Config.SAFE_ZONE_Z
end

-- 距離から命中率を返す（射程外は 0）
function Config.Accuracy(dist, weapon)
	for _, step in ipairs((weapon or Config.Weapons.Pistol).accuracy) do
		if dist <= step[1] then
			return step[2]
		end
	end
	return 0
end

-- 12345 → "12,345"
function Config.FormatMoney(n)
	n = math.floor(n or 0)
	local s = tostring(math.abs(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return (n < 0 and "-" or "") .. out
end

-- 試練の進み具合 → 今の数, 必要な数
function Config.TrialProgress(rankDef, stats)
	if not rankDef or not rankDef.trial then
		return 0, 0
	end
	local trial = rankDef.trial
	local have = 0
	if trial.kind == "claimShops" then
		have = stats.turf or 0
	elseif trial.kind == "raidVault" then
		have = stats.raids or 0
	end
	return math.min(have, trial.count), trial.count
end

-- 画面に出す「次にやること」
function Config.NextGoal(rank, stats)
	local nextRank = Config.Ranks[rank + 1]
	if not nextRank then
		return "You run the family."
	end
	if nextRank.comingSoon then
		return "More ranks are coming in the full game."
	end
	local have, need = Config.TrialProgress(nextRank, stats)
	if have < need then
		return string.format("%s (%d/%d)", nextRank.trial.text, have, need)
	end
	if (stats.money or 0) < nextRank.cost then
		return string.format("Save ¥%s for your promotion", Config.FormatMoney(nextRank.cost))
	end
	return "Talk to your superior at the office to get promoted!"
end

return Config
