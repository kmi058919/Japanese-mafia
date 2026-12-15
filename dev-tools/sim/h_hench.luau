local fails = 0
local function check(c, msg) if c then print("  ok   " .. msg) else fails += 1; print("  FAIL " .. msg) end end
local function tp(p, pos) p.Character:PivotTo(CFrame.new(pos + Vector3.new(0, 3, 0))) end
local function prompts(action) local o = {} for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("ProximityPrompt") and d.ActionText == action then table.insert(o, d) end end return o end
local function hench(p) local o = {} for _, m in ipairs(workspace.NPCs:GetChildren()) do if m:GetAttribute("OwnerUserId") == p.UserId and m.Humanoid.Health > 0 then table.insert(o, m) end end return o end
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
-- fights thugs near owner
local th
for _, m in ipairs(workspace.NPCs:GetChildren()) do if m.Humanoid.DisplayName == "チンピラ" and m.Humanoid.Health > 0 then th = m end end
print("  thug at", th:GetPivot().Position)
tp(a, th:GetPivot().Position + Vector3.new(5, -3, 0))
local hp0 = th.Humanoid.Health
for i = 1, 40 do __run(0.5) a.Character.Humanoid.Health = 100 if th.Humanoid.Health <= 0 then break end end
check(th.Humanoid.Health < hp0, "kobun hurts thug (" .. hp0 .. "->" .. th.Humanoid.Health .. ")")
-- pvp: Bob can hit Alice's kobun in the street, Alice's kobun defends
__equip(b, "Fists")
tp(a, Vector3.new(0, 0, -60)); __run(4)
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
-- owner leaves -> kobun removed
__removePlayer(a)
__run(1)
check(#hench(a) == 0, "kobun removed when owner leaves")
print("fails", fails, "errors", #__errors, "warnings", #__warnings)
for i, e in ipairs(__errors) do if i < 5 then print(e) end end
for i, e in ipairs(__warnings) do if i < 5 then print(e) end end
