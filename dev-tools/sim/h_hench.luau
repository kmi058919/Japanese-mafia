local fails = 0
local function check(c, msg) if c then print("  ok   " .. msg) else fails += 1; print("  FAIL " .. msg) end end
local function tp(p, pos) p.Character:PivotTo(CFrame.new(pos + Vector3.new(0, 3, 0))) end
local function prompts(action) local o = {} for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("ProximityPrompt") and d.ActionText == action then table.insert(o, d) end end return o end
local function hench(p) local o = {} for _, m in ipairs(workspace.NPCs:GetChildren()) do if m:GetAttribute("OwnerUserId") == p.UserId and m.Humanoid.Health > 0 then table.insert(o, m) end end return o end
local function invoke(...)
	local args = table.pack(...)
	local res
	task.spawn(function()
		res = table.pack(game.ReplicatedStorage.MafiaRemotes.Hench.OnServerInvoke(table.unpack(args, 1, args.n)))
	end)
	local n = 0
	while not res and n < 200 do __run(0.05) n += 1 end
	return table.unpack(res or {}, 1, res and res.n or 0)
end
__runScript(__S.MafiaServer)
__run(2)
local Rm = game.ReplicatedStorage.MafiaRemotes
local a = __addPlayer("Alice")
local b = __addPlayer("Bob")
__run(3)
check(#prompts("Recruit kobun") == 0, "no recruit at rank 1 (no boss yet)")
a:SetAttribute("Rank", 2)
-- force HQ rebuild via promote path: easiest is to call Promote with trial met
a:SetAttribute("Rank", 1); a:SetAttribute("TurfClaimed", 2); a:SetAttribute("Money", 50000)
local ok = Rm.Promote.OnServerInvoke(a)
__run(3)
check(ok and a:GetAttribute("Rank") == 2, "Alice is Aniki")
local rp = prompts("Recruit kobun")
check(#rp == 1 and rp[1]:GetAttribute("OwnerUserId") == a.UserId, "recruit prompt at boss")
rp[1].Triggered:Fire(a)
__run(2)
check(#hench(a) == 1, "1 kobun spawned")
check(a:GetAttribute("Money") == 50000 - 5000 - 2500, "paid for kobun")
rp[1].Triggered:Fire(a)
__run(1)
check(#hench(a) == 1, "max 1 kobun at Aniki")
-- follow
tp(a, Vector3.new(0, 0, -100))
__run(6)
local h1 = hench(a)[1]
print("  kobun dist to owner", (h1:GetPivot().Position - a.Character:GetPivot().Position).Magnitude)
check((h1:GetPivot().Position - a.Character:GetPivot().Position).Magnitude < 9, "kobun follows")
-- fights thugs near owner（チンピラは縄張りにした店の見張りだけ。Bob が屋台ラーメンを取る）
local central
for _, c in ipairs(prompts("Claim turf")) do
	if c:GetAttribute("OwnerUserId") == nil and (not central or (c.Parent.Position - Vector3.new(12, 0, -123)).Magnitude < (central.Parent.Position - Vector3.new(12, 0, -123)).Magnitude) then central = c end
end
central.Triggered:Fire(b)
__run(6)
local th
for _, m in ipairs(workspace.NPCs:GetChildren()) do
	if m:GetAttribute("GuardFor") == b.UserId and m.Humanoid.Health > 0 then th = m end
end
check(th ~= nil, "Bob's shop has a guard")
print("  thug at", th:GetPivot().Position)
tp(a, th:GetPivot().Position + Vector3.new(5, -3, 0))
local hp0 = th.Humanoid.Health
for i = 1, 40 do __run(0.5) a.Character.Humanoid.Health = 100 if th.Humanoid.Health <= 0 then break end end
check(th.Humanoid.Health < hp0, "kobun hurts thug (" .. hp0 .. "->" .. th.Humanoid.Health .. ")")
-- 自分の店の見張りとは喧嘩しない（Alice が焼き鳥を取って、見張りのそばに立つ）
local yk
for _, c in ipairs(prompts("Claim turf")) do
	if c:GetAttribute("OwnerUserId") == nil and (not yk or (c.Parent.Position - Vector3.new(12, 0, -161)).Magnitude < (yk.Parent.Position - Vector3.new(12, 0, -161)).Magnitude) then yk = c end
end
yk.Triggered:Fire(a)
__run(6)
local mine
for _, m in ipairs(workspace.NPCs:GetChildren()) do
	if m:GetAttribute("GuardFor") == a.UserId and m.Humanoid.Health > 0 then mine = m end
end
check(mine ~= nil, "Alice's shop has a guard")
if mine then
	tp(a, mine:GetPivot().Position + Vector3.new(3, -3, 0))

	local gh = mine.Humanoid.Health
	for i = 1, 16 do __run(0.5) a.Character.Humanoid.Health = 100 end
	check(mine.Humanoid.Health == gh, "kobun leaves its own guard alone (" .. gh .. "->" .. mine.Humanoid.Health .. ")")
end
-- pvp: Bob can hit Alice's kobun in the street, Alice's kobun defends
__equip(b, "Fists")
tp(a, Vector3.new(0, 0, -76)); __run(6) -- 屋台のチンピラが届かない所
h1 = hench(a)[1]
tp(b, h1:GetPivot().Position + Vector3.new(2, -3, 0))
local hh = h1.Humanoid.Health
Rm.Attack.OnServerEvent:Fire(b, "Fists", h1)
__run(0.3)
check(h1.Humanoid.Health < hh, "Bob can hit Alice's kobun")
local bhp = b.Character.Humanoid.Health
for i = 1, 10 do __run(0.3) end
check(b.Character.Humanoid.Health < bhp, "kobun fights back against Bob")
-- ally: no hitting
b:SetAttribute("AllyUserId", a.UserId); a:SetAttribute("AllyUserId", b.UserId)
hh = h1.Humanoid.Health
__run(1.2)
Rm.Attack.OnServerEvent:Fire(b, "Fists", h1)
__run(0.3)
check(h1.Humanoid.Health == hh, "ally can't hit kobun")
b:SetAttribute("AllyUserId", 0); a:SetAttribute("AllyUserId", 0)
-- kobun dies, respawns at office
h1.Humanoid.Health = 0
__run(1)
check(#hench(a) == 0, "kobun down")
__run(32)
check(#hench(a) == 1, "kobun back after 30s")
-- 育てる：体力・腕っぷし・武器・名前
local Rm2 = game.ReplicatedStorage.MafiaRemotes
local h2 = hench(a)[1]
a:SetAttribute("Money", 100000)
local m0 = a:GetAttribute("Money")
local okU, msgU = invoke(a, "upgrade", 1, "hp")
check(okU and a:GetAttribute("Money") == m0 - 1500, "hp upgrade paid " .. tostring(msgU))
check(h2.Humanoid.MaxHealth == 120, "kobun HP grows live (" .. h2.Humanoid.MaxHealth .. ")")
invoke(a, "upgrade", 1, "power")
invoke(a, "upgrade", 1, "power")
local okW, msgW = invoke(a, "weapon", 1, "Bat")
check(okW, "bought bat " .. tostring(msgW))
check(h2:FindFirstChild("HeldProp") ~= nil, "kobun holds the bat")
local okK = invoke(a, "weapon", 1, "Katana")
check(not okK, "katana needs a higher rank")
local okR, msgR = invoke(a, "rename", 1, "  鉄男 ")
check(okR and string.find(h2.Humanoid.DisplayName, "鉄男", 1, true) ~= nil, "renamed " .. tostring(msgR) .. " / " .. h2.Humanoid.DisplayName)
local okB = invoke(a, "rename", 1, "badword")
check(not okB and string.find(h2.Humanoid.DisplayName, "鉄男", 1, true) ~= nil, "filtered name rejected")
check(not invoke(a, "rename", 1, string.rep("あ", 13)), "too long rejected")
check(not invoke(a, "upgrade", 2, "hp"), "no kobun in slot 2")
check(not invoke(a, "upgrade", 1, "luck"), "bad stat rejected")
for _ = 1, 6 do invoke(a, "upgrade", 1, "hp") end
local data = game:GetService("HttpService"):JSONDecode(a:GetAttribute("HenchData"))
check(data[1].hp == 5 and data[1].pow == 3 and data[1].weapon == "Bat" and data[1].name == "鉄男", "data published to client")
check(h2.Humanoid.MaxHealth == 240, "max HP " .. h2.Humanoid.MaxHealth)
-- 見た目の格が上がる（合計8でスーツ）
local suitLook = false
for _, d in ipairs(h2:GetDescendants()) do if d.Name == "LookGui" then suitLook = true end end
check(suitLook, "kobun redressed")
-- owner leaves -> kobun removed
__removePlayer(a)
__run(1)
check(#hench(a) == 0, "kobun removed when owner leaves")
print("fails", fails, "errors", #__errors, "warnings", #__warnings)
for i, e in ipairs(__errors) do if i < 5 then print(e) end end
for i, e in ipairs(__warnings) do if i < 5 then print(e) end end
