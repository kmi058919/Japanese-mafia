local fails = 0
local function check(c, msg) if c then print("  ok   " .. msg) else fails += 1; print("  FAIL " .. msg) end end
local function tp(p, pos) p.Character:PivotTo(CFrame.new(pos + Vector3.new(0, 3, 0))) end
local function prompts(action) local o = {} for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("ProximityPrompt") and d.ActionText == action then table.insert(o, d) end end return o end
__runScript(__S.MafiaServer)
__run(2)
local Rm = game.ReplicatedStorage.MafiaRemotes
local a = __addPlayer("Alice")
__run(3)
-- claim ramen1 and yakitori
for _, target in ipairs({ Vector3.new(10.8, 0, -123), Vector3.new(10.8, 0, -161) }) do
	for _, m in ipairs(workspace.NPCs:GetChildren()) do
		if m.Humanoid.DisplayName == "チンピラ" and (m:GetPivot().Position - target).Magnitude < 10 then m.Humanoid.Health = 0 end
	end
	__run(0.3)
	for _, c in ipairs(prompts("Claim turf")) do if (c.Parent.Position - target).Magnitude < 6 then c.Triggered:Fire(a) end end
end
__run(0.2)
check(a:GetAttribute("TurfClaimed") == 2, "claimed 2")
a:SetAttribute("Rank", 2) -- 見習いは殴り込みの対象外なので兄貴分にする
__equip(a, "Fists")
local seen = {}
local idx = 1
local defendedOne = false
-- イベントは乱数で起きるので、確かめたいものが全部出るまで回す（最大でおよそ1時間分）
for step = 1, 800 do
	if seen["Festival:start:nil"] and seen["ShopRaid:end:defended"] and (seen["ShopRaid:end:lost"] or seen["ShopRaid:end:left"]) then
		break
	end
	__run(5)
	a.Character.Humanoid.Health = 100
	while idx <= #__netlog do
		local e = __netlog[idx]; idx += 1
		if e.remote == "Event" then
			print(string.format("  t=%d %s %s %s", math.floor(e.t), e.args[1], tostring(e.args[2].id), tostring(e.args[2].result or e.args[2].desc)))
			seen[e.args[2].id .. ":" .. e.args[1] .. ":" .. tostring(e.args[2].result)] = true
			if e.args[1] == "start" and e.args[2].id == "ShopRaid" and not defendedOne then
				defendedOne = true
				-- go defend
				__run(17) -- 予告の15秒が過ぎて、集まってきたところを迎え撃つ
				-- 激戦区のまわりのチンピラ（居酒屋など）は先に片付けておく（殴られてよろけると手が出せない）
				for _, m in ipairs(workspace.NPCs:GetChildren()) do
					local mh = m:FindFirstChildOfClass("Humanoid")
					if mh and mh.DisplayName == "チンピラ" then mh.Health = 0 end
				end
				__equip(a, "Fists")
				local killed = 0
				for round = 1, 6 do
					for _, m in ipairs(workspace.NPCs:GetChildren()) do
						local mh = m:FindFirstChildOfClass("Humanoid")
						if mh and mh.Health > 0 and mh.DisplayName:find("殴り込み") then
							for i = 1, 60 do
								if mh.Health <= 0 or not mh.Parent then break end
								tp(a, m:GetPivot().Position + Vector3.new(2.5, -3, 0))
								Rm.Attack.OnServerEvent:Fire(a, "Fists", m)
								__run(0.45)
								a.Character.Humanoid.Health = 100
							end
							if mh.Health <= 0 then killed += 1 end
						end
					end
					__run(1)
				end
				print("  raiders killed", killed)
				tp(a, Vector3.new(-23, 0, -60))
			end
		end
	end
end
for k in pairs(seen) do print("  seen", k) end
check(seen["Festival:start:nil"], "festival happened")
check(seen["ShopRaid:end:defended"], "shop raid defended")
check(seen["ShopRaid:end:lost"] or seen["ShopRaid:end:left"], "an undefended shop raid ended")
print("  turf now", a:GetAttribute("TurfClaimed"), "money", a:GetAttribute("Money"))
print("fails", fails, "errors", #__errors, "warnings", #__warnings)
for i, e in ipairs(__errors) do if i < 5 then print(e) end end
for i, e in ipairs(__warnings) do if i < 5 then print(e) end end
