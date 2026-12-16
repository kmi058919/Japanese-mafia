local fails = 0
local function check(c, msg) if c then print("  ok   " .. msg) else fails += 1; print("  FAIL " .. msg) end end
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
local a = __addPlayer("Alice", 777)
__run(3)
check(a:GetAttribute("Money") == 300, "fresh start money")
a:SetAttribute("TurfClaimed", 2); a:SetAttribute("Money", 60000)
Rm.Promote.OnServerInvoke(a)
__run(2)
a.Character:PivotTo(CFrame.new(84, 3, -110))
Rm.Buy.OnServerInvoke(a, "antique", "Pistol")
Rm.Buy.OnServerInvoke(a, "antique", "Ammo10")
for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("ProximityPrompt") and d.ActionText == "Recruit kobun" then d.Triggered:Fire(a) end end
__run(1)
invoke(a, "upgrade", 1, "power")
invoke(a, "rename", 1, "ポチ")
invoke(a, "weapon", 1, "Dosu")
__run(0.5)
local money = a:GetAttribute("Money")
print("  before leave: rank", a:GetAttribute("Rank"), "money", money, "ammo", a:GetAttribute("Ammo"), "hench", a:GetAttribute("Henchmen"))
__removePlayer(a)
__run(2)
print("  stored:", __dsData["MafiaProto_v1"] and __dsData["MafiaProto_v1"]["u777"] ~= nil)
local a2 = __addPlayer("Alice", 777)
__run(4)
check(a2:GetAttribute("Rank") == 2, "rank restored")
check(a2:GetAttribute("Money") == money, "money restored")
check(a2:GetAttribute("OwnsPistol") == true and a2:GetAttribute("Ammo") == 10, "pistol + ammo restored")
check(a2.Backpack:FindFirstChild("Pistol") ~= nil and a2.StarterGear:FindFirstChild("Pistol") ~= nil, "pistol tool granted")
check(a2:GetAttribute("Henchmen") == 1, "henchmen restored")
local hd = game:GetService("HttpService"):JSONDecode(a2:GetAttribute("HenchData") or "[]")
check(hd[1] and hd[1].name == "ポチ" and hd[1].pow == 2 and hd[1].weapon == "Dosu", "kobun name/level/weapon restored")
local n = 0 for _, m in ipairs(workspace.NPCs:GetChildren()) do if m:GetAttribute("OwnerUserId") == 777 then n += 1 end end
check(n == 1, "kobun spawned back (" .. n .. ")")
check(workspace.Map:FindFirstChild("HQ_1"):FindFirstChild("UpperFloors") ~= nil, "HQ level matches rank")
-- failure: load fails -> no save over data
__dsFail = true
local b = __addPlayer("Bob", 888)
__run(12)
check(b:GetAttribute("Money") == 300, "load failure -> fresh but playable")
b:SetAttribute("Money", 1)
__dsFail = false
__removePlayer(b)
__run(1)
check(__dsData["MafiaProto_v1"]["u888"] == nil, "did not overwrite after failed load")
print("fails", fails, "errors", #__errors, "warnings", #__warnings)
for i, e in ipairs(__warnings) do if i < 5 then print(e) end end
for i, e in ipairs(__errors) do if i < 5 then print(e) end end
