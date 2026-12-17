--[[
	MafiaClient (LocalScript)
	置き場所: StarterPlayer > StarterPlayerScripts > MafiaClient

	画面（お金・階級・次の目標・弾）、操作（攻撃・踏み込み・リロード）、
	演出（火花・ダメージ数字・画面の揺れ・銃の光）、会話と店の画面。
	ルールはサーバーが決めるので、ここは「見せる」と「伝える」だけ。
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")

local Config = require(ReplicatedStorage:WaitForChild("MafiaConfig"))
local Text = Config.Text

local remotes = ReplicatedStorage:WaitForChild("MafiaRemotes")
local R = {}
for _, name in ipairs({
	"Attack",
	"Shoot",
	"Reload",
	"FX",
	"Toast",
	"Knockback",
	"Raid",
	"Dialog",
	"Promoted",
	"OpenShop",
	"Parry",
	"Sprint",
	"Hench",
	"Sakazuki",
	"Event",
	"Promote",
	"Buy",
}) do
	R[name] = remotes:WaitForChild(name)
end

local player = Players.LocalPlayer
local fxFolder = Instance.new("Folder")
fxFolder.Name = "ClientFX"
fxFolder.Parent = workspace

local function getRoot()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum()
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

--------------------------------------------------------------------------------
-- 音
--------------------------------------------------------------------------------
-- name は Config.AudioIds の名前。pitch はその音のそのままの高さに掛ける（1 = そのまま）
-- 効果音シートの音は、シートの中のその音の範囲だけを鳴らす
local function newSound(name)
	local id, base, _, region = Config.SoundFor(name)
	if not id then
		return nil, 1
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	if region then
		s.PlaybackRegionsEnabled = true
		s.PlaybackRegion = NumberRange.new(region[1], region[2])
	end
	return s, base
end
local function playUI(name, volume, pitch)
	local s, base = newSound(name)
	if not s then
		return
	end
	s.Volume = volume or 0.5
	s.PlaybackSpeed = base * (pitch or 1)
	s.Parent = SoundService
	s:Play()
	Debris:AddItem(s, 6)
end
-- その場所で鳴らす（毎回ほんの少し高さを変えて、同じ音の繰り返しに聞こえないようにする）
local function playAt(name, pos, volume, pitch)
	local s, base = newSound(name)
	if not s then
		return
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	s.Volume = volume or 0.6
	s.PlaybackSpeed = base * (pitch or 1) * (0.96 + math.random() * 0.08)
	s.RollOffMaxDistance = 140
	s.Parent = a
	s:Play()
	Debris:AddItem(a, 6)
end
local function hasAudio(name)
	local _, _, real = Config.SoundFor(name)
	return real
end
-- BGM を選ぶための今の状況（ケンカした時刻・危ないできごと）
local musicMood = { combatAt = -100, danger = false }

--------------------------------------------------------------------------------
-- 画面づくりの小道具
--------------------------------------------------------------------------------
local COLORS = {
	panel = Color3.fromRGB(12, 12, 14),
	red = Color3.fromRGB(200, 40, 50),
	gold = Color3.fromRGB(235, 195, 95),
	white = Color3.fromRGB(240, 240, 240),
	gray = Color3.fromRGB(170, 170, 170),
	good = Color3.fromRGB(120, 220, 140),
	bad = Color3.fromRGB(255, 110, 110),
}

--------------------------------------------------------------------------------
-- 視点の動き（カメラ）の状態
-- 標準のカメラはそのまま使い、その上に「揺れ・傾き・視野・反動」を毎フレーム重ねる（下の「視点の動き」）
--------------------------------------------------------------------------------
local camFx = {
	shakeScale = 1, -- 「揺れ弱め」で小さくなる
	shake = 0, -- 細かい揺れの強さ
	fov = 0, -- 一瞬の視野の変化（＋で広がる / −で寄る）
	recoil = 0, -- 撃った反動（上に跳ねる角度）
	push = Vector3.zero, -- 殴られた方向からの揺れ（カメラから見た向き）
	pushVel = Vector3.zero,
	hurt = 0, -- 画面のふちの赤み
	lines = 0, -- 踏み込みのスピード線
	hitstopUntil = 0, -- ヒットストップ（当たった瞬間に一瞬止まる）
	slowUntil = 0, -- 受け流しのスロー
	slow = 0,
	focus = nil :: Model?, -- 戦っている相手（ゆるく画面に入れる）
	focusUntil = 0,
}
local function shake(amount: number)
	camFx.shake = math.max(camFx.shake, amount * camFx.shakeScale)
end
local function fovPunch(amount: number)
	amount *= 0.5 + camFx.shakeScale * 0.5
	if math.abs(amount) > math.abs(camFx.fov) then
		camFx.fov = amount
	end
end
local function recoilKick(angle: number)
	camFx.recoil = math.min(camFx.recoil + angle * camFx.shakeScale, 0.2)
end
local function hitStop(duration: number)
	camFx.hitstopUntil = math.max(camFx.hitstopUntil, os.clock() + duration)
end
local function setFocus(m: Model?)
	if m then
		camFx.focus = m
		camFx.focusUntil = os.clock() + 4
	end
end
-- モーション（体の動き）の入り口。中身は下の「モーション」で入れる
local motionOwnSwing: ((n: number, finisher: boolean) -> ())? = nil
local motionFreeze: ((pos: Vector3?, duration: number) -> ())? = nil

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o)
end
local function textLabel(parent, props)
	local base = {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextColor3 = COLORS.white,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end
local function button(parent, props)
	local base = {
		BackgroundColor3 = COLORS.red,
		Font = Enum.Font.GothamBlack,
		TextColor3 = COLORS.white,
		TextSize = 18,
		AutoButtonColor = true,
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	local b = new("TextButton", base, parent)
	corner(b, 6)
	return b
end

local gui = new("ScreenGui", {
	Name = "MafiaHUD",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))

--------------------------------------------------------------------------------
-- 左の情報パネル（組・お金・階級・次の目標）
--------------------------------------------------------------------------------
local hud = new("Frame", {
	Size = UDim2.fromOffset(290, 124),
	Position = UDim2.new(0, 12, 0.26, 0),
	BackgroundColor3 = COLORS.panel,
	BackgroundTransparency = 0.25,
}, gui)
corner(hud, 6)
new("Frame", { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = COLORS.red, BorderSizePixel = 0 }, hud)
local familyLabel = textLabel(hud, {
	Position = UDim2.fromOffset(16, 6),
	Size = UDim2.fromOffset(260, 22),
	Font = Enum.Font.GothamBlack,
	TextSize = 20,
	Text = "",
})
local moneyLabel = textLabel(hud, {
	Position = UDim2.fromOffset(16, 28),
	Size = UDim2.fromOffset(260, 36),
	Font = Enum.Font.GothamBlack,
	TextSize = 32,
	TextColor3 = COLORS.gold,
	Text = "¥0",
})
local moneyDelta = textLabel(hud, {
	Position = UDim2.fromOffset(170, 32),
	Size = UDim2.fromOffset(110, 30),
	TextSize = 18,
	TextColor3 = COLORS.good,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextTransparency = 1,
	Text = "",
})
local rankLabel = textLabel(hud, {
	Position = UDim2.fromOffset(16, 66),
	Size = UDim2.fromOffset(260, 20),
	TextSize = 18,
	Text = "",
})
local goalLabel = textLabel(hud, {
	Position = UDim2.fromOffset(16, 88),
	Size = UDim2.fromOffset(266, 32),
	TextSize = 13,
	TextWrapped = true,
	TextColor3 = Color3.fromRGB(205, 205, 205),
	TextYAlignment = Enum.TextYAlignment.Top,
	Text = "",
})
local safeTag = textLabel(hud, {
	Position = UDim2.new(0, 0, 1, 6),
	Size = UDim2.fromOffset(120, 24),
	BackgroundTransparency = 0.2,
	BackgroundColor3 = Color3.fromRGB(30, 110, 60),
	TextXAlignment = Enum.TextXAlignment.Center,
	TextSize = 14,
	Text = Text.safeZone,
	Visible = false,
})
corner(safeTag, 4)

local lastMoney = nil
local function refreshHUD()
	local money = player:GetAttribute("Money") or 0
	moneyLabel.Text = Text.money:format(Config.FormatMoney(money))
	if lastMoney and money ~= lastMoney then
		local d = money - lastMoney
		moneyDelta.Text = (d > 0 and "+" or "-") .. "¥" .. Config.FormatMoney(math.abs(d))
		moneyDelta.TextColor3 = d > 0 and COLORS.good or COLORS.bad
		moneyDelta.TextTransparency = 0
		TweenService:Create(moneyDelta, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			TextTransparency = 1,
		}):Play()
	end
	lastMoney = money

	local rank = player:GetAttribute("Rank") or 1
	local rd = Config.Ranks[rank]
	rankLabel.Text = rd.kanji .. "   " .. rd.id
	local fam = player:GetAttribute("FamilyKanji")
	familyLabel.Text = (fam and fam ~= "") and fam or "Guest"
	familyLabel.TextColor3 = player:GetAttribute("FamilyColor") or COLORS.gray

	local carry = player:GetAttribute("CarryLoot") or 0
	if carry > 0 then
		goalLabel.Text = Text.carrying:format(Config.FormatMoney(carry))
		goalLabel.TextColor3 = COLORS.gold
	else
		goalLabel.Text = Text.nextGoal:format(Config.NextGoal(rank, {
			money = money,
			turf = player:GetAttribute("TurfClaimed") or 0,
			raids = player:GetAttribute("RaidsDone") or 0,
		}))
		goalLabel.TextColor3 = Color3.fromRGB(205, 205, 205)
	end
end

--------------------------------------------------------------------------------
-- 右下の武器パネル（弾の数など）
--------------------------------------------------------------------------------
local weaponPanel = new("Frame", {
	Size = UDim2.fromOffset(210, 58),
	Position = UDim2.new(1, -222, 1, -200),
	BackgroundColor3 = COLORS.panel,
	BackgroundTransparency = 0.25,
	Visible = false,
}, gui)
corner(weaponPanel, 6)
local weaponName = textLabel(weaponPanel, {
	Position = UDim2.fromOffset(12, 4),
	Size = UDim2.fromOffset(110, 28),
	Font = Enum.Font.GothamBlack,
	TextSize = 22,
	Text = "",
})
local ammoLabel = textLabel(weaponPanel, {
	Position = UDim2.fromOffset(100, 4),
	Size = UDim2.fromOffset(98, 28),
	Font = Enum.Font.GothamBlack,
	TextSize = 22,
	TextColor3 = COLORS.gold,
	TextXAlignment = Enum.TextXAlignment.Right,
	Text = "",
})
local weaponHint = textLabel(weaponPanel, {
	Position = UDim2.fromOffset(12, 32),
	Size = UDim2.fromOffset(190, 20),
	TextSize = 13,
	TextColor3 = COLORS.gray,
	Text = "",
})

local equipped = nil
local reloadingUntil = 0
local function refreshWeaponPanel()
	local id = equipped and equipped:GetAttribute("WeaponId")
	local w = id and Config.Weapons[id]
	weaponPanel.Visible = w ~= nil
	if not w then
		return
	end
	weaponName.Text = w.kanji
	if w.gun then
		local mag = player:GetAttribute(w.magAttr) or 0
		local ammo = player:GetAttribute(w.ammoAttr) or 0
		ammoLabel.Text = string.format("%d | %d", mag, ammo)
		ammoLabel.TextColor3 = (mag == 0 and ammo == 0) and COLORS.bad or COLORS.gold
		if os.clock() < reloadingUntil then
			weaponHint.Text = "RELOADING..."
		elseif mag == 0 and ammo == 0 then
			weaponHint.Text = "NO AMMO — antique shop"
		else
			weaponHint.Text = w.hint
		end
	else
		ammoLabel.Text = ""
		weaponHint.Text = w.hint or ""
	end
end

--------------------------------------------------------------------------------
-- お知らせ（上の真ん中に出て消える）
--------------------------------------------------------------------------------
local toastList = new("Frame", {
	Size = UDim2.new(0.6, 0, 0, 200),
	Position = UDim2.new(0.2, 0, 0, 74),
	BackgroundTransparency = 1,
}, gui)
new("UIListLayout", {
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, toastList)
local toastOrder = 0
local TOAST_COLORS = { info = COLORS.white, good = COLORS.good, bad = COLORS.bad, money = COLORS.gold }

local function toast(text, kind)
	toastOrder += 1
	local items = {}
	for _, c in ipairs(toastList:GetChildren()) do
		if c:IsA("Frame") then
			table.insert(items, c)
		end
	end
	if #items >= 4 then
		table.sort(items, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		items[1]:Destroy()
	end
	local f = new("Frame", {
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = COLORS.panel,
		BackgroundTransparency = 0.15,
		LayoutOrder = toastOrder,
	}, toastList)
	corner(f, 6)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, f)
	local l = textLabel(f, {
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		TextSize = 17,
		TextColor3 = TOAST_COLORS[kind] or COLORS.white,
		Text = text,
	})
	task.delay(3.2, function()
		if f.Parent then
			TweenService:Create(f, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(l, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			Debris:AddItem(f, 0.45)
		end
	end)
end
R.Toast.OnClientEvent:Connect(function(text, kind)
	toast(text, kind)
	if kind == "bad" then
		playUI("ui", 0.4, 0.7)
	end
end)

--------------------------------------------------------------------------------
-- 遊び方（最初に出る）
--------------------------------------------------------------------------------
local guide = new("Frame", {
	Size = UDim2.fromOffset(470, 330),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = COLORS.panel,
	BackgroundTransparency = 0.08,
}, gui)
corner(guide, 8)
new("Frame", { Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = COLORS.red, BorderSizePixel = 0 }, guide)
textLabel(guide, {
	Position = UDim2.fromOffset(20, 14),
	Size = UDim2.fromOffset(400, 30),
	Font = Enum.Font.GothamBlack,
	TextSize = 24,
	Text = "HOW TO RISE IN THE FAMILY",
})
textLabel(guide, {
	Position = UDim2.fromOffset(20, 50),
	Size = UDim2.fromOffset(430, 220),
	TextSize = 14,
	TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Top,
	LineHeight = 1.12,
	Text = "1. Beat the thugs (チンピラ) at the street stalls.\n"
		.. "2. Claim the stall as your turf. Protection money piles up — come back and collect it.\n"
		.. "3. Talk to your superior at your office to get promoted. Your office grows.\n"
		.. "4. Watch out: the Kurogane-gumi (黒鉄組) raid your safe and attack your turf!\n"
		.. "5. From 兄貴分: hire kobun (子分) from your boss. They follow you and fight.\n"
		.. "6. Walk up to another player and hold G to offer the sakazuki (盃): sworn brothers can't fight each other and earn more on joint jobs.\n\n"
		.. "Click/tap: attack  ·  Q: dash  ·  F: parry (katana)  ·  R: reload",
})
local guideClose = button(guide, {
	Size = UDim2.fromOffset(140, 38),
	Position = UDim2.new(0.5, -70, 1, -50),
	Text = "GOT IT",
})
guideClose.Activated:Connect(function()
	guide.Visible = false
	playUI("ui", 0.5)
end)

--------------------------------------------------------------------------------
-- 突撃の警報
--------------------------------------------------------------------------------
local raidBanner = new("Frame", {
	Size = UDim2.fromOffset(480, 50),
	Position = UDim2.new(0.5, -240, 0, 14),
	BackgroundColor3 = Color3.fromRGB(150, 15, 20),
	Visible = false,
}, gui)
corner(raidBanner, 6)
local raidText = textLabel(raidBanner, {
	Size = UDim2.fromScale(1, 1),
	Font = Enum.Font.GothamBlack,
	TextSize = 22,
	TextXAlignment = Enum.TextXAlignment.Center,
	Text = "",
})
local raidState = "idle"
R.Raid.OnClientEvent:Connect(function(stateName, a, b)
	raidState = stateName
	if stateName == "warning" then
		raidBanner.Visible = true
		local endT = os.clock() + a
		task.spawn(function()
			local flip = false
			local beat = 0
			while raidState == "warning" and os.clock() < endT do
				raidText.Text = Text.raidWarning:format(math.ceil(endT - os.clock()))
				flip = not flip
				raidBanner.BackgroundColor3 = flip and Color3.fromRGB(200, 20, 30) or Color3.fromRGB(110, 10, 15)
				-- 新しい警報（3秒の半鐘）は3秒ごと、標準の音は短いので0.5秒ごと
				if not hasAudio("alarm") then
					playUI("alarm", 0.55, flip and 1.15 or 0.93)
				elseif beat % 6 == 0 then
					playUI("alarm", 0.5)
				end
				beat += 1
				task.wait(0.5)
			end
		end)
	elseif stateName == "started" then
		raidBanner.Visible = true
		raidBanner.BackgroundColor3 = Color3.fromRGB(150, 15, 20)
		raidText.Text = "RAID!  Protect your safe!"
		toast(Text.raidStarted, "bad")
	elseif stateName == "ended" then
		raidBanner.Visible = false
		if a == "defended" then
			toast(Text.raidDefended:format(Config.FormatMoney(b)), "good")
			playUI("claim", 0.7)
		elseif a == "stolen" then
			toast(Text.raidStolen:format(Config.FormatMoney(b)), "bad")
		else
			toast(Text.raidLeft, "info")
		end
	end
end)

--------------------------------------------------------------------------------
-- 出世の演出（上下に黒い帯 + 大きな漢字）
--------------------------------------------------------------------------------
local promoLayer =
	new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 20 }, gui)
local barTop = new("Frame", {
	Size = UDim2.new(1, 0, 0.14, 0),
	Position = UDim2.new(0, 0, -0.14, 0),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BorderSizePixel = 0,
	ZIndex = 20,
}, promoLayer)
local barBottom = new("Frame", {
	Size = UDim2.new(1, 0, 0.14, 0),
	Position = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BorderSizePixel = 0,
	ZIndex = 20,
}, promoLayer)
local promoSmall = textLabel(promoLayer, {
	Size = UDim2.new(1, 0, 0, 30),
	Position = UDim2.new(0, 0, 0.36, 0),
	TextXAlignment = Enum.TextXAlignment.Center,
	Font = Enum.Font.GothamBlack,
	TextSize = 24,
	TextColor3 = COLORS.gold,
	Text = Text.promoted,
	ZIndex = 21,
})
local promoBig = textLabel(promoLayer, {
	Size = UDim2.new(1, 0, 0, 110),
	Position = UDim2.new(0, 0, 0.41, 0),
	TextXAlignment = Enum.TextXAlignment.Center,
	Font = Enum.Font.Antique,
	TextSize = 100,
	TextStrokeTransparency = 0.2,
	Text = "",
	ZIndex = 21,
})
local promoSub = textLabel(promoLayer, {
	Size = UDim2.new(1, 0, 0, 30),
	Position = UDim2.new(0, 0, 0.41, 116),
	TextXAlignment = Enum.TextXAlignment.Center,
	TextSize = 20,
	TextColor3 = COLORS.gray,
	Text = "",
	ZIndex = 21,
})
R.Promoted.OnClientEvent:Connect(function(rank)
	local rd = Config.Ranks[rank]
	promoBig.Text = rd.kanji
	promoSub.Text = rd.id .. "   ·   protection money ×" .. tostring(rd.mult)
	promoLayer.Visible = true
	for _, l in ipairs({ promoSmall, promoBig, promoSub }) do
		l.TextTransparency = 1
		TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	end
	TweenService:Create(barTop, TweenInfo.new(0.4), { Position = UDim2.new(0, 0, 0, 0) }):Play()
	TweenService:Create(barBottom, TweenInfo.new(0.4), { Position = UDim2.new(0, 0, 0.86, 0) }):Play()
	playUI("rankup", 0.8)
	task.delay(2.8, function()
		for _, l in ipairs({ promoSmall, promoBig, promoSub }) do
			TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		end
		TweenService:Create(barTop, TweenInfo.new(0.5), { Position = UDim2.new(0, 0, -0.14, 0) }):Play()
		TweenService:Create(barBottom, TweenInfo.new(0.5), { Position = UDim2.new(0, 0, 1, 0) }):Play()
		task.wait(0.55)
		promoLayer.Visible = false
	end)
end)

--------------------------------------------------------------------------------
-- 盃（同盟）: 申し込み・儀式・裏切り・兄弟分パネル
--------------------------------------------------------------------------------
local invite = new("Frame", {
	Size = UDim2.fromOffset(440, 196),
	Position = UDim2.new(0.5, 0, 0, 120),
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundColor3 = COLORS.panel,
	BackgroundTransparency = 0.05,
	Visible = false,
	ZIndex = 15,
}, gui)
corner(invite, 8)
new("Frame", { Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = COLORS.gold, BorderSizePixel = 0, ZIndex = 15 }, invite)
textLabel(invite, {
	Position = UDim2.fromOffset(18, 10),
	Size = UDim2.fromOffset(60, 60),
	Font = Enum.Font.Antique,
	TextSize = 54,
	TextColor3 = COLORS.gold,
	Text = "盃",
	ZIndex = 15,
})
local iTitle = textLabel(invite, {
	Position = UDim2.fromOffset(86, 14),
	Size = UDim2.fromOffset(340, 26),
	TextSize = 20,
	Font = Enum.Font.GothamBlack,
	Text = "",
	ZIndex = 15,
})
textLabel(invite, {
	Position = UDim2.fromOffset(86, 42),
	Size = UDim2.fromOffset(340, 74),
	TextSize = 14,
	Font = Enum.Font.Gotham,
	TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextColor3 = COLORS.gray,
	Text = "Sworn brothers can't hurt each other or take each other's turf. Crack the Kurogane safe together for +30% each. Max one brother.",
	ZIndex = 15,
})
local iAccept = button(invite, {
	Position = UDim2.fromOffset(18, 132),
	Size = UDim2.fromOffset(196, 46),
	BackgroundColor3 = Color3.fromRGB(150, 110, 30),
	Text = "ACCEPT",
	ZIndex = 15,
})
local iDecline = button(invite, {
	Position = UDim2.fromOffset(226, 132),
	Size = UDim2.fromOffset(196, 46),
	BackgroundColor3 = Color3.fromRGB(60, 60, 66),
	Text = "DECLINE",
	ZIndex = 15,
})
local inviteToken = 0
local function closeInvite(answer)
	if not invite.Visible then
		return
	end
	invite.Visible = false
	inviteToken += 1
	if answer then
		R.Sakazuki:FireServer(answer)
	end
	playUI("ui", 0.5)
end
iAccept.Activated:Connect(function()
	closeInvite("accept")
end)
iDecline.Activated:Connect(function()
	closeInvite("decline")
end)

-- 儀式（3秒のカットシーン）
local cere = new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 30,
}, gui)
local cTop = new("Frame", {
	Size = UDim2.new(1, 0, 0.16, 0),
	Position = UDim2.new(0, 0, -0.16, 0),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BorderSizePixel = 0,
	ZIndex = 31,
}, cere)
local cBottom = new("Frame", {
	Size = UDim2.new(1, 0, 0.16, 0),
	Position = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BorderSizePixel = 0,
	ZIndex = 31,
}, cere)
-- 朱塗りの盃（円）
local cup = new("Frame", {
	Size = UDim2.fromOffset(150, 150),
	Position = UDim2.fromScale(0.5, 0.47),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = Color3.fromRGB(170, 25, 30),
	BackgroundTransparency = 1,
	ZIndex = 31,
}, cere)
new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, cup)
local cupStroke = new("UIStroke", { Color = COLORS.gold, Thickness = 4, Transparency = 1 }, cup)
local cKanji = textLabel(cere, {
	Size = UDim2.fromOffset(150, 150),
	Position = UDim2.fromScale(0.5, 0.47),
	AnchorPoint = Vector2.new(0.5, 0.5),
	TextXAlignment = Enum.TextXAlignment.Center,
	Font = Enum.Font.Antique,
	TextSize = 96,
	TextColor3 = COLORS.gold,
	TextTransparency = 1,
	Text = "盃",
	ZIndex = 32,
})
local cLeft = textLabel(cere, {
	Size = UDim2.fromOffset(300, 60),
	Position = UDim2.new(0.5, -110, 0.47, 0),
	AnchorPoint = Vector2.new(1, 0.5),
	TextXAlignment = Enum.TextXAlignment.Right,
	Font = Enum.Font.Antique,
	TextSize = 46,
	TextTransparency = 1,
	TextStrokeTransparency = 1,
	Text = "",
	ZIndex = 32,
})
local cRight = textLabel(cere, {
	Size = UDim2.fromOffset(300, 60),
	Position = UDim2.new(0.5, 110, 0.47, 0),
	AnchorPoint = Vector2.new(0, 0.5),
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.Antique,
	TextSize = 46,
	TextTransparency = 1,
	TextStrokeTransparency = 1,
	Text = "",
	ZIndex = 32,
})
local cSub = textLabel(cere, {
	Size = UDim2.new(1, 0, 0, 30),
	Position = UDim2.new(0, 0, 0.47, 96),
	TextXAlignment = Enum.TextXAlignment.Center,
	TextSize = 20,
	TextColor3 = COLORS.gray,
	TextTransparency = 1,
	Text = "",
	ZIndex = 32,
})
local function fadeCeremony(visible, time)
	local tr = visible and 0 or 1
	local ti = TweenInfo.new(time)
	TweenService:Create(cere, ti, { BackgroundTransparency = visible and 0.45 or 1 }):Play()
	TweenService:Create(cup, ti, { BackgroundTransparency = visible and 0.05 or 1 }):Play()
	TweenService:Create(cupStroke, ti, { Transparency = tr }):Play()
	for _, l in ipairs({ cKanji, cLeft, cRight, cSub }) do
		TweenService:Create(l, ti, { TextTransparency = tr, TextStrokeTransparency = visible and 0.4 or 1 }):Play()
	end
	TweenService:Create(cTop, ti, { Position = UDim2.new(0, 0, visible and 0 or -0.16, 0) }):Play()
	TweenService:Create(cBottom, ti, { Position = UDim2.new(0, 0, visible and 0.84 or 1, 0) }):Play()
end
local function playCeremony(big, left, right, sub, color)
	cKanji.Text = big
	cKanji.TextColor3 = color or COLORS.gold
	cup.BackgroundColor3 = big == "盃" and Color3.fromRGB(170, 25, 30) or Color3.fromRGB(40, 0, 0)
	cLeft.Text = left.family
	cLeft.TextColor3 = left.color
	cRight.Text = right.family
	cRight.TextColor3 = right.color
	cSub.Text = sub
	cere.Visible = true
	fadeCeremony(true, 0.45)
	task.delay(2.6, function()
		fadeCeremony(false, 0.45)
		task.wait(0.5)
		cere.Visible = false
	end)
end

-- 兄弟分パネル（左の情報パネルの下）
local allyPanel = new("Frame", {
	Size = UDim2.fromOffset(290, 40),
	Position = UDim2.new(0, 12, 0.26, 160),
	BackgroundColor3 = COLORS.panel,
	BackgroundTransparency = 0.25,
	Visible = false,
}, gui)
corner(allyPanel, 6)
new("Frame", { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = COLORS.gold, BorderSizePixel = 0 }, allyPanel)
local allyLabel = textLabel(allyPanel, {
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.fromOffset(190, 40),
	TextSize = 15,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Text = "",
})
local breakBtn = button(allyPanel, {
	Position = UDim2.new(1, -82, 0, 6),
	Size = UDim2.fromOffset(74, 28),
	TextSize = 12,
	BackgroundColor3 = Color3.fromRGB(90, 30, 34),
	Text = "BETRAY",
})
local breakArmedUntil = 0
breakBtn.Activated:Connect(function()
	if os.clock() < breakArmedUntil then
		breakArmedUntil = 0
		breakBtn.Text = "BETRAY"
		R.Sakazuki:FireServer("break")
	else
		breakArmedUntil = os.clock() + 3
		breakBtn.Text = "SURE?"
		playUI("ui", 0.5, 0.8)
		task.delay(3, function()
			if breakArmedUntil ~= 0 and os.clock() >= breakArmedUntil then
				breakBtn.Text = "BETRAY"
			end
		end)
	end
end)
local function refreshAllyPanel()
	local id = player:GetAttribute("AllyUserId") or 0
	local ally = id ~= 0 and Players:GetPlayerByUserId(id) or nil
	allyPanel.Visible = ally ~= nil
	if ally then
		allyLabel.Text = "盃  " .. (ally:GetAttribute("FamilyKanji") or "") .. "  " .. ally.DisplayName
		allyLabel.TextColor3 = ally:GetAttribute("FamilyColor") or COLORS.gold
	end
end
player:GetAttributeChangedSignal("AllyUserId"):Connect(refreshAllyPanel)
refreshAllyPanel()

R.Sakazuki.OnClientEvent:Connect(function(kind, d)
	if kind == "invite" then
		iTitle.Text = d.from.family .. "  " .. d.from.name .. " offers the sakazuki"
		iTitle.TextColor3 = d.from.color
		invite.Visible = true
		playUI("hyoshigi", 0.7)
		inviteToken += 1
		local my = inviteToken
		task.delay(d.time or 15, function()
			if inviteToken == my then
				closeInvite("decline")
			end
		end)
	elseif kind == "ceremony" then
		closeInvite(nil)
		playCeremony("盃", d.a, d.b, "兄弟の盃   ·   SWORN BROTHERS", COLORS.gold)
		playUI("claim", 0.75)
	elseif kind == "betrayed" then
		local me = {
			family = player:GetAttribute("FamilyKanji") or "",
			color = player:GetAttribute("FamilyColor") or COLORS.white,
		}
		playCeremony("裏", d.by, me, "BETRAYED   ·   The sakazuki is broken.", COLORS.bad)
		playUI("heavy_hit", 0.8, 0.8)
		shake(0.8)
	elseif kind == "broken" then
		toast("You broke the sakazuki. They will remember.", "bad")
	end
end)

--------------------------------------------------------------------------------
-- 街のイベント（右上のバナー）
--------------------------------------------------------------------------------
local eventBanner = new("Frame", {
	Size = UDim2.fromOffset(330, 74),
	Position = UDim2.new(1, -342, 0, 64),
	BackgroundColor3 = COLORS.panel,
	BackgroundTransparency = 0.15,
	Visible = false,
}, gui)
corner(eventBanner, 6)
local eventStripe =
	new("Frame", { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = COLORS.gold, BorderSizePixel = 0 }, eventBanner)
local eventKanji = textLabel(eventBanner, {
	Position = UDim2.fromOffset(12, 6),
	Size = UDim2.fromOffset(82, 62),
	Font = Enum.Font.Antique,
	TextSize = 44,
	TextScaled = true,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = COLORS.gold,
	Text = "",
})
local eventTitle = textLabel(eventBanner, {
	Position = UDim2.fromOffset(102, 6),
	Size = UDim2.fromOffset(170, 22),
	Font = Enum.Font.GothamBlack,
	TextSize = 17,
	Text = "",
})
local eventTimer = textLabel(eventBanner, {
	Position = UDim2.fromOffset(262, 6),
	Size = UDim2.fromOffset(58, 22),
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextColor3 = COLORS.gold,
	Text = "",
})
local eventDesc = textLabel(eventBanner, {
	Position = UDim2.fromOffset(102, 28),
	Size = UDim2.fromOffset(218, 42),
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextColor3 = Color3.fromRGB(210, 210, 210),
	Text = "",
})
local eventEndsAt = 0
local eventId = nil
local eventMarker = nil
local function hideEvent()
	eventBanner.Visible = false
	eventId = nil
	musicMood.danger = false
	if eventMarker then
		eventMarker:Destroy()
		eventMarker = nil
	end
end
R.Event.OnClientEvent:Connect(function(kind, d)
	if kind == "start" then
		eventId = d.id
		eventEndsAt = os.clock() + (d.time or 60)
		local danger = d.id == "ShopRaid"
		local color = danger and COLORS.bad or COLORS.gold
		eventStripe.BackgroundColor3 = color
		eventKanji.TextColor3 = color
		eventKanji.Text = d.kanji or ""
		eventTitle.Text = d.title or ""
		eventDesc.Text = d.desc or ""
		eventBanner.Visible = true
		eventBanner.Position = UDim2.new(1, 20, 0, 64)
		TweenService:Create(eventBanner, TweenInfo.new(0.35, Enum.EasingStyle.Back), {
			Position = UDim2.new(1, -342, 0, 64),
		}):Play()
		playUI(danger and "alarm" or "hyoshigi", 0.6)
		musicMood.danger = danger
		if eventMarker then
			eventMarker:Destroy()
			eventMarker = nil
		end
		if d.pos then
			local a = Instance.new("Attachment")
			a.WorldPosition = d.pos + Vector3.new(0, 6, 0)
			a.Parent = workspace.Terrain
			local bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(90, 44)
			bb.AlwaysOnTop = true
			bb.LightInfluence = 0
			bb.Adornee = a
			bb.Parent = a
			textLabel(bb, {
				Size = UDim2.fromScale(1, 1),
				Font = Enum.Font.Antique,
				TextScaled = true,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextColor3 = COLORS.bad,
				TextStrokeTransparency = 0.2,
				Text = "殴込!",
			})
			eventMarker = a
		end
	elseif kind == "end" then
		if d.id == eventId then
			hideEvent()
		end
	end
end)
RunService.Heartbeat:Connect(function()
	if eventBanner.Visible then
		local left = math.max(0, eventEndsAt - os.clock())
		eventTimer.Text = string.format("%d:%02d", math.floor(left / 60), math.floor(left % 60))
		if left <= 0 then
			hideEvent()
		end
	end
end)

--------------------------------------------------------------------------------
-- 上の人との会話画面
--------------------------------------------------------------------------------
local dialog = new("Frame", {
	Size = UDim2.fromOffset(470, 300),
	Position = UDim2.fromScale(0.5, 0.55),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = COLORS.panel,
	BackgroundTransparency = 0.05,
	Visible = false,
}, gui)
corner(dialog, 8)
new("Frame", { Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = COLORS.red, BorderSizePixel = 0 }, dialog)
local dTitle = textLabel(dialog, {
	Position = UDim2.fromOffset(20, 12),
	Size = UDim2.fromOffset(430, 40),
	Font = Enum.Font.Antique,
	TextSize = 34,
	Text = "",
})
local dLine = textLabel(dialog, {
	Position = UDim2.fromOffset(20, 56),
	Size = UDim2.fromOffset(430, 64),
	TextSize = 16,
	TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Top,
	Font = Enum.Font.Gotham,
	Text = "",
})
local dTrial = textLabel(dialog, { Position = UDim2.fromOffset(20, 128), Size = UDim2.fromOffset(430, 24), Text = "" })
local dCost = textLabel(dialog, { Position = UDim2.fromOffset(20, 156), Size = UDim2.fromOffset(430, 24), Text = "" })
local dMsg = textLabel(dialog, {
	Position = UDim2.fromOffset(20, 186),
	Size = UDim2.fromOffset(430, 22),
	TextSize = 14,
	TextColor3 = COLORS.bad,
	Text = "",
})
local dPromote = button(dialog, {
	Size = UDim2.fromOffset(260, 44),
	Position = UDim2.new(0, 20, 1, -64),
	Text = "",
})
local dClose = button(dialog, {
	Size = UDim2.fromOffset(150, 44),
	Position = UDim2.new(1, -170, 1, -64),
	BackgroundColor3 = Color3.fromRGB(60, 60, 66),
	Text = "LEAVE",
})
dClose.Activated:Connect(function()
	dialog.Visible = false
end)
local promoting = false
dPromote.Activated:Connect(function()
	if promoting or not dPromote.Active then
		return
	end
	promoting = true
	local ok, msg = R.Promote:InvokeServer()
	promoting = false
	if ok then
		dialog.Visible = false
	else
		dMsg.Text = msg or ""
	end
end)

local function setButtonEnabled(b, on)
	b.Active = on
	b.AutoButtonColor = on
	b.BackgroundColor3 = on and COLORS.red or Color3.fromRGB(70, 50, 52)
	b.TextColor3 = on and COLORS.white or COLORS.gray
end

-- 話しかけて開いた画面（会話・店）は、その場から離れたら自動で閉じる
local talkAt: Vector3? = nil
local TALK_LEAVE = 12
local function markTalk()
	local ch = player.Character
	local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	talkAt = r and r.Position or nil
end

R.Dialog.OnClientEvent:Connect(function(d)
	dialog.Visible = true
	markTalk()
	dMsg.Text = ""
	dTitle.Text = d.mentor or ""
	dLine.Text = "“" .. (d.line or "") .. "”"
	if d.done or d.comingSoon then
		dTrial.Text = d.comingSoon and Text.comingSoon or ""
		dTrial.TextColor3 = COLORS.gray
		dCost.Text = ""
		dPromote.Visible = false
		return
	end
	dPromote.Visible = true
	local trialOK = d.have >= d.need
	local moneyOK = d.money >= d.cost
	dTrial.Text = string.format("%s  Trial: %s  (%d/%d)", trialOK and "✔" or "✖", d.trialText, d.have, d.need)
	dTrial.TextColor3 = trialOK and COLORS.good or COLORS.bad
	dCost.Text =
		string.format("%s  Tribute to the family: ¥%s", moneyOK and "✔" or "✖", Config.FormatMoney(d.cost))
	dCost.TextColor3 = moneyOK and COLORS.good or COLORS.bad
	dPromote.Text = string.format("→ %s  ", d.nextKanji) .. Text.promote:format(Config.FormatMoney(d.cost))
	dPromote.TextSize = 15
	setButtonEnabled(dPromote, trialOK and moneyOK)
end)

--------------------------------------------------------------------------------
-- 店の画面
--------------------------------------------------------------------------------
local shopFrame = new("Frame", {
	Size = UDim2.fromOffset(470, 420),
	Position = UDim2.fromScale(0.5, 0.55),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = COLORS.panel,
	BackgroundTransparency = 0.05,
	Visible = false,
}, gui)
corner(shopFrame, 8)
new("Frame", { Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = COLORS.gold, BorderSizePixel = 0 }, shopFrame)
local sTitle = textLabel(shopFrame, {
	Position = UDim2.fromOffset(20, 12),
	Size = UDim2.fromOffset(430, 40),
	Font = Enum.Font.Antique,
	TextSize = 32,
	Text = "",
})
local sMsg = textLabel(shopFrame, {
	Position = UDim2.new(0, 20, 1, -64),
	Size = UDim2.fromOffset(280, 22),
	TextSize = 14,
	Text = "",
})
local sList = new("ScrollingFrame", {
	Position = UDim2.fromOffset(20, 60),
	Size = UDim2.new(0, 436, 1, -134),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
}, shopFrame)
new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, sList)
local sClose = button(shopFrame, {
	Size = UDim2.fromOffset(130, 40),
	Position = UDim2.new(1, -150, 1, -56),
	BackgroundColor3 = Color3.fromRGB(60, 60, 66),
	Text = "CLOSE",
})
sClose.Activated:Connect(function()
	shopFrame.Visible = false
end)

local renderShop
local buying = false
renderShop = function(view)
	sTitle.Text = view.kanji .. "  " .. view.title
	for _, c in ipairs(sList:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for i, item in ipairs(view.items) do
		local row = new("Frame", {
			Size = UDim2.new(1, -8, 0, 56),
			BackgroundColor3 = Color3.fromRGB(28, 28, 32),
			LayoutOrder = i,
		}, sList)
		corner(row, 6)
		textLabel(row, {
			Position = UDim2.fromOffset(12, 4),
			Size = UDim2.fromOffset(280, 24),
			TextSize = 18,
			Text = item.kanji .. "  " .. item.name,
		})
		textLabel(row, {
			Position = UDim2.fromOffset(12, 28),
			Size = UDim2.fromOffset(290, 22),
			TextSize = 12,
			Font = Enum.Font.Gotham,
			TextColor3 = COLORS.gray,
			TextWrapped = true,
			Text = item.desc,
		})
		local label
		if item.status == "owned" then
			label = "OWNED"
		elseif item.status == "locked" then
			label = item.note
		else
			label = "¥" .. Config.FormatMoney(item.price) .. (item.sale and "  SALE" or "")
		end
		local b = button(row, {
			Size = UDim2.fromOffset(112, 40),
			Position = UDim2.new(1, -120, 0, 8),
			TextSize = 15,
			Text = label,
		})
		setButtonEnabled(b, item.status == "ok")
		if item.status == "poor" then
			b.Text = "¥" .. Config.FormatMoney(item.price)
		end
		b.Activated:Connect(function()
			if buying or item.status ~= "ok" then
				return
			end
			buying = true
			local ok, msg, newView = R.Buy:InvokeServer(view.id, item.id)
			buying = false
			sMsg.Text = msg or ""
			sMsg.TextColor3 = ok and COLORS.good or COLORS.bad
			if ok then
				playUI("cash", 0.6, 1.08)
			end
			if newView then
				renderShop(newView)
			end
		end)
	end
end
R.OpenShop.OnClientEvent:Connect(function(view)
	sMsg.Text = ""
	renderShop(view)
	shopFrame.Visible = true
	dialog.Visible = false
	markTalk()
end)
RunService.Heartbeat:Connect(function()
	if not talkAt or not (dialog.Visible or shopFrame.Visible) then
		talkAt = nil
		return
	end
	local ch = player.Character
	local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not r or (r.Position - talkAt).Magnitude > TALK_LEAVE then
		dialog.Visible = false
		shopFrame.Visible = false
		talkAt = nil
	end
end)

--------------------------------------------------------------------------------
-- ProximityPrompt を自分に関係あるものだけ表示する
--------------------------------------------------------------------------------
local prompts = {}
local function refreshPrompt(pp)
	local enabled = true
	local owner = pp:GetAttribute("OwnerUserId")
	if owner ~= nil and owner ~= player.UserId then
		enabled = false
	end
	local hide = pp:GetAttribute("HideForUserId")
	if hide ~= nil and hide == player.UserId then
		enabled = false
	end
	local carry = (player:GetAttribute("CarryLoot") or 0) > 0
	if pp:GetAttribute("CarryOnly") and not carry then
		enabled = false
	end
	if pp:GetAttribute("NoCarry") and carry then
		enabled = false
	end
	local myAlly = player:GetAttribute("AllyUserId") or 0
	if pp:GetAttribute("NoAllyOnly") and myAlly ~= 0 then
		enabled = false
	end
	local allyOf = pp:GetAttribute("HideForAllyOf")
	if allyOf ~= nil and allyOf ~= 0 and allyOf == myAlly then
		enabled = false
	end
	pp.Enabled = enabled
end
local function trackPrompt(pp)
	if prompts[pp] then
		return
	end
	prompts[pp] = true
	refreshPrompt(pp)
	pp.AttributeChanged:Connect(function()
		refreshPrompt(pp)
	end)
	pp.AncestryChanged:Connect(function(_, parent)
		if not parent then
			prompts[pp] = nil
		end
	end)
end
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("ProximityPrompt") then
		trackPrompt(d)
	end
end
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("ProximityPrompt") then
		trackPrompt(d)
	end
end)

player.AttributeChanged:Connect(function(name)
	refreshHUD()
	refreshWeaponPanel()
	if name == "CarryLoot" or name == "AllyUserId" then
		for pp in pairs(prompts) do
			refreshPrompt(pp)
		end
	end
end)

--------------------------------------------------------------------------------
-- 画面のふちの赤み（殴られたとき）・スピード線（踏み込み）・色が抜ける演出（受け流し）
--------------------------------------------------------------------------------
local hurtEdges = {}
for _, spec in ipairs({
	{ UDim2.new(1, 0, 0.22, 0), UDim2.new(0, 0, 0, 0), 90 },
	{ UDim2.new(1, 0, 0.22, 0), UDim2.new(0, 0, 0.78, 0), 270 },
	{ UDim2.new(0.18, 0, 1, 0), UDim2.new(0, 0, 0, 0), 0 },
	{ UDim2.new(0.18, 0, 1, 0), UDim2.new(0.82, 0, 0, 0), 180 },
}) do
	local f = new("Frame", {
		Name = "HurtEdge",
		Size = spec[1],
		Position = spec[2],
		BackgroundColor3 = Color3.fromRGB(150, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 0,
	}, gui)
	new("UIGradient", {
		Rotation = spec[3],
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
	}, f)
	table.insert(hurtEdges, f)
end
local speedLines = {}
for i = 1, 16 do
	local a = (i - 1) / 16 * math.pi * 2 + (i % 2) * 0.12
	local r = 0.36 + (i % 3) * 0.05
	table.insert(
		speedLines,
		new("Frame", {
			Name = "SpeedLine",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + math.cos(a) * r, 0.5 + math.sin(a) * r * 1.1),
			Size = UDim2.fromOffset(150 + (i % 4) * 40, 2 + i % 2),
			Rotation = math.deg(a),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 0,
		}, gui)
	)
end
local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "MafiaCombatGrade"
grade.Parent = Lighting

--------------------------------------------------------------------------------
-- 安全地帯の表示・リロード表示の戻し
--------------------------------------------------------------------------------
local safeCheck = 0
RunService.RenderStepped:Connect(function(dt)
	safeCheck += dt
	if safeCheck > 0.4 then
		safeCheck = 0
		local root = getRoot()
		safeTag.Visible = root ~= nil and Config.IsSafeZone(root.Position)
		if os.clock() >= reloadingUntil and weaponHint.Text == "RELOADING..." then
			refreshWeaponPanel()
		end
	end
end)

--------------------------------------------------------------------------------
-- 演出（火花・数字・銃の光）
--------------------------------------------------------------------------------
local function fxPart(size, cf, color, shape)
	local p = Instance.new("Part")
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Parent = fxFolder
	return p
end

local function spark(pos, heavy, color)
	color = color or Color3.fromRGB(255, 230, 160)
	local ball = fxPart(Vector3.one * 0.6, CFrame.new(pos), Color3.new(1, 1, 1), Enum.PartType.Ball)
	TweenService:Create(ball, TweenInfo.new(0.16), {
		Size = Vector3.one * (heavy and 4.5 or 2.6),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ball, 0.2)
	for _ = 1, heavy and 9 or 5 do
		local dir = Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5)
		if dir.Magnitude < 0.05 then
			dir = Vector3.yAxis
		end
		dir = dir.Unit
		local s = fxPart(Vector3.new(0.14, 0.14, 1), CFrame.lookAt(pos, pos + dir), color)
		TweenService:Create(s, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.lookAt(pos + dir * (heavy and 4 or 2.6), pos + dir * 6),
			Size = Vector3.new(0.05, 0.05, 0.3),
			Transparency = 1,
		}):Play()
		Debris:AddItem(s, 0.25)
	end
	if heavy then
		local ring = fxPart(
			Vector3.new(0.2, 1, 1),
			CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2),
			color,
			Enum.PartType.Cylinder
		)
		TweenService:Create(ring, TweenInfo.new(0.25), { Size = Vector3.new(0.2, 9, 9), Transparency = 1 }):Play()
		Debris:AddItem(ring, 0.3)
	end
end

local function floatText(pos, text, color, size)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 50)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.StudsOffset = Vector3.new(math.random() - 0.5, 2, 0)
	bb.Adornee = a
	bb.Parent = a
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBlack
	l.TextSize = size or 26
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.2
	l.Text = text
	l.Parent = bb
	TweenService:Create(bb, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = bb.StudsOffset + Vector3.new(0, 2.5, 0),
	}):Play()
	TweenService:Create(l, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(a, 0.9)
end

-- 敵の攻撃の予兆：頭の上が一瞬赤く光る（日本刀の受け流しの合図）
local function watchTelegraph(model)
	if not model:IsA("Model") then
		return
	end
	model:GetAttributeChangedSignal("AttackAt"):Connect(function()
		local head = model:FindFirstChild("Head")
		local root = getRoot()
		if not head or not root or (head.Position - root.Position).Magnitude > 25 then
			return
		end
		local flash = fxPart(
			Vector3.one * 0.5,
			CFrame.new(head.Position + Vector3.new(0, 1.6, 0)),
			Color3.fromRGB(255, 60, 50),
			Enum.PartType.Ball
		)
		flash.Transparency = 0.1
		TweenService:Create(flash, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.one * 1.6,
			Transparency = 1,
		}):Play()
		Debris:AddItem(flash, 0.35)
	end)
end
for _, m in ipairs(CollectionService:GetTagged("MafiaNPC")) do
	watchTelegraph(m)
end
CollectionService:GetInstanceAddedSignal("MafiaNPC"):Connect(watchTelegraph)

local function tracer(from, to)
	local dist = (to - from).Magnitude
	if dist < 0.1 then
		return
	end
	local t = fxPart(
		Vector3.new(0.12, 0.12, dist),
		CFrame.lookAt(from, to) * CFrame.new(0, 0, -dist / 2),
		Color3.fromRGB(255, 225, 120)
	)
	TweenService:Create(t, TweenInfo.new(0.09), { Transparency = 1, Size = Vector3.new(0.04, 0.04, dist) }):Play()
	Debris:AddItem(t, 0.12)
	local flash = fxPart(Vector3.one * 0.9, CFrame.new(from), Color3.fromRGB(255, 220, 120), Enum.PartType.Ball)
	local l = Instance.new("PointLight")
	l.Range = 12
	l.Brightness = 4
	l.Color = Color3.fromRGB(255, 200, 120)
	l.Parent = flash
	Debris:AddItem(flash, 0.06)
end

local function puff(pos, color)
	for _ = 1, 6 do
		local off = Vector3.new(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5) * 3
		local b =
			fxPart(Vector3.one * 1.5, CFrame.new(pos + off), color or Color3.fromRGB(120, 120, 130), Enum.PartType.Ball)
		b.Material = Enum.Material.SmoothPlastic
		b.Transparency = 0.3
		TweenService:Create(b, TweenInfo.new(0.6), { Size = Vector3.one * 4, Transparency = 1 }):Play()
		Debris:AddItem(b, 0.65)
	end
end

local function charOf(userId)
	local p = Players:GetPlayerByUserId(userId)
	return p and p.Character
end

R.FX.OnClientEvent:Connect(function(kind, d)
	if kind == "hit" then
		local heavy = d.kind == "heavy"
		local color = d.kind == "bullet" and Color3.fromRGB(255, 200, 90)
			or (d.kind == "npc" and Color3.fromRGB(255, 140, 120))
			or Color3.fromRGB(255, 235, 170)
		spark(d.pos, heavy, color)
		local mine = d.by == player.UserId
		local hurtMe = d.to == player.UserId
		floatText(
			d.pos,
			tostring(d.dmg),
			hurtMe and COLORS.bad or (heavy and COLORS.gold or COLORS.white),
			heavy and 34 or 26
		)
		local hitSound = heavy and "heavy_hit"
			or ((d.kind == "Bokuto" or d.kind == "Katana") and "blade_hit")
			or "fist_hit"
		playAt(hitSound, d.pos, heavy and 0.85 or 0.6, d.kind == "bullet" and 1.3 or 1)
		if mine or hurtMe then
			musicMood.combatAt = os.clock()
		end
		if mine and d.kind ~= "bullet" then
			-- 当たった瞬間に一瞬止まる（ヒットストップ）。3発目のしめは止まる時間も揺れも大きく、ぐっと寄る
			local stop = heavy and 0.09 or 0.045
			hitStop(stop)
			if motionFreeze then
				motionFreeze(d.pos, stop)
			end
			shake(heavy and 1.0 or 0.35)
			fovPunch(heavy and -8 or -1.5)
		elseif mine then
			shake(0.2)
		elseif hurtMe then
			shake(heavy and 0.9 or 0.55)
			camFx.hurt = math.min(1, camFx.hurt + 0.45 + (tonumber(d.dmg) or 0) / 40)
		end
	elseif kind == "shot" then
		tracer(d.from, d.to)
		playAt(d.heavy and "revolver" or "pistol", d.from, d.heavy and 1 or 0.8)
		if not d.hit then
			spark(d.to, false, Color3.fromRGB(255, 200, 120))
		end
		if d.userId == player.UserId then
			-- 反動で視点が跳ねる（リボルバーは大きく）
			recoilKick(d.heavy and 0.075 or 0.03)
			shake(d.heavy and 0.45 or 0.2)
			fovPunch(d.heavy and 2.5 or 1)
		end
	elseif kind == "draw" then
		local ch = charOf(d.userId)
		local head = ch and ch:FindFirstChild("Head")
		if head then
			playAt("reload", head.Position, 0.45, 1.5)
		end
	elseif kind == "guard" then
		local ch = charOf(d.userId)
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		if root then
			playAt("draw", root.Position, 0.4, 1.5)
			local arc = fxPart(
				Vector3.new(0.2, 5, 5),
				root.CFrame * CFrame.new(0, 0.5, -1.6) * CFrame.Angles(0, math.pi / 2, 0),
				Color3.fromRGB(190, 220, 255),
				Enum.PartType.Cylinder
			)
			arc.Transparency = 0.55
			TweenService:Create(arc, TweenInfo.new(Config.PARRY_WINDOW), { Transparency = 1 }):Play()
			Debris:AddItem(arc, Config.PARRY_WINDOW + 0.1)
		end
	elseif kind == "parry" then
		spark(d.pos, true, Color3.fromRGB(200, 230, 255))
		spark(d.pos, true, Color3.fromRGB(255, 255, 255))
		playAt("parry", d.pos, 1)
		floatText(d.pos + Vector3.new(0, 1.5, 0), "PARRY", Color3.fromRGB(190, 225, 255), 34)
		if d.to == player.UserId then
			-- 受け流し成功：一瞬スローに見せる（寄る＋色が抜ける）＋高い金属音
			camFx.slowUntil = os.clock() + 0.42
			fovPunch(-10)
			shake(0.5)
			playAt("parry", d.pos, 0.6, 1.3)
		elseif d.by == player.UserId then
			shake(0.7)
		end
	elseif kind == "shotCancel" then
		toast("Knocked off aim!", "bad")
	elseif kind == "reload" then
		reloadingUntil = os.clock() + d.time
		refreshWeaponPanel()
		local root = getRoot()
		if root then
			playAt("reload", root.Position, 0.5)
		end
	elseif kind == "ko" then
		if d.userId == player.UserId then
			floatText(d.pos + Vector3.new(0, 1.5, 0), "+¥" .. Config.FormatMoney(d.amount), COLORS.gold, 30)
			playUI("cash", 0.5, 0.92)
		end
		playAt("ko", d.pos, 0.6)
	elseif kind == "cash" then
		floatText(d.pos + Vector3.new(0, 2, 0), "+¥" .. Config.FormatMoney(d.amount), COLORS.gold, 32)
		playUI("cash", 0.6, 1.04)
	elseif kind == "claim" then
		local ring = fxPart(
			Vector3.new(0.3, 2, 2),
			CFrame.new(d.pos) * CFrame.Angles(0, 0, math.pi / 2),
			d.color,
			Enum.PartType.Cylinder
		)
		TweenService:Create(ring, TweenInfo.new(0.5), { Size = Vector3.new(0.3, 22, 22), Transparency = 1 }):Play()
		Debris:AddItem(ring, 0.55)
		playAt("claim", d.pos, 0.7)
	elseif kind == "alarm" then
		-- 新しい非常ベルは1回で3秒鳴る。標準の音は短いので4回
		for i = 0, hasAudio("alarm") and 0 or 3 do
			task.delay(i * 0.35, function()
				playAt("alarm", d.pos, 0.8, hasAudio("alarm") and 1 or 0.8)
			end)
		end
	elseif kind == "poof" then
		puff(d.pos)
	end
end)

-- 殴られた・撃たれたときに少し飛ばされる
R.Knockback.OnClientEvent:Connect(function(vel)
	local root = getRoot()
	if not root then
		return
	end
	local a = Instance.new("Attachment")
	a.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = a
	lv.MaxForce = 40000
	lv.VectorVelocity = vel
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.Parent = root
	Debris:AddItem(lv, 0.12)
	Debris:AddItem(a, 0.12)
end)

--------------------------------------------------------------------------------
-- 狙い（一番近い敵 / 視点の向き）
--------------------------------------------------------------------------------
local function isHostileModel(m)
	if not m or not m.Parent then
		return false
	end
	local h = m:FindFirstChildOfClass("Humanoid")
	if not h or h.Health <= 0 then
		return false
	end
	if CollectionService:HasTag(m, "MafiaNPC") then
		return m:GetAttribute("Hostile") == true
	end
	local p = Players:GetPlayerFromCharacter(m)
	if p and p ~= player and Config.PVP_ENABLED then
		local r = m:FindFirstChild("HumanoidRootPart")
		local me = getRoot()
		return r ~= nil and me ~= nil and not Config.IsSafeZone(r.Position) and not Config.IsSafeZone(me.Position)
	end
	return false
end

local function candidates()
	local list = CollectionService:GetTagged("MafiaNPC")
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p.Character then
			table.insert(list, p.Character)
		end
	end
	return list
end

-- 近接: 近くて、自分かカメラの向いている方にいる敵
local function pickMeleeTarget(range)
	local me = getRoot()
	if not me then
		return nil
	end
	local look = flat(me.CFrame.LookVector).Unit
	local camLook = flat(workspace.CurrentCamera.CFrame.LookVector)
	camLook = camLook.Magnitude > 0.01 and camLook.Unit or look
	local best, bestScore
	for _, m in ipairs(candidates()) do
		if isHostileModel(m) then
			local r = m:FindFirstChild("HumanoidRootPart")
			if r then
				local off = flat(r.Position - me.Position)
				local d = off.Magnitude
				if d <= range then
					local dir = d > 0.01 and off.Unit or look
					local facing = math.max(dir:Dot(look), dir:Dot(camLook))
					local score = d - facing * 3
					if not bestScore or score < bestScore then
						best, bestScore = m, score
					end
				end
			end
		end
	end
	return best
end

local function faceTarget(m)
	local me = getRoot()
	local r = m and m:FindFirstChild("HumanoidRootPart")
	if me and r then
		local p = Vector3.new(r.Position.X, me.Position.Y, r.Position.Z)
		if (p - me.Position).Magnitude > 0.1 then
			me.CFrame = CFrame.lookAt(me.Position, p)
		end
	end
end

-- 銃: マウス（スマホは画面の真ん中）の方向に近い敵。なければ近くの敵
local function pickGunTarget(range)
	local cam = workspace.CurrentCamera
	local ray, minDot
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		local v = cam.ViewportSize
		ray, minDot = cam:ViewportPointToRay(v.X / 2, v.Y / 2), 0.8
	else
		local m = UserInputService:GetMouseLocation()
		ray, minDot = cam:ViewportPointToRay(m.X, m.Y), 0.94
	end
	local me = getRoot()
	if not me then
		return nil, nil
	end
	local bestCone, bestDot, bestClose, closeDist
	for _, m in ipairs(candidates()) do
		if isHostileModel(m) then
			local r = m:FindFirstChild("HumanoidRootPart")
			local dist = r and (r.Position - me.Position).Magnitude
			if r and dist <= range then
				local dot = (r.Position - ray.Origin).Unit:Dot(ray.Direction.Unit)
				if dot >= minDot and (not bestDot or dot > bestDot) then
					bestCone, bestDot = m, dot
				end
				if dist < 12 and (not closeDist or dist < closeDist) then
					bestClose, closeDist = m, dist
				end
			end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, fxFolder }
	local res = workspace:Raycast(ray.Origin, ray.Direction.Unit * 300, params)
	local aimPos = res and res.Position or (ray.Origin + ray.Direction.Unit * 300)
	return bestCone or bestClose, aimPos
end

--------------------------------------------------------------------------------
-- 攻撃・踏み込み・リロード
--------------------------------------------------------------------------------
local lastSwing, localCombo = 0, 0
local lastShotClient = 0
local lastDash = -10

local function onActivate(tool)
	local id = tool:GetAttribute("WeaponId")
	local w = id and Config.Weapons[id]
	local hum = getHum()
	if not w or not hum or hum.Health <= 0 then
		return
	end
	local t = os.clock()
	if w.melee then
		if t - lastSwing < w.cooldown then
			return
		end
		if t - lastSwing > Config.COMBO_RESET then
			localCombo = 1
		else
			localCombo = localCombo % #w.damage + 1
		end
		lastSwing = t
		local target = pickMeleeTarget(w.range + 1.5)
		if target then
			faceTarget(target)
			setFocus(target)
		end
		-- 振りの動き（自分の画面ではクリックした瞬間に動かす。他の人の画面には SwingAt で伝わる）
		if motionOwnSwing then
			motionOwnSwing(localCombo, localCombo == #w.damage)
		end
		local root = getRoot()
		if root then
			playAt(id == "Fists" and "fist_swing" or "blade_swing", root.Position, 0.45, 1 + localCombo * 0.04)
		end
		R.Attack:FireServer(id, target)
	else
		if t - lastShotClient < w.cooldown then
			return
		end
		if t - lastShotClient > 1.5 then
			-- 構え（サーバー側で 0.3 秒待つ）
			lastShotClient = t + w.drawTime
		else
			lastShotClient = t
		end
		local target, aimPos = pickGunTarget(w.range)
		if target then
			faceTarget(target)
			setFocus(target)
		elseif aimPos then
			local root = getRoot()
			if root then
				local p = Vector3.new(aimPos.X, root.Position.Y, aimPos.Z)
				if (p - root.Position).Magnitude > 1 then
					root.CFrame = CFrame.lookAt(root.Position, p)
				end
			end
		end
		R.Shoot:FireServer(id, target, aimPos)
	end
end

local function dash()
	local w = equipped and Config.Weapons[equipped:GetAttribute("WeaponId")]
	if not w or not w.dash then
		return
	end
	local root, hum = getRoot(), getHum()
	if not root or not hum or hum.Health <= 0 then
		return
	end
	if os.clock() - lastDash < Config.DASH_COOLDOWN then
		return
	end
	lastDash = os.clock()
	local target = pickMeleeTarget(22)
	local dir, duration
	if target then
		local off = flat(target.HumanoidRootPart.Position - root.Position)
		dir = off.Magnitude > 0.1 and off.Unit or flat(root.CFrame.LookVector).Unit
		duration = math.clamp((off.Magnitude - 4) / Config.DASH_SPEED, 0.04, 0.2)
		faceTarget(target)
	else
		dir = flat(root.CFrame.LookVector).Unit
		duration = 0.16
	end
	local a = Instance.new("Attachment")
	a.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = a
	lv.MaxForce = 1000000
	lv.VectorVelocity = dir * Config.DASH_SPEED
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.Parent = root
	Debris:AddItem(lv, duration)
	Debris:AddItem(a, duration)
	playAt("fist_swing", root.Position, 0.55, 0.75)
	-- 一瞬だけ視野が広がる＋スピード線
	shake(0.25)
	fovPunch(12)
	camFx.lines = 1
	-- 残像
	for i = 0, 2 do
		task.delay(i * 0.04, function()
			if root.Parent then
				local ghost = fxPart(Vector3.new(2, 4.5, 1), root.CFrame, Color3.fromRGB(255, 255, 255))
				ghost.Transparency = 0.6
				TweenService:Create(ghost, TweenInfo.new(0.25), { Transparency = 1 }):Play()
				Debris:AddItem(ghost, 0.3)
			end
		end)
	end
end

local function onEquipChanged()
	ContextActionService:UnbindAction("MafiaDash")
	ContextActionService:UnbindAction("MafiaReload")
	ContextActionService:UnbindAction("MafiaParry")
	local id = equipped and equipped:GetAttribute("WeaponId")
	local w = id and Config.Weapons[id]
	if w and w.dash then
		ContextActionService:BindAction("MafiaDash", function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				dash()
			end
			return Enum.ContextActionResult.Sink
		end, true, Enum.KeyCode.Q, Enum.KeyCode.ButtonL1)
		ContextActionService:SetTitle("MafiaDash", "DASH")
		ContextActionService:SetPosition("MafiaDash", UDim2.new(1, -170, 1, -150))
	end
	if w and w.parry then
		ContextActionService:BindAction("MafiaParry", function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				R.Parry:FireServer()
			end
			return Enum.ContextActionResult.Sink
		end, true, Enum.KeyCode.F, Enum.KeyCode.ButtonX)
		ContextActionService:SetTitle("MafiaParry", "GUARD")
		ContextActionService:SetPosition("MafiaParry", UDim2.new(1, -240, 1, -110))
	end
	if w and w.gun then
		ContextActionService:BindAction("MafiaReload", function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				R.Reload:FireServer()
			end
			return Enum.ContextActionResult.Sink
		end, true, Enum.KeyCode.R, Enum.KeyCode.ButtonY)
		ContextActionService:SetTitle("MafiaReload", "RELOAD")
		ContextActionService:SetPosition("MafiaReload", UDim2.new(1, -170, 1, -150))
	end
	refreshWeaponPanel()
end

local hooked = setmetatable({}, { __mode = "k" })
local function hookTool(tool)
	if not tool:IsA("Tool") or hooked[tool] then
		return
	end
	hooked[tool] = true
	tool.Equipped:Connect(function()
		equipped = tool
		onEquipChanged()
	end)
	tool.Unequipped:Connect(function()
		if equipped == tool then
			equipped = nil
		end
		onEquipChanged()
	end)
	tool.Activated:Connect(function()
		onActivate(tool)
	end)
end
local function watchContainer(c)
	for _, t in ipairs(c:GetChildren()) do
		hookTool(t)
	end
	c.ChildAdded:Connect(hookTool)
end

local function onCharacter(ch)
	equipped = nil
	onEquipChanged()
	watchContainer(ch)
	camFx.shake = 0
	camFx.hurt = 0
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	onCharacter(player.Character)
end
for _, c in ipairs(player:GetChildren()) do
	if c:IsA("Backpack") then
		watchContainer(c)
	end
end
player.ChildAdded:Connect(function(c)
	if c:IsA("Backpack") then
		watchContainer(c)
	end
end)

--------------------------------------------------------------------------------
-- 子分パネル（育てる・武器を持たせる・名前を付ける）
--------------------------------------------------------------------------------
do
	local henchButton = button(gui, {
		Name = "HenchButton",
		Size = UDim2.fromOffset(140, 28),
		Position = UDim2.new(0, 12, 0.26, 130),
		BackgroundColor3 = COLORS.panel,
		BackgroundTransparency = 0.25,
		TextSize = 13,
		Text = "HENCHMEN",
		Visible = false,
	})
	local henchPanel = new("Frame", {
		Name = "HenchPanel",
		Size = UDim2.fromOffset(540, 440),
		Position = UDim2.new(0.5, -270, 0.5, -220),
		BackgroundColor3 = COLORS.panel,
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 5,
	}, gui)
	corner(henchPanel, 8)
	new(
		"Frame",
		{ Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = COLORS.red, BorderSizePixel = 0, ZIndex = 5 },
		henchPanel
	)
	textLabel(henchPanel, {
		Position = UDim2.fromOffset(18, 10),
		Size = UDim2.new(1, -80, 0, 30),
		Text = "YOUR HENCHMEN  子分",
		Font = Enum.Font.GothamBlack,
		TextSize = 20,
		ZIndex = 5,
	})
	local henchHint = textLabel(henchPanel, {
		Position = UDim2.fromOffset(18, 40),
		Size = UDim2.new(1, -36, 0, 18),
		Text = "Hire more from your boss at the HQ (T). Upgrades show on them right away.",
		TextSize = 12,
		TextColor3 = Color3.fromRGB(190, 190, 190),
		ZIndex = 5,
	})
	local henchClose = button(henchPanel, {
		Size = UDim2.fromOffset(36, 30),
		Position = UDim2.new(1, -46, 0, 10),
		Text = "X",
		TextSize = 16,
		ZIndex = 5,
	})
	local henchList = new("Frame", {
		Position = UDim2.fromOffset(14, 66),
		Size = UDim2.new(1, -28, 1, -78),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, henchPanel)
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, henchList)

	local function henchInfos(): { any }
		local raw = player:GetAttribute("HenchData")
		if type(raw) ~= "string" then
			return {}
		end
		local ok, list = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		return ok and type(list) == "table" and list or {}
	end
	local function henchWeaponDef(id)
		for i, w in ipairs(Config.HenchWeapons) do
			if w.id == id then
				return w, i
			end
		end
		return Config.HenchWeapons[1], 1
	end

	local henchBusy = false
	local function henchAction(slot: number, action: string, arg: any)
		if henchBusy then
			return
		end
		henchBusy = true
		local ok, okResult, msg = pcall(function()
			return R.Hench:InvokeServer(action, slot, arg)
		end)
		henchBusy = false
		if ok then
			toast(tostring(msg or ""), okResult and "good" or "bad")
			if okResult then
				playUI("cash", 0.5)
			end
		end
	end

	local function renderHench()
		for _, c in ipairs(henchList:GetChildren()) do
			if not c:IsA("UIListLayout") then
				c:Destroy()
			end
		end
		local infos = henchInfos()
		local owned = player:GetAttribute("Henchmen") or 0
		henchButton.Visible = owned > 0
		henchButton.Text = "HENCHMEN (" .. owned .. ")"
		henchHint.Visible = true
		for slot = 1, math.min(owned, #infos) do
			local h = infos[slot]
			local card = new("Frame", {
				Name = "HenchCard",
				LayoutOrder = slot,
				Size = UDim2.new(1, 0, 0, 108),
				BackgroundColor3 = Color3.fromRGB(34, 32, 38),
				ZIndex = 5,
			}, henchList)
			corner(card, 6)
			local nameLabel = textLabel(card, {
				Position = UDim2.fromOffset(12, 6),
				Size = UDim2.fromOffset(250, 28),
				Text = tostring(h.name),
				Font = Enum.Font.GothamBlack,
				TextSize = 20,
				ZIndex = 6,
			})
			-- 名前を付ける（入力欄を出す）
			local nameBox = new("TextBox", {
				Name = "NameBox",
				Position = UDim2.fromOffset(12, 6),
				Size = UDim2.fromOffset(200, 28),
				BackgroundColor3 = Color3.fromRGB(240, 240, 240),
				TextColor3 = Color3.fromRGB(20, 20, 20),
				Font = Enum.Font.GothamBold,
				TextSize = 16,
				Text = tostring(h.name),
				PlaceholderText = "New name",
				ClearTextOnFocus = false,
				Visible = false,
				ZIndex = 7,
			}, card)
			local renameBtn = button(card, {
				Name = "Rename",
				Position = UDim2.fromOffset(222, 6),
				Size = UDim2.fromOffset(84, 28),
				BackgroundColor3 = Color3.fromRGB(70, 70, 80),
				TextSize = 12,
				Text = "RENAME",
				ZIndex = 6,
			})
			renameBtn.Activated:Connect(function()
				if nameBox.Visible then
					nameBox.Visible = false
					nameLabel.Visible = true
					renameBtn.Text = "RENAME"
					local text = nameBox.Text
					if text ~= h.name then
						henchAction(slot, "rename", text)
					end
				else
					nameBox.Visible = true
					nameLabel.Visible = false
					renameBtn.Text = "OK"
					nameBox:CaptureFocus()
				end
			end)
			local w, wi = henchWeaponDef(h.weapon)
			local stats = string.format(
				"HP Lv%d (%d)   Power Lv%d (x%.2f)   Weapon: %s %s",
				h.hp,
				Config.HENCH_HP[h.hp] or 0,
				h.pow,
				Config.HENCH_POWER[h.pow] or 1,
				w.name,
				w.kanji
			)
			textLabel(card, {
				Position = UDim2.fromOffset(12, 38),
				Size = UDim2.new(1, -24, 0, 20),
				Text = stats,
				TextSize = 13,
				TextColor3 = Color3.fromRGB(210, 210, 210),
				ZIndex = 6,
			})
			local function upButton(x: number, label: string, key: string, lv: number)
				local maxed = lv >= Config.HENCH_LEVEL_MAX
				local b = button(card, {
					Name = "Up" .. key,
					Position = UDim2.fromOffset(x, 66),
					Size = UDim2.fromOffset(158, 32),
					TextSize = 13,
					BackgroundColor3 = maxed and Color3.fromRGB(60, 60, 64) or COLORS.red,
					Text = maxed and (label .. " MAX")
						or string.format("+%s  ¥%s", label, Config.FormatMoney(Config.HENCH_UPGRADE_COST[lv + 1])),
					ZIndex = 6,
				})
				b.Activated:Connect(function()
					if not maxed then
						henchAction(slot, "upgrade", key)
					end
				end)
			end
			upButton(12, "HP", "hp", h.hp)
			upButton(176, "POWER", "power", h.pow)
			local nextW = Config.HenchWeapons[wi + 1]
			local wb = button(card, {
				Name = "UpWeapon",
				Position = UDim2.fromOffset(340, 66),
				Size = UDim2.fromOffset(158, 32),
				TextSize = 12,
				BackgroundColor3 = nextW and Color3.fromRGB(150, 110, 30) or Color3.fromRGB(60, 60, 64),
				Text = nextW and string.format("%s  ¥%s", nextW.name, Config.FormatMoney(nextW.price))
					or "BEST WEAPON",
				ZIndex = 6,
			})
			wb.Activated:Connect(function()
				if nextW then
					henchAction(slot, "weapon", nextW.id)
				end
			end)
		end
		if owned == 0 then
			textLabel(henchList, {
				Name = "Empty",
				Size = UDim2.new(1, 0, 0, 40),
				Text = "No henchmen yet. Reach 兄貴分 and hire one from your boss (T).",
				TextSize = 14,
				ZIndex = 6,
			})
		end
	end
	henchButton.Activated:Connect(function()
		henchPanel.Visible = not henchPanel.Visible
		if henchPanel.Visible then
			renderHench()
		end
		playUI("ui", 0.4)
	end)
	henchClose.Activated:Connect(function()
		henchPanel.Visible = false
	end)
	player:GetAttributeChangedSignal("HenchData"):Connect(function()
		if henchPanel.Visible then
			renderHench()
		end
	end)
	player:GetAttributeChangedSignal("Henchmen"):Connect(renderHench)
	renderHench()
end
--------------------------------------------------------------------------------
-- 依頼（左の小さなパネル＋行き先の目印）
--------------------------------------------------------------------------------
do
	local jobPanel = new("Frame", {
		Name = "JobPanel",
		Size = UDim2.fromOffset(290, 62),
		Position = UDim2.new(0, 12, 0.26, 166),
		BackgroundColor3 = COLORS.panel,
		BackgroundTransparency = 0.2,
		Visible = false,
	}, gui)
	corner(jobPanel, 6)
	new("Frame", { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = COLORS.gold, BorderSizePixel = 0 }, jobPanel)
	local jobTitle = textLabel(jobPanel, {
		Position = UDim2.fromOffset(14, 4),
		Size = UDim2.fromOffset(210, 22),
		Font = Enum.Font.GothamBlack,
		TextSize = 15,
		TextColor3 = COLORS.gold,
		Text = "",
	})
	local jobTimer = textLabel(jobPanel, {
		Position = UDim2.fromOffset(220, 4),
		Size = UDim2.fromOffset(60, 22),
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	local jobStep = textLabel(jobPanel, {
		Name = "JobStep",
		Position = UDim2.fromOffset(14, 26),
		Size = UDim2.fromOffset(268, 32),
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = Color3.fromRGB(220, 220, 220),
		Text = "",
	})

	local jobMarker = Instance.new("Attachment")
	jobMarker.Name = "JobMarker"
	jobMarker.Parent = workspace.Terrain
	local jobBB = Instance.new("BillboardGui")
	jobBB.Size = UDim2.fromOffset(110, 52)
	jobBB.AlwaysOnTop = true
	jobBB.LightInfluence = 0
	jobBB.Adornee = jobMarker
	jobBB.Enabled = false
	jobBB.Parent = jobMarker
	textLabel(jobBB, {
		Size = UDim2.fromScale(1, 0.6),
		Font = Enum.Font.Antique,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = COLORS.gold,
		TextStrokeTransparency = 0.2,
		Text = "仕事 ▼",
	})
	local jobDist = textLabel(jobBB, {
		Position = UDim2.fromScale(0, 0.6),
		Size = UDim2.fromScale(1, 0.4),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.2,
		Text = "",
	})

	local function refreshJob()
		local title = player:GetAttribute("JobTitle")
		jobPanel.Visible = title ~= nil
		jobTitle.Text = title or ""
		jobStep.Text = player:GetAttribute("JobStep") or ""
		local target = player:GetAttribute("JobTarget")
		if typeof(target) == "Vector3" then
			jobMarker.WorldPosition = target + Vector3.new(0, 7, 0)
			jobBB.Enabled = true
		else
			jobBB.Enabled = false
		end
	end
	player.AttributeChanged:Connect(function(name)
		if string.sub(name, 1, 3) == "Job" then
			refreshJob()
		end
	end)
	refreshJob()
	--------------------------------------------------------------------------------
	-- 抗争ラウンドの番付（右上、イベントのバナーの下）
	--------------------------------------------------------------------------------
	local turfPanel = new("Frame", {
		Name = "TurfPanel",
		Size = UDim2.fromOffset(250, 30),
		Position = UDim2.new(1, -262, 0, 146),
		BackgroundColor3 = COLORS.panel,
		BackgroundTransparency = 0.3,
	}, gui)
	corner(turfPanel, 6)
	local turfHead = textLabel(turfPanel, {
		Name = "TurfHead",
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.fromOffset(230, 22),
		Font = Enum.Font.GothamBlack,
		TextSize = 13,
		TextColor3 = COLORS.gold,
		Text = "",
	})
	local turfRows = {}
	for i = 1, 3 do
		turfRows[i] = textLabel(turfPanel, {
			Name = "TurfRow" .. i,
			Position = UDim2.fromOffset(10, 6 + i * 22),
			Size = UDim2.fromOffset(230, 20),
			TextSize = 13,
			Text = "",
			Visible = false,
		})
	end
	local turfBoard = {}
	local function refreshTurfBoard()
		local ok, rows = pcall(function()
			return HttpService:JSONDecode(remotes:GetAttribute("TurfBoard") or "[]")
		end)
		turfBoard = (ok and type(rows) == "table") and rows or {}
		local n = math.min(#turfBoard, 3)
		for i = 1, 3 do
			local row = turfBoard[i]
			local lbl = turfRows[i]
			lbl.Visible = row ~= nil
			if row then
				lbl.Text = string.format("%d. %s  %s   %d pts · %d shops", i, row.kanji, row.name, row.pts, row.shops)
				local c = row.c or { 255, 255, 255 }
				lbl.TextColor3 = Color3.fromRGB(c[1], c[2], c[3])
			end
		end
		turfPanel.Size = UDim2.fromOffset(250, 30 + n * 22)
	end
	remotes:GetAttributeChangedSignal("TurfBoard"):Connect(refreshTurfBoard)
	refreshTurfBoard()

	local lastJobTick = 0
	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		if t - lastJobTick < 0.2 then
			return
		end
		lastJobTick = t
		local now = workspace:GetServerTimeNow()
		local ends = remotes:GetAttribute("TurfRoundEnd") or now
		local left = math.max(0, math.floor(ends - now))
		turfHead.Text = string.format("TURF ROUND 抗争  %d:%02d", left // 60, left % 60)
		if jobPanel.Visible then
			local jl = math.max(0, math.floor((player:GetAttribute("JobEndsAt") or now) - now))
			jobTimer.Text = string.format("%d:%02d", jl // 60, jl % 60)
			jobTimer.TextColor3 = jl <= 20 and COLORS.bad or COLORS.white
		end
		if jobBB.Enabled then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				jobDist.Text = string.format("%dm", math.floor((root.Position - jobMarker.WorldPosition).Magnitude))
			end
		end
	end)
end
--------------------------------------------------------------------------------
-- 走る（Shift / スマホは RUN ボタン / ゲームパッドは左スティック押し込み）
-- 速さはサーバーが決める（金を担いでいる間は走れない）
--------------------------------------------------------------------------------
local sprintWanted = false
local function setSprint(on: boolean)
	if on == sprintWanted then
		return
	end
	sprintWanted = on
	R.Sprint:FireServer(on)
end
ContextActionService:BindAction("MafiaSprint", function(_, inputState, input)
	local kind = input and input.UserInputType
	if kind == Enum.UserInputType.Keyboard then
		-- キーボードは押している間だけ
		if inputState == Enum.UserInputState.Begin then
			setSprint(true)
		elseif inputState == Enum.UserInputState.End then
			setSprint(false)
		end
	elseif inputState == Enum.UserInputState.Begin then
		-- スマホのボタン・ゲームパッドは押すたびに切り替え
		setSprint(not sprintWanted)
	end
	-- Shift はシフトロックにも使われるので、他の操作にも渡す
	return Enum.ContextActionResult.Pass
end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)
ContextActionService:SetTitle("MafiaSprint", "RUN")
-- 武器パネル・DASH/GUARD ボタンと重ならない位置（GUARD の左）
ContextActionService:SetPosition("MafiaSprint", UDim2.new(1, -310, 1, -110))
player.CharacterAdded:Connect(function()
	sprintWanted = false
end)

-- 画面の揺れを弱くする（酔いやすい人向け）
local shakeButton = button(gui, {
	Name = "ShakeToggle",
	Size = UDim2.fromOffset(118, 26),
	Position = UDim2.new(1, -130, 0, 8),
	BackgroundColor3 = COLORS.panel,
	BackgroundTransparency = 0.25,
	TextSize = 12,
	Text = "CAMERA SHAKE: FULL",
})
shakeButton.Activated:Connect(function()
	camFx.shakeScale = camFx.shakeScale < 1 and 1 or 0.3
	shakeButton.Text = camFx.shakeScale < 1 and "CAMERA SHAKE: LOW" or "CAMERA SHAKE: FULL"
	playUI("ui", 0.4)
end)

--------------------------------------------------------------------------------
-- BGM：いつもは夜の街の曲。突撃・危ないできごと・ケンカの最中は抗争の曲、
-- 自分の事務所の中では事務所の曲。曲は MUSIC_FADE 秒かけて入れ替わり、
-- 止めた曲は続きから再開する（ID がまだ無い曲は鳴らさない）
--------------------------------------------------------------------------------
do
	local tracks = {}
	local current = nil -- 今流している曲の名前
	local pending, pendingSince = nil, 0
	local musicOn = true

	-- ID が入るまでは作らない（あとから ID を書き足しても次の見回りで鳴り始める）
	local function track(name)
		if tracks[name] then
			return tracks[name]
		end
		local id, _, real = Config.SoundFor(name)
		if not id or not real then
			return nil
		end
		local snd = Instance.new("Sound")
		snd.Name = "BGM_" .. name
		snd.SoundId = id
		snd.Looped = true
		snd.Volume = 0
		local loop = Config.MusicLoops[name]
		if loop then
			snd.PlaybackRegionsEnabled = true
			snd.LoopRegion = NumberRange.new(loop[1], loop[2])
		end
		snd.Parent = SoundService
		tracks[name] = snd
		return snd
	end

	local function wanted()
		if not musicOn then
			return nil
		end
		if
			raidState == "warning"
			or raidState == "started"
			or musicMood.danger
			or os.clock() - musicMood.combatAt < Config.MUSIC_COMBAT_HOLD
		then
			return "bgm_war"
		end
		local root = getRoot()
		local hq = player:GetAttribute("HQPos")
		if root and typeof(hq) == "Vector3" and (root.Position - hq).Magnitude < Config.HQ_MUSIC_RADIUS then
			return "bgm_hq"
		end
		return "bgm_city"
	end

	local function switchTo(name)
		local fade = TweenInfo.new(Config.MUSIC_FADE, Enum.EasingStyle.Sine)
		local old = current and track(current)
		if old then
			local tw = TweenService:Create(old, fade, { Volume = 0 })
			tw.Completed:Connect(function()
				if current ~= old.Name:sub(5) then
					old:Pause()
				end
			end)
			tw:Play()
		end
		current = name
		local new = name and track(name)
		if new then
			if not new.IsPlaying then
				if new.TimePosition > 0 then
					new:Resume()
				else
					new:Play()
				end
			end
			TweenService:Create(new, fade, { Volume = Config.MUSIC_VOLUME }):Play()
		end
	end

	task.spawn(function()
		while true do
			local w = wanted()
			local snd = w and track(w)
			if w ~= current or (snd and not snd.IsPlaying) then
				-- 抗争の曲へはすぐ、それ以外は1.5秒そのままなら切り替える（行ったり来たりしないように）
				if w ~= pending then
					pending, pendingSince = w, os.clock()
				end
				if w == "bgm_war" or w == nil or os.clock() - pendingSince >= 1.5 then
					switchTo(w)
				end
			else
				pending = nil
			end
			task.wait(0.5)
		end
	end)

	local musicButton = button(gui, {
		Name = "MusicToggle",
		Size = UDim2.fromOffset(118, 26),
		Position = UDim2.new(1, -130, 0, 38),
		BackgroundColor3 = COLORS.panel,
		BackgroundTransparency = 0.25,
		TextSize = 12,
		Text = "MUSIC: ON",
	})
	musicButton.Activated:Connect(function()
		musicOn = not musicOn
		musicButton.Text = musicOn and "MUSIC: ON" or "MUSIC: OFF"
		playUI("ui", 0.4)
	end)
end

--------------------------------------------------------------------------------
-- 視点の動き（カメラ）
-- 標準のカメラが位置を決めた直後に、その上から重ねる：
--   走る … 視野が少し広がり、足取りに合わせて小さく揺れる / 曲がる … その方向へわずかに傾く
--   殴る・斬る … ヒットストップ＋揺れ（しめは寄る） / 踏み込み … 視野が広がる＋スピード線
--   受け流し … 寄る＋色が抜ける / 撃つ … 反動で跳ねる / 銃を持つ … 肩越しの視点
--   殴られる … 殴られた方向から揺れる＋ふちが赤くなる / 戦っている間 … 相手がゆるく画面に入り続ける
--------------------------------------------------------------------------------
local BASE_FOV = 70
local camState = {
	speed = 0,
	lastYaw = nil :: number?,
	yawRate = 0,
	roll = 0,
	bob = 0,
	fovBase = BASE_FOV,
	shoulder = 0,
	frameYaw = 0,
	frozen = nil :: CFrame?,
	hurtShown = -1,
	linesShown = -1,
}
local function angleOf(v: Vector3): number
	return math.atan2(-v.X, -v.Z)
end
local function wrapAngle(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

local function cameraStep(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	dt = math.min(dt, 0.1)
	local now = os.clock()
	-- ヒットストップ：一瞬だけ視点を止める
	if now < camFx.hitstopUntil and camState.frozen then
		camera.CFrame = camState.frozen
		return
	end
	local scale = camFx.shakeScale
	local hum, root = getHum(), getRoot()
	local base = camera.CFrame

	-- 走る速さ・曲がる速さ
	local speed, sprinting, grounded = 0, false, true
	if hum and root and hum.Health > 0 then
		speed = flat(root.AssemblyLinearVelocity).Magnitude
		local ch = player.Character
		sprinting = ch ~= nil and ch:GetAttribute("Sprinting") == true and speed > 18
		grounded = hum.FloorMaterial ~= Enum.Material.Air
		local yaw = angleOf(root.CFrame.LookVector)
		local rate = camState.lastYaw and wrapAngle(yaw - camState.lastYaw) / math.max(dt, 1 / 240) or 0
		camState.lastYaw = yaw
		camState.yawRate += (rate - camState.yawRate) * (1 - math.exp(-dt * 10))
	else
		camState.lastYaw = nil
		camState.yawRate = 0
	end
	camState.speed += (speed - camState.speed) * (1 - math.exp(-dt * 8))
	local moving = math.clamp((camState.speed - 2) / 14, 0, 1.6)

	-- 曲がる方向へわずかに傾く
	local rollTarget = math.clamp(camState.yawRate * 0.012 * moving, -0.05, 0.05) * scale
	camState.roll += (rollTarget - camState.roll) * (1 - math.exp(-dt * 6))

	-- 足取りに合わせた小さな揺れ
	if grounded and camState.speed > 2 then
		camState.bob += dt * camState.speed * 0.42
	end
	local bobAmp = math.clamp((camState.speed - 2) / 20, 0, 1) * (sprinting and 1 or 0.4) * scale
	local bobX = math.sin(camState.bob) * 0.05 * bobAmp
	local bobY = -math.abs(math.sin(camState.bob)) * 0.08 * bobAmp
	local bobRoll = math.sin(camState.bob) * 0.006 * bobAmp

	-- 視野：走ると広がる / 銃を構えると少し寄る / 一瞬の変化（fovPunch）
	local w = equipped and Config.Weapons[equipped:GetAttribute("WeaponId")]
	local gun = w ~= nil and w.gun == true
	local fovTarget = BASE_FOV
	if sprinting then
		fovTarget += 8 * (0.5 + scale * 0.5) * math.clamp((camState.speed - 16) / 9, 0, 1)
	end
	if gun then
		fovTarget -= 3
	end
	camState.fovBase += (fovTarget - camState.fovBase) * (1 - math.exp(-dt * 5))
	camFx.slow += ((now < camFx.slowUntil and 1 or 0) - camFx.slow) * (1 - math.exp(-dt * 12))
	camFx.fov *= math.exp(-dt * (camFx.slow > 0.3 and 3 or 7))
	camera.FieldOfView = math.clamp(camState.fovBase + camFx.fov, 40, 100)

	-- 受け流しのスロー：色が抜けて少しコントラストが上がる
	grade.Saturation = -0.75 * camFx.slow
	grade.Contrast = 0.12 * camFx.slow

	-- 肩越しの視点（銃を持っている間。一人称に寄っているときはしない）
	local subjectDist = (camera.Focus.Position - base.Position).Magnitude
	local shoulderTarget = (gun and subjectDist > 2) and 1 or 0
	camState.shoulder += (shoulderTarget - camState.shoulder) * (1 - math.exp(-dt * 7))

	-- 戦っている相手をゆるく画面に入れる（体のまわりを少しだけ回す）
	local yawAdj = 0
	local foe = camFx.focus
	if foe and now < camFx.focusUntil and root and subjectDist > 2 then
		local fr = foe:FindFirstChild("HumanoidRootPart") :: BasePart?
		local fh = foe:FindFirstChildOfClass("Humanoid")
		if fr and fh and fh.Health > 0 and (fr.Position - root.Position).Magnitude < 45 then
			local look, to = flat(base.LookVector), flat(fr.Position - base.Position)
			if look.Magnitude > 0.01 and to.Magnitude > 0.01 then
				local d = wrapAngle(angleOf(to) - angleOf(look))
				if math.abs(d) < math.rad(75) then
					yawAdj = math.clamp(d * 0.3, -0.13, 0.13)
				end
			end
		end
	end
	camState.frameYaw += (yawAdj - camState.frameYaw) * (1 - math.exp(-dt * 3))

	-- 殴られた方向からの揺れ（ばね）
	camFx.pushVel += (-camFx.push * 160 - camFx.pushVel * 14) * dt
	camFx.push += camFx.pushVel * dt

	-- 細かい揺れ・反動
	local jitter = Vector3.zero
	if camFx.shake > 0.01 then
		jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * camFx.shake
		camFx.shake *= math.exp(-dt * 14)
	else
		camFx.shake = 0
	end
	camFx.recoil *= math.exp(-dt * 12)

	local final = base
	if math.abs(camState.frameYaw) > 0.0005 then
		local pivot = camera.Focus.Position
		final = CFrame.new(pivot) * CFrame.Angles(0, camState.frameYaw, 0) * CFrame.new(-pivot) * final
	end
	final = final
		* CFrame.new(
			Vector3.new(1.7 * camState.shoulder + bobX, 0.3 * camState.shoulder + bobY, 0) + jitter + camFx.push
		)
		* CFrame.Angles(camFx.recoil, 0, camState.roll + bobRoll - camFx.push.X * 0.08)
	camera.CFrame = final
	camState.frozen = final

	-- 画面のふちの赤み・スピード線（変わったときだけ書く）
	camFx.hurt *= math.exp(-dt * 2.2)
	local hurtT = math.floor((1 - camFx.hurt * 0.55) * 100 + 0.5) / 100
	if hurtT ~= camState.hurtShown then
		camState.hurtShown = hurtT
		for _, f in ipairs(hurtEdges) do
			f.BackgroundTransparency = hurtT
		end
	end
	camFx.lines *= math.exp(-dt * 7)
	local linesT = math.floor((1 - camFx.lines * 0.65) * 100 + 0.5) / 100
	if linesT ~= camState.linesShown then
		camState.linesShown = linesT
		for _, f in ipairs(speedLines) do
			f.BackgroundTransparency = linesT
		end
	end
end
RunService:BindToRenderStep("MafiaCamera", Enum.RenderPriority.Camera.Value + 1, cameraStep)

-- 自分が殴られたとき：殴られた方向から視点を押す
local function watchOwnHits(ch: Model)
	ch:GetAttributeChangedSignal("HitAt"):Connect(function()
		local dir = ch:GetAttribute("HitDir")
		local camera = workspace.CurrentCamera
		if typeof(dir) ~= "Vector3" or not camera then
			return
		end
		local heavy = ch:GetAttribute("HitHeavy") == true
		local v = camera.CFrame:VectorToObjectSpace(dir)
		camFx.pushVel += Vector3.new(v.X, 0.15, v.Z) * (heavy and 9 or 5) * camFx.shakeScale
	end)
end
player.CharacterAdded:Connect(watchOwnHits)
if player.Character then
	watchOwnHits(player.Character)
end

--------------------------------------------------------------------------------
-- モーション（体の動き）
-- 標準のアニメ（歩く・待機）の上に、コードで作った姿勢を毎フレーム重ねる。
-- 全員（プレイヤーも NPC も）を各画面で計算する。サーバーが入れる属性が合図：
--   SwingAt/SwingN（振り）, AttackAt（NPC の溜め）, ParryUntil（受け流し）, ShotAt/DrawAt/ReloadUntil（銃）,
--   HitAt/HitDir/HitHeavy（殴られた）, StaggerUntil（よろけ）, Sprinting（走る）
-- 振りはどれも「溜め → 当たる → 振り切り」の3段階。NPC も同じ動きなので、溜めを見て受け流せる。
--------------------------------------------------------------------------------
type Angles = { number } -- { x, y, z, 下げる量, 前へ出る量 }
type Pose = { [string]: Angles }
type Move = { Pose } -- { 溜め, 当たる, 振り切り }

-- 腕は「この角度にする」（アニメと置き換え）、胴・首・脚は「アニメに足す」
local ARM = { RightShoulder = true, LeftShoulder = true, RightElbow = true, LeftElbow = true, RightWrist = true }
local JOINT_NAMES = {
	"Root",
	"Waist",
	"Neck",
	"RightShoulder",
	"LeftShoulder",
	"RightElbow",
	"LeftElbow",
	"RightWrist",
	"RightHip",
	"LeftHip",
	"RightKnee",
	"LeftKnee",
}
local IS_JOINT = {}
for _, n in ipairs(JOINT_NAMES) do
	IS_JOINT[n] = n
end
-- R6 のアバター（関節の名前が違う。ひじ・ひざ・腰はない）
IS_JOINT["Right Shoulder"] = "RightShoulder"
IS_JOINT["Left Shoulder"] = "LeftShoulder"
IS_JOINT["Right Hip"] = "RightHip"
IS_JOINT["Left Hip"] = "LeftHip"
IS_JOINT["RootJoint"] = "Root"

-- 両手持ち：右腕から左腕を作る（左手が右手のそばに来るように）
local function twoHand(p: Pose): Pose
	local rs, re = p.RightShoulder, p.RightElbow
	if rs and not p.LeftShoulder then
		p.LeftShoulder = { rs[1] - 0.05, 0, math.clamp(rs[3] + 0.95, -1, 1.3) }
		p.LeftElbow = { (re and re[1] or 0) + 0.35, 0, 0 }
	end
	return p
end
-- 構えにない関節は 0、各コマにない関節は構えの値で埋める（コマ同士を同じ形にしておく）
local function fill(stance: Pose, frames: { Pose }): Move
	for _, f in ipairs(frames) do
		for n in pairs(f) do
			if not stance[n] then
				stance[n] = { 0, 0, 0, 0, 0 }
			end
		end
	end
	for _, f in ipairs(frames) do
		for n, a in pairs(stance) do
			if not f[n] then
				f[n] = a
			end
		end
	end
	return frames
end

-- 素手：喧嘩の構え。左足を前に半身になり、こぶしは低め。
-- 殴るときは腕だけでなく、腰をひねり・踏み込み・後ろ足で押す（体全体で殴る）。
-- 数字は { 前後の回転, ひねり, 横の傾き, 上下, 前後の移動 }（ラジアン / スタッド）
local FIST_STANCE: Pose = {
	RightShoulder = { 0.95, 0, -0.3 },
	RightElbow = { 1.85, 0, 0 },
	LeftShoulder = { 1.1, 0, 0.35 },
	LeftElbow = { 1.95, 0, 0 },
	Waist = { 0, -0.2, 0 },
	Neck = { 0.05, 0.3, 0 },
	Root = { -0.06, -0.1, 0, -0.12 },
	LeftHip = { 0.25, 0.1, 0 },
	LeftKnee = { -0.2, 0, 0 },
	RightHip = { -0.15, 0.1, 0 },
	RightKnee = { -0.3, 0, 0 },
}
-- 左右を入れ替えた動き（右の動きから左の動きを作る）
local function mirrorFrames(frames: { Pose }): { Pose }
	local out = {}
	for i, f in ipairs(frames) do
		local m: Pose = {}
		for n, a in pairs(f) do
			local mn = n
			if n:sub(1, 5) == "Right" then
				mn = "Left" .. n:sub(6)
			elseif n:sub(1, 4) == "Left" then
				mn = "Right" .. n:sub(5)
			end
			m[mn] = { a[1], -a[2], -a[3], a[4] or 0, a[5] or 0 }
		end
		out[i] = m
	end
	return out
end
local function copyFrames(frames: { Pose }): { Pose }
	local out = {}
	for i, f in ipairs(frames) do
		local c: Pose = {}
		for n, a in pairs(f) do
			c[n] = { a[1], a[2], a[3], a[4] or 0, a[5] or 0 }
		end
		out[i] = c
	end
	return out
end
-- 左ジャブ（腰を右にひねって左肩を前へ、前足で踏み込む）
local JAB_L: { Pose } = {
	{
		LeftShoulder = { 0.85, 0, 0.4 },
		LeftElbow = { 2.25, 0, 0 },
		Waist = { 0.03, -0.05, 0 },
		Root = { 0, 0.05, 0, -0.15 },
		Neck = { 0.05, 0.05, 0 },
		RightKnee = { -0.45, 0, 0 },
	},
	{
		LeftShoulder = { 1.62, 0, 0.15 },
		LeftElbow = { 0.05, 0, 0 },
		Waist = { -0.08, -0.5, 0 },
		Root = { -0.12, -0.3, 0, -0.18, -0.55 },
		Neck = { 0.08, 0.75, 0 },
		LeftHip = { 0.5, 0.3, 0 },
		LeftKnee = { -0.35, 0, 0 },
		RightHip = { -0.4, 0.3, 0 },
		RightKnee = { -0.1, 0, 0 },
	},
	{
		LeftShoulder = { 1.4, 0, 0.25 },
		LeftElbow = { 0.6, 0, 0 },
		Waist = { -0.05, -0.35, 0 },
		Root = { -0.08, -0.2, 0, -0.15, -0.35 },
		Neck = { 0.05, 0.55, 0 },
	},
}
-- 大振りの右フック（後ろに溜めて、腰から回して振り抜く）
local HOOK_R: { Pose } = {
	{
		RightShoulder = { 0.85, 0, 0.55 },
		RightElbow = { 1.6, 0, 0 },
		Waist = { 0.03, -0.6, 0 },
		Root = { 0.02, -0.35, 0, -0.2 },
		Neck = { 0.05, 0.95, 0 },
		RightHip = { 0.15, 0.35, 0 },
		RightKnee = { -0.55, 0, 0 },
		LeftHip = { 0.2, 0.35, 0 },
	},
	{
		RightShoulder = { 1.65, 0, -0.1 },
		RightElbow = { 1.2, 0, 0 },
		LeftShoulder = { 0.85, 0, 0.55 },
		LeftElbow = { 2.15, 0, 0 },
		Waist = { -0.15, 0.6, 0 },
		Root = { -0.15, 0.45, 0, -0.2, -0.6 },
		Neck = { 0.1, -0.9, 0 },
		RightHip = { -0.45, -0.45, 0 },
		RightKnee = { -0.1, 0, 0 },
		LeftHip = { 0.5, -0.45, 0 },
		LeftKnee = { -0.45, 0, 0 },
	},
	{
		RightShoulder = { 1.3, 0, -0.7 },
		RightElbow = { 1.3, 0, 0 },
		LeftShoulder = { 0.85, 0, 0.55 },
		LeftElbow = { 2.15, 0, 0 },
		Waist = { -0.1, 0.8, 0 },
		Root = { -0.12, 0.55, 0, -0.18, -0.5 },
		Neck = { 0.08, -1.15, 0 },
		RightHip = { -0.3, -0.55, 0 },
		LeftHip = { 0.4, -0.55, 0 },
		LeftKnee = { -0.4, 0, 0 },
	},
}
-- しめのヤクザキック（ひざを抱えて、体を反らして前へ蹴り出す）
local KICK: { Pose } = {
	{
		RightHip = { 1.5, 0, 0 },
		RightKnee = { -1.6, 0, 0 },
		LeftHip = { -0.2, 0, 0 },
		LeftKnee = { -0.25, 0, 0 },
		Root = { 0.15, 0, 0, -0.05 },
		Waist = { 0.08, 0, 0 },
		Neck = { -0.15, 0, 0 },
		RightShoulder = { 0.6, 0, 0.6 },
		RightElbow = { 1.3, 0, 0 },
		LeftShoulder = { 0.7, 0, -0.5 },
		LeftElbow = { 1.2, 0, 0 },
	},
	{
		RightHip = { 1.7, 0, 0 },
		RightKnee = { -0.05, 0, 0 },
		LeftHip = { -0.35, 0, 0 },
		LeftKnee = { -0.15, 0, 0 },
		Root = { 0.35, 0, 0, 0, -0.45 },
		Waist = { 0.12, 0, 0 },
		Neck = { -0.4, 0, 0 },
		RightShoulder = { -0.3, 0, 0.5 },
		RightElbow = { 0.6, 0, 0 },
		LeftShoulder = { 0.4, 0, -0.65 },
		LeftElbow = { 0.5, 0, 0 },
	},
	{
		RightHip = { 0.9, 0, 0 },
		RightKnee = { -0.7, 0, 0 },
		LeftHip = { -0.15, 0, 0 },
		LeftKnee = { -0.2, 0, 0 },
		Root = { 0.15, 0, 0, -0.05, -0.3 },
		Waist = { 0.05, 0, 0 },
		Neck = { -0.15, 0, 0 },
	},
}
-- 連打すると 左 → 右 → 左 → 右 → 蹴り（素手は5発で1セット）
local FIST_MOVES: { Move } = {
	fill(FIST_STANCE, copyFrames(JAB_L)), -- 1: 左ジャブ
	fill(FIST_STANCE, mirrorFrames(JAB_L)), -- 2: 右ストレート
	fill(FIST_STANCE, mirrorFrames(HOOK_R)), -- 3: 左フック
	fill(FIST_STANCE, copyFrames(HOOK_R)), -- 4: 右フック
	fill(FIST_STANCE, copyFrames(KICK)), -- 5: ヤクザキック
}

-- 木刀・日本刀：両手で中段に構える（刀身は手首で前へ倒す）
local BLADE_STANCE: Pose = twoHand({
	RightShoulder = { 0.5, 0, -0.35 },
	RightElbow = { 0.4, 0, 0 },
	RightWrist = { -0.35, 0, 0 },
	Waist = { 0, -0.1, 0 },
	Root = { -0.04, 0, 0 },
})
local BLADE_MOVES: { Move } = {
	-- 1: 袈裟斬り（右肩の上から左下へ）
	fill(BLADE_STANCE, {
		twoHand({
			RightShoulder = { 2.7, 0, 0.35 },
			RightElbow = { 0.9, 0, 0 },
			RightWrist = { 0, 0, 0 },
			Waist = { 0.08, -0.55, 0 },
			Neck = { 0, 0.35, 0 },
		}),
		twoHand({
			RightShoulder = { 1.35, 0, -0.55 },
			RightElbow = { 0.25, 0, 0 },
			RightWrist = { -1.0, 0, 0 },
			Waist = { -0.12, 0.35, 0 },
			Neck = { 0, -0.2, 0 },
			Root = { -0.1, 0, 0 },
		}),
		twoHand({
			RightShoulder = { 0.55, 0, -0.75 },
			RightElbow = { 0.15, 0, 0 },
			RightWrist = { -0.9, 0, 0 },
			Waist = { -0.08, 0.6, 0 },
			Root = { -0.08, 0, 0 },
		}),
	}),
	-- 2: 斬り返し（左下から右上へ）
	fill(BLADE_STANCE, {
		twoHand({
			RightShoulder = { 0.45, 0, -0.85 },
			RightElbow = { 0.2, 0, 0 },
			RightWrist = { -0.6, 0, 0 },
			Waist = { 0, 0.55, 0 },
			Neck = { 0, -0.3, 0 },
		}),
		twoHand({
			RightShoulder = { 1.45, 0, 0.05 },
			RightElbow = { 0.3, 0, 0 },
			RightWrist = { -1.0, 0, 0 },
			Waist = { -0.1, -0.25, 0 },
			Root = { -0.08, 0, 0 },
		}),
		twoHand({
			RightShoulder = { 2.35, 0, 0.45 },
			RightElbow = { 0.55, 0, 0 },
			RightWrist = { -0.6, 0, 0 },
			Waist = { 0.05, -0.6, 0 },
		}),
	}),
	-- 3: しめの真っ向斬り（頭の上から振り下ろして踏み込む）
	fill(BLADE_STANCE, {
		twoHand({
			RightShoulder = { 3.05, 0, -0.1 },
			RightElbow = { 0.6, 0, 0 },
			RightWrist = { 0, 0, 0 },
			Waist = { 0.18, -0.05, 0 },
			Neck = { -0.12, 0, 0 },
			Root = { 0.05, 0, 0 },
		}),
		twoHand({
			RightShoulder = { 1.3, 0, -0.25 },
			RightElbow = { 0.15, 0, 0 },
			RightWrist = { -0.9, 0, 0 },
			Waist = { -0.3, 0, 0 },
			Neck = { 0.2, 0, 0 },
			Root = { -0.18, 0, 0, -0.45 },
			RightHip = { 0.7, 0, 0 },
			RightKnee = { -0.5, 0, 0 },
			LeftHip = { -0.25, 0, 0 },
			LeftKnee = { -0.7, 0, 0 },
		}),
		twoHand({
			RightShoulder = { 0.6, 0, -0.3 },
			RightElbow = { 0.1, 0, 0 },
			RightWrist = { -0.75, 0, 0 },
			Waist = { -0.35, 0.05, 0 },
			Root = { -0.2, 0, 0, -0.5 },
			RightHip = { 0.7, 0, 0 },
			RightKnee = { -0.5, 0, 0 },
			LeftHip = { -0.25, 0, 0 },
			LeftKnee = { -0.7, 0, 0 },
		}),
	}),
}

-- 受け流し：刀を横にして受ける
local PARRY_POSE: Pose = twoHand({
	RightShoulder = { 1.45, 0, -0.25 },
	RightElbow = { 0.55, 0, 0 },
	RightWrist = { 0, 1.5, 0 },
	Waist = { 0.05, 0.1, 0 },
	Root = { 0.05, 0, 0 },
})
-- 銃：拳銃は片手、リボルバーは両手で構える
local PISTOL_AIM: Pose = {
	RightShoulder = { 1.55, 0, -0.12 },
	RightElbow = { 0.05, 0, 0 },
	RightWrist = { 0, 0, 0 },
	Waist = { 0, 0.15, 0 },
	Neck = { 0, -0.15, 0 },
}
local REVOLVER_AIM: Pose = {
	RightShoulder = { 1.5, 0, -0.3 },
	RightElbow = { 0.1, 0, 0 },
	RightWrist = { 0, 0, 0 },
	LeftShoulder = { 1.45, 0, 0.75 },
	LeftElbow = { 0.35, 0, 0 },
	Waist = { 0, 0.1, 0 },
	Neck = { 0.05, -0.1, 0 },
}
local RELOAD_POSE: Pose = {
	RightShoulder = { 0.9, 0, -0.45 },
	RightElbow = { 1.0, 0, 0 },
	LeftShoulder = { 0.9, 0, 0.75 },
	LeftElbow = { 1.2, 0, 0 },
	Neck = { -0.35, 0, 0 },
}
-- 殴られて倒れる（後ろへ / 前へ）
local DOWN_BACK: Pose = {
	Root = { 1.3, 0, 0, -2.2 },
	Neck = { -0.45, 0, 0 },
	RightHip = { 0.5, 0, 0 },
	LeftHip = { 0.3, 0, 0 },
	RightKnee = { -0.9, 0, 0 },
	LeftKnee = { -0.5, 0, 0 },
	RightShoulder = { 0.4, 0, 0.9 },
	LeftShoulder = { 0.6, 0, -0.8 },
	RightElbow = { 0.3, 0, 0 },
	LeftElbow = { 0.4, 0, 0 },
}
local DOWN_FRONT: Pose = {
	Root = { -1.25, 0, 0, -2.1 },
	Neck = { 0.5, 0, 0 },
	RightHip = { -0.3, 0, 0 },
	LeftHip = { -0.1, 0, 0 },
	RightKnee = { -0.6, 0, 0 },
	LeftKnee = { -0.3, 0, 0 },
	RightShoulder = { 2.0, 0, 0.3 },
	LeftShoulder = { 2.0, 0, -0.3 },
	RightElbow = { 0.6, 0, 0 },
	LeftElbow = { 0.6, 0, 0 },
}

-- 振りの時間（溜めの終わり, 当たる, 振り切りの終わり, 構えに戻る）
local TIMING = {
	fists = { 0.07, 0.13, 0.27, 0.42 },
	blade = { 0.09, 0.16, 0.34, 0.52 },
	npc = { 0.28, 0.36, 0.52, 0.72 }, -- NPC は溜めが長い（受け流しの合図）
}
local KNOCKDOWN = { fall = 0.22, hold = 0.85, up = 1.35 }

local function easeOut(t: number): number
	return 1 - (1 - t) * (1 - t)
end
local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end
-- a から b へ。b にある関節だけを作る（a にない関節は b の値）
local function lerpPose(a: Pose, b: Pose, t: number, out: Pose): Pose
	table.clear(out)
	for n, vb in pairs(b) do
		local va = a[n] or vb
		out[n] = {
			va[1] + (vb[1] - va[1]) * t,
			va[2] + (vb[2] - va[2]) * t,
			va[3] + (vb[3] - va[3]) * t,
			(va[4] or 0) + ((vb[4] or 0) - (va[4] or 0)) * t,
			(va[5] or 0) + ((vb[5] or 0) - (va[5] or 0)) * t,
		}
	end
	return out
end
local function copyPose(p: Pose): Pose
	local c = {}
	for n, a in pairs(p) do
		c[n] = { a[1], a[2], a[3], a[4] or 0, a[5] or 0 }
	end
	return c
end

-- m は Motor6D か、新しい関節方式（AnimationConstraint）。どちらも Transform を持つ
-- rot：関節の向き。R15 はほぼ向きなし、R6 は横や後ろを向いているので、角度をその向きに直して書く
type Joint = { m: any, rot: CFrame, rotInv: CFrame, lastW: CFrame?, base: CFrame? }
type Rig = {
	model: Model,
	joints: { [string]: Joint },
	r6: boolean, -- ひじ・腰がない体（ひじの曲げは肩に、腰のひねりは体全体に回す）
	t: number, -- この体の時計（ヒットストップ中は止まる）
	freezeUntil: number, -- os.clock
	swingT: number?,
	swingN: number,
	swingKind: string,
	swingFrom: Pose?,
	hitT: number?,
	hitDir: Vector3,
	hitHeavy: boolean,
	shotT: number?,
	drawT: number?,
	aimUntil: number,
	combatUntil: number,
	lean: number,
	leanV: number,
	bank: number,
	lastYaw: number?,
	yawRate: number,
	prevSpeed: number,
	accel: number,
	stanceW: number,
	aimW: number,
	culled: boolean,
	arms: Pose, -- このフレームの腕
	add: Pose, -- このフレームの足し分
	work: Pose,
	conns: { RBXScriptConnection },
}
local rigs: { [Model]: Rig } = {}

local function weaponOf(model: Model): (string?, any)
	local tool = model:FindFirstChildOfClass("Tool")
	local id = tool and tool:GetAttribute("WeaponId")
	return id, id and Config.Weapons[id]
end
local function meleeKind(model: Model): string
	if CollectionService:HasTag(model, "MafiaNPC") then
		return "npc"
	end
	local id, w = weaponOf(model)
	if w and w.melee and id ~= "Fists" then
		return "blade"
	end
	return "fists"
end

local function isJoint(d: Instance): string?
	if d:IsA("Motor6D") or d:IsA("AnimationConstraint") then
		return IS_JOINT[d.Name]
	end
	return nil
end
local function findJoints(rig: Rig)
	for _, d in ipairs(rig.model:GetDescendants()) do
		local key = isJoint(d)
		if key and not rig.joints[key] then
			local rot = CFrame.new()
			if d:IsA("Motor6D") then
				rot = d.C0.Rotation
			elseif d:IsA("AnimationConstraint") and d.Attachment0 then
				rot = d.Attachment0.CFrame.Rotation
			end
			rig.joints[key] = { m = d, rot = rot, rotInv = rot:Inverse() }
		end
	end
	rig.r6 = rig.joints.Root ~= nil and rig.joints.Waist == nil
end

local function startSwing(rig: Rig, n: number, startT: number)
	rig.swingFrom = rig.swingT and copyPose(rig.arms) or nil
	rig.swingT = startT
	rig.swingKind = meleeKind(rig.model)
	rig.swingN = math.clamp(n, 1, rig.swingKind == "blade" and #BLADE_MOVES or #FIST_MOVES)
	rig.combatUntil = math.max(rig.combatUntil, startT + 5)
end

local function track(model: Model)
	if rigs[model] or not model:IsA("Model") then
		return
	end
	local rig: Rig = {
		model = model,
		joints = {},
		r6 = false,
		t = 0,
		freezeUntil = 0,
		swingT = nil,
		swingN = 1,
		swingKind = "fists",
		swingFrom = nil,
		hitT = nil,
		hitDir = Vector3.zero,
		hitHeavy = false,
		shotT = nil,
		drawT = nil,
		aimUntil = 0,
		combatUntil = 0,
		lean = 0,
		leanV = 0,
		bank = 0,
		lastYaw = nil,
		yawRate = 0,
		prevSpeed = 0,
		accel = 0,
		stanceW = 0,
		aimW = 0,
		culled = false,
		arms = {},
		add = {},
		work = {},
		conns = {},
	}
	rigs[model] = rig
	local isMine = model == player.Character
	local function on(name: string, fn: () -> ())
		table.insert(rig.conns, model:GetAttributeChangedSignal(name):Connect(fn))
	end
	on("SwingAt", function()
		-- 自分の振りはクリックした瞬間に始めているので、サーバーからの合図は使わない
		if not isMine then
			startSwing(rig, model:GetAttribute("SwingN") or 1, rig.t)
		end
	end)
	on("AttackAt", function()
		local at = model:GetAttribute("AttackAt")
		if typeof(at) == "number" then
			-- NPC：当たる 0.3 秒前から溜めを見せる
			local lead = at - workspace:GetServerTimeNow()
			startSwing(rig, model:GetAttribute("SwingN") or 1, rig.t + lead - TIMING.npc[2] + 0.06)
		end
	end)
	on("HitAt", function()
		local dir = model:GetAttribute("HitDir")
		rig.hitT = rig.t
		rig.hitDir = typeof(dir) == "Vector3" and dir or Vector3.zero
		rig.hitHeavy = model:GetAttribute("HitHeavy") == true
		rig.combatUntil = math.max(rig.combatUntil, rig.t + 5)
	end)
	on("ShotAt", function()
		rig.shotT = rig.t
		rig.aimUntil = rig.t + 2.5
	end)
	on("DrawAt", function()
		rig.drawT = rig.t
		rig.aimUntil = rig.t + 2.5
	end)
	on("ParryUntil", function()
		rig.combatUntil = math.max(rig.combatUntil, rig.t + 5)
	end)
	findJoints(rig)
	table.insert(
		rig.conns,
		model.DescendantAdded:Connect(function(d)
			if isJoint(d) then
				findJoints(rig)
			end
		end)
	)
end
local function untrack(model: Model)
	local rig = rigs[model]
	if rig then
		for _, c in ipairs(rig.conns) do
			c:Disconnect()
		end
		rigs[model] = nil
	end
end

local function addTo(add: Pose, n: string, a: Angles, w: number)
	local o = add[n]
	if not o then
		o = { 0, 0, 0, 0, 0 }
		add[n] = o
	end
	o[1] += a[1] * w
	o[2] += a[2] * w
	o[3] += a[3] * w
	o[4] += (a[4] or 0) * w
	o[5] += (a[5] or 0) * w
end
-- 姿勢を「腕」と「足し分」に分けて入れる。
-- 腕は後から入れた動きが上に重なる（構え → 振り → 受け流し・銃 → 殴られた の順に呼ぶ）
local function apply(rig: Rig, pose: Pose, w: number, armW: { [string]: number }, bodyW: number?)
	w = math.clamp(w, 0, 1)
	local bw = bodyW or w
	for n, a in pairs(pose) do
		if ARM[n] then
			if w > 0.001 then
				local o = rig.arms[n]
				if not o then
					o = { 0, 0, 0, 0 }
					rig.arms[n] = o
				end
				local W = armW[n] or 0
				if W <= 0 then
					o[1], o[2], o[3] = a[1], a[2], a[3]
					armW[n] = w
				else
					o[1] += (a[1] - o[1]) * w
					o[2] += (a[2] - o[2]) * w
					o[3] += (a[3] - o[3]) * w
					armW[n] = W + (1 - W) * w
				end
			end
		elseif bw > 0.001 then
			addTo(rig.add, n, a, bw)
		end
	end
end

-- 1フレーム分の姿勢を作る
local armWeights: { [string]: number } = {}
local function poseRig(rig: Rig, dt: number, root: BasePart, hum: Humanoid)
	local model = rig.model
	local t = rig.t
	local add = rig.add
	for _, a in pairs(add) do
		a[1], a[2], a[3], a[4], a[5] = 0, 0, 0, 0, 0
	end
	table.clear(armWeights)

	-- 走り：速さで前に傾き、曲がる方へ体を倒す。急に止まるとつんのめる（ばね）
	local speed = flat(root.AssemblyLinearVelocity).Magnitude
	local accel = (speed - rig.prevSpeed) / math.max(dt, 1 / 240)
	rig.prevSpeed = speed
	rig.accel += (accel - rig.accel) * (1 - math.exp(-dt * 12))
	local sprint = model:GetAttribute("Sprinting") == true and speed > 18
	local leanTarget = -0.075 * math.min(speed / 16, 1.6)
		+ (sprint and -0.07 or 0)
		+ math.clamp(rig.accel, -60, 0) * 0.004
	rig.leanV += ((leanTarget - rig.lean) * 120 - rig.leanV * 13) * dt
	rig.lean += rig.leanV * dt
	local yaw = angleOf(root.CFrame.LookVector)
	local rate = rig.lastYaw and wrapAngle(yaw - rig.lastYaw) / math.max(dt, 1 / 240) or 0
	rig.lastYaw = yaw
	rig.yawRate += (rate - rig.yawRate) * (1 - math.exp(-dt * 8))
	local bankTarget = math.clamp(rig.yawRate * 0.05 * math.min(speed / 16, 1.5), -0.3, 0.3)
	rig.bank += (bankTarget - rig.bank) * (1 - math.exp(-dt * 8))
	addTo(add, "Root", { rig.lean, 0, rig.bank }, 1)
	addTo(add, "Neck", { -rig.lean * 0.5, 0, -rig.bank * 0.5 }, 1)
	-- 踏み込み中は低い姿勢
	local low = math.clamp((speed - 35) / 25, 0, 1)
	if low > 0 then
		apply(rig, {
			Root = { -0.4, 0, 0, -0.35 },
			RightHip = { 0.45, 0, 0 },
			LeftHip = { 0.2, 0, 0 },
			RightKnee = { -0.6, 0, 0 },
			LeftKnee = { -0.6, 0, 0 },
		}, low, armWeights)
	end

	local id, w = weaponOf(model)
	local isNpc = CollectionService:HasTag(model, "MafiaNPC")
	local melee = isNpc or (w and w.melee)
	local now = workspace:GetServerTimeNow()

	-- 構え（戦っている間だけ。走っているときは腕を振る）
	local stanceTarget = (melee and t < rig.combatUntil and not sprint and low < 0.5) and 1 or 0
	rig.stanceW += (stanceTarget - rig.stanceW) * (1 - math.exp(-dt * 8))
	local stance = (w and w.melee and id ~= "Fists") and BLADE_STANCE or FIST_STANCE

	-- 振り：溜め → 当たる → 振り切り → 構えに戻る
	local swingPose: Pose?, swingW = nil, 0
	if rig.swingT then
		local kind = rig.swingKind
		local tm = TIMING[kind] or TIMING.fists
		local moves = kind == "blade" and BLADE_MOVES or FIST_MOVES
		local move = moves[rig.swingN] or moves[1]
		local base = kind == "blade" and BLADE_STANCE or FIST_STANCE
		local finisher = rig.swingN == #moves and kind ~= "npc"
		-- しめは少しゆっくり（素手のヤクザキックは溜めが大きいのでさらに長め）
		local st = (t - rig.swingT) / (finisher and (kind == "fists" and 1.5 or 1.25) or 1)
		local from = rig.swingFrom or base
		local work = rig.work
		local pose: Pose?, weight = nil, 1
		if st < 0 then
			pose = nil
		elseif st < tm[1] then
			pose = lerpPose(from, move[1], easeOut(st / tm[1]), work)
		elseif st < tm[2] then
			pose = lerpPose(move[1], move[2], (st - tm[1]) / (tm[2] - tm[1]), work)
		elseif st < tm[3] then
			pose = lerpPose(move[2], move[3], easeOut((st - tm[2]) / (tm[3] - tm[2])), work)
		elseif st < tm[4] then
			local k = smooth((st - tm[3]) / (tm[4] - tm[3]))
			pose = lerpPose(move[3], base, k, work)
			weight = math.max(1 - k, rig.stanceW)
		else
			rig.swingT = nil
			rig.swingFrom = nil
		end
		swingPose, swingW = pose, pose and weight or 0
	end
	-- 振りのコマは構えを含んだ形なので、胴の足し分は振りの分だけ構えを減らす
	apply(rig, stance, rig.stanceW, armWeights, rig.stanceW * (1 - swingW))
	-- 素手の構えでは、ひざで小さくリズムを取る（止まっていても戦っている感じ）
	if stance == FIST_STANCE and rig.stanceW > 0.05 then
		local k = rig.stanceW * (1 - swingW)
		addTo(add, "Root", { 0, 0, math.sin(t * 6.5) * 0.03, math.sin(t * 13) * 0.05 - 0.03 }, k)
		addTo(add, "RightKnee", { -0.12 + math.sin(t * 13) * 0.08, 0, 0 }, k)
		addTo(add, "LeftKnee", { -0.12 + math.sin(t * 13) * 0.08, 0, 0 }, k)
	end
	if swingPose then
		apply(rig, swingPose, swingW, armWeights)
	end

	-- 受け流しの構え（刀を横に）
	local parryLeft = (model:GetAttribute("ParryUntil") or 0) - now
	if parryLeft > 0 then
		apply(rig, PARRY_POSE, math.clamp(parryLeft / 0.12, 0, 1), armWeights)
	end

	-- 銃：構える → 撃つと反動 → しばらくしたら下ろす。リロード
	if w and w.gun then
		local aimTarget = t < rig.aimUntil and 1 or 0
		local rate2 = aimTarget > rig.aimW and 10 or 4
		rig.aimW += (aimTarget - rig.aimW) * (1 - math.exp(-dt * rate2))
		local aim = id == "Revolver" and REVOLVER_AIM or PISTOL_AIM
		apply(rig, aim, rig.aimW, armWeights)
		if rig.shotT then
			local since = t - rig.shotT
			local big = id == "Revolver"
			local kick = (big and 0.6 or 0.3) * math.exp(-since * (big and 11 or 16))
			if kick > 0.005 then
				local o = rig.arms.RightShoulder
				if o and (armWeights.RightShoulder or 0) > 0 then
					o[1] += kick
				end
				local e = rig.arms.RightElbow
				if e and (armWeights.RightElbow or 0) > 0 then
					e[1] += kick * 0.6
				end
				addTo(add, "Waist", { kick * 0.3, 0, 0 }, 1)
				addTo(add, "Neck", { kick * 0.2, 0, 0 }, 1)
			end
		end
		local reloadLeft = (model:GetAttribute("ReloadUntil") or 0) - now
		if reloadLeft > 0 then
			local r = copyPose(RELOAD_POSE)
			r.LeftElbow[1] += math.sin(t * 18) * 0.15
			apply(rig, r, math.min(1, reloadLeft / 0.15), armWeights)
		end
	else
		rig.aimW = 0
	end

	-- 殴られた：殴られた向きへのけぞる。しめ（重い一撃）では倒れて起き上がる
	if rig.hitT then
		local since = t - rig.hitT
		local dl = root.CFrame:VectorToObjectSpace(rig.hitDir)
		if rig.hitHeavy and since < KNOCKDOWN.up then
			local k
			if since < KNOCKDOWN.fall then
				k = easeOut(since / KNOCKDOWN.fall)
			elseif since < KNOCKDOWN.hold then
				k = 1
			else
				k = 1 - smooth((since - KNOCKDOWN.hold) / (KNOCKDOWN.up - KNOCKDOWN.hold))
			end
			apply(rig, dl.Z < -0.3 and DOWN_FRONT or DOWN_BACK, k, armWeights)
		elseif since < 0.5 then
			local e = since < 0.06 and since / 0.06 or math.exp(-(since - 0.06) * 7)
			addTo(add, "Waist", { 0.4 * dl.Z, 0, -0.35 * dl.X }, e)
			addTo(add, "Neck", { 0.35 * dl.Z, 0, -0.25 * dl.X }, e)
			addTo(add, "Root", { 0.12 * dl.Z, 0, -0.1 * dl.X }, e)
			apply(rig, {
				RightShoulder = { 0.35, 0, 0.45 },
				LeftShoulder = { 0.35, 0, -0.45 },
				RightElbow = { 0.6, 0, 0 },
				LeftElbow = { 0.6, 0, 0 },
			}, e * 0.6, armWeights)
		else
			rig.hitT = nil
		end
	end
	-- よろけ：ふらつく
	if (model:GetAttribute("StaggerUntil") or 0) > now then
		addTo(add, "Waist", { -0.12, 0, math.sin(t * 14) * 0.08 }, 1)
		addTo(add, "Neck", { -0.15, 0, math.sin(t * 11 + 1) * 0.1 }, 1)
	end
	return armWeights
end

-- 関節に書く。アニメが書いていない関節は前の値が残るので、自分が書いた値なら元の値から計算し直す
local function writeJoint(j: Joint, arm: Angles?, armW: number, add: Angles?)
	local cur = j.m.Transform
	local base = (j.lastW ~= nil and cur == j.lastW and j.base) or cur
	j.base = base
	local out = base
	if arm and armW > 0.001 then
		out = out:Lerp(j.rotInv * CFrame.Angles(arm[1], arm[2], arm[3]) * j.rot, math.min(armW, 1))
	end
	if add and (add[1] ~= 0 or add[2] ~= 0 or add[3] ~= 0 or add[4] ~= 0 or add[5] ~= 0) then
		out = out * (j.rotInv * CFrame.new(0, add[4], add[5]) * CFrame.Angles(add[1], add[2], add[3]) * j.rot)
	end
	j.m.Transform = out
	j.lastW = out
end
local function restoreRig(rig: Rig)
	for _, j in pairs(rig.joints) do
		if j.lastW and j.base and j.m.Transform == j.lastW then
			j.m.Transform = j.base
		end
		j.lastW = nil
	end
end

local MOTION_RANGE = 160
RunService.Stepped:Connect(function(_, dt)
	dt = math.min(dt, 0.1)
	local camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position or Vector3.zero
	local clockNow = os.clock()
	-- 受け流しのスロー中は全員の動きをゆっくりに
	local timeScale = 1 - 0.65 * camFx.slow
	for model, rig in pairs(rigs) do
		if not model.Parent then
			untrack(model)
			continue
		end
		local hum = model:FindFirstChildOfClass("Humanoid")
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local far = model ~= player.Character and (root and (root.Position - eye).Magnitude > MOTION_RANGE)
		if not hum or not root or hum.Health <= 0 or far then
			if not rig.culled then
				restoreRig(rig)
				rig.culled = true
			end
			continue
		end
		rig.culled = false
		if clockNow >= rig.freezeUntil then
			rig.t += dt * timeScale
		end
		local weights = poseRig(rig, dt, root, hum)
		if rig.r6 then
			-- 腰がないので腰のひねりは体全体で、ひじがないので曲げの一部を肩で見せる
			local waist = rig.add.Waist
			if waist then
				addTo(rig.add, "Root", waist, 1)
			end
			for _, side in ipairs({ "Right", "Left" }) do
				local sh, el = rig.arms[side .. "Shoulder"], rig.arms[side .. "Elbow"]
				if sh and el and (weights[side .. "Shoulder"] or 0) > 0 then
					sh[1] += el[1] * 0.3
				end
			end
		end
		for name, j in pairs(rig.joints) do
			writeJoint(j, rig.arms[name], weights[name] or 0, rig.add[name])
		end
	end
end)

-- 自分の振り（クリックした瞬間）
motionOwnSwing = function(n: number, _finisher: boolean)
	local ch = player.Character
	local rig = ch and rigs[ch]
	if rig then
		startSwing(rig, n, rig.t)
	end
end
-- ヒットストップ：自分と、当たった場所にいる相手の動きを一瞬止める
motionFreeze = function(pos: Vector3?, duration: number)
	local untilT = os.clock() + duration
	local ch = player.Character
	if ch and rigs[ch] then
		rigs[ch].freezeUntil = untilT
	end
	if pos then
		for model, rig in pairs(rigs) do
			local r = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if r and model ~= ch and (r.Position - pos).Magnitude < 4 then
				rig.freezeUntil = untilT
			end
		end
	end
end

-- 追いかけるキャラ：プレイヤー全員と NPC 全員
local function watchPlayer(p: Player)
	if p.Character then
		track(p.Character)
	end
	p.CharacterAdded:Connect(track)
	p.CharacterRemoving:Connect(untrack)
end
for _, p in ipairs(Players:GetPlayers()) do
	watchPlayer(p)
end
Players.PlayerAdded:Connect(watchPlayer)
for _, m in ipairs(CollectionService:GetTagged("MafiaNPC")) do
	track(m)
end
CollectionService:GetInstanceAddedSignal("MafiaNPC"):Connect(track)
CollectionService:GetInstanceRemovedSignal("MafiaNPC"):Connect(untrack)

refreshHUD()
refreshWeaponPanel()

--------------------------------------------------------------------------------
-- 古い看板のちらつき（見た目だけなので各プレイヤーの画面で動かす）
--------------------------------------------------------------------------------
do
	local flickers: { [BasePart]: { guis: { SurfaceGui }, base: { number }, nextAt: number, off: boolean } } = {}
	local function track(d: Instance)
		if d:IsA("BasePart") and d:GetAttribute("Flicker") and not flickers[d] then
			local guis, base = {}, {}
			for _, g in ipairs(d:GetChildren()) do
				if g:IsA("SurfaceGui") then
					table.insert(guis, g)
					table.insert(base, g.Brightness)
				end
			end
			flickers[d] = { guis = guis, base = base, nextAt = os.clock() + math.random() * 4, off = false }
		end
	end
	task.spawn(function()
		local mapFolder = workspace:WaitForChild("Map", 30)
		if not mapFolder then
			return
		end
		for _, d in ipairs(mapFolder:GetDescendants()) do
			track(d)
		end
		mapFolder.DescendantAdded:Connect(track)
		while true do
			task.wait(0.05)
			local now = os.clock()
			for part, f in pairs(flickers) do
				if not part.Parent then
					flickers[part] = nil
				elseif now >= f.nextAt then
					f.off = not f.off
					for i, g in ipairs(f.guis) do
						g.Brightness = f.off and f.base[i] * 0.12 or f.base[i]
					end
					-- 消えるのは一瞬、点いているのは長め（たまに続けてパチパチする）
					f.nextAt = now
						+ (
							f.off and (0.04 + math.random() * 0.12)
							or (math.random() < 0.3 and 0.08 or 1 + math.random() * 5)
						)
				end
			end
		end
	end)

	-- 豆電球の看板: 3つおきに順番に明るくなって、光が流れて見える
	local chasers: { [BasePart]: number } = {}
	local function trackChase(d: Instance)
		if d:IsA("BasePart") then
			local phase = d:GetAttribute("Chase")
			if typeof(phase) == "number" then
				chasers[d] = phase
			end
		end
	end
	task.spawn(function()
		local mapFolder = workspace:WaitForChild("Map", 30)
		if not mapFolder then
			return
		end
		for _, d in ipairs(mapFolder:GetDescendants()) do
			trackChase(d)
		end
		mapFolder.DescendantAdded:Connect(trackChase)
		local step = 0
		while true do
			task.wait(0.22)
			step = (step + 1) % 3
			for part, phase in pairs(chasers) do
				if not part.Parent then
					chasers[part] = nil
				else
					part.Transparency = phase == step and 0 or 0.72
				end
			end
		end
	end)
end
