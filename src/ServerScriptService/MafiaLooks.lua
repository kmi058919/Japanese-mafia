--[[
	MafiaLooks — NPC の服装（チンピラ・組員・兄貴分・組長・突撃班・子分）

	Roblox のカタログの服は使わず、体の色・小さな部品・SurfaceGui の絵だけで作る
	（アセットIDが要らないので、どの Studio でもそのまま動く）。

	Looks.outfit(role, opts) → 服装の表（どの服・髪・帽子・眼鏡・入れ墨か）
	Looks.dress(model, outfit) → 体に着せる（何度呼んでも着せ替えになる）
	Looks.holdProp(model, kind) → 手に武器を持たせる（子分用。nil で外す）
]]

local Looks = {}

export type Outfit = {
	skin: Color3,
	style: string, -- "suit" / "aloha" / "jersey" / "tank" / "kimono" / "coat"
	top: Color3, -- 上着
	shirt: Color3?, -- スーツの下のシャツ
	tie: Color3?,
	legs: Color3,
	accent: Color3?, -- 柄・線・帯の色
	hair: string?, -- "punch" / "slick" / "regent" / "shaved"
	hairColor: Color3?,
	hat: string?, -- "fedora" / "band"
	hatColor: Color3?,
	glasses: string?, -- "shades" / "tint"
	tattoo: boolean?,
	chain: boolean?,
	scar: boolean?,
	toothpick: boolean?,
}

local SKINS = {
	Color3.fromRGB(234, 190, 155),
	Color3.fromRGB(214, 165, 125),
	Color3.fromRGB(190, 140, 105),
	Color3.fromRGB(245, 205, 170),
}
local BLACK = Color3.fromRGB(20, 20, 23)
local WHITE = Color3.fromRGB(235, 235, 230)
local GOLD = Color3.fromRGB(240, 196, 80)

local function pick<T>(list: { T }): T
	return list[math.random(#list)]
end
local function chance(p: number): boolean
	return math.random() < p
end

-- 役ごとの服装
function Looks.outfit(role: string, opts: { [string]: any }?): Outfit
	local o = opts or {}
	local skin = pick(SKINS)
	if role == "Thug" then
		-- チンピラ：アロハ / ジャージ / タンクトップに腹巻（入れ墨が見える）
		local style = pick({ "aloha", "aloha", "jersey", "tank" })
		local out: Outfit = {
			skin = skin,
			style = style,
			top = WHITE,
			legs = pick({ Color3.fromRGB(40, 40, 48), Color3.fromRGB(230, 228, 220), Color3.fromRGB(55, 50, 70) }),
			hair = pick({ "punch", "punch", "regent", "slick", "shaved" }),
			hairColor = chance(0.3) and Color3.fromRGB(205, 160, 70) or Color3.fromRGB(22, 18, 16),
			glasses = chance(0.45) and pick({ "shades", "tint" }) or nil,
			chain = chance(0.6),
			scar = chance(0.2),
			toothpick = chance(0.25),
		}
		if style == "aloha" then
			out.top = pick({
				Color3.fromRGB(190, 40, 45),
				Color3.fromRGB(30, 90, 150),
				Color3.fromRGB(230, 180, 40),
				Color3.fromRGB(40, 120, 80),
				Color3.fromRGB(120, 40, 120),
			})
			out.accent = pick({ WHITE, Color3.fromRGB(255, 210, 90), Color3.fromRGB(255, 140, 160) })
		elseif style == "jersey" then
			out.top = pick({ Color3.fromRGB(90, 40, 120), Color3.fromRGB(30, 30, 35), Color3.fromRGB(160, 30, 40) })
			out.legs = out.top
			out.accent = pick({ WHITE, GOLD })
			out.tattoo = false
		else
			out.top = WHITE
			out.accent = Color3.fromRGB(176, 140, 96) -- 腹巻
			out.tattoo = true
		end
		return out
	elseif role == "Guard" or role == "Kumiin" then
		-- 組員・用心棒：黒いスーツに白シャツ、サングラス
		return {
			skin = skin,
			style = "suit",
			top = pick({ BLACK, Color3.fromRGB(32, 34, 44) }),
			shirt = chance(0.7) and WHITE or Color3.fromRGB(60, 60, 66),
			tie = chance(0.5) and BLACK or nil,
			legs = BLACK,
			hair = pick({ "slick", "slick", "shaved", "punch" }),
			hairColor = Color3.fromRGB(18, 16, 14),
			glasses = chance(0.85) and "shades" or nil,
			scar = chance(0.25),
		}
	elseif role == "Raider" then
		-- 殴り込み：白い鉢巻に黒いジャージ
		return {
			skin = skin,
			style = pick({ "jersey", "suit" }),
			top = Color3.fromRGB(24, 24, 28),
			shirt = Color3.fromRGB(150, 30, 35),
			legs = Color3.fromRGB(24, 24, 28),
			accent = Color3.fromRGB(150, 30, 35),
			hair = pick({ "shaved", "punch" }),
			hairColor = Color3.fromRGB(18, 16, 14),
			hat = "band",
			glasses = chance(0.4) and "shades" or nil,
		}
	elseif role == "Aniki" then
		-- 兄貴分：派手なシャツの上にスーツ、金のネックレス、色付き眼鏡
		return {
			skin = skin,
			style = "suit",
			top = pick({ Color3.fromRGB(235, 232, 225), Color3.fromRGB(60, 40, 70), Color3.fromRGB(40, 40, 44) }),
			shirt = pick({ Color3.fromRGB(170, 30, 40), Color3.fromRGB(110, 40, 130), BLACK }),
			legs = Color3.fromRGB(40, 40, 44),
			hair = pick({ "punch", "slick" }),
			hairColor = Color3.fromRGB(22, 18, 16),
			glasses = "tint",
			chain = true,
			scar = chance(0.5),
			toothpick = chance(0.4),
		}
	elseif role == "Boss" then
		-- 組長：着流し（着物）に帯、または中折れ帽にスーツ
		if chance(0.5) then
			return {
				skin = skin,
				style = "kimono",
				top = pick({ Color3.fromRGB(25, 28, 45), Color3.fromRGB(45, 35, 30), Color3.fromRGB(30, 30, 32) }),
				legs = Color3.fromRGB(25, 28, 45),
				accent = Color3.fromRGB(150, 120, 60),
				hair = pick({ "shaved", "slick" }),
				hairColor = Color3.fromRGB(150, 150, 150),
				glasses = chance(0.6) and "tint" or nil,
			}
		end
		return {
			skin = skin,
			style = "suit",
			top = Color3.fromRGB(28, 28, 32),
			shirt = WHITE,
			tie = Color3.fromRGB(120, 20, 30),
			legs = Color3.fromRGB(28, 28, 32),
			hair = "slick",
			hairColor = Color3.fromRGB(140, 140, 140),
			hat = "fedora",
			hatColor = Color3.fromRGB(30, 30, 34),
			glasses = "tint",
		}
	elseif role == "Merchant" then
		-- 闇の武器商人：コートに中折れ帽
		return {
			skin = skin,
			style = "coat",
			top = Color3.fromRGB(120, 100, 70),
			legs = Color3.fromRGB(40, 35, 30),
			accent = Color3.fromRGB(60, 45, 30),
			hat = "fedora",
			hatColor = Color3.fromRGB(70, 55, 40),
			glasses = "shades",
		}
	elseif role == "Debtor" then
		-- 借金のある男（くたびれた灰色のスーツ・ゆるんだネクタイ）
		return {
			skin = skin,
			style = "suit",
			top = pick({ Color3.fromRGB(96, 96, 100), Color3.fromRGB(84, 80, 72), Color3.fromRGB(70, 76, 90) }),
			shirt = Color3.fromRGB(214, 210, 196),
			tie = pick({ Color3.fromRGB(120, 40, 40), Color3.fromRGB(40, 60, 110) }),
			legs = Color3.fromRGB(60, 60, 64),
			hair = pick({ "slick", "shaved" }),
			hairColor = Color3.fromRGB(40, 36, 32),
			glasses = chance(0.5) and "tint" or nil,
		}
	elseif role == "Broker" then
		-- 仲介屋（街の仕事を回す男）：着物に羽織、色付き眼鏡
		return {
			skin = skin,
			style = "kimono",
			top = Color3.fromRGB(46, 40, 52),
			legs = Color3.fromRGB(30, 28, 34),
			accent = Color3.fromRGB(150, 120, 60),
			hair = "slick",
			hairColor = Color3.fromRGB(120, 120, 124),
			glasses = "tint",
		}
	elseif role == "Henchman" then
		-- 子分：育てるほど見た目が良くなる（ジャージ → アロハ → 組のスーツ）
		local tier = o.tier or 1
		local fam: Color3 = o.familyColor or Color3.fromRGB(180, 40, 40)
		local dark = Color3.new(fam.R * 0.3, fam.G * 0.3, fam.B * 0.3)
		local seed = o.seed or math.random(1, 1000)
		local r = Random.new(seed)
		local hairs = { "punch", "regent", "slick", "shaved" }
		local base: Outfit = {
			skin = SKINS[r:NextInteger(1, #SKINS)],
			style = "jersey",
			top = dark,
			legs = dark,
			accent = fam,
			hair = hairs[r:NextInteger(1, #hairs)],
			hairColor = r:NextNumber() < 0.3 and Color3.fromRGB(205, 160, 70) or Color3.fromRGB(22, 18, 16),
		}
		if tier >= 2 then
			base.style = "aloha"
			base.top = fam
			base.legs = Color3.fromRGB(40, 40, 48)
			base.accent = WHITE
			base.chain = true
			base.glasses = r:NextNumber() < 0.5 and "tint" or nil
		end
		if tier >= 3 then
			base.style = "suit"
			base.top = BLACK
			base.shirt = fam
			base.legs = BLACK
			base.glasses = "shades"
			base.tattoo = false
			base.scar = r:NextNumber() < 0.4
		end
		return base
	end
	-- 組の人（その他）
	return {
		skin = skin,
		style = "suit",
		top = BLACK,
		shirt = WHITE,
		legs = BLACK,
		hair = "slick",
		hairColor = Color3.fromRGB(18, 16, 14),
	}
end

--------------------------------------------------------------------------------
-- 着せる
--------------------------------------------------------------------------------
local ARMS = { "UpperArm", "LowerArm" }

local function prop(
	model: Model,
	attachTo: BasePart,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?
)
	local p = Instance.new("Part")
	p.Name = "Look"
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = attachTo.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = attachTo
	w.Part1 = p
	w.Parent = p
	p.Parent = model
	return p
end

-- 体の面に絵を描く SurfaceGui（環境の光を受ける）
local function canvas(part: BasePart, face: Enum.NormalId): SurfaceGui
	local g = Instance.new("SurfaceGui")
	g.Name = "LookGui"
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	g.CanvasSize = Vector2.new(100, 100)
	g.LightInfluence = 1
	g.Parent = part
	return g
end
local function box(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	color: Color3,
	rot: number?,
	round: boolean?
)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.Rotation = rot or 0
	if round then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
	end
	f.Parent = parent
	return f
end

local function setColor(model: Model, name: string, color: Color3, material: Enum.Material?)
	local p = model:FindFirstChild(name)
	if p and p:IsA("BasePart") then
		p.Color = color
		if material then
			p.Material = material
		end
	end
end

-- 和彫り（入れ墨）：墨の地に、波（白い輪）と牡丹・鯉（赤・橙）
local function tattooSleeve(part: BasePart)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do
		local g = canvas(part, face)
		local ink = box(g, 0.5, 0.5, 1, 1, Color3.fromRGB(28, 36, 58))
		ink.BackgroundTransparency = 0.12
		for i = 1, 3 do
			local wave = box(
				g,
				0.2 + 0.3 * (i - 1),
				0.25 + 0.27 * ((i + face.Value) % 3),
				0.34,
				0.24,
				Color3.fromRGB(28, 36, 58),
				0,
				true
			)
			wave.BackgroundTransparency = 1
			local st = Instance.new("UIStroke")
			st.Color = Color3.fromRGB(200, 205, 215)
			st.Thickness = 2
			st.Parent = wave
		end
		if (face.Value + #part.Name) % 2 == 0 then
			box(g, 0.55, 0.5, 0.42, 0.36, Color3.fromRGB(190, 50, 40), 20, true)
			box(g, 0.62, 0.46, 0.18, 0.14, Color3.fromRGB(240, 150, 60), 20, true)
		else
			box(g, 0.45, 0.6, 0.5, 0.18, Color3.fromRGB(220, 120, 40), -25, true)
		end
	end
end

-- 上着の前に描くもの
local function drawTorso(ut: BasePart, o: Outfit)
	local front = canvas(ut, Enum.NormalId.Front)
	if o.style == "suit" then
		-- シャツの V・襟・ネクタイ・ボタン
		box(front, 0.5, 0.2, 0.3, 0.42, o.shirt or WHITE)
		box(front, 0.38, 0.26, 0.12, 0.55, o.top, 18)
		box(front, 0.62, 0.26, 0.12, 0.55, o.top, -18)
		if o.tie then
			box(front, 0.5, 0.3, 0.07, 0.42, o.tie)
		end
		box(front, 0.5, 0.62, 0.035, 0.035, Color3.fromRGB(60, 60, 60), 0, true)
		box(front, 0.5, 0.78, 0.035, 0.035, Color3.fromRGB(60, 60, 60), 0, true)
		box(front, 0.22, 0.58, 0.16, 0.03, Color3.new(o.top.R * 0.6, o.top.G * 0.6, o.top.B * 0.6)) -- 胸ポケット
	elseif o.style == "aloha" then
		-- 開いた襟（肌の V）と花柄
		box(front, 0.5, 0.06, 0.22, 0.22, o.skin, 45)
		local a = o.accent or WHITE
		for _, spot in ipairs({
			{ 0.2, 0.3 },
			{ 0.75, 0.25 },
			{ 0.3, 0.7 },
			{ 0.68, 0.62 },
			{ 0.5, 0.9 },
			{ 0.12, 0.85 },
		}) do
			box(front, spot[1], spot[2], 0.17, 0.17, a, 0, true)
			box(front, spot[1], spot[2], 0.06, 0.06, Color3.fromRGB(250, 220, 90), 0, true)
			box(front, spot[1] + 0.1, spot[2] + 0.07, 0.12, 0.05, Color3.fromRGB(40, 110, 60), 30, true)
		end
		local back = canvas(ut, Enum.NormalId.Back)
		for _, spot in ipairs({ { 0.25, 0.25 }, { 0.7, 0.35 }, { 0.4, 0.65 }, { 0.8, 0.8 }, { 0.15, 0.8 } }) do
			box(back, spot[1], spot[2], 0.2, 0.2, a, 0, true)
			box(back, spot[1] + 0.1, spot[2] + 0.08, 0.14, 0.05, Color3.fromRGB(40, 110, 60), -30, true)
		end
	elseif o.style == "jersey" then
		-- 前のファスナーと胸の線
		box(front, 0.5, 0.5, 0.03, 1, o.accent or WHITE)
		box(front, 0.5, 0.05, 0.3, 0.1, o.accent or WHITE)
	elseif o.style == "tank" then
		-- タンクトップの肩ひもの間から肌が見える
		box(front, 0.5, 0.06, 0.5, 0.16, o.skin)
		box(front, 0.12, 0.08, 0.14, 0.2, o.skin)
		box(front, 0.88, 0.08, 0.14, 0.2, o.skin)
	elseif o.style == "kimono" then
		-- 白い襦袢の衿が V に重なる
		box(front, 0.5, 0.1, 0.3, 0.25, o.skin, 0)
		box(front, 0.43, 0.3, 0.07, 0.62, WHITE, 24)
		box(front, 0.57, 0.3, 0.07, 0.62, WHITE, -24)
		box(front, 0.47, 0.42, 0.06, 0.8, o.top, 24)
	elseif o.style == "coat" then
		box(front, 0.5, 0.18, 0.26, 0.36, Color3.fromRGB(200, 195, 180))
		box(front, 0.36, 0.3, 0.14, 0.6, o.top, 15)
		box(front, 0.64, 0.3, 0.14, 0.6, o.top, -15)
		box(front, 0.5, 0.92, 1, 0.08, o.accent or BLACK) -- ベルト
	end
end

local function clear(model: Model)
	for _, d in ipairs(model:GetDescendants()) do
		if (d.Name == "Look" and d:IsA("BasePart")) or (d.Name == "LookGui" and d:IsA("SurfaceGui")) then
			d:Destroy()
		end
	end
end

function Looks.dress(model: Model, o: Outfit)
	clear(model)
	local head = model:FindFirstChild("Head") :: BasePart?
	local ut = model:FindFirstChild("UpperTorso") :: BasePart?
	local lt = model:FindFirstChild("LowerTorso") :: BasePart?

	-- 体の色：袖のある服は腕も服の色、半袖は上腕だけ、タンクトップは肌
	setColor(model, "Head", o.skin)
	setColor(model, "UpperTorso", o.top, Enum.Material.Fabric)
	setColor(model, "LowerTorso", o.style == "tank" and (o.accent or o.top) or o.top, Enum.Material.Fabric)
	for _, side in ipairs({ "Left", "Right" }) do
		local upper, lower = o.top, o.top
		if o.style == "aloha" then
			lower = o.skin
		elseif o.style == "tank" then
			upper, lower = o.skin, o.skin
		end
		setColor(
			model,
			side .. "UpperArm",
			upper,
			upper == o.skin and Enum.Material.SmoothPlastic or Enum.Material.Fabric
		)
		setColor(
			model,
			side .. "LowerArm",
			lower,
			lower == o.skin and Enum.Material.SmoothPlastic or Enum.Material.Fabric
		)
		setColor(model, side .. "Hand", o.skin)
		local legColor = o.style == "coat" and o.top or o.legs
		setColor(model, side .. "UpperLeg", legColor, Enum.Material.Fabric)
		setColor(model, side .. "LowerLeg", o.legs, Enum.Material.Fabric)
		setColor(model, side .. "Foot", o.style == "kimono" and Color3.fromRGB(90, 70, 50) or BLACK)
		-- ジャージの袖と脚の2本線
		if o.style == "jersey" then
			for _, part in ipairs({ side .. "UpperArm", side .. "LowerArm", side .. "UpperLeg", side .. "LowerLeg" }) do
				local p = model:FindFirstChild(part)
				if p and p:IsA("BasePart") then
					local g = canvas(p, side == "Left" and Enum.NormalId.Left or Enum.NormalId.Right)
					box(g, 0.4, 0.5, 0.08, 1, o.accent or WHITE)
					box(g, 0.6, 0.5, 0.08, 1, o.accent or WHITE)
				end
			end
		end
		-- 入れ墨（肌が見えている腕に）
		if o.tattoo then
			for _, a in ipairs(ARMS) do
				local p = model:FindFirstChild(side .. a)
				if p and p:IsA("BasePart") and p.Color == o.skin then
					tattooSleeve(p)
				end
			end
		end
	end

	if ut then
		drawTorso(ut, o)
		-- 金のネックレス（首元から胸へ V の形に垂れる）
		if o.chain then
			local s = ut.Size
			local z = -s.Z / 2 - 0.03
			local top = s.Y / 2
			for _, side in ipairs({ -1, 1 }) do
				local link = prop(
					model,
					ut,
					Vector3.new(0.07, 0.5, 0.05),
					CFrame.new(side * 0.15, top - 0.2, z) * CFrame.Angles(0, 0, side * 0.55),
					GOLD,
					Enum.Material.Metal
				)
				link.Reflectance = 0.25
			end
			local pendant =
				prop(model, ut, Vector3.new(0.16, 0.2, 0.05), CFrame.new(0, top - 0.48, z), GOLD, Enum.Material.Metal)
			pendant.Reflectance = 0.25
		end
	end
	-- 着物の帯
	if lt and o.style == "kimono" then
		local s = lt.Size
		prop(
			model,
			lt,
			Vector3.new(s.X + 0.08, 0.38, s.Z + 0.08),
			CFrame.new(0, 0.12, 0),
			o.accent or GOLD,
			Enum.Material.Fabric
		)
	end

	if head then
		local s = head.Size
		local hx, hy, hz = s.X, s.Y, s.Z
		-- 髪型
		local hc = o.hairColor or BLACK
		if o.hair == "punch" then
			-- パンチパーマ：細かい凸凹の黒い頭
			prop(
				model,
				head,
				Vector3.new(hx * 1.04, hy * 0.34, hz * 1.04),
				CFrame.new(0, hy * 0.36, 0.02),
				hc,
				Enum.Material.Pebble
			)
		elseif o.hair == "slick" then
			-- オールバック：つやのある髪を後ろへ
			local top =
				prop(model, head, Vector3.new(hx * 1.02, hy * 0.22, hz * 1.04), CFrame.new(0, hy * 0.42, 0.04), hc)
			top.Reflectance = 0.2
			prop(model, head, Vector3.new(hx * 1.02, hy * 0.5, 0.12), CFrame.new(0, hy * 0.2, hz / 2 + 0.03), hc)
		elseif o.hair == "regent" then
			-- リーゼント：前に大きく張り出す
			prop(model, head, Vector3.new(hx * 1.02, hy * 0.22, hz * 1.02), CFrame.new(0, hy * 0.42, 0.02), hc)
			local pomp = prop(
				model,
				head,
				Vector3.new(hx * 0.72, hy * 0.32, hz * 0.6),
				CFrame.new(0, hy * 0.52, -hz * 0.48) * CFrame.Angles(0.25, 0, 0),
				hc
			)
			pomp.Reflectance = 0.15
		end
		-- 帽子
		if o.hat == "fedora" then
			local hcol = o.hatColor or BLACK
			prop(
				model,
				head,
				Vector3.new(hx * 1.6, 0.07, hz * 1.6),
				CFrame.new(0, hy * 0.48, 0),
				hcol,
				Enum.Material.Fabric
			)
			prop(
				model,
				head,
				Vector3.new(hx * 0.98, hy * 0.42, hz * 0.98),
				CFrame.new(0, hy * 0.7, 0),
				hcol,
				Enum.Material.Fabric
			)
			prop(
				model,
				head,
				Vector3.new(hx * 1.0, 0.12, hz * 1.0),
				CFrame.new(0, hy * 0.55, 0),
				Color3.fromRGB(110, 20, 25),
				Enum.Material.Fabric
			)
		elseif o.hat == "band" then
			-- 鉢巻（後ろで結ぶ）
			local band = prop(
				model,
				head,
				Vector3.new(hx * 1.05, 0.24, hz * 1.05),
				CFrame.new(0, hy * 0.3, 0),
				WHITE,
				Enum.Material.Fabric
			)
			prop(
				model,
				head,
				Vector3.new(0.3, 0.2, 0.3),
				CFrame.new(0, hy * 0.28, hz * 0.6),
				WHITE,
				Enum.Material.Fabric
			)
			local g = canvas(band, Enum.NormalId.Front)
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 1
			t.Size = UDim2.fromScale(1, 1)
			t.Text = "喧嘩上等"
			t.TextScaled = true
			t.Font = Enum.Font.GothamBlack
			t.TextColor3 = Color3.fromRGB(170, 20, 25)
			t.Parent = g
		end
		-- 眼鏡
		if o.glasses == "shades" then
			local g = prop(
				model,
				head,
				Vector3.new(hx * 0.84, 0.24, 0.08),
				CFrame.new(0, hy * 0.1, -hz / 2 - 0.03),
				Color3.fromRGB(10, 10, 12),
				Enum.Material.Glass
			)
			g.Reflectance = 0.35
			prop(
				model,
				head,
				Vector3.new(0.05, 0.06, hz * 0.55),
				CFrame.new(hx * 0.45, hy * 0.12, -hz * 0.22),
				Color3.fromRGB(15, 15, 15)
			)
			prop(
				model,
				head,
				Vector3.new(0.05, 0.06, hz * 0.55),
				CFrame.new(-hx * 0.45, hy * 0.12, -hz * 0.22),
				Color3.fromRGB(15, 15, 15)
			)
		elseif o.glasses == "tint" then
			-- 薄い色の入った眼鏡（金の縁）
			local g = prop(
				model,
				head,
				Vector3.new(hx * 0.8, 0.28, 0.06),
				CFrame.new(0, hy * 0.1, -hz / 2 - 0.03),
				Color3.fromRGB(120, 70, 40),
				Enum.Material.Glass
			)
			g.Transparency = 0.25
			prop(
				model,
				head,
				Vector3.new(hx * 0.82, 0.04, 0.07),
				CFrame.new(0, hy * 0.1 + 0.15, -hz / 2 - 0.035),
				GOLD,
				Enum.Material.Metal
			)
		end
		-- 顔の傷・楊枝
		if o.scar then
			prop(
				model,
				head,
				Vector3.new(0.05, hy * 0.45, 0.03),
				CFrame.new(-hx * 0.2, hy * 0.02, -hz / 2 - 0.02) * CFrame.Angles(0, 0, 0.5),
				Color3.new(o.skin.R * 0.7, o.skin.G * 0.55, o.skin.B * 0.55)
			)
		end
		if o.toothpick then
			prop(
				model,
				head,
				Vector3.new(0.04, 0.04, 0.4),
				CFrame.new(hx * 0.12, -hy * 0.28, -hz / 2 - 0.15) * CFrame.Angles(0.2, 0.4, 0),
				Color3.fromRGB(225, 205, 160),
				Enum.Material.Wood
			)
		end
	end
end

--------------------------------------------------------------------------------
-- 子分に武器を持たせる（見た目だけ。強さはサーバーの数字で決まる）
--------------------------------------------------------------------------------
function Looks.holdProp(model: Model, kind: string?)
	local old = model:FindFirstChild("HeldProp")
	if old then
		old:Destroy()
	end
	local hand = model:FindFirstChild("RightHand") :: BasePart?
	if not kind or not hand then
		return
	end
	-- 手から前・少し下に向けて持つ
	local function piece(size: Vector3, along: number, color: Color3, material: Enum.Material)
		local dir = Vector3.new(0, -0.55, -0.83)
		local origin = Vector3.new(0, -0.15, 0)
		local center = origin + dir * along
		local cf = CFrame.lookAt(center, center + dir)
		local p = prop(model, hand, size, cf, color, material)
		p.Name = "HeldPropPart"
		return p
	end
	local folder = Instance.new("Model")
	folder.Name = "HeldProp"
	local parts = {}
	if kind == "Bat" then
		table.insert(
			parts,
			piece(Vector3.new(0.26, 0.26, 3.2), 1.4, Color3.fromRGB(190, 195, 200), Enum.Material.Metal)
		)
		table.insert(parts, piece(Vector3.new(0.3, 0.3, 0.8), 0.1, BLACK, Enum.Material.Fabric))
	elseif kind == "Dosu" then
		-- ドス（白鞘の短刀）
		table.insert(
			parts,
			piece(Vector3.new(0.18, 0.24, 0.7), 0.05, Color3.fromRGB(225, 215, 190), Enum.Material.Wood)
		)
		table.insert(
			parts,
			piece(Vector3.new(0.06, 0.2, 1.4), 1.05, Color3.fromRGB(210, 215, 220), Enum.Material.Metal)
		)
	elseif kind == "Katana" then
		table.insert(parts, piece(Vector3.new(0.22, 0.26, 1.0), 0.15, Color3.fromRGB(30, 24, 22), Enum.Material.Fabric))
		table.insert(parts, piece(Vector3.new(0.1, 0.62, 0.62), 0.68, GOLD, Enum.Material.Metal))
		table.insert(
			parts,
			piece(Vector3.new(0.08, 0.24, 3.6), 2.5, Color3.fromRGB(215, 220, 228), Enum.Material.Metal)
		)
	end
	folder.Parent = model
	for _, p in ipairs(parts) do
		p.Parent = folder
	end
end

return Looks
