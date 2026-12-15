--[[
	MafiaWorld (ModuleScript)
	置き場所: ServerScriptService > MafiaWorld

	マップをスクリプトで組み立てます（新宿がモデルの架空の街）。
	  ・駅前広場（安全地帯）  新町駅 / 新町大ガード
	  ・歓楽町一番街のゲート → ネオン通り（南へ約220スタッド）
	  ・東へ抜ける路地「懐かし横丁」 / 突き当たりに骨董屋と闇の武器商人
	  ・西側に事務所の土地が2つ、東側に敵の組「黒鉄組」の本部
	  ・遠景のランドマーク: 新都庁 / 繭の塔 / 時計塔ビル / 歓楽町タワー

	座標: 北 = +Z（駅）、南 = -Z（通りの奥）、西 = -X、東 = +X
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage:WaitForChild("MafiaConfig"))

local World = {}

-- レイアウト
local FRONT = 18 -- 通り側の建物の正面（x = ±18）
local WEST_BACK = -62
local EAST_BACK = 95
local SOUTH_END = -220
local ALLEY_Z = -110
local ALLEY_HALF = 6

local rng = Random.new(20261214)
local map -- Folder

local C = {
	asphalt = Color3.fromRGB(36, 36, 42),
	sidewalk = Color3.fromRGB(82, 80, 86),
	plaza = Color3.fromRGB(96, 94, 100),
	lot = Color3.fromRGB(58, 58, 62),
	line = Color3.fromRGB(205, 205, 195),
	wood = Color3.fromRGB(120, 80, 48),
	darkWood = Color3.fromRGB(58, 38, 26),
	paleWood = Color3.fromRGB(205, 175, 125),
	tatami = Color3.fromRGB(176, 166, 110),
	steel = Color3.fromRGB(40, 40, 46),
	gold = Color3.fromRGB(212, 175, 70),
	cream = Color3.fromRGB(238, 230, 208),
	ink = Color3.fromRGB(20, 18, 18),
	signBg = Color3.fromRGB(18, 18, 24),
	lantern = Color3.fromRGB(235, 50, 45),
	warm = Color3.fromRGB(255, 205, 140),
}

local BUILDING_COLORS = {
	Color3.fromRGB(46, 46, 54),
	Color3.fromRGB(60, 54, 52),
	Color3.fromRGB(40, 44, 56),
	Color3.fromRGB(64, 62, 60),
	Color3.fromRGB(34, 34, 40),
	Color3.fromRGB(70, 60, 66),
}
local NEON_COLORS = {
	Color3.fromRGB(255, 60, 110),
	Color3.fromRGB(60, 200, 255),
	Color3.fromRGB(255, 190, 50),
	Color3.fromRGB(170, 90, 255),
	Color3.fromRGB(90, 255, 160),
	Color3.fromRGB(255, 120, 40),
}
-- 店の看板（架空の店。実在のブランドは使わない）
local SIGN_WORDS = {
	"カラオケ",
	"焼肉",
	"寿司",
	"中華",
	"喫茶",
	"BAR",
	"酒場",
	"串カツ",
	"天ぷら",
	"牛丼",
	"蕎麦",
	"鉄板焼",
	"占い",
	"古着",
	"ダーツ",
	"漫画喫茶",
	"餃子",
	"おでん",
	"スナック",
	"KARAOKE",
}
local signIndex = 0
local function nextSignWord()
	signIndex = signIndex % #SIGN_WORDS + 1
	return SIGN_WORDS[signIndex]
end

--------------------------------------------------------------------------------
-- 部品を作る小道具
--------------------------------------------------------------------------------
local function box(parent, size, cf, color, material, name)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if name then
		p.Name = name
	end
	p.Parent = parent
	return p
end

-- 当たり判定なし・影なしの飾り
local function deco(p)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local function neon(parent, size, cf, color, name)
	return deco(box(parent, size, cf, color, Enum.Material.Neon, name))
end

-- 円柱（軸は cf の X 方向）
local function cylinder(parent, length, diameter, cf, color, material)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.Size = Vector3.new(length, diameter, diameter)
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- 円柱を縦にする

local function light(parent, range, brightness, color)
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = brightness
	l.Color = color or C.warm
	l.Shadows = false
	l.Parent = parent
	return l
end

-- 縦書きにする（1文字ずつ改行）
local function vertical(s)
	local chars = {}
	for _, code in utf8.codes(s) do
		table.insert(chars, utf8.char(code))
	end
	return table.concat(chars, "\n")
end

-- 部品の面に文字を貼る（光る看板）
local function label(p, face, text, color, opts)
	opts = opts or {}
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.LightInfluence = opts.lit and 1 or 0
	sg.Brightness = opts.brightness or 1.6
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = opts.pps or 30
	local t = Instance.new("TextLabel")
	local pad = opts.pad or 0.06
	t.Size = UDim2.fromScale(1 - pad * 2, 1 - pad * 2)
	t.Position = UDim2.fromScale(pad, pad)
	t.BackgroundTransparency = 1
	t.Text = opts.vertical and vertical(text) or text
	t.TextScaled = true
	t.Font = opts.font or Enum.Font.GothamBlack
	t.TextColor3 = color
	t.TextStrokeColor3 = opts.stroke or Color3.new(0, 0, 0)
	t.TextStrokeTransparency = opts.strokeT or 0.5
	t.LineHeight = opts.vertical and 0.9 or 1
	t.Parent = sg
	sg.Parent = p
	return sg, t
end

--------------------------------------------------------------------------------
-- 夜の雰囲気
--------------------------------------------------------------------------------
local function setupLighting()
	for _, c in ipairs(Lighting:GetChildren()) do
		if c:IsA("Atmosphere") or c:IsA("BloomEffect") or c:IsA("ColorCorrectionEffect") or c:IsA("SunRaysEffect") then
			c:Destroy()
		end
	end
	Lighting.ClockTime = 22
	Lighting.Brightness = 1.2
	Lighting.Ambient = Color3.fromRGB(38, 36, 52)
	Lighting.OutdoorAmbient = Color3.fromRGB(70, 66, 96)
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.8
	Lighting.GlobalShadows = true

	local atmo = Instance.new("Atmosphere")
	atmo.Density = 0.24 -- 濃すぎると遠くの目印のビルが見えない
	atmo.Offset = 0.05
	atmo.Color = Color3.fromRGB(95, 75, 125)
	atmo.Decay = Color3.fromRGB(45, 30, 75)
	atmo.Glare = 0
	atmo.Haze = 1.2
	atmo.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.8
	bloom.Size = 28
	bloom.Threshold = 1.2
	bloom.Parent = Lighting

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Contrast = 0.12
	cc.Saturation = 0.12
	cc.TintColor = Color3.fromRGB(240, 235, 255)
	cc.Parent = Lighting
end

--------------------------------------------------------------------------------
-- 通りの建物
--------------------------------------------------------------------------------
-- side: -1 = 西側（正面は +X 向き）, 1 = 東側（正面は -X 向き）
local function buildBuilding(side, zA, zB, opts)
	opts = opts or {}
	local width = zA - zB
	local cz = (zA + zB) / 2
	local frontX = side * FRONT
	local backX = side == -1 and WEST_BACK or EAST_BACK
	local depth = math.abs(backX - frontX)
	local cx = (frontX + backX) / 2
	local height = opts.height or rng:NextInteger(22, 64)
	local color = BUILDING_COLORS[rng:NextInteger(1, #BUILDING_COLORS)]
	local mat = rng:NextNumber() < 0.5 and Enum.Material.Concrete or Enum.Material.SmoothPlastic

	local model = Instance.new("Model")
	model.Name = "Building"
	model.Parent = map
	box(model, Vector3.new(depth, height, width), CFrame.new(cx, height / 2, cz), color, mat)

	local streetFace = side == -1 and Enum.NormalId.Right or Enum.NormalId.Left
	local function facadeX(thickness)
		return frontX - side * thickness / 2
	end
	local accent = NEON_COLORS[rng:NextInteger(1, #NEON_COLORS)]

	-- 1階の店の明かり
	local glow = Color3.fromRGB(rng:NextInteger(150, 200), rng:NextInteger(110, 150), rng:NextInteger(70, 110))
	neon(model, Vector3.new(0.3, 5, width * 0.7), CFrame.new(facadeX(0.3), 3, cz), glow)

	-- 店の横長の看板
	local signW = width * 0.8
	local sign = deco(box(model, Vector3.new(0.6, 3, signW), CFrame.new(facadeX(0.6), 7.6, cz), C.signBg))
	label(sign, streetFace, opts.word or nextSignWord(), accent, { brightness = 2 })

	-- 縦看板（通りに突き出している）
	if height > 24 then
		local h = math.min(height - 14, 18)
		local sz = cz + width * 0.28
		local vs = deco(box(model, Vector3.new(3.4, h, 0.6), CFrame.new(frontX - side * 1.9, 11 + h / 2, sz), C.signBg))
		local word = nextSignWord()
		label(vs, Enum.NormalId.Front, word, accent, { vertical = true, brightness = 2.2 })
		label(vs, Enum.NormalId.Back, word, accent, { vertical = true, brightness = 2.2 })
		neon(model, Vector3.new(0.25, h, 0.7), CFrame.new(frontX - side * 3.65, 11 + h / 2, sz), accent)
	end

	-- 上の階の窓明かり
	local y = 15
	while y < height - 3 do
		if rng:NextNumber() < 0.7 then
			local wc = rng:NextNumber() < 0.5 and Color3.fromRGB(95, 110, 140) or Color3.fromRGB(140, 115, 85)
			neon(model, Vector3.new(0.2, 1.2, width * rng:NextNumber(0.4, 0.8)), CFrame.new(facadeX(0.2), y, cz), wc)
		end
		y += 7
	end

	-- 屋上の看板（たまに）
	if rng:NextNumber() < 0.3 then
		local rb = deco(
			box(model, Vector3.new(0.6, 6, width * 0.7), CFrame.new(frontX - side * 4, height + 3.5, cz), C.signBg)
		)
		label(rb, streetFace, nextSignWord(), NEON_COLORS[rng:NextInteger(1, #NEON_COLORS)], { brightness = 2.4 })
	end
	return model
end

local function buildRow(side, zStart, zEnd)
	local z = zStart
	while z > zEnd + 0.5 do
		local w = rng:NextInteger(14, 24)
		if z - w < zEnd + 8 then
			w = z - zEnd
		end
		buildBuilding(side, z, z - w)
		z -= w
	end
end

--------------------------------------------------------------------------------
-- 屋台
--------------------------------------------------------------------------------
-- origin: 屋台の中心（地面の高さ）。origin の -Z 側がお客さんの側
local function buildStall(origin, kanji, kind)
	local m = Instance.new("Model")
	m.Name = "Stall_" .. kind
	m.Parent = map
	local function L(x, y, z)
		return origin * CFrame.new(x, y, z)
	end
	local counter = box(m, Vector3.new(6, 3, 2.2), L(0, 1.5, 0), C.wood, Enum.Material.Wood, "Counter")
	box(m, Vector3.new(6.4, 0.2, 2.8), L(0, 3.1, -0.2), C.darkWood, Enum.Material.Wood)
	for _, x in ipairs({ -3, 3 }) do
		for _, z in ipairs({ -1.3, 1.3 }) do
			deco(box(m, Vector3.new(0.25, 4.4, 0.25), L(x, 5.2, z), C.darkWood, Enum.Material.Wood))
		end
	end
	deco(box(m, Vector3.new(7.2, 0.35, 3.8), L(0, 7.5, 0), Color3.fromRGB(165, 30, 32), Enum.Material.Fabric))
	-- のれん
	local noren =
		deco(box(m, Vector3.new(6.2, 1.5, 0.08), L(0, 6.5, -1.45), Color3.fromRGB(25, 30, 62), Enum.Material.Fabric))
	label(noren, Enum.NormalId.Front, kanji, Color3.fromRGB(245, 240, 230), { brightness = 1.2 })
	-- ちょうちん
	local lan = deco(cylinder(m, 1.3, 1.1, L(3.4, 6.1, -1.6) * UPRIGHT, C.lantern, Enum.Material.Neon))
	light(lan, 16, 1.4, Color3.fromRGB(255, 150, 90))
	-- 椅子
	for _, x in ipairs({ -1.8, 0, 1.8 }) do
		deco(cylinder(m, 1.6, 0.9, L(x, 0.8, -2.0) * UPRIGHT, Color3.fromRGB(150, 30, 30)))
	end
	if kind == "ramen" then
		deco(cylinder(m, 1, 1.3, L(-1.8, 3.7, 0.3) * UPRIGHT, Color3.fromRGB(180, 180, 185), Enum.Material.Metal))
	else
		deco(box(m, Vector3.new(2.4, 0.4, 0.8), L(1.2, 3.4, 0.3), C.ink, Enum.Material.Metal))
		neon(m, Vector3.new(2.2, 0.08, 0.6), L(1.2, 3.62, 0.3), Color3.fromRGB(255, 110, 30))
	end
	return m, counter
end

--------------------------------------------------------------------------------
-- 縄張りの旗（のぼり）
--------------------------------------------------------------------------------
function World.makeFlag(cf, family)
	local m = Instance.new("Model")
	m.Name = "TurfFlag"
	m.Parent = map
	deco(box(m, Vector3.new(0.22, 9, 0.22), cf * CFrame.new(0, 4.5, 0), C.darkWood, Enum.Material.Wood))
	deco(box(m, Vector3.new(1.9, 0.12, 0.12), cf * CFrame.new(1, 8.8, 0), C.darkWood, Enum.Material.Wood))
	local banner =
		deco(box(m, Vector3.new(1.8, 6.2, 0.08), cf * CFrame.new(1, 5.6, 0), family.color, Enum.Material.Fabric))
	label(banner, Enum.NormalId.Front, family.kanji, Color3.new(1, 1, 1), { vertical = true, brightness = 1.4 })
	label(banner, Enum.NormalId.Back, family.kanji, Color3.new(1, 1, 1), { vertical = true, brightness = 1.4 })
	return m
end

--------------------------------------------------------------------------------
-- 事務所（階級が上がるたびに大きくなる）
--------------------------------------------------------------------------------
-- W = 幅, D = 奥行き, H = 1階の高さ, T = 建物全体の高さ
local HQ_LEVELS = {
	{
		W = 16,
		D = 13,
		H = 9,
		T = 9,
		wall = C.wood,
		wallMat = Enum.Material.Wood,
		floor = C.tatami,
		floorMat = Enum.Material.Fabric,
	},
	{
		W = 22,
		D = 17,
		H = 11,
		T = 26,
		wall = Color3.fromRGB(88, 86, 90),
		wallMat = Enum.Material.Concrete,
		floor = Color3.fromRGB(92, 64, 44),
		floorMat = Enum.Material.WoodPlanks,
	},
	{
		W = 28,
		D = 21,
		H = 12,
		T = 36,
		wall = Color3.fromRGB(64, 62, 66),
		wallMat = Enum.Material.Concrete,
		floor = Color3.fromRGB(80, 55, 38),
		floorMat = Enum.Material.WoodPlanks,
	},
	{
		W = 30,
		D = 24,
		H = 12,
		T = 46,
		wall = Color3.fromRGB(28, 28, 32),
		wallMat = Enum.Material.SmoothPlastic,
		floor = Color3.fromRGB(40, 40, 46),
		floorMat = Enum.Material.Marble,
	},
}

-- origin: 入口の真ん中（地面）。origin の +Z が建物の奥、-Z が通り側
function World.buildHQ(origin, level, family, name, opts)
	opts = opts or {}
	local spec = HQ_LEVELS[math.clamp(level, 1, #HQ_LEVELS)]
	local W, D, H, T = spec.W, spec.D, spec.H, spec.T
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = map
	local function L(x, y, z)
		return origin * CFrame.new(x, y, z)
	end

	-- 床・壁
	box(m, Vector3.new(W, 0.4, D), L(0, 0.2, D / 2), spec.floor, spec.floorMat, "Floor")
	box(m, Vector3.new(W, H, 1), L(0, H / 2, D - 0.5), spec.wall, spec.wallMat)
	box(m, Vector3.new(1, H, D), L(-(W / 2 - 0.5), H / 2, D / 2), spec.wall, spec.wallMat)
	box(m, Vector3.new(1, H, D), L(W / 2 - 0.5, H / 2, D / 2), spec.wall, spec.wallMat)
	local doorW = 7
	local sideW = (W - doorW) / 2
	for _, s in ipairs({ -1, 1 }) do
		box(m, Vector3.new(sideW, H, 1), L(s * (doorW / 2 + sideW / 2), H / 2, 0.5), spec.wall, spec.wallMat)
	end
	box(m, Vector3.new(doorW, H - 8, 1), L(0, 8 + (H - 8) / 2, 0.5), spec.wall, spec.wallMat)

	-- 天井・上の階
	if T > H then
		local upper = box(m, Vector3.new(W, T - H, D), L(0, H + (T - H) / 2, D / 2), spec.wall, spec.wallMat)
		upper.Name = "UpperFloors"
		-- 窓
		local y = H + 4
		while y < T - 2 do
			neon(m, Vector3.new(W * 0.55, 1.3, 0.2), L(-W * 0.14, y, -0.1), Color3.fromRGB(125, 110, 85))
			y += 8
		end
		-- 縦の大看板（組の名前）
		local vh = T - H - 4
		local vs = deco(box(m, Vector3.new(3.6, vh, 0.6), L(W / 2 - 2.6, H + 2 + vh / 2, -0.4), C.signBg))
		label(
			vs,
			Enum.NormalId.Front,
			family.kanji,
			family.color,
			{ vertical = true, brightness = 2.6, font = Enum.Font.Antique }
		)
		neon(m, Vector3.new(0.25, vh, 0.7), L(W / 2 - 0.7, H + 2 + vh / 2, -0.4), family.color)
	else
		-- 長屋の瓦屋根
		box(m, Vector3.new(W + 2, 0.6, D + 2), L(0, H + 0.3, D / 2), Color3.fromRGB(48, 44, 46), Enum.Material.Slate)
		box(m, Vector3.new(W + 2, 1.2, 2), L(0, H + 1.2, D / 2), Color3.fromRGB(38, 34, 36), Enum.Material.Slate)
	end

	-- 部屋の明かり
	local lamp = neon(m, Vector3.new(2.2, 0.2, 2.2), L(0, H - 0.15, D / 2), C.warm)
	light(lamp, 28, 1.1, C.warm)

	-- 掛け軸（組の名前）
	local scroll = deco(box(m, Vector3.new(2.6, 6.2, 0.1), L(0, 4.9, D - 1.06), C.cream, Enum.Material.Fabric))
	label(scroll, Enum.NormalId.Front, family.kanji, C.ink, {
		vertical = true,
		font = Enum.Font.Antique,
		lit = true,
		strokeT = 1,
		pad = 0.12,
	})
	for _, y in ipairs({ 8.05, 1.75 }) do
		deco(cylinder(m, 3, 0.25, L(0, y, D - 1.12), C.darkWood, Enum.Material.Wood))
	end

	-- 机
	box(m, Vector3.new(6, 2.4, 2.4), L(-W / 2 + 5, 1.6, D - 5), C.darkWood, Enum.Material.Wood)

	-- 金庫
	local vault =
		box(m, Vector3.new(3.4, 4.2, 3), L(W / 2 - 3, 2.5, D - 3), C.steel, Enum.Material.DiamondPlate, "Vault")
	deco(
		cylinder(m, 0.3, 1.3, L(W / 2 - 3, 3, D - 4.6) * CFrame.Angles(0, math.pi / 2, 0), C.gold, Enum.Material.Metal)
	)
	deco(box(m, Vector3.new(0.2, 1.2, 0.2), L(W / 2 - 2.1, 2.3, D - 4.6), C.gold, Enum.Material.Metal))

	-- 入口の木の看板とちょうちん
	local plankY = math.min(H - 0.8, 9.5)
	local plank =
		deco(box(m, Vector3.new(math.min(W - 4, 9), 1.4, 0.3), L(0, plankY, -0.2), C.paleWood, Enum.Material.Wood))
	label(plank, Enum.NormalId.Front, family.kanji, C.ink, { font = Enum.Font.Antique, lit = true, strokeT = 1 })
	for i, s in ipairs({ -1, 1 }) do
		local lan =
			deco(cylinder(m, 2, 1.4, L(s * (doorW / 2 + 1.2), 6, -0.8) * UPRIGHT, family.color, Enum.Material.Neon))
		if i == 1 then
			light(lan, 18, 1.2, family.color)
		end
	end

	local result = {
		model = m,
		vault = vault,
		level = level,
		doorOut = L(0, 0, -3).Position,
		inside = L(0, 0, 4).Position,
		vaultApproach = L(W / 2 - 3, 0, D - 6.5).Position,
		npc = {
			mentor = L(-W / 2 + 5, 0.4, D - 2.4),
			boss = L(0, 0.4, D - 2.6),
			guard = L(W / 2 - 4, 0.4, 4),
			door1 = L(-5, 0, -3),
			door2 = L(5, 0, -3),
			inner = L(W / 2 - 7, 0.4, D - 5),
		},
	}

	if opts.spawn then
		local sp = Instance.new("SpawnLocation")
		sp.Name = "HQSpawn"
		sp.Anchored = true
		sp.Size = Vector3.new(4, 0.2, 4)
		sp.CFrame = L(0, 0.5, 4)
		sp.Transparency = 1
		sp.CanCollide = false
		sp.CanQuery = false
		sp.Duration = 3
		sp.Neutral = true
		sp.Parent = m
		result.spawn = sp
	end
	return result
end

-- 持ち主のいない土地（空き物件）
function World.buildEmptyLot(origin)
	local m = Instance.new("Model")
	m.Name = "EmptyLot"
	m.Parent = map
	local function L(x, y, z)
		return origin * CFrame.new(x, y, z)
	end
	for _, s in ipairs({ -1, 1 }) do
		deco(box(m, Vector3.new(0.3, 4, 0.3), L(s * 2.6, 2, 3), C.darkWood, Enum.Material.Wood))
	end
	local board = deco(box(m, Vector3.new(6, 3, 0.2), L(0, 4, 3), C.cream, Enum.Material.SmoothPlastic))
	label(board, Enum.NormalId.Front, "空き物件\nFOR RENT", C.ink, { lit = true, strokeT = 1 })
	return { model = m }
end

--------------------------------------------------------------------------------
-- 遠景のランドマーク（名前は架空。形だけ新宿っぽく）
--------------------------------------------------------------------------------
-- 目印のビルは通りの「抜け」から見える位置に置く
--   北（駅の向こう）: 新都庁・繭の塔・時計塔ビル  /  南（金星街の向こう）: 歓楽町タワー
local function buildLandmarks()
	local lm = Instance.new("Folder")
	lm.Name = "Landmarks"
	lm.Parent = map
	local red = Color3.fromRGB(255, 40, 40)

	-- 新都庁（ツインタワー）: 通りから見て左奥
	local base = Vector3.new(-80, 0, 340)
	box(
		lm,
		Vector3.new(80, 90, 46),
		CFrame.new(base + Vector3.new(0, 45, 0)),
		Color3.fromRGB(150, 148, 140),
		Enum.Material.Concrete
	)
	for _, dx in ipairs({ -22, 22 }) do
		local p = base + Vector3.new(dx, 0, 0)
		box(
			lm,
			Vector3.new(26, 170, 26),
			CFrame.new(p + Vector3.new(0, 85, 0)),
			Color3.fromRGB(160, 158, 150),
			Enum.Material.Concrete
		)
		box(
			lm,
			Vector3.new(18, 18, 18),
			CFrame.new(p + Vector3.new(0, 178, 0)) * CFrame.Angles(0, math.pi / 4, 0),
			Color3.fromRGB(150, 148, 140),
			Enum.Material.Concrete
		)
		neon(lm, Vector3.new(1.2, 1.2, 1.2), CFrame.new(p + Vector3.new(0, 188, 0)), red)
		-- 窓の縦線（通りの方 = -Z の面）
		for i = -2, 2 do
			neon(
				lm,
				Vector3.new(0.4, 140, 0.6),
				CFrame.new(p + Vector3.new(i * 4, 90, -13.2)),
				Color3.fromRGB(150, 165, 190)
			)
		end
	end
	local s1 = deco(box(lm, Vector3.new(40, 8, 1), CFrame.new(base + Vector3.new(0, 80, -23.6)), C.signBg))
	label(s1, Enum.NormalId.Front, "新都庁", Color3.fromRGB(230, 230, 240), { brightness = 1.6 })

	-- 繭の塔（たまご形のビル）: 右奥
	local mpos = Vector3.new(75, 0, 300)
	local cocoon = box(
		lm,
		Vector3.new(50, 200, 50),
		CFrame.new(mpos + Vector3.new(0, 100, 0)),
		Color3.fromRGB(110, 135, 150),
		Enum.Material.Glass
	)
	cocoon.Transparency = 0.1
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = cocoon
	for i = 1, 4 do
		local y = 30 + i * 35
		local w = 46 - math.abs(i - 2.5) * 8
		neon(
			lm,
			Vector3.new(w, 1.2, 1),
			CFrame.new(mpos + Vector3.new(0, y, -25 + math.abs(i - 2.5) * 3)),
			Color3.fromRGB(170, 220, 255)
		)
	end
	neon(lm, Vector3.new(1.2, 1.2, 1.2), CFrame.new(mpos + Vector3.new(0, 201, 0)), red)

	-- 時計塔ビル（とんがり屋根と時計）: 正面のずっと奥
	local cpos = Vector3.new(10, 0, 440)
	box(
		lm,
		Vector3.new(40, 160, 36),
		CFrame.new(cpos + Vector3.new(0, 80, 0)),
		Color3.fromRGB(120, 122, 130),
		Enum.Material.Concrete
	)
	box(
		lm,
		Vector3.new(30, 30, 28),
		CFrame.new(cpos + Vector3.new(0, 175, 0)),
		Color3.fromRGB(110, 112, 120),
		Enum.Material.Concrete
	)
	box(
		lm,
		Vector3.new(20, 30, 18),
		CFrame.new(cpos + Vector3.new(0, 205, 0)),
		Color3.fromRGB(100, 102, 110),
		Enum.Material.Concrete
	)
	box(
		lm,
		Vector3.new(2, 50, 2),
		CFrame.new(cpos + Vector3.new(0, 245, 0)),
		Color3.fromRGB(90, 90, 96),
		Enum.Material.Metal
	)
	neon(lm, Vector3.new(1.2, 1.2, 1.2), CFrame.new(cpos + Vector3.new(0, 271, 0)), red)
	local clock = deco(
		cylinder(
			lm,
			0.6,
			14,
			CFrame.new(cpos + Vector3.new(0, 175, -14.3)) * CFrame.Angles(0, math.pi / 2, 0),
			Color3.fromRGB(235, 230, 210),
			Enum.Material.Neon
		)
	)
	clock.Name = "Clock"
	deco(box(lm, Vector3.new(0.6, 5.5, 0.3), CFrame.new(cpos + Vector3.new(0, 177.5, -14.7)), C.ink))
	deco(box(lm, Vector3.new(4, 0.6, 0.3), CFrame.new(cpos + Vector3.new(2, 175, -14.7)), C.ink))

	-- 歓楽町タワー（ガラスの高いビル）: 南の突き当たりの向こう
	local kpos = Vector3.new(28, 0, -330)
	local tower = box(
		lm,
		Vector3.new(40, 220, 34),
		CFrame.new(kpos + Vector3.new(0, 110, 0)),
		Color3.fromRGB(60, 90, 120),
		Enum.Material.Glass
	)
	tower.Transparency = 0.05
	local wedge = Instance.new("WedgePart")
	wedge.Anchored = true
	wedge.Size = Vector3.new(40, 30, 34)
	-- 斜めの屋根は通り（+Z）の方へ下がる
	wedge.CFrame = CFrame.new(kpos + Vector3.new(0, 235, 0)) * CFrame.Angles(0, math.pi, 0)
	wedge.Color = Color3.fromRGB(60, 90, 120)
	wedge.Material = Enum.Material.Glass
	wedge.Parent = lm
	local stripes = { Color3.fromRGB(255, 80, 160), Color3.fromRGB(120, 200, 255), Color3.fromRGB(255, 210, 90) }
	for i, col in ipairs(stripes) do
		neon(lm, Vector3.new(0.6, 200, 0.6), CFrame.new(kpos + Vector3.new(-12 + i * 6, 105, 17.4)), col)
	end
	local ks = deco(box(lm, Vector3.new(8, 40, 0.8), CFrame.new(kpos + Vector3.new(-14, 150, 17.6)), C.signBg))
	label(
		ks,
		Enum.NormalId.Back,
		"歓楽町タワー",
		Color3.fromRGB(255, 120, 200),
		{ vertical = true, brightness = 2.4 }
	)
end

--------------------------------------------------------------------------------
-- 全体を組み立てる
--------------------------------------------------------------------------------
function World.build()
	-- Studio の「Baseplate」テンプレートに最初からある物は片付ける
	for _, name in ipairs({ "Baseplate", "SpawnLocation" }) do
		local old = workspace:FindFirstChild(name)
		if old and old:IsA("BasePart") then
			old:Destroy()
		end
	end
	local oldMap = workspace:FindFirstChild("Map")
	if oldMap then
		oldMap:Destroy()
	end
	map = Instance.new("Folder")
	map.Name = "Map"
	map.Parent = workspace

	setupLighting()

	-- 地面
	box(map, Vector3.new(560, 2, 560), CFrame.new(16, -1, -80), C.asphalt, Enum.Material.Asphalt, "Ground")
	for _, s in ipairs({ -1, 1 }) do
		box(
			map,
			Vector3.new(8, 0.5, 220),
			CFrame.new(s * 14, 0.25, -110),
			C.sidewalk,
			Enum.Material.Pavement,
			"Sidewalk"
		)
	end
	box(map, Vector3.new(140, 0.2, 92), CFrame.new(0, 0.1, 46), C.plaza, Enum.Material.Pavement, "StationPlaza")
	box(
		map,
		Vector3.new(77, 0.3, ALLEY_HALF * 2),
		CFrame.new(56.5, 0.15, ALLEY_Z),
		Color3.fromRGB(70, 60, 55),
		Enum.Material.Cobblestone,
		"AlleyFloor"
	)

	-- 道路の線・横断歩道
	for z = -8, SOUTH_END + 6, -10 do
		deco(box(map, Vector3.new(0.35, 0.05, 5), CFrame.new(0, 0.025, z), C.line))
	end
	for x = -8.75, 8.75, 2.5 do
		deco(box(map, Vector3.new(1.2, 0.05, 5), CFrame.new(x, 0.025, -4), C.line))
	end

	-- 街灯
	local lampZ = { west = { -18, -54, -84, -120, -184, -204 }, east = { -18, -54, -90, -126, -162, -212 } }
	for side, list in pairs(lampZ) do
		local sx = side == "west" and -1 or 1
		for _, z in ipairs(list) do
			box(
				map,
				Vector3.new(0.4, 11, 0.4),
				CFrame.new(sx * 11, 6, z),
				Color3.fromRGB(30, 30, 34),
				Enum.Material.Metal
			)
			deco(
				box(
					map,
					Vector3.new(3, 0.3, 0.3),
					CFrame.new(sx * 9.6, 11.4, z),
					Color3.fromRGB(30, 30, 34),
					Enum.Material.Metal
				)
			)
			local head =
				neon(map, Vector3.new(1.6, 0.35, 0.8), CFrame.new(sx * 8.4, 11.2, z), Color3.fromRGB(255, 214, 150))
			light(head, 24, 1.3, Color3.fromRGB(255, 214, 150))
		end
	end

	-- 歓楽町一番街のゲート
	for _, sx in ipairs({ -1, 1 }) do
		box(
			map,
			Vector3.new(1.6, 22, 1.6),
			CFrame.new(sx * 16.5, 11, 0),
			Color3.fromRGB(30, 30, 34),
			Enum.Material.Metal
		)
		neon(map, Vector3.new(1.8, 1, 1.8), CFrame.new(sx * 16.5, 22.4, 0), Color3.fromRGB(255, 210, 120))
	end
	local gate = box(
		map,
		Vector3.new(38, 4.6, 1.4),
		CFrame.new(0, 19, 0),
		Color3.fromRGB(170, 18, 28),
		Enum.Material.SmoothPlastic,
		"GateSign"
	)
	label(
		gate,
		Enum.NormalId.Front,
		"歓楽町一番街",
		Color3.fromRGB(255, 245, 230),
		{ brightness = 2.2, pps = 20 }
	)
	label(gate, Enum.NormalId.Back, "歓楽町一番街", Color3.fromRGB(255, 245, 230), { brightness = 2.2, pps = 20 })
	for _, y in ipairs({ 16.55, 21.45 }) do
		neon(map, Vector3.new(38.6, 0.35, 1.6), CFrame.new(0, y, 0), Color3.fromRGB(255, 210, 120))
	end
	local plate = deco(box(map, Vector3.new(16, 1.2, 0.5), CFrame.new(0, 15.6, 0), C.signBg))
	label(plate, Enum.NormalId.Back, "KANRAKU-CHO ICHIBANGAI", Color3.fromRGB(255, 220, 150), { brightness = 2 })
	label(plate, Enum.NormalId.Front, "KANRAKU-CHO ICHIBANGAI", Color3.fromRGB(255, 220, 150), { brightness = 2 })

	-- 新町駅
	box(
		map,
		Vector3.new(110, 24, 14),
		CFrame.new(0, 12, 88),
		Color3.fromRGB(72, 72, 80),
		Enum.Material.Concrete,
		"Station"
	)
	neon(map, Vector3.new(90, 5, 0.3), CFrame.new(0, 3.5, 80.9), Color3.fromRGB(190, 215, 245))
	local stSign = deco(box(map, Vector3.new(30, 5, 0.6), CFrame.new(0, 17, 80.6), C.signBg))
	label(stSign, Enum.NormalId.Front, "新町駅", Color3.fromRGB(250, 250, 255), { brightness = 2.2 })
	local stEn = deco(box(map, Vector3.new(24, 1.6, 0.4), CFrame.new(0, 13.4, 80.6), C.signBg))
	label(stEn, Enum.NormalId.Front, "SHINMACHI STATION", Color3.fromRGB(210, 230, 255), { brightness = 2 })
	neon(map, Vector3.new(110, 0.5, 0.4), CFrame.new(0, 23.6, 80.8), Color3.fromRGB(235, 240, 255))

	-- 新町大ガード（線路の高架）
	box(
		map,
		Vector3.new(150, 3, 12),
		CFrame.new(0, 13.5, 30),
		Color3.fromRGB(46, 44, 42),
		Enum.Material.Metal,
		"OverpassDeck"
	)
	for _, x in ipairs({ -60, -24, 24, 60 }) do
		box(map, Vector3.new(2.5, 12, 10), CFrame.new(x, 6, 30), Color3.fromRGB(56, 54, 52), Enum.Material.Concrete)
	end
	local gd = deco(box(map, Vector3.new(22, 2.4, 0.4), CFrame.new(0, 13.5, 23.8), C.signBg))
	label(gd, Enum.NormalId.Front, "新町大ガード", Color3.fromRGB(240, 240, 240), { brightness = 1.8 })
	box(map, Vector3.new(70, 6, 5), CFrame.new(20, 18, 30), Color3.fromRGB(190, 190, 196), Enum.Material.Metal, "Train")
	neon(map, Vector3.new(66, 1.6, 5.2), CFrame.new(20, 18.8, 30), Color3.fromRGB(230, 228, 200))

	-- 広場の両側の大きな建物
	box(map, Vector3.new(18, 40, 80), CFrame.new(-54, 20, 40), Color3.fromRGB(58, 56, 64), Enum.Material.Concrete)
	local dept = deco(box(map, Vector3.new(0.6, 6, 30), CFrame.new(-44.7, 30, 50), C.signBg))
	label(dept, Enum.NormalId.Right, "百貨店", Color3.fromRGB(255, 225, 170), { brightness = 2 })
	box(map, Vector3.new(51, 34, 80), CFrame.new(70.5, 17, 40), Color3.fromRGB(50, 50, 58), Enum.Material.Concrete)
	local screen = deco(
		box(map, Vector3.new(0.6, 12, 24), CFrame.new(44.7, 22, 45), Color3.fromRGB(20, 40, 80), Enum.Material.Neon)
	)
	label(
		screen,
		Enum.NormalId.Left,
		"歓楽町へようこそ\nWELCOME TO KANRAKU-CHO",
		Color3.new(1, 1, 1),
		{ brightness = 2 }
	)

	-- 安全地帯のスポーン（事務所を持てなかった人用）
	local stationSpawn = Instance.new("SpawnLocation")
	stationSpawn.Name = "StationSpawn"
	stationSpawn.Anchored = true
	stationSpawn.Size = Vector3.new(6, 0.2, 6)
	stationSpawn.CFrame = CFrame.new(0, 0.3, 55)
	stationSpawn.Transparency = 1
	stationSpawn.CanCollide = false
	stationSpawn.CanQuery = false
	stationSpawn.Duration = 3
	stationSpawn.Neutral = true
	stationSpawn.Parent = map

	-- 通りの建物（西側）
	buildRow(-1, 0, -42)
	buildRow(-1, -78, -132)
	buildRow(-1, -168, SOUTH_END)
	-- 通りの建物（東側）
	buildRow(1, 0, ALLEY_Z + ALLEY_HALF)
	buildRow(1, ALLEY_Z - ALLEY_HALF, -130)
	buildRow(1, -150, -172)
	buildRow(1, -208, SOUTH_END)

	-- 通りの突き当たり（金星街）
	box(
		map,
		Vector3.new(160, 30, 18),
		CFrame.new(16.5, 15, SOUTH_END - 9),
		Color3.fromRGB(44, 40, 48),
		Enum.Material.Concrete,
		"SouthEnd"
	)
	-- 看板は壁の手前に出す（壁の面は SOUTH_END）
	local kin = deco(box(map, Vector3.new(4, 20, 0.6), CFrame.new(-6, 16, SOUTH_END + 0.35), C.signBg))
	label(kin, Enum.NormalId.Back, "金星街", Color3.fromRGB(255, 215, 90), { vertical = true, brightness = 2.4 })
	local kin2 = deco(box(map, Vector3.new(24, 4, 0.6), CFrame.new(14, 9, SOUTH_END + 0.35), C.signBg))
	label(kin2, Enum.NormalId.Back, "BAR  スナック  居酒屋", Color3.fromRGB(255, 120, 180), { brightness = 2.2 })

	-- 見えない外壁
	local walls = {
		{ Vector3.new(2, 200, 340), Vector3.new(WEST_BACK - 1, 100, -72) },
		{ Vector3.new(2, 200, 340), Vector3.new(EAST_BACK + 1, 100, -72) },
		{ Vector3.new(162, 200, 2), Vector3.new(16.5, 100, 94) },
		{ Vector3.new(162, 200, 2), Vector3.new(16.5, 100, -238) },
	}
	for _, w in ipairs(walls) do
		local p = box(map, w[1], CFrame.new(w[2]), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, "Boundary")
		p.Transparency = 1
		p.CanQuery = false
		p.CastShadow = false
	end

	----------------------------------------------------------------------------
	-- 事務所の土地（西側に2つ）
	----------------------------------------------------------------------------
	local plots = {}
	for i, zc in ipairs({ -60, -150 }) do
		box(map, Vector3.new(44, 0.2, 36), CFrame.new(-40, 0.1, zc), C.lot, Enum.Material.Concrete, "Lot" .. i)
		plots[i] = {
			index = i,
			origin = CFrame.new(-24, 0, zc) * CFrame.Angles(0, -math.pi / 2, 0),
			lotMin = Vector3.new(WEST_BACK, -10, zc - 18),
			lotMax = Vector3.new(-FRONT, 100, zc + 18),
			streetPoint = Vector3.new(-4, 0, zc),
			family = Config.FAMILIES[i],
		}
	end

	----------------------------------------------------------------------------
	-- 黒鉄組の本部（東側）
	----------------------------------------------------------------------------
	box(map, Vector3.new(77, 0.2, 36), CFrame.new(56.5, 0.1, -190), C.lot, Enum.Material.Concrete, "RivalLot")
	box(map, Vector3.new(44, 40, 36), CFrame.new(73, 20, -190), Color3.fromRGB(34, 34, 40), Enum.Material.Concrete)
	local rival = {
		origin = CFrame.new(24, 0, -190) * CFrame.Angles(0, math.pi / 2, 0),
	}

	----------------------------------------------------------------------------
	-- 店（屋台・居酒屋）
	----------------------------------------------------------------------------
	local shops = {}
	local function addStall(id, typeId, origin, kind)
		local def = Config.ShopTypes[typeId]
		local _, counter = buildStall(origin, def.kanji, kind)
		table.insert(shops, {
			id = id,
			typeId = typeId,
			promptPart = counter,
			labelPart = counter,
			flagCF = origin * CFrame.new(-5.8, 0, 0.5),
			thugCFs = {
				origin * CFrame.new(-1.5, 0, -4.5),
				origin * CFrame.new(1.5, 0, -4.5),
			},
		})
	end
	-- 東の歩道の屋台ラーメン（客側 = 通り = -X）
	addStall("ramen1", "RamenStall", CFrame.new(13.5, 0.5, -30) * CFrame.Angles(0, math.pi / 2, 0), "ramen")
	-- 西の歩道の焼き鳥（客側 = +X）
	addStall("yakitori", "YakitoriStall", CFrame.new(-13.5, 0.5, -95) * CFrame.Angles(0, -math.pi / 2, 0), "yakitori")
	-- 路地の屋台ラーメン（客側 = 路地の真ん中 = +Z）
	addStall("ramen2", "RamenStall", CFrame.new(50, 0.3, ALLEY_Z - 3.6) * CFrame.Angles(0, math.pi, 0), "ramen")

	-- 居酒屋（東側の建物 z -130〜-150）
	do
		local m = Instance.new("Model")
		m.Name = "Izakaya"
		m.Parent = map
		box(
			m,
			Vector3.new(EAST_BACK - FRONT, 26, 20),
			CFrame.new((FRONT + EAST_BACK) / 2, 13, -140),
			Color3.fromRGB(86, 58, 40),
			Enum.Material.WoodPlanks
		)
		local door = box(
			m,
			Vector3.new(0.4, 7, 6),
			CFrame.new(FRONT - 0.2, 3.5, -140),
			Color3.fromRGB(40, 28, 20),
			Enum.Material.Wood,
			"Entrance"
		)
		local noren = deco(
			box(
				m,
				Vector3.new(0.1, 2.2, 6.4),
				CFrame.new(FRONT - 0.5, 6, -140),
				Color3.fromRGB(25, 30, 62),
				Enum.Material.Fabric
			)
		)
		label(noren, Enum.NormalId.Left, "居酒屋", Color3.new(1, 1, 1), { brightness = 1.2 })
		local big = deco(box(m, Vector3.new(0.6, 4, 16), CFrame.new(FRONT - 0.3, 10.5, -140), C.signBg))
		label(
			big,
			Enum.NormalId.Left,
			"居酒屋 赤ちょうちん",
			Color3.fromRGB(255, 90, 70),
			{ brightness = 2.2 }
		)
		neon(m, Vector3.new(0.3, 5, 4), CFrame.new(FRONT - 0.15, 3, -134), Color3.fromRGB(190, 140, 90))
		neon(m, Vector3.new(0.3, 5, 4), CFrame.new(FRONT - 0.15, 3, -146), Color3.fromRGB(190, 140, 90))
		for i, z in ipairs({ -136, -144 }) do
			local lan =
				deco(cylinder(m, 2, 1.5, CFrame.new(FRONT - 1, 6.5, z) * UPRIGHT, C.lantern, Enum.Material.Neon))
			if i == 1 then
				light(lan, 18, 1.4, Color3.fromRGB(255, 130, 90))
			end
		end
		local facing = CFrame.Angles(0, math.pi / 2, 0) -- 通り（-X）の方を向く
		table.insert(shops, {
			id = "izakaya",
			typeId = "Izakaya",
			promptPart = door,
			labelPart = door,
			flagCF = CFrame.new(FRONT - 2, 0.5, -131) * facing,
			thugCFs = {
				CFrame.new(FRONT - 5, 0.5, -137) * facing,
				CFrame.new(FRONT - 5, 0.5, -143) * facing,
			},
		})
	end

	----------------------------------------------------------------------------
	-- 路地「懐かし横丁」と骨董屋
	----------------------------------------------------------------------------
	local arch = deco(
		box(
			map,
			Vector3.new(0.8, 2.4, ALLEY_HALF * 2),
			CFrame.new(FRONT + 1, 11, ALLEY_Z),
			C.darkWood,
			Enum.Material.Wood
		)
	)
	label(arch, Enum.NormalId.Left, "懐かし横丁", Color3.fromRGB(255, 230, 180), { brightness = 2 })
	label(arch, Enum.NormalId.Right, "懐かし横丁", Color3.fromRGB(255, 230, 180), { brightness = 2 })
	for x = 24, 84, 8 do
		for _, s in ipairs({ -1, 1 }) do
			-- 路地の屋台（x=50 の南側）の屋根とぶつからないように
			if s == -1 and math.abs(x - 50) < 6 then
				continue
			end
			local lan = deco(
				cylinder(
					map,
					1.4,
					1.1,
					CFrame.new(x, 8.5, ALLEY_Z + s * (ALLEY_HALF - 0.8)) * UPRIGHT,
					C.lantern,
					Enum.Material.Neon
				)
			)
			if s == 1 and x % 24 == 0 then
				light(lan, 20, 1.2, Color3.fromRGB(255, 120, 80))
			end
		end
		deco(
			box(
				map,
				Vector3.new(0.08, 0.08, ALLEY_HALF * 2),
				CFrame.new(x + 4, 13, ALLEY_Z) * CFrame.Angles(0.15, 0, 0),
				C.ink
			)
		)
	end

	local shopFront = 88
	box(
		map,
		Vector3.new(EAST_BACK - shopFront, 14, ALLEY_HALF * 2),
		CFrame.new((shopFront + EAST_BACK) / 2, 7, ALLEY_Z),
		Color3.fromRGB(70, 52, 38),
		Enum.Material.WoodPlanks,
		"AntiqueShop"
	)
	local aSign = deco(
		box(map, Vector3.new(0.5, 2.6, 9), CFrame.new(shopFront - 0.25, 9, ALLEY_Z), C.paleWood, Enum.Material.Wood)
	)
	label(aSign, Enum.NormalId.Left, "骨董屋", C.ink, { font = Enum.Font.Antique, lit = true, strokeT = 1 })
	neon(map, Vector3.new(0.3, 4.5, 8), CFrame.new(shopFront - 0.15, 3, ALLEY_Z), Color3.fromRGB(200, 150, 90))
	local antiqueCounter = box(
		map,
		Vector3.new(2, 3, 6),
		CFrame.new(shopFront - 2, 1.8, ALLEY_Z),
		C.wood,
		Enum.Material.Wood,
		"AntiqueCounter"
	)
	local antiqueLabel = deco(box(map, Vector3.new(0.2, 0.2, 0.2), CFrame.new(shopFront - 2, 4, ALLEY_Z), C.ink))
	antiqueLabel.Transparency = 1
	-- 闇の武器商人の木箱
	for i, p in ipairs({
		Vector3.new(80, 1.2, ALLEY_Z + 4.2),
		Vector3.new(78, 1.2, ALLEY_Z + 4.6),
		Vector3.new(79, 3.6, ALLEY_Z + 4.4),
	}) do
		box(
			map,
			Vector3.new(2.4, 2.4, 2.4),
			CFrame.new(p) * CFrame.Angles(0, i * 0.4, 0),
			Color3.fromRGB(96, 74, 48),
			Enum.Material.WoodPlanks
		)
	end

	buildLandmarks()

	return {
		map = map,
		plots = plots,
		rival = rival,
		shops = shops,
		stationSpawn = stationSpawn,
		raidSpawn = Vector3.new(0, 0, SOUTH_END + 6),
		antique = { promptPart = antiqueCounter, labelPart = antiqueLabel },
		merchantCF = CFrame.new(82, 0.3, ALLEY_Z + 3) * CFrame.Angles(0, math.pi / 2, 0),
	}
end

return World
