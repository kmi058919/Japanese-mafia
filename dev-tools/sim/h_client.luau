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
-- ===== camera & motion =====
local function chk(ok, msg) print((ok and "ok   " or "FAIL ") .. msg) end
local function joint(name)
	for _, d in ipairs(p1.Character:GetDescendants()) do
		if d:IsA("Motor6D") and d.Name == name then return d end
	end
end
local ID = CFrame.new()
local cam = workspace.CurrentCamera
-- dash widens the view for a moment
__equip(p1, "Bokuto")
__run(3)
chk(__cas.MafiaDash ~= nil, "dash bound with bokuto")
__cas.MafiaDash("MafiaDash", Enum.UserInputState.Begin, nil)
__run(0.05)
chk(cam.FieldOfView > 74, "dash widens view " .. tostring(cam.FieldOfView))
__run(2)
-- sprint (keyboard: hold)
chk(__cas.MafiaSprint ~= nil, "sprint bound")
__cas.MafiaSprint("MafiaSprint", Enum.UserInputState.Begin, { UserInputType = Enum.UserInputType.Keyboard })
__run(0.2)
chk(p1.Character.Humanoid.WalkSpeed == 25 and p1.Character:GetAttribute("Sprinting") == true, "sprint speeds up " .. tostring(p1.Character.Humanoid.WalkSpeed))
__cas.MafiaSprint("MafiaSprint", Enum.UserInputState.End, { UserInputType = Enum.UserInputType.Keyboard })
__run(0.2)
chk(p1.Character.Humanoid.WalkSpeed == 16, "sprint released")
-- touch toggles
__cas.MafiaSprint("MafiaSprint", Enum.UserInputState.Begin, { UserInputType = Enum.UserInputType.Touch })
__run(0.2)
chk(p1.Character.Humanoid.WalkSpeed == 25, "touch toggles sprint on")
p1:SetAttribute("CarryLoot", 0)
Rm.Sprint.OnServerEvent:Fire(p1, "bad")
__run(0.1)
__cas.MafiaSprint("MafiaSprint", Enum.UserInputState.Begin, { UserInputType = Enum.UserInputType.Touch })
__run(0.2)
chk(p1.Character.Humanoid.WalkSpeed == 16, "touch toggles sprint off")
-- swing poses the arms, then they go back to the animation
local t2 = __equip(p1, "Fists")
__run(1.2)
sig(t2, "Activated"):Fire()
__run(0.1)
local ls = joint("LeftShoulder")
chk(ls ~= nil and ls.Transform ~= ID, "jab moves the left arm")
chk(p1.Character:GetAttribute("SwingAt") ~= nil, "server marks swing")
-- 連打：左 → 右 → 左 → 右（当たる瞬間に、殴る側の腕がまっすぐ前に出ている）
local function fwd(name)
	return joint(name).Transform:VectorToWorldSpace(Vector3.new(0, -1, 0)).Z
end
local seq = {}
for i = 1, 4 do
	if i > 1 then
		__run(0.3)
		sig(t2, "Activated"):Fire()
	end
	__run(0.12)
	table.insert(seq, fwd("LeftShoulder") < fwd("RightShoulder") and "L" or "R")
end
chk(table.concat(seq) == "LRLR", "mashing alternates left and right " .. table.concat(seq))
__run(8)
chk(ls.Transform == ID, "arm returns to animation after combat")
-- heavy hit knocks down and gets up
p1.Character:SetAttribute("HitDir", Vector3.new(0, 0, 1))
p1.Character:SetAttribute("HitHeavy", true)
p1.Character:SetAttribute("HitAt", workspace:GetServerTimeNow())
__run(0.4)
local rootJ = joint("Root")
chk(rootJ.Transform ~= ID and rootJ.Transform.Position.Y < -1, "knocked down " .. tostring(rootJ.Transform.Position))
__run(2)
chk(rootJ.Transform.Position.Y > -0.3, "got back up (fist stance crouch only) " .. tostring(rootJ.Transform.Position))
-- NPC wind-up uses the same motion
local npc
for _, m in ipairs(game:GetService("CollectionService"):GetTagged("MafiaNPC")) do
	if m:FindFirstChild("HumanoidRootPart") and (m.HumanoidRootPart.Position - p1.Character.HumanoidRootPart.Position).Magnitude < 150 then npc = m break end
end
if npc then
	local nj
	for _, d in ipairs(npc:GetDescendants()) do if d:IsA("Motor6D") and d.Name == "RightShoulder" then nj = d end end
	npc:SetAttribute("SwingN", 2)
	npc:SetAttribute("AttackAt", workspace:GetServerTimeNow() + 0.3)
	__run(0.2)
	chk(nj.Transform ~= ID, "npc winds up")
else
	print("no npc near (skipped)")
end
-- 画面に見えている文字か（親のフレームが閉じていたら見えない）
local function shown(pat)
	for _, d in ipairs(pg:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and string.find(d.Text, pat, 1, true) then
			local v, x = true, d
			while x and x ~= pg do
				if (x:IsA("GuiObject") and not x.Visible) or (x:IsA("ScreenGui") and not x.Enabled) then v = false end
				x = x.Parent
			end
			if v then return d end
		end
	end
end
-- 骨董屋：カウンターと店主のどちらでも同じ6品。話しかけた所から離れると閉じる
local shopPrompts = {}
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("ProximityPrompt") and d.ActionText == "Browse" then table.insert(shopPrompts, d) end
end
chk(#shopPrompts == 2, "two shop prompts at the antique shop (" .. #shopPrompts .. ")")
for i, pp in ipairs(shopPrompts) do
	p1.Character:PivotTo(CFrame.new(pp.Parent.Position + Vector3.new(-3, 0, 0)))
	__run(0.2)
	pp.Triggered:Fire(p1)
	__run(0.3)
	chk(shown("リボルバー") ~= nil and shown("日本刀") ~= nil, "prompt " .. i .. " shows the full lineup (blades and guns)")
	p1.Character:PivotTo(CFrame.new(pp.Parent.Position + Vector3.new(-25, 0, 0)))
	__run(0.2)
	chk(shown("日本刀") == nil, "shop closes when walking away")
end
talk.Triggered:Fire(p1)
__run(0.5)
chk(shown("LEAVE") ~= nil, "dialog open")
p1.Character:PivotTo(p1.Character:GetPivot() * CFrame.new(0, 0, 30))
__run(0.2)
chk(shown("LEAVE") == nil, "dialog closes when walking away")
-- R6 の体と新しい関節方式（AnimationConstraint）でも、パンチで腕が前に出る
local function bareRig(r6)
	local m = Instance.new("Model")
	m.Name = r6 and "R6Test" or "ACTest"
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 2, 1)
	hrp.CFrame = p1.Character.HumanoidRootPart.CFrame * CFrame.new(4, 0, 0)
	hrp.Parent = m
	local torso = Instance.new("Part")
	torso.Name = r6 and "Torso" or "UpperTorso"
	torso.Parent = m
	Instance.new("Humanoid").Parent = m
	local joints = {}
	local function j(name, c0)
		local k
		if r6 then
			k = Instance.new("Motor6D")
			k.C0 = c0
			k.C1 = c0
		else
			k = Instance.new("AnimationConstraint")
			local a0 = Instance.new("Attachment")
			a0.CFrame = c0
			a0.Parent = torso
			k.Attachment0 = a0
		end
		k.Name = name
		k.Transform = CFrame.new() -- (mock has no default)
		k.Parent = torso
		joints[name] = k
	end
	if r6 then
		j("Right Shoulder", CFrame.new(1, 0.5, 0) * CFrame.Angles(0, math.pi / 2, 0))
		j("Left Shoulder", CFrame.new(-1, 0.5, 0) * CFrame.Angles(0, -math.pi / 2, 0))
		j("RootJoint", CFrame.Angles(-math.pi / 2, 0, math.pi))
	else
		j("RightShoulder", CFrame.new(1, 0.5, 0))
		j("LeftShoulder", CFrame.new(-1, 0.5, 0))
		j("Waist", CFrame.new(0, -0.5, 0))
	end
	m.Parent = workspace
	game:GetService("CollectionService"):AddTag(m, "MafiaNPC")
	return m, joints
end
for _, r6 in ipairs({ true, false }) do
	local m, js = bareRig(r6)
	__run(0.1)
	m:SetAttribute("SwingN", 1) -- 左ジャブ
	m:SetAttribute("AttackAt", workspace:GetServerTimeNow() + 0.3)
	__run(0.32)
	local ls = js[r6 and "Left Shoulder" or "LeftShoulder"]
	local rot = r6 and ls.C0.Rotation or ls.Attachment0.CFrame.Rotation
	-- 胴から見た腕の向き（下向きの腕が、前 = -Z へ出ているか）
	local hand = (rot * ls.Transform * rot:Inverse()):VectorToWorldSpace(Vector3.new(0, -1, 0))
	chk(hand.Z < -0.6, (r6 and "R6" or "AnimationConstraint") .. " jab throws the left arm forward " .. tostring(hand))
	m:Destroy()
end
-- gun: aim, recoil, shoulder view
p1:SetAttribute("Money", (p1:GetAttribute("Money") or 0) + 60000)
p1.Character:PivotTo(CFrame.new(84, 3, -110))
__run(0.2)
p1:SetAttribute("Rank", 5)
local okR, msgR = Rm.Buy.OnServerInvoke(p1, "antique", "Revolver")
chk(okR, "bought revolver " .. tostring(msgR))
__run(0.2)
p1.Character:PivotTo(CFrame.new(0, 3, -160))
local rv = __equip(p1, "Revolver")
__run(0.5)
sig(rv, "Activated"):Fire()
__run(0.5)
local rs = joint("RightShoulder")
chk(p1.Character:GetAttribute("ShotAt") ~= nil and rs.Transform ~= ID, "revolver aim pose")
chk(joint("LeftShoulder").Transform ~= ID, "revolver is two-handed")
Rm.Reload.OnServerEvent:Fire(p1)
__run(0.3)
-- shake toggle
local sb
for _, d in ipairs(pg:GetDescendants()) do if d:IsA("TextButton") and d.Name == "ShakeToggle" then sb = d end end
chk(sb ~= nil, "shake toggle exists")
sig(sb, "Activated"):Fire()
chk(sb.Text == "CAMERA SHAKE: LOW", "shake toggle low")
sig(sb, "Activated"):Fire()
-- parry slow look
Rm.FX:FireClient(p1, "parry", { pos = p1.Character.HumanoidRootPart.Position, to = p1.UserId, by = 0 })
__run(0.15)
local grade = game:GetService("Lighting"):FindFirstChild("MafiaCombatGrade")
chk(grade and grade.Saturation < -0.2, "parry drains color " .. tostring(grade and grade.Saturation))
__run(1.5)
chk(grade.Saturation > -0.05, "color comes back")
-- hurt edges
Rm.FX:FireClient(p1, "hit", { pos = p1.Character.HumanoidRootPart.Position, dmg = 20, kind = "npc", by = 0, to = p1.UserId })
__run(0.05)
local edge
for _, d in ipairs(pg:GetDescendants()) do if d.Name == "HurtEdge" then edge = d end end
chk(edge and edge.BackgroundTransparency < 0.9, "screen edge goes red")
__run(3)
-- henchman panel
p1:SetAttribute("HenchData", game:GetService("HttpService"):JSONEncode({ { name = "テツ", hp = 2, pow = 1, weapon = "Bat", seed = 3 } }))
p1:SetAttribute("Henchmen", 1)
__run(0.2)
local hb
for _, d in ipairs(pg:GetDescendants()) do if d.Name == "HenchButton" then hb = d end end
chk(hb and hb.Visible and hb.Text == "HENCHMEN (1)", "henchmen button shows")
sig(hb, "Activated"):Fire()
__run(0.2)
local cards, upw = 0, nil
for _, d in ipairs(pg:GetDescendants()) do
	if d.Name == "HenchCard" then cards += 1 end
	if d.Name == "UpWeapon" then upw = d end
end
chk(cards == 1, "one henchman card")
chk(upw and string.find(upw.Text, "Dosu", 1, true) ~= nil, "next weapon offered: " .. tostring(upw and upw.Text))
chk(findText("テツ") ~= nil, "name shown")
-- job panel and turf board
local function findNamed(n) for _, d in ipairs(pg:GetDescendants()) do if d.Name == n then return d end end end
p1:SetAttribute("JobTitle", "Courier 運び屋")
p1:SetAttribute("JobStep", "Pick up the package")
p1:SetAttribute("JobTarget", Vector3.new(10, 0.5, -94))
p1:SetAttribute("JobEndsAt", workspace:GetServerTimeNow() + 90)
__run(0.3)
chk(findNamed("JobPanel") and findNamed("JobPanel").Visible, "job panel shows")
chk(findNamed("JobStep") and findNamed("JobStep").Text == "Pick up the package", "job step text")
local mk = workspace.Terrain:FindFirstChild("JobMarker")
chk(mk and (mk.WorldPosition - Vector3.new(10, 7.5, -94)).Magnitude < 0.01, "job marker placed")
p1:SetAttribute("JobTitle", nil)
p1:SetAttribute("JobTarget", nil)
__run(0.3)
chk(not findNamed("JobPanel").Visible, "job panel hides")
game.ReplicatedStorage.MafiaRemotes:SetAttribute("TurfBoard", '[{"uid":1,"kanji":"桜井組","name":"Alice","pts":12,"shops":2,"c":[215,45,55]}]')
__run(0.3)
chk(findNamed("TurfRow1") and findNamed("TurfRow1").Visible and string.find(findNamed("TurfRow1").Text, "Alice", 1, true) ~= nil, "turf board row")
chk(not findNamed("TurfRow2").Visible, "only one row")
chk(string.find(findNamed("TurfHead").Text, "TURF ROUND", 1, true) ~= nil, "round timer header")
-- 音と BGM
do
	local Config = require(game.ReplicatedStorage.MafiaConfig)
	local SS = game:GetService("SoundService")
	local function bgm(n) return SS:FindFirstChild("BGM_" .. n) end
	local function near(a, b) return a ~= nil and math.abs(a - b) < 1e-6 end
	chk(bgm("bgm_city") == nil, "no BGM while its id is 0")
	local id0, p0, real0 = Config.SoundFor("pistol")
	chk(id0 == "rbxasset://sounds/Rocket shot.wav" and p0 == 1.6 and not real0, "pistol falls back to the built-in sound")
	local missing = {}
	for k in pairs(Config.AudioIds) do
		if k:sub(1, 4) ~= "bgm_" and k ~= "sfx_sheet" and not Config.SoundFallback[k] then table.insert(missing, k) end
	end
	chk(#missing == 0, "every effect has a fallback " .. table.concat(missing, ","))
	chk(Config.SoundFor("bgm_city") == nil, "music has no fallback")
	-- 効果音シートだけ上げた場合：シートの中のその音の範囲を鳴らす
	Config.AudioIds.sfx_sheet = 777
	local sid, sp, sreal, reg = Config.SoundFor("pistol")
	chk(sid == "rbxassetid://777" and sp == 1 and sreal and reg == Config.SfxSheet.pistol, "pistol plays from the effect sheet")
	chk(Config.SoundFor("bgm_city") == nil, "the sheet holds no music")
	Rm.Toast:FireClient(p1, "sheet test", "bad")
	__run(0.2)
	local uiSnd
	for _, d in ipairs(SS:GetChildren()) do if d:IsA("Sound") and d.SoundId == "rbxassetid://777" then uiSnd = d end end
	chk(uiSnd and uiSnd.PlaybackRegionsEnabled and uiSnd.PlaybackRegion.Min == Config.SfxSheet.ui[1]
		and uiSnd.PlaybackRegion.Max == Config.SfxSheet.ui[2], "UI click plays only its part of the sheet")
	local missingSheet = {}
	for k in pairs(Config.SoundFallback) do if not Config.SfxSheet[k] then table.insert(missingSheet, k) end end
	chk(#missingSheet == 0, "every effect is in the sheet " .. table.concat(missingSheet, ","))
	Config.AudioIds.sfx_sheet = 0
	local n = 1000
	for k in pairs(Config.AudioIds) do n += 1; Config.AudioIds[k] = n end
	local idp, pp, realp = Config.SoundFor("pistol")
	chk(idp == "rbxassetid://" .. Config.AudioIds.pistol and pp == 1 and realp, "uploaded id is used at its own pitch")
	-- 駅前広場（安全地帯）でしばらく待つ：見張りに殴られた直後だとケンカの曲になるため
	p1.Character:PivotTo(CFrame.new(0, 3, 40))
	__run(Config.MUSIC_COMBAT_HOLD + 2 + Config.MUSIC_FADE + 2)
	local city = bgm("bgm_city")
	chk(city and city.IsPlaying and city.Looped, "city music plays")
	chk(city and city.PlaybackRegionsEnabled and city.LoopRegion.Min == 15 and near(city.LoopRegion.Max, 100.333), "city loop skips the intro")
	chk(city and near(city.Volume, Config.MUSIC_VOLUME), "city music faded in")
	-- ケンカ → 抗争の曲
	Rm.FX:FireClient(p1, "hit", { pos = p1.Character.HumanoidRootPart.Position, dmg = 5, kind = "Fists", by = p1.UserId, to = 0 })
	__run(2.5)
	local war = bgm("bgm_war")
	chk(war and war.IsPlaying and near(war.Volume, Config.MUSIC_VOLUME), "a fight switches to the war music")
	chk(city and near(city.Volume, 0) and not city.IsPlaying, "city music paused during the fight")
	__run(Config.MUSIC_COMBAT_HOLD + 3)
	chk(city and city.IsPlaying and near(city.Volume, Config.MUSIC_VOLUME), "city music back after the fight")
	chk(war and near(war.Volume, 0) and not war.IsPlaying, "war music faded out")
	-- 自分の事務所
	local hq = p1:GetAttribute("HQPos")
	chk(typeof(hq) == "Vector3", "server tells the client where its HQ is")
	if typeof(hq) == "Vector3" then
		p1.Character:PivotTo(CFrame.new(hq + Vector3.new(4, 3, 0)))
		-- 1.5秒そのままなら切り替え、MUSIC_FADE 秒かけて入れ替わる
		__run(2 + Config.MUSIC_FADE + 1)
		local hqm = bgm("bgm_hq")
		chk(hqm and hqm.IsPlaying and near(hqm.Volume, Config.MUSIC_VOLUME), "HQ music inside your own HQ")
		chk(city and not city.IsPlaying, "city music paused inside the HQ")
	end
	-- 突撃の警報 → 抗争の曲。新しい半鐘は3秒ごと
	local alarmId = "rbxassetid://" .. Config.AudioIds.alarm
	local function alarms() local c = 0 for _, d in ipairs(SS:GetChildren()) do if d:IsA("Sound") and d.SoundId == alarmId then c += 1 end end return c end
	Rm.Raid:FireClient(p1, "warning", 12)
	__run(2.6)
	chk(alarms() == 1, "one bell per 3 s with the new alarm (" .. alarms() .. ")")
	chk(war and war.IsPlaying, "raid warning plays the war music")
	Rm.Raid:FireClient(p1, "ended", "left")
	__run(2 + Config.MUSIC_FADE + 1)
	chk(war and not war.IsPlaying, "war music stops after the raid")
	-- 曲を止めるボタン
	local mb = findNamed("MusicToggle")
	chk(mb and mb.Text == "MUSIC: ON", "music button")
	sig(mb, "Activated"):Fire()
	__run(2.5)
	local loud = 0
	for _, d in ipairs(SS:GetChildren()) do if d:IsA("Sound") and d.Name:sub(1, 4) == "BGM_" and d.IsPlaying then loud += 1 end end
	chk(loud == 0 and mb.Text == "MUSIC: OFF", "music off stops every track")
	sig(mb, "Activated"):Fire()
	for k in pairs(Config.AudioIds) do Config.AudioIds[k] = 0 end
	__run(0.5)
end
-- death on client
p1.Character.Humanoid.Health = 0
__run(6)
print("netlog Attack", (function() local n=0 for _,e in ipairs(__netlog) do if e.remote=="Attack" then n+=1 end end return n end)())
print("errors", #__errors, "warnings", #__warnings)
for i, e in ipairs(__errors) do if i <= 10 then print(e) end end
for i, e in ipairs(__warnings) do if i <= 10 then print(e) end end
