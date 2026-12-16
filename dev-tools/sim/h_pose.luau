-- 動きの確認用：いろいろな瞬間の関節の角度を書き出す（dev-tools/render/pose.py で絵にする）
__runScript(__S.MafiaServer)
__run(2)
local p1 = __addPlayer("Alice")
__localPlayer = p1
__run(1)
__runScript(__S.MafiaClient)
__run(2)
local Rm = game.ReplicatedStorage.MafiaRemotes
local DT = 1 / 240
local function snap(label)
	local out = {}
	for _, d in ipairs(p1.Character:GetDescendants()) do
		if d:IsA("Motor6D") then
			table.insert(out, d.Name .. "=" .. table.concat({ d.Transform:GetComponents() }, ","))
		end
	end
	print("POSE " .. label .. " " .. table.concat(out, " "))
end
local function swingAndSample(tool, times, prefix)
	sig(tool, "Activated"):Fire()
	local t = 0
	for _, s in ipairs(times) do
		__run(s[1] - t, DT)
		t = s[1]
		snap(prefix .. s[2])
	end
	__run(0.46 - t, DT)
end
p1:SetAttribute("Rank", 3)
p1:SetAttribute("Money", 200000)
-- 素手
p1.Character:PivotTo(CFrame.new(0, 3, 30))
local fists = __equip(p1, "Fists")
__run(0.5)
snap("fists_relaxed")
swingAndSample(fists, { { 0.07, "1_windup" }, { 0.13, "2_impact" }, { 0.27, "3_follow" } }, "jab_")
swingAndSample(fists, { { 0.07, "1_windup" }, { 0.13, "2_impact" }, { 0.27, "3_follow" } }, "hook_")
swingAndSample(fists, { { 0.105, "1_windup" }, { 0.195, "2_impact" }, { 0.4, "3_follow" } }, "kick_")
__run(1.0, DT)
snap("fists_stance")
-- 日本刀
p1.Character:PivotTo(CFrame.new(84, 3, -110))
__run(0.2)
print("buy", Rm.Buy.OnServerInvoke(p1, "antique", "Katana"))
p1.Character:PivotTo(CFrame.new(0, 3, 30))
__run(1.5)
local kat = __equip(p1, "Katana")
__run(2)
snap("katana_relaxed")
swingAndSample(kat, { { 0.09, "1_windup" }, { 0.16, "2_impact" }, { 0.34, "3_follow" } }, "kesa_")
__run(0.2)
swingAndSample(kat, { { 0.09, "1_windup" }, { 0.16, "2_impact" }, { 0.34, "3_follow" } }, "kaeshi_")
__run(0.2)
swingAndSample(kat, { { 0.11, "1_windup" }, { 0.2, "2_impact" }, { 0.42, "3_follow" } }, "kara_")
__run(1.0, DT)
snap("katana_stance")
Rm.Parry.OnServerEvent:Fire(p1)
__run(0.15, DT)
snap("katana_parry")
__run(2)
-- 殴られて倒れる
p1.Character:SetAttribute("HitDir", Vector3.new(0, 0, 1))
p1.Character:SetAttribute("HitHeavy", true)
p1.Character:SetAttribute("HitAt", workspace:GetServerTimeNow())
__run(0.5, DT)
snap("knockdown")
__run(3)
print("errors", #__errors)
for i, e in ipairs(__errors) do if i <= 5 then print(e) end end
