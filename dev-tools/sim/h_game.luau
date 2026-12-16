local fails = 0
local toastSeen = 0
local function check(c, msg)
	if c then print("  ok   " .. msg) else
		fails += 1; print("  FAIL " .. msg)
		for i = toastSeen + 1, #__netlog do local e = __netlog[i]; if e.remote == "Toast" or e.remote == "Raid" then print("      net:", e.remote, e.args[1], e.args[2]) end end
	end
	toastSeen = #__netlog
end
local Rm
local function tp(p, pos) p.Character:PivotTo(CFrame.new(pos + Vector3.new(0, 3, 0))) end
local function npcs(display)
	local out = {}
	for _, m in ipairs(workspace.NPCs:GetChildren()) do
		local h = m:FindFirstChildOfClass("Humanoid")
		if h and h.Health > 0 and (display == nil or h.DisplayName == display) then table.insert(out, m) end
	end
	return out
end
local function prompts(action)
	local out = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d.ActionText == action then table.insert(out, d) end
	end
	return out
end
local function nearest(list, pos)
	local best, bd
	for _, x in ipairs(list) do
		local xp = x:IsA("Model") and x:GetPivot().Position or x.Parent.Position
		local d = (xp - pos).Magnitude
		if not bd or d < bd then best, bd = x, d end
	end
	return best, bd
end
local function netcount(remote, first)
	local n = 0
	for _, e in ipairs(__netlog) do if e.remote == remote and (first == nil or e.args[1] == first) then n += 1 end end
	return n
end
local function kill(p, target, weapon)
	for i = 1, 200 do
		local h = target:FindFirstChildOfClass("Humanoid")
		if not h or h.Health <= 0 then return true end
		if p.Character.Humanoid.Health <= 0 then return false end
		p.Character.Humanoid.Health = math.max(p.Character.Humanoid.Health, 60)
		local tpPos = target:GetPivot().Position + Vector3.new(2.5, -3, 0)
		tp(p, tpPos)
		Rm.Attack.OnServerEvent:Fire(p, weapon, target)
		__run(0.5)
	end
	return false
end

print("== boot")
__runScript(__S.MafiaServer)
__run(2)
Rm = game.ReplicatedStorage.MafiaRemotes
local p1 = __addPlayer("Alice")
__run(3)
check(p1.Character ~= nil, "character spawned")
check(p1:GetAttribute("FamilyKanji") == "桜井組", "got family 桜井組")
local function guardsOf(p)
	local out = {}
	for _, m in ipairs(npcs(nil)) do if m:GetAttribute("GuardFor") == p.UserId then table.insert(out, m) end end
	return out
end
local function thugCount()
	local n = 0
	for _, m in ipairs(npcs(nil)) do if m.Name == "Thug" then n += 1 end end
	return n
end
check(thugCount() == 0, "no thugs at shops nobody has taken (" .. thugCount() .. ")")
check(#npcs(nil) >= 3 + 1 + 1, "guards, merchant, mentor present (" .. #npcs(nil) .. ")")

print("== take ramen stall")
__equip(p1, "Fists")
local claims = prompts("Claim turf")
check(#claims == 17, "17 claim prompts (12 home + 5 central) " .. #claims)
local mine = 0
for _, c in ipairs(claims) do if c:GetAttribute("OwnerUserId") == p1.UserId then mine += 1 end end
check(mine == 2, "home claim prompts shown only to the office owner (" .. mine .. ")")
local ramenClaim = nearest(claims, Vector3.new(-10.8, 0, -46))
ramenClaim.Triggered:Fire(p1)
__run(0.1)
check(p1:GetAttribute("TurfClaimed") == 1, "claimed ramen stall")
check(workspace.Map:FindFirstChild("TurfFlag") ~= nil, "flag planted")
local collect = nil
for _, pp in ipairs(ramenClaim.Parent:GetChildren()) do if pp:IsA("ProximityPrompt") and pp.ActionText == "Collect" then collect = pp end end
check(collect and collect:GetAttribute("OwnerUserId") == p1.UserId, "collect prompt owned by p1")
tp(p1, Vector3.new(-30, 0, -60))
__run(60)
print("  collect text", collect.ObjectText)
local m1 = p1:GetAttribute("Money")
collect.Triggered:Fire(p1)
check(p1:GetAttribute("Money") - m1 >= 480, "collected ~500 after a minute (" .. p1:GetAttribute("Money") - m1 .. ")")

print("== yakitori")
nearest(prompts("Claim turf"), Vector3.new(-10.8, 0, -26)).Triggered:Fire(p1)
__run(0.1)
check(p1:GetAttribute("TurfClaimed") == 2, "claimed 2 shops")
__run(6)
check(#guardsOf(p1) == 0, "home stalls get no thugs")
local izClaim = nearest(prompts("Claim turf"), Vector3.new(13, 0, -140))
izClaim.Triggered:Fire(p1)
__run(0.1)
check(p1:GetAttribute("TurfClaimed") == 2, "izakaya blocked at rank 1")

print("== earn & promote")
tp(p1, Vector3.new(-30, 0, -60))
__run(320)
for _, pp in ipairs(prompts("Collect")) do if pp:GetAttribute("OwnerUserId") == p1.UserId then pp.Triggered:Fire(p1) end end
print("  money", p1:GetAttribute("Money"))
check(p1:GetAttribute("Money") >= 5000, "saved 5000")
local talk = prompts("Talk")
check(#talk >= 1, "mentor talk prompt exists")
talk[1].Triggered:Fire(p1)
__run(0.1)
check(netcount("Dialog") >= 1, "dialog sent")
local ok, msg = Rm.Promote.OnServerInvoke(p1)
check(ok == true, "promoted to Aniki " .. tostring(msg))
__run(1)
check(p1:GetAttribute("Rank") == 2, "rank 2")
check(workspace.Map:FindFirstChild("HQ_1") and workspace.Map.HQ_1:FindFirstChild("UpperFloors") ~= nil, "HQ rebuilt as zakkyo building")
check(#prompts("Talk") >= 1, "new mentor appeared")
__equip(p1, "Fists")
izClaim.Triggered:Fire(p1)
__run(0.1)
check(p1:GetAttribute("TurfClaimed") == 3, "izakaya claimable at Aniki")
__run(5)
local myGuards = guardsOf(p1)
check(#myGuards == 2, "2 thugs now guard p1's izakaya (" .. #myGuards .. ")")
check(myGuards[1] and myGuards[1].Humanoid.DisplayName == "桜井組 チンピラ", "guards wear the family name")
if myGuards[1] then
	local g = myGuards[1]
	local gh = g.Humanoid.Health
	tp(p1, g:GetPivot().Position + Vector3.new(2.5, -3, 0))
	p1.Character.Humanoid.Health = 100
	Rm.Attack.OnServerEvent:Fire(p1, "Fists", g)
	__run(3)
	check(g.Humanoid.Health == gh, "owner cannot hit own guard")
	check(p1.Character.Humanoid.Health == 100, "guards leave their owner alone")
end

print("== shopping")
tp(p1, Vector3.new(84, 0, -110))
local okB, msgB = Rm.Buy.OnServerInvoke(p1, "antique", "Bokuto")
check(okB, "bought bokuto " .. tostring(msgB))
__run(0.1)
check(p1.Backpack:FindFirstChild("Bokuto") ~= nil, "bokuto in backpack")
p1:SetAttribute("Money", p1:GetAttribute("Money") + 30000)
local okP = Rm.Buy.OnServerInvoke(p1, "antique", "Pistol")
check(okP, "bought pistol")
check(p1:GetAttribute("Mag") == 8, "pistol comes loaded")
local okA = Rm.Buy.OnServerInvoke(p1, "antique", "Ammo10")
check(okA and p1:GetAttribute("Ammo") == 10, "bought 10 ammo")
tp(p1, Vector3.new(0, 0, 0))
local farBuy = Rm.Buy.OnServerInvoke(p1, "antique", "Ammo10")
check(not farBuy, "cannot buy from far away")

print("== guns vs guards")
local guard = nearest(npcs("黒鉄組 組員"), Vector3.new(16, 0, -190))
check(guard ~= nil, "rival guard exists")
__equip(p1, "Pistol")
tp(p1, Vector3.new(0, 0, -175))
print("  p1 hp", p1.Character.Humanoid.Health, "tool", p1.Character:FindFirstChildOfClass("Tool"), "rank", p1:GetAttribute("Rank"))
local gh = guard.Humanoid
local hp0 = gh.Health
for i = 1, 6 do
	Rm.Shoot.OnServerEvent:Fire(p1, "Pistol", guard, guard:GetPivot().Position)
	__run(0.5)
end
print("  mag", p1:GetAttribute("Mag"), "guard hp", gh.Health, "/", hp0)
check(p1:GetAttribute("Mag") <= 4, "bullets consumed")
check(gh.Health < hp0, "guard took bullet damage")
check(netcount("FX", "shot") >= 4, "shot FX broadcast")
tp(p1, Vector3.new(0, 0, 40))
__run(1.5) -- 殴られたよろけが終わるまで待つ
Rm.Shoot.OnServerEvent:Fire(p1, "Pistol", nil, Vector3.new(0, 0, 0))
__run(0.5)
local safeShotBlocked = false
for _, e in ipairs(__netlog) do if e.remote == "Toast" and e.args[1] == "You can't shoot here." then safeShotBlocked = true end end
check(safeShotBlocked, "no shooting in station plaza")

print("== rival vault")
__equip(p1, "Bokuto")
for _, g in ipairs(npcs("黒鉄組 組員")) do kill(p1, g, "Bokuto") end
local crack = prompts("Crack safe")[1]
check(crack ~= nil, "crack prompt")
crack.Triggered:Fire(p1)
__run(0.2)
check((p1:GetAttribute("CarryLoot") or 0) == math.floor(4000 * 1.2), "carrying loot x1.2 (" .. tostring(p1:GetAttribute("CarryLoot")) .. ")")
check(p1.Character.Humanoid.WalkSpeed == 12, "slowed while carrying")
check(p1.Character:FindFirstChild("LootBag") ~= nil, "bag on back")
crack.Triggered:Fire(p1)
local stash = prompts("Stash loot")[1]
check(stash ~= nil, "stash prompt")
local mS = p1:GetAttribute("Money")
stash.Triggered:Fire(p1)
__run(0.2)
check(p1:GetAttribute("RaidsDone") == 1, "raid counted")
check(p1:GetAttribute("Money") == mS + 4800, "loot stashed")
check(p1.Character.Humanoid.WalkSpeed == 16, "speed restored")
p1:SetAttribute("Money", p1:GetAttribute("Money") + 30000)
local okK = Rm.Promote.OnServerInvoke(p1)
check(okK, "promoted to Kanbu")
__run(2)
check(p1:GetAttribute("Rank") == 3, "rank 3")
local okW, msgW = Rm.Promote.OnServerInvoke(p1)
check(not okW, "wakagashira is coming soon: " .. tostring(msgW))

print("== katana, parry, revolver")
p1.Character:PivotTo(CFrame.new(84, 3, -110))
tp(p1, Vector3.new(84, 0, -110))
tp(p1, world_antique or Vector3.new(84, 0, -110))
local antiquePos
for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("ProximityPrompt") and d.ObjectText == "骨董屋" then antiquePos = d.Parent.Position end end
tp(p1, antiquePos + Vector3.new(0, 0, 3))
p1:SetAttribute("Money", p1:GetAttribute("Money") + 100000)
local okKat, msgKat = Rm.Buy.OnServerInvoke(p1, "antique", "Katana")
check(okKat, "bought katana " .. tostring(msgKat))
tp(p1, Vector3.new(84, 0, -110))
local okRev, msgRev = Rm.Buy.OnServerInvoke(p1, "antique", "Revolver")
check(okRev, "bought revolver " .. tostring(msgRev))
check(p1:GetAttribute("RMag") == 6, "revolver loaded")
local okRA = Rm.Buy.OnServerInvoke(p1, "antique", "RevAmmo6")
check(okRA and p1:GetAttribute("RAmmo") == 6, "revolver ammo")
__equip(p1, "Revolver")
local function rivalGuards()
	local out = {}
	for _, m in ipairs(npcs(nil)) do if m.Name == "Guard" then table.insert(out, m) end end
	return out
end
for i = 1, 70 do if #rivalGuards() >= 2 then break end __run(1) end
local th = rivalGuards()[1]
print("  rival guard", th and th:GetPivot().Position)
tp(p1, th:GetPivot().Position + Vector3.new(-25, -3, 0))
local thh = th.Humanoid.Health
Rm.Shoot.OnServerEvent:Fire(p1, "Revolver", th, th:GetPivot().Position)
__run(0.6)
check(th.Humanoid.Health <= thh - 34 or th.Humanoid.Health <= 0, "revolver hits hard (" .. thh .. "->" .. th.Humanoid.Health .. ")")
check(p1:GetAttribute("RMag") == 5, "revolver round used")
Rm.Reload.OnServerEvent:Fire(p1)
__run(2.5)
check(p1:GetAttribute("RMag") == 6 and p1:GetAttribute("RAmmo") == 5, "revolver reload")
__equip(p1, "Katana")
-- parry an NPC blow
local th2 = rivalGuards()[2] or rivalGuards()[1]
if th2 then
	tp(p1, th2:GetPivot().Position + Vector3.new(2.5, -3, 0))
	local hpBefore = p1.Character.Humanoid.Health
	local parried = false
	local conn = th2:GetAttributeChangedSignal("AttackAt"):Connect(function()
		Rm.Parry.OnServerEvent:Fire(p1)
	end)
	for i = 1, 100 do
		__run(0.1)
		if netcount("FX", "parry") > 0 then parried = true break end
		p1.Character.Humanoid.Health = 100
	end
	conn:Disconnect()
	check(parried, "parried a guard blow")
	check((th2:GetAttribute("StaggerUntil") or 0) > workspace:GetServerTimeNow(), "guard staggered by parry")
	check(kill(p1, th2, "Katana"), "katana kills guard")
else
	print("  (ramen thug not present, skipping parry)")
end

print("== raid on HQ")
local warned = netcount("Raid", "warning")
for i = 1, 80 do
	if netcount("Raid", "started") > 0 and #npcs("黒鉄組 突撃班") > 0 then break end
	__run(5)
end
check(netcount("Raid", "warning") >= 1, "raid warning sent")
local raiders = npcs("黒鉄組 突撃班")
check(#raiders == 2, "2 raiders (" .. #raiders .. ")")
__run(4)
local r1 = raiders[1] and raiders[1]:GetPivot().Position
print("  raider pos after 4s", r1)
tp(p1, Vector3.new(-30, 0, -60))
__equip(p1, "Bokuto")
for _, r in ipairs(raiders) do print("  kill raider", kill(p1, r, "Bokuto"), r.Humanoid.Health) end
print("  raid ended count", netcount("Raid", "ended"), "warned before", warned)
__run(1)
check(netcount("Raid", "ended") >= 1, "raid ended")
local lastEnd
for _, e in ipairs(__netlog) do if e.remote == "Raid" and e.args[1] == "ended" then lastEnd = e.args[2] end end
print("  result", lastEnd)

print("== next raid steals")
local endedBefore = netcount("Raid", "ended")
for i = 1, 120 do
	__run(5)
	if netcount("Raid", "ended") > endedBefore then break end
end
for _, e in ipairs(__netlog) do if e.remote == "Raid" and e.args[1] == "ended" then lastEnd = e.args[2] end end
print("  unattended raid result", lastEnd)
check(lastEnd == "stolen", "unattended raid steals money")

print("== death")
p1:SetAttribute("Ammo", 20)
local oldChar = p1.Character
p1.Character.Humanoid.Health = 0
__run(0.2)
check(p1:GetAttribute("Ammo") == 0, "ammo lost on death")
__run(5)
check(p1.Character ~= oldChar and p1.Character.Humanoid.Health > 0, "respawned")
check(p1.Backpack:FindFirstChild("Bokuto") and p1.Backpack:FindFirstChild("Pistol"), "kept weapons")

print("== second player & pvp")
local p2 = __addPlayer("Bob")
__run(3)
check(p2:GetAttribute("FamilyKanji") == "辰巳組", "p2 got 辰巳組")
__equip(p2, "Fists")
tp(p1, Vector3.new(0, 0, -100))
local hp1 = p1.Character.Humanoid.Health
__run(4)
tp(p2, Vector3.new(2, 0, -100))
Rm.Attack.OnServerEvent:Fire(p2, "Fists", p1.Character)
__run(0.3)
check(p1.Character.Humanoid.Health < 100, "pvp damage in street")
tp(p1, Vector3.new(0, 0, 40)); tp(p2, Vector3.new(2, 0, 40))
local hpSafe = p1.Character.Humanoid.Health
__run(1)
Rm.Attack.OnServerEvent:Fire(p2, "Fists", p1.Character)
__run(0.3)
check(p1.Character.Humanoid.Health >= hpSafe, "no pvp in safe zone")
-- （途中の「殴り込み」イベントで居酒屋を取られていたら取り直す）
if #prompts("Declare war") == 0 then
	print("  izakaya was lost to a shop raid; retaking")
	tp(p1, Vector3.new(13, 0, -140))
	nearest(prompts("Claim turf"), Vector3.new(13, 0, -140)).Triggered:Fire(p1)
	tp(p1, Vector3.new(0, 0, 40))
	__run(6)
end
-- 激戦区の店（居酒屋）は宣戦布告が要る。地元の店には出ない
local wars = prompts("Declare war")
check(#wars == 1, "only p1's central shop shows Declare war (" .. #wars .. ")")
local homeHidden = true
for _, c in ipairs(prompts("Claim turf")) do
	if c:GetAttribute("OwnerUserId") == p2.UserId and (c.Parent.Position - Vector3.new(-10.8, 0, -36)).Magnitude < 15 then homeHidden = false end
end
check(homeHidden, "p1 home stalls are not claimable by p2")
-- p1 の居酒屋の見張りは、よその組の p2 に向かってくる。倒せばお金
local pg = guardsOf(p1)[1]
check(pg ~= nil, "p1's guard is at the izakaya")
if pg then
	local hp2 = p2.Character.Humanoid.Health
	tp(p2, pg:GetPivot().Position + Vector3.new(2.5, -3, 0))
	__run(3)
	check(p2.Character.Humanoid.Health < hp2, "guard attacks the rival family")
	local mb = p2:GetAttribute("Money")
	check(kill(p2, pg, "Fists"), "p2 beats p1's guard")
	__run(0.3)
	check(p2:GetAttribute("Money") - mb >= 150, "guard reward (" .. p2:GetAttribute("Money") - mb .. ")")
	tp(p2, Vector3.new(0, 0, 40))
end
wars[1].Triggered:Fire(p2)
__run(0.1)
check(p2:GetAttribute("TurfClaimed") == 0, "rank-1 p2 cannot declare war on izakaya")

print("== leave")
__removePlayer(p1)
__run(2)
check(workspace.Map:FindFirstChild("HQ_1") == nil, "p1 HQ removed")
check(#prompts("Declare war") == 0, "p1 izakaya held in custody, no war prompt (" .. #prompts("Declare war") .. ")")
__run(30)
check(thugCount() == 0, "guards leave with their family; free shops stay empty (" .. thugCount() .. ")")

print("== summary")
print("fails", fails, "errors", #__errors, "warnings", #__warnings)
