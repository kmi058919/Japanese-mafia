--[[
	MafiaServer (Script)
	置き場所: ServerScriptService > MafiaServer

	ゲームのルールをすべてサーバーで決めます（ズル防止）。
	  ・お金 / 階級 / 弾 はプレイヤーの Attribute に入れる（画面はそれを読むだけ）
	  ・NPC（チンピラ / 黒鉄組の組員 / 突撃班 / 自分の組の上の人）
	  ・店の縄張りと用心棒代、黒鉄組の金庫、自分の事務所への突撃
	  ・近接（素手・木刀）とピストル
	試作品なのでセーブはしません（抜けるとリセット）。
]]

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("MafiaConfig"))
local World = require(script.Parent:WaitForChild("MafiaWorld"))
local Looks = require(script.Parent:WaitForChild("MafiaLooks"))
local Text = Config.Text

Players.CharacterAutoLoads = false

--------------------------------------------------------------------------------
-- 通信用の RemoteEvent / RemoteFunction
--------------------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "MafiaRemotes"
local function newRemote(class, name)
	local r = Instance.new(class)
	r.Name = name
	r.Parent = remotes
	return r
end
local R = {
	Attack = newRemote("RemoteEvent", "Attack"),
	Shoot = newRemote("RemoteEvent", "Shoot"),
	Reload = newRemote("RemoteEvent", "Reload"),
	FX = newRemote("RemoteEvent", "FX"),
	Toast = newRemote("RemoteEvent", "Toast"),
	Knockback = newRemote("RemoteEvent", "Knockback"),
	Raid = newRemote("RemoteEvent", "Raid"),
	Dialog = newRemote("RemoteEvent", "Dialog"),
	Promoted = newRemote("RemoteEvent", "Promoted"),
	OpenShop = newRemote("RemoteEvent", "OpenShop"),
	Parry = newRemote("RemoteEvent", "Parry"),
	Sprint = newRemote("RemoteEvent", "Sprint"), -- Shift で走る
	Hench = newRemote("RemoteFunction", "Hench"), -- 子分を育てる・名前を付ける
	Sakazuki = newRemote("RemoteEvent", "Sakazuki"), -- 盃（同盟）
	Event = newRemote("RemoteEvent", "Event"), -- 街のイベント
	Promote = newRemote("RemoteFunction", "Promote"),
	Buy = newRemote("RemoteFunction", "Buy"),
}
remotes.Parent = ReplicatedStorage

--------------------------------------------------------------------------------
-- マップ
--------------------------------------------------------------------------------
local world = World.build()
local npcFolder = Instance.new("Folder")
npcFolder.Name = "NPCs"
npcFolder.Parent = workspace

--------------------------------------------------------------------------------
-- 小道具
--------------------------------------------------------------------------------
local function serverNow()
	return workspace:GetServerTimeNow()
end
local function fmt(n)
	return Config.FormatMoney(n)
end
local function toast(player, text, kind)
	if player and player.Parent then
		R.Toast:FireClient(player, text, kind or "info")
	end
end
local function getRank(player)
	return player:GetAttribute("Rank") or 1
end
local function rankMult(player)
	return Config.Ranks[getRank(player)].mult
end
local function getMoney(player)
	return player:GetAttribute("Money") or 0
end
local function addMoney(player, amount)
	player:SetAttribute("Money", math.max(0, math.floor(getMoney(player) + amount)))
end
-- 街のイベントの状態（祭り・闇市）
local cityEvent = { festivalUntil = 0, saleUntil = 0 }
local function festivalMult()
	return os.clock() < cityEvent.festivalUntil and Config.Events.Festival.mult or 1
end
local function itemPrice(item)
	if item.ammoFor and os.clock() < cityEvent.saleUntil then
		return math.floor(item.price * Config.Events.BlackSale.mult)
	end
	return item.price
end

-- 盃を交わした兄弟分（いなければ nil）
local function allyOf(player: Player?): Player?
	local id = player and player:GetAttribute("AllyUserId") or 0
	if id == 0 then
		return nil
	end
	return Players:GetPlayerByUserId(id)
end
-- player はこの UserId の組の人か（本人か兄弟分）
local function friendOfUid(player: Player, uid: number): boolean
	if player.UserId == uid then
		return true
	end
	local a = allyOf(player)
	return a ~= nil and a.UserId == uid
end
local function charParts(model)
	if not model then
		return nil, nil
	end
	return model:FindFirstChildOfClass("Humanoid"), model:FindFirstChild("HumanoidRootPart")
end
local function isAlive(model)
	local hum = model and model.Parent and model:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end
local function isStaggered(model)
	return (model:GetAttribute("StaggerUntil") or 0) > serverNow()
end
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end
local function randRange(r)
	return r[1] + math.random() * (r[2] - r[1])
end
local function makePrompt(parent, action, object, hold, key, dist)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = action
	pp.ObjectText = object or ""
	pp.HoldDuration = hold or 0
	pp.KeyboardKeyCode = key or Enum.KeyCode.E
	if key == Enum.KeyCode.F then
		pp.GamepadKeyCode = Enum.KeyCode.ButtonY
	end
	pp.MaxActivationDistance = dist or 10
	pp.RequiresLineOfSight = false
	pp.Parent = parent
	return pp
end
local function billboard(part, offsetY, width, height)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(width or 220, height or 60)
	bb.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	bb.MaxDistance = 70
	bb.LightInfluence = 0
	bb.Parent = part
	return bb
end
local function bbLabel(bb, y, h, text, color, font)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromScale(0, y)
	t.Size = UDim2.fromScale(1, h)
	t.Font = font or Enum.Font.GothamBold
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.3
	t.Parent = bb
	return t
end

--------------------------------------------------------------------------------
-- 事務所の土地
--------------------------------------------------------------------------------
local plots = world.plots
local function newRaidState(firstDelay)
	return { state = "idle", nextAt = os.clock() + randRange(firstDelay), raiders = {}, steal = 0, spawned = 0 }
end
for _, plot in ipairs(plots) do
	plot.owner = nil
	plot.hq = nil
	plot.hqNPCs = {}
	plot.token = 0
	plot.raid = newRaidState(Config.RAID_FIRST_DELAY)
end
local function plotOf(player)
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			return plot
		end
	end
	return nil
end
local function inLot(plot, pos)
	return pos.X >= plot.lotMin.X and pos.X <= plot.lotMax.X and pos.Z >= plot.lotMin.Z and pos.Z <= plot.lotMax.Z
end

--------------------------------------------------------------------------------
-- NPC
--------------------------------------------------------------------------------
-- Roblox標準の R15 アニメーション（待機 / 歩き）。殴る動きは各画面がコードで付ける（MafiaClient の「モーション」）
local ANIMS = {
	idle = "rbxassetid://507766666",
	walk = "rbxassetid://507777826",
}
local npcs = {} -- [model] = npc（戦うNPCだけ）

-- 役ごとの服装（中身は MafiaLooks）
local function lookFor(role)
	return Looks.outfit(role)
end

local function buildRig(colors)
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = colors.skin
	desc.TorsoColor = colors.top
	desc.LeftArmColor = colors.top
	desc.RightArmColor = colors.top
	desc.LeftLegColor = colors.legs
	desc.RightLegColor = colors.legs
	-- 新しい名前（…Async）を先に試し、古い Studio なら旧名を使う
	local ok, model = pcall(function()
		return (Players :: any):CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		ok, model = pcall(function()
			return (Players :: any):CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
		end)
	end
	if ok and model then
		local animate = model:FindFirstChild("Animate")
		if animate then
			animate:Destroy()
		end
		return model
	end
	warn("[Mafia] NPC rig fallback:", model)
	-- 予備：箱の人形
	local m = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Color = colors.top
	root.Parent = m
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1.2, 1.2, 1.2)
	head.Color = colors.skin
	head.CFrame = root.CFrame * CFrame.new(0, 1.6, 0)
	head.Parent = m
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = head
	weld.Parent = root
	local hum = Instance.new("Humanoid")
	hum.HipHeight = 2
	hum.Parent = m
	m.PrimaryPart = root
	return m
end

local function floorAt(pos)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { npcFolder }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -30, 0), params)
	return hit and hit.Position.Y or pos.Y
end

local function removeNPC(npc)
	if not npc then
		return
	end
	npcs[npc.model] = nil
	if npc.model then
		npc.model:Destroy()
	end
end

-- role: "Thug" / "Guard" / "Raider"（戦う） / "Family" / "Merchant"（戦わない）
-- （中で待つことがあるので、呼ぶ側は task.spawn の中で呼ぶ）
local function spawnNPC(role, cf, opts)
	opts = opts or {}
	local stats = opts.stats or Config.NPC[role]
	local colors = opts.colors or lookFor(role)
	local model = buildRig(colors)
	model.Name = opts.name or role
	local hum, root = charParts(model)
	if not hum or not root then
		model:Destroy()
		return nil
	end
	model.PrimaryPart = root
	hum.DisplayName = opts.display or ""
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 45
	hum.HealthDisplayDistance = 35
	if stats then
		hum.MaxHealth = stats.hp
		hum.Health = stats.hp
		hum.WalkSpeed = stats.speed
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.DisplayWhenDamaged
	else
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.MaxHealth = math.huge
		hum.Health = math.huge
	end
	-- 服・髪・帽子・眼鏡・入れ墨（MafiaLooks）
	pcall(Looks.dress, model, colors)

	local y = floorAt(cf.Position)
	local standCF = CFrame.new(cf.Position.X, y, cf.Position.Z)
		* cf.Rotation
		* CFrame.new(0, hum.HipHeight + root.Size.Y / 2, 0)
	model:PivotTo(standCF)
	model.Parent = npcFolder
	if opts.anchored then
		root.Anchored = true
	else
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
	end

	-- アニメーション
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local tracks = {}
	for key, id in pairs(ANIMS) do
		local anim = Instance.new("Animation")
		anim.AnimationId = id
		local ok, track = pcall(function()
			return animator:LoadAnimation(anim)
		end)
		if ok and track then
			tracks[key] = track
		end
	end
	if tracks.idle then
		tracks.idle.Looped = true
		tracks.idle:Play()
	end
	if tracks.walk then
		tracks.walk.Looped = true
		hum.Running:Connect(function(speed)
			if speed > 0.5 then
				if not tracks.walk.IsPlaying then
					tracks.walk:Play(0.15)
				end
			elseif tracks.walk.IsPlaying then
				tracks.walk:Stop(0.2)
			end
		end)
	end

	local npc = {
		model = model,
		hum = hum,
		root = root,
		role = role,
		stats = stats,
		home = cf.Position,
		homeRot = cf.Rotation,
		tracks = tracks,
		lastAttack = 0,
		lastMoveAt = 0,
	}
	CollectionService:AddTag(model, "MafiaNPC")
	if stats then
		model:SetAttribute("Hostile", opts.hostile ~= false)
		npcs[model] = npc
	end
	if opts.guardFor then
		-- 縄張りの店の見張り：この組（と兄弟分）には手を出さない
		model:SetAttribute("GuardFor", opts.guardFor)
	end

	hum.Died:Connect(function()
		npcs[model] = nil
		model:SetAttribute("Hostile", false)
		local killerId = model:GetAttribute("LastHitBy")
		local killer = killerId and Players:GetPlayerByUserId(killerId)
		local ownerId = model:GetAttribute("OwnerUserId")
		if killer and stats and killer.UserId ~= ownerId then
			local amount = math.floor(stats.reward * rankMult(killer))
			addMoney(killer, amount)
			R.FX:FireAllClients("ko", { pos = root.Position, amount = amount, userId = killer.UserId })
		end
		if opts.onDied then
			task.spawn(opts.onDied, npc, killer)
		end
		task.delay(3, function()
			if model.Parent then
				model:Destroy()
			end
		end)
	end)
	return npc
end

--------------------------------------------------------------------------------
-- 攻撃の判定
--------------------------------------------------------------------------------
-- player から見て model は攻撃していい相手か
local function isHostile(player, model)
	if typeof(model) ~= "Instance" or not model:IsA("Model") or not isAlive(model) then
		return false
	end
	if model == player.Character then
		return false
	end
	local other = Players:GetPlayerFromCharacter(model)
	if CollectionService:HasTag(model, "MafiaNPC") then
		local guardFor = model:GetAttribute("GuardFor")
		if guardFor and friendOfUid(player, guardFor) then
			return false -- 自分の組（兄弟分）の店の見張り
		end
		local ownerId = model:GetAttribute("OwnerUserId")
		if not ownerId then
			return model:GetAttribute("Hostile") == true
		end
		-- 子分: 持ち主の組の一員として扱う
		other = Players:GetPlayerByUserId(ownerId)
		if not other or other == player then
			return false
		end
	end
	if other and allyOf(player) == other then
		return false -- 兄弟分は殴れない
	end
	if other and Config.PVP_ENABLED then
		local _, a = charParts(player.Character)
		local _, b = charParts(model) -- 本人か、その子分
		if a and b and not Config.IsSafeZone(a.Position) and not Config.IsSafeZone(b.Position) then
			return true
		end
	end
	return false
end

local function nearestHostile(player, pos, range)
	local best, bestDist
	local function consider(model)
		if isHostile(player, model) then
			local _, r = charParts(model)
			if r then
				local d = (r.Position - pos).Magnitude
				if d <= range and (not bestDist or d < bestDist) then
					best, bestDist = model, d
				end
			end
		end
	end
	for model in pairs(npcs) do
		consider(model)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p.Character then
			consider(p.Character)
		end
	end
	return best
end

local onOwnerHit -- 子分の仕組みで中身を入れる（下の「子分」）

-- ダメージを与える（プレイヤーにも NPC にも使う）
local function dealDamage(attackerPlayer, attackerModel, target, damage, knockback, stagger, kind)
	local hum, root = charParts(target)
	if not hum or not root or hum.Health <= 0 then
		return false
	end
	local victim = Players:GetPlayerFromCharacter(target)
	if victim and Config.IsSafeZone(root.Position) then
		return false
	end
	if target:FindFirstChildOfClass("ForceField") then
		return false
	end
	-- 日本刀の受け流し：近接攻撃を無効にして、相手をよろけさせる
	if kind ~= "bullet" and (target:GetAttribute("ParryUntil") or 0) > serverNow() then
		target:SetAttribute("ParryUntil", 0)
		local _, aroot = charParts(attackerModel)
		if attackerModel and aroot then
			attackerModel:SetAttribute("StaggerUntil", serverNow() + Config.PARRY_STAGGER)
			local back = flat(aroot.Position - root.Position)
			back = back.Magnitude > 0.05 and back.Unit or Vector3.zAxis
			local pv = back * 30 + Vector3.new(0, 8, 0)
			local ap = Players:GetPlayerFromCharacter(attackerModel)
			if ap then
				R.Knockback:FireClient(ap, pv, Config.PARRY_STAGGER)
			else
				aroot.AssemblyLinearVelocity = pv
			end
		end
		R.FX:FireAllClients("parry", {
			pos = root.Position:Lerp(aroot and aroot.Position or root.Position, 0.4) + Vector3.new(0, 1, 0),
			to = victim and victim.UserId or 0,
			by = attackerPlayer and attackerPlayer.UserId or 0,
		})
		return false
	end
	hum:TakeDamage(damage)
	target:SetAttribute("StaggerUntil", serverNow() + stagger)

	local dir = Vector3.zero
	local _, aroot = charParts(attackerModel)
	if aroot then
		dir = flat(root.Position - aroot.Position)
		dir = dir.Magnitude > 0.05 and dir.Unit or -root.CFrame.LookVector
	end
	-- 殴られた向き・強さ（各画面がのけぞり / ダウンの動きを付ける。HitAt は最後に入れる）
	target:SetAttribute("HitDir", dir)
	target:SetAttribute("HitHeavy", kind == "heavy" or (kind == "bullet" and knockback >= 4))
	target:SetAttribute("HitAt", serverNow())
	local vel = dir * knockback * 9 + Vector3.new(0, knockback * 2.5, 0)
	if victim then
		R.Knockback:FireClient(victim, vel, stagger)
		-- 子分は親分を殴った相手に向かっていく
		if attackerModel and attackerModel ~= target and onOwnerHit then
			onOwnerHit(victim, attackerModel)
		end
	else
		root.AssemblyLinearVelocity = vel
		local npc = npcs[target]
		if npc and attackerModel and attackerModel ~= target then
			npc.forced = attackerModel
		end
		if attackerPlayer then
			target:SetAttribute("LastHitBy", attackerPlayer.UserId)
		end
	end
	R.FX:FireAllClients("hit", {
		pos = root.Position,
		dmg = damage,
		kind = kind,
		by = attackerPlayer and attackerPlayer.UserId or 0,
		to = victim and victim.UserId or 0,
	})
	return true
end

--------------------------------------------------------------------------------
-- NPC の動き（0.15秒ごと）
--------------------------------------------------------------------------------
local function npcMove(npc, pos)
	local t = os.clock()
	if not npc.lastMovePos or (npc.lastMovePos - pos).Magnitude > 1.5 or t - npc.lastMoveAt > 2.5 then
		npc.hum:MoveTo(pos)
		npc.lastMovePos = pos
		npc.lastMoveAt = t
	end
	npc.atHome = false
end

local function npcStop(npc)
	if npc.lastMovePos then
		npc.hum:MoveTo(npc.root.Position)
		npc.lastMovePos = nil
	end
end

local function npcTarget(npc)
	local stats = npc.stats
	local pos = npc.root.Position
	local function leashOK(p)
		return npc.role == "Raider" or (p - npc.home).Magnitude < stats.leash
	end
	local guardFor = npc.model:GetAttribute("GuardFor")
	if npc.forced and guardFor then
		-- 見張りは自分の組（本人・兄弟分・その子分）には向かっていかない
		local f = npc.forced
		local fp = Players:GetPlayerFromCharacter(f)
		local fid = f:GetAttribute("OwnerUserId")
		if not fp and fid then
			fp = Players:GetPlayerByUserId(fid)
		end
		if fp and friendOfUid(fp, guardFor) then
			npc.forced = nil
		end
	end
	if npc.forced then
		local hum, r = charParts(npc.forced)
		if
			hum
			and r
			and hum.Health > 0
			and npc.forced.Parent
			and not Config.IsSafeZone(r.Position)
			and leashOK(r.Position)
		then
			return npc.forced, r, (r.Position - pos).Magnitude
		end
		npc.forced = nil
	end
	local best, bestRoot, bestDist
	for _, p in ipairs(Players:GetPlayers()) do
		if guardFor and friendOfUid(p, guardFor) then
			continue
		end
		local hum, r = charParts(p.Character)
		if hum and r and hum.Health > 0 and not Config.IsSafeZone(r.Position) and leashOK(r.Position) then
			local d = (r.Position - pos).Magnitude
			if d <= stats.aggro and (not bestDist or d < bestDist) then
				best, bestRoot, bestDist = p.Character, r, d
			end
		end
	end
	return best, bestRoot, bestDist
end

local function npcAttack(npc, target, targetRoot)
	local t = os.clock()
	if t - npc.lastAttack < npc.stats.cooldown then
		return
	end
	npc.lastAttack = t
	local look = flat(targetRoot.Position - npc.root.Position)
	if look.Magnitude > 0.1 then
		npc.root.CFrame = CFrame.lookAt(npc.root.Position, npc.root.Position + look)
	end
	-- 攻撃の予兆（クライアントが頭の上を赤く光らせて、溜めの構えを見せる → 受け流しのタイミングがわかる）
	-- 振りの形（1〜3）は毎回変える。動きは各画面が AttackAt を見て付ける
	npc.model:SetAttribute("SwingN", math.random(1, 4)) -- 左右のパンチ（蹴りは使わない）
	npc.model:SetAttribute("AttackAt", serverNow() + 0.3)
	-- 少し溜めてから当たる（この間に殴られてよろけると不発）
	task.delay(0.3, function()
		if npc.hum.Health <= 0 or isStaggered(npc.model) or not isAlive(target) then
			return
		end
		if (targetRoot.Position - npc.root.Position).Magnitude > 6 then
			return
		end
		dealDamage(npc.owner, npc.model, target, npc.stats.damage, 2.2, 0.25, "npc")
	end)
end

-- 子分の動き：親分についていき、親分の敵と戦う
local function stepHenchman(npc)
	local owner = npc.owner
	if not owner or not owner.Parent then
		return
	end
	if isStaggered(npc.model) then
		npcStop(npc)
		return
	end
	local _, oroot = charParts(owner.Character)
	local pos = npc.root.Position
	local ownerDist = oroot and (oroot.Position - pos).Magnitude or 0
	-- 離れすぎたら親分のそばに戻る（建物に引っかかったとき用）
	if oroot and ownerDist > 70 then
		npc.forced = nil
		npc.model:PivotTo(oroot.CFrame * CFrame.new(npc.slot * 2 - 4, 0, 5))
		return
	end
	local target, troot
	if npc.forced then
		local hum, r = charParts(npc.forced)
		if
			hum
			and r
			and hum.Health > 0
			and npc.forced.Parent
			and isHostile(owner, npc.forced)
			and (not oroot or (r.Position - oroot.Position).Magnitude < npc.stats.leash)
		then
			target, troot = npc.forced, r
		else
			npc.forced = nil
		end
	end
	if not target then
		local bestDist
		for model, other in pairs(npcs) do
			-- 親分から見て敵の NPC だけ（自分の組・兄弟分の店の見張りとは喧嘩しない）
			if other.owner == nil and other.hum.Health > 0 and isHostile(owner, model) then
				local d = (other.root.Position - pos).Magnitude
				local nearOwner = not oroot or (other.root.Position - oroot.Position).Magnitude < 30
				if d <= npc.stats.aggro and nearOwner and (not bestDist or d < bestDist) then
					target, troot, bestDist = model, other.root, d
				end
			end
		end
	end
	if target and troot then
		if (troot.Position - pos).Magnitude > 4.2 then
			npcMove(npc, troot.Position)
		else
			npcStop(npc)
			npcAttack(npc, target, troot)
		end
		return
	end
	-- 親分の後ろにつく
	if oroot then
		local spot = (oroot.CFrame * CFrame.new(npc.slot * 3 - 6, 0, 4.5)).Position
		if flat(spot - pos).Magnitude > 3 then
			npcMove(npc, spot)
		else
			npcStop(npc)
		end
	end
end

local function stepNPC(npc)
	if npc.hum.Health <= 0 then
		return
	end
	if npc.role == "Henchman" then
		stepHenchman(npc)
		return
	end
	if npc.root.Position.Y < -40 then
		npc.hum.Health = 0
		return
	end
	if isStaggered(npc.model) then
		npcStop(npc)
		return
	end
	-- 金庫にたどり着いた突撃班は、殴られない限り盗みを優先する（リスポーン狩りもしない）
	local atVault = false
	if npc.role == "Raider" and npc.waypoints and not npc.forced then
		local last = npc.waypoints[#npc.waypoints]
		atVault = last ~= nil and flat(last - npc.root.Position).Magnitude < 6
	end
	local target, troot, dist
	if not atVault then
		target, troot, dist = npcTarget(npc)
	end
	if target and target:FindFirstChildOfClass("ForceField") and npc.forced ~= target then
		target = nil
	end
	if target then
		if dist > 4.2 then
			npcMove(npc, troot.Position)
		else
			npcStop(npc)
			npcAttack(npc, target, troot)
		end
		return
	end
	-- 突撃班は金庫に向かう
	if npc.role == "Raider" and npc.waypoints then
		local wp = npc.waypoints[npc.wpIndex]
		if wp then
			if flat(wp - npc.root.Position).Magnitude < 3.5 and npc.wpIndex < #npc.waypoints then
				npc.wpIndex += 1
				wp = npc.waypoints[npc.wpIndex]
			end
			if flat(wp - npc.root.Position).Magnitude > 2 then
				npcMove(npc, wp)
			else
				npcStop(npc)
			end
		end
		return
	end
	-- 持ち場に戻る
	if flat(npc.home - npc.root.Position).Magnitude > 3 then
		npcMove(npc, npc.home)
	elseif not npc.atHome then
		npcStop(npc)
		npc.atHome = true
		npc.root.CFrame = CFrame.new(npc.root.Position) * npc.homeRot
	end
end

local npcAccum = 0
RunService.Heartbeat:Connect(function(dt)
	npcAccum += dt
	if npcAccum < 0.15 then
		return
	end
	npcAccum = 0
	for _, npc in pairs(npcs) do
		local ok, err = pcall(stepNPC, npc)
		if not ok then
			warn("[Mafia] NPC error:", err)
		end
	end
end)

-- 決まった場所に決まった数の NPC を置き続ける（倒されたら時間で復活）
local function newSlots(count, role, cfs, display, respawn, stats)
	return {
		count = count,
		role = role,
		stats = stats,
		cfs = cfs,
		display = display,
		respawn = respawn,
		npcs = {},
		respawnAt = {},
		pending = {},
		active = true,
		gen = 0, -- 消すたびに増える（消す前に出かかっていた NPC を捨てる）
		guardFor = nil, -- 見張る店の持ち主（UserId）
	}
end
-- いるNPCを消して、出てこないようにする
local function clearSlots(g)
	g.active = false
	g.gen += 1
	for i, npc in pairs(g.npcs) do
		removeNPC(npc)
		g.npcs[i] = nil
	end
end
local function tickSlots(g)
	if not g.active then
		return
	end
	local t = os.clock()
	for i = 1, g.count do
		if not g.npcs[i] and not g.pending[i] and t >= (g.respawnAt[i] or 0) then
			g.pending[i] = true
			local gen = g.gen
			task.spawn(function()
				local cf = g.cfs[(i - 1) % #g.cfs + 1]
				local npc = spawnNPC(g.role, cf, {
					display = g.display,
					stats = g.stats,
					guardFor = g.guardFor,
					onDied = function()
						g.npcs[i] = nil
						g.respawnAt[i] = os.clock() + g.respawn
					end,
				})
				g.pending[i] = nil
				if not npc then
					g.respawnAt[i] = os.clock() + 5
				elseif not g.active or g.gen ~= gen then
					removeNPC(npc)
				else
					g.npcs[i] = npc
				end
			end)
		end
	end
end

--------------------------------------------------------------------------------
-- 武器（Tool）
--------------------------------------------------------------------------------
local function weldTo(handle, part, offset)
	part.CFrame = handle.CFrame * offset
	part.CanCollide = false
	part.Massless = true
	local w = Instance.new("WeldConstraint")
	w.Part0 = handle
	w.Part1 = part
	w.Parent = part
	part.Parent = handle
end

local function makeTool(weaponId)
	local w = Config.Weapons[weaponId]
	local tool = Instance.new("Tool")
	tool.Name = w.name
	tool.ToolTip = w.kanji
	tool.CanBeDropped = false
	tool:SetAttribute("WeaponId", weaponId)
	if weaponId == "Fists" then
		-- 素手は持ち手なし（持ち手があると Roblox 標準の「道具を持つ腕」のポーズになってしまう）。
		-- 殴る動きは MafiaClient の「モーション」が付ける
		tool.RequiresHandle = false
	elseif weaponId == "Bokuto" then
		local h = Instance.new("Part")
		h.Name = "Handle"
		h.Size = Vector3.new(0.3, 0.3, 4.4)
		h.Color = Color3.fromRGB(150, 105, 60)
		h.Material = Enum.Material.Wood
		h.CanCollide = false
		h.Massless = true
		h.Parent = tool
		local wrap = Instance.new("Part")
		wrap.Size = Vector3.new(0.36, 0.36, 1.2)
		wrap.Color = Color3.fromRGB(30, 24, 20)
		wrap.Material = Enum.Material.Fabric
		weldTo(h, wrap, CFrame.new(0, 0, -1.6))
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0, 0.2)
		a0.Parent = h
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, 0, 2.2)
		a1.Parent = h
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.14
		trail.Color = ColorSequence.new(Color3.fromRGB(255, 240, 220))
		trail.Transparency = NumberSequence.new(0.35, 1)
		trail.LightEmission = 0.6
		trail.Parent = h
		-- 持つ位置（Roblox標準の剣と同じ持ち方）
		tool.Grip = CFrame.new(0, 0, -1.7, 0, 0, 1, 1, 0, 0, 0, 1, 0)
	elseif weaponId == "Pistol" then
		local h = Instance.new("Part")
		h.Name = "Handle"
		h.Size = Vector3.new(0.28, 0.45, 1.4)
		h.Color = Color3.fromRGB(28, 28, 30)
		h.Material = Enum.Material.Metal
		h.CanCollide = false
		h.Massless = true
		h.Parent = tool
		local grip = Instance.new("Part")
		grip.Size = Vector3.new(0.26, 0.85, 0.42)
		grip.Color = Color3.fromRGB(45, 32, 24)
		grip.Material = Enum.Material.Wood
		weldTo(h, grip, CFrame.new(0, -0.55, 0.42) * CFrame.Angles(math.rad(-12), 0, 0))
		local muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Position = Vector3.new(0, 0.08, -0.75)
		muzzle.Parent = h
		tool.Grip = CFrame.new(0, -0.55, 0.42)
	elseif weaponId == "Katana" then
		-- 刀身（Handle）＋ 柄 ＋ 鍔
		local h = Instance.new("Part")
		h.Name = "Handle"
		h.Size = Vector3.new(0.12, 0.3, 4.8)
		h.Color = Color3.fromRGB(205, 210, 220)
		h.Material = Enum.Material.Metal
		h.Reflectance = 0.25
		h.CanCollide = false
		h.Massless = true
		h.Parent = tool
		local tsuka = Instance.new("Part")
		tsuka.Size = Vector3.new(0.3, 0.34, 1.4)
		tsuka.Color = Color3.fromRGB(25, 22, 30)
		tsuka.Material = Enum.Material.Fabric
		weldTo(h, tsuka, CFrame.new(0, 0, -3.05))
		local tsuba = Instance.new("Part")
		tsuba.Shape = Enum.PartType.Cylinder
		tsuba.Size = Vector3.new(0.12, 0.75, 0.75)
		tsuba.Color = Color3.fromRGB(150, 120, 60)
		tsuba.Material = Enum.Material.Metal
		weldTo(h, tsuba, CFrame.new(0, 0, -2.35) * CFrame.Angles(0, math.pi / 2, 0))
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0, -1.6)
		a0.Parent = h
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, 0, 2.3)
		a1.Parent = h
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.16
		trail.Color = ColorSequence.new(Color3.fromRGB(200, 225, 255))
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.LightEmission = 0.9
		trail.Parent = h
		tool.Grip = CFrame.new(0, 0, -3.05, 0, 0, 1, 1, 0, 0, 0, 1, 0)
	elseif weaponId == "Revolver" then
		local h = Instance.new("Part")
		h.Name = "Handle"
		h.Size = Vector3.new(0.26, 0.32, 1.7)
		h.Color = Color3.fromRGB(150, 150, 158)
		h.Material = Enum.Material.Metal
		h.Reflectance = 0.15
		h.CanCollide = false
		h.Massless = true
		h.Parent = tool
		local cyl = Instance.new("Part")
		cyl.Shape = Enum.PartType.Cylinder
		cyl.Size = Vector3.new(0.5, 0.48, 0.48)
		cyl.Color = Color3.fromRGB(120, 120, 128)
		cyl.Material = Enum.Material.Metal
		weldTo(h, cyl, CFrame.new(0, -0.08, 0.25) * CFrame.Angles(0, math.pi / 2, 0))
		local grip = Instance.new("Part")
		grip.Size = Vector3.new(0.26, 0.85, 0.42)
		grip.Color = Color3.fromRGB(70, 40, 25)
		grip.Material = Enum.Material.Wood
		weldTo(h, grip, CFrame.new(0, -0.55, 0.62) * CFrame.Angles(math.rad(-18), 0, 0))
		local muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Position = Vector3.new(0, 0.05, -0.9)
		muzzle.Parent = h
		tool.Grip = CFrame.new(0, -0.55, 0.62)
	end
	return tool
end

-- 持っている武器を StarterGear と今のリュックに入れる
local function grantWeapon(player, weaponId)
	local function has(container)
		if not container then
			return false
		end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") and t:GetAttribute("WeaponId") == weaponId then
				return true
			end
		end
		return false
	end
	local gear = player:FindFirstChild("StarterGear")
	if gear and not has(gear) then
		makeTool(weaponId).Parent = gear
	end
	local bp = player:FindFirstChildOfClass("Backpack")
	if bp and not has(bp) and not has(player.Character) then
		makeTool(weaponId).Parent = bp
	end
end

-- 歩く速さ：金を担いでいると遅い / Shift で走っていると速い
local function refreshWalkSpeed(player)
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if (player:GetAttribute("CarryLoot") or 0) > 0 then
		hum.WalkSpeed = Config.CARRY_WALKSPEED
		ch:SetAttribute("Sprinting", false)
	elseif ch:GetAttribute("Sprinting") then
		hum.WalkSpeed = Config.SPRINT_WALKSPEED
	else
		hum.WalkSpeed = Config.WALKSPEED
	end
end

-- 金を担ぐ（遅くなる・背中に袋）
local function setCarry(player, amount)
	player:SetAttribute("CarryLoot", amount)
	local ch = player.Character
	refreshWalkSpeed(player)
	local old = ch and ch:FindFirstChild("LootBag")
	if old then
		old:Destroy()
	end
	if amount > 0 and ch then
		local torso = ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso")
		if torso then
			local bag = Instance.new("Part")
			bag.Name = "LootBag"
			bag.Size = Vector3.new(1.6, 1.7, 1)
			bag.Color = Color3.fromRGB(196, 160, 90)
			bag.Material = Enum.Material.Fabric
			bag.CanCollide = false
			bag.CanQuery = false
			bag.Massless = true
			bag.CFrame = torso.CFrame * CFrame.new(0, 0, torso.Size.Z / 2 + 0.5)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = torso
			weld.Part1 = bag
			weld.Parent = bag
			local sg = Instance.new("SurfaceGui")
			sg.Face = Enum.NormalId.Back
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Text = "¥"
			t.TextScaled = true
			t.Font = Enum.Font.GothamBlack
			t.TextColor3 = Color3.fromRGB(40, 30, 20)
			t.Parent = sg
			sg.Parent = bag
			bag.Parent = ch
		end
	end
end

--------------------------------------------------------------------------------
-- プレイヤーごとの状態
--------------------------------------------------------------------------------
local pstate = {}
local function state(player)
	local s = pstate[player]
	if not s then
		s = {
			combo = 0,
			lastAttack = 0,
			lastShot = -10,
			lastParry = -10,
			reloadUntil = 0,
			busy = false,
			claimed = {},
		}
		pstate[player] = s
	end
	return s
end
local function statsOf(player)
	return {
		money = getMoney(player),
		turf = player:GetAttribute("TurfClaimed") or 0,
		raids = player:GetAttribute("RaidsDone") or 0,
	}
end
local function mentorName(rankDef, plot)
	local m = rankDef.mentor
	return m.title .. " " .. (m.name or (plot and plot.family.boss) or "")
end

--------------------------------------------------------------------------------
-- 突撃（自分の事務所が襲われる）
--------------------------------------------------------------------------------
local function raidWaypoints(plot)
	local hq = plot.hq
	return { plot.streetPoint, hq.doorOut, hq.inside, hq.vaultApproach }
end

local function endRaid(plot, result)
	local rd = plot.raid
	local owner = plot.owner
	for _, npc in ipairs(rd.raiders) do
		if npc.hum.Health > 0 and npc.model.Parent then
			R.FX:FireAllClients("poof", { pos = npc.root.Position })
			removeNPC(npc)
		end
	end
	rd.raiders = {}
	rd.state = "idle"
	rd.steal = 0
	rd.nextAt = os.clock() + randRange(Config.RAID_INTERVAL)
	if plot.hq and plot.hq.vaultLabel then
		plot.hq.vaultLabel.Text = ""
	end
	if not owner or not owner.Parent then
		return
	end
	if result == "defended" then
		addMoney(owner, Config.RAID_DEFEND_REWARD)
		R.Raid:FireClient(owner, "ended", "defended", Config.RAID_DEFEND_REWARD)
	elseif result == "stolen" then
		local amount = math.floor(getMoney(owner) * Config.RAID_STEAL_RATIO)
		addMoney(owner, -amount)
		R.Raid:FireClient(owner, "ended", "stolen", amount)
	else
		R.Raid:FireClient(owner, "ended", "timeout", 0)
	end
end

local function startRaiders(plot)
	local rd = plot.raid
	for i = 1, Config.RAID_RAIDERS do
		task.spawn(function()
			local cf = CFrame.new(world.raidSpawn + Vector3.new((i - (Config.RAID_RAIDERS + 1) / 2) * 4, 0, 0))
			local npc = spawnNPC("Raider", cf, { display = Config.RIVAL.kanji .. " 突撃班" })
			rd.spawned += 1
			if not npc then
				return
			end
			if plot.raid ~= rd or rd.state ~= "active" or not plot.hq then
				removeNPC(npc)
				return
			end
			npc.waypoints = raidWaypoints(plot)
			npc.wpIndex = 1
			local hl = Instance.new("Highlight")
			hl.FillColor = Color3.fromRGB(255, 40, 40)
			hl.FillTransparency = 0.8
			hl.OutlineColor = Color3.fromRGB(255, 80, 80)
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.Parent = npc.model
			table.insert(rd.raiders, npc)
		end)
	end
end

local function tickRaid(plot, dt)
	local owner = plot.owner
	local rd = plot.raid
	if not owner or not plot.hq or not plot.hq.vault then
		return
	end
	local t = os.clock()
	if rd.state == "idle" then
		if t >= rd.nextAt then
			rd.state = "warning"
			rd.startAt = t + Config.RAID_WARNING
			R.Raid:FireClient(owner, "warning", Config.RAID_WARNING)
			local ally = allyOf(owner)
			if ally then
				toast(ally, Text.allyRaid:format(plot.family.kanji), "bad")
			end
		end
	elseif rd.state == "warning" then
		if t >= rd.startAt then
			rd.state = "active"
			rd.endAt = t + Config.RAID_TIMEOUT
			rd.steal = 0
			rd.spawned = 0
			rd.raiders = {}
			startRaiders(plot)
			R.Raid:FireClient(owner, "started")
		end
	elseif rd.state == "active" then
		local alive = 0
		local stealing = false
		local vaultPos = plot.hq.vault.Position
		for _, npc in ipairs(rd.raiders) do
			if npc.hum.Health > 0 and npc.model.Parent then
				alive += 1
				if flat(npc.root.Position - vaultPos).Magnitude < 7 and not isStaggered(npc.model) then
					stealing = true
				end
			end
		end
		if rd.spawned >= Config.RAID_RAIDERS and alive == 0 then
			endRaid(plot, "defended")
			return
		end
		if t >= rd.endAt then
			endRaid(plot, "timeout")
			return
		end
		if stealing then
			rd.steal += dt
		else
			rd.steal = math.max(0, rd.steal - dt * 0.5)
		end
		if plot.hq.vaultLabel then
			if rd.steal > 0 then
				plot.hq.vaultLabel.Text =
					string.format("STEALING %d%%", math.floor(rd.steal / Config.RAID_STEAL_TIME * 100))
			else
				plot.hq.vaultLabel.Text = "RAID!"
			end
		end
		if rd.steal >= Config.RAID_STEAL_TIME then
			endRaid(plot, "stolen")
		end
	end
end

--------------------------------------------------------------------------------
-- 上の人との会話・出世
--------------------------------------------------------------------------------
local function openDialog(player)
	local plot = plotOf(player)
	local rank = getRank(player)
	local nextRank = Config.Ranks[rank + 1]
	if not nextRank then
		R.Dialog:FireClient(player, { mentor = "", line = "You run this family now.", done = true })
		return
	end
	local stats = statsOf(player)
	local have, need = Config.TrialProgress(nextRank, stats)
	R.Dialog:FireClient(player, {
		mentor = mentorName(nextRank, plot),
		line = nextRank.mentor.line,
		nextKanji = nextRank.kanji,
		nextId = nextRank.id,
		cost = nextRank.cost,
		trialText = nextRank.trial and nextRank.trial.text or "",
		have = have,
		need = need,
		money = stats.money,
		comingSoon = nextRank.comingSoon == true,
	})
end

--------------------------------------------------------------------------------
-- 子分（雇うとついてきて一緒に戦う。やられても時間で事務所に戻る）
--------------------------------------------------------------------------------
local henchmen = {} -- [player] = { list = {npc}, respawnAt = {時刻}, spawning = 0 }

local function henchState(player)
	local hs = henchmen[player]
	if not hs then
		hs = { list = {}, respawnAt = {}, spawning = 0 }
		henchmen[player] = hs
	end
	return hs
end

-- 子分ひとりひとりの記録（名前・体力Lv・腕っぷしLv・武器・見た目の種）。セーブされる
type HenchInfo = { name: string, hp: number, pow: number, weapon: string, seed: number }
local henchData: { [Player]: { HenchInfo } } = {}

local function henchWeapon(id: string?)
	for _, w in ipairs(Config.HenchWeapons) do
		if w.id == id then
			return w
		end
	end
	return Config.HenchWeapons[1]
end
local function henchList(player: Player): { HenchInfo }
	local list = henchData[player]
	if not list then
		list = {}
		henchData[player] = list
	end
	return list
end
local function newHenchInfo(player: Player): HenchInfo
	local used = {}
	for _, h in ipairs(henchList(player)) do
		used[h.name] = true
	end
	local names = {}
	for _, n in ipairs(Config.HENCH_NAMES) do
		if not used[n] then
			table.insert(names, n)
		end
	end
	local name = #names > 0 and names[math.random(#names)] or Config.HENCH_NAMES[1]
	return { name = name, hp = 1, pow = 1, weapon = "Fists", seed = math.random(1, 100000) }
end
-- 画面（子分パネル）に送る：属性に JSON で入れる
local function publishHench(player: Player)
	player:SetAttribute("HenchData", HttpService:JSONEncode(henchList(player)))
end
local function henchTier(h: HenchInfo): number
	local sum = h.hp + h.pow
	return sum >= Config.HENCH_TIER_AT[2] and 3 or (sum >= Config.HENCH_TIER_AT[1] and 2 or 1)
end
local function henchStats(h: HenchInfo)
	local base = Config.NPC.Henchman
	local w = henchWeapon(h.weapon)
	local stats = table.clone(base)
	stats.hp = Config.HENCH_HP[h.hp] or base.hp
	stats.damage = math.floor(w.damage * (Config.HENCH_POWER[h.pow] or 1) + 0.5)
	stats.cooldown = w.cooldown
	return stats
end

local function henchAlive(player)
	local hs = henchmen[player]
	if not hs then
		return {}
	end
	local alive = {}
	for _, npc in ipairs(hs.list) do
		if npc.hum.Health > 0 and npc.model.Parent then
			table.insert(alive, npc)
		end
	end
	hs.list = alive
	return alive
end

local function spawnHenchman(player)
	local plot = plotOf(player)
	if not plot or not plot.hq or not plot.hq.spawn then
		return
	end
	local hs = henchState(player)
	hs.spawning += 1
	task.spawn(function()
		local used = {}
		for _, n in ipairs(hs.list) do
			used[n.slot] = true
		end
		local slot = 1
		while used[slot] do
			slot += 1
		end
		local info = henchList(player)[slot] or newHenchInfo(player)
		henchList(player)[slot] = info
		local colors =
			Looks.outfit("Henchman", { tier = henchTier(info), familyColor = plot.family.color, seed = info.seed })
		local cf = plot.hq.spawn.CFrame * CFrame.new(slot * 2 - 4, 0, 2)
		local npc = spawnNPC("Henchman", cf, {
			display = plot.family.kanji .. " " .. info.name,
			colors = colors,
			stats = henchStats(info),
			hostile = false,
			onDied = function()
				if player.Parent then
					table.insert(hs.respawnAt, os.clock() + Config.HENCHMAN_RESPAWN)
					toast(player, Text.henchDown:format(Config.HENCHMAN_RESPAWN), "bad")
				end
			end,
		})
		hs.spawning -= 1
		if not npc then
			return
		end
		if not player.Parent then
			removeNPC(npc)
			return
		end
		npc.owner = player
		npc.slot = slot
		npc.model:SetAttribute("OwnerUserId", player.UserId)
		pcall(Looks.holdProp, npc.model, info.weapon ~= "Fists" and info.weapon or nil)
		table.insert(hs.list, npc)
	end)
end

local function henchMax(player)
	return Config.HENCHMAN_MAX[getRank(player)] or 0
end

local function recruitHenchman(player)
	local max = henchMax(player)
	if max <= 0 then
		toast(player, Text.henchLocked, "bad")
		return
	end
	local owned = player:GetAttribute("Henchmen") or 0
	if owned >= max then
		toast(player, Text.henchFull:format(owned, max), "bad")
		return
	end
	if getMoney(player) < Config.HENCHMAN_COST then
		toast(player, Text.notEnoughMoney, "bad")
		return
	end
	addMoney(player, -Config.HENCHMAN_COST)
	local list = henchList(player)
	if #list < owned + 1 then
		table.insert(list, newHenchInfo(player))
	end
	publishHench(player)
	player:SetAttribute("Henchmen", owned + 1)
	spawnHenchman(player)
	toast(player, Text.recruited:format(owned + 1, max), "good")
end

-- 育てた子分を、今いる子分にすぐ反映する（体力・強さ・名前・服・武器）
local function refreshHenchman(player: Player, slot: number)
	local info = henchList(player)[slot]
	local plot = plotOf(player)
	if not info then
		return
	end
	for _, npc in ipairs(henchAlive(player)) do
		if npc.slot == slot then
			local stats = henchStats(info)
			local ratio = npc.hum.Health / math.max(npc.hum.MaxHealth, 1)
			npc.stats = stats
			npc.hum.MaxHealth = stats.hp
			npc.hum.Health = math.max(1, stats.hp * ratio)
			if plot then
				npc.hum.DisplayName = plot.family.kanji .. " " .. info.name
				local colors = Looks.outfit(
					"Henchman",
					{ tier = henchTier(info), familyColor = plot.family.color, seed = info.seed }
				)
				pcall(Looks.dress, npc.model, colors)
			end
			pcall(Looks.holdProp, npc.model, info.weapon ~= "Fists" and info.weapon or nil)
		end
	end
end

-- 子分の名前：Roblox の文字フィルターを通してから使う（通らない・失敗したら使わない）
local function filterName(player: Player, text: string): string?
	local ok, result = pcall(function()
		local f = TextService:FilterStringAsync(text, player.UserId)
		return f:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(result) ~= "string" or result == "" or string.find(result, "#", 1, true) then
		return nil
	end
	return result
end

-- 子分パネルからの操作。返り値：成功したか, 表示する文
R.Hench.OnServerInvoke = function(player, action, slot, arg)
	if type(action) ~= "string" or type(slot) ~= "number" then
		return false, "Bad request"
	end
	slot = math.floor(slot)
	local list = henchList(player)
	local info = list[slot]
	if not info or slot > (player:GetAttribute("Henchmen") or 0) then
		return false, "No henchman there"
	end
	if action == "upgrade" then
		local key = arg == "hp" and "hp" or (arg == "power" and "pow" or nil)
		if not key then
			return false, "Bad request"
		end
		local lv = info[key]
		if lv >= Config.HENCH_LEVEL_MAX then
			return false, "Already at max level"
		end
		local cost = Config.HENCH_UPGRADE_COST[lv + 1]
		if getMoney(player) < cost then
			return false, Text.notEnoughMoney
		end
		addMoney(player, -cost)
		info[key] = lv + 1
		publishHench(player)
		refreshHenchman(player, slot)
		return true, string.format("%s: %s Lv%d", info.name, key == "hp" and "HP" or "Power", lv + 1)
	elseif action == "weapon" then
		local w = type(arg) == "string" and henchWeapon(arg)
		if not w or w.id ~= arg then
			return false, "Bad request"
		end
		if w.id == info.weapon then
			return false, "Already holding that"
		end
		if getRank(player) < w.minRank then
			return false, "Needs rank " .. Config.Ranks[w.minRank].id
		end
		if getMoney(player) < w.price then
			return false, Text.notEnoughMoney
		end
		addMoney(player, -w.price)
		info.weapon = w.id
		publishHench(player)
		refreshHenchman(player, slot)
		return true, string.format("%s now carries: %s", info.name, w.name)
	elseif action == "rename" then
		if type(arg) ~= "string" then
			return false, "Bad request"
		end
		local text = arg:gsub("^%s+", ""):gsub("%s+$", ""):gsub("[%c]", "")
		local len = utf8.len(text)
		if not len or len < 1 or len > Config.HENCH_NAME_MAX then
			return false, string.format("Names are 1-%d characters", Config.HENCH_NAME_MAX)
		end
		local name = filterName(player, text)
		if not name then
			return false, "That name can't be used"
		end
		info.name = name
		publishHench(player)
		refreshHenchman(player, slot)
		return true, "Renamed: " .. name
	end
	return false, "Bad request"
end

-- 親分が殴られたら、子分がその相手に向かう
onOwnerHit = function(victim, attackerModel)
	for _, npc in ipairs(henchAlive(victim)) do
		if not npc.forced then
			npc.forced = attackerModel
		end
	end
end

-- 親分が殴った相手に子分も加勢する
local function henchAssist(player, target)
	if not target then
		return
	end
	for _, npc in ipairs(henchAlive(player)) do
		npc.forced = target
	end
end

-- 1秒ごと: やられた子分を戻す・数を合わせる
local function tickHenchmen(player)
	local hs = henchState(player)
	local owned = player:GetAttribute("Henchmen") or 0
	local t = os.clock()
	local waiting = {}
	local due = 0
	for _, at in ipairs(hs.respawnAt) do
		if t >= at then
			due += 1
		else
			table.insert(waiting, at)
		end
	end
	hs.respawnAt = waiting
	local have = #henchAlive(player) + hs.spawning + #waiting
	for _ = 1, math.min(due, owned - have) do
		spawnHenchman(player)
		have += 1
	end
	-- 数が足りない（入ってきたばかり等）
	while have < owned do
		spawnHenchman(player)
		have += 1
	end
end

local function clearHenchmen(player)
	local hs = henchmen[player]
	if hs then
		for _, npc in ipairs(hs.list) do
			removeNPC(npc)
		end
	end
	henchmen[player] = nil
end

--------------------------------------------------------------------------------
-- 事務所を建てる / 建て直す
--------------------------------------------------------------------------------
local function onStash(plot, player: Player)
	if player ~= plot.owner then
		return
	end
	local amount = player:GetAttribute("CarryLoot") or 0
	if amount <= 0 then
		return
	end
	setCarry(player, 0)
	addMoney(player, amount)
	player:SetAttribute("RaidsDone", (player:GetAttribute("RaidsDone") or 0) + 1)
	toast(player, Text.lootStashed:format(fmt(amount)), "money")
	local st = state(player)
	local partner = st.jointWith
	st.jointWith = nil
	if partner and partner.Parent and allyOf(player) == partner then
		local share = math.floor(amount * Config.ALLY_JOINT_BONUS)
		addMoney(partner, share)
		partner:SetAttribute("RaidsDone", (partner:GetAttribute("RaidsDone") or 0) + 1)
		toast(partner, Text.allyShare:format(player.DisplayName, fmt(share)), "money")
	end
	R.FX:FireClient(player, "cash", { pos = plot.hq.vault.Position, amount = amount })
end

local function buildPlotHQ(plot)
	plot.token += 1
	local token = plot.token
	if plot.hq then
		plot.hq.model:Destroy()
		plot.hq = nil
	end
	for _, npc in ipairs(plot.hqNPCs) do
		removeNPC(npc)
	end
	plot.hqNPCs = {}

	local owner = plot.owner
	if not owner then
		plot.hq = World.buildEmptyLot(plot.origin)
		return
	end
	local rank = getRank(owner)
	local level = Config.Ranks[rank].hq
	local hq = World.buildHQ(plot.origin, level, plot.family, "HQ_" .. plot.index, { spawn = true })
	plot.hq = hq
	owner.RespawnLocation = hq.spawn
	-- クライアントが「自分の事務所の中か」を知るため（事務所の曲）
	owner:SetAttribute("HQPos", hq.vault.Position)

	-- 金庫（奪った金をしまう）
	local stash = makePrompt(hq.vault, Text.stash, plot.family.kanji, 0.5, Enum.KeyCode.E, 10)
	stash:SetAttribute("OwnerUserId", owner.UserId)
	stash:SetAttribute("CarryOnly", true)
	stash.Triggered:Connect(function(player)
		onStash(plot, player)
	end)
	local bb = billboard(hq.vault, 4.5, 200, 40)
	hq.vaultLabel = bbLabel(bb, 0, 1, "", Color3.fromRGB(255, 80, 80), Enum.Font.GothamBlack)

	-- 突撃の最中なら、突撃班の行き先を新しい建物に合わせる
	if plot.raid.state == "active" then
		for _, npc in ipairs(plot.raid.raiders) do
			npc.waypoints = raidWaypoints(plot)
			npc.wpIndex = math.min(npc.wpIndex or 1, #npc.waypoints)
		end
	end

	-- 中にいたら入口に移す（壁に埋まらないように）
	local _, r = charParts(owner.Character)
	if r and inLot(plot, r.Position) then
		owner.Character:PivotTo(hq.spawn.CFrame + Vector3.new(0, 3, 0))
	end

	-- 組の人たち
	task.spawn(function()
		local list = {}
		local nextRank = Config.Ranks[rank + 1]
		if nextRank then
			table.insert(list, { key = "mentor", look = "Aniki", display = mentorName(nextRank, plot), talk = true })
		end
		if level >= 2 then
			table.insert(list, { key = "boss", look = "Boss", display = "組長 " .. plot.family.boss, recruit = true })
		end
		if level >= 3 then
			table.insert(list, { key = "guard", look = "Kumiin", display = plot.family.kanji .. " 組員" })
		end
		for _, entry in ipairs(list) do
			if plot.token ~= token then
				return
			end
			local colors = lookFor(entry.look)
			local npc =
				spawnNPC("Family", hq.npc[entry.key], { anchored = true, display = entry.display, colors = colors })
			if plot.token ~= token then
				removeNPC(npc)
				return
			end
			if npc then
				table.insert(plot.hqNPCs, npc)
				if entry.recruit then
					local pp =
						makePrompt(npc.root, Text.recruit, "¥" .. fmt(Config.HENCHMAN_COST), 0.6, Enum.KeyCode.T, 10)
					pp:SetAttribute("OwnerUserId", owner.UserId)
					pp.Triggered:Connect(function(player)
						if player == plot.owner then
							recruitHenchman(player)
						end
					end)
				end
				if entry.talk then
					local pp = makePrompt(npc.root, Text.talk, entry.display, 0, Enum.KeyCode.E, 10)
					pp:SetAttribute("OwnerUserId", owner.UserId)
					pp.Triggered:Connect(function(player)
						if player == plot.owner then
							openDialog(player)
						end
					end)
				end
			end
		end
	end)
end

R.Promote.OnServerInvoke = function(player)
	local plot = plotOf(player)
	if not plot then
		return false, Text.noPlot
	end
	local rank = getRank(player)
	local nextRank = Config.Ranks[rank + 1]
	if not nextRank then
		return false, "You are already at the top."
	end
	if nextRank.comingSoon then
		return false, Text.comingSoon
	end
	local have, need = Config.TrialProgress(nextRank, statsOf(player))
	if have < need then
		return false, "Finish the trial first."
	end
	if getMoney(player) < nextRank.cost then
		return false, Text.notEnoughMoney
	end
	addMoney(player, -nextRank.cost)
	player:SetAttribute("Rank", rank + 1)
	buildPlotHQ(plot)
	R.Promoted:FireClient(player, rank + 1)
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			toast(
				other,
				string.format("%s (%s) became %s!", player.DisplayName, plot.family.kanji, nextRank.kanji),
				"info"
			)
		end
	end
	return true
end

--------------------------------------------------------------------------------
-- 店と縄張り
--------------------------------------------------------------------------------
local shops = {}
local tickTurfRound
-- 抗争ラウンドの点数（[player] = 点）と終わる時刻
local turfRound = { points = {}, endsAt = os.clock() + Config.TURF_ROUND }

local GREY = Color3.fromRGB(170, 170, 170)
local WAR_RED = Color3.fromRGB(255, 90, 80)
local function mmss(sec)
	sec = math.max(0, math.ceil(sec))
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

-- 地元の店ならその土地（事務所）を返す
local function homePlotOf(s)
	return s.home and plots[s.home] or nil
end

-- 長押しの表示・誰に見せるかを今の状態に合わせる
local function refreshClaim(s)
	local pp = s.claimPrompt
	pp:SetAttribute("HideForUserId", 0)
	pp:SetAttribute("HideForAllyOf", 0)
	pp.ActionText = Text.claim
	pp.HoldDuration = 1.5
	local plot = homePlotOf(s)
	if plot then
		-- 地元の店：その事務所の持ち主だけ・まだ取っていない時だけ
		if s.owner == nil and plot.owner then
			pp:SetAttribute("OwnerUserId", plot.owner.UserId)
		else
			pp:SetAttribute("OwnerUserId", -1)
		end
		return
	end
	if s.custody or s.war then
		pp:SetAttribute("OwnerUserId", -1)
		return
	end
	pp:SetAttribute("OwnerUserId", nil)
	if s.owner then
		pp:SetAttribute("HideForUserId", s.owner.UserId)
		pp:SetAttribute("HideForAllyOf", s.owner.UserId)
		pp.ActionText = Text.declareWar
		pp.HoldDuration = Config.WAR_DECLARE_HOLD
	end
end

-- 頭の上の表示（持ち主・抗争・預かり・保護の残り時間）
local function refreshShopLabel(s)
	local t = os.clock()
	if s.owner then
		local plot = plotOf(s.owner)
		s.ownerLabel.Text = (plot and plot.family.kanji or "") .. "  " .. s.owner.DisplayName
		s.ownerLabel.TextColor3 = plot and plot.family.color or GREY
	elseif s.custody then
		s.ownerLabel.Text = s.custody.kanji .. "  " .. s.custody.name
		s.ownerLabel.TextColor3 = s.custody.color
	else
		s.ownerLabel.Text = Text.noTurf
		s.ownerLabel.TextColor3 = GREY
	end
	local status, color = "", GREY
	local w = s.war
	if w and w.phase == "warning" then
		status, color = Text.warStatusWarn:format(mmss(w.untilAt - t)), WAR_RED
	elseif w then
		status, color =
			Text.warStatusOpen:format(math.floor(w.progress / Config.WAR_CAPTURE * 100), mmss(w.untilAt - t)), WAR_RED
	elseif s.custody then
		status = Text.custodyStatus:format(mmss(s.custody.untilAt - t))
	elseif s.owner and t < (s.protectUntil or 0) then
		status, color = Text.protectStatus:format(mmss(s.protectUntil - t)), Color3.fromRGB(120, 180, 255)
	elseif homePlotOf(s) then
		local plot = homePlotOf(s)
		if plot.owner then
			status, color = Text.homeStatus:format(plot.family.kanji), plot.family.color
		else
			-- 事務所が空いている間は店も閉まっている
			s.ownerLabel.Text = Text.homeClosed
		end
	end
	s.statusLabel.Text = status
	s.statusLabel.TextColor3 = color
end

local function setShopOwner(s, player)
	s.owner = player
	s.accrued = 0
	s.war = nil
	s.custody = nil
	if s.flag then
		s.flag:Destroy()
		s.flag = nil
	end
	local plot = player and plotOf(player)
	if player and plot then
		s.flag = World.makeFlag(s.spot.flagCF, plot.family)
	end
	s.collectPrompt:SetAttribute("OwnerUserId", player and player.UserId or 0)
	s.collectPrompt.ObjectText = "¥0"
	-- チンピラは縄張りにした組の見張り。持ち主が変わったら入れ替わり、空いた店には誰もいない
	clearSlots(s.thugs)
	if player and plot and s.thugs.count > 0 then
		s.thugs.guardFor = player.UserId
		s.thugs.display = plot.family.kanji .. " チンピラ"
		s.thugs.active = true
		local t = os.clock()
		for i = 1, s.thugs.count do
			s.thugs.respawnAt[i] = t + Config.THUG_ARRIVE
		end
	else
		s.thugs.guardFor = nil
	end
	refreshClaim(s)
	refreshShopLabel(s)
end

-- 縄張りにする（空いている店を取った時・抗争に勝った時）
local function takeShop(s, player: Player, prev: Player?)
	setShopOwner(s, player)
	local st = state(player)
	if not st.claimed[s.spot.id] then
		st.claimed[s.spot.id] = true
		player:SetAttribute("TurfClaimed", (player:GetAttribute("TurfClaimed") or 0) + 1)
	end
	toast(player, Text.turfTaken:format(s.def.kanji), "good")
	if prev and prev ~= player then
		toast(prev, Text.turfLost:format(s.def.kanji, player.DisplayName), "bad")
	end
	local plot = plotOf(player)
	R.FX:FireAllClients("claim", { pos = s.spot.promptPart.Position, color = plot and plot.family.color })
end

local function warOf(player)
	for _, sh in ipairs(shops) do
		if sh.war and sh.war.attacker == player then
			return sh
		end
	end
	return nil
end

-- 宣戦布告（激戦区の、他の組の店）
local function declareWar(s, player: Player)
	local owner = s.owner
	local t = os.clock()
	if allyOf(player) == owner then
		toast(player, Text.allyTurf, "bad")
		return
	end
	if getRank(player) < s.def.minRank then
		local need = Config.Ranks[s.def.minRank]
		toast(player, Text.rankTooLow:format(need.kanji .. " (" .. need.id .. ")"), "bad")
		return
	end
	if not plotOf(player) then
		toast(player, Text.noPlot, "bad")
		return
	end
	if t < (s.protectUntil or 0) then
		toast(player, Text.protectedFor:format(s.def.kanji, mmss(s.protectUntil - t)), "bad")
		return
	end
	local lock = s.lockFor[player.UserId]
	if lock and t < lock then
		toast(player, Text.retakeLock:format(s.def.kanji, mmss(lock - t)), "bad")
		return
	end
	if warOf(player) then
		toast(player, Text.oneWar, "bad")
		return
	end
	s.war = { attacker = player, phase = "warning", untilAt = t + Config.WAR_WARNING, progress = 0 }
	local fam = plotOf(player).family.kanji
	toast(player, Text.warDeclared:format(owner.DisplayName, s.def.kanji, Config.WAR_WARNING), "info")
	toast(owner, Text.warIncoming:format(player.DisplayName, fam, s.def.kanji, Config.WAR_WARNING), "bad")
	local ally = allyOf(owner)
	if ally then
		toast(ally, Text.warIncomingAlly:format(owner.DisplayName, s.def.kanji), "bad")
	end
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player and other ~= owner and other ~= ally then
			toast(other, Text.warNews:format(fam, s.def.kanji), "info")
		end
	end
	R.FX:FireAllClients("alarm", { pos = s.spot.promptPart.Position })
	refreshClaim(s)
	refreshShopLabel(s)
end

local function endWar(s, result)
	local w = s.war
	if not w then
		return
	end
	local t = os.clock()
	local attacker, owner = w.attacker, s.owner
	s.war = nil
	if result == "won" and owner then
		takeShop(s, attacker, owner)
		s.protectUntil = t + Config.PROTECT_AFTER_TAKEOVER
		s.lockFor[owner.UserId] = t + Config.RETAKE_LOCK
	elseif result == "defended" and owner then
		s.protectUntil = t + Config.PROTECT_AFTER_DEFENSE
		local amount = math.floor(Config.WAR_DEFEND_REWARD * rankMult(owner))
		addMoney(owner, amount)
		toast(owner, Text.warDefended:format(s.def.kanji, fmt(amount)), "money")
		toast(attacker, Text.warFailed:format(s.def.kanji), "bad")
	end
	refreshClaim(s)
	refreshShopLabel(s)
end

-- 近くにいるか（生きているキャラクターだけ）
local function nearPos(model, pos)
	local hum, root = charParts(model)
	return hum ~= nil and hum.Health > 0 and root ~= nil and (root.Position - pos).Magnitude <= Config.WAR_RADIUS
end
local function sideNear(player, pos, withHenchmen)
	if not player then
		return false
	end
	if nearPos(player.Character, pos) then
		return true
	end
	local ally = allyOf(player)
	if ally and nearPos(ally.Character, pos) then
		return true
	end
	local hs = withHenchmen and henchmen[player]
	if hs then
		for _, npc in pairs(hs.list) do
			if npc and npc.model and nearPos(npc.model, pos) then
				return true
			end
		end
	end
	return false
end

local function tickWars(dt)
	local t = os.clock()
	for _, s in ipairs(shops) do
		local w = s.war
		if not w then
			continue
		end
		if not w.attacker.Parent or not s.owner or not s.owner.Parent then
			endWar(s, "cancel")
			continue
		end
		if w.phase == "warning" then
			if t >= w.untilAt then
				w.phase = "open"
				w.untilAt = t + Config.WAR_WINDOW
				toast(w.attacker, Text.warOpenAttacker:format(s.def.kanji, Config.WAR_CAPTURE), "info")
				toast(s.owner, Text.warOpenDefender:format(s.def.kanji), "bad")
				refreshClaim(s)
			end
		else
			local pos = s.spot.promptPart.Position
			local atk = sideNear(w.attacker, pos, true)
			local def = sideNear(s.owner, pos, true)
			if atk and not def then
				w.progress += dt
			elseif def and not atk then
				w.progress = math.max(0, w.progress - dt * 0.5)
			end
			w.contested = atk and def
			if w.progress >= Config.WAR_CAPTURE then
				endWar(s, "won")
				continue
			elseif t >= w.untilAt then
				endWar(s, "defended")
				continue
			end
		end
		refreshShopLabel(s)
	end
end

-- 持ち主が街を出た店：激戦区の店は「預かり」、地元の店は空きに戻す
local function holdShopsOf(player)
	for _, s in ipairs(shops) do
		if s.war and s.war.attacker == player then
			endWar(s, "cancel")
		end
		if s.owner ~= player then
			continue
		end
		if s.home then
			setShopOwner(s, nil)
		else
			local plot = plotOf(player)
			local flag = s.flag
			s.flag = nil -- 旗は残しておく
			setShopOwner(s, nil)
			s.flag = flag
			s.custody = {
				userId = player.UserId,
				name = player.DisplayName,
				kanji = plot and plot.family.kanji or "",
				color = plot and plot.family.color or GREY,
				untilAt = os.clock() + Config.CUSTODY_TIME,
			}
			refreshClaim(s)
			refreshShopLabel(s)
		end
	end
end

-- 預かりの店を、戻ってきた持ち主に返す
local function returnHeldShops(player)
	for _, s in ipairs(shops) do
		if s.custody and s.custody.userId == player.UserId then
			if plotOf(player) then
				setShopOwner(s, player)
				toast(player, Text.custodyBack:format(s.def.kanji), "good")
			else
				setShopOwner(s, nil)
			end
		end
	end
end

-- 地元の店の表示を、事務所の持ち主が変わった時に合わせる
local function refreshHomeShops(plot)
	for _, s in ipairs(shops) do
		if s.home == plot.index then
			if s.owner and s.owner ~= plot.owner then
				setShopOwner(s, nil)
			elseif not s.owner then
				setShopOwner(s, nil)
			else
				refreshClaim(s)
				refreshShopLabel(s)
			end
		end
	end
end

for _, spot in ipairs(world.shops) do
	local def = Config.ShopTypes[spot.typeId]
	local s = {
		spot = spot,
		def = def,
		home = spot.home,
		owner = nil,
		accrued = 0,
		protectUntil = 0,
		lockFor = {},
		thugs = newSlots(def.thugs, "Thug", spot.thugCFs, "チンピラ", Config.THUG_RESPAWN, Config.NPC.ShopGuard),
	}
	local bb = billboard(spot.labelPart, 7, 220, 92)
	bbLabel(bb, 0, 0.36, def.kanji, Color3.new(1, 1, 1), Enum.Font.GothamBlack)
	local tag = spot.home and Text.homeTag or (string.rep("★", def.grade or 1))
	bbLabel(
		bb,
		0.36,
		0.2,
		string.format("¥%d/min  ·  %s+  ·  %s", def.fee, Config.Ranks[def.minRank].kanji, tag),
		Color3.fromRGB(240, 200, 90)
	)
	s.ownerLabel = bbLabel(bb, 0.56, 0.22, Text.noTurf, GREY)
	s.statusLabel = bbLabel(bb, 0.78, 0.2, "", GREY)

	s.claimPrompt = makePrompt(spot.promptPart, Text.claim, def.kanji, 1.5, Enum.KeyCode.E, 10)
	s.collectPrompt = makePrompt(spot.promptPart, Text.collect, "¥0", 0, Enum.KeyCode.E, 10)
	s.collectPrompt:SetAttribute("OwnerUserId", 0)

	s.claimPrompt.Triggered:Connect(function(player)
		if s.owner == player or s.custody or s.war then
			return
		end
		local home = homePlotOf(s)
		if home and home.owner ~= player then
			toast(player, Text.homeOnly:format(home.family.kanji), "bad")
			return
		end
		if s.owner then
			declareWar(s, player)
			return
		end
		if getRank(player) < def.minRank then
			local need = Config.Ranks[def.minRank]
			toast(player, Text.rankTooLow:format(need.kanji .. " (" .. need.id .. ")"), "bad")
			return
		end
		if not plotOf(player) then
			toast(player, Text.noPlot, "bad")
			return
		end
		takeShop(s, player, nil)
	end)

	s.collectPrompt.Triggered:Connect(function(player)
		if s.owner ~= player then
			return
		end
		local amount = math.floor(s.accrued)
		if amount <= 0 then
			return
		end
		s.accrued -= amount
		addMoney(player, amount)
		s.collectPrompt.ObjectText = "¥" .. fmt(s.accrued)
		R.FX:FireClient(player, "cash", { pos = spot.promptPart.Position, amount = amount })
	end)

	table.insert(shops, s)
	s.thugs.active = false -- 空いている店にはチンピラはいない（縄張りにした組の見張りだけ）
	refreshClaim(s)
	refreshShopLabel(s)
end

-- 抗争ラウンド：番付を画面に出す（MafiaRemotes の属性 TurfBoard / TurfRoundEnd）
local lastBoard = ""
local function publishTurfBoard()
	local rows = {}
	for p, pts in pairs(turfRound.points) do
		local plot = p.Parent and plotOf(p)
		if plot and pts > 0 then
			local n = 0
			for _, sh in ipairs(shops) do
				if sh.owner == p and not sh.home then
					n += 1
				end
			end
			local c = plot.family.color
			table.insert(rows, {
				uid = p.UserId,
				kanji = plot.family.kanji,
				name = p.DisplayName,
				pts = math.floor(pts),
				shops = n,
				c = { math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255) },
			})
		end
	end
	table.sort(rows, function(a, b)
		if a.pts ~= b.pts then
			return a.pts > b.pts
		end
		return a.uid < b.uid
	end)
	local json = HttpService:JSONEncode(rows)
	if json ~= lastBoard then
		lastBoard = json
		remotes:SetAttribute("TurfBoard", json)
	end
	return rows
end

tickTurfRound = function()
	local t = os.clock()
	local rows = publishTurfBoard()
	if t < turfRound.endsAt then
		return
	end
	-- 区切り：上位の組に賞金
	local winners = {}
	for i, row in ipairs(rows) do
		local prize = Config.TURF_ROUND_PRIZES[i]
		if not prize or row.pts <= 0 then
			break
		end
		local p = Players:GetPlayerByUserId(row.uid)
		if p then
			addMoney(p, prize)
			toast(p, Text.roundPrize:format(i, fmt(prize)), "money")
		end
		table.insert(winners, row.kanji)
	end
	if #winners > 0 then
		for _, p in ipairs(Players:GetPlayers()) do
			toast(p, Text.roundOver:format(winners[1]), "info")
		end
	end
	turfRound.points = {}
	turfRound.endsAt = t + Config.TURF_ROUND
	remotes:SetAttribute("TurfRoundEnd", workspace:GetServerTimeNow() + Config.TURF_ROUND)
	publishTurfBoard()
end
remotes:SetAttribute("TurfRoundEnd", workspace:GetServerTimeNow() + Config.TURF_ROUND)
remotes:SetAttribute("TurfBoard", "[]")

-- 抗争の進み具合は 0.25 秒ごと
task.spawn(function()
	local last = os.clock()
	while true do
		task.wait(0.25)
		local t = os.clock()
		local ok, err = pcall(tickWars, t - last)
		last = t
		if not ok then
			warn("[Mafia] war error:", err)
		end
	end
end)

--------------------------------------------------------------------------------
-- 黒鉄組の本部と金庫
--------------------------------------------------------------------------------
local rival = {
	hq = World.buildHQ(world.rival.origin, 4, Config.RIVAL, "HQ_Kurogane", { spawn = false }),
	readyAt = 0,
}
rival.guards = newSlots(
	Config.RIVAL_GUARDS,
	"Guard",
	{ rival.hq.npc.door1, rival.hq.npc.door2, rival.hq.npc.inner },
	Config.RIVAL.kanji .. " 組員",
	Config.GUARD_RESPAWN
)
do
	local bb = billboard(rival.hq.vault, 4.5, 220, 46)
	bbLabel(bb, 0, 0.55, Config.RIVAL.kanji .. "の金庫", Color3.fromRGB(150, 200, 255), Enum.Font.GothamBlack)
	rival.statusLabel = bbLabel(bb, 0.55, 0.45, "FULL", Color3.fromRGB(240, 200, 90))
end
local crackPrompt = makePrompt(rival.hq.vault, Text.crack, Config.RIVAL.kanji, Config.CRACK_TIME, Enum.KeyCode.E, 9)
crackPrompt:SetAttribute("NoCarry", true)
crackPrompt.Triggered:Connect(function(player)
	if (player:GetAttribute("CarryLoot") or 0) > 0 then
		return
	end
	if not plotOf(player) then
		toast(player, Text.noPlot, "bad")
		return
	end
	local t = os.clock()
	if t < rival.readyAt then
		toast(player, Text.safeEmpty:format(math.ceil(rival.readyAt - t)), "bad")
		return
	end
	rival.readyAt = t + Config.RIVAL_VAULT_COOLDOWN
	local amount = math.floor(Config.RIVAL_VAULT_LOOT * rankMult(player))
	-- 兄弟分が近くにいれば合同の仕事（取り分アップ、兄弟分にも分け前）
	local st = state(player)
	st.jointWith = nil
	local ally = allyOf(player)
	local _, aroot = charParts(ally and ally.Character)
	if aroot and (aroot.Position - rival.hq.vault.Position).Magnitude <= Config.ALLY_JOINT_RANGE then
		st.jointWith = ally
		amount = math.floor(amount * (1 + Config.ALLY_JOINT_BONUS))
		local pct = math.floor(Config.ALLY_JOINT_BONUS * 100 + 0.5)
		toast(player, Text.jointJob:format(ally.DisplayName, pct), "good")
		toast(ally, Text.jointJob:format(player.DisplayName, pct), "good")
	end
	setCarry(player, amount)
	toast(player, Text.lootTaken:format(fmt(amount)), "money")
	for _, npc in pairs(rival.guards.npcs) do
		npc.forced = player.Character
	end
	R.FX:FireAllClients("alarm", { pos = rival.hq.vault.Position })
end)

--------------------------------------------------------------------------------
-- 骨董屋（カウンターと店主、どちらに話しかけても同じ品ぞろえ）
--------------------------------------------------------------------------------
local shopPlaces = { antique = world.antique.promptPart.Position }

local function ownsWeapon(player, weaponId)
	local w = Config.Weapons[weaponId]
	return w ~= nil and (w.ownAttr == nil or player:GetAttribute(w.ownAttr) == true)
end

local function itemStatus(player, itemId)
	local item = Config.Items[itemId]
	if item.grants and ownsWeapon(player, item.grants) then
		return "owned", "Owned"
	end
	if item.minRank and getRank(player) < item.minRank then
		return "locked", Config.Ranks[item.minRank].kanji .. "+"
	end
	if item.ammoFor and not ownsWeapon(player, item.ammoFor) then
		return "locked", "Needs " .. Config.Weapons[item.ammoFor].name:lower()
	end
	if getMoney(player) < itemPrice(item) then
		return "poor", Text.notEnoughMoney
	end
	return "ok", ""
end

local function catalogView(player, catalogId)
	local cat = Config.Catalogs[catalogId]
	local items = {}
	for _, id in ipairs(cat.items) do
		local item = Config.Items[id]
		local status, note = itemStatus(player, id)
		table.insert(items, {
			id = id,
			name = item.name,
			kanji = item.kanji,
			price = itemPrice(item),
			sale = itemPrice(item) < item.price,
			desc = item.desc,
			status = status,
			note = note,
		})
	end
	return { id = catalogId, title = cat.title, kanji = cat.kanji, items = items }
end

local function nearShop(player, catalogId)
	local _, r = charParts(player.Character)
	return r ~= nil and (r.Position - shopPlaces[catalogId]).Magnitude < 25
end

R.Buy.OnServerInvoke = function(player, catalogId, itemId)
	if type(catalogId) ~= "string" or type(itemId) ~= "string" then
		return false, "?"
	end
	local cat = Config.Catalogs[catalogId]
	if not cat or not table.find(cat.items, itemId) then
		return false, "?"
	end
	if not nearShop(player, catalogId) then
		return false, "Too far from the shop.", catalogView(player, catalogId)
	end
	local status, note = itemStatus(player, itemId)
	if status ~= "ok" then
		return false, note, catalogView(player, catalogId)
	end
	local item = Config.Items[itemId]
	addMoney(player, -itemPrice(item))
	if item.grants then
		local w = Config.Weapons[item.grants]
		player:SetAttribute(w.ownAttr, true)
		if w.gun then
			player:SetAttribute(w.magAttr, w.magazine)
		end
		grantWeapon(player, item.grants)
	elseif item.ammoFor then
		local w = Config.Weapons[item.ammoFor]
		player:SetAttribute(w.ammoAttr, (player:GetAttribute(w.ammoAttr) or 0) + item.count)
	end
	return true, "Bought " .. item.name .. "!", catalogView(player, catalogId)
end

local antiquePrompt = makePrompt(world.antique.promptPart, Text.browse, "骨董屋", 0, Enum.KeyCode.E, 10)
antiquePrompt.Triggered:Connect(function(player)
	R.OpenShop:FireClient(player, catalogView(player, "antique"))
end)
task.spawn(function()
	local merchant = spawnNPC("Merchant", world.merchantCF, { anchored = true, display = "骨董屋の主人" })
	if merchant then
		local pp = makePrompt(merchant.root, Text.browse, "骨董屋", 0, Enum.KeyCode.E, 10)
		pp.Triggered:Connect(function(player)
			R.OpenShop:FireClient(player, catalogView(player, "antique"))
		end)
	end
end)

--------------------------------------------------------------------------------
-- 依頼（駅前の仲介屋から受ける、自分だけの短い仕事）
--------------------------------------------------------------------------------
local jobs = {} -- [player] = 進行中の依頼
local jobDropAsk = {} -- [player] = もう一度話せばやめる、の期限

local function jobSpotsFar(from: Vector3?, count: number, minDist: number)
	local list = table.clone(world.jobSpots)
	for i = #list, 2, -1 do
		local j = math.random(i)
		list[i], list[j] = list[j], list[i]
	end
	local out = {}
	local last = from
	for _, p in ipairs(list) do
		if not last or (p - last).Magnitude >= minDist then
			table.insert(out, p)
			last = p
			if #out >= count then
				break
			end
		end
	end
	-- 遠い場所が足りなければ、近くても入れる
	for _, p in ipairs(list) do
		if #out >= count then
			break
		end
		if not table.find(out, p) then
			table.insert(out, p)
		end
	end
	return out
end

local function setJobStep(player, step: string, target: Vector3?)
	player:SetAttribute("JobStep", step)
	player:SetAttribute("JobTarget", target)
end

local function clearJobThings(job)
	if job.part then
		job.part:Destroy()
		job.part = nil
	end
	if job.npc then
		removeNPC(job.npc)
		job.npc = nil
	end
	if job.diedConn then
		job.diedConn:Disconnect()
	end
end

local function endJob(player, ok: boolean, why: string?)
	local job = jobs[player]
	if not job then
		return
	end
	jobs[player] = nil
	clearJobThings(job)
	state(player).jobReadyAt = os.clock() + Config.JOB_COOLDOWN
	for _, a in ipairs({ "JobTitle", "JobStep", "JobTarget", "JobEndsAt", "JobCarry" }) do
		player:SetAttribute(a, nil)
	end
	if ok then
		local amount = math.floor(job.def.reward * rankMult(player))
		addMoney(player, amount)
		toast(player, Text.jobDone:format(fmt(amount)), "money")
		local _, root = charParts(player.Character)
		if root then
			R.FX:FireClient(player, "cash", { pos = root.Position, amount = amount })
		end
	elseif why then
		toast(player, Text.jobFailed:format(why), "bad")
	end
end

-- 自分にだけ見える長押しの場所
local function jobPrompt(player, job, pos: Vector3, action: string, hold: number, onDone)
	if job.part then
		job.part:Destroy()
	end
	local part = Instance.new("Part")
	part.Name = "JobSpot"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.Position = pos + Vector3.new(0, 2.5, 0)
	part.Parent = workspace
	local pp = makePrompt(part, action, job.def.title, hold, Enum.KeyCode.E, 9)
	pp:SetAttribute("OwnerUserId", player.UserId)
	pp.Triggered:Connect(function(who)
		if who == player and jobs[player] == job then
			onDone()
		end
	end)
	job.part = part
end

local function startJob(player)
	local kinds = { "Courier", "Collect", "Patrol" }
	local kind = kinds[math.random(#kinds)]
	local def = Config.Jobs[kind]
	local job = { kind = kind, def = def, endsAt = os.clock() + def.time }
	jobs[player] = job
	player:SetAttribute("JobTitle", def.title)
	player:SetAttribute("JobEndsAt", serverNow() + def.time)
	local _, root = charParts(player.Character)
	local here = root and root.Position
	if kind == "Courier" then
		local spots = jobSpotsFar(here, 2, 70)
		setJobStep(player, Text.stepPickUp, spots[1])
		jobPrompt(player, job, spots[1], Text.pickUp, 1, function()
			player:SetAttribute("JobCarry", true)
			setJobStep(player, Text.stepDeliver, spots[2])
			jobPrompt(player, job, spots[2], Text.handOver, 1, function()
				endJob(player, true)
			end)
		end)
		-- 運んでいる間にやられたら失敗
		local hum = charParts(player.Character)
		if hum then
			job.diedConn = hum.Died:Connect(function()
				if jobs[player] == job and player:GetAttribute("JobCarry") then
					endJob(player, false, Text.jobDied)
				end
			end)
		end
	elseif kind == "Collect" then
		local spot = jobSpotsFar(here, 1, 50)[1]
		local name = Config.DEBTOR_NAMES[math.random(#Config.DEBTOR_NAMES)]
		job.debtor = name
		setJobStep(player, Text.stepCollect:format(name), spot)
		task.spawn(function()
			local npc = spawnNPC("Family", CFrame.new(spot), {
				anchored = true,
				colors = Looks.outfit("Debtor"),
				display = "借金持ち " .. name,
			})
			if not npc then
				return
			end
			if jobs[player] ~= job then
				removeNPC(npc)
				return
			end
			job.npc = npc
			local pp = makePrompt(npc.root, Text.collectDebt, name, 1.5, Enum.KeyCode.E, 9)
			pp:SetAttribute("OwnerUserId", player.UserId)
			pp.Triggered:Connect(function(who)
				if who ~= player or jobs[player] ~= job or job.fighting then
					return
				end
				if math.random() < def.payChance then
					toast(player, Text.debtorPaid:format(name), "good")
					endJob(player, true)
					return
				end
				-- 払わない：殴り合いになる
				job.fighting = true
				local at = npc.root.CFrame
				removeNPC(npc)
				job.npc = nil
				setJobStep(player, Text.stepFight:format(name), spot)
				local fighter = spawnNPC("Debtor", at, {
					display = "借金持ち " .. name,
					onDied = function()
						if jobs[player] == job then
							toast(player, Text.debtorPaid:format(name), "good")
							endJob(player, true)
						end
					end,
				})
				if fighter then
					if jobs[player] ~= job then
						removeNPC(fighter)
						return
					end
					job.npc = fighter
					fighter.forced = player.Character
				end
			end)
		end)
	else
		local spots = jobSpotsFar(here, def.stops, 40)
		job.stops = spots
		job.stop = 1
		setJobStep(player, Text.stepPatrol:format(1, #spots), spots[1])
	end
	toast(player, Text.jobStart:format(def.title), "info")
end

local function tickJobs()
	local t = os.clock()
	for player, job in pairs(jobs) do
		if not player.Parent then
			clearJobThings(job)
			jobs[player] = nil
			continue
		end
		if t >= job.endsAt then
			endJob(player, false, Text.jobTimeUp)
			continue
		end
		if job.kind == "Patrol" then
			local _, root = charParts(player.Character)
			local target = job.stops[job.stop]
			if root and target and (flat(root.Position - target)).Magnitude <= job.def.radius then
				job.stop += 1
				if job.stop > #job.stops then
					endJob(player, true)
				else
					setJobStep(player, Text.stepPatrol:format(job.stop, #job.stops), job.stops[job.stop])
				end
			end
		end
	end
end

task.spawn(function()
	local broker = spawnNPC("Family", world.brokerCF, {
		anchored = true,
		colors = Looks.outfit("Broker"),
		display = Text.brokerName,
	})
	if not broker then
		return
	end
	local pp = makePrompt(broker.root, Text.takeJob, Text.brokerName, 0.4, Enum.KeyCode.E, 10)
	pp.Triggered:Connect(function(player)
		local t = os.clock()
		if jobs[player] then
			if jobDropAsk[player] and t < jobDropAsk[player] then
				jobDropAsk[player] = nil
				endJob(player, false, nil)
				toast(player, Text.jobDropped, "info")
			else
				jobDropAsk[player] = t + 5
				toast(player, Text.jobBusy, "info")
			end
			return
		end
		local ready = state(player).jobReadyAt or 0
		if t < ready then
			toast(player, Text.jobWait:format(math.ceil(ready - t)), "info")
			return
		end
		startJob(player)
	end)
end)

task.spawn(function()
	while true do
		task.wait(0.25)
		local ok, err = pcall(tickJobs)
		if not ok then
			warn("[Mafia] job error:", err)
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	local job = jobs[player]
	if job then
		clearJobThings(job)
		jobs[player] = nil
	end
	jobDropAsk[player] = nil
end)

--------------------------------------------------------------------------------
-- 近接攻撃
--------------------------------------------------------------------------------
local function equippedWeapon(player, weaponId)
	local ch = player.Character
	local hum, root = charParts(ch)
	if not hum or not root or hum.Health <= 0 then
		return nil
	end
	local tool = ch:FindFirstChildOfClass("Tool")
	if not tool or tool:GetAttribute("WeaponId") ~= weaponId then
		return nil
	end
	return ch, root, tool
end

R.Attack.OnServerEvent:Connect(function(player, weaponId, targetModel)
	if type(weaponId) ~= "string" then
		return
	end
	local w = Config.Weapons[weaponId]
	if not w or not w.melee then
		return
	end
	local ch, root = equippedWeapon(player, weaponId)
	if not ch then
		return
	end
	local st = state(player)
	local t = os.clock()
	if t - st.lastAttack < w.cooldown * 0.85 then
		return
	end
	if isStaggered(ch) then
		return
	end
	if t - st.lastAttack > Config.COMBO_RESET then
		st.combo = 1
	else
		st.combo = st.combo % #w.damage + 1
	end
	st.lastAttack = t
	-- 振りの動き（他のプレイヤーの画面用。自分の画面はクリックした瞬間に動かす）
	ch:SetAttribute("SwingN", st.combo)
	ch:SetAttribute("SwingAt", serverNow())

	local target = nil
	if isHostile(player, targetModel) then
		local _, tr = charParts(targetModel)
		if tr and (tr.Position - root.Position).Magnitude <= w.range + 3 then
			target = targetModel
		end
	end
	if not target then
		target = nearestHostile(player, root.Position, w.range + 1)
	end
	if target then
		henchAssist(player, target)
		local heavy = st.combo == #w.damage
		dealDamage(
			player,
			ch,
			target,
			w.damage[st.combo],
			w.knockback * (heavy and 1.8 or 1),
			w.stagger * (heavy and 1.5 or 1),
			heavy and "heavy" or weaponId
		)
	end
end)

--------------------------------------------------------------------------------
-- ピストル
--------------------------------------------------------------------------------
local function canShootHere(player, pos)
	if Config.IsSafeZone(pos) then
		return false
	end
	local plot = plotOf(player)
	-- 自分の事務所の中では撃てない（ただし突撃されている最中は撃てる）
	if plot and inLot(plot, pos) and plot.raid.state ~= "active" then
		return false
	end
	return true
end

local function startReload(player, weaponId)
	local st = state(player)
	if os.clock() < st.reloadUntil then
		return
	end
	local w = Config.Weapons[weaponId]
	local mag = player:GetAttribute(w.magAttr) or 0
	local ammo = player:GetAttribute(w.ammoAttr) or 0
	if mag >= w.magazine or ammo <= 0 then
		return
	end
	st.reloadUntil = os.clock() + w.reloadTime
	R.FX:FireClient(player, "reload", { time = w.reloadTime })
	if player.Character then
		player.Character:SetAttribute("ReloadUntil", serverNow() + w.reloadTime)
	end
	task.delay(w.reloadTime, function()
		if not player.Parent then
			return
		end
		local curMag = player:GetAttribute(w.magAttr) or 0
		local curAmmo = player:GetAttribute(w.ammoAttr) or 0
		local n = math.min(w.magazine - curMag, curAmmo)
		if n > 0 then
			player:SetAttribute(w.magAttr, curMag + n)
			player:SetAttribute(w.ammoAttr, curAmmo - n)
		end
	end)
end

local function fireGun(player, weaponId, targetModel, aimPos)
	local w = Config.Weapons[weaponId]
	local ch, root, tool = equippedWeapon(player, weaponId)
	if not ch then
		return
	end
	-- 構えている間に殴られてよろけたら撃てない（近距離は刀が有利）
	if isStaggered(ch) then
		R.FX:FireClient(player, "shotCancel", {})
		return
	end
	local mag = player:GetAttribute(w.magAttr) or 0
	if mag <= 0 then
		return
	end
	player:SetAttribute(w.magAttr, mag - 1)

	local head = ch:FindFirstChild("Head") or root
	local handle = tool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle")
	local from = (muzzle and muzzle.WorldPosition) or head.Position
	local rayOrigin = head.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ch }

	local endPos, hitModel
	if isHostile(player, targetModel) then
		local _, tr = charParts(targetModel)
		local dist = tr and (tr.Position - root.Position).Magnitude or math.huge
		if tr and dist <= w.range then
			local result = workspace:Raycast(rayOrigin, tr.Position - rayOrigin, params)
			local clear = not result or result.Instance:IsDescendantOf(targetModel)
			if not clear then
				endPos = result.Position
			elseif math.random() <= Config.Accuracy(dist, w) then
				endPos = tr.Position
				hitModel = targetModel
			else
				local miss = Vector3.new(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5).Unit * 2.5
				endPos = tr.Position + miss
			end
		end
	end
	if not endPos then
		local dir = (typeof(aimPos) == "Vector3") and (aimPos - rayOrigin) or root.CFrame.LookVector
		if dir.Magnitude < 0.1 then
			dir = root.CFrame.LookVector
		end
		dir = dir.Unit * w.range
		local result = workspace:Raycast(rayOrigin, dir, params)
		if result then
			endPos = result.Position
			local model = result.Instance:FindFirstAncestorOfClass("Model")
			while model and not model:FindFirstChildOfClass("Humanoid") and model.Parent ~= workspace do
				model = model.Parent:FindFirstAncestorOfClass("Model")
			end
			if model and isHostile(player, model) then
				local dist = (result.Position - root.Position).Magnitude
				if math.random() <= Config.Accuracy(dist, w) then
					hitModel = model
				end
			end
		else
			endPos = rayOrigin + dir
		end
	end
	if hitModel then
		local _, tr = charParts(hitModel)
		local dist = tr and (tr.Position - root.Position).Magnitude or 99
		local damage = w.damage
		if dist < w.closeRange then
			damage = math.floor(damage * w.closeMult)
		end
		dealDamage(player, ch, hitModel, damage, w.knockback, w.stagger, "bullet")
		henchAssist(player, hitModel)
	end
	ch:SetAttribute("ShotAt", serverNow())
	R.FX:FireAllClients("shot", {
		from = from,
		to = endPos,
		hit = hitModel ~= nil,
		userId = player.UserId,
		heavy = weaponId == "Revolver",
	})
	if (player:GetAttribute(w.magAttr) or 0) <= 0 and (player:GetAttribute(w.ammoAttr) or 0) > 0 then
		startReload(player, weaponId)
	end
end

R.Shoot.OnServerEvent:Connect(function(player, weaponId, targetModel, aimPos)
	if type(weaponId) ~= "string" then
		return
	end
	local w = Config.Weapons[weaponId]
	if not w or not w.gun then
		return
	end
	if targetModel ~= nil and typeof(targetModel) ~= "Instance" then
		return
	end
	if aimPos ~= nil and typeof(aimPos) ~= "Vector3" then
		return
	end
	if not ownsWeapon(player, weaponId) then
		return
	end
	local ch, root = equippedWeapon(player, weaponId)
	if not ch then
		return
	end
	local st = state(player)
	local t = os.clock()
	if st.busy or t < st.reloadUntil or isStaggered(ch) then
		return
	end
	if not canShootHere(player, root.Position) then
		toast(player, Text.noShootHere, "bad")
		return
	end
	if (player:GetAttribute(w.magAttr) or 0) <= 0 then
		if (player:GetAttribute(w.ammoAttr) or 0) > 0 then
			startReload(player, weaponId)
		else
			toast(player, Text.outOfAmmo, "bad")
		end
		return
	end
	if t - st.lastShot < w.cooldown then
		return
	end
	-- しばらく撃っていないと構えの時間がかかる
	local draw = (t - st.lastShot > 1.5) and w.drawTime or 0
	st.lastShot = t + draw
	st.busy = true
	if draw > 0 then
		R.FX:FireAllClients("draw", { userId = player.UserId })
		ch:SetAttribute("DrawAt", serverNow())
	end
	task.delay(draw, function()
		st.busy = false
		if player.Parent then
			fireGun(player, weaponId, targetModel, aimPos)
		end
	end)
end)

R.Parry.OnServerEvent:Connect(function(player)
	local ch = equippedWeapon(player, "Katana")
	if not ch or isStaggered(ch) then
		return
	end
	local st = state(player)
	local t = os.clock()
	if t - st.lastParry < Config.PARRY_COOLDOWN then
		return
	end
	st.lastParry = t
	ch:SetAttribute("ParryUntil", serverNow() + Config.PARRY_WINDOW)
	R.FX:FireAllClients("guard", { userId = player.UserId })
end)

-- Shift で走る（速さはサーバーが決める。体の傾きは各画面が "Sprinting" を見て付ける）
R.Sprint.OnServerEvent:Connect(function(player, on)
	local ch = player.Character
	if type(on) ~= "boolean" or not ch then
		return
	end
	ch:SetAttribute("Sprinting", on)
	refreshWalkSpeed(player)
end)

R.Reload.OnServerEvent:Connect(function(player)
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	local id = tool and tool:GetAttribute("WeaponId")
	local w = id and Config.Weapons[id]
	if w and w.gun and ownsWeapon(player, id) then
		startReload(player, id)
	end
end)

--------------------------------------------------------------------------------
-- セーブ / ロード（DataStore）
--------------------------------------------------------------------------------
local store = nil
if Config.SAVE_ENABLED then
	local ok, result = pcall(function()
		return game:GetService("DataStoreService"):GetDataStore(Config.SAVE_KEY)
	end)
	if ok then
		store = result
	else
		warn("[Mafia] Saving is off (DataStore unavailable):", result)
	end
end
-- 保存する属性（数値 / true・false）
local SAVED_NUMBERS = { "Money", "Rank", "TurfClaimed", "RaidsDone", "Henchmen" }
local SAVED_FLAGS = {}
for _, w in pairs(Config.Weapons) do
	if w.ownAttr then
		table.insert(SAVED_FLAGS, w.ownAttr)
	end
	if w.gun then
		table.insert(SAVED_NUMBERS, w.ammoAttr)
		table.insert(SAVED_NUMBERS, w.magAttr)
	end
end
local loaded = {} -- [player] = true（読み込みが終わった人だけ保存する。失敗したデータで上書きしないため）

local IS_STUDIO = RunService:IsStudio()
local function storeCall(fn)
	if not store then
		return false, "no store"
	end
	local ok, result
	-- Studio では1回だけ試す（API アクセスがオフだと毎回待たされるため）
	for attempt = 1, IS_STUDIO and 1 or 3 do
		ok, result = pcall(fn)
		if ok then
			return true, result
		end
		task.wait(attempt)
	end
	return false, result
end

local function loadData(player)
	if not store then
		loaded[player] = true
		return nil
	end
	local ok, data = storeCall(function()
		return store:GetAsync("u" .. player.UserId)
	end)
	if not ok then
		if IS_STUDIO then
			-- Studio で API アクセスがオフ → このテスト中はセーブなしで遊ぶ
			warn("[Mafia] Saving is off in this Studio test (turn on Studio Access to API Services to test saving).")
			store = nil
			loaded[player] = true
			return nil
		end
		warn("[Mafia] Load failed for", player.Name, data)
		-- 読めなかった人は保存しない（消えるのを防ぐ）
		return nil
	end
	if player.Parent then
		loaded[player] = true
	end
	return data
end

local function saveData(player)
	if not store or not loaded[player] then
		return
	end
	local data = { v = 1 }
	for _, k in ipairs(SAVED_NUMBERS) do
		data[k] = player:GetAttribute(k) or 0
	end
	for _, k in ipairs(SAVED_FLAGS) do
		data[k] = player:GetAttribute(k) == true
	end
	-- 子分（名前・レベル・武器）は JSON の文字にして入れる
	data.HenchData = HttpService:JSONEncode(henchList(player))
	local ok, err = storeCall(function()
		store:SetAsync("u" .. player.UserId, data)
	end)
	if not ok then
		warn("[Mafia] Save failed for", player.Name, err)
	end
end

local function applyData(player, data)
	if type(data) ~= "table" then
		return
	end
	for _, k in ipairs(SAVED_NUMBERS) do
		if type(data[k]) == "number" then
			player:SetAttribute(k, data[k])
		end
	end
	for _, k in ipairs(SAVED_FLAGS) do
		if data[k] == true then
			player:SetAttribute(k, true)
		end
	end
	player:SetAttribute("Rank", math.clamp(math.floor(player:GetAttribute("Rank") or 1), 1, #Config.Ranks))
	player:SetAttribute("Henchmen", math.min(player:GetAttribute("Henchmen") or 0, henchMax(player)))
	-- 子分の記録を読む（壊れていたら使わない）。名前はもう一度文字フィルターを通す
	local list = {}
	if type(data.HenchData) == "string" then
		local ok, decoded = pcall(function()
			return HttpService:JSONDecode(data.HenchData)
		end)
		if ok and type(decoded) == "table" then
			for _, h in ipairs(decoded) do
				if type(h) == "table" and #list < 8 then
					local info = newHenchInfo(player)
					info.hp = math.clamp(math.floor(tonumber(h.hp) or 1), 1, Config.HENCH_LEVEL_MAX)
					info.pow = math.clamp(math.floor(tonumber(h.pow) or 1), 1, Config.HENCH_LEVEL_MAX)
					info.weapon = henchWeapon(h.weapon).id
					info.seed = math.floor(tonumber(h.seed) or info.seed)
					if type(h.name) == "string" and h.name ~= "" then
						info.name = filterName(player, h.name) or info.name
					end
					table.insert(list, info)
				end
			end
		end
	end
	henchData[player] = list
	-- 前のセーブ（数だけ）からの引き継ぎ：足りない分は新しい子分
	while #list < (player:GetAttribute("Henchmen") or 0) do
		table.insert(list, newHenchInfo(player))
	end
	publishHench(player)
	for id, w in pairs(Config.Weapons) do
		if w.ownAttr and player:GetAttribute(w.ownAttr) then
			grantWeapon(player, id)
		end
	end
end

--------------------------------------------------------------------------------
-- 頭の上の名札（組・役職・肩書き）
--------------------------------------------------------------------------------
local function refreshNameTag(player)
	local ch = player.Character
	local head = ch and ch:FindFirstChild("Head")
	if not head then
		return
	end
	local bb = head:FindFirstChild("MafiaTag")
	if not bb then
		bb = Instance.new("BillboardGui")
		bb.Name = "MafiaTag"
		bb.Size = UDim2.fromOffset(220, 60)
		bb.StudsOffset = Vector3.new(0, 2.7, 0)
		bb.MaxDistance = 90
		bb.LightInfluence = 0
		bb.Parent = head
		bbLabel(bb, 0, 0.3, "", Color3.new(1, 1, 1), Enum.Font.GothamBlack).Name = "Family"
		bbLabel(bb, 0.3, 0.38, "", Color3.new(1, 1, 1), Enum.Font.GothamBold).Name = "PlayerName"
		bbLabel(bb, 0.68, 0.32, "", Color3.new(1, 1, 1), Enum.Font.GothamBlack).Name = "Title"
	end
	local family = player:GetAttribute("FamilyKanji") or ""
	local rankDef = Config.Ranks[getRank(player)]
	local famLabel = bb:FindFirstChild("Family")
	famLabel.Text = family ~= "" and (family .. "  " .. rankDef.kanji) or "流れ者"
	famLabel.TextColor3 = player:GetAttribute("FamilyColor") or Color3.fromRGB(200, 200, 200)
	bb:FindFirstChild("PlayerName").Text = player.DisplayName
	local title = bb:FindFirstChild("Title")
	local ally = allyOf(player)
	if (player:GetAttribute("TraitorUntil") or 0) > serverNow() then
		title.Text = Text.traitor
		title.TextColor3 = Color3.fromRGB(255, 70, 60)
	elseif ally then
		title.Text = "盃  " .. (ally:GetAttribute("FamilyKanji") or "")
		title.TextColor3 = Color3.fromRGB(240, 200, 90)
	else
		title.Text = ""
	end
end
local function refreshAllTags()
	for _, p in ipairs(Players:GetPlayers()) do
		refreshNameTag(p)
	end
end

--------------------------------------------------------------------------------
-- 盃（同盟）
--------------------------------------------------------------------------------
local invites = {} -- [誘われた人] = { from = 誘った人, expires = 時刻 }

local function allyInfo(p)
	return {
		userId = p.UserId,
		name = p.DisplayName,
		family = p:GetAttribute("FamilyKanji") or "",
		color = p:GetAttribute("FamilyColor") or Color3.new(1, 1, 1),
	}
end

local function setAllies(a, b)
	a:SetAttribute("AllyUserId", b and b.UserId or 0)
	if b then
		b:SetAttribute("AllyUserId", a.UserId)
	end
end

local function offerSakazuki(from: Player, to: Player)
	if from == to or not to.Parent then
		return
	end
	if (from:GetAttribute("FamilyKanji") or "") == "" or (to:GetAttribute("FamilyKanji") or "") == "" then
		toast(from, Text.needFamily, "bad")
		return
	end
	local st = state(from)
	local wait = math.ceil((st.allyCooldownUntil or 0) - os.clock())
	if wait > 0 then
		toast(from, Text.cantAllyYet:format(wait), "bad")
		return
	end
	if allyOf(from) or allyOf(to) then
		toast(from, Text.alreadyAllied, "bad")
		return
	end
	local inv = invites[to]
	if inv and inv.from == from and os.clock() < inv.expires then
		return -- もう誘っている
	end
	invites[to] = { from = from, expires = os.clock() + Config.ALLY_INVITE_TIME }
	R.Sakazuki:FireClient(to, "invite", { from = allyInfo(from), time = Config.ALLY_INVITE_TIME })
	toast(from, Text.sakazukiSent:format(to.DisplayName), "info")
end

local function breakSakazuki(player: Player, quiet: boolean)
	local ally = allyOf(player)
	setAllies(player, nil)
	if not ally then
		return
	end
	ally:SetAttribute("AllyUserId", 0)
	if quiet then
		toast(ally, Text.allyLeft, "bad")
	else
		player:SetAttribute("TraitorUntil", serverNow() + Config.TRAITOR_TIME)
		task.delay(Config.TRAITOR_TIME + 0.5, function()
			if player.Parent then
				refreshNameTag(player)
			end
		end)
		state(player).allyCooldownUntil = os.clock() + Config.ALLY_REFORM_COOLDOWN
		R.Sakazuki:FireClient(ally, "betrayed", { by = allyInfo(player) })
		R.Sakazuki:FireClient(player, "broken", { with = allyInfo(ally) })
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= ally then
				toast(p, Text.sakazukiBroken:format(player.DisplayName, ally.DisplayName), "bad")
			end
		end
		toast(ally, Text.betrayed:format(player.DisplayName), "bad")
	end
	refreshAllTags()
end

R.Sakazuki.OnServerEvent:Connect(function(player, action)
	if action == "accept" then
		local inv = invites[player]
		invites[player] = nil
		if not inv or os.clock() > inv.expires then
			return
		end
		local from = inv.from
		if not from.Parent or allyOf(from) or allyOf(player) then
			toast(player, Text.alreadyAllied, "bad")
			return
		end
		setAllies(from, player)
		-- 盃の儀式（両方に 3 秒のカットシーン）
		local payload = { a = allyInfo(from), b = allyInfo(player) }
		R.Sakazuki:FireClient(from, "ceremony", payload)
		R.Sakazuki:FireClient(player, "ceremony", payload)
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= from and p ~= player then
				toast(p, Text.sakazukiFormed:format(payload.a.family, payload.b.family), "info")
			end
		end
		refreshAllTags()
	elseif action == "decline" then
		local inv = invites[player]
		invites[player] = nil
		if inv and inv.from.Parent then
			toast(inv.from, Text.sakazukiDeclined:format(player.DisplayName), "bad")
		end
	elseif action == "break" then
		breakSakazuki(player, false)
	end
end)

--------------------------------------------------------------------------------
-- 入ってくる / 出ていく
--------------------------------------------------------------------------------
local function onCharacterAdded(player, ch)
	local hum = ch:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	player:SetAttribute("CarryLoot", 0)
	hum.WalkSpeed = Config.WALKSPEED
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	ch:WaitForChild("Head", 5)
	refreshNameTag(player)
	-- 他の人がこの人に盃を申し込むためのプロンプト
	local root = ch:WaitForChild("HumanoidRootPart", 5)
	if root then
		local pp = makePrompt(root, Text.offerSakazuki, player.DisplayName, 1, Enum.KeyCode.G, 7)
		pp.Name = "SakazukiPrompt"
		pp:SetAttribute("HideForUserId", player.UserId)
		pp:SetAttribute("NoAllyOnly", true)
		pp.Triggered:Connect(function(from)
			offerSakazuki(from, player)
		end)
	end
	hum.Died:Connect(function()
		-- 死んだら弾だけなくなる（お金・武器・縄張りは残る）
		local hadAmmo = 0
		for _, w in pairs(Config.Weapons) do
			if w.gun then
				hadAmmo += (player:GetAttribute(w.ammoAttr) or 0) + (player:GetAttribute(w.magAttr) or 0)
				player:SetAttribute(w.ammoAttr, 0)
				player:SetAttribute(w.magAttr, 0)
			end
		end
		if (player:GetAttribute("CarryLoot") or 0) > 0 then
			player:SetAttribute("CarryLoot", 0)
			toast(player, Text.lootLost, "bad")
		end
		if hadAmmo > 0 then
			toast(player, Text.ammoLost, "bad")
		end
		task.delay(Config.RESPAWN_TIME, function()
			if player.Parent then
				player:LoadCharacter()
			end
		end)
	end)
end

local TAG_ATTRS = { Rank = true, FamilyKanji = true, AllyUserId = true, TraitorUntil = true }
local function onPlayerAdded(player)
	player:SetAttribute("Money", Config.START_MONEY)
	player:SetAttribute("Rank", 1)
	player:SetAttribute("AllyUserId", 0)
	player:SetAttribute("TraitorUntil", 0)
	player:SetAttribute("Henchmen", 0)
	player.AttributeChanged:Connect(function(name)
		if TAG_ATTRS[name] then
			refreshNameTag(player)
		end
	end)
	for _, w in pairs(Config.Weapons) do
		if w.ownAttr then
			player:SetAttribute(w.ownAttr, false)
		end
		if w.gun then
			player:SetAttribute(w.ammoAttr, 0)
			player:SetAttribute(w.magAttr, 0)
		end
	end
	player:SetAttribute("TurfClaimed", 0)
	player:SetAttribute("RaidsDone", 0)
	player:SetAttribute("CarryLoot", 0)
	state(player)

	player:WaitForChild("StarterGear", 10)
	grantWeapon(player, "Fists")
	applyData(player, loadData(player))
	if not player.Parent then
		return
	end
	publishHench(player)

	local plot
	for _, p in ipairs(plots) do
		if not p.owner then
			plot = p
			break
		end
	end
	if plot then
		plot.owner = player
		plot.raid = newRaidState(Config.RAID_FIRST_DELAY)
		player:SetAttribute("FamilyKanji", plot.family.kanji)
		player:SetAttribute("FamilyName", plot.family.name)
		player:SetAttribute("FamilyColor", plot.family.color)
		buildPlotHQ(plot)
		refreshHomeShops(plot)
	else
		player:SetAttribute("FamilyKanji", "")
		player.RespawnLocation = world.stationSpawn
		task.delay(4, function()
			toast(player, Text.noPlot, "info")
		end)
	end

	returnHeldShops(player)

	player.CharacterAdded:Connect(function(ch)
		onCharacterAdded(player, ch)
	end)
	player:LoadCharacter()
end

local function onPlayerRemoving(player)
	-- 運んでいた金は保存しない（落としたことになる）
	saveData(player)
	loaded[player] = nil
	clearHenchmen(player)
	henchData[player] = nil
	breakSakazuki(player, true)
	invites[player] = nil
	for target, inv in pairs(invites) do
		if inv.from == player then
			invites[target] = nil
		end
	end
	-- 激戦区の店は預かりに（先に。組の名前を残すため）
	holdShopsOf(player)
	turfRound.points[player] = nil
	local plot = plotOf(player)
	if plot then
		for _, npc in ipairs(plot.raid.raiders) do
			removeNPC(npc)
		end
		plot.raid = newRaidState(Config.RAID_FIRST_DELAY)
		plot.owner = nil
		buildPlotHQ(plot)
		refreshHomeShops(plot)
	end
	pstate[player] = nil
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, p)
end
for _, plot in ipairs(plots) do
	if not plot.owner and not plot.hq then
		buildPlotHQ(plot)
	end
end

--------------------------------------------------------------------------------
-- 街のイベント
--------------------------------------------------------------------------------
local shopRaid = nil -- 進行中の「殴り込み」

local function announce(kind, data)
	R.Event:FireAllClients(kind, data)
end

local function endShopRaid(result)
	local sr = shopRaid
	if not sr then
		return
	end
	shopRaid = nil
	for _, npc in ipairs(sr.raiders) do
		if npc.hum.Health > 0 and npc.model.Parent then
			R.FX:FireAllClients("poof", { pos = npc.root.Position })
			removeNPC(npc)
		end
	end
	local owner = sr.shop.owner
	local name = sr.shop.def.kanji
	if result == "defended" and owner then
		local amount = math.floor(Config.Events.ShopRaid.reward * rankMult(owner))
		addMoney(owner, amount)
		toast(owner, Text.shopRaidDefended:format(name, fmt(amount)), "money")
	elseif result == "lost" then
		if owner then
			toast(owner, Text.shopRaidLost:format(name), "bad")
		end
		setShopOwner(sr.shop, nil)
	elseif owner then
		toast(owner, Text.shopRaidLeft:format(name), "info")
	end
	sr.shop.ownerLabel.TextColor3 = sr.shop.owner and plotOf(sr.shop.owner) and plotOf(sr.shop.owner).family.color
		or Color3.fromRGB(170, 170, 170)
	announce("end", { id = "ShopRaid", result = result })
end

local function startShopRaid()
	local owned = {}
	for _, s in ipairs(shops) do
		-- 見習いの縄張りは狙われない（始めたばかりの人を守る）
		if s.owner and s.owner.Parent and not s.war and getRank(s.owner) >= Config.Events.ShopRaid.minRank then
			table.insert(owned, s)
		end
	end
	if #owned == 0 then
		return false
	end
	local def = Config.Events.ShopRaid
	local shop = owned[math.random(#owned)]
	local sr = { shop = shop, raiders = {}, hold = 0, endAt = os.clock() + def.time + def.warning, spawned = 0 }
	shopRaid = sr
	local target = shop.spot.promptPart.Position
	for i = 1, def.raiders do
		-- 予告してから集まってくる（持ち主が店に戻る時間）
		task.delay(def.warning, function()
			if shopRaid ~= sr then
				sr.spawned += 1
				return
			end
			local cf = CFrame.new(world.raidSpawn + Vector3.new((i - 2) * 3, 0, 0))
			local npc = spawnNPC("Raider", cf, { display = Config.RIVAL.kanji .. " 殴り込み" })
			sr.spawned += 1
			if not npc then
				return
			end
			if shopRaid ~= sr then
				removeNPC(npc)
				return
			end
			npc.waypoints = { Vector3.new(0, 0, target.Z), target } -- 通りの真ん中 → 店
			npc.wpIndex = 1
			local hl = Instance.new("Highlight")
			hl.FillTransparency = 1
			hl.OutlineColor = Color3.fromRGB(255, 60, 60)
			hl.Parent = npc.model
			table.insert(sr.raiders, npc)
		end)
	end
	announce("start", {
		id = "ShopRaid",
		kanji = def.kanji,
		title = def.title,
		desc = def.desc:format(shop.owner.DisplayName, shop.def.kanji),
		time = def.time + def.warning,
		pos = target,
		ownerId = shop.owner.UserId,
	})
	toast(shop.owner, Text.shopUnderAttack:format(shop.def.kanji), "bad")
	return true
end

local function tickShopRaid(dt)
	local sr = shopRaid
	if not sr then
		return
	end
	local def = Config.Events.ShopRaid
	if not sr.shop.owner then
		endShopRaid("left")
		return
	end
	local alive, holding = 0, false
	local target = sr.shop.spot.promptPart.Position
	for _, npc in ipairs(sr.raiders) do
		if npc.hum.Health > 0 and npc.model.Parent then
			alive += 1
			if flat(npc.root.Position - target).Magnitude < 7 and not isStaggered(npc.model) then
				holding = true
			end
		end
	end
	if sr.spawned >= def.raiders and alive == 0 then
		endShopRaid("defended")
		return
	end
	if os.clock() >= sr.endAt then
		endShopRaid("left")
		return
	end
	if holding then
		sr.hold += dt
	else
		sr.hold = math.max(0, sr.hold - dt * 0.5)
	end
	if sr.hold > 0 then
		sr.shop.ownerLabel.Text = string.format("UNDER ATTACK %d%%", math.floor(sr.hold / def.hold * 100))
		sr.shop.ownerLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
	end
	if sr.hold >= def.hold then
		endShopRaid("lost")
	end
end

local function startCityEvent()
	local options = { "Festival", "BlackSale" }
	-- 縄張りを持っている人がいれば殴り込みも起きる（起きやすい）
	for _, s in ipairs(shops) do
		if s.owner and getRank(s.owner) >= Config.Events.ShopRaid.minRank then
			table.insert(options, "ShopRaid")
			table.insert(options, "ShopRaid")
			break
		end
	end
	local id = options[math.random(#options)]
	if id == "ShopRaid" then
		if startShopRaid() then
			return
		end
		id = "Festival"
	end
	local def = Config.Events[id]
	if id == "Festival" then
		cityEvent.festivalUntil = os.clock() + def.time
	else
		cityEvent.saleUntil = os.clock() + def.time
	end
	announce("start", { id = id, kanji = def.kanji, title = def.title, desc = def.desc, time = def.time })
	task.delay(def.time, function()
		announce("end", { id = id })
	end)
end

--------------------------------------------------------------------------------
-- 定期処理
--------------------------------------------------------------------------------
-- 1秒ごと: 用心棒代 / チンピラ / 組員 / 金庫の表示
task.spawn(function()
	while true do
		task.wait(1)
		local ok, err = pcall(function()
			local now = os.clock()
			for _, s in ipairs(shops) do
				if s.owner then
					if not s.owner.Parent then
						setShopOwner(s, nil)
					else
						local perMin = s.def.fee * rankMult(s.owner) * Config.DEMO_INCOME_MULTIPLIER * festivalMult()
						local cap = perMin * Config.FEE_CAP_MINUTES
						s.accrued = math.min(s.accrued + perMin / 60, cap)
						s.collectPrompt.ObjectText = "¥" .. fmt(s.accrued) .. (s.accrued >= cap and "  (FULL)" or "")
						if not s.home then
							-- 抗争ラウンドの点数（激戦区の店だけ）
							local pts = turfRound.points
							pts[s.owner] = (pts[s.owner] or 0) + (s.def.grade or 1) / 60
						end
					end
				elseif s.custody then
					if now >= s.custody.untilAt then
						setShopOwner(s, nil)
					end
				end
				-- 見張りのチンピラ（縄張りになっている店だけ active）
				tickSlots(s.thugs)
				if not s.war then
					refreshShopLabel(s)
				end
			end
			tickTurfRound()
			tickSlots(rival.guards)
			for _, p in ipairs(Players:GetPlayers()) do
				if plotOf(p) then
					tickHenchmen(p)
				end
			end
			local left = rival.readyAt - os.clock()
			if left > 0 then
				rival.statusLabel.Text = string.format("EMPTY  %d:%02d", math.floor(left / 60), math.floor(left % 60))
				rival.statusLabel.TextColor3 = Color3.fromRGB(170, 170, 170)
			else
				rival.statusLabel.Text = "FULL"
				rival.statusLabel.TextColor3 = Color3.fromRGB(240, 200, 90)
			end
		end)
		if not ok then
			warn("[Mafia] loop error:", err)
		end
	end
end)

-- 0.25秒ごと: 突撃
task.spawn(function()
	local last = os.clock()
	while true do
		task.wait(0.25)
		local t = os.clock()
		local dt = t - last
		last = t
		for _, plot in ipairs(plots) do
			local ok, err = pcall(tickRaid, plot, dt)
			if not ok then
				warn("[Mafia] raid error:", err)
			end
		end
		local ok, err = pcall(tickShopRaid, dt)
		if not ok then
			warn("[Mafia] shop raid error:", err)
		end
	end
end)

-- 自動セーブ
task.spawn(function()
	while true do
		task.wait(Config.AUTOSAVE_INTERVAL)
		for _, p in ipairs(Players:GetPlayers()) do
			task.spawn(saveData, p)
		end
	end
end)
game:BindToClose(function()
	local left = 0
	for _, p in ipairs(Players:GetPlayers()) do
		left += 1
		task.spawn(function()
			saveData(p)
			left -= 1
		end)
	end
	local t0 = os.clock()
	while left > 0 and os.clock() - t0 < 25 do
		task.wait(0.2)
	end
end)

-- 街のイベントの時計
task.spawn(function()
	local nextAt = os.clock() + randRange(Config.EVENT_FIRST)
	while true do
		task.wait(1)
		if os.clock() >= nextAt and #Players:GetPlayers() > 0 and not shopRaid then
			nextAt = os.clock() + randRange(Config.EVENT_INTERVAL)
			local ok, err = pcall(startCityEvent)
			if not ok then
				warn("[Mafia] event error:", err)
			end
		end
	end
end)

print("[Mafia] Server ready")
