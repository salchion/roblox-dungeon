-- GoalClient (StarterPlayer > StarterPlayerScripts 안의 LocalScript, 이름: GoalClient)
-- "다음 목표" 패널: 지금 가장 가까운(또는 바로 할 수 있는) 목표를 항상 한 줄로 보여준다.
--   -> 세션을 끝낼 때도 "하나만 더 하면…" 하는 미완 목표가 남도록 (재방문 동기)
-- 모든 값은 서버가 설정한 플레이어 Attribute 에서 읽는다 (서버 호출 없음).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HintQ = (function(t) local ok, H = pcall(function() return require(game:GetService("ReplicatedStorage"):FindFirstChild("InputHints")) end) return (ok and type(H) == "table") and H.Safe(t) or t end) -- (12-05) 퀘스트 설명의 "(T key / Stats button)" 등을 터치 / 패드용으로
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Signal = require(ReplicatedStorage:WaitForChild("FieldSignal")) -- 필드 2축 신호 (군주 예상 처치 시간 / 한 방 %)

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "GoalHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

-- 작은 화면(MobileLayoutClient 가 PlayerGui 의 Ui* 속성으로 알려 준다)에서는 미션 카드들이 왼쪽 열이 아니라 위쪽 가운데(세로 화면은 왼쪽 버튼 줄 아래)에 쌓인다.
local pg = gui.Parent
local function compact() return pg:GetAttribute("UiCompact") == true end
local function lay(dy) -- dy = 미션 쌓기 맨 위에서 아래로 내려온 거리
	if compact() then
		local y = (pg:GetAttribute("UiMissionY") or 8) + dy
		if pg:GetAttribute("UiNarrow") then return UDim2.new(0, 12, 0, y) end
		return UDim2.new(0.5, -130, 0, y)
	end
	return UDim2.new(0, 172, 0, 288 + dy) -- (x 172: 왼쪽 메뉴 버튼 줄(MenuDockClient, x 16~154) 오른쪽에 둔다)
end

local function addCorner(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local panel = Instance.new("Frame")
panel.Size = UDim2.new(0, 260, 0, 66)
panel.Position = lay(0)
panel.BackgroundColor3 = Color3.fromRGB(16, 18, 30)
panel.BackgroundTransparency = 0.2
panel.BorderSizePixel = 0
panel.Parent = gui
addCorner(panel, 8)

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -16, 0, 34)
titleLabel.Position = UDim2.new(0, 8, 0, 4)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 11
titleLabel.TextColor3 = Color3.new(1, 1, 1)
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.TextYAlignment = Enum.TextYAlignment.Top
titleLabel.TextWrapped = true
titleLabel.RichText = true
titleLabel.Parent = panel

local panelStroke = Instance.new("UIStroke") -- 목표를 채우면 초록으로 번쩍 (완료 연출)
panelStroke.Color = Color3.fromRGB(120, 255, 150)
panelStroke.Thickness = 2
panelStroke.Transparency = 1
panelStroke.Parent = panel
local slide = Instance.new("NumberValue") -- 새 목표가 왼쪽에서 밀려 들어온다
slide.Value = 0

local barBack = Instance.new("Frame")
barBack.Size = UDim2.new(1, -16, 0, 10)
barBack.Position = UDim2.new(0, 8, 1, -18)
barBack.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
barBack.BorderSizePixel = 0
barBack.Parent = panel
addCorner(barBack, 5)

local barFill = Instance.new("Frame")
barFill.Size = UDim2.new(0, 0, 1, 0)
barFill.BackgroundColor3 = Color3.fromRGB(110, 210, 255)
barFill.BorderSizePixel = 0
barFill.Parent = barBack
addCorner(barFill, 5)

local panelH, goalStart = 66, os.clock()
local function comma(n)
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

-- 오늘의 퀘스트 패널: 튜토리얼에서 최종 군주에게 쓰러져 마을로 돌아온 뒤에야 나타난다 (QuestHud). 던전 / 강화 퀘스트가 항상 들어 있다.
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local TweenService = game:GetService("TweenService")
local questPanel = Instance.new("TextButton") -- 누르면 완료된 퀘스트 보상을 한꺼번에 받는다
questPanel.Text = ""
questPanel.AutoButtonColor = false
questPanel.Size = UDim2.new(0, 260, 0, 30)
questPanel.Position = UDim2.new(0, -300, 0, 288)
questPanel.BackgroundColor3 = Color3.fromRGB(16, 18, 30)
questPanel.BackgroundTransparency = 0.12
questPanel.BorderSizePixel = 0
questPanel.Visible = false
questPanel.Parent = gui
addCorner(questPanel, 8)
local questStroke = Instance.new("UIStroke")
questStroke.Color = Color3.fromRGB(255, 205, 90)
questStroke.Thickness = 2
questStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
questStroke.Parent = questPanel
local questLabel = Instance.new("TextLabel")
questLabel.Size = UDim2.new(1, -16, 1, -8)
questLabel.Position = UDim2.new(0, 8, 0, 4)
questLabel.BackgroundTransparency = 1
questLabel.Font = Enum.Font.GothamBold
questLabel.TextSize = 11
questLabel.TextColor3 = Color3.new(1, 1, 1)
questLabel.TextXAlignment = Enum.TextXAlignment.Left
questLabel.TextYAlignment = Enum.TextYAlignment.Top
questLabel.RichText = true
questLabel.Parent = questPanel
local dailyList = nil
local refreshQuests -- 아래에서 정의
local function claimable()
	local count = 0
	for _, quest in ipairs(dailyList or {}) do
		if not quest.Claimed and quest.Progress >= quest.Goal then count += 1 end
	end
	return count
end
local questOpen = false -- 평소엔 한 줄로 접어 두고, 누르면 펼친다 (화면을 덜 가리게)
questPanel.Activated:Connect(function()
	local claimed = false
	for _, quest in ipairs(dailyList or {}) do
		if not quest.Claimed and quest.Progress >= quest.Goal then
			quest.Claimed = true -- 서버 응답이 오기 전에 다시 눌러도 중복으로 보내지 않게
			Remotes.Quest:FireServer("Claim", quest.Id)
			claimed = true
			task.wait(0.15)
		end
	end
	if not claimed then questOpen = not questOpen end -- 받을 보상이 없으면 접기 / 펼치기
	refreshQuests()
end)
local questShown = false
local beaconDone = false
local beacon, beaconStart = nil, 0

Remotes.Quest.OnClientEvent:Connect(function(action, data)
	if action == "State" then dailyList = data.Daily end
end)

task.defer(function() Remotes.Quest:FireServer("Request") end) -- 퀘스트 상태를 한 번 더 요청 (스크립트 시작 순서 때문에 놓칠 수 있다)

function refreshQuests()
	if not dailyList then return end
	if not questOpen and player:GetAttribute("GuideActive") == true then -- (11-29) 다음 목표(Guide)가 떠 있는 동안: 안내가 두 개로 보이지 않게 한 줄 탭으로만 (N = 아직 안 받은 퀘스트)
		local left = 0
		for _, quest in ipairs(dailyList) do
			if not quest.Claimed then left += 1 end
		end
		questLabel.Text = string.format("<font color='#ffd966'><b>📜 Quests (%d)</b></font>", left)
		questPanel.Size = UDim2.new(0, 260, 0, 28)
		return
	end
	if not questOpen then -- (PC 에서도 평소엔 한 줄로 접어 둔다: 왼쪽 카드가 길게 쌓여 화면이 복잡했다)
		local done, ready = 0, 0
		for _, quest in ipairs(dailyList) do
			if quest.Claimed then done += 1 elseif quest.Progress >= quest.Goal then ready += 1 end
		end
		local tail = ready > 0 and "  <font color='#78ff8c'>✅ tap to claim!</font>" or "  <font color='#9aa0b8'>(tap to open)</font>"
		questLabel.Text = string.format("<font color='#ffd966'><b>📋 Daily Quests</b></font> %d/%d%s", done, #dailyList, tail)
		questPanel.Size = UDim2.new(0, 260, 0, 28)
		return
	end
	local lines = { "<font color='#ffd966'><b>📋 Daily Quests</b></font>" }
	for _, quest in ipairs(dailyList) do
		local done = quest.Progress >= quest.Goal
		if quest.Claimed then
			table.insert(lines, string.format("<font color='#7a7f95'>✔</font> <font color='#7a7f95'>%s</font>", HintQ(quest.Desc)))
		elseif done then
			table.insert(lines, string.format("<font color='#78ff8c'>%s</font>  <font color='#78ff8c'>✅ tap to claim!</font>", HintQ(quest.Desc)))
		else
			table.insert(lines, string.format("• <font color='#ffffff'>%s</font> <font color='#ffd966'>%d/%d</font>", HintQ(quest.Desc), quest.Progress, quest.Goal))
		end
	end
	questLabel.Text = table.concat(lines, "\n")
	questPanel.Size = UDim2.new(0, 260, 0, 12 + 18 * #lines)
end
pg:GetAttributeChangedSignal("UiCompact"):Connect(function() refreshQuests() end)

-- 던전 게이트에 은은한 빛기둥: 설명 없이 시선이 그쪽으로 가게 한다 (처음 던전에 들어가면 사라진다)
local beaconSearchAt = 0
local function updateBeacon(active)
	if not active or beaconDone then
		if beacon then beacon:Destroy() beacon = nil end
		return
	end
	if not beacon then
		if os.clock() < beaconSearchAt then return end -- 월드 전체 검색은 무거우므로 못 찾았으면 2초에 한 번만 (매 프레임 불린다)
		beaconSearchAt = os.clock() + 2
		local gate = workspace:FindFirstChild("DungeonGate1", true)
		if not gate then return end
		beacon = Instance.new("Part")
		beacon.Name = "GateBeacon"
		beacon.Shape = Enum.PartType.Cylinder
		beacon.Size = Vector3.new(260, 7, 7)
		beacon.CFrame = CFrame.new(gate.Position + Vector3.new(0, 125, 0)) * CFrame.Angles(0, 0, math.rad(90))
		beacon.Anchored = true
		beacon.CanCollide = false
		beacon.CanQuery = false
		beacon.CastShadow = false
		beacon.Material = Enum.Material.Neon
		beacon.Color = Color3.fromRGB(255, 190, 80)
		beacon.Parent = workspace
		beaconStart = os.clock()
	end
	beacon.Transparency = 0.6 + 0.2 * math.sin((os.clock() - beaconStart) * 3)

end

-- 방치 수입 표시: 휴식 구역에서 방치 중일 때 초당 골드와 배율 (BM 배율이 올라가면 눈에 보인다)
local idleLabel = Instance.new("TextLabel")
idleLabel.Size = UDim2.new(0, 420, 0, 66)
idleLabel.AnchorPoint = Vector2.new(0.5, 0)
idleLabel.Position = UDim2.new(0.5, 0, 0, 128)
local idleW = 420
idleLabel.BackgroundColor3 = Color3.fromRGB(26, 30, 48)
idleLabel.BackgroundTransparency = 0.15
idleLabel.BorderSizePixel = 0
idleLabel.Font = Enum.Font.GothamBold
idleLabel.TextSize = 12
idleLabel.TextColor3 = Color3.fromRGB(255, 225, 120)
idleLabel.RichText = true
idleLabel.Visible = false
idleLabel.Parent = gui
addCorner(idleLabel, 8)
local function commas(n)
	local text = tostring(math.floor(n or 0))
	return (text:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end
-- 방치 게이지: 방치로 골드를 받을 때마다 막대가 차오르고, 가득 찰 때까지 남은 시간을 보여 준다 (가득 차도 계속 받는다)
local idleBarBack = Instance.new("Frame")
idleBarBack.Size = UDim2.new(1, -24, 0, 8)
idleBarBack.Position = UDim2.new(0, 12, 1, -14)
idleBarBack.BackgroundColor3 = Color3.fromRGB(12, 14, 24)
idleBarBack.BorderSizePixel = 0
idleBarBack.Parent = idleLabel
addCorner(idleBarBack, 4)
local idleBarFill = Instance.new("Frame")
idleBarFill.Size = UDim2.new(0, 0, 1, 0)
idleBarFill.BackgroundColor3 = Color3.fromRGB(120, 215, 255)
idleBarFill.BorderSizePixel = 0
idleBarFill.Parent = idleBarBack
addCorner(idleBarFill, 4)
local function timeLeft(seconds)
	seconds = math.max(0, math.ceil(seconds))
	if seconds >= 3600 then return string.format("%dh %dm", seconds // 3600, (seconds % 3600) // 60) end
	return string.format("%dm %ds", seconds // 60, seconds % 60)
end
RunService.Heartbeat:Connect(function()
	local active = player:GetAttribute("IdleActive") == true and player:GetAttribute("Zone") == "Lobby" and player:GetAttribute("IdleCapHours") ~= nil
	idleLabel.Visible = active -- 휴식 구역에 서 있을 때만
	if not active then return end
	local capSeconds = (player:GetAttribute("IdleCapHours") or 2) * 3600
	local seconds = player:GetAttribute("IdleSeconds") or 0
	local ratio = math.clamp(seconds / capSeconds, 0, 1)
	idleLabel.Size = UDim2.new(0, 420, 0, 66)
	idleBarFill.Size = UDim2.new(ratio, 0, 1, 0)
	idleBarFill.BackgroundColor3 = ratio >= 1 and Color3.fromRGB(255, 220, 110) or Color3.fromRGB(120, 215, 255)
	local mult = player:GetAttribute("IdleMultTotal") or 1
	local left = ratio >= 1 and "<font color='#ffe16e'>Full! (still earning)</font>" or string.format("Full in <font color='#8fffb0'>%s</font>", timeLeft(capSeconds - seconds))
	idleLabel.Text = string.format("💤 Idle income  +%s G/sec   <font color='#9ad7ff'>x%.2f</font>  ·  Earned <font color='#ffe16e'>%s G</font>\n%s  ·  When full: +%s G", tostring(player:GetAttribute("IdleRate") or 0), mult, commas(player:GetAttribute("IdleEarned")), left, commas(player:GetAttribute("IdleFullGold")))
	idleLabel.TextYAlignment = Enum.TextYAlignment.Top
end)

-- 처음 던전을 마치고 돌아오면 한 번: "다음 목표(전투력)"와 "무엇으로 강해지는가" 한 장 (서버가 Growth 이벤트로 보낸다)
local guide = Instance.new("Frame")
guide.Size = UDim2.new(0, 420, 0, 320)
guide.AnchorPoint = Vector2.new(0.5, 0.5)
guide.Position = UDim2.new(0.5, 0, 0.5, 0)
guide.BackgroundColor3 = Color3.fromRGB(20, 22, 36)
guide.BackgroundTransparency = 0.06
guide.BorderSizePixel = 0
guide.Visible = false
guide.ZIndex = 50
-- (따로 맨 위 화면에 둔다: 미션 화면(GoalHUD)은 층이 낮아서 위에 덮인 다른 화면이 버튼 클릭을 가로챘다)
local guideGui = Instance.new("ScreenGui")
guideGui.Name = "GrowthGuide"
guideGui.ResetOnSpawn = false
guideGui.IgnoreGuiInset = true
guideGui.DisplayOrder = 120
guideGui.Parent = gui.Parent
guide.Parent = guideGui
addCorner(guide, 14)
local guideStroke = Instance.new("UIStroke")
guideStroke.Color = Color3.fromRGB(255, 205, 90)
guideStroke.Thickness = 3
guideStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
guideStroke.Parent = guide
local guideScale = Instance.new("UIScale")
guideScale.Parent = guide
local guideText = Instance.new("TextLabel")
guideText.Size = UDim2.new(1, -28, 1, -64)
guideText.Position = UDim2.new(0, 14, 0, 10)
guideText.BackgroundTransparency = 1
guideText.Font = Enum.Font.GothamBold
guideText.TextSize = 12
guideText.TextColor3 = Color3.new(1, 1, 1)
guideText.TextXAlignment = Enum.TextXAlignment.Left
guideText.TextYAlignment = Enum.TextYAlignment.Top
guideText.RichText = true
guideText.ZIndex = 51
guideText.Parent = guide
local guideClose = Instance.new("TextButton")
guideClose.Size = UDim2.new(1, -28, 0, 40)
guideClose.Position = UDim2.new(0, 14, 1, -50)
guideClose.BackgroundColor3 = Color3.fromRGB(60, 170, 90)
guideClose.BorderSizePixel = 0
guideClose.Font = Enum.Font.GothamBlack
guideClose.TextSize = 15
guideClose.TextColor3 = Color3.new(1, 1, 1)
guideClose.Text = "Got it, let's get stronger!"
guideClose.ZIndex = 51
guideClose.Parent = guide
addCorner(guideClose, 8)
guideClose.Activated:Connect(function() guide.Visible = false end)
-- 막힘 돌파 카드 ("Wall"): 같은 구역에서 여러 번 쓰러지면 다른 문 4가지 + 바로 가는 버튼
local wallButtons = {}
local function showWall(data)
	while player:GetAttribute("IntroPlaying") do task.wait(0.2) end -- (오프닝 중에는 절대 띄우지 않는다)
	for _, b in ipairs(wallButtons) do b:Destroy() end
	wallButtons = {}
	local lines = { string.format("<font size='17' color='#ffd966'><b>🚪 Stuck at Zone %d? Try another door</b></font>", data.Zone),
		data.HitPct and string.format("<font size='12' color='#ff9a8a'>💥 One lord hit here = %d%% of your max HP</font>", data.HitPct) or "" } -- (11-18: 화력이 아니라 체력이 모자란지 한눈에)
	if data.LordSec then table.insert(lines, string.format("<font size='12' color='#9ad7ff'>⏱ You'd beat this lord in ~%ds (aim for under 60s)</font>", data.LordSec)) end -- (11-19 2축: 화력)
	local top = data.LordSec and 58 or 40 -- (줄이 하나 늘면 버튼을 아래로)
	guideText.Text = table.concat(lines, "\n")
	local ACTIONS = {
		-- (무기 강화 창은 마을에서만 열리고 던전은 북쪽 관문이라: 그 둘은 글자 안내만. 필드 / 던전 어디서나 열리는 것만 버튼으로)
		Aug = function() player:SetAttribute("OpenAug", os.clock()) end,
		Stats = function() player:SetAttribute("OpenStats", os.clock()) end,
		Train = function() player:SetAttribute("OpenMenuTab", "Growth|" .. os.clock()) end,
	}
	for i, route in ipairs(data.Routes or {}) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -28, 0, 48)
		b.Position = UDim2.new(0, 14, 0, top + (i - 1) * 54)
		b.BackgroundColor3 = Color3.fromRGB(40, 44, 66)
		b.BorderSizePixel = 0
		b.RichText = true
		b.TextWrapped = true
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.Font = Enum.Font.Gotham
		b.TextSize = 11
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = string.format("  %s <font size='14'><b>%s</b></font>%s\n  <font color='#c9c0e0'>%s</font>", route.Icon, route.Name, ACTIONS[route.Key] and "  ▶" or "", route.Info)
		b.AutoButtonColor = ACTIONS[route.Key] ~= nil
		b.ZIndex = 52
		b.Parent = guide
		addCorner(b, 8)
		b.Activated:Connect(function()
			guide.Visible = false
			local fn = ACTIONS[route.Key]
			if fn then fn() end
		end)
		table.insert(wallButtons, b)
	end
	guide.Visible = true
	guideScale.Scale = 0.6
	TweenService:Create(guideScale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(45, function() guide.Visible = false end)
end
Remotes.Tutorial.OnClientEvent:Connect(function(action, data)
	if action == "Wall" then task.spawn(showWall, data) return end
	if action ~= "Growth" then return end
	for _, b in ipairs(wallButtons) do b:Destroy() end -- (성장 카드는 버튼 없이 글자만)
	wallButtons = {}
	local lines = { data.Death and "<font size='17' color='#ff9a8a'><b>💀 You fell! Get stronger and try again</b></font>" or "<font size='17' color='#ffd966'><b>💪 How to Get Stronger</b></font>" }
	-- 죽음 한 줄 (11-30): 누가 / 얼마 — "왜 죽었는지"를 바로 알게 한다 (조언 목록보다 한 줄 먼저)
	if data.Death and typeof(data.Killer) == "table" and data.Killer.Label then
		table.insert(lines, string.format("<font size='11' color='#ffb0a0'>☠ %s · %d damage</font>", data.Killer.Label, math.floor(tonumber(data.Killer.Amount) or 0)))
	end
	-- (11-19 2축) 권장 전투력 대신 군주 예상 처치 시간 / 한 방 % (60초 이하 + 35% 이하면 준비됨)
	local sec, pct = Signal.Pair(data.Zone, "Lord", player)
	local pair = sec and string.format("  <font size='10' color='#c9c0e0'>⏱ ~%ds · 💥 %d%% HP</font>", sec, pct) or ""
	if not sec or sec > Signal.Times.Lord[3] or pct > Signal.HitTiers[2] then
		table.insert(lines, string.format("<font color='#9ad7ff'>🎯 Goal: Defeat Zone %d Lord</font>", data.Zone) .. pair)
	else
		table.insert(lines, string.format("<font color='#78ff8c'>🎯 Ready to challenge the Zone %d Lord!</font>", data.Zone) .. pair)
	end
	table.insert(lines, "")
	for _, source in ipairs(data.Sources) do
		table.insert(lines, string.format("%s <b>%s</b> — %s\n      <font size='10' color='#ffd966'>%s</font>", source.Icon, source.Name, source.Desc, source.Status))
	end
	guideText.Text = table.concat(lines, "\n")
	guide.Visible = true
	guideScale.Scale = 0.6
	TweenService:Create(guideScale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(45, function() guide.Visible = false end)
end)

-- 지금 보여줄 목표 후보를 모두 만들고 (달성 비율이 가장 높은 것) 하나를 고른다
local function pickGoal()
	local candidates = {}
	local gold = player:GetAttribute("Gold") or 0
	local level = player:GetAttribute("WeaponLevel") or 0

	-- 무기 진화
	if level < Config.Weapon.MaxLevel then
		local nextTier = Config.GetNextMilestone(level)
		if nextTier then
			local cost = 0
			for l = level, nextTier.Level - 1 do
				cost += Config.GetEnhanceCost(l)
			end
			local freeLeft = player:GetAttribute("TutorialFree") == true and level < 3
			table.insert(candidates, {
				Text = freeLeft and string.format("🔫 Next %s <font color='#ffd966'>%s</font>\n✨ Upgrades are free right now! (%d left)", nextTier.Kind == "Form" and "weapon unlock" or "era", nextTier.Name, 3 - level) or string.format("🔫 Next %s <font color='#ffd966'>%s</font> (+%d)\nUpgrade cost %s G · You have %s G", nextTier.Kind == "Form" and "weapon unlock" or "era", nextTier.Name, nextTier.Level, comma(cost), comma(gold)),
				Ratio = freeLeft and 1 or math.min(1, gold / cost), Priority = 1, Id = "weapon:" .. nextTier.Name, Celebrate = true,
			})
		end
	end

	-- 레벨업 / 돌파
	local charLevel = player:GetAttribute("Level") or 1
	if charLevel < Config.Level.Max then
		if player:GetAttribute("GateBlocked") then
			table.insert(candidates, { Text = "🚧 Your level is capped!\nMenu (B) → Skills & Growth (Passive/Training) to break through", Ratio = 1, Priority = 0, Id = "cap" })
		else
			local xp, needed = player:GetAttribute("XP") or 0, math.max(1, player:GetAttribute("XPNeeded") or 1)
			table.insert(candidates, {
				Text = string.format("⭐ Next level Lv.%d\nXP %d / %d", charLevel + 1, xp, needed), Ratio = math.min(1, xp / needed), Priority = 2, Id = "lv:" .. (charLevel + 1), Celebrate = true,
			})
		end
	end

	-- 다음 구역 관문
	local cleared = player:GetAttribute("ClearedZone") or 0
	local needed = Config.Field.Gate.KillsNeeded[cleared + 1]
	if needed then
		local kills = player:GetAttribute("GateKills") or 0
		local gold = Config.Field.Gate.RewardGold * (cleared + 1)
		table.insert(candidates, {
			Text = string.format("🚪 Open Zone %d Gate\nDefeat Zone %d monsters %d / %d · Reward %s G + Ticket", cleared + 2, cleared + 1, kills, needed, comma(gold)),
			Ratio = math.min(0.9, kills / needed), Priority = 1, Id = "gate:" .. (cleared + 1), Celebrate = true,
		})
	end

	-- 지금 바로 쓸 수 있는 것
	if player:GetAttribute("HintDone_GateDungeon") ~= true or (player:GetAttribute("DungeonFree") or 0) >= 1 or (player:GetAttribute("Keys") or 0) + (player:GetAttribute("KeysNormal") or 0) + (player:GetAttribute("KeysHard") or 0) >= 1 then
		local fresh = player:GetAttribute("HintDone_GateDungeon") ~= true -- 아직 마을 던전 입구를 안 써 봤다: 이 카드가 맨 위로
		table.insert(candidates, { Text = fresh and "🏰 The dungeon you fell into... there's an entrance in town too!\nFollow the light pillar north · free entries today" or string.format("🎟 %d free entries today · 🗝 %d keys!\nChallenge the dungeon at the north gate", player:GetAttribute("DungeonFree") or 0, (player:GetAttribute("Keys") or 0) + (player:GetAttribute("KeysNormal") or 0) + (player:GetAttribute("KeysHard") or 0)), Ratio = fresh and 2 or 0.95, Priority = fresh and -1 or 3, Id = "dungeon" })
	end
	if (player:GetAttribute("ClearedZone") or 0) >= Config.Field.ZoneCount - 1 and not player:GetAttribute("HintDone_FieldClear") and not player:GetAttribute("TutorialActive") then
		table.insert(candidates, { Text = "👑 Defeat the Lord of the final Zone 8!\nConquer the field to unlock the Boss Rush", Ratio = 0.95, Priority = 3, Id = "zone8" })
	end
	if player:GetAttribute("HintDone_FieldClear") and not player:GetAttribute("TutorialActive") then
		table.insert(candidates, { Text = "👹 Field conquered! Now for the Boss Rush\nEnter at the town portal - 2 runs a day, weekly ranking", Ratio = 0.98, Priority = 3, Id = "rift" })
	end
	if (player:GetAttribute("Tickets") or 0) >= 1 then
		table.insert(candidates, { Text = string.format("🎫 %d tickets!\nPull gear at the gacha machine", player:GetAttribute("Tickets")), Ratio = 0.97, Priority = 4, Id = "tickets" })
	end

	-- 안 해 본 성장부터 하나씩: 마을에 있을 때만 (강화는 모두 마을에서 한다). 하고 나면 조건이 풀려서 자연스럽게 다음 것으로 넘어간다
	if player:GetAttribute("Zone") == "Lobby" and not player:GetAttribute("TutorialActive") then
		local function discovery(id, line1, line2)
			table.insert(candidates, { Text = line1 .. "\n" .. line2, Ratio = 1, Priority = -0.5, Id = "disc:" .. id, Celebrate = true })
		end
		local goldNow = player:GetAttribute("Gold") or 0
		local busySkill = false
		for _, key in ipairs(Config.Skills.UpgradeOrder) do
			if player:GetAttribute("UpSkill_" .. key) then busySkill = true end
		end
		if player:GetAttribute("GrowthUnlocked") == true and (player:GetAttribute("TrainJobs") or 0) < (player:GetAttribute("TrainSlots") or 1) and goldNow >= Config.GetTrainGold(0) then
			discovery("train", "🏋 Training slot is empty!", "Menu (B) → Skills & Growth: train for extra power")
		end
		if not busySkill then
			for _, key in ipairs(Config.Skills.UpgradeOrder) do
				local skillLevel = player:GetAttribute("SkillLv_" .. key) or 1
				local cost = skillLevel < Config.SkillUpgrade.MaxLevel and Config.GetSkillUpgradeCost(skillLevel) or nil
				if cost and goldNow >= cost then
					table.insert(candidates, { Text = string.format("⚔ A skill upgrade is ready (%s G)\nMenu (B) → Skills & Growth", comma(cost)), Ratio = 1, Priority = -0.4, Id = "disc:skill:" .. key .. skillLevel, Celebrate = true })
					break
				end
			end
		end
		if player:GetAttribute("AugOpenZ_1") == true then
			local anyOn = false
			for zone = 1, Config.Field.ZoneCount do
				if player:GetAttribute("AugOnZ_" .. zone) == true then anyOn = true end
			end
			if not anyOn then discovery("aug", "🌟 Turn on a Set Effect!", "Menu → Sets: a free power boost") end
		end
		for _, slot in ipairs(Config.Gear.Slots) do
			if (player:GetAttribute("Gear_" .. slot.Key .. "_R") or 0) <= 0 then
				table.insert(candidates, { Text = string.format("🛡 Empty gear slot: <b>%s</b>\nPull the gacha or clear dungeons", slot.Name), Ratio = 1, Priority = -0.3, Id = "disc:gear:" .. slot.Key, Celebrate = true })
				break
			end
		end
		if (player:GetAttribute("PetLevel") or 0) <= 0 and goldNow >= Config.Pet.UnlockCost then
			discovery("pet", string.format("🐾 Unlock your pet! (%s G)", comma(Config.Pet.UnlockCost)), "Menu → Pets: it loots and boosts you")
		end
		for _, key in ipairs(Config.Skills.UpgradeOrder) do
			if Config.SkillBranch and Config.SkillBranch[key] and (player:GetAttribute("SkillLv_" .. key) or 1) >= 5 and not Config.GetSkillBranch(player, key, 5) then
				table.insert(candidates, { Text = string.format("🔀 Choose a path for <b>%s</b>\nMenu (B) → Skills & Growth", Config.Skills[key].Name), Ratio = 1, Priority = -0.2, Id = "disc:branch:" .. key, Celebrate = true })
				break
			end
		end
	end

	-- 다음 구역 군주 (11-19 2축): 예상 처치 시간 / 한 방 %. 진행 바 = 60초 대비 처치 시간. 60초 이하 + 한 방 35% 이하면 "준비됨"
	if not player:GetAttribute("TutorialActive") then
		local nextZone = math.min(Config.Field.ZoneCount, (player:GetAttribute("ClearedZone") or 0) + 1)
		local sec, pct = Signal.Pair(nextZone, "Lord", player)
		if sec then
			local limit = Signal.Times.Lord[3]
			if sec <= limit and pct <= Signal.HitTiers[2] then
				table.insert(candidates, { Text = string.format("✔ Ready for the Zone %d Lord", nextZone), Ratio = 1, Priority = 3, Id = "lord:ready:" .. nextZone })
			else
				table.insert(candidates, { Text = string.format("🎯 Zone %d Lord · ⏱ ~%ds · 💥 %d%% HP", nextZone, sec, pct), Ratio = math.min(0.85, 0.85 * limit / sec), Priority = 3, Id = "lord:" .. nextZone })
			end
		end
	end

	table.sort(candidates, function(a, b)
		if a.Ratio ~= b.Ratio then return a.Ratio > b.Ratio end
		return a.Priority < b.Priority
	end)
	return candidates[1]
end

local shownId, shownCelebrate, shownZone, celebrating = nil, false, nil, false
local celebrate -- (아래에서 정의)
local function applyGoal(goal, zone)
	local changed = shownId ~= nil and goal.Id ~= shownId
	shownId, shownCelebrate, shownZone = goal.Id, goal.Celebrate == true, zone
	titleLabel.Text = goal.Text
	barFill.Size = UDim2.new(math.min(1, goal.Ratio), 0, 1, 0)
	barFill.BackgroundColor3 = goal.Ratio >= 1 and Color3.fromRGB(120, 255, 150) or Color3.fromRGB(110, 210, 255)
	if changed then -- 새 목표: 왼쪽에서 밀려 들어온다
		slide.Value = -40
		TweenService:Create(slide, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 0 }):Play()
	end
end
-- 목표를 채웠다: "✔ 완료!" 로 잠깐 초록으로 번쩍였다가 다음 목표로 넘어간다
celebrate = function()
	celebrating = true
	titleLabel.Text = "<font color='#78ff8c'><b>✔ Goal complete!</b></font>"
	barFill.Size = UDim2.new(1, 0, 1, 0)
	barFill.BackgroundColor3 = Color3.fromRGB(120, 255, 150)
	panelStroke.Transparency = 0
	panelStroke.Thickness = 4
	TweenService:Create(panelStroke, TweenInfo.new(0.9), { Transparency = 1, Thickness = 2 }):Play()
	task.delay(0.9, function()
		celebrating = false
		local nextGoal = pickGoal()
		if nextGoal then applyGoal(nextGoal, player:GetAttribute("Zone")) end
	end)
end

local last = 0
RunService.RenderStepped:Connect(function()
	local zone = player:GetAttribute("Zone")
	-- 튜토리얼 중에는 미션 바가 목표를 안내하므로 숨김. 던전 안에서도 숨김
	panel.Visible = not player:GetAttribute("TutorialActive") and zone ~= "Dungeon" and player:GetAttribute("GuideActive") ~= true -- (다음 목표(Guide)는 튜토리얼 카드 자리에 뜬다: 같은 자리라 겹치지 않게 숨김)
	local basePos = lay(0)
	panel.Position = UDim2.new(basePos.X.Scale, basePos.X.Offset + slide.Value, basePos.Y.Scale, basePos.Y.Offset)
	-- 마을이거나 20초가 지나면 작게: 제목 한 줄 + 목표 한 줄 (진행 막대는 숨김)
	local smallCard = zone == "Lobby" or os.clock() - goalStart > 20
	local wantH = smallCard and 46 or 66
	if panelH ~= wantH then
		panelH = wantH
		panel.Size = UDim2.new(0, 260, 0, wantH)
		barBack.Visible = not smallCard
		titleLabel.Size = UDim2.new(1, -16, 0, smallCard and 36 or 34)
	end
	-- (빛기둥은 튜토리얼 던전과 상관없이, 마을 북쪽 입구로 스스로 처음 들어갈 때까지 켜 둔다: HintDone_GateDungeon)
	beaconDone = player:GetAttribute("HintDone_GateDungeon") == true

	-- 왼쪽 카드는 한 번에 하나만: 튜토리얼 중에는 미션 카드만, 그 뒤에는 "다음 목표" 카드만. 오늘의 퀘스트 줄은 받을 보상이 있을 때만 (진행 상황은 메뉴 > 퀘스트)
	local questOn = player:GetAttribute("GuideActive") == true and zone ~= "Dungeon" -- (11-29: 다음 목표(Guide)가 켜는 Attribute. 그때만 접힌 한 줄 탭으로, 다음 목표 카드 아래에. 던전 안에서는 미션 카드와 같이 숨긴다) -- 예전: 퀘스트 줄은 뺐다: 왼쪽 메뉴 "퀘스트" 버튼의 빨간 점이 받을 보상을 알려 준다. 던전 안내 같은 다음 목표 카드만 남긴다)
	questPanel.Visible = questOn
	if questOn then
		local targetDy = panel.Visible and (panelH + 10) or (player:GetAttribute("TutorialCardUp") and (player:GetAttribute("TutorialCardH") or 116) + 8 or 0)
		if not questShown then -- 처음 나타날 때: 왼쪽에서 튕겨 들어온다 (작은 화면은 바로 제자리)
			questShown = true
			refreshQuests()
			if compact() then
				questPanel.Position = lay(targetDy)
			else
				questPanel.Position = UDim2.new(0, -300, 0, 288 + targetDy)
				TweenService:Create(questPanel, TweenInfo.new(0.7, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = lay(targetDy) }):Play()
			end
		elseif compact() or questPanel.Position.X.Offset > 0 then
			questPanel.Position = lay(targetDy)
		end
	end
	-- 방치 수입 줄은 쌓인 미션 카드들 바로 아래로 (작은 화면에서만)
	if compact() then
		local cardUp = player:GetAttribute("TutorialCardUp")
		local tutH = player:GetAttribute("TutorialCardH") or 116
		local bottom = (panel.Visible and panelH) or (cardUp and tutH) or 0
		if questOn then bottom = (panel.Visible and (panelH + 10) or (cardUp and (tutH + 8) or 0)) + 30 end
		idleLabel.Position = UDim2.new(0.5, 0, 0, (pg:GetAttribute("UiMissionY") or 8) + bottom + 6)
	else
		idleLabel.Position = UDim2.new(0.5, 0, 0, 128)
	end
	updateBeacon(zone == "Lobby" and not player:GetAttribute("TutorialActive") and player:GetAttribute("GuideActive") ~= true) -- (다음 목표 중에는 휴식 구역 빛기둥 하나만)

	local now = os.clock()
	if now - last >= 0.5 then
		last = now
		if questPanel.Visible then
			refreshQuests()
			questStroke.Thickness = claimable() > 0 and 4 or 2
		end
		local goal = pickGoal()
		if goal and not celebrating then
			if shownId and goal.Id ~= shownId and shownCelebrate and shownZone == zone then
				celebrate()
			else
				applyGoal(goal, zone)
			end
		end

		-- 관문 봉인막: 내 진행도에 맞춰 열려 보이게 / 닫혀 보이게 (내 화면에서만)
		local clearedNow = player:GetAttribute("ClearedZone") or 0
		for _, seal in ipairs(game:GetService("CollectionService"):GetTagged("ZoneSeal")) do
			local sealZone = seal:GetAttribute("SealZone") or 0
			local open = clearedNow >= sealZone - 1 or player:GetAttribute("IntroPlaying") == true -- 오프닝 중에는 봉인막을 숨긴다 (군주 앞을 가렸다)
			seal.Transparency = open and 1 or 0.45
			local sealGui = seal:FindFirstChild("SealGui")
			local sealText = sealGui and sealGui:FindFirstChild("Text")
			if sealGui then
				sealGui.Enabled = not open
			end
			if sealText and not open then
				local need = Config.Field.Gate.KillsNeeded[sealZone - 1] or 0
				if sealZone - 1 == clearedNow + 1 then
					local zoneSet = Config.Sets[Config.Sets.ZoneKeys[sealZone]]
					sealText.Text = string.format("🔒 Zone %d · %s Sealed\nZone %d monsters %d / %d defeated · Lord %s\nOpen to earn the %s %s set!", sealZone, Config.Field.ZoneNames[sealZone], sealZone - 1, player:GetAttribute("GateKills") or 0, need, player:GetAttribute("GateBossDone") and "✔ Defeated" or "👑 Not defeated", zoneSet.Icon, zoneSet.Name)
				else
					sealText.Text = string.format("🔒 Zone %d · %s Sealed\nOpen the previous gate first", sealZone, Config.Field.ZoneNames[sealZone])
				end
			end
		end
	end
end)

-- 화면이 작을 때(Studio에서 창이 끼어 있을 때 등) UI 전체를 자동으로 줄여서 잘리지 않게 한다
do
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = gui
	local function fit()
		local viewport = workspace.CurrentCamera.ViewportSize
		uiScale.Scale = math.clamp(math.min(viewport.X / 1100, viewport.Y / 720), 0.55, math.max(1, game:GetService("Players").LocalPlayer:GetAttribute("UiMul") or 1))
	end
	fit()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	game:GetService("Players").LocalPlayer:GetAttributeChangedSignal("UiMul"):Connect(fit)
end
