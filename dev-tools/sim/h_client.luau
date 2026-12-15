__runScript(__S.MafiaServer)
__run(2)
local p1 = __addPlayer("Alice")
__localPlayer = p1
__run(1)
__runScript(__S.MafiaClient)
__run(3)
local pg = p1.PlayerGui
local function count(root, cls) local n=0 for _,d in ipairs(root:GetDescendants()) do if d:IsA(cls) then n+=1 end end return n end
print("gui count", #pg:GetChildren(), "labels", count(pg, "TextLabel"), "buttons", count(pg, "TextButton"))
local function findText(pat)
	for _, d in ipairs(pg:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible and string.find(d.Text, pat, 1, true) then return d end
	end
end
print("money label", findText("¥") and findText("¥").Text)
print("guide", findText("HOW TO RISE") ~= nil)
-- money popup
p1:SetAttribute("Money", 5000)
__run(1)
-- toast
local Rm = game.ReplicatedStorage.MafiaRemotes
Rm.Toast:FireClient(p1, "Test toast", "good")
__run(0.5)
print("toast shown", findText("Test toast") ~= nil)
-- raid banner
Rm.Raid:FireClient(p1, "warning", 12)
__run(1)
Rm.Raid:FireClient(p1, "started")
__run(1)
Rm.Raid:FireClient(p1, "ended", "defended")
__run(1)
-- dialog
local talk
for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("ProximityPrompt") and d.ActionText == "Talk" then talk = d end end
talk.Triggered:Fire(p1)
__run(1)
print("dialog visible", findText("Tribute") ~= nil or findText("TRIBUTE") ~= nil)
-- click promote button
for _, d in ipairs(pg:GetDescendants()) do
	if d:IsA("TextButton") and d.Visible and string.find(string.upper(d.Text), "PROMOT") then print("click", d.Text) sig(d, "Activated"):Fire() end
end
__run(2)
-- shop
p1.Character:PivotTo(CFrame.new(84, 3, -110))
for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("ProximityPrompt") and d.ActionText == "Browse" and (d.Parent:IsA("BasePart") and (d.Parent.Position - Vector3.new(84,0,-110)).Magnitude < 20 or true) then d.Triggered:Fire(p1) break end end
__run(1)
local bought = 0
for _, d in ipairs(pg:GetDescendants()) do
	if d:IsA("TextButton") and d.Visible and string.find(d.Text, "¥500", 1, true) then sig(d, "Activated"):Fire(); bought += 1 end
end
__run(1)
print("buy buttons", bought, "money", p1:GetAttribute("Money"), "bokuto", p1:GetAttribute("OwnsBokuto"))
-- FX
local ch = p1.Character
local fx = {
	{"hit", {pos = ch.HumanoidRootPart.Position, heavy = true, amount = 12}},
	{"shot", {from = ch.HumanoidRootPart.Position, to = Vector3.new(0,3,-100), hit = true, userId = p1.UserId}},
	{"puff", {pos = Vector3.new(0,3,-100)}},
	{"claim", {pos = Vector3.new(13,0,-30), color = Color3.new(1,0,0)}},
	{"ko", {pos = Vector3.new(13,3,-30), amount = 150, userId = p1.UserId}},
	{"cash", {pos = Vector3.new(13,3,-30), amount = 150}},
	{"reload", {time = 1.4}},
	{"draw", {userId = p1.UserId}},
	{"shotCancel", {userId = p1.UserId}},
	{"poof", {pos = Vector3.new(0,3,-100)}},
	{"alarm", {pos = Vector3.new(0,3,-100)}},
}
for _, f in ipairs(fx) do Rm.FX:FireClient(p1, f[1], f[2]) __run(0.3) end
Rm.Knockback:FireClient(p1, Vector3.new(20, 5, 0), 0.4)
__run(1)
Rm.Promoted:FireClient(p1, 2)
__run(6)
-- sakazuki UI
local info = { userId = 99, name = "Bob", family = "辰巳組", color = Color3.new(1, 0.8, 0.2) }
Rm.Sakazuki:FireClient(p1, "invite", { from = info, time = 15 })
__run(0.5)
print("invite visible", findText("offers the sakazuki") ~= nil)
for _, d in ipairs(pg:GetDescendants()) do if d:IsA("TextButton") and d.Text == "DECLINE" and d.Visible then sig(d, "Activated"):Fire() end end
__run(0.2)
print("invite closed", (function() local n=0 for _,e in ipairs(__netlog) do if e.remote=="Sakazuki" and e.to=="server" then n+=1 end end return n end)())
Rm.Sakazuki:FireClient(p1, "ceremony", { a = info, b = info })
__run(1)
print("ceremony kanji", findText("兄弟の盃") ~= nil)
__run(3)
Rm.Sakazuki:FireClient(p1, "betrayed", { by = info })
__run(4)
Rm.Sakazuki:FireClient(p1, "invite", { from = info, time = 2 })
__run(3)
-- tools: equip fists and activate
local t = __equip(p1, "Fists")
for i = 1, 4 do sig(t, "Activated"):Fire() __run(0.45) end
-- dash
if __cas.MafiaDash then __cas.MafiaDash("MafiaDash", Enum.UserInputState.Begin, nil) end
__run(1)
-- death on client
p1.Character.Humanoid.Health = 0
__run(6)
print("netlog Attack", (function() local n=0 for _,e in ipairs(__netlog) do if e.remote=="Attack" then n+=1 end end return n end)())
print("errors", #__errors, "warnings", #__warnings)
for i, e in ipairs(__errors) do if i <= 10 then print(e) end end
for i, e in ipairs(__warnings) do if i <= 10 then print(e) end end
