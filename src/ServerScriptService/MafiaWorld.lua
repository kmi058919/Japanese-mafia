--[[
	MafiaWorld (ModuleScript)
	置き場所: ServerScriptService > MafiaWorld

	マップをスクリプトで組み立てます（新宿がモデルの架空の街）。
	  ・駅前広場（安全地帯）  新町駅 / 新町大ガード
	  ・歓楽町一番街のゲート → 通り（南へ約220スタッド）
	  ・東へ抜ける路地「懐かし横丁」 / 突き当たりに骨董屋と闇の武器商人
	  ・西側に事務所の土地が2つ、東側に敵の組「黒鉄組」の本部
	  ・遠景のランドマーク: 新都庁 / 繭の塔 / 時計塔ビル / 歓楽町タワー

	見た目の方針（サイバーパンクにしない）
	  ・建物は種類ごとに素材と古さを変える（古い雑居ビル・老舗・新しいホテル・娯楽ビル・古いマンション・事務所ビル）
	  ・汚れ・雨だれ・ひび・さびは「上に重ねる薄い板」で表す（新しい建物にはほとんど付けない）
	  ・ネオン管は娯楽ビルとゲートだけ。ほかの看板は中から照らす箱（行灯）か、照らされていない古い看板
	  ・濡れた地面の水たまりに看板の色が映る

	座標: 北 = +Z（駅）、南 = -Z（通りの奥）、西 = -X、東 = +X
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage:WaitForChild("MafiaConfig"))

local World = {}

-- レイアウト
local FRONT = 13 -- 通り側の建物の正面（x = ±13）。車2台がやっとすれ違える細い通り
local ROAD = 7.5 -- 車道の半分の幅（車道は x = -7.5〜7.5、歩道は 7.5〜13）
local WEST_BACK = -62
local EAST_BACK = 95
local SOUTH_END = -220
local ALLEY_Z = -110
-- 南の広場（大通りの突き当たり）とシネマビル
local PLAZA_N = SOUTH_END
local PLAZA_S = -276
local PLAZA_W = -40
local PLAZA_E = 56
local PLAZA_LM_X = 8 -- シネマビルの真ん中
local PLAZA_LM_W = 44
local SOUTH_BACK_D = 30 -- 広場の南の建物の奥行き
local ALLEY_HALF = 6
-- 事務所の土地（side = -1 は西側, 1 は東側。zc = 土地の真ん中。並びの順に新しく来た人へ渡す）
local LOT_HALF = 16
local PLOT_SPECS = {
	{ side = -1, zc = -36 },
	{ side = 1, zc = -36 },
	{ side = -1, zc = -88 },
	{ side = 1, zc = -68 },
	{ side = -1, zc = -140 },
	{ side = -1, zc = -192 },
}
local GROUND_FLOOR = 10 -- 1階の高さ
local FLOOR = 8 -- 2階より上の1階ぶんの高さ

local rng = Random.new(20261214)
local map -- Folder

local M = Enum.Material

local C = {
	asphalt = Color3.fromRGB(32, 32, 36),
	sidewalk = Color3.fromRGB(92, 90, 88),
	curb = Color3.fromRGB(128, 126, 120),
	plaza = Color3.fromRGB(100, 98, 96),
	lot = Color3.fromRGB(58, 58, 62),
	line = Color3.fromRGB(190, 190, 180),
	wood = Color3.fromRGB(120, 80, 48),
	darkWood = Color3.fromRGB(58, 38, 26),
	paleWood = Color3.fromRGB(205, 175, 125),
	tatami = Color3.fromRGB(176, 166, 110),
	steel = Color3.fromRGB(40, 40, 46),
	gold = Color3.fromRGB(212, 175, 70),
	cream = Color3.fromRGB(238, 230, 208),
	ink = Color3.fromRGB(20, 18, 18),
	signBg = Color3.fromRGB(18, 18, 24),
	lantern = Color3.fromRGB(205, 62, 46),
	warm = Color3.fromRGB(255, 205, 140),
	grime = Color3.fromRGB(26, 24, 22),
	rust = Color3.fromRGB(112, 64, 38),
	alu = Color3.fromRGB(150, 152, 150), -- 古いアルミ
	polished = Color3.fromRGB(186, 190, 194), -- 磨いた金属
	darkGlass = Color3.fromRGB(22, 26, 32),
	puddle = Color3.fromRGB(16, 16, 20),
}

-- ネオン管の色（娯楽ビルとゲートだけに使う。1つのビルに1色）
-- 赤・青・白が中心で、ピンクはときどき
local NEON_ACCENTS = {
	Color3.fromRGB(255, 52, 60),
	Color3.fromRGB(70, 120, 255),
	Color3.fromRGB(235, 240, 255),
	Color3.fromRGB(255, 52, 60),
	Color3.fromRGB(70, 120, 255),
	Color3.fromRGB(255, 80, 150),
}
local LIT_WARM = { Color3.fromRGB(132, 102, 66), Color3.fromRGB(118, 94, 66), Color3.fromRGB(142, 112, 74) }
local LIT_COOL = { Color3.fromRGB(108, 118, 126), Color3.fromRGB(124, 130, 134) }
local CURTAINS = {
	Color3.fromRGB(190, 170, 140),
	Color3.fromRGB(150, 120, 110),
	Color3.fromRGB(120, 130, 150),
	Color3.fromRGB(200, 195, 180),
}

-- 雑居ビルの縦看板に並ぶテナント（行灯）
local TENANTS = {
	{ "スナック\n椿", Color3.fromRGB(245, 232, 200), Color3.fromRGB(170, 30, 30) },
	{ "BAR\n夜想", Color3.fromRGB(22, 22, 26), Color3.fromRGB(230, 190, 90) },
	{ "麻雀\n東風", Color3.fromRGB(40, 110, 70), Color3.fromRGB(245, 245, 235) },
	{ "居酒屋\nとり吉", Color3.fromRGB(240, 238, 230), Color3.fromRGB(180, 30, 30) },
	{ "ラウンジ\n華", Color3.fromRGB(230, 175, 190), Color3.fromRGB(90, 20, 50) },
	{ "カラオケ\n2F", Color3.fromRGB(245, 205, 60), Color3.fromRGB(30, 30, 30) },
	{ "占い\n星月", Color3.fromRGB(80, 56, 130), Color3.fromRGB(245, 240, 230) },
	{ "整体\nもみの木", Color3.fromRGB(240, 240, 232), Color3.fromRGB(30, 110, 60) },
	{ "クラブ\n蘭", Color3.fromRGB(20, 18, 22), Color3.fromRGB(235, 150, 190) },
	{ "焼肉\n牛若", Color3.fromRGB(175, 32, 30), Color3.fromRGB(250, 240, 225) },
	{ "金融\n大黒", Color3.fromRGB(240, 240, 235), Color3.fromRGB(30, 60, 150) },
	{ "テナント\n募集", Color3.fromRGB(230, 230, 226), Color3.fromRGB(90, 90, 90), vacant = true },
	{ "ダーツ\nBAR", Color3.fromRGB(30, 58, 135), Color3.fromRGB(245, 245, 245) },
	{ "パブ\n月", Color3.fromRGB(240, 225, 185), Color3.fromRGB(30, 40, 90) },
	{ "漫画\n喫茶", Color3.fromRGB(245, 210, 70), Color3.fromRGB(180, 30, 30) },
	{ "スナック\n舞", Color3.fromRGB(245, 242, 236), Color3.fromRGB(110, 40, 130) },
	{ "中華\n龍苑", Color3.fromRGB(170, 28, 28), Color3.fromRGB(250, 215, 90) },
	{ "テナント\n募集", Color3.fromRGB(230, 230, 226), Color3.fromRGB(90, 90, 90), vacant = true },
}
local tenantIndex = 0
local function nextTenant()
	tenantIndex = tenantIndex % #TENANTS + 1
	return TENANTS[tenantIndex]
end

-- 古い店の看板（色あせている）
local OLD_SHOPS = {
	"そば処 かめや",
	"定食 まるや",
	"喫茶 ロマン",
	"やきとり 鳥政",
	"大衆酒場 一休",
	"中華そば 福来",
	"うどん 松乃",
	"洋食 キッチン栄",
}
local oldIndex = 0
local function nextOldShop()
	oldIndex = oldIndex % #OLD_SHOPS + 1
	return OLD_SHOPS[oldIndex]
end
local HOTEL_NAMES = { "HOTEL KAGURA", "HOTEL LUNE", "HOTEL SORA", "HOTEL MIYABI" }
local FUN_NAMES = {
	{ "カラオケ", "KARAOKE 24H", Enum.Font.Bangers, "mic", false },
	{ "ゲーム", "GAME HALL", Enum.Font.Arcade, nil, true },
	{ "ダーツ", "DARTS & BAR", Enum.Font.Michroma, "dart", false },
	{ "ビリヤード", "BILLIARDS", Enum.Font.Bodoni, "ball", true },
	{ "クラブ", "Club 蘭", Enum.Font.IndieFlower, "glass", false },
}
local funIndex = 0
local OFFICE_NAMES = { "第二新町ビル", "歓楽町センタービル", "新町第一ビル", "東和ビル" }
local BILLBOARDS =
	{ "新町不動産", "ふくろう金融", "質 大黒屋", "新町法律事務所", "クリニック 新町" }

--------------------------------------------------------------------------------
-- 小道具
--------------------------------------------------------------------------------
local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function chance(p: number): boolean
	return rng:NextNumber() < p
end

local function rand(a: number, b: number): number
	return a + (b - a) * rng:NextNumber()
end

local function darker(c: Color3, k: number): Color3
	return c:Lerp(Color3.new(0, 0, 0), k)
end

local function lighter(c: Color3, k: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), k)
end

-- 同じ色が並ばないように少しだけばらつかせる
local function vary(c: Color3, amt: number): Color3
	local k = 1 + (rng:NextNumber() * 2 - 1) * amt
	return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
end

local function box(parent, size, cf, color, material, name)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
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
	return deco(box(parent, size, cf, color, M.Neon, name))
end

-- 円柱（軸は cf の X 方向）
local function cylinder(parent, length, diameter, cf, color, material)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.Size = Vector3.new(length, diameter, diameter)
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- 円柱を縦にする

local function light(parent, range, brightness, color, shadows: boolean?)
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = brightness
	l.Color = color or C.warm
	l.Shadows = shadows == true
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

-- 日本語の字体。Roblox は漢字・かなを決まった1つの字体で描くので、
-- 看板の英字の字体に合わせて日本語の字体も変える（RichText の font family で日本語の部分だけ）
--   mincho = 明朝（筆の止め・はね。老舗・和食・質屋）
--   round  = 丸ゴシック（やわらかい。カラオケ・遊び・甘いもの）
--   plex   = 角ゴシック（細身で硬い。機械・夜の店・事務所）
--   gothic = Roblox のいつもの字体
local JP_FONTS = {
	mincho = { id = 12187369639, weight = "Heavy" }, -- Noto Serif JP
	round = { id = 12188570269, weight = "Heavy" }, -- M PLUS Rounded 1c
	plex = { id = 12187364147, weight = "Bold" }, -- IBM Plex Sans JP
}
local JP_BY_FONT: { [string]: string } = {}
for _, n in ipairs({
	"Antique",
	"Bodoni",
	"Garamond",
	"Merriweather",
	"Fondamento",
	"Fantasy",
	"GrenzeGotisch",
	"SpecialElite",
}) do
	JP_BY_FONT[n] = "mincho"
end
for _, n in ipairs({
	"FredokaOne",
	"Bangers",
	"LuckiestGuy",
	"Kalam",
	"IndieFlower",
	"PatrickHand",
	"PermanentMarker",
	"Cartoon",
	"Nunito",
	"AmaticSC",
}) do
	JP_BY_FONT[n] = "round"
end
for _, n in ipairs({
	"Oswald",
	"Michroma",
	"Arcade",
	"Sarpanch",
	"RobotoCondensed",
	"Highway",
	"Code",
	"RobotoMono",
	"SciFi",
	"Jura",
}) do
	JP_BY_FONT[n] = "plex"
end

-- 店の看板の日本語の字体。英字の字体で決まらないときは店ごとにばらばら
-- （街の並びを変えないよう、字体だけは別の乱数を使う）
local fontRng = Random.new(5150)
local function shopJp(font: Enum.Font?): string
	local byFont = font and JP_BY_FONT[font.Name]
	if byFont then
		return byFont
	end
	local r = fontRng:NextNumber()
	return r < 0.3 and "gothic" or r < 0.58 and "mincho" or r < 0.8 and "plex" or "round"
end

local function escapeRich(s: string): string
	return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- 日本語の文字（ASCII 以外）の続きを <font family=...> で囲む。日本語がなければ nil
local function jpRich(text: string, style: string?): string?
	local jf = style and JP_FONTS[style]
	if not jf or not text:find("[\128-\255]") then
		return nil
	end
	local out = {}
	local run, runJp = {}, false
	local function flush()
		if #run == 0 then
			return
		end
		local s = table.concat(run)
		if runJp then
			table.insert(out, `<font family="rbxassetid://{jf.id}" weight="{jf.weight}">{s}</font>`)
		else
			table.insert(out, escapeRich(s))
		end
		run = {}
	end
	for _, code in utf8.codes(text) do
		-- 空白と改行（縦書き）は前の続きに入れる
		if (code == 32 or code == 10) and #run > 0 then
			table.insert(run, utf8.char(code))
			continue
		end
		local isJp = code > 127
		if isJp ~= runJp then
			flush()
		end
		runJp = isJp
		table.insert(run, utf8.char(code))
	end
	flush()
	return table.concat(out)
end

-- 部品の面に文字を貼る
--   jp          : 日本語の字体（mincho/round/plex/gothic）。なければ英字の字体から決める
--   lit = true  : 周りの明かりで照らされる（光らない看板・古い看板）
--   lit = false : 自分で光る（行灯・ネオン）
--   bg          : 背景の色（行灯の板）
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
	if opts.bg then
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 0
		t.BackgroundColor3 = opts.bg
		t.BorderSizePixel = 0
		local ui = Instance.new("UIPadding")
		ui.PaddingTop = UDim.new(pad, 0)
		ui.PaddingBottom = UDim.new(pad, 0)
		ui.PaddingLeft = UDim.new(pad, 0)
		ui.PaddingRight = UDim.new(pad, 0)
		ui.Parent = t
	else
		t.Size = UDim2.fromScale(1 - pad * 2, 1 - pad * 2)
		t.Position = UDim2.fromScale(pad, pad)
		t.BackgroundTransparency = 1
	end
	local shown = opts.vertical and vertical(text) or text
	local font = opts.font or Enum.Font.GothamBlack
	local rich = jpRich(shown, opts.jp or JP_BY_FONT[font.Name])
	t.RichText = rich ~= nil
	t.Text = rich or shown
	t.TextScaled = true
	t.Font = font
	t.TextColor3 = color
	t.TextStrokeColor3 = opts.stroke or Color3.new(0, 0, 0)
	t.TextStrokeTransparency = opts.strokeT or 0.5
	t.LineHeight = opts.vertical and 0.9 or 1
	t.Parent = sg
	sg.Parent = p
	return sg, t
end

-- 行灯（中から照らされた看板の箱）。ネオンより落ち着いた光り方
local function lightbox(parent, size, cf, text, bg, fg, opts)
	opts = opts or {}
	local p = deco(box(parent, size, cf, darker(bg, 0.35), M.SmoothPlastic))
	for _, face in ipairs(opts.faces or { Enum.NormalId.Front }) do
		label(p, face, text, fg, {
			bg = bg,
			brightness = opts.brightness or 0.95,
			lit = opts.dead, -- 電気の消えた看板
			vertical = opts.vertical,
			font = opts.font or Enum.Font.GothamBold,
			jp = opts.jp or shopJp(opts.font),
			pad = opts.pad or 0.1,
			strokeT = 1,
			pps = opts.pps,
		})
	end
	if opts.flicker then
		p:SetAttribute("Flicker", true) -- 古くて点いたり消えたりする（クライアントで動かす）
	end
	return p
end

-- 水たまりに映る光（あとでまとめて地面に置く）
local glowSpots = {}
local function addGlow(pos: Vector3, out: Vector3, color: Color3, width: number, strength: number?)
	table.insert(glowSpots, { pos = pos, out = out, color = color, width = width, strength = strength or 1 })
end

--------------------------------------------------------------------------------
-- 建物の「面」: 面に沿って物を付けるための座標
--   u = 面に沿った横の位置（面の中心が 0）、v = 高さ、off = 面から外への浮き
--------------------------------------------------------------------------------
type Face = { parent: Instance, o: Vector3, out: Vector3, u: Vector3, w: number, h: number }

local function newFace(parent: Instance, origin: Vector3, out: Vector3, w: number, h: number): Face
	return { parent = parent, o = origin, out = out, u = out:Cross(Vector3.yAxis), w = w, h = h }
end

-- 部品の Front 面（-Z）が外を向く CFrame
local function fcf(F: Face, u: number, v: number, off: number): CFrame
	return CFrame.fromMatrix(F.o + F.u * u + Vector3.new(0, v, 0) + F.out * off, F.u, Vector3.yAxis)
end

-- 面に板を付ける（u, v は板の中心、t は厚み、off は面からの浮き）
local function fpanel(F: Face, u: number, v: number, w: number, h: number, t: number, color, mat, off: number?)
	return deco(box(F.parent, Vector3.new(w, h, t), fcf(F, u, v, (off or 0) + t / 2), color, mat))
end

--------------------------------------------------------------------------------
-- 古さ・汚れ
--------------------------------------------------------------------------------
-- 雨だれ（上から下へ細長い汚れ）
local function streak(F: Face, u: number, vTop: number, len: number, w: number, color: Color3, alpha: number)
	local p = fpanel(F, u, vTop - len / 2, w, len, 0.02, color, M.SmoothPlastic, 0.03 + rng:NextNumber() * 0.02)
	p.Transparency = alpha
	if len > 3 and w > 0.5 then
		-- 上の方ほど濃い
		local q = fpanel(
			F,
			u + rand(-0.15, 0.15) * w,
			vTop - len * 0.3,
			w * 0.5,
			len * 0.6,
			0.02,
			color,
			M.SmoothPlastic,
			0.07
		)
		q.Transparency = math.min(0.9, alpha + 0.08)
	end
end

-- 壁の下のほうにたまった汚れ
local function grime(F: Face, h: number, strength: number)
	for i, a in ipairs({ 0.55, 0.72, 0.86 }) do
		local hh = h * (0.35 + i * 0.3)
		local p = fpanel(F, 0, hh / 2, F.w, hh, 0.02, C.grime, M.SmoothPlastic, 0.02 + i * 0.02)
		p.Transparency = 1 - (1 - a) * strength
	end
end

-- 屋上のふちから垂れる汚れ
local function roofStreaks(F: Face, top: number, wall: Color3, n: number, maxLen: number)
	for _ = 1, n do
		streak(
			F,
			rand(-0.45, 0.45) * F.w,
			top - 0.2,
			rand(maxLen * 0.3, maxLen),
			rand(0.5, 2.2),
			darker(wall, 0.55),
			rand(0.55, 0.78)
		)
	end
end

-- ひび（細い線をつなげる）
local function cracks(F: Face, n: number, color: Color3, vMin: number, vMax: number)
	for _ = 1, n do
		local u = rand(-0.45, 0.45) * F.w
		local v = rand(vMin, vMax)
		local ang = rand(-1.3, 1.3)
		for _ = 1, rng:NextInteger(2, 4) do
			local len = rand(0.7, 2)
			local cf = fcf(F, u, v, 0.04) * CFrame.Angles(0, 0, ang)
			deco(box(F.parent, Vector3.new(len, 0.09, 0.02), cf * CFrame.new(len / 2, 0, 0), color, M.SmoothPlastic))
			u += len * math.cos(ang)
			v += len * math.sin(ang)
			ang += rand(-0.8, 0.8)
		end
	end
end

-- はがれたペンキ（下の色が見えている）
local function chips(F: Face, n: number, color: Color3, vMin: number, vMax: number)
	for _ = 1, n do
		fpanel(
			F,
			rand(-0.45, 0.45) * F.w,
			rand(vMin, vMax),
			rand(0.4, 1.8),
			rand(0.3, 1.2),
			0.02,
			color,
			M.Concrete,
			0.03
		)
	end
end

-- むき出しの配管（縦）
local function pipe(F: Face, u: number, v0: number, v1: number, d: number, color: Color3, mat)
	deco(cylinder(F.parent, v1 - v0, d, fcf(F, u, (v0 + v1) / 2, d / 2 + 0.2) * UPRIGHT, color, mat))
	local v = v0 + 2
	while v < v1 - 1 do
		fpanel(F, u, v, d + 0.35, 0.25, 0.35, darker(color, 0.35), M.Metal, 0)
		v += 7
	end
end

-- エアコンの室外機
local function acUnit(F: Face, u: number, v: number, old: boolean)
	local col = old and Color3.fromRGB(158, 154, 140) or Color3.fromRGB(205, 205, 198)
	fpanel(F, u, v - 1.1, 2.9, 0.2, 1.3, Color3.fromRGB(58, 56, 54), M.Metal, 0) -- 台
	fpanel(F, u, v, 2.6, 1.9, 1.05, vary(col, 0.05), old and M.CorrodedMetal or M.Metal, 0.12)
	deco(
		cylinder(
			F.parent,
			0.05,
			1.35,
			fcf(F, u - 0.35, v, 1.19) * CFrame.Angles(0, math.pi / 2, 0),
			Color3.fromRGB(44, 44, 46),
			M.Metal
		)
	)
	if old then
		streak(F, u + rand(-0.6, 0.6), v - 1.25, rand(2, 5), 0.7, C.rust, 0.62)
	end
end

-- 窓（枠・ガラス・カーテン・窓台・雨だれ）
type WindowStyle = { frame: Color3, sill: Color3?, lit: number, cool: boolean?, weather: number, wall: Color3 }
local function window(F: Face, u: number, v: number, w: number, h: number, st: WindowStyle)
	fpanel(F, u, v, w + 0.5, h + 0.5, 0.12, st.frame, M.Metal, 0)
	local lit = chance(st.lit)
	local pane
	if lit then
		pane = fpanel(F, u, v, w, h, 0.1, pick(st.cool and LIT_COOL or LIT_WARM), M.Neon, 0.12)
		if chance(0.45) then
			local ch = h * rand(0.3, 0.8)
			fpanel(F, u, v + h / 2 - ch / 2, w, ch, 0.04, pick(CURTAINS), M.Fabric, 0.23)
		end
	else
		pane = fpanel(F, u, v, w, h, 0.1, C.darkGlass, M.Glass, 0.12)
		pane.Reflectance = 0.25
	end
	if st.sill then
		fpanel(F, u, v - h / 2 - 0.3, w + 0.9, 0.3, 0.45, st.sill, M.Concrete, 0)
	end
	if st.weather > 0 and chance(st.weather) then
		streak(
			F,
			u + rand(-0.3, 0.3) * w,
			v - h / 2 - 0.45,
			1 + rand(1.5, 6) * st.weather,
			rand(0.4, w * 0.6),
			darker(st.wall, 0.5),
			0.5 + (1 - st.weather) * 0.3
		)
	end
	return pane, lit
end

-- 1階のお店（明るい店内 + ガラス + 枠）
local function storefront(F: Face, u: number, w: number, h: number, glow: Color3, frame: Color3, withLight: boolean)
	local inside = fpanel(F, u, h / 2 + 0.3, w, h, 0.15, glow, M.Neon, 0)
	-- 店の中の影（カウンター・棚・貼り紙）で奥行きを出す
	local shade = darker(glow, 0.72)
	fpanel(F, u, 1.6, w, 2.6, 0.04, shade, M.SmoothPlastic, 0.15)
	for _ = 1, math.max(1, math.floor(w / 4)) do
		local sw = rand(0.8, 2.2)
		fpanel(
			F,
			u + rand(-0.4, 0.4) * (w - sw),
			rand(2.6, h - 1.5),
			sw,
			rand(1.2, 2.6),
			0.04,
			shade,
			M.SmoothPlastic,
			0.16
		)
	end
	if chance(0.6) then
		fpanel(F, u + rand(-0.35, 0.35) * w, h - 1, rand(1, 2), 1.3, 0.03, pick(CURTAINS), M.SmoothPlastic, 0.2)
	end
	local g = fpanel(F, u, h / 2 + 0.3, w, h, 0.08, Color3.fromRGB(150, 160, 165), M.Glass, 0.15)
	g.Transparency = 0.55
	fpanel(F, u, h + 0.45, w + 0.4, 0.3, 0.4, frame, M.Metal, 0)
	fpanel(F, u, 0.3, w + 0.4, 0.6, 0.4, frame, M.Metal, 0)
	local n = math.max(1, math.floor(w / 5))
	for i = 1, n - 1 do
		fpanel(F, u - w / 2 + i * w / n, h / 2 + 0.3, 0.22, h, 0.35, frame, M.Metal, 0)
	end
	if withLight then
		light(inside, 15, 0.9, lighter(glow, 0.3))
	end
	addGlow(F.o + F.u * u, F.out, glow, w * 0.7, 0.8)
	return inside
end

-- 下りたシャッター
local function shutter(F: Face, u: number, w: number, h: number, color: Color3)
	fpanel(F, u, h / 2, w, h, 0.2, color, M.CorrodedMetal, 0)
	local v = 0.9
	while v < h - 0.3 do
		fpanel(F, u, v, w, 0.08, 0.06, darker(color, 0.35), M.Metal, 0.2)
		v += 1.6
	end
	fpanel(F, u, h + 0.5, w + 0.6, 1, 0.6, darker(color, 0.2), M.Metal, 0)
end

-- 雑居ビルの縦看板（テナントの行灯が縦に並ぶ）
local function tenantSign(F: Face, u: number, vBottom: number, count: number, faded: number)
	local ph = 2.8
	local total = count * ph
	fpanel(F, u, vBottom + total / 2, 0.45, total + 0.7, 3.7, Color3.fromRGB(36, 36, 40), M.Metal, 0)
	for i = 1, count do
		local t = nextTenant()
		local dead = t.vacant or chance(faded)
		local cf = fcf(F, u, vBottom + (i - 0.5) * ph, 0.2 + 1.65)
		lightbox(F.parent, Vector3.new(0.6, ph - 0.2, 3.3), cf, t[1], t[2], t[3], {
			faces = { Enum.NormalId.Right, Enum.NormalId.Left },
			font = pick({
				Enum.Font.GothamBold,
				Enum.Font.Antique,
				Enum.Font.FredokaOne,
				Enum.Font.Bodoni,
				Enum.Font.Oswald,
			}),
			dead = dead,
			brightness = 0.9,
			flicker = not dead and chance(0.06),
		})
	end
	addGlow(F.o + F.u * u, F.out, TENANTS[tenantIndex][2], 2, 0.6)
end

-- ネオン管で囲んだ看板（娯楽ビル用）
local function neonFrame(F: Face, u: number, v: number, w: number, h: number, accent: Color3, off: number)
	fpanel(F, u, v + h / 2, w + 0.3, 0.18, 0.18, accent, M.Neon, off)
	fpanel(F, u, v - h / 2, w + 0.3, 0.18, 0.18, accent, M.Neon, off)
	fpanel(F, u - w / 2, v, 0.18, h, 0.18, accent, M.Neon, off)
	fpanel(F, u + w / 2, v, 0.18, h, 0.18, accent, M.Neon, off)
end

--------------------------------------------------------------------------------
-- アメリカの古い工業都市の要素（色あせた壁の広告・打ち付けた窓・非常階段）と看板
--------------------------------------------------------------------------------
-- 壁に直接ペンキで描いた古い広告（ほとんど消えかけ）
local function ghostSign(F: Face, u: number, v: number, w: number, h: number, text: string, paint: Color3, ink: Color3)
	local p = fpanel(F, u, v, w, h, 0.02, paint, M.SmoothPlastic, 0.05)
	p.Transparency = rand(0.72, 0.84)
	local font = pick({ Enum.Font.Antique, Enum.Font.GothamBlack, Enum.Font.Bodoni })
	local _, t = label(p, Enum.NormalId.Front, text, ink, {
		lit = true,
		strokeT = 1,
		font = font,
		jp = shopJp(font),
		pad = 0.08,
	})
	t.TextTransparency = rand(0.35, 0.55)
	-- 上から流れた雨だれで文字が切れている
	for _ = 1, rng:NextInteger(1, 3) do
		streak(F, u + rand(-0.45, 0.45) * w, v + h / 2, rand(h * 0.5, h * 1.2), rand(0.4, 1.2), C.grime, 0.6)
	end
	return p
end

-- 板を打ち付けた窓（空き家・閉めた店）
local function boardedWindow(F: Face, u: number, v: number, w: number, h: number)
	local ply = vary(Color3.fromRGB(128, 104, 74), 0.12)
	fpanel(F, u, v, w + 0.3, h + 0.3, 0.15, ply, M.WoodPlanks, 0)
	for _, dv in ipairs({ -h * 0.28, h * 0.28 }) do
		fpanel(F, u, v + dv, w + 0.5, 0.35, 0.12, darker(ply, 0.8), M.Wood, 0.15)
	end
	streak(F, u, v - h / 2 - 0.1, rand(1, 3), w * 0.6, darker(ply, 0.4), 0.6)
end

-- 鉄の非常階段（踊り場・手すり・斜めの階段・下のはしご）
local function fireEscape(F: Face, u: number, w: number, levels: { number })
	local iron = chance(0.5) and Color3.fromRGB(42, 40, 38) or Color3.fromRGB(78, 52, 38)
	local mat = iron.R > 0.25 and M.CorrodedMetal or M.Metal
	local depth = 3
	for i, v in ipairs(levels) do
		local fl = v - FLOOR / 2 + 0.6
		fpanel(F, u, fl, w, 0.2, depth, iron, M.DiamondPlate, 0)
		fpanel(F, u, fl + 3, w, 0.15, 0.15, iron, mat, depth - 0.1) -- 手すり
		fpanel(F, u, fl + 1.5, w, 0.1, 0.1, iron, mat, depth - 0.1)
		for _, s in ipairs({ -1, 1 }) do
			fpanel(F, u + s * w / 2, fl + 1.5, 0.15, 3, depth, iron, mat, 0)
		end
		for k = 1, math.floor(w / 1.6) do
			fpanel(F, u - w / 2 + k * 1.6, fl + 1.5, 0.08, 3, 0.08, iron, mat, depth - 0.1)
		end
		-- 下の階へ降りる斜めの階段
		if i > 1 then
			local len = math.sqrt(FLOOR * FLOOR + (w * 0.6) ^ 2)
			local ang = math.atan2(FLOOR, w * 0.6) * (i % 2 == 0 and 1 or -1)
			deco(
				box(
					F.parent,
					Vector3.new(len, 0.25, 1.2),
					fcf(F, u, fl - FLOOR / 2, depth * 0.5) * CFrame.Angles(0, 0, ang),
					iron,
					mat
				)
			)
		end
	end
	-- 一番下は地面まで下ろせるはしご（上げてある）
	local low = levels[1] - FLOOR / 2 + 0.6
	fpanel(F, u + w / 2 - 0.8, low - 3, 0.12, 6, 0.12, iron, mat, depth - 0.3)
	fpanel(F, u + w / 2 - 1.8, low - 3, 0.12, 6, 0.12, iron, mat, depth - 0.3)
	for k = 0, 4 do
		fpanel(F, u + w / 2 - 1.3, low - 5.5 + k * 1.2, 1.1, 0.1, 0.1, iron, mat, depth - 0.3)
	end
	-- 鉄から流れたさび
	for _ = 1, rng:NextInteger(2, 4) do
		streak(F, u + rand(-0.45, 0.45) * w, levels[#levels] - 3, rand(6, 16), rand(0.3, 0.9), C.rust, 0.62)
	end
end

-- 壁から通りへ突き出した縦の看板（通りを歩く人に左右から読める）
type BladeOpts = { dead: boolean?, brightness: number?, flicker: boolean?, edge: Color3?, depth: number? }
local function bladeSign(F: Face, u: number, vBottom: number, h: number, text: string, bg, fg, opts: BladeOpts?)
	local o: BladeOpts = opts or {}
	local d = o.depth or 2.6
	for _, dv in ipairs({ 0.6, h - 0.6 }) do
		fpanel(F, u, vBottom + dv, 0.25, 0.25, 1.2, C.steel, M.Metal, 0)
	end
	lightbox(F.parent, Vector3.new(0.6, h, d), fcf(F, u, vBottom + h / 2, 1.2 + d / 2), text, bg, fg, {
		faces = { Enum.NormalId.Right, Enum.NormalId.Left },
		vertical = true,
		dead = o.dead,
		brightness = o.brightness or rand(0.7, 1.1),
		flicker = o.flicker,
		pad = 0.08,
	})
	if o.edge and not o.dead then
		neon(F.parent, Vector3.new(0.7, h + 0.2, 0.16), fcf(F, u, vBottom + h / 2, 1.2 + d + 0.08), o.edge)
		addGlow(F.o + F.u * u, F.out, o.edge, 1.8, 0.9)
	elseif not o.dead then
		addGlow(F.o + F.u * u, F.out, bg, 1.4, 0.45)
	end
end

-- 店の入口のまわりの小さな看板（メニュー・営業中・階の案内）と歩道の置き看板
local SMALL_PLATES = {
	{ "営業中", Color3.fromRGB(240, 238, 228), Color3.fromRGB(170, 30, 30) },
	{ "OPEN", Color3.fromRGB(24, 24, 28), Color3.fromRGB(240, 70, 70) },
	{ "生ビール", Color3.fromRGB(245, 210, 70), Color3.fromRGB(30, 30, 30) },
	{ "LUNCH ¥800", Color3.fromRGB(240, 236, 226), Color3.fromRGB(40, 40, 40) },
	{ "2F →", Color3.fromRGB(30, 60, 140), Color3.fromRGB(245, 245, 245) },
	{ "B1 BAR", Color3.fromRGB(20, 20, 24), Color3.fromRGB(230, 200, 120) },
	{ "24H", Color3.fromRGB(200, 40, 40), Color3.fromRGB(250, 250, 250) },
	{ "定食", Color3.fromRGB(236, 232, 218), Color3.fromRGB(30, 50, 110) },
	{ "TAX FREE", Color3.fromRGB(240, 240, 240), Color3.fromRGB(200, 40, 40) },
	{ "質", Color3.fromRGB(230, 226, 214), Color3.fromRGB(30, 30, 30) },
}
local function shopPlates(F: Face, u: number, n: number, vBase: number?)
	for i = 1, n do
		local t = pick(SMALL_PLATES)
		lightbox(
			F.parent,
			Vector3.new(rand(1.4, 2.2), 0.9, 0.2),
			fcf(F, u, (vBase or 2.4) + (i - 1) * 1.2, 0.12),
			t[1],
			t[2],
			t[3],
			{ brightness = rand(0.6, 1), dead = chance(0.2), pad = 0.08 }
		)
	end
end
local function standSign(F: Face, u: number)
	local t = pick(SMALL_PLATES)
	-- 歩道の高さ（0.5）に立てる
	lightbox(F.parent, Vector3.new(0.4, 1.9, 1.3), fcf(F, u, 0.5 + 0.95, 1.4), t[1], t[2], t[3], {
		faces = { Enum.NormalId.Right, Enum.NormalId.Left },
		vertical = true,
		brightness = rand(0.7, 1),
		pad = 0.08,
	})
end

-- 屋上の大きな英語の看板（鉄骨の足場の上。架空の名前だけ）
local ROOF_SIGNS = {
	{ "HOSHIZORA BEER", Color3.fromRGB(235, 60, 50) },
	{ "KANRAKU BANK", Color3.fromRGB(235, 240, 255) },
	{ "ROYAL TAXI", Color3.fromRGB(250, 205, 80) },
	{ "GOLDEN CRANE WHISKY", Color3.fromRGB(245, 240, 230) },
	{ "MIDNIGHT RADIO 1170", Color3.fromRGB(90, 140, 255) },
	{ "SHINMACHI ELECTRIC", Color3.fromRGB(235, 240, 255) },
	{ "HOTEL MOONLIGHT", Color3.fromRGB(255, 80, 140) },
	{ "TSUBAKI CAMERA", Color3.fromRGB(235, 60, 50) },
}
local roofSignIndex = 0
type RoofSignOpts = { dead: boolean?, flicker: boolean?, height: number?, twoSided: boolean? }
local function roofSignAt(
	parent: Instance,
	base: Vector3,
	out: Vector3,
	sw: number,
	text: string,
	color: Color3,
	o: RoofSignOpts?
)
	local opts: RoofSignOpts = o or {}
	local sh = opts.height or (sw > 20 and 5.5 or 4.2)
	local S = newFace(parent, base, out, sw, sh)
	local iron = Color3.fromRGB(58, 54, 50)
	local legH = 2.4
	-- 足場（柱と斜めの補強）
	local n = math.max(2, math.floor(sw / 6))
	for i = 0, n do
		local u = -sw / 2 + i * sw / n
		fpanel(S, u, (legH + sh) / 2, 0.3, legH + sh, 0.3, iron, M.CorrodedMetal, -1.2)
		if i < n then
			local len = math.sqrt((sw / n) ^ 2 + legH * legH)
			deco(
				box(
					parent,
					Vector3.new(len, 0.2, 0.2),
					fcf(S, u + sw / n / 2, legH / 2, -1.05) * CFrame.Angles(0, 0, math.atan2(legH, sw / n)),
					iron,
					M.CorrodedMetal
				)
			)
		end
	end
	fpanel(S, 0, legH, sw + 0.4, 0.3, 1.6, iron, M.CorrodedMetal, -1.2)
	-- 看板の板（夜は文字だけが光る）
	local board = fpanel(S, 0, legH + sh / 2 + 0.2, sw, sh, 0.35, Color3.fromRGB(22, 22, 26), M.Metal, -0.6)
	local faces = { Enum.NormalId.Front }
	if opts.twoSided then
		table.insert(faces, Enum.NormalId.Back)
	end
	for _, face in ipairs(faces) do
		label(board, face, text, opts.dead and darker(color, 0.55) or color, {
			lit = opts.dead,
			brightness = opts.dead and 1 or rand(1.2, 2),
			font = Enum.Font.GothamBlack,
			pad = 0.07,
			strokeT = opts.dead and 1 or 0.7,
			pps = 18,
		})
	end
	if opts.flicker then
		board:SetAttribute("Flicker", true)
	end
	-- 上のふちの細い照明（明るさは看板ごとに違う）
	if not opts.dead then
		local strip = neon(parent, Vector3.new(sw, 0.12, 0.12), fcf(S, 0, legH + sh + 0.45, -0.3), lighter(color, 0.4))
		strip.Transparency = rand(0.1, 0.5)
	end
	return board
end
local function nextRoofSign()
	roofSignIndex = roofSignIndex % #ROOF_SIGNS + 1
	return ROOF_SIGNS[roofSignIndex]
end

--------------------------------------------------------------------------------
-- 個性のある看板: 店ごとに形・字体・光り方・小さな絵を変える
--------------------------------------------------------------------------------
-- 豆電球（チェイサー）: 順番に点いて流れる。動きは各プレイヤーの画面だけで付ける
local function bulbs(F: Face, u: number, v: number, w: number, h: number, off: number, color: Color3?)
	local col = color or Color3.fromRGB(255, 222, 160)
	local step = 0.75
	local i = 0
	local function put(du: number, dv: number)
		i += 1
		local b = deco(Instance.new("Part"))
		b.Shape = Enum.PartType.Ball
		b.Anchored = true
		b.Size = Vector3.new(0.34, 0.34, 0.34)
		b.CFrame = fcf(F, u + du, v + dv, off)
		b.Color = col
		b.Material = M.Neon
		b:SetAttribute("Chase", i % 3)
		b.Parent = F.parent
	end
	for x = -w / 2, w / 2 - 0.01, step do
		put(x, h / 2)
	end
	for y = h / 2, -h / 2 + 0.01, -step do
		put(w / 2, y)
	end
	for x = w / 2, -w / 2 + 0.01, -step do
		put(x, -h / 2)
	end
	for y = -h / 2, h / 2 - 0.01, step do
		put(-w / 2, y)
	end
end

-- 小さな絵（看板の横や上に付ける立体の目印）: cf の Front 面が外を向く
local function iconProp(parent: Instance, cf: CFrame, kind: string, color: Color3)
	local function part(size: Vector3, at: CFrame, col: Color3, shape: Enum.PartType?)
		local p = deco(Instance.new("Part"))
		p.Anchored = true
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.CFrame = cf * at
		p.Color = col
		p.Material = M.Neon
		p.Parent = parent
		return p
	end
	local CYL = Enum.PartType.Cylinder
	local up = CFrame.Angles(0, 0, math.pi / 2)
	if kind == "mic" then -- マイク（カラオケ）
		part(Vector3.new(1.1, 1.1, 1.1), CFrame.new(0, 0.7, 0), Color3.fromRGB(200, 204, 210), Enum.PartType.Ball)
		part(Vector3.new(1.6, 0.45, 0.45), CFrame.new(0, -0.4, 0) * up, darker(color, 0.6), CYL)
	elseif kind == "cup" then -- コーヒーカップ（喫茶）
		part(Vector3.new(1.2, 1.5, 1.5), CFrame.new(0, 0, 0) * up, Color3.fromRGB(240, 236, 226), CYL)
		part(Vector3.new(0.3, 0.8, 0.3), CFrame.new(0.95, 0.05, 0), Color3.fromRGB(240, 236, 226))
		part(Vector3.new(0.12, 2.2, 2.2), CFrame.new(0, -0.66, 0) * up, Color3.fromRGB(240, 236, 226), CYL)
		for k = -1, 1, 2 do
			local st =
				part(Vector3.new(0.12, 0.9, 0.12), CFrame.new(k * 0.3, 1.2, 0) * CFrame.Angles(0, 0, k * 0.3), color)
			st.Transparency = 0.35
		end
	elseif kind == "glass" then -- カクテルグラス（BAR）
		for k, d in ipairs({ 1.9, 1.4, 0.9, 0.4 }) do
			part(Vector3.new(0.3, d, d), CFrame.new(0, 0.9 - (k - 1) * 0.3, 0) * up, color, CYL)
		end
		part(Vector3.new(1.1, 0.14, 0.14), CFrame.new(0, -0.15, 0) * up, color, CYL)
		part(Vector3.new(0.12, 1.1, 1.1), CFrame.new(0, -0.7, 0) * up, color, CYL)
		part(Vector3.new(0.4, 0.4, 0.4), CFrame.new(0.35, 1.15, -0.1), Color3.fromRGB(120, 200, 80), Enum.PartType.Ball)
	elseif kind == "mug" then -- ビールジョッキ
		part(Vector3.new(1.7, 1.3, 1.3), CFrame.new(0, 0, 0) * up, Color3.fromRGB(240, 170, 40), CYL)
		part(Vector3.new(0.4, 1.4, 1.4), CFrame.new(0, 1, 0) * up, Color3.fromRGB(250, 248, 240), CYL)
		part(Vector3.new(0.3, 1, 0.3), CFrame.new(0.85, 0, 0), Color3.fromRGB(240, 170, 40))
	elseif kind == "fish" then -- 魚（寿司）
		part(Vector3.new(1.3, 1.3, 0.3), CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.pi / 4), color)
		part(Vector3.new(0.8, 0.8, 0.3), CFrame.new(1.25, 0, 0) * CFrame.Angles(0, 0, math.pi / 4), color)
		part(Vector3.new(0.22, 0.22, 0.22), CFrame.new(-0.5, 0.15, -0.2), C.ink, Enum.PartType.Ball)
	elseif kind == "bowl" then -- どんぶりと箸（ラーメン・牛丼）
		part(Vector3.new(0.9, 2, 2), CFrame.new(0, 0, 0) * up, color, CYL)
		part(Vector3.new(0.15, 2.15, 2.15), CFrame.new(0, 0.45, 0) * up, Color3.fromRGB(250, 246, 236), CYL)
		for k = 0, 1 do
			part(
				Vector3.new(0.1, 2.2, 0.1),
				CFrame.new(0.3 + k * 0.25, 1.2, 0) * CFrame.Angles(0, 0, -0.5),
				Color3.fromRGB(200, 160, 90)
			)
		end
	elseif kind == "ball" then -- ビリヤードの8番
		part(Vector3.new(1.6, 1.6, 1.6), CFrame.new(), Color3.fromRGB(20, 20, 24), Enum.PartType.Ball)
		local w = part(
			Vector3.new(0.12, 0.7, 0.7),
			CFrame.new(0, 0.1, -0.76) * CFrame.Angles(0, math.pi / 2, 0),
			Color3.new(1, 1, 1),
			CYL
		)
		label(w, Enum.NormalId.Right, "8", C.ink, { lit = true, strokeT = 1, font = Enum.Font.GothamBlack })
	elseif kind == "dart" then -- ダーツの的
		for k, c in ipairs({ color, Color3.fromRGB(20, 20, 24), color, Color3.fromRGB(240, 240, 240) }) do
			part(
				Vector3.new(0.1 + k * 0.02, 2.2 - (k - 1) * 0.5, 2.2 - (k - 1) * 0.5),
				CFrame.new(0, 0, -k * 0.02) * CFrame.Angles(0, math.pi / 2, 0),
				c,
				CYL
			)
		end
	end
end

--------------------------------------------------------------------------------
-- 店の看板（作り方ごとに別物）
--
--   1つの看板は「形・素材・文字の作り方・光り方・取り付け方・時代」の組み合わせ。
--   字体や色を変えただけのものは同じ看板として数え、DESIGNS の20種類はどの2つを比べても
--   形・素材・作り方・光り方・取り付け方のうち3つ以上が違うようにしてある。
--   看板は袋から1つずつ引き（全部使い切るまで同じものは出ない）、
--   さらにすぐ前の看板と素材・取り付け方が同じものは避ける。
--
--   どの看板も「実際に作れる」ことを優先：壁にどう留まっているか（金具・腕・鎖・脚）、
--   光はどこから来るか（中の蛍光灯・裏からの光・上のランプ・下からの投光器）、
--   古くなるとどうなるか（さび・緑青・欠け・はがれ・傾き・切れた電球）まで作る。
--------------------------------------------------------------------------------
type ShopSign = {
	text: string,
	short: string?, -- 丸い看板など短い文字（なければ最初の1文字）
	sub: string?,
	bg: Color3,
	fg: Color3,
	font: Enum.Font,
	icon: string?, -- ネオンの小さな絵
	sculpt: string?, -- 店先の立体看板（bowl/fish/cup/mug/glass/skewer/shrimp）
}
local RED = Color3.fromRGB(190, 30, 34)
local CREAM = Color3.fromRGB(242, 236, 220)
local SHOP_SIGNS: { ShopSign } = {
	{
		text = "KARAOKE",
		bg = Color3.fromRGB(30, 30, 36),
		fg = Color3.fromRGB(255, 214, 60),
		font = Enum.Font.Bangers,
		icon = "mic",
		sub = "カラオケ",
	},
	{
		text = "焼肉 牛若",
		short = "肉",
		bg = Color3.fromRGB(40, 22, 20),
		fg = Color3.fromRGB(255, 120, 60),
		font = Enum.Font.Antique,
		sub = "炭火",
		sculpt = "skewer",
	},
	{
		text = "寿司 しげ",
		short = "寿",
		bg = Color3.fromRGB(200, 170, 120),
		fg = Color3.fromRGB(30, 26, 22),
		font = Enum.Font.Antique,
		icon = "fish",
		sculpt = "fish",
	},
	{
		text = "中華 龍苑",
		short = "龍",
		bg = RED,
		fg = Color3.fromRGB(255, 214, 80),
		font = Enum.Font.GothamBlack,
		sculpt = "bowl",
	},
	{
		text = "Coffee",
		short = "珈",
		bg = Color3.fromRGB(26, 22, 20),
		fg = Color3.fromRGB(255, 190, 120),
		font = Enum.Font.Kalam,
		icon = "cup",
		sub = "喫茶 ロマン",
		sculpt = "cup",
	},
	{
		text = "Bar",
		bg = Color3.fromRGB(16, 16, 22),
		fg = Color3.fromRGB(90, 140, 255),
		font = Enum.Font.IndieFlower,
		icon = "glass",
		sculpt = "glass",
	},
	{
		text = "串カツ",
		short = "串",
		bg = Color3.fromRGB(245, 200, 50),
		fg = Color3.fromRGB(30, 30, 30),
		font = Enum.Font.GothamBlack,
		sculpt = "skewer",
	},
	{
		text = "天ぷら",
		short = "天",
		bg = Color3.fromRGB(120, 84, 52),
		fg = CREAM,
		font = Enum.Font.Antique,
		sculpt = "shrimp",
	},
	{
		text = "牛丼",
		short = "丼",
		bg = Color3.fromRGB(240, 120, 30),
		fg = Color3.new(1, 1, 1),
		font = Enum.Font.GothamBlack,
		icon = "bowl",
		sub = "24H",
		sculpt = "bowl",
	},
	{
		text = "DINER",
		short = "D",
		bg = Color3.fromRGB(26, 40, 44),
		fg = Color3.fromRGB(255, 70, 70),
		font = Enum.Font.Oswald,
		sculpt = "cup",
	},
	{
		text = "Snack 蘭",
		short = "蘭",
		bg = Color3.fromRGB(20, 16, 22),
		fg = Color3.fromRGB(255, 90, 160),
		font = Enum.Font.Fondamento,
		sculpt = "glass",
	},
	{
		text = "BEER HALL",
		short = "B",
		bg = Color3.fromRGB(30, 26, 22),
		fg = Color3.fromRGB(255, 210, 90),
		font = Enum.Font.LuckiestGuy,
		icon = "mug",
		sculpt = "mug",
	},
	{
		text = "蕎麦",
		short = "そば",
		bg = Color3.fromRGB(60, 46, 34),
		fg = CREAM,
		font = Enum.Font.Antique,
		sub = "手打ち",
		sculpt = "bowl",
	},
	{
		text = "占い 星月",
		short = "占",
		bg = Color3.fromRGB(46, 30, 80),
		fg = Color3.fromRGB(230, 210, 255),
		font = Enum.Font.Fantasy,
	},
	{
		text = "USED CLOTHING",
		bg = Color3.fromRGB(40, 40, 40),
		fg = Color3.fromRGB(240, 240, 230),
		font = Enum.Font.SpecialElite,
		sub = "古着",
	},
	{
		text = "DARTS",
		bg = Color3.fromRGB(16, 30, 70),
		fg = Color3.fromRGB(240, 240, 250),
		font = Enum.Font.Michroma,
		icon = "dart",
	},
	{
		text = "餃子",
		short = "餃",
		bg = RED,
		fg = Color3.new(1, 1, 1),
		font = Enum.Font.GothamBlack,
		sculpt = "bowl",
	},
	{
		text = "おでん",
		short = "おでん",
		bg = Color3.fromRGB(176, 146, 100),
		fg = Color3.fromRGB(150, 30, 30),
		font = Enum.Font.Antique,
		sculpt = "skewer",
	},
	{
		text = "漫画喫茶",
		short = "漫",
		bg = Color3.fromRGB(250, 220, 40),
		fg = Color3.fromRGB(20, 20, 20),
		font = Enum.Font.FredokaOne,
		sub = "WiFi・シャワー",
	},
	{
		text = "ラーメン",
		short = "麺",
		bg = Color3.fromRGB(250, 240, 220),
		fg = RED,
		font = Enum.Font.GothamBlack,
		icon = "bowl",
		sculpt = "bowl",
	},
	{
		text = "POOL",
		bg = Color3.fromRGB(20, 50, 34),
		fg = Color3.fromRGB(120, 230, 140),
		font = Enum.Font.Bodoni,
		icon = "ball",
	},
	{ text = "質 大黒", short = "質", bg = CREAM, fg = C.ink, font = Enum.Font.Antique, sub = "PAWN" },
	{
		text = "洋食 キッチン山猫",
		short = "洋",
		bg = Color3.fromRGB(30, 56, 40),
		fg = Color3.fromRGB(240, 226, 190),
		font = Enum.Font.Garamond,
		sub = "SINCE 1958",
		sculpt = "cup",
	},
	{
		text = "鰻 うな辰",
		short = "う",
		bg = Color3.fromRGB(28, 24, 22),
		fg = Color3.fromRGB(236, 200, 120),
		font = Enum.Font.Antique,
		sculpt = "fish",
	},
	{
		text = "PIZZA NAPOLI",
		short = "P",
		bg = Color3.fromRGB(30, 90, 50),
		fg = Color3.fromRGB(250, 246, 236),
		font = Enum.Font.Merriweather,
		sub = "薪窯",
	},
	{
		text = "立ち飲み 角",
		short = "角",
		bg = Color3.fromRGB(230, 226, 214),
		fg = Color3.fromRGB(30, 40, 90),
		font = Enum.Font.GothamBlack,
		sculpt = "mug",
	},
}
local shopSignIndex = 0
local function nextShopSign(): ShopSign
	shopSignIndex = shopSignIndex % #SHOP_SIGNS + 1
	return SHOP_SIGNS[shopSignIndex]
end

local function chars(s: string): { string }
	local list = {}
	for _, code in utf8.codes(s) do
		table.insert(list, utf8.char(code))
	end
	return list
end

-- 看板の材料（色だけでなく、表面の質感・反射・透け方が違う）
local SM = {
	agedWood = Color3.fromRGB(92, 64, 40),
	stainless = Color3.fromRGB(184, 186, 190),
	brass = Color3.fromRGB(200, 156, 72),
	copper = Color3.fromRGB(170, 96, 58),
	verdigris = Color3.fromRGB(86, 150, 128),
	rust = Color3.fromRGB(118, 62, 34),
	corten = Color3.fromRGB(128, 66, 36),
	concrete = Color3.fromRGB(150, 147, 140),
	chalk = Color3.fromRGB(236, 234, 222),
	gold = Color3.fromRGB(226, 186, 96),
	iron = Color3.fromRGB(26, 26, 28),
	alu = Color3.fromRGB(176, 178, 180),
	warm = Color3.fromRGB(255, 214, 160),
}

-- 自分で光る部分（箱文字の表・ネオン管・裏の光）の色：店の2色のうち明るい方。どちらも暗ければ電球色
local function litColor(info: ShopSign): Color3
	local function lum(c: Color3)
		return c.R * 0.3 + c.G * 0.59 + c.B * 0.11
	end
	local c = lum(info.fg) >= lum(info.bg) and info.fg or info.bg
	return lum(c) < 0.45 and SM.warm or c
end

type SignCtx = {
	F: Face,
	u: number, -- 看板を付ける場所の中心
	v: number, -- 看板の帯の高さ（店のガラスの上）
	w: number, -- 使える幅（店の幅）
	info: ShopSign,
	decline: boolean, -- さびれた通り（古び方が強い）
	wall: Color3,
	side: number, -- 突き出し看板・置き看板を出す側（+1 / -1）
}

-- 面の上の点
local function fp(F: Face, u: number, v: number, off: number): Vector3
	return F.o + F.u * u + Vector3.new(0, v, 0) + F.out * off
end

-- 2点を結ぶ棒（金具・鎖・腕・支柱）
local function rod(parent: Instance, a: Vector3, b: Vector3, t: number, color: Color3, mat: Enum.Material?)
	local dir = (b - a).Unit
	local up = math.abs(dir.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis
	return deco(
		box(parent, Vector3.new(t, t, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b, up), color, mat or M.Metal)
	)
end

local function ball(parent: Instance, d: number, cf: CFrame, color: Color3, mat: Enum.Material?)
	local b = deco(Instance.new("Part"))
	b.Shape = Enum.PartType.Ball
	b.Anchored = true
	b.Size = Vector3.new(d, d, d)
	b.CFrame = cf
	b.Color = color
	b.Material = mat or M.SmoothPlastic
	b.Parent = parent
	return b
end

-- 材料の板（反射・透けを付けられる）
local function slab(parent: Instance, size: Vector3, cf: CFrame, color: Color3, mat, refl: number?, tr: number?)
	local p = deco(box(parent, size, cf, color, mat))
	p.Reflectance = refl or 0
	p.Transparency = tr or 0
	return p
end

-- 壁から外へ出るピン・スタンドオフ（円柱の軸 = 外向き）
local function standoff(F: Face, u: number, v: number, len: number, d: number, color: Color3)
	return deco(
		cylinder(F.parent, len, d, CFrame.fromMatrix(fp(F, u, v, len / 2), F.out, Vector3.yAxis), color, M.Metal)
	)
end

-- 壁と平行な円盤（軸 = 外向き）
local function wallDisc(F: Face, u: number, v: number, off: number, len: number, d: number, color: Color3, mat)
	return deco(cylinder(F.parent, len, d, CFrame.fromMatrix(fp(F, u, v, off), F.out, Vector3.yAxis), color, mat))
end

-- 下を照らすスポットライト（cf の Bottom 面から）
local function downLight(p: BasePart, face: Enum.NormalId, angle: number, range: number, brightness: number)
	local sp = Instance.new("SpotLight")
	sp.Face = face
	sp.Angle = angle
	sp.Range = range
	sp.Brightness = brightness
	sp.Color = SM.warm
	sp.Parent = p
	return sp
end

-- 透明な板に文字だけを浮かせる（文字の「層」）
local function textLayer(F: Face, u: number, v: number, w: number, h: number, off: number, text: string, color, opts)
	local p = deco(box(F.parent, Vector3.new(w, h, 0.02), fcf(F, u, v, off), color, M.SmoothPlastic))
	p.Transparency = 1
	local _, t = label(p, Enum.NormalId.Front, text, color, opts)
	return p, t
end

-- 立体の文字：側面の色の層を重ねて厚みを出し、いちばん前に表の色を置く
--（浮き文字・箱文字・鋳物の文字。斜めから見ると文字の厚みが見える）
local function raisedText(
	F: Face,
	u: number,
	v: number,
	w: number,
	h: number,
	off: number,
	depth: number,
	text: string,
	face: Color3,
	side: Color3,
	opts
)
	local layers = math.clamp(math.floor(depth / 0.06 + 0.5), 2, 5)
	for k = 0, layers - 1 do
		textLayer(F, u, v, w, h, off + depth * k / layers, text, side, {
			lit = true,
			font = opts.font,
			jp = opts.jp,
			strokeT = 1,
			pad = opts.pad,
		})
	end
	return textLayer(F, u, v, w, h, off + depth, text, face, opts)
end

-- 彫った文字：溝は暗く、溝の下のふちだけ光を受けて明るい
local function engravedText(F: Face, u: number, v: number, w: number, h: number, off: number, text, groove, lip, opts)
	local o = { lit = true, font = opts.font, jp = opts.jp, strokeT = 1, pad = opts.pad }
	textLayer(F, u, v - h * 0.03, w, h, off, text, lip, o)
	return textLayer(F, u, v, w, h, off + 0.01, text, groove, o)
end

-- 看板の面に付いた汚れ（雨だれ・緑青・さび汁）。off = 汚れが付く面の位置
local function stain(
	F: Face,
	u: number,
	vTop: number,
	len: number,
	w: number,
	color: Color3,
	alpha: number,
	off: number
)
	local p = fpanel(F, u, vTop - len / 2, w, len, 0.01, color, M.SmoothPlastic, off)
	p.Transparency = alpha
	return p
end

-- 壁から出た首の長いランプ（看板を上から照らす）。wide = 工場風の大きな傘
local function gooseneck(F: Face, u: number, vTop: number, reach: number, shade: Color3, wide: boolean?)
	local arm = darker(shade, 0.4)
	fpanel(F, u, vTop + 0.7, 0.36, 0.36, 0.08, arm, M.Metal, 0)
	local a = fp(F, u, vTop + 0.7, 0.05)
	local b = fp(F, u, vTop + 1.3, reach * 0.55)
	local c = fp(F, u, vTop + 1.05, reach)
	rod(F.parent, a, b, 0.09, arm)
	rod(F.parent, b, c, 0.09, arm)
	local d = wide and 1.05 or 0.55
	local cap = deco(cylinder(F.parent, wide and 0.3 or 0.45, d, CFrame.new(c) * UPRIGHT, shade, M.Metal))
	ball(F.parent, d * 0.38, CFrame.new(c - Vector3.new(0, 0.18, 0)), SM.warm, M.Neon)
	downLight(cap, Enum.NormalId.Left, wide and 85 or 65, 6, 1.3) -- 縦にした円柱の Left 面 = 下
end

-- 変圧器の箱と電線（ネオン・箱文字はこれがないと光らない）
local function transformer(F: Face, u: number, v: number, toU: number, toV: number, toOff: number)
	fpanel(F, u, v, 0.6, 0.8, 0.34, Color3.fromRGB(96, 98, 96), M.Metal, 0)
	rod(F.parent, fp(F, u, v + 0.3, 0.34), fp(F, toU, toV, toOff), 0.04, Color3.fromRGB(16, 16, 16))
end

-- 店先の立体看板（FRP を塗った大きな食べ物。光沢のある塗装）
local function sculpt(parent: Instance, cf: CFrame, kind: string, info: ShopSign)
	local function part(size: Vector3, at: CFrame, col: Color3, shape: Enum.PartType?, mat: Enum.Material?)
		local p = deco(Instance.new("Part"))
		p.Anchored = true
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.CFrame = cf * at
		p.Color = col
		p.Material = mat or M.SmoothPlastic
		p.Reflectance = 0.06
		p.Parent = parent
		return p
	end
	local CYL, BALL = Enum.PartType.Cylinder, Enum.PartType.Ball
	local up = CFrame.Angles(0, 0, math.pi / 2)
	local white = Color3.fromRGB(246, 242, 232)
	if kind == "bowl" then -- どんぶり：下すぼまりの器・ふちの模様・麺・箸・湯気
		local bowl = info.bg == white and RED or info.bg
		for k, d in ipairs({ 2.2, 3, 3.6 }) do
			part(Vector3.new(0.55, d, d), CFrame.new(0, -0.9 + k * 0.5, 0) * up, bowl, CYL)
		end
		part(Vector3.new(0.18, 3.75, 3.75), CFrame.new(0, 0.82, 0) * up, white, CYL)
		part(Vector3.new(0.12, 3.4, 3.4), CFrame.new(0, 0.9, 0) * up, Color3.fromRGB(236, 196, 96), CYL)
		for k = -1, 1 do
			part(Vector3.new(0.5, 0.5, 0.5), CFrame.new(k * 0.8, 1.1, -0.2 * k), Color3.fromRGB(240, 214, 120), BALL)
		end
		for k = 0, 1 do
			part(
				Vector3.new(0.12, 3, 0.12),
				CFrame.new(0.4 + k * 0.3, 2, 0.2) * CFrame.Angles(0, 0, -0.45 - k * 0.08),
				Color3.fromRGB(170, 120, 60),
				nil,
				M.Wood
			)
		end
		for k = -1, 1, 2 do
			local s = part(Vector3.new(0.25, 1.4, 0.25), CFrame.new(k * 0.7, 2.2, 0), white)
			s.Transparency = 0.6
		end
	elseif kind == "fish" then -- 魚：だんだん細くなる胴・尾びれ・背びれ・目
		local body = Color3.fromRGB(78, 104, 140)
		part(Vector3.new(1.6, 1.7, 1.7), CFrame.new(-0.2, 0, 0), body, CYL)
		part(Vector3.new(1.1, 1.25, 1.25), CFrame.new(1, 0, 0), body, CYL)
		part(Vector3.new(0.8, 0.8, 0.8), CFrame.new(1.8, 0, 0), body, CYL)
		part(Vector3.new(1.5, 1.5, 1.5), CFrame.new(-1.0, 0, 0), body, BALL)
		part(Vector3.new(1.2, 1.2, 1.2), CFrame.new(-0.4, -0.3, 0), Color3.fromRGB(226, 228, 230), BALL)
		for s = -1, 1, 2 do
			part(Vector3.new(1.3, 0.5, 0.12), CFrame.new(2.6, s * 0.4, 0) * CFrame.Angles(0, 0, s * 0.6), body)
		end
		part(Vector3.new(1.2, 0.6, 0.1), CFrame.new(0.3, 0.95, 0) * CFrame.Angles(0, 0, -0.3), darker(body, 0.3))
		part(Vector3.new(0.4, 0.4, 0.4), CFrame.new(-1.35, 0.25, -0.55), white, BALL)
		part(Vector3.new(0.22, 0.22, 0.22), CFrame.new(-1.42, 0.25, -0.7), C.ink, BALL)
	elseif kind == "cup" then -- コーヒーカップ：受け皿・持ち手・湯気
		part(Vector3.new(1.9, 2.4, 2.4), CFrame.new(0, 0, 0) * up, white, CYL)
		part(Vector3.new(0.1, 2.2, 2.2), CFrame.new(0, 0.96, 0) * up, Color3.fromRGB(90, 56, 34), CYL)
		part(Vector3.new(0.18, 3.6, 3.6), CFrame.new(0, -1.0, 0) * up, white, CYL)
		part(Vector3.new(0.3, 1.2, 0.3), CFrame.new(1.55, 0, 0), white)
		part(Vector3.new(0.5, 0.3, 0.3), CFrame.new(1.35, 0.5, 0), white)
		part(Vector3.new(0.5, 0.3, 0.3), CFrame.new(1.35, -0.5, 0), white)
		part(Vector3.new(0.12, 0.3, 2.5), CFrame.new(0, 0.5, 0), info.fg) -- カップの帯
		for k = -1, 1, 2 do
			local s =
				part(Vector3.new(0.22, 1.2, 0.22), CFrame.new(k * 0.4, 1.8, 0) * CFrame.Angles(0, 0, k * 0.25), white)
			s.Transparency = 0.55
		end
	elseif kind == "mug" then -- ビールジョッキ：琥珀のガラス・泡・持ち手
		local glass =
			part(Vector3.new(2.2, 1.9, 1.9), CFrame.new(0, 0, 0) * up, Color3.fromRGB(232, 160, 40), CYL, M.Glass)
		glass.Transparency = 0.15
		part(Vector3.new(0.5, 2.05, 2.05), CFrame.new(0, 1.2, 0) * up, white, CYL)
		for k = -1, 1 do
			part(Vector3.new(0.7, 0.7, 0.7), CFrame.new(k * 0.55, 1.5, 0), white, BALL)
		end
		part(Vector3.new(0.3, 1.5, 0.35), CFrame.new(1.35, 0, 0), Color3.fromRGB(236, 230, 214))
		part(Vector3.new(0.5, 0.3, 0.35), CFrame.new(1.15, 0.6, 0), Color3.fromRGB(236, 230, 214))
		part(Vector3.new(0.5, 0.3, 0.35), CFrame.new(1.15, -0.6, 0), Color3.fromRGB(236, 230, 214))
	elseif kind == "glass" then -- カクテルグラス：逆さの円すい・脚・オリーブ
		for k, d in ipairs({ 2.8, 2.1, 1.4, 0.7 }) do
			local g = part(Vector3.new(0.35, d, d), CFrame.new(0, 1.2 - (k - 1) * 0.35, 0) * up, info.fg, CYL, M.Glass)
			g.Transparency = 0.25
		end
		part(Vector3.new(1.4, 0.16, 0.16), CFrame.new(0, -0.6, 0) * up, white, CYL)
		part(Vector3.new(0.12, 1.4, 1.4), CFrame.new(0, -1.3, 0) * up, white, CYL)
		part(Vector3.new(0.5, 0.5, 0.5), CFrame.new(0.4, 1.4, -0.1), Color3.fromRGB(110, 170, 60), BALL)
		part(Vector3.new(0.06, 1.4, 0.06), CFrame.new(0.55, 1.7, -0.1) * CFrame.Angles(0, 0, -0.5), RED)
	elseif kind == "skewer" then -- 串：竹串に肉とねぎ
		local stick = CFrame.Angles(0, 0, 0.5)
		part(Vector3.new(0.1, 4.2, 0.1), stick, Color3.fromRGB(214, 190, 140), nil, M.Wood)
		for k, c in ipairs({
			Color3.fromRGB(150, 84, 44),
			Color3.fromRGB(110, 150, 70),
			Color3.fromRGB(150, 84, 44),
			Color3.fromRGB(160, 92, 50),
		}) do
			part(Vector3.new(0.85, 0.85, 0.85), stick * CFrame.new(0, -0.9 + (k - 1) * 0.8, 0), c, BALL)
		end
	elseif kind == "shrimp" then -- 海老の天ぷら：曲がった胴・尾
		for k = 0, 6 do
			local a = k * 0.32
			local d = 1.3 - k * 0.12
			part(
				Vector3.new(d, d, d),
				CFrame.new(math.cos(a) * 1.4 - 0.4, math.sin(a) * 1.4 - 0.6, 0),
				Color3.fromRGB(232, 186, 96),
				BALL,
				M.Sand
			)
		end
		for s = -1, 1, 2 do
			part(
				Vector3.new(0.9, 0.5, 0.12),
				CFrame.new(-1.1, 1.3, 0) * CFrame.Angles(0, 0, 1.2 + s * 0.4),
				Color3.fromRGB(220, 70, 50)
			)
		end
	end
end

--------------------------------------------------------------------------------
-- 20種類の看板。表の列: 形 / 素材 / 文字の作り方 / 光り方 / 取り付け方 / 時代
--------------------------------------------------------------------------------
type Design = {
	id: string,
	material: string,
	mount: string,
	ok: ((S: SignCtx) -> boolean)?,
	build: (S: SignCtx) -> (),
}

local DESIGNS: { Design } = {}
local function design(
	id: string,
	material: string,
	mount: string,
	build: (S: SignCtx) -> (),
	ok: ((S: SignCtx) -> boolean)?
)
	table.insert(DESIGNS, { id = id, material = material, mount = mount, build = build, ok = ok })
end

-- 1. 彫った木の看板（老舗）: 古い木の厚い板 / 彫って金箔を入れた文字 / 首の長いランプ / 鉄の吊り金具 / 銅板の小さな屋根
design("carved", "wood", "hangers", function(S)
	local F, info = S.F, S.info
	local W, H = math.min(S.w * 0.78, 9), 1.9
	local v = S.v + 0.05
	local wood = S.decline and Color3.fromRGB(104, 94, 80) or vary(SM.agedWood, 0.12) -- 古いと日に焼けて灰色
	for _, k in ipairs({ -0.36, 0.36 }) do
		fpanel(F, S.u + k * W, v + H / 2 + 0.2, 0.16, 0.6, 0.6, SM.iron, M.Metal, 0)
	end
	slab(F.parent, Vector3.new(W, H, 0.4), fcf(F, S.u, v, 0.45), wood, M.WoodPlanks)
	local frame = darker(wood, 0.4)
	for _, e in ipairs({
		{ 0, H / 2, W + 0.3, 0.22 },
		{ 0, -H / 2, W + 0.3, 0.22 },
		{ W / 2, 0, 0.22, H },
		{ -W / 2, 0, 0.22, H },
	}) do
		fpanel(F, S.u + e[1], v + e[2], e[3], e[4], 0.42, frame, M.Wood, 0.3)
	end
	local cap = S.decline and SM.verdigris or SM.copper
	slab(
		F.parent,
		Vector3.new(W + 0.9, 0.1, 1.1),
		fcf(F, S.u, v + H / 2 + 0.32, 0.55) * CFrame.Angles(-0.3, 0, 0),
		cap,
		M.Metal,
		0.12
	)
	local dark = wood.R + wood.G + wood.B < 1.3
	engravedText(
		F,
		S.u,
		v,
		W * 0.84,
		H * 0.74,
		0.66,
		info.text,
		dark and SM.gold or darker(wood, 0.75),
		lighter(wood, 0.35),
		{
			font = info.font,
			jp = "mincho",
			pad = 0.04,
		}
	)
	if chance(0.6) then -- 木のひび
		fpanel(F, S.u + rand(-0.35, 0.35) * W, v - H * 0.1, 0.05, H * 0.6, 0.01, darker(wood, 0.7), M.Wood, 0.65)
	end
	gooseneck(F, S.u - W * 0.3, v + H / 2, 1.5, Color3.fromRGB(30, 30, 30))
	gooseneck(F, S.u + W * 0.3, v + H / 2, 1.5, Color3.fromRGB(30, 30, 30))
end)

-- 2. 吊り看板（鉄の腕から鎖で下げる）: 上が丸い鉄板 / 両面に手描き / 腕の先の裸電球 / 渦巻きの腕と鎖
design("hanging", "iron", "bracket", function(S)
	local F, info = S.F, S.info
	local su = S.u + (S.w / 2 - 0.7) * S.side
	local vA = S.v + 1.5
	local arm = 3.0
	fpanel(F, su, vA - 0.35, 0.34, 1.5, 0.12, SM.iron, M.Metal, 0)
	rod(F.parent, fp(F, su, vA, 0), fp(F, su, vA, arm), 0.16, SM.iron)
	rod(F.parent, fp(F, su, vA - 1.1, 0), fp(F, su, vA, arm * 0.6), 0.1, SM.iron)
	for k = 0, 3 do -- 腕の根元の渦巻き（小さな輪を並べる）
		local a = k * 1.4
		ball(
			F.parent,
			0.14,
			CFrame.new(fp(F, su, vA - 0.45 + math.sin(a) * 0.25, 0.45 + math.cos(a) * 0.25)),
			SM.iron,
			M.Metal
		)
	end
	ball(F.parent, 0.32, CFrame.new(fp(F, su, vA, arm + 0.1)), SM.iron, M.Metal)
	local D, Hp = 2.2, 1.4
	local center = fp(F, su, vA - 0.7 - Hp / 2 - D / 2, arm * 0.55)
	local base = CFrame.fromMatrix(center, F.u, Vector3.yAxis)
		* CFrame.Angles(S.decline and rand(-0.1, 0.1) or rand(-0.03, 0.03), 0, 0)
	local paint = info.bg
	local trim = info.fg
	slab(F.parent, Vector3.new(0.1, Hp + 0.24, D + 0.24), base, trim, M.Metal)
	deco(cylinder(F.parent, 0.1, D + 0.24, base * CFrame.new(0, Hp / 2, 0), trim, M.Metal))
	local plate = slab(F.parent, Vector3.new(0.16, Hp, D), base, paint, M.Metal)
	deco(cylinder(F.parent, 0.16, D, base * CFrame.new(0, Hp / 2, 0), paint, M.Metal))
	for _, face in ipairs({ Enum.NormalId.Right, Enum.NormalId.Left }) do
		local _, t = label(plate, face, info.text, info.fg, { lit = true, font = info.font, strokeT = 1, pad = 0.08 })
		t.TextTransparency = S.decline and 0.25 or 0.05
	end
	local top = (base * CFrame.new(0, Hp / 2 + D / 2 - 0.1, 0)).Position
	for s = -1, 1, 2 do
		local a = fp(F, su, vA, arm * 0.55 + s * 0.75)
		local b = top + F.out * (s * 0.6) - Vector3.new(0, 0.25, 0)
		rod(F.parent, a, b, 0.05, SM.iron)
		for k = 1, 3 do
			ball(F.parent, 0.1, CFrame.new(a:Lerp(b, k / 4)), SM.iron, M.Metal)
		end
	end
	local lampAt = fp(F, su, vA - 0.45, arm)
	rod(F.parent, fp(F, su, vA, arm), lampAt, 0.05, SM.iron)
	deco(cylinder(F.parent, 0.25, 0.7, CFrame.new(lampAt) * UPRIGHT, Color3.fromRGB(30, 60, 46), M.Metal))
	local bulb = ball(F.parent, 0.3, CFrame.new(lampAt - Vector3.new(0, 0.22, 0)), SM.warm, M.Neon)
	light(bulb, 9, 0.9, SM.warm)
	streak(F, su, vA - 1.1, rand(1, 2.4), 0.25, SM.rust, 0.55)
end, function(S)
	return S.w >= 4
end)

-- 3. ほうろう看板（昭和の金物看板）: 角を丸めた鉄板にガラス質の塗装 / 焼き付けた文字 / 照明なし / ねじで平らに留める / 欠けとさび汁
design("enamel", "enamel", "screws", function(S)
	local F, info = S.F, S.info
	local W, H = math.min(S.w * 0.6, 6.4), 1.8
	local v = S.v
	slab(F.parent, Vector3.new(W, H, 0.08), fcf(F, S.u, v, 0.1), info.bg, M.SmoothPlastic, 0.14)
	local rim = darker(info.bg, 0.3)
	for _, e in ipairs({ { 0, H / 2, W, 0.12 }, { 0, -H / 2, W, 0.12 }, { W / 2, 0, 0.12, H }, { -W / 2, 0, 0.12, H } }) do
		fpanel(F, S.u + e[1], v + e[2], e[3], e[4], 0.12, rim, M.SmoothPlastic, 0.06).Reflectance = 0.14
	end
	local inset = 0.24
	for _, e in ipairs({
		{ 0, H / 2 - inset, W - inset * 2, 0.06 },
		{ 0, -H / 2 + inset, W - inset * 2, 0.06 },
		{ W / 2 - inset, 0, 0.06, H - inset * 2 },
		{ -W / 2 + inset, 0, 0.06, H - inset * 2 },
	}) do
		fpanel(F, S.u + e[1], v + e[2], e[3], e[4], 0.01, info.fg, M.SmoothPlastic, 0.14)
	end
	textLayer(
		F,
		S.u,
		v + (info.sub and 0.14 or 0),
		W * 0.8,
		info.sub and H * 0.5 or H * 0.66,
		0.16,
		info.text,
		info.fg,
		{
			lit = true,
			font = info.font,
			strokeT = 1,
			pad = 0.02,
		}
	)
	if info.sub then
		textLayer(
			F,
			S.u,
			v - H * 0.3,
			W * 0.55,
			H * 0.2,
			0.16,
			info.sub,
			info.fg,
			{ lit = true, font = info.font, strokeT = 1, pad = 0.02 }
		)
	end
	for su = -1, 1, 2 do
		for sv = -1, 1, 2 do
			ball(
				F.parent,
				0.14,
				CFrame.new(fp(F, S.u + su * (W / 2 - 0.12), v + sv * (H / 2 - 0.12), 0.15)),
				SM.brass,
				M.Metal
			)
		end
	end
	for _ = 1, S.decline and 9 or 4 do -- 欠け：下の黒い鉄が見えている（ふちに多い）
		local eu = chance(0.6) and (chance(0.5) and 1 or -1) * rand(0.36, 0.48) or rand(-0.45, 0.45)
		local ev = chance(0.6) and (chance(0.5) and 1 or -1) * rand(0.34, 0.46) or rand(-0.45, 0.45)
		wallDisc(
			F,
			S.u + eu * W,
			v + ev * H,
			0.15,
			0.02,
			rand(0.1, 0.3),
			chance(0.5) and SM.iron or SM.rust,
			M.CorrodedMetal
		)
	end
	streak(F, S.u + rand(-0.3, 0.3) * W, v - H / 2, rand(0.8, 2.2), 0.3, SM.rust, 0.55)
end)

-- 4. 箱文字（1文字ずつの箱）: アルミの側面とアクリルの表面 / 中から光る / 細い台（レースウェイ）と変圧器
design("channel", "aluminium", "raceway", function(S)
	local F, info = S.F, S.info
	local list = chars(info.text)
	local n = #list
	local lw = math.min(1.6, S.w * 0.86 / n)
	local lh = math.min(2, lw * 1.3 + 0.3)
	local total = lw * n
	local v = S.v
	local race = fpanel(F, S.u, v - lh * 0.12, total + 0.3, 0.4, 0.32, darker(S.wall, 0.15), M.Metal, 0)
	local sideCol = Color3.fromRGB(70, 72, 76)
	local face = litColor(info)
	for k, ch in ipairs(list) do
		if ch ~= " " then
			local du = total / 2 - (k - 0.5) * lw -- 読む向きは面の -u 方向
			local dead = S.decline and chance(0.14)
			raisedText(F, S.u + du, v, lw, lh, 0.34, 0.36, ch, dead and darker(face, 0.55) or face, sideCol, {
				font = info.font,
				lit = dead,
				brightness = dead and 1 or rand(1.4, 1.9),
				strokeT = 1,
				pad = 0.02,
			})
		end
	end
	transformer(F, S.u + S.side * (total / 2 + 0.8), v - 0.6, S.u + S.side * total / 2, v - lh * 0.12, 0.2)
	light(race, 10, 0.8, face)
	addGlow(F.o + F.u * S.u, F.out, face, total * 0.6, 0.9)
	if info.icon and total / 2 + 2.4 < S.w / 2 + 1.5 then
		iconProp(F.parent, fcf(F, S.u - S.side * (total / 2 + 1.2), v, 0.9), info.icon, face)
	end
end, function(S)
	return #chars(S.info.text) <= 10
end)

-- 5. 裏から光る浮き文字: 黒い石板にステンレスのヘアライン文字 / ピンで浮かせる / 文字の裏から壁を照らす光の輪
design("halo", "stainless", "pins", function(S)
	local F, info = S.F, S.info
	local W, H = math.min(S.w * 0.74, 8), 1.5
	local back = fpanel(F, S.u, S.v, W + 0.9, H + 0.8, 0.14, Color3.fromRGB(34, 36, 38), M.Slate, 0)
	local glow = lighter(litColor(info), 0.3)
	local _, g = textLayer(F, S.u, S.v, W * 1.03, H * 1.14, 0.16, info.text, glow, {
		font = info.font,
		brightness = 2.6,
		strokeT = 0,
		stroke = glow,
		pad = 0.02,
	})
	g.TextTransparency = 0.3
	raisedText(F, S.u, S.v, W, H, 0.24, 0.16, info.text, SM.stainless, darker(SM.stainless, 0.5), {
		font = info.font,
		lit = true,
		strokeT = 1,
		pad = 0.02,
	})
	for k = -1, 1 do
		standoff(F, S.u + k * W * 0.32, S.v - H * 0.28, 0.24, 0.05, SM.stainless)
	end
	light(back, 7, 0.7, glow)
	if info.sub then
		textLayer(
			F,
			S.u,
			S.v - H / 2 - 0.24,
			W * 0.5,
			0.3,
			0.15,
			info.sub,
			SM.stainless,
			{ lit = true, strokeT = 1, pad = 0.02 }
		)
	end
end)

-- 6. 真ちゅうの浮き文字（仕立て屋・洋食屋）: 塗った木の板と額縁 / 磨いた真ちゅうの文字 / 真ちゅうの筒のピクチャーライト
design("brass", "brass", "flush", function(S)
	local F, info = S.F, S.info
	local W, H = math.min(S.w * 0.84, 9.5), 1.9
	local paint = pick({ Color3.fromRGB(24, 48, 38), Color3.fromRGB(64, 20, 24), Color3.fromRGB(20, 26, 44) })
	fpanel(F, S.u, S.v, W, H, 0.3, paint, M.SmoothPlastic, 0).Reflectance = 0.06
	for s = -1, 1, 2 do
		fpanel(F, S.u, S.v + s * (H / 2 + 0.1), W + 0.4, 0.26, 0.42, darker(paint, 0.35), M.Wood, 0)
	end
	local inset = 0.2
	for _, e in ipairs({
		{ 0, H / 2 - inset, W - inset * 2, 0.05 },
		{ 0, -H / 2 + inset, W - inset * 2, 0.05 },
		{ W / 2 - inset, 0, 0.05, H - inset * 2 },
		{ -W / 2 + inset, 0, 0.05, H - inset * 2 },
	}) do
		fpanel(F, S.u + e[1], S.v + e[2], e[3], e[4], 0.02, SM.brass, M.Metal, 0.3).Reflectance = 0.25
	end
	raisedText(
		F,
		S.u,
		S.v,
		W * 0.8,
		H * 0.6,
		0.31,
		0.1,
		info.text,
		S.decline and darker(SM.brass, 0.35) or SM.brass,
		darker(SM.brass, 0.5),
		{
			font = info.font,
			lit = true,
			strokeT = 1,
			pad = 0.03,
		}
	)
	local lampV = S.v + H / 2 + 0.55
	for s = -1, 1, 2 do
		rod(F.parent, fp(F, S.u + s * W * 0.22, lampV - 0.2, 0), fp(F, S.u + s * W * 0.22, lampV, 0.9), 0.07, SM.brass)
	end
	local tube = deco(
		cylinder(
			F.parent,
			W * 0.55,
			0.3,
			CFrame.fromMatrix(fp(F, S.u, lampV, 0.95), F.u, Vector3.yAxis),
			SM.brass,
			M.Metal
		)
	)
	tube.Reflectance = 0.25
	downLight(tube, Enum.NormalId.Bottom, 100, 5, 1.2)
end)

-- 7. アール・デコの銅の帯: 階段状の頭とひれ / 打ち出した文字 / 緑青の流れ / 下からなめる光
design("copper", "copper", "flush", function(S)
	local F, info = S.F, S.info
	local W, H = math.min(S.w * 0.8, 9), 1.6
	local cu = S.decline and SM.copper:Lerp(SM.verdigris, 0.35) or SM.copper
	fpanel(F, S.u, S.v, W, H, 0.3, cu, M.Metal, 0).Reflectance = 0.15
	for i = 1, 3 do
		fpanel(F, S.u, S.v + H / 2 + (i - 0.5) * 0.3, W * (0.5 - i * 0.12), 0.3, 0.3, cu, M.Metal, 0).Reflectance = 0.15
	end
	for s = -1, 1, 2 do
		for i = 0, 2 do
			fpanel(
				F,
				S.u + s * (W / 2 - 0.12 - i * 0.28),
				S.v,
				0.12,
				H + 0.35 - i * 0.3,
				0.46,
				darker(cu, 0.2),
				M.Metal,
				0
			)
		end
	end
	raisedText(F, S.u, S.v, W * 0.7, H * 0.66, 0.31, 0.08, info.text, lighter(cu, 0.5), darker(cu, 0.45), {
		font = info.font,
		lit = true,
		strokeT = 1,
		pad = 0.03,
	})
	for _ = 1, S.decline and 6 or 3 do
		stain(F, S.u + rand(-0.45, 0.45) * W, S.v + H / 2, rand(0.5, H), rand(0.15, 0.45), SM.verdigris, 0.35, 0.3)
		streak(F, S.u + rand(-0.45, 0.45) * W, S.v - H / 2, rand(0.8, 2), rand(0.15, 0.4), SM.verdigris, 0.6)
	end
	local ledge = fpanel(F, S.u, S.v - H / 2 - 0.12, W, 0.14, 0.75, darker(cu, 0.3), M.Metal, 0)
	fpanel(F, S.u, S.v - H / 2 - 0.02, W * 0.9, 0.06, 0.06, SM.warm, M.Neon, 0.6)
	downLight(ledge, Enum.NormalId.Top, 70, 4, 1.3)
end)

-- 8. ガラス管のネオン: 黒い鉄の格子にネオン管を留める / 筆記体の管と縁取りの管 / 変圧器と電線
design("neon", "glass tube", "standoffs", function(S)
	local F, info = S.F, S.info
	local W, H = math.min(S.w * 0.72, 8), 1.9
	local off = 0.3
	local bar = Color3.fromRGB(18, 18, 20)
	for _, e in ipairs({
		{ 0, H / 2, W, 0.08 },
		{ 0, -H / 2, W, 0.08 },
		{ 0, 0, W, 0.05 },
		{ W / 2, 0, 0.08, H },
		{ -W / 2, 0, 0.08, H },
	}) do
		fpanel(F, S.u + e[1], S.v + e[2], e[3], e[4], 0.05, bar, M.Metal, off - 0.05)
	end
	for x = -W / 2 + 1.2, W / 2 - 0.6, 1.2 do
		fpanel(F, S.u + x, S.v, 0.05, H, 0.05, bar, M.Metal, off - 0.05)
	end
	for su = -1, 1, 2 do
		for sv = -1, 1, 2 do
			standoff(F, S.u + su * W / 2, S.v + sv * H / 2, off, 0.08, bar)
		end
	end
	local col = litColor(info)
	local carrier = textLayer(F, S.u, S.v + 0.1, W * 0.9, H * 0.78, off + 0.12, info.text, col, {
		font = info.font,
		brightness = 2.6,
		strokeT = 0.35,
		stroke = col,
		pad = 0.02,
	})
	local acc = pick(NEON_ACCENTS)
	local function tube(a: Vector3, b: Vector3)
		-- 円柱の軸（X）を a→b に向ける
		local cf = CFrame.lookAt((a + b) / 2, b, F.out) * CFrame.Angles(0, math.pi / 2, 0)
		return deco(cylinder(F.parent, (b - a).Magnitude, 0.09, cf, acc, M.Neon))
	end
	local o = off + 0.08
	local c1, c2 = fp(F, S.u + W / 2 - 0.12, S.v + H / 2 - 0.12, o), fp(F, S.u - W / 2 + 0.12, S.v + H / 2 - 0.12, o)
	local c3, c4 = fp(F, S.u - W / 2 + 0.12, S.v - H / 2 + 0.12, o), fp(F, S.u + W / 2 - 0.12, S.v - H / 2 + 0.12, o)
	local first = tube(c1, c2)
	tube(c2, c3)
	tube(c3, c4)
	tube(c4, c1)
	for _, c in ipairs({ c1, c2, c3, c4 }) do
		ball(F.parent, 0.13, CFrame.new(c), Color3.fromRGB(30, 30, 30), M.SmoothPlastic) -- 管を留めるクリップ
	end
	local sw = tube(fp(F, S.u + W * 0.3, S.v - H * 0.3, o + 0.03), fp(F, S.u - W * 0.1, S.v - H * 0.36, o + 0.03))
	sw.Color = col
	light(first, 10, 0.8, col)
	if S.decline and chance(0.5) then
		carrier:SetAttribute("Flicker", true)
	end
	transformer(F, S.u + S.side * (W / 2 + 0.8), S.v - 0.3, S.u + S.side * (W / 2 - 0.1), S.v, off)
	addGlow(F.o + F.u * S.u, F.out, col, W * 0.5, 1.1)
	if info.icon and W / 2 + 2.6 < S.w / 2 + 1.5 then
		iconProp(F.parent, fcf(F, S.u - S.side * (W / 2 + 1.2), S.v, 0.9), info.icon, col)
	end
end)

-- 9. 角の丸いアルミの箱（70年代の行灯）: 両端が半円 / 乳白のアクリル面と中の蛍光管の影 / 2本の腕で壁から離す
design("cabinet", "acrylic", "arms", function(S)
	local F, info = S.F, S.info
	local H = 1.8
	local L = math.min(S.w * 0.72, 7.6) - H
	local off = 0.95
	for s = -1, 1, 2 do
		rod(F.parent, fp(F, S.u + s * L * 0.3, S.v, 0), fp(F, S.u + s * L * 0.3, S.v, off - 0.25), 0.18, SM.alu)
		fpanel(F, S.u + s * L * 0.3, S.v, 0.5, 0.5, 0.06, SM.alu, M.Metal, 0)
	end
	slab(F.parent, Vector3.new(L, H, 0.56), fcf(F, S.u, S.v, off), SM.alu, M.Metal, 0.12)
	for s = -1, 1, 2 do
		wallDisc(F, S.u + s * L / 2, S.v, off, 0.56, H, SM.alu, M.Metal).Reflectance = 0.12
		wallDisc(F, S.u + s * L / 2, S.v, off + 0.27, 0.04, H - 0.28, darker(info.bg, 0.3), M.Neon)
	end
	local face = slab(F.parent, Vector3.new(L, H - 0.28, 0.04), fcf(F, S.u, S.v, off + 0.28), info.bg, M.SmoothPlastic)
	label(face, Enum.NormalId.Front, info.text, info.fg, {
		bg = info.bg,
		brightness = S.decline and 0.65 or 1,
		font = info.font,
		pad = 0.06,
		strokeT = 1,
	})
	for _, k in ipairs({ -0.24, 0.24 }) do -- 中の蛍光管の影
		slab(
			F.parent,
			Vector3.new(L, 0.1, 0.01),
			fcf(F, S.u, S.v + k * H, off + 0.31),
			Color3.new(0, 0, 0),
			M.SmoothPlastic,
			0,
			0.82
		)
	end
	for _ = 1, S.decline and 7 or 2 do -- 下にたまった虫の影
		slab(
			F.parent,
			Vector3.new(rand(0.08, 0.2), 0.08, 0.01),
			fcf(F, S.u + rand(-0.45, 0.45) * L, S.v - H / 2 + 0.22, off + 0.31),
			Color3.new(0, 0, 0),
			M.SmoothPlastic,
			0,
			0.4
		)
	end
	light(face, 10, 0.8, lighter(info.bg, 0.3))
	addGlow(F.o + F.u * S.u, F.out, info.bg, L * 0.6, 0.8)
end)

-- 10. 丸い突き出し看板: 両面のアクリルの円盤とクロームの輪 / 中から光る1文字 / 角パイプの腕と斜めの支え
design("disc", "chrome", "projecting", function(S)
	local F, info = S.F, S.info
	local du = S.u + (S.w / 2 - 0.5) * S.side
	local D, off, v = 2.8, 2.1, S.v + 0.7
	fpanel(F, du, v + D / 2 + 0.3, 0.26, 0.26, off + 0.3, C.steel, M.Metal, 0)
	rod(F.parent, fp(F, du, v + D / 2 - 0.8, 0), fp(F, du, v + D / 2 + 0.3, off * 0.6), 0.12, C.steel)
	for s = -1, 1, 2 do
		fpanel(F, du, v + D / 2 + 0.05, 0.08, 0.4, 0.14, C.steel, M.Metal, off + s * 0.7)
	end
	local cf = CFrame.fromMatrix(fp(F, du, v, off), F.u, Vector3.yAxis)
	local disc = deco(cylinder(F.parent, 0.5, D, cf, info.bg, M.SmoothPlastic))
	deco(cylinder(F.parent, 0.42, D + 0.26, cf, C.polished, M.Metal)).Reflectance = 0.3
	local short = info.short or chars(info.text)[1]
	for _, face in ipairs({ Enum.NormalId.Right, Enum.NormalId.Left }) do
		label(disc, face, short, info.fg, { font = info.font, brightness = 1.15, strokeT = 1, pad = 0.2 })
	end
	light(disc, 9, 0.7, lighter(info.bg, 0.3))
	addGlow(F.o + F.u * du, F.out, info.bg, 1.6, 0.6)
	-- 店の名前は入口の上の壁にペンキで小さく
	textLayer(F, S.u - S.side * S.w * 0.12, S.v, S.w * 0.5, 0.7, 0.03, info.text, lighter(S.wall, 0.55), {
		lit = true,
		font = info.font,
		strokeT = 1,
		pad = 0.02,
	})
end, function(S)
	return S.w >= 4
end)

-- 11. 壁に直接ペンキで描いた看板（アメリカの古い店）: 壁そのもの / 影付きの手描きの文字 / はがれ / 工場風のランプ3つ
design("painted", "paint", "wall", function(S)
	local F, info = S.F, S.info
	local W, H = math.min(S.w * 0.96, 11), 2.3
	fpanel(F, S.u, S.v, W, H, 0.02, info.bg, M.SmoothPlastic, 0.01)
	for _ = 1, S.decline and 14 or 6 do
		fpanel(
			F,
			S.u + rand(-0.48, 0.48) * W,
			S.v + rand(-0.46, 0.46) * H,
			rand(0.15, 0.7),
			rand(0.1, 0.4),
			0.01,
			S.wall,
			M.SmoothPlastic,
			0.03
		)
	end
	for s = -1, 1, 2 do
		fpanel(F, S.u, S.v + s * (H / 2 - 0.16), W - 0.3, 0.07, 0.01, info.fg, M.SmoothPlastic, 0.03)
	end
	textLayer(F, S.u - 0.07, S.v - 0.07, W * 0.86, H * 0.62, 0.045, info.text, darker(info.bg, 0.65), {
		lit = true,
		font = info.font,
		strokeT = 1,
		pad = 0.02,
	})
	local _, t = textLayer(
		F,
		S.u,
		S.v,
		W * 0.86,
		H * 0.62,
		0.055,
		info.text,
		info.fg,
		{ lit = true, font = info.font, strokeT = 1, pad = 0.02 }
	)
	t.TextTransparency = S.decline and 0.3 or 0.06
	for _, k in ipairs({ -0.33, 0, 0.33 }) do
		gooseneck(F, S.u + k * W, S.v + H / 2, 1.3, Color3.fromRGB(30, 70, 52), true)
	end
end)

-- 12. すりガラスの板: 4本のクロームのピンで浮かせる / 砂で白く曇らせた文字 / 裏の壁を照らす光
design("frosted", "glass", "standoffs", function(S)
	local F, info = S.F, S.info
	local W, H = math.min(S.w * 0.68, 7), 1.7
	local off = 0.42
	local wash = fpanel(F, S.u, S.v, W * 0.85, H * 0.7, 0.04, Color3.fromRGB(255, 244, 226), M.Neon, 0.04)
	wash.Transparency = 0.45
	slab(F.parent, Vector3.new(W, H, 0.12), fcf(F, S.u, S.v, off), Color3.fromRGB(226, 232, 234), M.Glass, 0, 0.3)
	local _, t = textLayer(
		F,
		S.u,
		S.v + (info.sub and 0.12 or 0),
		W * 0.82,
		H * 0.52,
		off + 0.07,
		info.text,
		Color3.fromRGB(252, 252, 250),
		{
			lit = true,
			font = info.font,
			strokeT = 1,
			pad = 0.02,
		}
	)
	t.TextTransparency = 0.12
	if info.sub then
		textLayer(
			F,
			S.u,
			S.v - H * 0.3,
			W * 0.5,
			0.3,
			off + 0.07,
			info.sub,
			Color3.fromRGB(252, 252, 250),
			{ lit = true, strokeT = 1, pad = 0.02 }
		)
	end
	for su = -1, 1, 2 do
		for sv = -1, 1, 2 do
			local pu, pv = S.u + su * (W / 2 - 0.25), S.v + sv * (H / 2 - 0.25)
			standoff(F, pu, pv, off + 0.06, 0.12, C.polished).Reflectance = 0.3
			wallDisc(F, pu, pv, off + 0.08, 0.05, 0.26, C.polished, M.Metal).Reflectance = 0.3
		end
	end
	light(wash, 7, 0.6, Color3.fromRGB(255, 240, 220))
end)

-- 13. コンクリートの打ち放し（70年代）: 壁から張り出した厚い板 / 型で打ち出した文字 / 下から照らす投光器 / 雨じみ
design("concrete", "concrete", "cantilever", function(S)
	local F, info = S.F, S.info
	local W, H = math.min(S.w * 0.92, 10.5), 2.1
	local cc = vary(SM.concrete, 0.06)
	fpanel(F, S.u, S.v + 0.1, W, H, 0.8, cc, M.Concrete, 0)
	fpanel(F, S.u, S.v - H / 2 - 0.05, W - 0.6, 0.3, 0.5, darker(cc, 0.1), M.Concrete, 0)
	for k = -1, 1 do -- 型枠の継ぎ目
		fpanel(F, S.u + k * W * 0.33, S.v + 0.1, 0.04, H, 0.01, darker(cc, 0.2), M.Concrete, 0.8)
	end
	raisedText(F, S.u, S.v + 0.1, W * 0.78, H * 0.56, 0.8, 0.14, info.text, lighter(cc, 0.12), darker(cc, 0.32), {
		font = info.font,
		lit = true,
		strokeT = 1,
		pad = 0.02,
		jp = "plex",
	})
	for _ = 1, S.decline and 7 or 3 do
		stain(
			F,
			S.u + rand(-0.45, 0.45) * W,
			S.v + 0.1 + H / 2,
			rand(0.6, H),
			rand(0.15, 0.5),
			darker(cc, 0.45),
			0.55,
			0.8
		)
	end
	for _, k in ipairs({ -0.3, 0.3 }) do
		local lamp = fpanel(F, S.u + k * W, S.v - H / 2 - 0.35, 0.5, 0.3, 0.4, C.steel, M.Metal, 0.9)
		downLight(lamp, Enum.NormalId.Top, 50, 4, 1)
	end
end)

-- 14. 布の日よけ: 斜めのしま模様の帆布 / 垂れに描いた文字と波形のすそ / 鉄の支え / 下を照らす灯り
design("awning", "canvas", "frame", function(S)
	local F, info = S.F, S.info
	local W = math.min(S.w + 0.4, 12)
	local depth, ang = 2.6, 0.42
	local top = S.v + 0.9
	local n = math.max(4, math.floor(W / 0.9))
	local sw = W / n
	local c1 = info.bg
	local c2 = (info.bg.R + info.bg.G + info.bg.B > 2.2) and info.fg or CREAM
	for i = 1, n do
		local du = -W / 2 + (i - 0.5) * sw
		local cf = fcf(F, S.u + du, top, 0) * CFrame.Angles(-ang, 0, 0) * CFrame.new(0, 0, -depth / 2)
		slab(F.parent, Vector3.new(sw + 0.01, 0.06, depth), cf, i % 2 == 0 and c2 or c1, M.Fabric)
	end
	local frontOff = depth * math.cos(ang)
	local frontV = top - depth * math.sin(ang)
	local val = fpanel(F, S.u, frontV - 0.35, W, 0.7, 0.05, c1, M.Fabric, frontOff - 0.02)
	label(val, Enum.NormalId.Front, info.text, c2, { lit = true, font = info.font, strokeT = 1, pad = 0.08 })
	for x = -W / 2 + 0.28, W / 2 - 0.2, 0.55 do
		wallDisc(F, S.u + x, frontV - 0.7, frontOff - 0.03, 0.04, 0.55, c1, M.Fabric)
	end
	for s = -1, 1, 2 do
		rod(
			F.parent,
			fp(F, S.u + s * (W / 2 - 0.3), top - 1.5, 0),
			fp(F, S.u + s * (W / 2 - 0.3), frontV, frontOff - 0.1),
			0.09,
			SM.iron
		)
	end
	rod(
		F.parent,
		fp(F, S.u - W / 2, frontV, frontOff - 0.08),
		fp(F, S.u + W / 2, frontV, frontOff - 0.08),
		0.08,
		SM.iron
	)
	local lampP =
		deco(box(F.parent, Vector3.new(0.3, 0.12, 0.3), CFrame.new(fp(F, S.u, top - 0.5, 1)), SM.warm, M.Neon))
	light(lampP, 9, 0.7, SM.warm)
	if S.decline then -- 破れて垂れた布
		fpanel(
			F,
			S.u + rand(-0.3, 0.3) * W,
			frontV - 0.9,
			rand(0.3, 0.6),
			0.6,
			0.03,
			darker(c1, 0.3),
			M.Fabric,
			frontOff - 0.05
		)
	end
end, function(S)
	return S.w >= 6
end)

-- 15. のれんと小さな瓦のひさし: 布を店の幅で割って1枚ずつ文字 / 木の竿 / 赤ちょうちん
design("noren", "fabric", "rod", function(S)
	local F, info = S.F, S.info
	local list = {}
	for _, ch in ipairs(chars(info.short and #chars(info.short) >= 2 and info.short or info.text)) do
		if ch ~= " " then
			table.insert(list, ch)
		end
	end
	local n = math.clamp(#list, 2, 5) -- 1枚に1文字（多いときは縦に2文字）
	local per = math.ceil(#list / n)
	local W = math.min(S.w * 0.62, 6.2)
	local top = S.v + 0.9
	local roofCf = fcf(F, S.u, top, 0) * CFrame.Angles(-0.5, 0, 0) * CFrame.new(0, 0, -0.8)
	slab(F.parent, Vector3.new(W + 1.4, 0.18, 1.6), roofCf, Color3.fromRGB(52, 54, 58), M.Slate)
	for k = 0, 2 do
		slab(
			F.parent,
			Vector3.new(W + 1.4, 0.06, 0.08),
			roofCf * CFrame.new(0, 0.11, -0.7 + k * 0.5),
			Color3.fromRGB(36, 38, 42),
			M.Slate
		)
	end
	slab(F.parent, Vector3.new(W + 1.6, 0.22, 0.22), fcf(F, S.u, top + 0.05, 0.12), Color3.fromRGB(40, 30, 24), M.Wood)
	local rodV, off = 7.75, 0.9
	local wood = Color3.fromRGB(120, 86, 50)
	deco(cylinder(F.parent, W + 0.6, 0.16, CFrame.fromMatrix(fp(F, S.u, rodV, off), F.u, Vector3.yAxis), wood, M.Wood))
	for s = -1, 1, 2 do
		rod(
			F.parent,
			fp(F, S.u + s * (W / 2 + 0.2), rodV + 0.3, 0),
			fp(F, S.u + s * (W / 2 + 0.2), rodV, off),
			0.07,
			SM.iron
		)
	end
	local pw = W / n
	for i = 1, n do
		local du = W / 2 - (i - 0.5) * pw
		local cf = fcf(F, S.u + du, rodV - 1.25, off) * CFrame.Angles(rand(-0.05, 0.05), 0, 0)
		local cloth = slab(F.parent, Vector3.new(pw - 0.07, 2.3, 0.03), cf, info.bg, M.Fabric)
		local txt = table.concat(list, "", (i - 1) * per + 1, math.min(#list, i * per))
		if txt ~= "" then
			label(
				cloth,
				Enum.NormalId.Front,
				txt,
				info.fg,
				{ lit = true, font = info.font, jp = "mincho", strokeT = 1, pad = 0.12, vertical = per > 1 }
			)
		end
		fpanel(F, S.u + du, rodV, pw * 0.5, 0.3, 0.05, darker(info.bg, 0.2), M.Fabric, off - 0.1)
	end
	local lu = S.u - S.side * (W / 2 + 0.9)
	rod(F.parent, fp(F, lu, 7.6, 0), fp(F, lu, 7.6, 0.8), 0.06, SM.iron)
	local lan = deco(cylinder(F.parent, 1.3, 1.1, CFrame.new(fp(F, lu, 6.8, 0.8)) * UPRIGHT, C.lantern, M.Neon))
	for s = -1, 1, 2 do
		deco(cylinder(F.parent, 0.12, 0.8, CFrame.new(fp(F, lu, 6.8 + s * 0.7, 0.8)) * UPRIGHT, C.ink, M.Wood))
	end
	light(lan, 12, 0.9, Color3.fromRGB(255, 130, 90))
end)

-- 16. 歩道の黒板とガラスの金文字（ビストロ）: 自立する A 型の黒板にチョークの手書き / 店のガラスに金箔の文字
design("chalk", "slate + gold leaf", "freestanding", function(S)
	local F, info = S.F, S.info
	local gw = math.min(S.w * 0.6, 6)
	textLayer(F, S.u, 5.5, gw, 1.1, 0.27, info.text, SM.gold, {
		lit = true,
		font = info.font,
		strokeT = 0.15,
		stroke = Color3.fromRGB(40, 24, 8),
		pad = 0.02,
	})
	fpanel(F, S.u, 4.85, gw * 0.5, 0.05, 0.01, SM.gold, M.Metal, 0.26)
	local au = S.u + S.side * S.w * 0.28
	local hb, wb, a, off = 2.3, 1.5, 0.2, 1.9
	local hinge = fp(F, au, 0.5 + hb * math.cos(a), off)
	for s = -1, 1, 2 do
		local upT = (Vector3.yAxis * math.cos(a) - F.out * (s * math.sin(a))).Unit
		local center = hinge - upT * (hb / 2)
		local cf = CFrame.fromMatrix(center, s * F.u, upT)
		local board = slab(F.parent, Vector3.new(wb, hb, 0.08), cf, Color3.fromRGB(36, 40, 38), M.Slate)
		for _, e in ipairs({
			{ 0, hb / 2, wb + 0.1, 0.12 },
			{ 0, -hb / 2, wb + 0.1, 0.12 },
			{ wb / 2, 0, 0.12, hb },
			{ -wb / 2, 0, 0.12, hb },
		}) do
			slab(
				F.parent,
				Vector3.new(e[3], e[4], 0.12),
				cf * CFrame.new(e[1], e[2], 0),
				Color3.fromRGB(150, 110, 66),
				M.Wood
			)
		end
		local _, t = label(
			board,
			Enum.NormalId.Front,
			info.text
				.. "\n"
				.. (info.sub or "OPEN")
				.. "\n"
				.. pick({ "LUNCH ¥800", "本日のおすすめ", "生ビール ¥500", "TAKE OUT" }),
			SM.chalk,
			{
				lit = true,
				font = Enum.Font.PatrickHand,
				jp = "round",
				strokeT = 1,
				pad = 0.1,
			}
		)
		t.TextTransparency = 0.12
	end
end)

-- 17. 店先の立体看板（大阪の食い倒れ風）: 色を塗った FRP の大きな食べ物 / 鉄骨で壁から持ち出す / 下からの投光器 / 名前は木の板
design("sculpture", "painted FRP", "steel frame", function(S)
	local F, info = S.F, S.info
	local su = S.u + S.side * S.w * 0.24
	local v, off = S.v + 1.1, 1.7
	for s = -1, 1, 2 do
		rod(F.parent, fp(F, su + s * 0.6, v - 1.4, 0), fp(F, su + s * 0.3, v - 0.4, off - 0.6), 0.14, C.steel)
		rod(F.parent, fp(F, su + s * 0.6, v + 0.6, 0), fp(F, su + s * 0.3, v - 0.4, off - 0.6), 0.1, C.steel)
	end
	sculpt(F.parent, fcf(F, su, v, off), info.sculpt or "bowl", info)
	local pu = S.u - S.side * S.w * 0.2
	local plate = fpanel(F, pu, S.v - 0.1, math.min(S.w * 0.48, 5), 1.2, 0.22, Color3.fromRGB(150, 112, 70), M.Wood, 0)
	label(plate, Enum.NormalId.Front, info.text, C.ink, { lit = true, font = info.font, strokeT = 1, pad = 0.08 })
	for _, k in ipairs({ -0.5, 0.5 }) do
		local lamp = fpanel(F, su + k, S.v - 1.0, 0.45, 0.3, 0.4, C.steel, M.Metal, 0.1)
		downLight(lamp, Enum.NormalId.Top, 45, 6, 1.0)
	end
end, function(S)
	return S.info.sculpt ~= nil and S.w >= 5
end)

-- 18. 矢印の電球看板（50年代のアメリカ）: 鉄板を矢印の形に / 縁を流れる電球 / ペンキの文字 / 太い腕金
design("arrow", "painted steel", "brackets", function(S)
	local F, info = S.F, S.info
	local L, H = math.min(S.w * 0.62, 7), 1.3
	local paint = pick({ RED, Color3.fromRGB(240, 232, 210), Color3.fromRGB(30, 60, 120) })
	local ink = paint == RED and CREAM or (paint.R > 0.8 and RED or CREAM)
	local dir = S.side
	local off = 0.2
	fpanel(F, S.u, S.v, L, H, 0.45, paint, M.Metal, off)
	local tipU = S.u - dir * (L / 2 + 1.3)
	for s = -1, 1, 2 do
		local cf = fcf(F, S.u - dir * (L / 2 + 0.62), S.v + s * 0.5, off + 0.22) * CFrame.Angles(0, 0, dir * s * -0.68)
		slab(F.parent, Vector3.new(1.75, 0.7, 0.45), cf, paint, M.Metal)
	end
	fpanel(F, S.u + dir * (L / 2 + 0.25), S.v, 0.5, H + 0.6, 0.45, paint, M.Metal, off) -- 矢の羽
	local i = 0
	local function bulb(u: number, v: number)
		i += 1
		local b = ball(F.parent, 0.3, CFrame.new(fp(F, u, v, off + 0.5)), Color3.fromRGB(255, 222, 160), M.Neon)
		b:SetAttribute("Chase", i % 3)
	end
	for x = -L / 2 + 0.3, L / 2 - 0.2, 0.7 do
		bulb(S.u + x, S.v + H / 2 - 0.15)
		bulb(S.u + x, S.v - H / 2 + 0.15)
	end
	for k = 0, 3 do
		local t = k / 3
		bulb(S.u - dir * (L / 2 + 0.2 + t * 1.1), S.v + 0.95 * (1 - t))
		bulb(S.u - dir * (L / 2 + 0.2 + t * 1.1), S.v - 0.95 * (1 - t))
	end
	bulb(tipU + dir * 0.1, S.v)
	local shaft = textLayer(
		F,
		S.u,
		S.v,
		L * 0.86,
		H * 0.66,
		off + 0.47,
		info.text,
		ink,
		{ lit = true, font = info.font, strokeT = 1, pad = 0.02 }
	)
	light(shaft, 9, 1, Color3.fromRGB(255, 222, 160)) -- 電球の光で板と文字が見える
	for s = -1, 1, 2 do
		rod(
			F.parent,
			fp(F, S.u + s * L * 0.3, S.v + H / 2 + 0.6, 0),
			fp(F, S.u + s * L * 0.3, S.v + H / 2, off + 0.2),
			0.12,
			SM.iron
		)
	end
	addGlow(F.o + F.u * S.u, F.out, Color3.fromRGB(255, 220, 150), L * 0.6, 1)
end, function(S)
	return S.w >= 6
end)

-- 19. 切り抜きの耐候性鋼（モダンな居酒屋）: 赤さびの鉄板を壁から浮かせる / 文字の形にくり抜いて裏の光がもれる / 壁に流れるさび
design("cutout", "corten", "hidden brackets", function(S)
	local F, info = S.F, S.info
	local W, H = math.min(S.w * 0.8, 8.5), 1.9
	local off = 0.35
	local wash = fpanel(F, S.u, S.v, W + 0.6, H + 0.5, 0.02, SM.warm, M.Neon, 0.02)
	wash.Transparency = 0.8
	slab(F.parent, Vector3.new(W, H, 0.1), fcf(F, S.u, S.v, off), vary(SM.corten, 0.08), M.CorrodedMetal)
	textLayer(F, S.u, S.v, W * 0.84, H * 0.64, off + 0.06, info.text, Color3.fromRGB(255, 208, 140), {
		font = info.font,
		brightness = 2.2,
		strokeT = 1,
		pad = 0.02,
	})
	light(wash, 8, 0.7, SM.warm)
	for _ = 1, 3 do
		streak(F, S.u + rand(-0.4, 0.4) * W, S.v - H / 2, rand(1.2, 3), rand(0.2, 0.6), SM.rust, 0.5)
	end
end)

-- 20. ひさしの上に立つ文字（ダイナー）: 張り出したひさしにクロームの帯とネオンのふち / 箱文字をひさしの上に立てる / 吊り棒
design("canopy", "enamel steel", "canopy", function(S)
	local F, info = S.F, S.info
	local W = math.min(S.w + 0.2, 12)
	local depth, cv = 2.3, 7.75
	local body = pick({ Color3.fromRGB(236, 232, 222), Color3.fromRGB(150, 30, 36), Color3.fromRGB(40, 110, 120) })
	fpanel(F, S.u, cv, W, 0.6, depth, body, M.SmoothPlastic, 0).Reflectance = 0.1
	for k = -1, 1 do
		fpanel(F, S.u, cv + k * 0.18, W, 0.06, 0.04, C.polished, M.Metal, depth).Reflectance = 0.35
	end
	local acc = pick(NEON_ACCENTS)
	fpanel(F, S.u, cv - 0.33, W, 0.07, 0.07, acc, M.Neon, depth - 0.12)
	for _, k in ipairs({ -0.3, 0, 0.3 }) do
		local dl = fpanel(F, S.u + k * W, cv - 0.32, 0.3, 0.04, 0.3, SM.warm, M.Neon, depth * 0.5)
		if k == 0 then
			light(dl, 10, 0.8, SM.warm)
		end
	end
	local list = chars(info.text)
	local n = #list
	local lw = math.min(1.2, W * 0.8 / n)
	local lh = math.min(1.5, lw * 1.25 + 0.2)
	local total = lw * n
	for k, ch in ipairs(list) do
		if ch ~= " " then
			local du = total / 2 - (k - 0.5) * lw
			local dead = S.decline and chance(0.12)
			raisedText(
				F,
				S.u + du,
				cv + 0.3 + lh / 2,
				lw,
				lh,
				depth - 0.55,
				0.24,
				ch,
				dead and darker(litColor(info), 0.55) or litColor(info),
				Color3.fromRGB(60, 62, 66),
				{
					font = info.font,
					lit = dead,
					brightness = dead and 1 or 1.7,
					strokeT = 1,
					pad = 0.03,
				}
			)
		end
	end
	for s = -1, 1, 2 do
		rod(
			F.parent,
			fp(F, S.u + s * (W / 2 - 0.4), cv + 2.4, 0),
			fp(F, S.u + s * (W / 2 - 0.4), cv + 0.3, depth - 0.15),
			0.07,
			C.polished
		)
	end
	addGlow(F.o + F.u * S.u, F.out, acc, W * 0.6, 1)
end, function(S)
	return S.w >= 6 and #chars(S.info.text) <= 10
end)

-- 看板の袋：全部を1回ずつ使い切ってから混ぜ直す。前の看板と素材・取り付け方が同じものは後回し
local signRng = Random.new(8128)
local signBag: { Design } = {}
local lastDesign: Design? = nil
local designCount: { [string]: number } = {}
World.signDesignCount = designCount -- 確認用（どの看板が何回使われたか）

local function refillBag()
	signBag = table.clone(DESIGNS)
	for i = #signBag, 2, -1 do
		local j = signRng:NextInteger(1, i)
		signBag[i], signBag[j] = signBag[j], signBag[i]
	end
end

local function drawDesign(S: SignCtx): Design
	if #signBag == 0 then
		refillBag()
	end
	local function fits(d: Design, strict: boolean): boolean
		if d.ok and not d.ok(S) then
			return false
		end
		if strict and lastDesign and (d.material == lastDesign.material or d.mount == lastDesign.mount) then
			return false
		end
		return true
	end
	for _, strict in ipairs({ true, false }) do
		for i, d in ipairs(signBag) do
			if fits(d, strict) then
				table.remove(signBag, i)
				return d
			end
		end
	end
	-- 袋の残りが全部合わないときは、合うものを表全体から選ぶ
	for _, d in ipairs(DESIGNS) do
		if fits(d, false) and d ~= lastDesign then
			return d
		end
	end
	return DESIGNS[1]
end

-- 看板を付ける（u, v = 看板の帯の中心、w = 使える幅）
local function shopSign(F: Face, u: number, v: number, w: number, info: ShopSign, decline: boolean?, wall: Color3?)
	-- 看板の中の乱数は別にして、看板を変えても街の並びが変わらないようにする
	local outer = rng
	rng = signRng
	local S: SignCtx = {
		F = F,
		u = u,
		v = v,
		w = w,
		info = info,
		decline = decline == true,
		wall = wall or Color3.fromRGB(120, 116, 110),
		side = signRng:NextNumber() < 0.5 and 1 or -1,
	}
	local d = drawDesign(S)
	lastDesign = d
	designCount[d.id] = (designCount[d.id] or 0) + 1
	d.build(S)
	rng = outer
end

-- アメリカ式の縦の看板: 1文字ずつの箱が縦に並び、ふちを豆電球が流れる
local function letterBlade(
	F: Face,
	u: number,
	vBottom: number,
	word: string,
	bg: Color3,
	fg: Color3,
	font: Enum.Font,
	decline: boolean?
)
	local list = chars(word)
	local lh = 1.9
	local d = 2.6
	local h = #list * lh + 0.8
	for _, dv in ipairs({ 0.6, h - 0.6 }) do
		fpanel(F, u, vBottom + dv, 0.25, 0.25, 1.2, C.steel, M.Metal, 0)
	end
	fpanel(F, u, vBottom + h / 2, 0.7, h, d + 0.2, darker(bg, 0.7), M.Metal, 1.1)
	for k, ch in ipairs(list) do
		local v = vBottom + h - 0.4 - (k - 0.5) * lh
		local dead = decline and chance(0.15)
		local lb = deco(box(F.parent, Vector3.new(0.8, lh - 0.2, d - 0.3), fcf(F, u, v, 1.25 + d / 2), bg, M.Metal))
		for _, face in ipairs({ Enum.NormalId.Right, Enum.NormalId.Left }) do
			label(lb, face, ch, dead and darker(fg, 0.35) or fg, {
				font = font,
				lit = dead,
				brightness = dead and 1 or 1.6,
				strokeT = 1,
				pad = 0.04,
			})
		end
	end
	-- 外側のふちの豆電球
	local S = newFace(F.parent, F.o + F.u * u + F.out * (1.2 + d + 0.15), F.out, 0, h)
	for k = 0, math.floor(h / 0.7) do
		local b = deco(Instance.new("Part"))
		b.Shape = Enum.PartType.Ball
		b.Anchored = true
		b.Size = Vector3.new(0.32, 0.32, 0.32)
		b.CFrame = fcf(S, 0, vBottom + 0.3 + k * 0.7, 0)
		b.Color = Color3.fromRGB(255, 222, 160)
		b.Material = M.Neon
		b:SetAttribute("Chase", k % 3)
		b.Parent = F.parent
	end
	addGlow(F.o + F.u * u, F.out, fg, 1.8, 0.9)
end

-- 木の給水塔（ニューヨークの古いビルのような）
local function waterTower(parent: Instance, p: Vector3)
	local legs = 5
	local steel = Color3.fromRGB(52, 48, 44)
	for _, d in ipairs({
		Vector3.new(2.2, 0, 2.2),
		Vector3.new(-2.2, 0, 2.2),
		Vector3.new(2.2, 0, -2.2),
		Vector3.new(-2.2, 0, -2.2),
	}) do
		deco(
			box(
				parent,
				Vector3.new(0.35, legs, 0.35),
				CFrame.new(p + d + Vector3.new(0, legs / 2, 0)),
				steel,
				M.CorrodedMetal
			)
		)
	end
	deco(
		box(
			parent,
			Vector3.new(4.8, 0.3, 0.25),
			CFrame.new(p + Vector3.new(0, legs * 0.55, 2.2)),
			steel,
			M.CorrodedMetal
		)
	)
	deco(
		box(
			parent,
			Vector3.new(0.25, 0.3, 4.8),
			CFrame.new(p + Vector3.new(2.2, legs * 0.55, 0)),
			steel,
			M.CorrodedMetal
		)
	)
	deco(box(parent, Vector3.new(6, 0.4, 6), CFrame.new(p + Vector3.new(0, legs + 0.2, 0)), steel, M.Metal))
	local wood = vary(Color3.fromRGB(96, 74, 54), 0.12)
	local tankH = 6.5
	deco(
		cylinder(
			parent,
			tankH,
			6,
			CFrame.new(p + Vector3.new(0, legs + 0.4 + tankH / 2, 0)) * UPRIGHT,
			wood,
			M.WoodPlanks
		)
	)
	for _, y in ipairs({ 1.2, 3.2, 5.2 }) do
		deco(cylinder(parent, 0.18, 6.15, CFrame.new(p + Vector3.new(0, legs + 0.4 + y, 0)) * UPRIGHT, steel, M.Metal))
	end
	-- とんがり屋根（だんだん細くなる円柱で）
	local top = legs + 0.4 + tankH
	for i, d in ipairs({ 6.3, 4.6, 3, 1.4 }) do
		deco(
			cylinder(
				parent,
				0.55,
				d,
				CFrame.new(p + Vector3.new(0, top + (i - 0.5) * 0.55, 0)) * UPRIGHT,
				Color3.fromRGB(46, 44, 42),
				M.Metal
			)
		)
	end
	deco(
		box(
			parent,
			Vector3.new(0.12, tankH + legs, 0.12),
			CFrame.new(p + Vector3.new(3.15, (tankH + legs) / 2 + 0.4, 0)),
			steel,
			M.Metal
		)
	) -- はしご
end

-- 屋上の換気口とダクト
local function roofVents(parent: Instance, onRoof: (number, number, number) -> Vector3, n: number)
	for _ = 1, n do
		local p = onRoof(rand(-0.9, 0.9), rand(0.15, 0.9), 0)
		if chance(0.5) then
			deco(cylinder(parent, 1.6, 1, CFrame.new(p + Vector3.new(0, 0.8, 0)) * UPRIGHT, C.alu, M.Metal))
			deco(
				cylinder(
					parent,
					0.4,
					1.8,
					CFrame.new(p + Vector3.new(0, 1.8, 0)) * UPRIGHT,
					darker(C.alu, 0.7),
					M.Metal
				)
			)
		else
			deco(
				box(
					parent,
					Vector3.new(2.4, 1.6, 2.4),
					CFrame.new(p + Vector3.new(0, 0.8, 0)),
					chance(0.5) and Color3.fromRGB(124, 100, 80) or C.alu,
					chance(0.5) and M.CorrodedMetal or M.Metal
				)
			)
		end
	end
end

--------------------------------------------------------------------------------
-- 夜の雰囲気（照明）
--------------------------------------------------------------------------------
local function setupLighting()
	for _, c in ipairs(Lighting:GetChildren()) do
		if c:IsA("Atmosphere") or c:IsA("BloomEffect") or c:IsA("ColorCorrectionEffect") or c:IsA("SunRaysEffect") then
			c:Destroy()
		end
	end
	-- 「Future」だと街灯や看板の光が影を落とす。スクリプトからは変えられないことがあるので試すだけ
	-- （プレイスファイルでは最初から Future にしてあります）
	pcall(function()
		(Lighting :: any).Technology = Enum.Technology.Future
	end)
	Lighting.ClockTime = 22
	Lighting.Brightness = 1
	-- 暗い青みがかった灰色の夜（窓の暖かい光と、ネオンの赤・青・白が映える）
	Lighting.Ambient = Color3.fromRGB(30, 32, 44)
	Lighting.OutdoorAmbient = Color3.fromRGB(56, 62, 82)
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 1
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.3

	local atmo = Instance.new("Atmosphere")
	atmo.Density = 0.27 -- 濃すぎると遠くの目印のビルが見えない
	atmo.Offset = 0.08
	atmo.Color = Color3.fromRGB(70, 78, 98)
	atmo.Decay = Color3.fromRGB(38, 44, 66)
	atmo.Glare = 0
	atmo.Haze = 1.4
	atmo.Parent = Lighting

	-- 本当に明るいもの（ネオン・街灯）だけがにじむ
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.55
	bloom.Size = 22
	bloom.Threshold = 1.5
	bloom.Parent = Lighting

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Contrast = 0.14
	cc.Saturation = -0.06
	cc.TintColor = Color3.fromRGB(248, 248, 255)
	cc.Parent = Lighting
end

--------------------------------------------------------------------------------
-- 屋上
--------------------------------------------------------------------------------
type RoofOpts = {
	cap: Color3,
	tank: boolean?,
	units: number?,
	antenna: boolean?,
	billboard: boolean?,
	beacon: boolean?,
	old: boolean?,
	tower: boolean?, -- 木の給水塔
	vents: number?, -- 換気口
	penthouse: boolean?, -- 階段室
	sign: string?, -- 大きな英語の看板: "street" = 通りに向ける, "along" = 通りの先（北）から見える向き
}
local function rooftop(model: Instance, F: Face, depth: number, top: number, o: RoofOpts)
	-- ふちの立ち上がり（パラペット）
	local back = F.o - F.out * depth
	local mid = (F.o + back) / 2
	local half = F.w / 2
	for _, s in ipairs({ -1, 1 }) do
		deco(
			box(
				model,
				Vector3.new(F.w, 1.4, 0.5),
				fcf(F, 0, top + 0.7, -0.25 - (s == 1 and 0 or depth - 0.5)),
				o.cap,
				M.Concrete
			)
		)
		deco(
			box(
				model,
				Vector3.new(0.5, 1.4, depth),
				CFrame.fromMatrix(mid + F.u * (s * (half - 0.25)) + Vector3.new(0, top + 0.7, 0), F.u, Vector3.yAxis),
				o.cap,
				M.Concrete
			)
		)
	end
	local function onRoof(uFrac: number, dFrac: number, y: number): Vector3
		return F.o + F.u * (uFrac * (half - 3)) - F.out * (depth * dFrac) + Vector3.new(0, top + y, 0)
	end
	-- 給水タンク（古いビルは木の給水塔のこともある）
	if o.tank and o.old and not o.tower and chance(0.4) then
		o.tank = false
		o.tower = true
	end
	if o.tank then
		local p = onRoof(rand(-0.8, 0.8), rand(0.4, 0.7), 0)
		local tc = o.old and Color3.fromRGB(150, 145, 130) or Color3.fromRGB(190, 192, 188)
		deco(
			cylinder(
				model,
				4.4,
				4.6,
				CFrame.new(p + Vector3.new(0, 4.4, 0)) * UPRIGHT,
				tc,
				o.old and M.CorrodedMetal or M.Metal
			)
		)
		for _, d in ipairs({
			Vector3.new(1.6, 0, 1.6),
			Vector3.new(-1.6, 0, 1.6),
			Vector3.new(1.6, 0, -1.6),
			Vector3.new(-1.6, 0, -1.6),
		}) do
			deco(box(model, Vector3.new(0.3, 2.2, 0.3), CFrame.new(p + d + Vector3.new(0, 1.1, 0)), C.steel, M.Metal))
		end
	end
	-- 業務用の室外機
	for _ = 1, o.units or 0 do
		local p = onRoof(rand(-0.9, 0.9), rand(0.2, 0.9), 1)
		deco(box(model, Vector3.new(3, 2, 2.2), CFrame.new(p), Color3.fromRGB(170, 170, 164), M.Metal))
	end
	-- アンテナ
	if o.antenna then
		local p = onRoof(rand(-0.9, 0.9), rand(0.2, 0.8), 0)
		deco(cylinder(model, 6, 0.15, CFrame.new(p + Vector3.new(0, 3, 0)) * UPRIGHT, C.steel, M.Metal))
		deco(box(model, Vector3.new(2.6, 0.1, 0.1), CFrame.new(p + Vector3.new(0, 5.4, 0)), C.steel, M.Metal))
	end
	-- 屋上の広告看板（下からライトで照らす）
	if o.billboard then
		local bw, bh = math.min(F.w * 0.8, 18), 6
		local sb = deco(
			box(
				model,
				Vector3.new(bw, bh, 0.4),
				fcf(F, 0, top + 3 + bh / 2, -2.6),
				Color3.fromRGB(225, 222, 212),
				M.SmoothPlastic
			)
		)
		label(sb, Enum.NormalId.Front, pick(BILLBOARDS), Color3.fromRGB(30, 45, 110), {
			lit = true,
			bg = Color3.fromRGB(228, 226, 218),
			strokeT = 1,
			font = Enum.Font.GothamBold,
			pad = 0.12,
		})
		for _, s in ipairs({ -1, 1 }) do
			deco(box(model, Vector3.new(0.3, 3.2, 0.3), fcf(F, s * bw * 0.35, top + 1.6, -3.2), C.steel, M.Metal))
		end
		local fix = deco(box(model, Vector3.new(0.6, 0.4, 0.6), fcf(F, 0, top + 2.6, -1.2), C.steel, M.Metal))
		local sp = Instance.new("SpotLight")
		sp.Face = Enum.NormalId.Back
		sp.Angle = 75
		sp.Range = 12
		sp.Brightness = 2.2
		sp.Color = Color3.fromRGB(255, 240, 215)
		sp.Parent = fix
		if o.old and chance(0.5) then
			streak(F, rand(-0.3, 0.3) * bw, top + 3 + bh, rand(2, 5), rand(0.6, 1.6), C.rust, 0.6)
		end
	end
	-- 航空障害灯
	if o.beacon then
		neon(model, Vector3.new(0.7, 0.7, 0.7), CFrame.new(onRoof(0.9, 0.5, 2)), Color3.fromRGB(230, 40, 35))
	end
	-- 階段室（屋上の小屋）: 屋根の線がでこぼこになる
	if o.penthouse then
		local p = onRoof(rand(-0.6, 0.6), rand(0.5, 0.75), 0)
		local ph = rand(5, 8)
		local hut = deco(
			box(
				model,
				Vector3.new(rand(6, 9), ph, rand(6, 9)),
				CFrame.new(p + Vector3.new(0, ph / 2, 0)),
				o.cap,
				M.Concrete
			)
		)
		hut.CastShadow = true
	end
	if o.tower then
		waterTower(model, onRoof(rand(-0.6, 0.6), rand(0.35, 0.7), 0))
	end
	roofVents(model, onRoof, o.vents or rng:NextInteger(0, 2))
	if o.sign then
		local info = nextRoofSign()
		local dead = chance(0.2)
		if o.sign == "along" and F.out.Z == 0 then
			local sw = math.min(depth - 8, 22)
			local base = Vector3.new(F.o.X - F.out.X * (sw / 2 + 4), top, F.o.Z + F.w / 2 - 2)
			roofSignAt(
				model,
				base,
				Vector3.zAxis,
				sw,
				info[1],
				info[2],
				{ twoSided = true, dead = dead, flicker = not dead and chance(0.2) }
			)
		else
			local sw = math.min(F.w - 2, 24)
			roofSignAt(model, F.o + Vector3.new(0, top, 0) - F.out * 3, F.out, sw, info[1], info[2], { dead = dead })
		end
	end
end

--------------------------------------------------------------------------------
-- 建物の種類
--------------------------------------------------------------------------------
type BuildCtx = {
	model: Model,
	F: Face,
	height: number,
	depth: number,
	wall: Color3,
	floors: number,
}

local function floorCenters(ctx: BuildCtx): { number }
	local list = {}
	for f = 0, ctx.floors - 1 do
		table.insert(list, GROUND_FLOOR + f * FLOOR + FLOOR / 2)
	end
	return list
end

local function windowColumns(w: number, size: number, maxN: number): { number }
	local n = math.clamp(math.floor((w - 4) / (size + 2.6)), 1, maxN)
	local list = {}
	local spacing = (w - 4) / n
	for i = 1, n do
		table.insert(list, (i - (n + 1) / 2) * spacing)
	end
	return list
end

local KINDS = {}

-- 古い雑居ビル: タイル張り、縦にテナントの行灯、室外機、雨だれ
KINDS.zakkyo = {
	h = { 30, 56 },
	walls = {
		{ M.CeramicTiles, Color3.fromRGB(176, 160, 134) },
		{ M.CeramicTiles, Color3.fromRGB(128, 98, 76) },
		{ M.CeramicTiles, Color3.fromRGB(150, 150, 144) },
		{ M.CeramicTiles, Color3.fromRGB(136, 148, 138) },
		{ M.Brick, Color3.fromRGB(118, 72, 58) },
		{ M.Concrete, Color3.fromRGB(118, 116, 110) },
	},
	build = function(ctx: BuildCtx)
		local F, wall = ctx.F, ctx.wall
		local s = chance(0.5) and 1 or -1
		local sfW = F.w * 0.58
		local sfU = s * ((F.w - sfW) / 2 - 0.6)
		grime(F, 3.4, 0.9)
		if chance(0.85) then
			storefront(F, sfU, sfW, 6.8, pick(LIT_WARM):Lerp(Color3.new(1, 0.9, 0.75), 0.35), C.alu, true)
		else
			shutter(F, sfU, sfW, 6.8, Color3.fromRGB(120, 118, 110))
		end
		-- 店の看板（店ごとに形・字体・光り方が違う）
		shopSign(F, sfU, 8.6, sfW, nextShopSign(), F.o.Z < -150, wall)
		-- 細い階段の入口（上の階のテナントへ）
		local doorU = -s * (F.w / 2 - 2.4)
		fpanel(F, doorU, 3.6, 3, 7.2, 0.1, Color3.fromRGB(16, 16, 18), M.SmoothPlastic, 0)
		lightbox(
			ctx.model,
			Vector3.new(1.3, 2.2, 0.2),
			fcf(F, doorU + s * 2.0, 4.2, 0.1),
			"1F\n2F\n3F\n4F",
			Color3.fromRGB(235, 235, 228),
			Color3.fromRGB(40, 40, 40),
			{ brightness = 0.85 }
		)
		-- 上の階
		local st: WindowStyle =
			{ frame = vary(C.alu, 0.08), sill = lighter(wall, 0.15), lit = rand(0.3, 0.6), weather = 0.7, wall = wall }
		local cols = windowColumns(F.w - 4, 3.6, 3)
		for _, v in ipairs(floorCenters(ctx)) do
			for _, u in ipairs(cols) do
				local pane, lit = window(F, u - s * 1.5, v, 3.6, 3.6, st)
				if lit and chance(0.25) then
					-- 窓に貼った店の文字
					label(
						pane,
						Enum.NormalId.Front,
						pick({ "BAR", "麻雀", "スナック", "占", "ダーツ" }),
						Color3.fromRGB(250, 240, 220),
						{
							brightness = 1,
							strokeT = 1,
							font = Enum.Font.GothamBold,
						}
					)
				end
			end
			if chance(0.35) then
				acUnit(F, -s * (F.w / 2 - 2), v - 1.6, chance(0.6))
			end
		end
		-- テナントの縦看板
		if ctx.floors >= 2 then
			tenantSign(F, s * (F.w / 2 - 1.1), GROUND_FLOOR + 0.5, math.min(ctx.floors + 1, 6), 0.12)
			-- 反対側にもう1本（看板の密度。明るさは看板ごとに違う）
			if chance(0.5) then
				local t = nextTenant()
				local accent = chance(0.3) and pick(NEON_ACCENTS) or nil
				bladeSign(
					F,
					-s * (F.w / 2 - 3.6),
					GROUND_FLOOR + 1,
					rand(7, 11),
					(string.gsub(t[1], "\n", "")),
					t[2],
					t[3],
					{
						dead = t.vacant or chance(0.15),
						edge = accent,
						depth = 2,
					}
				)
			end
		end
		if chance(0.45) then
			standSign(F, sfU + rand(-0.3, 0.3) * sfW)
		end
		shopPlates(F, doorU + s * 2.0, rng:NextInteger(0, 2), 6)
		pipe(F, -s * (F.w / 2 - 0.5), 0.3, ctx.height - 0.6, 0.45, Color3.fromRGB(120, 118, 112), M.Metal)
		roofStreaks(F, ctx.height, wall, rng:NextInteger(2, 4), 10)
		if chance(0.5) then
			cracks(F, rng:NextInteger(1, 3), darker(wall, 0.6), GROUND_FLOOR, ctx.height - 2)
		end
		rooftop(ctx.model, F, ctx.depth, ctx.height, {
			cap = lighter(wall, 0.1),
			tank = chance(0.6),
			units = rng:NextInteger(0, 2),
			antenna = chance(0.5),
			billboard = chance(0.3),
			sign = chance(0.2) and "along" or nil,
			old = true,
		})
	end,
}

-- 老舗（古い食堂・飲み屋）: 色あせたモルタル、木の1階、照らされていない看板、さびたトタンのひさし
KINDS.oldshop = {
	h = { 19, 28 },
	walls = {
		{ M.Plaster, Color3.fromRGB(205, 195, 170) },
		{ M.Plaster, Color3.fromRGB(170, 180, 160) },
		{ M.Plaster, Color3.fromRGB(192, 166, 150) },
		{ M.Plaster, Color3.fromRGB(150, 160, 170) },
	},
	build = function(ctx: BuildCtx)
		local F, wall = ctx.F, ctx.wall
		-- 木の1階
		local wood = vary(Color3.fromRGB(74, 52, 36), 0.1)
		fpanel(F, 0, GROUND_FLOOR / 2, F.w, GROUND_FLOOR, 0.3, wood, M.WoodPlanks, 0)
		-- 障子ごしの明かり（引き戸）
		local dw = math.min(F.w * 0.5, 9)
		local paper = fpanel(F, 0, 3.6, dw, 6.4, 0.1, Color3.fromRGB(168, 138, 96), M.Neon, 0.3)
		light(paper, 14, 0.8, Color3.fromRGB(255, 200, 140))
		addGlow(F.o, F.out, Color3.fromRGB(168, 138, 96), dw * 0.6, 0.7)
		local n = math.floor(dw / 1.6)
		for i = 0, n do
			fpanel(F, -dw / 2 + i * dw / n, 3.6, 0.14, 6.4, 0.1, darker(wood, 0.3), M.Wood, 0.4)
		end
		fpanel(F, 0, 3.6, dw, 0.14, 0.1, darker(wood, 0.3), M.Wood, 0.4)
		-- のれん
		local noren = fpanel(
			F,
			0,
			6.2,
			dw * 0.8,
			1.6,
			0.05,
			pick({ Color3.fromRGB(28, 34, 66), Color3.fromRGB(110, 30, 28) }),
			M.Fabric,
			0.55
		)
		local name = nextOldShop()
		label(
			noren,
			Enum.NormalId.Front,
			string.split(name, " ")[1],
			Color3.fromRGB(238, 232, 220),
			{ lit = true, strokeT = 1, font = Enum.Font.Antique }
		)
		-- さびたトタンのひさし
		local aw = deco(
			box(
				ctx.model,
				Vector3.new(F.w + 0.6, 0.15, 3),
				fcf(F, 0, 8.2, 1.4) * CFrame.Angles(-0.22, 0, 0),
				Color3.fromRGB(122, 96, 72),
				M.CorrodedMetal
			)
		)
		aw.Name = "Awning"
		-- 色あせた木の看板（光らない）
		local board =
			fpanel(F, 0, GROUND_FLOOR + 1.4, F.w * 0.72, 2.4, 0.35, Color3.fromRGB(150, 122, 86), M.WoodPlanks, 0)
		label(
			board,
			Enum.NormalId.Front,
			name,
			Color3.fromRGB(120, 52, 40),
			{ lit = true, strokeT = 1, font = Enum.Font.Antique, pad = 0.1 }
		)
		-- 赤ちょうちん
		local lu = F.w / 2 - 1.4
		local lan = deco(cylinder(ctx.model, 1.5, 1.2, fcf(F, lu, 6.4, 0.9) * UPRIGHT, C.lantern, M.Neon))
		light(lan, 12, 0.9, Color3.fromRGB(255, 130, 90))
		-- 古い縦の行灯（点いたり消えたりする）
		lightbox(
			ctx.model,
			Vector3.new(0.5, 4.2, 1.6),
			fcf(F, -lu, 6.2, 1),
			pick({ "そば", "酒", "めし", "喫茶" }),
			Color3.fromRGB(232, 226, 205),
			Color3.fromRGB(150, 30, 28),
			{
				faces = { Enum.NormalId.Right, Enum.NormalId.Left },
				vertical = true,
				brightness = 0.8,
				flicker = chance(0.5),
			}
		)
		-- 上の階
		local st: WindowStyle =
			{ frame = Color3.fromRGB(92, 70, 50), sill = nil, lit = 0.55, weather = 0.9, wall = wall }
		for _, v in ipairs(floorCenters(ctx)) do
			for _, u in ipairs(windowColumns(F.w, 4, 2)) do
				window(F, u, v + 0.6, 4, 3.4, st)
			end
		end
		chips(F, rng:NextInteger(4, 8), Color3.fromRGB(150, 148, 140), GROUND_FLOOR + 1, ctx.height - 1)
		cracks(F, rng:NextInteger(2, 4), darker(wall, 0.6), GROUND_FLOOR + 2, ctx.height - 1)
		roofStreaks(F, ctx.height, wall, rng:NextInteger(3, 5), 8)
		pipe(F, F.w / 2 - 0.4, 0.3, ctx.height - 0.4, 0.35, Color3.fromRGB(110, 90, 70), M.CorrodedMetal)
		fpanel(F, F.w / 2 - 1.6, 4.5, 0.9, 1.2, 0.4, Color3.fromRGB(170, 170, 160), M.Metal, 0) -- 電気のメーター
		grime(F, 3, 1)
		rooftop(ctx.model, F, ctx.depth, ctx.height, { cap = darker(wall, 0.15), antenna = chance(0.7), old = true })
	end,
}

-- 新しいビジネスホテル: きれいなガラスと磨いた金属、汚れなし
KINDS.hotel = {
	h = { 52, 72 },
	walls = {
		{ M.Concrete, Color3.fromRGB(206, 204, 198) },
		{ M.Slate, Color3.fromRGB(58, 60, 66) },
		{ M.Marble, Color3.fromRGB(212, 208, 200) },
	},
	build = function(ctx: BuildCtx)
		local F = ctx.F
		-- 石張りの1階とロビー
		fpanel(F, 0, GROUND_FLOOR / 2, F.w, GROUND_FLOOR, 0.3, Color3.fromRGB(46, 46, 50), M.Marble, 0)
		storefront(F, 0, F.w * 0.5, 7.4, Color3.fromRGB(188, 178, 158), C.polished, false)
		fpanel(F, 0, 8.6, F.w * 0.62, 0.35, 3.2, C.polished, M.Metal, 0)
		local strip = fpanel(F, 0, 8.36, F.w * 0.5, 0.08, 0.5, Color3.fromRGB(240, 228, 205), M.Neon, 2.3)
		light(strip, 14, 1, Color3.fromRGB(255, 235, 210))
		-- ガラスのカーテンウォール
		local gh = ctx.height - GROUND_FLOOR - 2
		local gw = F.w - 1.6
		local glass = fpanel(F, 0, GROUND_FLOOR + 1 + gh / 2, gw, gh, 0.35, Color3.fromRGB(44, 58, 72), M.Glass, 0)
		glass.Transparency = 0.2
		glass.Reflectance = 0.3
		-- 中の部屋の明かり（ガラスの奥）
		local rooms = math.max(1, math.floor(gw / 4.6))
		for _, v in ipairs(floorCenters(ctx)) do
			if v < GROUND_FLOOR + gh then
				for i = 1, rooms do
					if chance(0.38) then
						fpanel(
							F,
							-gw / 2 + (i - 0.5) * gw / rooms,
							v,
							gw / rooms - 1,
							5,
							0.08,
							pick(chance(0.5) and LIT_COOL or LIT_WARM),
							M.Neon,
							0.03
						)
					end
				end
			end
			fpanel(F, 0, v - FLOOR / 2 + 0.3, gw, 0.6, 0.45, darker(C.polished, 0.45), M.Metal, 0)
		end
		for i = 0, rooms do
			fpanel(F, -gw / 2 + i * gw / rooms, GROUND_FLOOR + 1 + gh / 2, 0.25, gh, 0.55, C.polished, M.Metal, 0)
		end
		-- ホテルの名前（白い文字、控えめ）
		local name = pick(HOTEL_NAMES)
		local sign =
			fpanel(F, 0, ctx.height - 3, math.min(F.w * 0.7, 14), 2.6, 0.3, Color3.fromRGB(24, 26, 30), M.Metal, 0.4)
		label(
			sign,
			Enum.NormalId.Front,
			name,
			Color3.fromRGB(242, 240, 232),
			{ brightness = 1.15, strokeT = 1, font = Enum.Font.Gotham }
		)
		rooftop(ctx.model, F, ctx.depth, ctx.height, { cap = C.polished, units = 2, beacon = true })
	end,
}

-- 娯楽ビル（カラオケ・ゲーム・ダーツ）: ネオンはここだけ。1つのビルに1色
KINDS.fun = {
	h = { 28, 48 },
	walls = {
		{ M.Metal, Color3.fromRGB(58, 56, 64) },
		{ M.SmoothPlastic, Color3.fromRGB(46, 44, 52) },
		{ M.Concrete, Color3.fromRGB(74, 70, 76) },
	},
	build = function(ctx: BuildCtx)
		local F, wall = ctx.F, ctx.wall
		local accent = pick(NEON_ACCENTS)
		funIndex = funIndex % #FUN_NAMES + 1
		local names = FUN_NAMES[funIndex]
		storefront(F, 0, F.w * 0.7, 7, Color3.fromRGB(205, 182, 150), C.polished, true)
		-- ネオンで囲んだ横看板
		local sw = F.w * 0.78
		local sb = fpanel(F, 0, 8.9, sw, 2.4, 0.5, Color3.fromRGB(16, 16, 20), M.SmoothPlastic, 0)
		label(sb, Enum.NormalId.Front, names[2], accent, { brightness = 2.2, strokeT = 0.6, font = names[3] })
		if names[5] then
			bulbs(F, 0, 8.9, sw + 0.5, 3.1, 0.65) -- 豆電球が流れる
		else
			neonFrame(F, 0, 8.9, sw, 2.4, accent, 0.5)
		end
		if names[4] then
			iconProp(ctx.model, fcf(F, -sw / 2 + 1.4, 8.9 + 2.9, 0.8), names[4], accent) -- 看板の上の絵
		end
		addGlow(F.o, F.out, accent, sw * 0.8, 1.2)
		-- 突き出したネオンの縦看板
		local vh = math.min(ctx.height - 14, 18)
		local vu = (F.w / 2 - 1.4) * (chance(0.5) and 1 or -1)
		local vs = deco(
			box(
				ctx.model,
				Vector3.new(0.6, vh, 3.4),
				fcf(F, vu, 12 + vh / 2, 2),
				Color3.fromRGB(16, 16, 20),
				M.SmoothPlastic
			)
		)
		local funJp = JP_BY_FONT[names[3].Name] or "round"
		label(vs, Enum.NormalId.Right, names[1], accent, { vertical = true, brightness = 2.3, jp = funJp })
		label(vs, Enum.NormalId.Left, names[1], accent, { vertical = true, brightness = 2.3, jp = funJp })
		neon(ctx.model, Vector3.new(0.7, vh + 0.3, 0.2), fcf(F, vu, 12 + vh / 2, 3.75), accent)
		local glowPart = neon(ctx.model, Vector3.new(0.7, 0.2, 3.4), fcf(F, vu, 12 + vh + 0.1, 2), accent)
		light(glowPart, 20, 1.1, accent)
		addGlow(F.o + F.u * vu, F.out, accent, 2.5, 1.4)
		-- 階ごとの帯の看板（中から照らす）と目隠しの窓
		for i, v in ipairs(floorCenters(ctx)) do
			if i % 2 == 1 then
				lightbox(
					ctx.model,
					Vector3.new(F.w * 0.66, 2, 0.3),
					fcf(F, -vu * 0.15, v + 1.6, 0.15),
					pick({ "KARAOKE", "DARTS", "BILLIARDS", "カラオケ", "ダーツ", "麻雀" }),
					Color3.fromRGB(240, 238, 230),
					darker(accent, 0.3),
					{ brightness = 0.95 }
				)
			end
			for _, u in ipairs(windowColumns(F.w - 4, 4, 3)) do
				local pane = fpanel(F, u - vu * 0.15, v - 1, 4, 2.4, 0.12, Color3.fromRGB(26, 22, 30), M.Glass, 0)
				pane.Reflectance = 0.2
			end
		end
		roofStreaks(F, ctx.height, wall, rng:NextInteger(0, 2), 6)
		grime(F, 2.4, 0.5)
		rooftop(ctx.model, F, ctx.depth, ctx.height, { cap = lighter(wall, 0.1), units = 1, billboard = chance(0.6) })
	end,
}

-- 古いマンション: コンクリートのベランダ、さびた手すり、ひび、雨だれが多い
KINDS.apartment = {
	h = { 26, 44 },
	walls = {
		{ M.Concrete, Color3.fromRGB(140, 136, 128) },
		{ M.Concrete, Color3.fromRGB(158, 154, 144) },
		{ M.Plaster, Color3.fromRGB(176, 170, 156) },
	},
	build = function(ctx: BuildCtx)
		local F, wall = ctx.F, ctx.wall
		grime(F, 3, 1)
		-- 1階: 駐車場のシャッターか小さな店
		if chance(0.5) then
			shutter(F, -F.w * 0.2, F.w * 0.5, 7, Color3.fromRGB(118, 112, 100))
		else
			storefront(F, -F.w * 0.2, F.w * 0.45, 6.6, pick(LIT_WARM):Lerp(Color3.new(1, 0.9, 0.8), 0.3), C.alu, true)
			shopSign(F, -F.w * 0.2, 8.2, F.w * 0.45, nextShopSign(), true, wall)
		end
		-- 郵便受けのある入口
		fpanel(F, F.w * 0.3, 3.6, 3.4, 7.2, 0.1, Color3.fromRGB(70, 66, 60), M.Glass, 0)
		local entryLamp = fpanel(F, F.w * 0.3, 7.8, 1.2, 0.3, 0.3, Color3.fromRGB(230, 220, 190), M.Neon, 0)
		light(entryLamp, 9, 0.6, Color3.fromRGB(255, 230, 190))
		-- ベランダ
		local slab = lighter(wall, 0.08)
		local rail = chance(0.5) and Color3.fromRGB(110, 96, 84) or Color3.fromRGB(150, 152, 150)
		for _, v in ipairs(floorCenters(ctx)) do
			local base = v - FLOOR / 2
			window(F, 0, base + 4, F.w - 5, 4.6, { frame = C.alu, lit = 0.45, weather = 0, wall = wall })
			fpanel(F, 0, base + 0.3, F.w - 1, 0.6, 3, slab, M.Concrete, 0)
			local panel =
				fpanel(F, 0, base + 1.9, F.w - 1, 2.2, 0.15, Color3.fromRGB(178, 180, 176), M.SmoothPlastic, 2.85)
			panel.Transparency = 0.3
			fpanel(F, 0, base + 3.1, F.w - 1, 0.18, 0.25, rail, rail.R > 0.5 and M.Metal or M.CorrodedMetal, 2.8)
			if chance(0.5) then
				fpanel(F, rand(-0.3, 0.3) * F.w, base + 1.5, 2.2, 1.7, 0.9, Color3.fromRGB(196, 196, 188), M.Metal, 1.5)
			end
			if chance(0.35) then
				-- 干してあるタオル
				fpanel(F, rand(-0.3, 0.3) * F.w, base + 3.6, 1.4, 1.6, 0.05, pick(CURTAINS), M.Fabric, 1.9)
			end
			-- ベランダの下の雨だれ（さび）
			for _ = 1, rng:NextInteger(1, 3) do
				streak(
					F,
					rand(-0.45, 0.45) * F.w,
					base - 0.05,
					rand(1.5, 4),
					rand(0.4, 1.4),
					chance(0.5) and C.rust or darker(wall, 0.5),
					rand(0.55, 0.75)
				)
			end
		end
		cracks(F, rng:NextInteger(3, 6), darker(wall, 0.6), 2, ctx.height - 1)
		roofStreaks(F, ctx.height, wall, rng:NextInteger(3, 5), 12)
		pipe(F, -F.w / 2 + 0.5, 0.3, ctx.height - 0.5, 0.5, Color3.fromRGB(130, 126, 118), M.Metal)
		rooftop(ctx.model, F, ctx.depth, ctx.height, { cap = slab, tank = chance(0.8), antenna = true, old = true })
	end,
}

-- 事務所ビル（90年代）: 横長の窓、蛍光灯、少しだけ汚れている
KINDS.office = {
	h = { 36, 56 },
	walls = {
		{ M.Concrete, Color3.fromRGB(176, 176, 170) },
		{ M.Plaster, Color3.fromRGB(190, 190, 184) },
		{ M.Concrete, Color3.fromRGB(118, 122, 128) },
	},
	build = function(ctx: BuildCtx)
		local F, wall = ctx.F, ctx.wall
		storefront(F, 0, F.w * 0.4, 7, Color3.fromRGB(170, 176, 176), C.alu, true)
		fpanel(F, 0, 8.6, F.w * 0.5, 0.4, 2, C.alu, M.Metal, 0)
		local segs = math.max(2, math.floor((F.w - 2) / 4))
		local sw = (F.w - 2) / segs
		for _, v in ipairs(floorCenters(ctx)) do
			local lit = chance(0.4)
			for i = 1, segs do
				local u = -(F.w - 2) / 2 + (i - 0.5) * sw
				if lit and chance(0.7) then
					fpanel(F, u, v, sw, 3.2, 0.15, pick(LIT_COOL), M.Neon, 0)
				else
					local g = fpanel(F, u, v, sw, 3.2, 0.15, C.darkGlass, M.Glass, 0)
					g.Reflectance = 0.2
				end
				fpanel(F, u - sw / 2, v, 0.2, 3.4, 0.3, C.alu, M.Metal, 0)
			end
		end
		local plate = fpanel(
			F,
			0,
			ctx.height - 2.2,
			math.min(F.w * 0.6, 12),
			2,
			0.3,
			Color3.fromRGB(235, 232, 222),
			M.SmoothPlastic,
			0
		)
		label(
			plate,
			Enum.NormalId.Front,
			pick(OFFICE_NAMES),
			Color3.fromRGB(30, 40, 70),
			{ lit = true, strokeT = 1, font = Enum.Font.GothamBold }
		)
		roofStreaks(F, ctx.height, wall, rng:NextInteger(1, 3), 6)
		grime(F, 2.6, 0.6)
		rooftop(
			ctx.model,
			F,
			ctx.depth,
			ctx.height,
			{ cap = lighter(wall, 0.1), units = 2, antenna = chance(0.5), beacon = ctx.height > 50 }
		)
	end,
}

-- 古いアメリカのレンガのビル（20世紀はじめの商業ビル）:
--   石のまぐさと窓台、上の飾り軒（コーニス）、鉄の非常階段、木の給水塔、壁の消えかけた広告
local BRICK_SHOPS = {
	{ "DINER 新町", "DINER", Enum.Font.Oswald },
	{ "TAILOR 小松", "TAILOR", Enum.Font.Bodoni },
	{ "RECORDS 夜鷹", "RECORDS", Enum.Font.Bangers },
	{ "質 PAWN 大黒", "PAWN", Enum.Font.Highway },
	{ "HOTEL 白鳥", "HOTEL", Enum.Font.Garamond },
	{ "BILLIARDS 玉", "POOL", Enum.Font.Merriweather },
	{ "LIQUOR 酒の丸", "LIQUOR", Enum.Font.RobotoCondensed },
	{ "CAFE 灯台", "CAFE", Enum.Font.Fondamento },
	{ "BARBER 理容", "BARBER", Enum.Font.Sarpanch },
	{ "JAZZ BAR 青", "JAZZ", Enum.Font.GrenzeGotisch },
}
local brickIndex = 0
KINDS.brick = {
	h = { 30, 46 },
	walls = {
		{ M.Brick, Color3.fromRGB(122, 62, 48) },
		{ M.Brick, Color3.fromRGB(104, 58, 46) },
		{ M.Brick, Color3.fromRGB(138, 82, 60) },
		{ M.Brick, Color3.fromRGB(92, 66, 56) },
	},
	build = function(ctx: BuildCtx)
		local F, wall = ctx.F, ctx.wall
		local stone = vary(Color3.fromRGB(164, 154, 136), 0.08)
		local iron = pick({ Color3.fromRGB(34, 46, 40), Color3.fromRGB(30, 30, 34), Color3.fromRGB(70, 34, 30) })
		brickIndex = brickIndex % #BRICK_SHOPS + 1
		local shop = BRICK_SHOPS[brickIndex]
		local decline = F.o.Z < -150 -- 奥ほどさびれている
		-- 1階: 鉄の柱の店先と石の柱
		for _, s in ipairs({ -1, 1 }) do
			fpanel(F, s * (F.w / 2 - 0.7), GROUND_FLOOR / 2, 1.4, GROUND_FLOOR, 0.4, stone, M.Concrete, 0)
		end
		local sfW = F.w - 6
		if decline and chance(0.35) then
			boardedWindow(F, 0, 4, sfW, 6.6)
		else
			storefront(F, -1, sfW - 2, 7, pick(LIT_WARM):Lerp(Color3.new(1, 0.9, 0.75), 0.3), iron, true)
			shopPlates(F, F.w / 2 - 2.2, rng:NextInteger(1, 3))
			if chance(0.5) then
				standSign(F, F.w / 2 - 3.4)
			end
		end
		fpanel(F, 0, GROUND_FLOOR - 0.6, F.w, 1, 0.5, stone, M.Concrete, 0) -- 石の帯
		-- 店の名前（色あせた鉄の看板。点いているものもある）
		local look = {
			text = shop[1],
			bg = pick({ Color3.fromRGB(28, 30, 34), Color3.fromRGB(236, 230, 214), Color3.fromRGB(120, 30, 30) }),
			fg = pick({ Color3.fromRGB(240, 220, 160), Color3.fromRGB(230, 60, 50), Color3.fromRGB(245, 245, 240) }),
			font = shop[3],
		}
		if look.bg == look.fg then
			look.fg = C.ink
		end
		shopSign(F, 0, 8.4, sfW, look, decline, wall)
		-- 上の階: 縦長の窓がくり返し並ぶ
		local cols = windowColumns(F.w - 2, 3, 5)
		local st: WindowStyle = { frame = darker(stone, 0.6), lit = 0.32, weather = 0.8, wall = wall }
		for _, v in ipairs(floorCenters(ctx)) do
			for _, u in ipairs(cols) do
				if chance(decline and 0.18 or 0.06) then
					boardedWindow(F, u, v, 3, 4.8)
				else
					window(F, u, v, 3, 4.8, st)
				end
				fpanel(F, u, v + 2.8, 3.9, 0.7, 0.3, stone, M.Concrete, 0) -- まぐさ
				fpanel(F, u, v - 2.7, 3.8, 0.35, 0.5, stone, M.Concrete, 0) -- 窓台
			end
		end
		-- 飾り軒（コーニス）
		local top = ctx.height
		fpanel(F, 0, top - 0.7, F.w + 0.6, 1.4, 1.1, darker(stone, 0.75), M.Concrete, 0)
		fpanel(F, 0, top - 1.8, F.w, 0.5, 0.6, darker(stone, 0.85), M.Concrete, 0)
		-- 非常階段
		if ctx.floors >= 2 and chance(0.65) then
			local levels = floorCenters(ctx)
			local fw = math.min(F.w * 0.5, 10)
			fireEscape(F, (F.w / 2 - fw / 2 - 1.6) * (chance(0.5) and 1 or -1), fw, levels)
		end
		-- 1文字ずつの箱が縦に並ぶ看板（ふちを豆電球が流れる）
		if ctx.floors >= 2 then
			letterBlade(
				F,
				-(F.w / 2 - 1.8),
				GROUND_FLOOR + 1,
				shop[2],
				pick({ C.signBg, Color3.fromRGB(110, 24, 28), Color3.fromRGB(20, 40, 70) }),
				pick({ Color3.fromRGB(255, 236, 200), Color3.fromRGB(255, 70, 70), Color3.fromRGB(120, 170, 255) }),
				shop[3],
				decline
			)
		end
		roofStreaks(F, top - 2, wall, rng:NextInteger(3, 6), 14)
		cracks(F, rng:NextInteger(1, 3), darker(wall, 0.6), GROUND_FLOOR, top - 2)
		grime(F, 3.4, 1)
		pipe(F, F.w / 2 - 0.3, 0.3, top - 0.5, 0.4, Color3.fromRGB(96, 70, 56), M.CorrodedMetal)
		local signChoice = chance(0.5) and (chance(0.5) and "street" or "along") or nil
		rooftop(ctx.model, F, ctx.depth, top, {
			cap = darker(stone, 0.75),
			tower = chance(0.75),
			vents = rng:NextInteger(1, 3),
			antenna = chance(0.4),
			penthouse = chance(0.5),
			sign = signChoice,
			old = true,
		})
	end,
}

-- 古い工場・倉庫（いまは飲み屋やライブハウスが入っている）:
--   鉄枠の大きな窓、荷物の搬入口、外の配管、ペンキで書いた会社名
local INDUSTRIAL_NAMES = {
	"KANRAKU 運送 TRANSPORT",
	"新町製作所 SHINMACHI WORKS",
	"東和倉庫 TOWA STORAGE",
	"大和印刷 PRINTING",
	"丸三製氷 ICE CO.",
}
local industrialIndex = 0
KINDS.industrial = {
	h = { 22, 34 },
	walls = {
		{ M.Concrete, Color3.fromRGB(118, 114, 106) },
		{ M.Metal, Color3.fromRGB(78, 88, 84) },
		{ M.Brick, Color3.fromRGB(88, 60, 50) },
		{ M.CorrodedMetal, Color3.fromRGB(96, 90, 82) },
	},
	build = function(ctx: BuildCtx)
		local F, wall = ctx.F, ctx.wall
		industrialIndex = industrialIndex % #INDUSTRIAL_NAMES + 1
		local s = chance(0.5) and 1 or -1
		-- 搬入口（下りたシャッター）と作業灯
		local dw = math.min(10, F.w * 0.45)
		shutter(F, s * (F.w / 2 - dw / 2 - 1), dw, 8, vary(Color3.fromRGB(120, 112, 96), 0.1))
		local cage = fpanel(F, s * (F.w / 2 - dw / 2 - 1), 9.5, 0.7, 0.7, 0.6, Color3.fromRGB(255, 214, 150), M.Neon, 0)
		light(cage, 12, 0.7, Color3.fromRGB(255, 205, 140))
		-- 反対側: 中に入った店（ライブハウス・バー）か、閉めたまま
		local ow = F.w - dw - 4
		local ou = -s * (F.w / 2 - 1 - ow / 2)
		if chance(0.6) then
			storefront(F, ou, ow, 6.4, Color3.fromRGB(150, 70, 60), C.steel, true)
			local accent = pick(NEON_ACCENTS)
			local sb = fpanel(F, ou, 8.2, ow, 1.8, 0.4, C.signBg, M.Metal, 0)
			label(
				sb,
				Enum.NormalId.Front,
				pick({ "LIVE HOUSE 鉄", "WAREHOUSE 9", "BAR 倉庫", "CLUB FOUNDRY" }),
				accent,
				{
					brightness = rand(1.2, 2),
					strokeT = 0.7,
				}
			)
			addGlow(F.o + F.u * ou, F.out, accent, ow * 0.6, 0.9)
			shopPlates(F, ou + ow / 2 + 0.2, 1)
		else
			boardedWindow(F, ou, 4.2, ow, 5.6)
		end
		-- 鉄枠の大きな窓（割れたガラス・板でふさいだ所もある）
		local ww = 6
		local cols = windowColumns(F.w - 2, ww, 4)
		local frame = Color3.fromRGB(46, 50, 50)
		for _, v in ipairs(floorCenters(ctx)) do
			for _, u in ipairs(cols) do
				if chance(0.12) then
					boardedWindow(F, u, v, ww, 4.6)
				else
					local lit = chance(0.25)
					local g = fpanel(
						F,
						u,
						v,
						ww,
						4.6,
						0.12,
						lit and pick(LIT_WARM) or C.darkGlass,
						lit and M.Neon or M.Glass,
						0
					)
					if not lit then
						g.Reflectance = 0.18
					end
					fpanel(F, u, v, ww + 0.4, 4.9, 0.1, frame, M.Metal, -0.02)
					for k = -1, 1 do
						fpanel(F, u + k * ww / 4, v, 0.12, 4.6, 0.14, frame, M.Metal, 0.1)
					end
					for k = -1, 1, 2 do
						fpanel(F, u, v + k * 1.15, ww, 0.12, 0.14, frame, M.Metal, 0.1)
					end
					if chance(0.25) then -- 割れたガラス
						fpanel(
							F,
							u + rand(-2, 2),
							v + rand(-1.2, 1.2),
							1.4,
							1.1,
							0.05,
							Color3.fromRGB(8, 8, 10),
							M.SmoothPlastic,
							0.16
						)
					end
				end
				fpanel(F, u, v - 2.6, ww + 0.6, 0.3, 0.4, darker(wall, 0.8), M.Concrete, 0)
			end
		end
		-- ペンキの会社名（消えかけ）
		ghostSign(
			F,
			0,
			ctx.height - 2.2,
			F.w - 3,
			2.6,
			INDUSTRIAL_NAMES[industrialIndex],
			Color3.fromRGB(210, 204, 186),
			Color3.fromRGB(110, 40, 34)
		)
		-- 外の配管とダクト
		pipe(F, -s * (F.w / 2 - 0.6), 0.3, ctx.height - 0.4, 0.7, C.rust, M.CorrodedMetal)
		pipe(F, -s * (F.w / 2 - 1.6), 0.3, ctx.height - 0.4, 0.4, Color3.fromRGB(120, 118, 110), M.Metal)
		fpanel(F, 0, GROUND_FLOOR + 0.4, F.w * 0.7, 1, 0.9, Color3.fromRGB(130, 128, 120), M.Metal, 0)
		roofStreaks(F, ctx.height, wall, rng:NextInteger(4, 7), 14)
		grime(F, 4, 1)
		cracks(F, rng:NextInteger(2, 4), darker(wall, 0.6), 2, ctx.height - 1)
		rooftop(ctx.model, F, ctx.depth, ctx.height, {
			cap = darker(wall, 0.85),
			tower = chance(0.5),
			vents = rng:NextInteger(2, 4),
			units = rng:NextInteger(0, 1),
			sign = chance(0.4) and "street" or nil,
			old = true,
		})
	end,
}

-- 場所ごとに多い種類を変える（ゲートの近くは娯楽、奥の金星街は古い飲み屋）
local function chooseKind(z: number, prev: string?): string
	local weights
	if z > -60 then
		weights = { fun = 1.6, zakkyo = 3.2, hotel = 1.1, office = 1, oldshop = 1, brick = 1.4 }
	elseif z > -170 then
		weights = {
			zakkyo = 2.6,
			oldshop = 1.6,
			apartment = 1.2,
			hotel = 1,
			office = 1,
			fun = 1,
			brick = 2.2,
			industrial = 1.2,
		}
	else
		weights = { oldshop = 2, zakkyo = 3, fun = 1.5, apartment = 1.2, brick = 2.4, industrial = 1.6 }
	end
	local total = 0
	for k, w in pairs(weights) do
		if k ~= prev then
			total += w
		end
	end
	local r = rng:NextNumber() * total
	-- pairs の順番は決まっていないので名前の順に回す
	local keys = {}
	for k in pairs(weights) do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, k in ipairs(keys) do
		if k ~= prev then
			r -= weights[k]
			if r <= 0 then
				return k
			end
		end
	end
	return keys[1]
end

-- 横の壁（空き地や路地から見える面）: 汚れたコンクリート、配管、室外機、裏口
local function sideWall(F: Face, height: number, wall: Color3, alley: boolean)
	grime(F, alley and 4 or 3, 1)
	roofStreaks(F, height, wall, math.floor(F.w / 8), 14)
	cracks(F, rng:NextInteger(2, 5), darker(wall, 0.6), 1, height - 1)
	-- 区切りごとに何か付ける
	local slot = 7
	local n = math.floor((F.w - 2) / slot)
	local doors = 0
	for i = 1, n do
		local u = -F.w / 2 + 1 + (i - 0.5) * slot
		local r = rng:NextNumber()
		if r < 0.28 then
			pipe(
				F,
				u,
				0.3,
				height - 0.5,
				rand(0.4, 0.8),
				chance(0.5) and C.rust or Color3.fromRGB(128, 126, 120),
				chance(0.5) and M.CorrodedMetal or M.Metal
			)
		elseif r < 0.55 then
			for _ = 1, rng:NextInteger(1, 2) do
				acUnit(F, u, rand(6, math.max(7, height - 4)), chance(0.6))
			end
		elseif r < 0.75 then
			-- 鉄格子の小さな窓
			local v = rand(GROUND_FLOOR + 2, math.max(GROUND_FLOOR + 3, height - 4))
			window(F, u, v, 2.2, 2.2, { frame = C.alu, lit = 0.3, weather = 0.8, wall = wall })
			for b = -1, 1 do
				fpanel(F, u + b * 0.6, v, 0.1, 2.4, 0.1, C.steel, M.Metal, 0.3)
			end
		elseif alley and doors < 2 then
			-- 裏口と小さな明かり
			doors += 1
			fpanel(F, u, 3.5, 3, 7, 0.2, Color3.fromRGB(78, 80, 84), M.Metal, 0)
			local lamp = fpanel(F, u, 7.8, 0.8, 0.6, 0.5, Color3.fromRGB(240, 220, 170), M.Neon, 0)
			light(lamp, 12, 0.8, Color3.fromRGB(255, 215, 160))
			fpanel(F, u + 2.2, 4.8, 0.9, 1.3, 0.4, Color3.fromRGB(168, 168, 160), M.Metal, 0) -- メーター
		else
			streak(F, u, height - 0.2, rand(6, 16), rand(1, 3), darker(wall, 0.55), 0.6)
		end
	end
	-- 横に走るダクト
	if chance(0.6) then
		fpanel(F, rand(-0.1, 0.1) * F.w, rand(8, 13), F.w * 0.65, 1.3, 1.3, Color3.fromRGB(150, 152, 150), M.Metal, 0)
	end
end

--------------------------------------------------------------------------------
-- 通りの建物
--------------------------------------------------------------------------------
-- 隣より高いビルの、上にはみ出して見えている横の壁（古い広告がペンキで描いてあることが多い）
local GHOST_ADS = {
	{ "HOSHIZORA BEER\nICE COLD", Color3.fromRGB(214, 206, 184), Color3.fromRGB(150, 40, 34) },
	{ "SHINMACHI\nSAVINGS BANK", Color3.fromRGB(206, 204, 192), Color3.fromRGB(34, 56, 110) },
	{ "ROYAL TAXI\n24 HOURS", Color3.fromRGB(220, 196, 96), Color3.fromRGB(30, 30, 30) },
	{ "GOLDEN CRANE\nWHISKY", Color3.fromRGB(40, 36, 34), Color3.fromRGB(214, 190, 130) },
	{ "質 大黒屋\nPAWN & LOANS", Color3.fromRGB(214, 210, 196), Color3.fromRGB(30, 30, 30) },
	{ "KAGURA PIANOS", Color3.fromRGB(196, 186, 160), Color3.fromRGB(70, 40, 30) },
	{ "新町湯\nBATH HOUSE", Color3.fromRGB(200, 214, 210), Color3.fromRGB(30, 80, 90) },
	{ "TSUBAKI CAMERA\nフィルム・現像", Color3.fromRGB(210, 204, 186), Color3.fromRGB(150, 30, 40) },
}
local ghostIndex = 0
local function upperSide(F: Face, v0: number, v1: number, wall: Color3, kind: string, toStreet: Vector3)
	local hgt = v1 - v0
	roofStreaks(F, v1, wall, math.max(2, math.floor(F.w / 10)), math.min(12, hgt))
	cracks(F, rng:NextInteger(1, 3), darker(wall, 0.6), v0 + 1, v1 - 1)
	-- 通り側の端の位置
	local uFront = toStreet:Dot(F.u) * (F.w / 2)
	local edge = uFront > 0 and 1 or -1
	if hgt >= 9 and (kind == "brick" or kind == "industrial" or chance(0.45)) then
		ghostIndex = ghostIndex % #GHOST_ADS + 1
		local ad = GHOST_ADS[ghostIndex]
		local sw = math.min(F.w - 8, 26)
		local sh = math.min(hgt - 3, sw * 0.42)
		ghostSign(F, uFront - edge * (sw / 2 + 2.5), v0 + 1 + (hgt - 1) / 2, sw, sh, ad[1], ad[2], ad[3])
	elseif hgt >= 6 then
		-- 小さな窓とさびた配管
		for i = 1, rng:NextInteger(1, 3) do
			window(
				F,
				uFront - edge * (3 + i * 5),
				v1 - 3.5,
				2,
				2.4,
				{ frame = C.alu, lit = 0.2, weather = 0.9, wall = wall }
			)
		end
		pipe(F, uFront - edge * rand(10, 20), v0, v1 - 0.4, 0.4, C.rust, M.CorrodedMetal)
	end
end

-- 建物を1棟建てる
--   front = 正面の真ん中（地面）, out = 正面が向く方向
--   exposed = { { dir = 外向きの方向, kind = "side" | "alley" } } 隣に建物がなくて見えている横の面
type Exposed = { dir: Vector3, kind: string }
type BuildOpts = { kind: string?, prev: string?, height: number?, exposed: { Exposed }? }
local function buildAt(front: Vector3, out: Vector3, width: number, depth: number, opts: BuildOpts?)
	local o: BuildOpts = opts or {}
	local kind = o.kind or chooseKind(front.Z, o.prev)
	local spec = KINDS[kind]
	local height = o.height or rng:NextInteger(spec.h[1], spec.h[2])
	local wallDef = pick(spec.walls)
	local wall = vary(wallDef[2], 0.06)

	local model = Instance.new("Model")
	model.Name = "Building"
	model:SetAttribute("Kind", kind)
	model.Parent = map
	local F = newFace(model, front, out, width, height)
	local center = front - out * (depth / 2)
	box(
		model,
		Vector3.new(width, height, depth),
		CFrame.fromMatrix(center + Vector3.new(0, height / 2, 0), F.u, Vector3.yAxis),
		wall,
		wallDef[1]
	)
	local ctx: BuildCtx = {
		model = model,
		F = F,
		height = height,
		depth = depth,
		wall = wall,
		floors = math.max(0, math.floor((height - GROUND_FLOOR - 1) / FLOOR)),
	}
	spec.build(ctx)
	for _, e in ipairs(o.exposed or {}) do
		local SF = newFace(model, center + e.dir * (width / 2), e.dir, depth, height)
		sideWall(SF, height, wall, e.kind == "alley")
	end
	return { model = model, kind = kind, height = height, wall = wall }
end

-- 建物を一列に並べる（幅も高さもばらばら。隣より高いビルの横の壁も作る）
type LineOpts = { firstExposed: string?, lastExposed: string?, firstKind: string?, minW: number?, maxW: number? }
local function buildLine(start: Vector3, along: Vector3, length: number, out: Vector3, depth: number, opts: LineOpts?)
	local o: LineOpts = opts or {}
	local t = 0
	local prev
	while t < length - 0.5 do
		local w = rng:NextInteger(o.minW or 14, o.maxW or 24)
		if t + w > length - 8 then
			w = length - t
		end
		local first = t == 0
		local last = t + w >= length - 0.5
		local exposed = {}
		if first and o.firstExposed then
			table.insert(exposed, { dir = -along, kind = o.firstExposed })
		end
		if last and o.lastExposed then
			table.insert(exposed, { dir = along, kind = o.lastExposed })
		end
		local cur = buildAt(start + along * (t + w / 2), out, w, depth, {
			prev = prev and prev.kind,
			exposed = exposed,
			kind = first and o.firstKind or nil,
		})
		if prev and math.abs(cur.height - prev.height) > 6 then
			local taller = cur.height > prev.height and cur or prev
			local dir = taller == cur and -along or along
			local SF = newFace(taller.model, start + along * t - out * (depth / 2), dir, depth, taller.height)
			upperSide(SF, math.min(cur.height, prev.height), taller.height, taller.wall, taller.kind, out)
		end
		prev = cur
		t += w
	end
end

-- 大通りの両側: side = -1 は西側（正面は +X 向き）, 1 は東側（正面は -X 向き）
local function buildRow(side, zStart, zEnd, northExposed: string?, southExposed: string?, firstKind: string?)
	local backX = side == -1 and WEST_BACK or EAST_BACK
	buildLine(
		Vector3.new(side * FRONT, 0, zStart),
		Vector3.new(0, 0, -1),
		zStart - zEnd,
		Vector3.new(-side, 0, 0),
		math.abs(backX - side * FRONT),
		{ firstExposed = northExposed, lastExposed = southExposed, firstKind = firstKind }
	)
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
	elseif kind == "oden" then
		-- 仕切りのある四角い鍋
		deco(box(m, Vector3.new(2.8, 0.6, 1.2), L(-0.6, 3.5, 0.3), Color3.fromRGB(170, 170, 176), Enum.Material.Metal))
		for i = 0, 3 do
			deco(box(m, Vector3.new(0.5, 0.1, 0.9), L(-1.6 + i * 0.68, 3.82, 0.3), Color3.fromRGB(196, 150, 90)))
		end
	elseif kind == "takoyaki" then
		-- 丸い穴の並んだ鉄板（たこ焼き）
		deco(box(m, Vector3.new(2.6, 0.3, 1.1), L(1, 3.35, 0.3), C.ink, Enum.Material.Metal))
		for ix = 0, 3 do
			for iz = 0, 1 do
				local ball = deco(
					box(
						m,
						Vector3.new(0.42, 0.42, 0.42),
						L(0.1 + ix * 0.6, 3.62, 0.05 + iz * 0.5),
						Color3.fromRGB(190, 120, 50)
					)
				)
				ball.Shape = Enum.PartType.Ball
			end
		end
		neon(m, Vector3.new(2.4, 0.06, 0.9), L(1, 3.2, 0.3), Color3.fromRGB(255, 110, 30))
	else
		deco(box(m, Vector3.new(2.4, 0.4, 0.8), L(1.2, 3.4, 0.3), C.ink, Enum.Material.Metal))
		neon(m, Vector3.new(2.2, 0.08, 0.6), L(1.2, 3.62, 0.3), Color3.fromRGB(255, 110, 30))
	end
	return m, counter
end

--------------------------------------------------------------------------------
-- 縄張りの旗（のぼり）
--------------------------------------------------------------------------------
-- 確認用：20種類の看板を同じ店名・同じ色で横に並べる（ゲームでは使わない。dev-tools の描画で使う）
function World.buildSignGallery(origin: Vector3, info: ShopSign?)
	local folder = Instance.new("Folder")
	folder.Name = "SignGallery"
	folder.Parent = workspace
	local shop = info or SHOP_SIGNS[3]
	local outer = rng
	rng = signRng
	for i, d in ipairs(DESIGNS) do
		local x = origin.X + (i - 1) * 17
		local wall = Color3.fromRGB(128, 118, 106)
		box(folder, Vector3.new(15, 15, 1), CFrame.new(x, 7.5, origin.Z - 0.5), wall, M.Brick)
		box(folder, Vector3.new(17, 0.5, 8), CFrame.new(x, 0.25, origin.Z + 4), Color3.fromRGB(96, 96, 98), M.Concrete)
		local F = newFace(folder, Vector3.new(x, 0, origin.Z), Vector3.new(0, 0, 1), 15, 15)
		storefront(F, 0, 8, 6.8, Color3.fromRGB(255, 226, 180), C.alu, false)
		local S: SignCtx = { F = F, u = 0, v = 8.6, w = 8, info = shop, decline = false, wall = wall, side = 1 }
		d.build(S)
		local tag = fpanel(F, 0, 12.8, 5, 0.9, 0.05, Color3.fromRGB(20, 20, 20), M.SmoothPlastic, 0)
		label(tag, Enum.NormalId.Front, i .. ". " .. d.id, Color3.new(1, 1, 1), { brightness = 1.4, strokeT = 1 })
	end
	rng = outer
	return folder
end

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
		wall = Color3.fromRGB(96, 70, 48), -- 古い長屋の板壁
		wallMat = Enum.Material.WoodPlanks,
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
		wall = Color3.fromRGB(38, 38, 44), -- 新しくて黒い石張り
		wallMat = Enum.Material.Slate,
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
		-- 窓（出世するほど新しくてきれいなビルになる）
		local F = newFace(m, origin.Position, origin.LookVector, W, T)
		local clean = level >= 4
		local st: WindowStyle = {
			frame = clean and C.polished or C.alu,
			sill = (not clean) and lighter(spec.wall, 0.15) or nil,
			lit = 0.7,
			weather = clean and 0 or 0.6,
			wall = spec.wall,
		}
		local y = H + 4
		while y < T - 2 do
			for _, u in ipairs({ -W * 0.3, -W * 0.05 }) do
				window(F, u, y, 4, 3.6, st)
			end
			if not clean and chance(0.5) then
				acUnit(F, W * 0.12, y - 1.2, true)
			end
			y += 8
		end
		if not clean then
			roofStreaks(F, T, spec.wall, 3, 10)
			cracks(F, 2, darker(spec.wall, 0.6), H, T - 1)
			pipe(F, -W / 2 + 0.6, H, T - 0.5, 0.45, Color3.fromRGB(120, 118, 112), M.Metal)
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
	else
		-- 長屋の瓦屋根
		box(m, Vector3.new(W + 2, 0.6, D + 2), L(0, H + 0.3, D / 2), Color3.fromRGB(62, 60, 64), M.ClayRoofTiles)
		box(m, Vector3.new(W + 2, 1.2, 2), L(0, H + 1.2, D / 2), Color3.fromRGB(48, 46, 50), M.ClayRoofTiles)
		-- 古い板壁の汚れ
		local F = newFace(m, origin.Position, origin.LookVector, W, H)
		streak(F, -W * 0.3, H - 0.2, 3, 1.4, C.grime, 0.65)
		streak(F, W * 0.35, H - 0.2, 4, 1, C.grime, 0.7)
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
	-- 持ち主のいない土地はコインパーキング（白線・輪止め・精算機・P の看板）
	local white = Color3.fromRGB(226, 226, 220)
	for i = -2, 2 do
		local ln = deco(box(m, Vector3.new(0.25, 0.04, 11), L(i * 6.4, 0.22, 9.5), white, Enum.Material.Concrete))
		ln.Transparency = 0.15
	end
	deco(box(m, Vector3.new(25.6, 0.04, 0.25), L(0, 0.22, 15), white, Enum.Material.Concrete))
	for i = -2, 1 do
		deco(box(m, Vector3.new(2.2, 0.3, 0.5), L(i * 6.4 + 3.2, 0.35, 13.8), Color3.fromRGB(230, 200, 40)))
	end
	-- 精算機
	box(m, Vector3.new(1.2, 3.4, 0.9), L(-14, 1.9, 4), Color3.fromRGB(210, 214, 220), Enum.Material.Metal, "PayMachine")
	neon(m, Vector3.new(0.8, 0.6, 0.05), L(-14, 2.9, 3.53), Color3.fromRGB(120, 220, 140))
	-- P の看板（夜でも見える）
	deco(box(m, Vector3.new(0.3, 7, 0.3), L(14, 3.5, 1), C.steel, Enum.Material.Metal))
	local pSign =
		box(m, Vector3.new(2.6, 2.6, 0.3), L(14, 7.8, 1), Color3.fromRGB(30, 80, 180), Enum.Material.SmoothPlastic)
	deco(pSign)
	label(
		pSign,
		Enum.NormalId.Front,
		"P",
		Color3.new(1, 1, 1),
		{ lit = true, strokeT = 1, font = Enum.Font.GothamBlack }
	)
	label(
		pSign,
		Enum.NormalId.Back,
		"P",
		Color3.new(1, 1, 1),
		{ lit = true, strokeT = 1, font = Enum.Font.GothamBlack }
	)
	light(pSign, 12, 0.8, Color3.fromRGB(150, 190, 255))
	-- 小さな「事務所用地」の立て札（新しく来た組がここに入る）
	for _, s in ipairs({ -1, 1 }) do
		deco(box(m, Vector3.new(0.2, 3, 0.2), L(s * 1.6, 1.5, 1), C.darkWood, Enum.Material.Wood))
	end
	local board = deco(box(m, Vector3.new(3.8, 1.8, 0.15), L(0, 2.6, 1), C.cream, Enum.Material.SmoothPlastic))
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
				Color3.fromRGB(78, 86, 100)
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
			Color3.fromRGB(96, 116, 130)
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
	-- 遅くまで明かりの点いている階（ところどころ）
	for y = 30, 200, 14 do
		if chance(0.55) then
			local w = rand(8, 22)
			neon(
				lm,
				Vector3.new(w, 2.2, 0.3),
				CFrame.new(kpos + Vector3.new(rand(-18 + w / 2, 18 - w / 2), y, 17.2)),
				pick(LIT_COOL)
			)
		end
	end
	local ks = deco(box(lm, Vector3.new(8, 40, 0.8), CFrame.new(kpos + Vector3.new(-14, 150, 17.6)), C.signBg))
	label(
		ks,
		Enum.NormalId.Back,
		"歓楽町タワー",
		Color3.fromRGB(240, 238, 230),
		{ vertical = true, brightness = 1.3 }
	)
end

--------------------------------------------------------------------------------
-- 金星街: 広場の西側の、小さなバーが並ぶ古い2階建ての飲み屋の長屋
--------------------------------------------------------------------------------
local BARS = { "BAR 灯", "スナック 蘭", "酒場 夜鷹", "BAR 黒猫", "のみや 千鳥" }
local function buildKinseigai(frontX: number, zN: number, zS: number)
	local wall = Color3.fromRGB(92, 80, 70)
	local m = Instance.new("Model")
	m.Name = "Kinseigai"
	m.Parent = map
	local depth = frontX - WEST_BACK
	local len = zN - zS
	local H = 24
	box(m, Vector3.new(depth, H, len), CFrame.new((frontX + WEST_BACK) / 2, H / 2, (zN + zS) / 2), wall, M.Concrete)
	local F = newFace(m, Vector3.new(frontX, 0, (zN + zS) / 2), Vector3.new(1, 0, 0), len, H)
	grime(F, 3.5, 1)
	roofStreaks(F, H, wall, 7, 12)
	cracks(F, 5, darker(wall, 0.6), 2, H - 2)
	local step = (len - 4) / #BARS
	for i = 1, #BARS do
		local u = -len / 2 + 2 + (i - 0.5) * step
		local wood = vary(Color3.fromRGB(66, 44, 30), 0.12)
		fpanel(F, u, 3.4, 2.8, 6.8, 0.25, wood, M.WoodPlanks, 0)
		fpanel(F, u + 0.9, 3.4, 0.5, 1.6, 0.1, Color3.fromRGB(150, 120, 80), M.Neon, 0.25) -- 小窓の明かり
		lightbox(
			m,
			Vector3.new(3.2, 1.3, 0.35),
			fcf(F, u, 7.6, 0.2),
			BARS[i],
			pick({ Color3.fromRGB(240, 232, 210), Color3.fromRGB(30, 26, 30), Color3.fromRGB(170, 40, 50) }),
			pick({ Color3.fromRGB(160, 30, 40), Color3.fromRGB(240, 200, 120) }),
			{ brightness = rand(0.6, 1), flicker = i == 4 }
		)
		if i % 2 == 1 then
			local lan = deco(cylinder(m, 1.3, 1.05, fcf(F, u - 1.9, 6.4, 0.7) * UPRIGHT, C.lantern, M.Neon))
			if i ~= 3 then
				light(lan, 12, 0.9, Color3.fromRGB(255, 130, 90))
			end
		end
		-- 2階の小さな店の窓
		window(F, u, 13, 3, 2.6, { frame = Color3.fromRGB(90, 70, 52), lit = 0.7, weather = 0.9, wall = wall })
		addGlow(F.o + F.u * u, F.out, Color3.fromRGB(200, 110, 70), 2.4, 0.7)
	end
	-- 「金星街」の看板（ここだけネオンで縁取り）
	local ku = len / 2 - 2.6
	local kin = deco(box(m, Vector3.new(3.4, 12, 0.6), fcf(F, ku, 16, 0.5), C.signBg))
	label(kin, Enum.NormalId.Front, "金星街", Color3.fromRGB(255, 212, 90), { vertical = true, brightness = 2.2 })
	neonFrame(F, ku, 16, 3.4, 12, Color3.fromRGB(255, 190, 70), 0.6)
	addGlow(F.o + F.u * ku, F.out, Color3.fromRGB(255, 190, 70), 3, 1.2)
	-- 電線
	for _, y in ipairs({ 18.5, 19.4 }) do
		fpanel(F, 0, y, len, 0.08, 0.08, C.ink, M.SmoothPlastic, 2.5)
	end
	rooftop(m, F, depth, H, { cap = darker(wall, 0.85), tank = true, units = 2, vents = 2, old = true })
end

--------------------------------------------------------------------------------
-- 路地の小物（電柱・電線・ゴミ袋・ビールケース）
--------------------------------------------------------------------------------
local function wireSeg(a: Vector3, b: Vector3)
	local len = (b - a).Magnitude
	deco(cylinder(map, len, 0.08, CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0), C.ink))
end
local function wire(a: Vector3, b: Vector3, sag: number)
	local mid = (a + b) / 2 - Vector3.new(0, sag, 0)
	wireSeg(a, mid)
	wireSeg(mid, b)
end

local function trashPile(pos: Vector3)
	for _ = 1, rng:NextInteger(2, 4) do
		local d = rand(1.3, 1.9)
		local b = deco(Instance.new("Part"))
		b.Shape = Enum.PartType.Ball
		b.Anchored = true
		b.Size = Vector3.new(d, d, d)
		b.CFrame = CFrame.new(pos + Vector3.new(rand(-1.2, 1.2), d * 0.4, rand(-0.6, 0.6)))
		b.Color = pick({ Color3.fromRGB(34, 38, 52), Color3.fromRGB(50, 52, 60), Color3.fromRGB(180, 182, 176) })
		b.Material = M.SmoothPlastic
		b.Reflectance = 0.08
		b.Parent = map
	end
end

local function crates(pos: Vector3)
	local col = pick({ Color3.fromRGB(196, 160, 40), Color3.fromRGB(170, 40, 36), Color3.fromRGB(40, 80, 150) })
	for i = 0, rng:NextInteger(1, 3) do
		box(
			map,
			Vector3.new(1.6, 1.1, 1.2),
			CFrame.new(pos + Vector3.new(0, 0.55 + i * 1.1, 0)) * CFrame.Angles(0, rand(-0.1, 0.1), 0),
			col,
			M.Plastic
		)
	end
	deco(
		box(
			map,
			Vector3.new(1.4, 1.2, 1.4),
			CFrame.new(pos + Vector3.new(1.9, 0.6, 0)) * CFrame.Angles(0, 0.3, 0),
			Color3.fromRGB(150, 118, 80),
			M.Cardboard
		)
	)
end

local function buildAlleyClutter()
	local north = ALLEY_Z + ALLEY_HALF - 0.7
	local south = ALLEY_Z - ALLEY_HALF + 0.7
	local poles = {}
	for _, x in ipairs({ 32, 68 }) do
		local base = Vector3.new(x, 0, north)
		box(
			map,
			Vector3.new(20, 0.9, 0.9),
			CFrame.new(base + Vector3.new(0, 10, 0)) * UPRIGHT,
			Color3.fromRGB(150, 148, 140),
			M.Concrete
		).Shape =
			Enum.PartType.Cylinder
		deco(box(map, Vector3.new(3.2, 0.3, 0.3), CFrame.new(base + Vector3.new(0, 18.2, 0)), C.steel, M.Metal))
		deco(
			cylinder(
				map,
				1.8,
				1.2,
				CFrame.new(base + Vector3.new(0.8, 15.4, 0)) * UPRIGHT,
				Color3.fromRGB(120, 124, 120),
				M.Metal
			)
		) -- 変圧器
		local sign = deco(
			box(map, Vector3.new(0.9, 3, 0.1), CFrame.new(base + Vector3.new(0, 7, -0.5)), Color3.fromRGB(30, 60, 140))
		)
		label(
			sign,
			Enum.NormalId.Front,
			"歓楽町二丁目",
			Color3.new(1, 1, 1),
			{ lit = true, vertical = true, strokeT = 1, font = Enum.Font.GothamBold }
		)
		table.insert(poles, base)
	end
	for _, y in ipairs({ 18, 17.4, 16.8 }) do
		wire(poles[1] + Vector3.new(-1.4, y, 0), poles[2] + Vector3.new(-1.4, y, 0), 1.2)
		wire(Vector3.new(FRONT + 0.5, y + 1, north), poles[1] + Vector3.new(1.4, y, 0), 0.8)
	end
	-- 路地を横切る線
	for _, x in ipairs({ 28, 46, 60, 76 }) do
		wire(Vector3.new(x, rand(14, 17), north + 0.6), Vector3.new(x + rand(-3, 3), rand(13, 16), south - 0.6), 1)
	end
	trashPile(Vector3.new(26, 0.3, south + 0.6))
	trashPile(Vector3.new(58, 0.3, north - 0.5))
	trashPile(Vector3.new(72, 0.3, south + 0.6))
	crates(Vector3.new(40, 0.3, south + 0.4))
	crates(Vector3.new(64, 0.3, north - 0.3))
end

--------------------------------------------------------------------------------
-- 道の細かいところ（縁石・点字ブロック・マンホール・自販機・水たまりと映り込み）
--------------------------------------------------------------------------------
local function groundY(x: number, z: number): number
	if z > 0 then
		return 0.22
	elseif math.abs(x) >= ROAD and math.abs(x) <= FRONT then
		return 0.52
	elseif x > FRONT and z < ALLEY_Z + ALLEY_HALF and z > ALLEY_Z - ALLEY_HALF then
		return 0.32
	end
	return 0.03
end

local function vendingMachine(pos: Vector3, out: Vector3)
	local F = newFace(map, pos, out, 2.6, 6)
	local body = pick({ Color3.fromRGB(230, 230, 226), Color3.fromRGB(170, 30, 36), Color3.fromRGB(36, 70, 140) })
	box(map, Vector3.new(2.6, 6, 2.2), fcf(F, 0, 3, 1.1), body, M.Metal, "VendingMachine")
	local panel = lightbox(
		map,
		Vector3.new(2.1, 2.9, 0.1),
		fcf(F, 0, 4.1, 2.25),
		"▮ ▮ ▮ ▮\n▮ ▮ ▮ ▮\n▮ ▮ ▮ ▮",
		Color3.fromRGB(236, 240, 242),
		pick({ Color3.fromRGB(40, 110, 190), Color3.fromRGB(200, 60, 50), Color3.fromRGB(60, 150, 80) }),
		{ brightness = 1.05, pad = 0.12 }
	)
	light(panel, 10, 0.7, Color3.fromRGB(225, 238, 255))
	fpanel(F, 0, 1.4, 2.1, 0.9, 0.1, Color3.fromRGB(26, 26, 28), M.SmoothPlastic, 2.2)
	addGlow(pos, out, Color3.fromRGB(200, 215, 230), 2, 0.9)
end

local function buildStreetDressing()
	-- 縁石と排水のふた
	for _, sx in ipairs({ -1, 1 }) do
		deco(box(map, Vector3.new(0.5, 0.58, 220), CFrame.new(sx * (ROAD + 0.25), 0.29, -110), C.curb, M.Concrete))
		for z = -6, SOUTH_END + 4, -16 do
			deco(
				box(
					map,
					Vector3.new(0.9, 0.06, 1.8),
					CFrame.new(sx * (ROAD - 0.6), 0.03, z),
					Color3.fromRGB(40, 40, 42),
					M.DiamondPlate
				)
			)
		end
		-- 点字ブロック（少し色あせた黄色）
		local tb = deco(
			box(
				map,
				Vector3.new(0.7, 0.04, 212),
				CFrame.new(sx * (FRONT - 1.6), 0.52, -112),
				Color3.fromRGB(196, 168, 62),
				M.Plastic
			)
		)
		tb.Transparency = 0.12
	end
	-- マンホール
	for _, p in ipairs({ { -3, -26 }, { 3, -70 }, { -2.5, -118 }, { 3.5, -160 }, { -3, -196 } }) do
		deco(
			cylinder(map, 0.06, 2.4, CFrame.new(p[1], 0.03, p[2]) * UPRIGHT, Color3.fromRGB(64, 62, 58), M.DiamondPlate)
		)
	end
	-- 自販機（光の点として大事）
	vendingMachine(Vector3.new(FRONT, 0.5, -96), Vector3.new(-1, 0, 0))
	vendingMachine(Vector3.new(-FRONT, 0.5, -114), Vector3.new(1, 0, 0))
	vendingMachine(Vector3.new(40, 0.3, ALLEY_Z + ALLEY_HALF), Vector3.new(0, 0, -1))
	-- 水たまり（雨上がり）
	local function puddle(x: number, z: number, sx: number, sz: number)
		local p = deco(
			box(
				map,
				Vector3.new(sx, 0.04, sz),
				CFrame.new(x, groundY(x, z), z) * CFrame.Angles(0, rand(-0.4, 0.4), 0),
				C.puddle,
				M.SmoothPlastic
			)
		)
		p.Reflectance = 0.2
		p.Transparency = 0.35
		p.Name = "Puddle"
	end
	for _ = 1, 16 do
		puddle(rand(-ROAD + 1, ROAD - 1), rand(SOUTH_END + 6, -8), rand(1.5, 4.5), rand(1.5, 5))
	end
	for _ = 1, 8 do
		local sx = chance(0.5) and 1 or -1
		puddle(sx * rand(ROAD + 1.5, FRONT - 1), rand(SOUTH_END + 6, -8), rand(1.5, 3.5), rand(2, 5))
	end
	for _ = 1, 4 do
		puddle(rand(24, 84), rand(ALLEY_Z - 4, ALLEY_Z + 4), rand(1.5, 4), rand(1.5, 3))
	end
	-- 濡れた地面に映る看板や店の光（外側は広く薄く、内側は狭く少し濃く）
	for _, g in ipairs(glowSpots) do
		local len = rand(3.5, 6) * math.clamp(g.strength, 0.5, 1.5)
		local w = math.clamp(g.width * 0.5, 0.8, 6)
		local c = g.pos + g.out * (len / 2 + 0.4)
		local y = groundY(c.X, c.Z)
		-- 3枚重ねてふちをぼかす（本当の映り込みは Future ライティングの水たまりの反射に任せる）
		for i, k in ipairs({ { 1, 1, 0.965 }, { 0.7, 0.75, 0.955 }, { 0.4, 0.5, 0.945 } }) do
			local at = Vector3.new(c.X, y + 0.02 + i * 0.005, c.Z)
			local p = neon(map, Vector3.new(w * k[1], 0.03, len * k[2]), CFrame.lookAt(at, at + g.out), g.color)
			p.Transparency = k[3]
			p.Name = "Reflection"
		end
	end
	table.clear(glowSpots)
end

--------------------------------------------------------------------------------
-- 大通りの電柱と電線（通りの上に線が重なって見える）と道路標識
--------------------------------------------------------------------------------
local function roadSign(pos: Vector3, out: Vector3, kind: string)
	local cf = CFrame.lookAt(pos, pos + out) * CFrame.Angles(0, math.pi / 2, 0) -- 円柱の軸を out の向きに
	if kind == "noParking" then
		deco(cylinder(map, 0.1, 2.2, cf, Color3.fromRGB(190, 40, 40), M.Metal))
		deco(cylinder(map, 0.14, 1.7, cf, Color3.fromRGB(40, 80, 170), M.Metal))
		deco(
			box(
				map,
				Vector3.new(0.16, 0.24, 1.9),
				CFrame.lookAt(pos, pos + out) * CFrame.Angles(0, 0, math.pi / 4),
				Color3.fromRGB(190, 40, 40),
				M.Metal
			)
		)
	else
		deco(cylinder(map, 0.1, 2.2, cf, Color3.fromRGB(190, 40, 40), M.Metal))
		local face = deco(cylinder(map, 0.14, 1.75, cf, Color3.fromRGB(230, 230, 226), M.Metal))
		local plate = deco(box(map, Vector3.new(1.2, 1.2, 0.05), CFrame.lookAt(pos + out * 0.1, pos + out * 2), C.ink))
		plate.Transparency = 1
		label(
			plate,
			Enum.NormalId.Front,
			"30",
			Color3.fromRGB(40, 70, 160),
			{ lit = true, strokeT = 1, font = Enum.Font.GothamBold }
		)
		face.Name = "SpeedSign"
	end
end

local function utilityPole(base: Vector3, sx: number, opts: { transformer: boolean?, sign: string?, road: string? })
	local col = Color3.fromRGB(150, 148, 140)
	local pole = cylinder(map, 20, 0.9, CFrame.new(base + Vector3.new(0, 10, 0)) * UPRIGHT, col, M.Concrete)
	pole.Name = "UtilityPole"
	-- 腕木
	for _, y in ipairs({ 17.4, 18.6 }) do
		deco(box(map, Vector3.new(0.3, 0.3, 3.6), CFrame.new(base + Vector3.new(0, y, 0)), C.steel, M.Metal))
	end
	if opts.transformer then
		deco(
			cylinder(
				map,
				2,
				1.3,
				CFrame.new(base + Vector3.new(-sx * 0.9, 14.6, 0)) * UPRIGHT,
				Color3.fromRGB(120, 124, 120),
				M.Metal
			)
		)
	end
	-- 汚れ（下のほうが黒い）
	local g = deco(cylinder(map, 3, 0.94, CFrame.new(base + Vector3.new(0, 1.5, 0)) * UPRIGHT, C.grime, M.Concrete))
	g.Transparency = 0.55
	if opts.sign then
		local plate = deco(
			box(
				map,
				Vector3.new(0.1, 3, 0.9),
				CFrame.new(base + Vector3.new(-sx * 0.5, 7, 0)),
				Color3.fromRGB(30, 60, 140)
			)
		)
		label(plate, sx > 0 and Enum.NormalId.Left or Enum.NormalId.Right, opts.sign, Color3.new(1, 1, 1), {
			lit = true,
			vertical = true,
			strokeT = 1,
			font = Enum.Font.GothamBold,
		})
	end
	if opts.road then
		roadSign(base + Vector3.new(-sx * 0.6, 9.5, 0), Vector3.new(0, 0, 1), opts.road)
	end
	return base
end

local function trashBin(pos: Vector3)
	local b =
		cylinder(map, 2.2, 1.6, CFrame.new(pos + Vector3.new(0, 1.1, 0)) * UPRIGHT, Color3.fromRGB(70, 90, 80), M.Metal)
	b.Name = "TrashBin"
	deco(
		cylinder(
			map,
			0.2,
			1.7,
			CFrame.new(pos + Vector3.new(0, 2.25, 0)) * UPRIGHT,
			Color3.fromRGB(40, 50, 46),
			M.Metal
		)
	)
end

local function buildStreetPoles()
	local x = ROAD + 0.8
	local west, east = {}, {}
	local plan = {
		{ -1, -16, { sign = "歓楽町一丁目", road = "noParking" } },
		{ -1, -62, { transformer = true } },
		{ -1, -110, { sign = "歓楽町一丁目" } },
		{ -1, -140, { transformer = true, road = "speed" } },
		{ -1, -174, {} },
		{ -1, -212, { transformer = true, sign = "歓楽町二丁目" } },
		{ 1, -40, { transformer = true } },
		{ 1, -68, { road = "speed" } },
		{ 1, -116, { transformer = true, sign = "歓楽町一丁目" } },
		{ 1, -154, {} },
		{ 1, -196, { transformer = true, road = "noParking" } },
	}
	for _, p in ipairs(plan) do
		local base = utilityPole(Vector3.new(p[1] * x, 0.5, p[2]), p[1], p[3])
		table.insert(p[1] < 0 and west or east, base)
	end
	-- 歩道に沿った線（3本、たるんでいる）
	for _, list in ipairs({ west, east }) do
		for i = 1, #list - 1 do
			for k, y in ipairs({ 18.6, 18.6, 17.4 }) do
				local dz = (k - 2) * 1.2
				wire(list[i] + Vector3.new(0, y, dz), list[i + 1] + Vector3.new(0, y, dz), 1 + k * 0.3)
			end
		end
	end
	-- 通りを横切る線（ななめにも渡る）
	for i = 1, math.min(#west, #east) do
		wire(west[i] + Vector3.new(0, 18, 0), east[i] + Vector3.new(0, 17.4, 0), 1.4)
		if i % 2 == 0 then
			wire(east[i] + Vector3.new(0, 16.8, 0), west[i] + Vector3.new(0, 16.4, 0), 1.8)
		end
	end
	-- ビルの壁へ引き込む線
	for _, list in ipairs({ west, east }) do
		for i, b in ipairs(list) do
			if i % 2 == 1 then
				local sx = b.X > 0 and 1 or -1
				wire(b + Vector3.new(0, 17.4, 0), Vector3.new(sx * FRONT, 15, b.Z + rand(-6, 6)), 0.8)
			end
		end
	end
	trashBin(Vector3.new(FRONT - 1.2, 0.5, -92))
	trashBin(Vector3.new(-FRONT + 1.2, 0.5, -118))
	trashBin(Vector3.new(-FRONT + 1.2, 0.5, -170))
end

--------------------------------------------------------------------------------
-- 南の広場（シネマビルの前の、人が集まる石畳の広場）
--------------------------------------------------------------------------------
local function buildCinema()
	local m = Instance.new("Model")
	m.Name = "CinemaTower"
	m.Parent = map
	local W, D, H = PLAZA_LM_W, SOUTH_BACK_D, 118
	local front = Vector3.new(PLAZA_LM_X, 0, PLAZA_S)
	local out = Vector3.new(0, 0, 1)
	local F = newFace(m, front, out, W, H)
	local wall = Color3.fromRGB(150, 146, 138)
	box(
		m,
		Vector3.new(W, H, D),
		CFrame.fromMatrix(front - out * (D / 2) + Vector3.new(0, H / 2, 0), F.u, Vector3.yAxis),
		wall,
		M.Concrete
	)
	-- 下の3階: 店とシネマの入口（基壇）
	local podium = 26
	-- 基壇の横の帯（色の違う石）
	for _, y in ipairs({ 9.6, podium - 0.4 }) do
		fpanel(F, 0, y, W, 0.8, 0.5, Color3.fromRGB(96, 92, 88), M.Concrete, 0)
	end
	storefront(F, -W * 0.3, 10, 7.4, Color3.fromRGB(205, 184, 150), C.polished, true)
	storefront(F, 0, 12, 8, Color3.fromRGB(225, 210, 186), C.polished, true)
	storefront(F, W * 0.3, 10, 7.4, Color3.fromRGB(196, 176, 146), C.polished, true)
	-- ひさしの照明
	fpanel(F, 0, 9.2, W - 4, 0.5, 3.4, Color3.fromRGB(46, 46, 50), M.Metal, 0)
	local strip = fpanel(F, 0, 8.9, W - 6, 0.1, 0.4, Color3.fromRGB(245, 236, 220), M.Neon, 3)
	light(strip, 22, 1.2, Color3.fromRGB(255, 240, 220))
	-- 下の階に重なる店の看板（大きさも明るさもばらばら）
	local podSigns = {
		{ "CINEMA 1-6 映画館", Color3.fromRGB(20, 20, 26), Color3.fromRGB(245, 240, 230), 1.1 },
		{ "GAME CENTER", Color3.fromRGB(200, 30, 40), Color3.fromRGB(250, 250, 250), 1 },
		{ "BOWLING 3F", Color3.fromRGB(30, 60, 150), Color3.fromRGB(245, 245, 245), 0.8 },
		{ "喫茶 銀幕", Color3.fromRGB(236, 230, 214), Color3.fromRGB(110, 40, 30), 0.7 },
	}
	for i, sgn in ipairs(podSigns) do
		local u = (i % 2 == 0 and 1 or -1) * rand(4, W / 2 - 9)
		lightbox(m, Vector3.new(rand(10, 14), 2.2, 0.4), fcf(F, u, 10.5 + i * 3.6, 0.45), sgn[1], sgn[2], sgn[3], {
			brightness = sgn[4],
			dead = i == 4,
		})
	end
	bladeSign(F, -(W / 2 - 2), 11, 14, "歓楽座", C.signBg, Color3.fromRGB(255, 60, 60), {
		edge = Color3.fromRGB(255, 52, 60),
		brightness = 1.6,
		depth = 3.4,
	})
	-- 上の階: 縦の柱と横の窓の帯（夜はところどころだけ明るい）
	local cols = math.floor(W / 6)
	for i = 0, cols do
		fpanel(F, -W / 2 + i * W / cols, (podium + H) / 2, 1, H - podium, 0.6, darker(wall, 0.8), M.Concrete, 0)
	end
	local v = podium + 4
	while v < H - 6 do
		for i = 1, cols do
			local u = -W / 2 + (i - 0.5) * W / cols
			local lit = chance(0.13)
			local g = fpanel(
				F,
				u,
				v,
				W / cols - 1.4,
				3.6,
				0.1,
				lit and pick(chance(0.5) and LIT_COOL or LIT_WARM) or C.darkGlass,
				lit and M.Neon or M.Glass,
				0.05
			)
			if not lit then
				g.Reflectance = 0.22
			end
		end
		fpanel(F, 0, v - 2.6, W, 0.5, 0.35, lighter(wall, 0.05), M.Concrete, 0)
		v += 8
	end
	roofStreaks(F, H, wall, 10, 26)
	cracks(F, 6, darker(wall, 0.6), podium, H - 2)
	grime(F, 4, 1)
	-- 屋上の大きな看板（広場と大通りから見える）
	roofSignAt(m, front + Vector3.new(0, H, -4), out, W - 4, "KANRAKU-ZA CINEMA", Color3.fromRGB(240, 244, 255), {
		height = 11,
	})
	local up = Instance.new("SpotLight")
	up.Face = Enum.NormalId.Top
	up.Angle = 60
	up.Range = 30
	up.Brightness = 1.2
	up.Color = Color3.fromRGB(200, 210, 240)
	up.Parent = fpanel(F, 0, H - 1, 1, 0.5, 1, C.steel, M.Metal, 2)
	neon(
		m,
		Vector3.new(0.9, 0.9, 0.9),
		CFrame.new(front + Vector3.new(W / 2 - 2, H + 15, -D / 2)),
		Color3.fromRGB(230, 40, 35)
	)
	neon(
		m,
		Vector3.new(0.9, 0.9, 0.9),
		CFrame.new(front + Vector3.new(-W / 2 + 2, H + 15, -D / 2)),
		Color3.fromRGB(230, 40, 35)
	)
	addGlow(front, out, Color3.fromRGB(240, 228, 210), 16, 1.2)
	return m
end

local function bench(pos: Vector3, yaw: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	local seat =
		box(map, Vector3.new(5, 0.3, 1.5), cf * CFrame.new(0, 1.5, 0), Color3.fromRGB(110, 78, 52), M.Wood, "Bench")
	seat.Name = "Bench"
	deco(box(map, Vector3.new(5, 1.2, 0.25), cf * CFrame.new(0, 2.4, 0.7), Color3.fromRGB(110, 78, 52), M.Wood))
	for _, x in ipairs({ -2.1, 2.1 }) do
		deco(box(map, Vector3.new(0.25, 1.5, 1.4), cf * CFrame.new(x, 0.75, 0), Color3.fromRGB(44, 44, 46), M.Metal))
	end
end

local function tree(pos: Vector3)
	deco(
		cylinder(
			map,
			1.3,
			6,
			CFrame.new(pos + Vector3.new(0, 0.65, 0)) * UPRIGHT,
			Color3.fromRGB(118, 114, 108),
			M.Concrete
		)
	)
	deco(
		cylinder(
			map,
			0.2,
			5.4,
			CFrame.new(pos + Vector3.new(0, 1.35, 0)) * UPRIGHT,
			Color3.fromRGB(44, 36, 30),
			M.Ground
		)
	)
	cylinder(map, 8, 0.8, CFrame.new(pos + Vector3.new(0, 5, 0)) * UPRIGHT, Color3.fromRGB(62, 50, 40), M.Wood).Name =
		"TreeTrunk"
	for i, d in ipairs({ 6, 4.6 }) do
		local b = deco(Instance.new("Part"))
		b.Shape = Enum.PartType.Ball
		b.Anchored = true
		b.Size = Vector3.new(d, d, d)
		b.CFrame = CFrame.new(pos + Vector3.new(rand(-0.8, 0.8), 8.5 + i * 1.6, rand(-0.8, 0.8)))
		b.Color = vary(Color3.fromRGB(52, 76, 50), 0.15)
		b.Material = M.Grass
		b.CastShadow = true
		b.Parent = map
	end
end

local function buildPlaza()
	local w = PLAZA_E - PLAZA_W
	local d = PLAZA_N - PLAZA_S
	local cx, cz = (PLAZA_E + PLAZA_W) / 2, (PLAZA_N + PLAZA_S) / 2
	box(map, Vector3.new(w, 0.3, d), CFrame.new(cx, 0.15, cz), Color3.fromRGB(104, 100, 96), M.Slate, "SouthPlaza")
	-- 石の目地（タイル）
	for x = PLAZA_W + 8, PLAZA_E - 1, 8 do
		deco(box(map, Vector3.new(0.18, 0.04, d), CFrame.new(x, 0.31, cz), Color3.fromRGB(70, 68, 66), M.Concrete))
	end
	for z = PLAZA_S + 8, PLAZA_N - 1, 8 do
		deco(box(map, Vector3.new(w, 0.04, 0.18), CFrame.new(cx, 0.31, z), Color3.fromRGB(70, 68, 66), M.Concrete))
	end
	-- 広場の明るい街灯（白い光）
	for _, p in ipairs({
		Vector3.new(-26, 0.3, -232),
		Vector3.new(-26, 0.3, -264),
		Vector3.new(42, 0.3, -232),
		Vector3.new(42, 0.3, -264),
		Vector3.new(8, 0.3, -248),
	}) do
		box(map, Vector3.new(0.5, 14, 0.5), CFrame.new(p + Vector3.new(0, 7, 0)), Color3.fromRGB(60, 62, 66), M.Metal)
		local head = neon(
			map,
			Vector3.new(1.6, 0.5, 1.6),
			CFrame.new(p + Vector3.new(0, 14.2, 0)),
			Color3.fromRGB(232, 236, 240)
		)
		light(head, 34, 1.05, Color3.fromRGB(220, 228, 240), true)
	end
	-- 木とベンチ
	for _, p in ipairs({
		Vector3.new(-18, 0.3, -238),
		Vector3.new(-18, 0.3, -260),
		Vector3.new(34, 0.3, -238),
		Vector3.new(34, 0.3, -260),
	}) do
		tree(p)
		bench(p + Vector3.new(0, 0, 5), 0)
		bench(p + Vector3.new(0, 0, -5), math.pi)
	end
	-- 車止めのポール（大通りから広場に入る所）
	for x = -6, 6, 3 do
		deco(cylinder(map, 2.4, 0.5, CFrame.new(x, 1.5, PLAZA_N - 2) * UPRIGHT, Color3.fromRGB(150, 150, 146), M.Metal))
	end
	trashBin(Vector3.new(-10, 0.3, -246))
	trashBin(Vector3.new(26, 0.3, -250))
	vendingMachine(Vector3.new(PLAZA_W, 0.3, -262), Vector3.new(1, 0, 0))
	vendingMachine(Vector3.new(PLAZA_W, 0.3, -266), Vector3.new(1, 0, 0))

	-- 広場をかこむ建物
	buildKinseigai(PLAZA_W, PLAZA_N, PLAZA_N - 30)
	buildLine(
		Vector3.new(PLAZA_W, 0, PLAZA_N - 30),
		Vector3.new(0, 0, -1),
		PLAZA_N - 30 - PLAZA_S,
		Vector3.new(1, 0, 0),
		PLAZA_W - WEST_BACK,
		{ minW = 12, maxW = 16 }
	)
	buildLine(
		Vector3.new(PLAZA_E, 0, PLAZA_N),
		Vector3.new(0, 0, -1),
		PLAZA_N - PLAZA_S,
		Vector3.new(-1, 0, 0),
		EAST_BACK - PLAZA_E,
		{ minW = 16, maxW = 22 }
	)
	local lmW = PLAZA_LM_X - PLAZA_LM_W / 2
	local lmE = PLAZA_LM_X + PLAZA_LM_W / 2
	buildLine(
		Vector3.new(WEST_BACK, 0, PLAZA_S),
		Vector3.new(1, 0, 0),
		lmW - WEST_BACK,
		Vector3.new(0, 0, 1),
		SOUTH_BACK_D
	)
	buildLine(Vector3.new(lmE, 0, PLAZA_S), Vector3.new(1, 0, 0), EAST_BACK - lmE, Vector3.new(0, 0, 1), SOUTH_BACK_D)
	buildCinema()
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
			Vector3.new(FRONT - ROAD, 0.5, 220),
			CFrame.new(s * (FRONT + ROAD) / 2, 0.25, -110),
			C.sidewalk,
			Enum.Material.Pavement,
			"Sidewalk"
		)
	end
	box(map, Vector3.new(140, 0.2, 92), CFrame.new(0, 0.1, 46), C.plaza, Enum.Material.Pavement, "StationPlaza")
	box(
		map,
		Vector3.new(EAST_BACK - FRONT, 0.3, ALLEY_HALF * 2),
		CFrame.new((EAST_BACK + FRONT) / 2, 0.15, ALLEY_Z),
		Color3.fromRGB(70, 60, 55),
		Enum.Material.Cobblestone,
		"AlleyFloor"
	)

	-- 道路の線・横断歩道
	for z = -8, SOUTH_END + 6, -10 do
		-- すり減ってところどころ薄い
		local ln = deco(box(map, Vector3.new(0.35, 0.05, rand(3.6, 5)), CFrame.new(0, 0.025, z), C.line, M.Concrete))
		ln.Transparency = rand(0.1, 0.45)
	end
	for x = -ROAD + 1.25, ROAD - 1.2, 2.5 do
		local zebra = deco(box(map, Vector3.new(1.2, 0.05, 5), CFrame.new(x, 0.025, -4), C.line, M.Concrete))
		zebra.Transparency = rand(0.05, 0.3)
	end

	-- 街灯
	local lampZ = { west = { -18, -54, -84, -120, -184, -204 }, east = { -18, -54, -90, -126, -162, -212 } }
	for side, list in pairs(lampZ) do
		local sx = side == "west" and -1 or 1
		for _, z in ipairs(list) do
			box(
				map,
				Vector3.new(0.4, 11, 0.4),
				CFrame.new(sx * (ROAD + 1), 6, z),
				Color3.fromRGB(30, 30, 34),
				Enum.Material.Metal
			)
			deco(
				box(
					map,
					Vector3.new(3, 0.3, 0.3),
					CFrame.new(sx * (ROAD - 0.4), 11.4, z),
					Color3.fromRGB(30, 30, 34),
					Enum.Material.Metal
				)
			)
			local head = neon(
				map,
				Vector3.new(1.6, 0.35, 0.8),
				CFrame.new(sx * (ROAD - 1.6), 11.2, z),
				Color3.fromRGB(255, 214, 150)
			)
			light(head, 24, 1.3, Color3.fromRGB(255, 214, 150), true)
		end
	end

	-- 歓楽町一番街のゲート
	for _, sx in ipairs({ -1, 1 }) do
		box(
			map,
			Vector3.new(1.6, 22, 1.6),
			CFrame.new(sx * (FRONT - 1.5), 11, 0),
			Color3.fromRGB(30, 30, 34),
			Enum.Material.Metal
		)
		neon(map, Vector3.new(1.8, 1, 1.8), CFrame.new(sx * (FRONT - 1.5), 22.4, 0), Color3.fromRGB(255, 210, 120))
	end
	local gate = box(
		map,
		Vector3.new(FRONT * 2 + 2, 4.6, 1.4),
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
		neon(map, Vector3.new(FRONT * 2 + 2.6, 0.35, 1.6), CFrame.new(0, y, 0), Color3.fromRGB(255, 210, 120))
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
	-- 改札の奥の明かり（蛍光灯）
	local concourse = neon(map, Vector3.new(90, 5, 0.3), CFrame.new(0, 3.5, 80.9), Color3.fromRGB(150, 160, 170))
	light(concourse, 22, 0.9, Color3.fromRGB(220, 232, 245))
	deco(box(map, Vector3.new(96, 0.5, 4), CFrame.new(0, 7, 79), C.polished, M.Metal)) -- ひさし
	local stSign = deco(box(map, Vector3.new(30, 5, 0.6), CFrame.new(0, 17, 80.6), C.signBg))
	label(stSign, Enum.NormalId.Front, "新町駅", Color3.fromRGB(250, 250, 255), { brightness = 2.2 })
	local stEn = deco(box(map, Vector3.new(24, 1.6, 0.4), CFrame.new(0, 13.4, 80.6), C.signBg))
	label(stEn, Enum.NormalId.Front, "SHINMACHI STATION", Color3.fromRGB(210, 230, 255), { brightness = 2 })
	deco(box(map, Vector3.new(110, 0.8, 0.8), CFrame.new(0, 23.6, 80.8), Color3.fromRGB(120, 122, 126), M.Metal))
	do
		local SF = newFace(map, Vector3.new(0, 0, 81), Vector3.new(0, 0, -1), 110, 24)
		roofStreaks(SF, 23.2, Color3.fromRGB(72, 72, 80), 6, 8)
	end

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
	for x = -10, 50, 5 do
		neon(map, Vector3.new(3.4, 1.6, 5.2), CFrame.new(x, 18.8, 30), Color3.fromRGB(112, 112, 100))
	end
	deco(box(map, Vector3.new(70, 0.5, 5.3), CFrame.new(20, 17.2, 30), Color3.fromRGB(40, 120, 70), M.Metal)) -- 帯の色
	-- ガード下の蛍光灯（くぐる所だけ明るい）
	for _, x in ipairs({ -12, 0, 12 }) do
		local tube = neon(map, Vector3.new(0.4, 0.2, 8), CFrame.new(x, 11.85, 30), Color3.fromRGB(205, 215, 210))
		light(tube, 16, 1, Color3.fromRGB(220, 235, 230))
	end
	do
		local GF = newFace(map, Vector3.new(0, 0, 24), Vector3.new(0, 0, -1), 150, 15)
		roofStreaks(GF, 15, Color3.fromRGB(46, 44, 42), 10, 4)
	end
	-- 駅前広場の街灯
	for _, p in ipairs({
		Vector3.new(-20, 0, 62),
		Vector3.new(20, 0, 62),
		Vector3.new(-42, 0, 44),
		Vector3.new(42, 0, 44),
		Vector3.new(-20, 0, 12),
		Vector3.new(20, 0, 12),
	}) do
		box(map, Vector3.new(0.5, 13, 0.5), CFrame.new(p + Vector3.new(0, 6.5, 0)), Color3.fromRGB(70, 72, 76), M.Metal)
		local head = neon(
			map,
			Vector3.new(1.4, 0.5, 1.4),
			CFrame.new(p + Vector3.new(0, 13.2, 0)),
			Color3.fromRGB(235, 238, 232)
		)
		light(head, 30, 1.1, Color3.fromRGB(225, 232, 240), true)
	end

	-- 広場の両側の大きな建物
	-- 百貨店（新しい: 石とガラスと磨いた金属）
	box(map, Vector3.new(18, 40, 80), CFrame.new(-54, 20, 40), Color3.fromRGB(196, 192, 184), M.Marble)
	do
		local DF = newFace(map, Vector3.new(-45, 0, 40), Vector3.new(1, 0, 0), 80, 40)
		for _, z in ipairs({ -28, -12, 12, 28 }) do
			storefront(DF, z, 12, 7, Color3.fromRGB(200, 186, 160), C.polished, z == 12)
		end
		local gl = fpanel(DF, 0, 26, 76, 24, 0.35, Color3.fromRGB(40, 52, 64), M.Glass, 0)
		gl.Reflectance = 0.3
		for u = -36, 36, 6 do
			fpanel(DF, u, 26, 0.3, 24, 0.55, C.polished, M.Metal, 0)
		end
		local dept = lightbox(
			map,
			Vector3.new(30, 5, 0.5),
			fcf(DF, 10, 32, 0.6),
			"百貨店",
			Color3.fromRGB(245, 242, 236),
			Color3.fromRGB(150, 30, 40),
			{ brightness = 1 }
		)
		dept.Name = "DeptSign"
	end
	-- 大きな画面のあるビル（少し古い）
	box(map, Vector3.new(51, 34, 80), CFrame.new(70.5, 17, 40), Color3.fromRGB(110, 108, 104), M.Concrete)
	do
		local EF = newFace(map, Vector3.new(45, 0, 40), Vector3.new(-1, 0, 0), 80, 34)
		for _, z in ipairs({ -26, -8 }) do
			storefront(EF, z, 12, 7, Color3.fromRGB(190, 170, 140), C.alu, z == -8)
		end
		local st: WindowStyle = {
			frame = C.alu,
			sill = Color3.fromRGB(130, 128, 122),
			lit = 0.4,
			weather = 0.6,
			wall = Color3.fromRGB(110, 108, 104),
		}
		for v = 14, 30, 8 do
			for u = -36, -14, 7 do
				window(EF, u, v, 4, 3.6, st)
			end
		end
		roofStreaks(EF, 34, Color3.fromRGB(110, 108, 104), 6, 12)
		grime(EF, 3, 1)
		-- 街頭ビジョン（中から光る画面。ネオン管ではない）
		local screen = fpanel(EF, 5, 22, 24, 12, 0.6, Color3.fromRGB(12, 12, 16), M.SmoothPlastic, 0.2)
		label(
			screen,
			Enum.NormalId.Front,
			"歓楽町へようこそ\nWELCOME TO KANRAKU-CHO",
			Color3.fromRGB(245, 245, 240),
			{
				bg = Color3.fromRGB(26, 40, 70),
				brightness = 1.3,
				strokeT = 1,
			}
		)
		fpanel(EF, 5, 22, 25, 13, 0.4, Color3.fromRGB(34, 34, 38), M.Metal, 0)
		addGlow(EF.o + EF.u * 5, EF.out, Color3.fromRGB(60, 90, 150), 10, 0.8)
	end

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
	-- （端の建物は、空き地や路地から見える横の面にも汚れや配管を付ける）
	-- 建物の列は事務所の土地のあいだに建てる
	buildRow(-1, 0, -20, "side", "side")
	buildRow(-1, -52, -72, "side", "side")
	buildRow(-1, -104, -124, "side", "side")
	buildRow(-1, -156, -176, "side", "side")
	buildRow(-1, -208, SOUTH_END, "side", "side")
	-- 通りの建物（東側）
	buildRow(1, 0, -20, "side", "side", "hotel") -- 駅側の入口は新しいホテル（古い街との対比）
	buildRow(1, -84, ALLEY_Z + ALLEY_HALF, "side", "alley")
	buildRow(1, ALLEY_Z - ALLEY_HALF, -130, "alley", nil)
	buildRow(1, -150, -172, nil, "side")
	buildRow(1, -208, SOUTH_END, "side", "side")

	-- 通りの突き当たりの広場（金星街・シネマビル）
	buildPlaza()

	-- 見えない外壁
	local walls = {
		{ Vector3.new(2, 200, 404), Vector3.new(WEST_BACK - 1, 100, -106) },
		{ Vector3.new(2, 200, 404), Vector3.new(EAST_BACK + 1, 100, -106) },
		{ Vector3.new(162, 200, 2), Vector3.new(16.5, 100, 94) },
		{ Vector3.new(162, 200, 2), Vector3.new(16.5, 100, PLAZA_S - SOUTH_BACK_D - 1) },
	}
	for _, w in ipairs(walls) do
		local p = box(map, w[1], CFrame.new(w[2]), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, "Boundary")
		p.Transparency = 1
		p.CanQuery = false
		p.CastShadow = false
	end

	----------------------------------------------------------------------------
	-- 事務所の土地（西に4つ・東に2つ）
	----------------------------------------------------------------------------
	local plots = {}
	for i, spec in ipairs(PLOT_SPECS) do
		local side, zc = spec.side, spec.zc
		local backX = side == -1 and WEST_BACK or EAST_BACK
		box(
			map,
			Vector3.new(math.abs(backX - side * FRONT), 0.2, LOT_HALF * 2),
			CFrame.new((backX + side * FRONT) / 2, 0.1, zc),
			C.lot,
			Enum.Material.Concrete,
			"Lot" .. i
		)
		local xs = { side * FRONT, backX }
		plots[i] = {
			index = i,
			side = side,
			origin = CFrame.new(side * (FRONT + 6), 0, zc) * CFrame.Angles(0, side * math.pi / 2, 0),
			lotMin = Vector3.new(math.min(xs[1], xs[2]), -10, zc - LOT_HALF),
			lotMax = Vector3.new(math.max(xs[1], xs[2]), 100, zc + LOT_HALF),
			streetPoint = Vector3.new(side * 3, 0, zc),
			family = Config.FAMILIES[i],
		}
	end

	----------------------------------------------------------------------------
	-- 黒鉄組の本部（東側）
	----------------------------------------------------------------------------
	box(
		map,
		Vector3.new(EAST_BACK - FRONT, 0.2, 36),
		CFrame.new((EAST_BACK + FRONT) / 2, 0.1, -190),
		C.lot,
		Enum.Material.Concrete,
		"RivalLot"
	)
	box(map, Vector3.new(44, 40, 36), CFrame.new(73, 20, -190), Color3.fromRGB(34, 34, 40), Enum.Material.Concrete)
	local rival = {
		origin = CFrame.new(FRONT + 6, 0, -190) * CFrame.Angles(0, math.pi / 2, 0),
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
	-- 地元の店：事務所の前の歩道に2軒ずつ。その事務所の組しか縄張りにできない
	for i, spec in ipairs(PLOT_SPECS) do
		local side, zc = spec.side, spec.zc
		local facing = CFrame.Angles(0, side * math.pi / 2, 0) -- 客側 = 通り
		for k, pair in ipairs({ { -10, "TakoyakiStall", "takoyaki" }, { 10, "YakisobaStall", "yakitori" } }) do
			addStall(
				"home" .. i .. (k == 1 and "a" or "b"),
				pair[2],
				CFrame.new(side * (FRONT - 2.2), 0.5, zc + pair[1]) * facing,
				pair[3]
			)
			shops[#shops].home = i
		end
	end
	-- ここから下は激戦区（歓楽町の真ん中・懐かし横丁のまわり。宣戦布告して奪い合う）
	-- 東の歩道の屋台ラーメン（路地と居酒屋のあいだ。客側 = 通り = -X）
	addStall("ramen1", "RamenStall", CFrame.new(FRONT - 2.2, 0.5, -123) * CFrame.Angles(0, math.pi / 2, 0), "ramen")
	-- 東の歩道の焼き鳥（居酒屋の南）
	addStall(
		"yakitori",
		"YakitoriStall",
		CFrame.new(FRONT - 2.2, 0.5, -161) * CFrame.Angles(0, math.pi / 2, 0),
		"yakitori"
	)
	-- 路地の屋台ラーメン（客側 = 路地の真ん中 = +Z）
	addStall("ramen2", "RamenStall", CFrame.new(50, 0.3, ALLEY_Z - 3.6) * CFrame.Angles(0, math.pi, 0), "ramen")
	-- 南の広場（金星街）のおでん（西のすみ。客側 = 広場の真ん中 = +X）
	addStall("oden", "OdenStall", CFrame.new(-28, 0.3, -249) * CFrame.Angles(0, -math.pi / 2, 0), "oden")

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
		label(noren, Enum.NormalId.Left, "居酒屋", Color3.new(1, 1, 1), { brightness = 1.2, jp = "mincho" })
		local big = deco(box(m, Vector3.new(0.6, 4, 16), CFrame.new(FRONT - 0.3, 10.5, -140), C.signBg))
		label(
			big,
			Enum.NormalId.Left,
			"居酒屋 赤ちょうちん",
			Color3.fromRGB(255, 90, 70),
			{ brightness = 2.2, jp = "round" }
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
		-- 古い木造の汚れ
		local IF = newFace(m, Vector3.new(FRONT, 0, -140), Vector3.new(-1, 0, 0), 20, 26)
		roofStreaks(IF, 26, Color3.fromRGB(86, 58, 40), 4, 10)
		grime(IF, 3, 1)
		addGlow(Vector3.new(FRONT, 0, -140), Vector3.new(-1, 0, 0), Color3.fromRGB(220, 90, 60), 8, 1)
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

	----------------------------------------------------------------------------
	-- 仲介屋の机（駅前広場の西のすみ。街の「依頼」を受ける所）
	----------------------------------------------------------------------------
	local brokerCF = CFrame.new(-27, 0.3, 9) * CFrame.Angles(0, -math.pi / 2, 0) -- 通り（+X）の方を向く
	do
		local m = Instance.new("Model")
		m.Name = "BrokerDesk"
		m.Parent = map
		local function L(x, y, z)
			return brokerCF * CFrame.new(x, y, z)
		end
		box(m, Vector3.new(4.2, 2.6, 1.8), L(0, 1.3, -2.4), C.darkWood, Enum.Material.Wood, "BrokerTable")
		deco(box(m, Vector3.new(4.4, 0.15, 2), L(0, 2.65, -2.4), Color3.fromRGB(90, 30, 30), Enum.Material.Fabric))
		-- 立て看板
		for _, x in ipairs({ -3.4, -1.6 }) do
			deco(box(m, Vector3.new(0.2, 5, 0.2), L(x, 2.5, -1.2), C.darkWood, Enum.Material.Wood))
		end
		local board =
			deco(box(m, Vector3.new(2.2, 3.2, 0.15), L(-2.5, 3.6, -1.3), C.cream, Enum.Material.SmoothPlastic))
		label(board, Enum.NormalId.Front, "よろず\n仕事\nJOBS", C.ink, { lit = true, strokeT = 1 })
		label(board, Enum.NormalId.Back, "よろず\n仕事\nJOBS", C.ink, { lit = true, strokeT = 1 })
		local lan = deco(cylinder(m, 1.4, 1.1, L(1.8, 3.4, -2.4) * UPRIGHT, C.lantern, Enum.Material.Neon))
		light(lan, 14, 1.2, Color3.fromRGB(255, 150, 90))
	end

	-- 依頼で行く場所（歩道・路地・南の広場。事務所の土地の前と店の前は避ける）
	local jobSpots = {
		Vector3.new(-10, 0.5, -62),
		Vector3.new(-10, 0.5, -114),
		Vector3.new(-10, 0.5, -166),
		Vector3.new(-10, 0.5, -214),
		Vector3.new(10, 0.5, -10),
		Vector3.new(10, 0.5, -94),
		Vector3.new(10, 0.5, -142),
		Vector3.new(10, 0.5, -214),
		Vector3.new(28, 0.3, ALLEY_Z),
		Vector3.new(62, 0.3, ALLEY_Z),
		Vector3.new(-14, 0.3, -232),
		Vector3.new(30, 0.3, -246),
		Vector3.new(2, 0.3, -262),
	}

	buildLandmarks()
	buildAlleyClutter()
	buildStreetPoles()
	buildStreetDressing()

	return {
		map = map,
		plots = plots,
		rival = rival,
		shops = shops,
		stationSpawn = stationSpawn,
		raidSpawn = Vector3.new(0, 0, SOUTH_END + 6),
		antique = { promptPart = antiqueCounter, labelPart = antiqueLabel },
		merchantCF = CFrame.new(82, 0.3, ALLEY_Z + 3) * CFrame.Angles(0, math.pi / 2, 0),
		brokerCF = brokerCF,
		jobSpots = jobSpots,
	}
end

return World
