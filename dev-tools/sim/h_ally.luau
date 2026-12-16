local fails = 0
local function check(c, msg) if c then print("  ok   " .. msg) else fails += 1; print("  FAIL " .. msg) end end
local function tp(p, pos) p.Character:PivotTo(CFrame.new(pos + Vector3.new(0, 3, 0))) end
local function netcount(remote, first, to)
	local n = 0
	for _, e in ipairs(__netlog) do if e.remote == remote and (first == nil or e.args[1] == first) and (to == nil or e.to == to) then n += 1 end end
	return n
end
__runScript(__S.MafiaServer)
__run(2)
local Rm = game.ReplicatedStorage.MafiaRemotes
local a = __addPlayer("Alice")
local b = __addPlayer("Bob")
__run(3)
check(a.Character.Head:FindFirstChild("MafiaTag") ~= nil, "name tag exists")
print("  tag:", a.Character.Head.MafiaTag.Family.Text, a.Character.Head.MafiaTag.PlayerName.Text)
local pp = b.Character.HumanoidRootPart:FindFirstChild("SakazukiPrompt")
check(pp ~= nil and pp:GetAttribute("HideForUserId") == b.UserId, "sakazuki prompt on Bob")
-- Alice offers, Bob declines
tp(a, Vector3.new(0, 0, -100)); tp(b, Vector3.new(3, 0, -100))
pp.Triggered:Fire(a)
__run(0.1)
check(netcount("Sakazuki", "invite", "Bob") == 1, "Bob got invite")
__localPlayer = b
Rm.Sakazuki:FireServer("decline")
__run(0.1)
check((a:GetAttribute("AllyUserId") or 0) == 0, "declined -> no alliance")
-- offer again, accept
pp.Triggered:Fire(a)
__run(0.1)
Rm.Sakazuki:FireServer("accept")
__run(0.1)
check(a:GetAttribute("AllyUserId") == b.UserId and b:GetAttribute("AllyUserId") == a.UserId, "allied")
check(netcount("Sakazuki", "ceremony") == 2, "ceremony to both")
print("  tag title:", a.Character.Head.MafiaTag.Title.Text)
-- no friendly fire（チンピラを片付けてから）
for _, m in ipairs(workspace.NPCs:GetChildren()) do if m.Humanoid.DisplayName == "チンピラ" then m.Humanoid.Health = 0 end end
__run(0.5)
tp(a, Vector3.new(0, 0, -60)); tp(b, Vector3.new(3, 0, -60))
__run(0.1)
__equip(b, "Fists")
local hp = a.Character.Humanoid.Health
__localPlayer = nil
for i = 1, 3 do Rm.Attack.OnServerEvent:Fire(b, "Fists", a.Character) __run(0.5) end
check(a.Character.Humanoid.Health == hp, "no friendly fire")
-- ally turf protection: Alice claims ramen
local function prompts(action) local o = {} for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("ProximityPrompt") and d.ActionText == action then table.insert(o, d) end end return o end
for _, m in ipairs(workspace.NPCs:GetChildren()) do
	if m.Humanoid.DisplayName == "チンピラ" and (m:GetPivot().Position - Vector3.new(10.8, 0, -123)).Magnitude < 10 then m.Humanoid.Health = 0 end
end
__run(0.5)
local claim
for _, c in ipairs(prompts("Claim turf")) do if (c.Parent.Position - Vector3.new(10.8, 0, -123)).Magnitude < 6 then claim = c end end
claim.Triggered:Fire(a)
__run(0.1)
check(a:GetAttribute("TurfClaimed") == 1, "Alice claimed ramen")
check(claim:GetAttribute("HideForAllyOf") == a.UserId, "prompt hidden for ally")
claim.Triggered:Fire(b)
__run(0.1)
check(b:GetAttribute("TurfClaimed") == 0, "Bob can't take ally turf")
-- joint vault job
for _, m in ipairs(workspace.NPCs:GetChildren()) do if m.Humanoid.DisplayName == "黒鉄組 組員" then m.Humanoid.Health = 0 end end
__run(0.5)
local crack = prompts("Crack safe")[1]
tp(a, crack.Parent.Position + Vector3.new(-3, 0, 0)); tp(b, crack.Parent.Position + Vector3.new(-6, 0, 0))
crack.Triggered:Fire(a)
__run(0.1)
check(a:GetAttribute("CarryLoot") == math.floor(4000 * 1.3), "joint bonus loot (" .. tostring(a:GetAttribute("CarryLoot")) .. ")")
local mb = b:GetAttribute("Money")
local stash
for _, st in ipairs(prompts("Stash loot")) do if st:GetAttribute("OwnerUserId") == a.UserId then stash = st end end
stash.Triggered:Fire(a)
__run(0.1)
check(b:GetAttribute("Money") - mb == math.floor(5200 * 0.3), "ally share (" .. (b:GetAttribute("Money") - mb) .. ")")
check(b:GetAttribute("RaidsDone") == 1, "ally gets raid credit")
-- betrayal
__localPlayer = b
Rm.Sakazuki:FireServer("break")
__run(0.1)
check((a:GetAttribute("AllyUserId") or 0) == 0 and (b:GetAttribute("AllyUserId") or 0) == 0, "alliance broken")
check(b:GetAttribute("TraitorUntil") > workspace:GetServerTimeNow(), "Bob is a traitor")
check(b.Character.Head.MafiaTag.Title.Text == "裏切り者", "traitor title on tag")
check(netcount("Sakazuki", "betrayed", "Alice") == 1, "Alice got betrayed cutscene")
-- Bob can't re-ally right away
local pa = a.Character.HumanoidRootPart.SakazukiPrompt
pa.Triggered:Fire(b)
__run(0.1)
check(netcount("Sakazuki", "invite", "Alice") == 0, "traitor cooldown")
-- pvp again after break
tp(a, Vector3.new(0, 0, -100)); tp(b, Vector3.new(2, 0, -100))
__localPlayer = nil
local hp2 = a.Character.Humanoid.Health
Rm.Attack.OnServerEvent:Fire(b, "Fists", a.Character)
__run(0.5)
check(a.Character.Humanoid.Health < hp2, "can fight after betrayal")
-- ally leaves
__run(200)
a.Character.HumanoidRootPart.SakazukiPrompt.Triggered:Fire(b)
__run(0.1)
__localPlayer = a
Rm.Sakazuki:FireServer("accept")
__run(0.1)
check(a:GetAttribute("AllyUserId") == b.UserId, "re-allied after cooldown")
__removePlayer(b)
__run(0.5)
check((a:GetAttribute("AllyUserId") or 0) == 0, "ally cleared when brother leaves")
print("fails", fails, "errors", #__errors, "warnings", #__warnings)
for i, e in ipairs(__errors) do if i < 5 then print(e) end end
