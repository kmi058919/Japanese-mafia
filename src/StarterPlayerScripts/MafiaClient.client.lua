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

local Config = require(ReplicatedStorage:WaitForChild("MafiaConfig"))
local Text = Config.Text
local SFX = Config.Sounds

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
local function playUI(id, volume, pitch)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.5
	s.PlaybackSpeed = pitch or 1
	s.Parent = SoundService
	s:Play()
	Debris:AddItem(s, 4)
end
local function playAt(id, pos, volume, pitch)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.PlaybackSpeed = pitch or 1
	s.RollOffMaxDistance = 140
	s.Parent = a
	s:Play()
	Debris:AddItem(a, 4)
end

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

-- 画面の揺れ（RenderStepped で減衰させる）
local shakeAmp = 0
local function shake(amount)
	shakeAmp = math.max(shakeAmp, amount)
end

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
			weaponHint.Text = "NO AMMO — black market"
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
		playUI(SFX.ui, 0.4, 0.7)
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
	playUI(SFX.ui, 0.5)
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
			while raidState == "warning" and os.clock() < endT do
				raidText.Text = Text.raidWarning:format(math.ceil(endT - os.clock()))
				flip = not flip
				raidBanner.BackgroundColor3 = flip and Color3.fromRGB(200, 20, 30) or Color3.fromRGB(110, 10, 15)
				playUI(SFX.alarm, 0.55, flip and 0.8 or 0.65)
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
			playUI(SFX.cash, 0.6, 1.2)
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
	playUI(SFX.draw, 0.7, 0.8)
	playUI(SFX.cash, 0.5, 0.6)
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
	playUI(SFX.ui, 0.5)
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
		playUI(SFX.ui, 0.5, 0.8)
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
		playUI(SFX.draw, 0.6, 1.1)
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
		playUI(SFX.draw, 0.8, 0.7)
		playUI(SFX.cash, 0.5, 0.5)
	elseif kind == "betrayed" then
		local me = {
			family = player:GetAttribute("FamilyKanji") or "",
			color = player:GetAttribute("FamilyColor") or COLORS.white,
		}
		playCeremony("裏", d.by, me, "BETRAYED   ·   The sakazuki is broken.", COLORS.bad)
		playUI(SFX.ko, 0.6, 0.8)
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
		playUI(danger and SFX.alarm or SFX.cash, 0.6, danger and 0.7 or 1)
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

R.Dialog.OnClientEvent:Connect(function(d)
	dialog.Visible = true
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
	Size = UDim2.fromOffset(470, 330),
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
	Position = UDim2.fromOffset(20, 256),
	Size = UDim2.fromOffset(280, 22),
	TextSize = 14,
	Text = "",
})
local sList = new("Frame", {
	Position = UDim2.fromOffset(20, 60),
	Size = UDim2.fromOffset(430, 190),
	BackgroundTransparency = 1,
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
			Size = UDim2.new(1, 0, 0, 56),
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
				playUI(SFX.cash, 0.6, 1.3)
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
-- 画面の揺れ
--------------------------------------------------------------------------------
local safeCheck = 0
RunService.RenderStepped:Connect(function(dt)
	local hum = getHum()
	if hum then
		if shakeAmp > 0.01 then
			hum.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * shakeAmp
			shakeAmp *= math.exp(-dt * 14)
		elseif hum.CameraOffset ~= Vector3.zero then
			hum.CameraOffset = Vector3.zero
			shakeAmp = 0
		end
	end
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
		playAt(SFX.hit, d.pos, heavy and 0.8 or 0.55, heavy and 0.8 or 1.1)
		if mine then
			shake(heavy and 0.9 or 0.4)
		elseif hurtMe then
			shake(0.7)
		end
	elseif kind == "shot" then
		tracer(d.from, d.to)
		playAt(SFX.gun, d.from, d.heavy and 1 or 0.8, d.heavy and 1.05 or 1.6)
		if not d.hit then
			spark(d.to, false, Color3.fromRGB(255, 200, 120))
		end
		if d.userId == player.UserId then
			shake(0.35)
		end
	elseif kind == "draw" then
		local ch = charOf(d.userId)
		local head = ch and ch:FindFirstChild("Head")
		if head then
			playAt(SFX.reload, head.Position, 0.5, 1.4)
		end
	elseif kind == "guard" then
		local ch = charOf(d.userId)
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		if root then
			playAt(SFX.draw, root.Position, 0.45, 1.6)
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
		playAt(SFX.hit, d.pos, 1, 1.9)
		floatText(d.pos + Vector3.new(0, 1.5, 0), "PARRY", Color3.fromRGB(190, 225, 255), 34)
		if d.to == player.UserId or d.by == player.UserId then
			shake(0.6)
		end
	elseif kind == "shotCancel" then
		toast("Knocked off aim!", "bad")
	elseif kind == "reload" then
		reloadingUntil = os.clock() + d.time
		refreshWeaponPanel()
		local root = getRoot()
		if root then
			playAt(SFX.reload, root.Position, 0.5, 0.9)
		end
	elseif kind == "ko" then
		if d.userId == player.UserId then
			floatText(d.pos + Vector3.new(0, 1.5, 0), "+¥" .. Config.FormatMoney(d.amount), COLORS.gold, 30)
			playUI(SFX.cash, 0.5, 1.1)
		end
		playAt(SFX.ko, d.pos, 0.5, 1)
	elseif kind == "cash" then
		floatText(d.pos + Vector3.new(0, 2, 0), "+¥" .. Config.FormatMoney(d.amount), COLORS.gold, 32)
		playUI(SFX.cash, 0.6, 1.25)
	elseif kind == "claim" then
		local ring = fxPart(
			Vector3.new(0.3, 2, 2),
			CFrame.new(d.pos) * CFrame.Angles(0, 0, math.pi / 2),
			d.color,
			Enum.PartType.Cylinder
		)
		TweenService:Create(ring, TweenInfo.new(0.5), { Size = Vector3.new(0.3, 22, 22), Transparency = 1 }):Play()
		Debris:AddItem(ring, 0.55)
		playAt(SFX.draw, d.pos, 0.7, 0.9)
	elseif kind == "alarm" then
		for i = 0, 3 do
			task.delay(i * 0.35, function()
				playAt(SFX.alarm, d.pos, 0.8, 0.55)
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
		end
		-- Roblox標準の Animate スクリプトが拾って振りのアニメを出す
		local anim = Instance.new("StringValue")
		anim.Name = "toolanim"
		anim.Value = localCombo == #w.damage and "Lunge" or "Slash"
		anim.Parent = tool
		local root = getRoot()
		if root then
			playAt(SFX.swing, root.Position, 0.45, (id == "Fists" and 1.5 or 1) + localCombo * 0.06)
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
	playAt(SFX.draw, root.Position, 0.5, 1.3)
	shake(0.25)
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
	shakeAmp = 0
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
