-- TutorialClient (StarterPlayer > StarterPlayerScripts 안의 LocalScript, 이름: TutorialClient)
-- 튜토리얼 미션 표시: 상단 목표 바 + 목표 위치의 빛기둥/거리 표지 (처음 1~5분 가이드).
-- 미션 진행은 서버(TutorialService)가 관리하고, 여기서는 받아서 보여주기만 한다.
-- (PlayerClient 가 지역 변수 한도에 가까워서 별도 스크립트로 분리했다)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local Config = require(ReplicatedStorage:WaitForChild("Config"))
local SoundBank = require(ReplicatedStorage:WaitForChild("SoundBank"))

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "TutorialHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 60 -- 강화창 / 메뉴 같은 창 위에 떠서 미션 안내가 가려지지 않게
gui.Parent = player:WaitForChild("PlayerGui")

local function create(className, props, parent)
	local instance = Instance.new(className)
	for key, value in pairs(props) do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function rounded(instance, radius)
	create("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, instance)
end

local function label(props, parent)
	local base = {
		BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextColor3 = Color3.new(1, 1, 1),
		TextSize = 13, TextStrokeTransparency = 0.5,
	}
	for key, value in pairs(props) do
		base[key] = value
	end
	return create("TextLabel", base, parent)
end

-- 미션 카드: 화면 왼쪽(다른 패널들과 같은 줄)에 계속 떠 있는 섹션 카드 (목표 / 진행 막대가 늘 같은 자리에 보인다)
local CARD_POSITION = UDim2.new(0, 172, 0, 288) -- (x 172: 왼쪽 메뉴 버튼 줄(MenuDockClient) 오른쪽)
-- 작은 화면(MobileLayoutClient 가 PlayerGui 의 Ui* 속성으로 알려 준다)에서는 위쪽 가운데(세로 화면은 왼쪽 버튼 줄 아래)에 놓는다
local pgui = gui.Parent
local function compact() return pgui:GetAttribute("UiCompact") == true end
local function missionPos(dy)
	if compact() then
		local y = (pgui:GetAttribute("UiMissionY") or 8) + dy
		if pgui:GetAttribute("UiNarrow") then return UDim2.new(0, 12, 0, y) end
		return UDim2.new(0.5, -130, 0, y)
	end
	return UDim2.new(0, 172, 0, 288 + dy)
end
local CARD_SIZE = UDim2.new(0, 260, 0, 116)
local cardH, scriptStart = 116, os.clock() -- 카드 높이: 마을이거나 20초가 지나면 80 (한 줄 제목 + 한 줄 목표)
local objective = create("Frame", {
	Size = CARD_SIZE, Position = CARD_POSITION,
	BackgroundColor3 = Color3.fromRGB(16, 18, 30), BackgroundTransparency = 0.12, BorderSizePixel = 0, Visible = false,
}, gui)
rounded(objective)
RunService.Heartbeat:Connect(function()
	objective.Position = missionPos(0)
	-- 장비 뽑기 / 합성 카드 연출 중에는 미션 안내를 숨긴다 (연출 위에 떠서 카드를 가렸다)
	--   * 내가 꺼 둔 것만 되돌린다: 오프닝처럼 다른 스크립트가 끈 화면을 매 프레임 다시 켜면 안 된다
	local reveal = gui.Parent and gui.Parent:FindFirstChild("GachaRevealGui")
	local showing = reveal ~= nil and reveal:FindFirstChild("GachaReveal") ~= nil
	local hiddenHere = gui:GetAttribute("HiddenForReveal") == true
	if showing and not hiddenHere then
		gui:SetAttribute("HiddenForReveal", true)
		gui.Enabled = false
	elseif not showing and hiddenHere then
		gui:SetAttribute("HiddenForReveal", nil)
		gui.Enabled = true
	end
end)
local stroke = create("UIStroke", { Color = Color3.fromRGB(225, 196, 118), Thickness = 1.5 }, objective)
local titleLabel = label({
	Size = UDim2.new(1, -20, 0, 22), Position = UDim2.new(0, 10, 0, 6), TextSize = 14, Font = Enum.Font.GothamBlack,
	TextXAlignment = Enum.TextXAlignment.Left, RichText = true,
}, objective)
local descLabel = label({
	Size = UDim2.new(1, -20, 0, 58), Position = UDim2.new(0, 10, 0, 28), TextSize = 12, Font = Enum.Font.GothamBold,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true,
}, objective)
local barBack = create("Frame", {
	Size = UDim2.new(1, -20, 0, 14), Position = UDim2.new(0, 10, 1, -24), BackgroundColor3 = Color3.fromRGB(45, 45, 65), BorderSizePixel = 0,
}, objective)
rounded(barBack)
local barFill = create("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(255, 210, 90), BorderSizePixel = 0 }, barBack)
rounded(barFill)
local barText = label({ Size = UDim2.new(1, 0, 1, 0), TextSize = 10, Font = Enum.Font.GothamBold }, barBack)
-- (11-29 시안 (i)) 튜토리얼 뒤 "다음 목표"(GuideService)도 이 카드를 그대로 쓴다: 제목 / 테두리 / 빛기둥만 청록
local GUIDE_COLOR = Color3.fromRGB(120, 200, 255)
local stepLabel = label({
	Size = UDim2.new(0, 60, 0, 22), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 6), TextSize = 11, Font = Enum.Font.GothamBold,
	TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Color3.fromRGB(150, 200, 235), Text = "", Visible = false,
}, objective)

local waypoint = nil    -- 던전 안에서 다음 방을 가리키는 빛기둥 (하늘색)
local waypointLabel = nil
local current = nil     -- 지금 미션 정보
-- 목표가 "필드 입구"인데 이미 필드에 들어왔다: 입구를 가리키면 뒤로 돌아가라는 것처럼 보이므로 화살표들을 숨긴다
-- 안내 화살표 / 빛기둥을 숨겨야 하는 때: 목표가 "마을의 던전 문"인 미션인데 지금 필드(군주를 쓰러뜨리고 임시 던전 문으로 빨려 들어가는 장면)나 던전에 있으면, 화살표가 엉뚱하게 마을을 가리키므로 숨긴다
local function guidesHidden()
	if not current then return false end
	local zone = player:GetAttribute("Zone")
	if current.TargetKey == "Field" and zone == "Field" then return true end
	if current.TargetKey == "Gate" and zone ~= "Lobby" then return true end
	return false
end
local function targetReached()
	return current ~= nil and current.TargetKey == "Field" and player:GetAttribute("Zone") == "Field"
end
local beacon = nil      -- 목표 위치의 빛기둥 Part
local beaconLabel = nil

local function clearBeacon()
	if beacon then
		beacon:Destroy()
		beacon = nil
		beaconLabel = nil
	end
end

local function placeBeacon(position, name)
	clearBeacon()
	if not position then return end
	beacon = Instance.new("Part")
	beacon.Name = "TutorialBeacon"
	beacon.Anchored = true
	beacon.CanCollide = false
	beacon.CanQuery = false
	beacon.CanTouch = false
	beacon.Material = Enum.Material.Neon
	local guide = current ~= nil and current.Guide == true
	beacon.Color = guide and GUIDE_COLOR or Color3.fromRGB(255, 220, 90)
	beacon.Transparency = 0.35
	beacon.Size = Vector3.new(6, 200, 6)
	beacon.Position = position + Vector3.new(0, 90, 0)
	beacon.Parent = workspace

	local billboard = create("BillboardGui", {
		Size = UDim2.new(0, 200, 0, 30), StudsOffset = Vector3.new(0, -85, 0), AlwaysOnTop = true, MaxDistance = 100000, -- 월드 글자는 작게: 목표 표지는 이것 하나만
	}, beacon)
	beaconLabel = label({
		Size = UDim2.new(1, 0, 1, 0), TextSize = 13, Font = Enum.Font.GothamBlack, TextStrokeTransparency = 0.2,
		TextColor3 = guide and Color3.fromRGB(170, 225, 255) or Color3.fromRGB(255, 230, 120), Text = "▼ " .. (name or "Goal"),
	}, billboard)
end

-- 새 미션이 시작되면 화면 중앙에 큼직한 카드로 먼저 보여준다 (상단 바는 눈에 잘 안 띄어서)
local lastPopupIndex = 0
local activeCard = nil
local activeWhere = nil -- 새 미션 카드 안의 "목표가 어느 쪽에 있는지" 줄 (매 프레임 갱신)
local function popupMission()
	while player:GetAttribute("IntroPlaying") do task.wait(0.2) end -- 오프닝 연출이 끝난 뒤에 보여 준다
	if not current then return end
	if activeCard then activeCard:Destroy() end -- 이전 카드가 남아 글자가 겹치지 않게
	local card = create("CanvasGroup", { -- (CanvasGroup: 글자까지 한꺼번에 부드럽게 사라지게)
		Size = UDim2.new(0, 380, 0, 92), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.14, 0),
		BackgroundColor3 = Color3.fromRGB(18, 20, 34), BackgroundTransparency = 0.08, BorderSizePixel = 0, ZIndex = 30, GroupTransparency = 1,
	}, gui)
	activeCard = card
	rounded(card, 12)
	create("UIStroke", { Color = current.Guide and GUIDE_COLOR or Color3.fromRGB(190, 168, 110), Thickness = 1.5, Transparency = 0.2 }, card)
	label({ Size = UDim2.new(1, -24, 0, 20), Position = UDim2.new(0, 14, 0, 8), TextSize = 12, Font = Enum.Font.GothamBold, RichText = true, ZIndex = 31, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 1,
		Text = current.Guide and string.format("<font color='#78c8ff'>🎯 NEXT GOAL %d / %d</font>", current.Index, current.Total)
			or string.format("<font color='#d9bd78'>MISSION %d / %d</font>", current.Index, current.Total) }, card)
	label({ Size = UDim2.new(1, -28, 0, 38), Position = UDim2.new(0, 14, 0, 28), TextSize = 14, Font = Enum.Font.GothamBold, TextWrapped = true, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 31, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextStrokeTransparency = 1,
		Text = current.Text }, card)
	activeWhere = label({ Size = UDim2.new(1, -28, 0, 18), Position = UDim2.new(0, 14, 1, -24), TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(150, 225, 170), ZIndex = 31, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 1,
		Text = current.TargetName and ("📍 " .. current.TargetName) or "" }, card)
	TweenService:Create(card, TweenInfo.new(0.4), { GroupTransparency = 0 }):Play()
	task.delay(4.5, function()
		TweenService:Create(card, TweenInfo.new(0.5), { GroupTransparency = 1 }):Play() -- 그냥 부드럽게 사라진다 (왼쪽 카드와 글자가 겹쳐 보이던 문제)
		task.wait(0.5)
		card:Destroy()
		if activeCard == card then activeCard = nil end
	end)
end

local function refresh()
	local popupKey = current and ((current.Guide and 100 or 0) + current.Index) -- (다음 목표 1 은 미션 1 과 다른 팝업)
	if current and popupKey ~= lastPopupIndex then
		lastPopupIndex = popupKey
		task.spawn(popupMission)
	end
	if not current then
		objective.Visible = false
		player:SetAttribute("TutorialCardUp", false)
		return
	end
	if current.Guide then
		titleLabel.Text = "<font color='#78c8ff'>🎯 Next goal</font>"
		stepLabel.Text = string.format("%d / %d", current.Index, current.Total)
		stepLabel.Visible = true
	else
		titleLabel.Text = string.format("<font color='#ffd966'>🎯 Mission %d/%d</font>", current.Index, current.Total)
		stepLabel.Visible = false
	end
	do -- (12-05) 미션 글의 PC 키 안내도 입력 방식에 맞게 (InputHints)
		local okH, Hints = pcall(function() return require(ReplicatedStorage:FindFirstChild("InputHints")) end)
		descLabel.Text = (okH and type(Hints) == "table") and Hints.Text(current.Text) or current.Text
	end
	local ratio = math.clamp(current.Progress / current.Goal, 0, 1)
	TweenService:Create(barFill, TweenInfo.new(0.25), { Size = UDim2.new(ratio, 0, 1, 0) }):Play()
	barText.Text = string.format("%d / %d", current.Progress, current.Goal)
	objective.Visible = true
	player:SetAttribute("TutorialCardUp", true) -- 다른 왼쪽 패널(오늘의 퀘스트)이 이 카드 아래로 비켜 준다
end

local function clearWaypoint()
	if waypoint then
		waypoint:Destroy()
		waypoint = nil
		waypointLabel = nil
	end
end

local function placeWaypoint(position, name)
	clearWaypoint()
	waypoint = Instance.new("Part")
	waypoint:SetAttribute("Label", name)
	waypoint.Name = "RoomWaypoint"
	waypoint.Anchored = true
	waypoint.CanCollide = false
	waypoint.CanQuery = false
	waypoint.CanTouch = false
	waypoint.Material = Enum.Material.Neon
	waypoint.Color = Color3.fromRGB(110, 210, 255)
	waypoint.Transparency = 0.5
	waypoint.Size = Vector3.new(1.4, 70, 1.4)
	waypoint.Transparency = 0.6
	waypoint.Position = position + Vector3.new(0, 35, 0)
	waypoint.Parent = workspace
	local billboard = create("BillboardGui", {
		Size = UDim2.new(0, 240, 0, 50), StudsOffset = Vector3.new(0, -26, 0), AlwaysOnTop = true, MaxDistance = 100000,
	}, waypoint)
	waypointLabel = label({
		Size = UDim2.new(1, 0, 1, 0), TextSize = 17, Font = Enum.Font.GothamBlack, TextStrokeTransparency = 0,
		TextColor3 = Color3.fromRGB(150, 225, 255), Text = "▼ " .. (name or "Next room"),
	}, billboard)
end

-- 영화 같은 연출 (최후의 군주): 위아래 검은 띠 + 색 바랜 화면 + 줌 -> 하얀 섬광 -> 암전 + 자막 -> (마을에서) 서서히 밝아짐
local Lighting = game:GetService("Lighting")
local cinema = {}
do
	local function bar(position)
		local frame = create("Frame", { Size = UDim2.new(1, 0, 0, 0), Position = position, AnchorPoint = Vector2.new(0, position.Y.Scale), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 90 }, gui)
		return frame
	end
	cinema.Top = bar(UDim2.new(0, 0, 0, 0))
	cinema.Bottom = bar(UDim2.new(0, 0, 1, 0))
	cinema.Flash = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 95 }, gui)
	cinema.Black = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 96 }, gui)
	cinema.Text = label({ Size = UDim2.new(1, 0, 0, 80), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), TextSize = 37, Font = Enum.Font.GothamBlack,
		TextTransparency = 1, TextStrokeTransparency = 1, ZIndex = 97, Text = "…………" }, gui)
	cinema.Color = Instance.new("ColorCorrectionEffect")
	cinema.Color.Enabled = false
	cinema.Color.Parent = Lighting
end
local fallToken = 0 -- (End 가 오면 올려서, 아직 안 돈 Fall 트윈을 취소한다)
local fallTweens = {}
local function cinemaPlay(phase)
	local camera = workspace.CurrentCamera
	if phase == "Start" then
		TweenService:Create(cinema.Top, TweenInfo.new(0.8), { Size = UDim2.new(1, 0, 0.13, 0) }):Play()
		TweenService:Create(cinema.Bottom, TweenInfo.new(0.8), { Size = UDim2.new(1, 0, 0.13, 0) }):Play()
		cinema.Color.Enabled = true
		TweenService:Create(cinema.Color, TweenInfo.new(2.2), { Saturation = -0.75, Contrast = 0.35, Brightness = -0.04, TintColor = Color3.fromRGB(255, 232, 232) }) -- (붉은 색조를 연하게: 바닥과 탄이 구분되게):Play()
		if camera then TweenService:Create(camera, TweenInfo.new(2.6, Enum.EasingStyle.Quad), { FieldOfView = 48 }):Play() end
	elseif phase == "Blast" then
		cinema.Flash.BackgroundTransparency = 0
		TweenService:Create(cinema.Flash, TweenInfo.new(0.7), { BackgroundTransparency = 1 }):Play()
		if camera then TweenService:Create(camera, TweenInfo.new(0.35), { FieldOfView = 32 }):Play() end
		TweenService:Create(cinema.Color, TweenInfo.new(0.3), { Saturation = -1, Contrast = 0.6 }):Play()
	elseif phase == "Fever" then -- 피버 포탈: 황금빛으로 번쩍 -> 검은 화면에 "FEVER TIME!" (던전에 도착하면 End 로 밝아진다)
		cinema.Flash.BackgroundColor3 = Color3.fromRGB(255, 210, 90)
		cinema.Flash.BackgroundTransparency = 0.15
		TweenService:Create(cinema.Flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
		task.delay(0.65, function() cinema.Flash.BackgroundColor3 = Color3.new(1, 1, 1) end)
		cinema.Text.Text = "🌟 FEVER TIME!"
		cinema.Text.TextColor3 = Color3.fromRGB(255, 214, 90)
		TweenService:Create(cinema.Black, TweenInfo.new(0.45), { BackgroundTransparency = 0 }):Play()
		TweenService:Create(cinema.Text, TweenInfo.new(0.4), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
		if camera then TweenService:Create(camera, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { FieldOfView = 95 }):Play() end -- 빨려 드는 느낌
	elseif phase == "Black" then
		TweenService:Create(cinema.Black, TweenInfo.new(0.5), { BackgroundTransparency = 0 }):Play()
		TweenService:Create(cinema.Text, TweenInfo.new(0.6), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
	elseif phase == "Fall" then -- (11-29 종태 님) 최후의 군주 장풍에 맞아 떨어지는 동안만: 텅 빈 하늘 대신 세상이 어둡게 가라앉는다 (열쇠 게이트 장면에는 없다)
		fallToken += 1
		local token = fallToken
		task.delay(0.5, function()
			if token ~= fallToken then return end
			fallTweens = {
				TweenService:Create(cinema.Color, TweenInfo.new(1.4, Enum.EasingStyle.Quad), { Brightness = -0.45, Contrast = 0.8, TintColor = Color3.fromRGB(200, 120, 130) }),
				TweenService:Create(cinema.Black, TweenInfo.new(1.4), { BackgroundTransparency = 0.45 }),
			}
			for _, tween in ipairs(fallTweens) do tween:Play() end
		end)
	elseif phase == "End" then
		fallToken += 1
		for _, tween in ipairs(fallTweens) do tween:Cancel() end
		fallTweens = {}
		cinema.Black.BackgroundTransparency = 0
		TweenService:Create(cinema.Black, TweenInfo.new(1.4), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(cinema.Text, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(cinema.Top, TweenInfo.new(0.8), { Size = UDim2.new(1, 0, 0, 0) }):Play()
		TweenService:Create(cinema.Bottom, TweenInfo.new(0.8), { Size = UDim2.new(1, 0, 0, 0) }):Play()
		TweenService:Create(cinema.Color, TweenInfo.new(0.8), { Saturation = 0, Contrast = 0, Brightness = 0, TintColor = Color3.new(1, 1, 1) }):Play()
		if camera then camera.FieldOfView = 70 end
		task.delay(1, function() cinema.Color.Enabled = false end)
		task.delay(0.6, function() -- (피버 글자를 원래 "…" 로 되돌린다)
			cinema.Text.Text = "…………"
			cinema.Text.TextColor3 = Color3.new(1, 1, 1)
		end)
	end
end

-- 스포트라이트 튜토리얼: 화면 전체를 어둡게 하고 눌러야 할 버튼만 밝게 뚫어서 거기로만 유도한다 (다른 곳은 눌러도 반응 없음)
--   "메뉴를 열어라" 미션: 메뉴 버튼 -> (메뉴가 열리면) 성장 탭 -> 훈련 시작 버튼 순서로 하나씩 가리킨다
local highlightToken = 0
local spot = {}
do
	local function dim(name)
		-- 클릭을 막지 않는다 (위치가 조금 어긋나도 게임 조작이 막히지 않게): 눈으로만 유도
		return create("Frame", { Name = name, Active = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45,
			BorderSizePixel = 0, ZIndex = 80, Visible = false }, gui)
	end
	spot.Top, spot.Bottom, spot.Left, spot.Right = dim("SpotTop"), dim("SpotBottom"), dim("SpotLeft"), dim("SpotRight")
	spot.Ring = create("Frame", { Name = "SpotRing", BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 81, Visible = false }, gui)
	create("UICorner", { CornerRadius = UDim.new(0, 12) }, spot.Ring)
	local ringStroke = create("UIStroke", { Color = Color3.fromRGB(255, 225, 80), Thickness = 4 }, spot.Ring)
	TweenService:Create(ringStroke, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Thickness = 10 }):Play()
	spot.Arrow = label({ Name = "SpotArrow", Size = UDim2.new(0, 260, 0, 40), BackgroundColor3 = Color3.fromRGB(255, 225, 80), BackgroundTransparency = 0,
		TextSize = 17, Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(40, 28, 0), TextStrokeTransparency = 1, ZIndex = 82, Visible = false, Text = "" }, gui)
	create("UICorner", { CornerRadius = UDim.new(0, 10) }, spot.Arrow)
end
local function spotHide()
	for key, part in pairs(spot) do
		if key ~= "Corr" then part.Visible = false end
	end
end
local function spotShow(target, text)
	local scale = (gui:FindFirstChildOfClass("UIScale") and gui:FindFirstChildOfClass("UIScale").Scale) or 1
	local pad = 8
	-- 화면 좌표가 UI 마다 조금씩 어긋나는 경우(상단 바 / 스케일)를 위해 실제로 놓인 고리 위치를 보고 보정한다
	spot.Corr = spot.Corr or Vector2.zero
	if spot.Ring.Visible then
		local error = (target.AbsolutePosition - Vector2.new(pad, pad)) - spot.Ring.AbsolutePosition
		if error.Magnitude > 1 and error.Magnitude < 400 then
			spot.Corr += error / scale
		end
	end
	local position = target.AbsolutePosition / scale - Vector2.new(pad, pad) + spot.Corr
	local size = target.AbsoluteSize / scale + Vector2.new(pad * 2, pad * 2)
	local x0, y0, x1, y1 = position.X, position.Y, position.X + size.X, position.Y + size.Y
	spot.Top.Position, spot.Top.Size = UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, y0)
	spot.Bottom.Position, spot.Bottom.Size = UDim2.new(0, 0, 0, y1), UDim2.new(1, 0, 1, -y1)
	spot.Left.Position, spot.Left.Size = UDim2.new(0, 0, 0, y0), UDim2.new(0, x0, 0, y1 - y0)
	spot.Right.Position, spot.Right.Size = UDim2.new(0, x1, 0, y0), UDim2.new(1, -x1, 0, y1 - y0)
	spot.Ring.Position, spot.Ring.Size = UDim2.new(0, x0, 0, y0), UDim2.new(0, size.X, 0, size.Y)
	-- 말풍선: 대상 오른쪽 (화면 오른쪽 끝이면 아래쪽)
	local viewport = workspace.CurrentCamera.ViewportSize / scale
	if x1 + 280 < viewport.X then
		spot.Arrow.Position = UDim2.new(0, x1 + 12, 0, y0 + (y1 - y0) / 2 - 20)
		spot.Arrow.Text = "◀ " .. text
	else
		spot.Arrow.Position = UDim2.new(0, math.max(8, x0 - 40), 0, y1 + 12)
		spot.Arrow.Text = "▲ " .. text
	end
	for key, part in pairs(spot) do
		if key ~= "Corr" then part.Visible = true end
	end
end
local function runHighlight(kind)
	highlightToken += 1
	local token = highlightToken
	spotHide()
	if kind ~= "Menu" then return end
	task.spawn(function()
		while token == highlightToken do
			local hud = player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("HUD")
			local target, text
			if hud then
				local menuButton, growthTab, trainButton
				for _, descendant in ipairs(hud:GetDescendants()) do
					if descendant:IsA("TextButton") and descendant.Visible then
						if descendant.Text == "📋 Menu(B)" then menuButton = descendant end
						if descendant:IsA("TextButton") and string.find(descendant.Text, "Skills·Growth", 1, true) and descendant.Parent and descendant.Parent.Visible then growthTab = descendant end
						if descendant.Text == "Start Training" and not trainButton then trainButton = descendant end
					end
				end
				if growthTab then
					if growthTab.BackgroundColor3.B < 0.8 then
						target, text = growthTab, "Tap the Skills/Growth tab!"
					elseif trainButton then
						target, text = trainButton, "Tap Start Training!"
					end
				elseif menuButton then
					target, text = menuButton, "Open the menu! (B)"
				end
			end
			if target and target.AbsoluteSize.X > 0 then
				spotShow(target, text)
			else
				spotHide()
			end
			task.wait(0.1)
		end
		spotHide()
	end)
end

-- 키 안내 카드: 키 모양 큰 글자 + 설명 (잠깐 떠 있다가 사라진다)
local activePrompt = nil
local function showPrompt(data)
	if activePrompt then activePrompt:Destroy() end
	do -- (12-05) 터치 / 패드면 PC 키 안내를 그 입력 방식의 버튼 안내로 바꾼다 (InputHints)
		local okH, Hints = pcall(function() return require(ReplicatedStorage:FindFirstChild("InputHints")) end)
		if okH and type(Hints) == "table" and type(data) == "table" then
			data = table.clone(data)
			if type(data.Key) == "string" and #data.Key == 1 then data.Key = Hints.Cap(data.Key) end
			data.Title, data.Text = Hints.Text(data.Title), Hints.Text(data.Text)
		end
	end
	-- 안내 카드는 항상 화면 왼쪽 아래 측면에 둔다: 가운데(캐릭터 / 몬스터 / 조준점)를 가리지 않고, 위쪽 배너 / 아래 스킬 바와도 겹치지 않는다
	local sideBase = (player:GetAttribute("Zone") == "Dungeon") and 210 or 112 -- 던전에서는 왼쪽 아래 특성 패널 위
	player:SetAttribute("SidePromptUp", true)
	local small = compact() -- 작은 화면: 아래 가운데(스킬 바 위)에 줄여서 띄운다 (왼쪽 아래는 조이스틱 자리)
	local promptY = pgui:GetAttribute("UiPromptY") or -sideBase
	local card = create("Frame", { Size = UDim2.new(0, 268, 0, 96), AnchorPoint = small and Vector2.new(0.5, 1) or Vector2.new(0, 1),
		Position = small and UDim2.new(0.5, 0, 1, 140) or UDim2.new(0, 172, 1, -sideBase + 26),
		BackgroundColor3 = Color3.fromRGB(18, 20, 34), BackgroundTransparency = 0.1, BorderSizePixel = 0, ZIndex = 70 }, gui)
	activePrompt = card
	rounded(card, 12)
	-- (12-03) 카드는 아래에서 살짝 올라온다. 예전엔 화면 밖(x=-320)에서 옆으로 미끄러져 들어와 왼쪽 메뉴 독을 지나갔다
	--   (Studio 로그: TutorialHUD/Frame (-146,511) ↔ DockSettings). 가로로는 처음부터 제자리라 독과 겹치지 않는다.
	TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = small and UDim2.new(0.5, 0, 1, promptY) or UDim2.new(0, 172, 1, -sideBase) }):Play()
	if small then create("UIScale", { Scale = 0.8 }, card) end
	create("UIStroke", { Color = Color3.fromRGB(190, 168, 110), Thickness = 1.5, Transparency = 0.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
	local keycap = create("Frame", { Size = UDim2.new(0, 46, 0, 46), Position = UDim2.new(0, 12, 0, 12), BackgroundColor3 = Color3.fromRGB(232, 232, 240), BorderSizePixel = 0, ZIndex = 71 }, card)
	rounded(keycap, 9)
	label({ Size = UDim2.new(1, 0, 1, 0), Text = data.Key or "?", TextSize = ((utf8.len(data.Key or "") or 1) > 2) and 14 or 24, -- (AUTO / Start 처럼 긴 패드·터치 글자는 작게)
		 Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(30, 34, 50), TextStrokeTransparency = 1, ZIndex = 72 }, keycap)
	label({ Size = UDim2.new(1, -82, 0, 20), Position = UDim2.new(0, 68, 0, 8), Text = data.Title or "", TextSize = 14, Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(235, 210, 140), TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 1, ZIndex = 71 }, card)
	label({ Size = UDim2.new(1, -82, 0, 58), Position = UDim2.new(0, 68, 0, 28), Text = data.Text or "", TextSize = 11, Font = Enum.Font.GothamMedium, TextWrapped = true, TextColor3 = Color3.fromRGB(205, 210, 228),
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextStrokeTransparency = 1, ZIndex = 71 }, card)
	task.delay(math.min(data.Duration or 5, 6), function() -- (안내 카드는 길어도 6초: 오래 떠 있으면 화면이 복잡하다)
		if card.Parent then
			TweenService:Create(card, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			task.wait(0.4)
			card:Destroy()
		end
		if activePrompt == card then
			activePrompt = nil
			player:SetAttribute("SidePromptUp", false)
		end
	end)
end

-- 첫 장비 지급 연출: 화면 가운데 위쪽에서 장비 카드 3장이 차례로 돌다가 멈추며 등급 색으로 번쩍인다
-- (큰 아이콘 + 등급 + 이름 + 능력치 한 줄. 장비는 이미 지급되어 장착됐다)
local reelActive = false
local function playReel(list)
	if reelActive or typeof(list) ~= "table" or #list == 0 then return end
	reelActive = true
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if pg then pg:SetAttribute("ReelPlaying", true) end -- (R 자동 공격 안내는 카드가 끝난 뒤에: PlayerClient)
	local waitStart = os.clock() -- "환영합니다, 사냥꾼!" 글자가 사라진 뒤에 카드가 나온다 (둘이 겹쳐 보였다)
	while pg and pg:FindFirstChild("ArrivalGui") and os.clock() - waitStart < 6 do task.wait(0.1) end
	local G = Config.Gear
	local ICONS = { Armor = "🛡", Gloves = "🧤", Boots = "👢", Helmet = "⛑", Ring = "💍", Necklace = "📿" }
	local ORDER = { "Armor", "Gloves", "Boots", "Helmet", "Ring", "Necklace" }
	local CARD_W, CARD_H, GAP = 148, 176, 16
	local count = #list
	local panelW = count * CARD_W + (count - 1) * GAP + 56
	local panel = create("Frame", {
		Size = UDim2.new(0, panelW, 0, 300), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.015, 0),
		BackgroundColor3 = Color3.fromRGB(20, 18, 36), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 70,
	}, gui)
	rounded(panel, 18)
	create("UIScale", { Scale = 0.72 }, panel) -- 작게 위쪽으로: 아래 튜토리얼 안내와 화면 가운데를 가리지 않는다
	create("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(140, 130, 190)), Rotation = 90 }, panel)
	local panelStroke = create("UIStroke", { Color = Color3.fromRGB(255, 205, 110), Thickness = 2.5, Transparency = 1 }, panel)
	local title = label({ Size = UDim2.new(1, 0, 0, 38), Position = UDim2.new(0, 0, 0, 10), TextSize = 22, Font = Enum.Font.GothamBlack,
		Text = "🎁 First gear granted!", TextColor3 = Color3.fromRGB(255, 226, 140), TextTransparency = 1, TextStrokeTransparency = 1, ZIndex = 71 }, panel)
	local footer = label({ Size = UDim2.new(1, -40, 0, 40), Position = UDim2.new(0, 20, 1, -50), TextSize = 12, TextWrapped = true,
		TextColor3 = Color3.fromRGB(205, 212, 238), Text = "🎰 Want more pulls? Use tickets at the gacha machine in town! Daily quests have pulls too", TextTransparency = 1, ZIndex = 71 }, panel)
	TweenService:Create(panel, TweenInfo.new(0.3), { BackgroundTransparency = 0.04 }):Play()
	TweenService:Create(panelStroke, TweenInfo.new(0.3), { Transparency = 0.15 }):Play()
	TweenService:Create(title, TweenInfo.new(0.3), { TextTransparency = 0, TextStrokeTransparency = 0.5 }):Play()
	TweenService:Create(footer, TweenInfo.new(0.7), { TextTransparency = 0 }):Play()

	local cards = {}
	for index = 1, count do
		local x = (panelW - (count * CARD_W + (count - 1) * GAP)) / 2 + (index - 1) * (CARD_W + GAP)
		local holder = create("Frame", { Size = UDim2.new(0, CARD_W, 0, CARD_H), Position = UDim2.new(0, x, 0, 58), BackgroundTransparency = 1, ZIndex = 71 }, panel)
		local glow = create("Frame", { Size = UDim2.new(1, 18, 1, 18), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 70 }, holder)
		rounded(glow, 22)
		local frame = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(16, 16, 30), BorderSizePixel = 0, ZIndex = 72 }, holder)
		rounded(frame, 16)
		local stroke = create("UIStroke", { Color = Color3.fromRGB(70, 76, 108), Thickness = 2 }, frame)
		local rarityText = label({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 0, 8), TextSize = 12, Font = Enum.Font.GothamBlack, Text = "", ZIndex = 73 }, frame)
		local icon = label({ Size = UDim2.new(1, 0, 0, 62), Position = UDim2.new(0, 0, 0, 30), TextSize = 46, Text = "❔", TextTransparency = 0.35, ZIndex = 73 }, frame)
		local slotText = label({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0, 94), TextSize = 12, Font = Enum.Font.GothamBold, Text = "?", TextColor3 = Color3.fromRGB(150, 160, 190), ZIndex = 73 }, frame)
		local nameText = label({ Size = UDim2.new(1, -10, 0, 34), Position = UDim2.new(0, 5, 0, 114), TextSize = 13, Font = Enum.Font.GothamBlack, TextWrapped = true, Text = "", ZIndex = 73 }, frame)
		local statText = label({ Size = UDim2.new(1, -10, 0, 18), Position = UDim2.new(0, 5, 1, -26), TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(150, 220, 255), Text = "", TextTransparency = 1, ZIndex = 73 }, frame)
		local scale = create("UIScale", { Scale = 0.6 }, holder)
		TweenService:Create(scale, TweenInfo.new(0.35 + index * 0.08, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		cards[index] = { Holder = holder, Glow = glow, Frame = frame, Stroke = stroke, Rarity = rarityText, Icon = icon, Slot = slotText, Name = nameText, Stat = statText, Scale = scale }
	end

	-- 별가루: 멈추는 카드에서 사방으로 튀어나간다 (등급이 높을수록 많이)
	local function sparkle(card, color, amount)
		for _ = 1, amount do
			local angle = math.random() * math.pi * 2
			local dist = 50 + math.random() * 70
			local star = label({ Size = UDim2.new(0, 22, 0, 22), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Text = "★",
				TextSize = 12 + math.random(0, 12), TextColor3 = color, Font = Enum.Font.GothamBlack, ZIndex = 74 }, card.Holder)
			TweenService:Create(star, TweenInfo.new(0.6 + math.random() * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.new(0.5, math.cos(angle) * dist, 0.5, math.sin(angle) * dist), TextTransparency = 1, Rotation = math.random(-90, 90),
			}):Play()
			game:GetService("Debris"):AddItem(star, 1.1)
		end
	end

	-- 돌아가는 동안: 아이콘 / 부위 이름이 빠르게 바뀐다 -> 왼쪽부터 차례로 멈춘다
	local startedAt = os.clock()
	local done = 0
	local stopAt = {}
	for index = 1, count do stopAt[index] = 0.4 + (index - 1) * 0.22 end
	while done < count do
		local elapsed = os.clock() - startedAt
		for index, card in ipairs(cards) do
			local item = list[index]
			if not card.Stopped then
				if elapsed >= stopAt[index] then
					card.Stopped = true
					done += 1
					local color = G.RarityColors[item.Rarity]
					SoundBank.Play(game:GetService("SoundService"), "Reel_Stop", { Pitch = 0.92 + 0.12 * index })
					card.Icon.Text = ICONS[item.Key or ""] or "🎁"
					card.Icon.TextTransparency = 0
					card.Slot.Text = item.Slot
					card.Slot.TextColor3 = Color3.fromRGB(205, 210, 235)
					card.Name.Text = item.Name
					card.Name.TextColor3 = color
					card.Rarity.Text = G.RarityNames[item.Rarity]
					card.Rarity.TextColor3 = color
					card.Stroke.Color = color
					card.Stroke.Thickness = 3.5
					card.Frame.BackgroundColor3 = color:Lerp(Color3.fromRGB(16, 16, 30), 0.82)
					if item.Key then
						local ok, text = pcall(function() return Config.FormatGearStat(item.Key, Config.GetGearStat(item.Key, item.Rarity, 0)) end)
						if ok then card.Stat.Text = text end
					end
					TweenService:Create(card.Stat, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
					card.Glow.BackgroundColor3 = color
					card.Glow.BackgroundTransparency = 0.35
					TweenService:Create(card.Glow, TweenInfo.new(0.7), { BackgroundTransparency = 1 }):Play()
					card.Scale.Scale = 1.18
					TweenService:Create(card.Scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
					sparkle(card, color, 6 + item.Rarity * 4)
				else
					local key = ORDER[math.random(#ORDER)]
					card.Icon.Text = ICONS[key]
					card.Slot.Text = "…"
				end
			end
		end
		task.wait(0.07)
	end
	task.wait(0.8)
	for _, inst in ipairs({ panel, panelStroke, title, footer }) do
		local prop = inst:IsA("Frame") and "BackgroundTransparency" or inst:IsA("UIStroke") and "Transparency" or "TextTransparency"
		TweenService:Create(inst, TweenInfo.new(0.35), { [prop] = 1 }):Play()
	end
	for _, card in ipairs(cards) do
		TweenService:Create(card.Frame, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(card.Stroke, TweenInfo.new(0.35), { Transparency = 1 }):Play()
		for _, text in ipairs({ card.Rarity, card.Icon, card.Slot, card.Name, card.Stat }) do
			TweenService:Create(text, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
		end
	end
	task.wait(0.4)
	panel:Destroy()
	reelActive = false
	if pg then pg:SetAttribute("ReelPlaying", nil) end
end

-- 최후의 군주를 진짜로 쓰러뜨렸을 때: 화면 번쩍 -> 큰 제목 -> 보상 카드(골드 / 티켓 / 이번 주 신화 장비) -> 보스 러시 개방 안내
local function playFinalVictory(data)
	local ICONS = { Armor = "🛡", Gloves = "🧤", Boots = "👢", Helmet = "⛑", Ring = "💍", Necklace = "📿" }
	local GOLD = Color3.fromRGB(255, 218, 110)
	local root = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, ZIndex = 80 }, gui)
	local function commaText(n)
		local s = tostring(math.floor(n or 0))
		return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
	end
	local function sparkles(parent, color, amount, reach)
		for _ = 1, amount do
			local angle = math.random() * math.pi * 2
			local dist = reach * (0.4 + math.random() * 0.6)
			local star = label({ Size = UDim2.new(0, 24, 0, 24), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Text = "★", TextSize = 14 + math.random(0, 14), TextColor3 = color, Font = Enum.Font.GothamBlack, ZIndex = 83 }, parent)
			TweenService:Create(star, TweenInfo.new(0.8 + math.random() * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.new(0.5, math.cos(angle) * dist, 0.5, math.sin(angle) * dist), TextTransparency = 1, Rotation = math.random(-120, 120),
			}):Play()
			game:GetService("Debris"):AddItem(star, 1.6)
		end
	end
	pcall(SoundBank.Play, game:GetService("SoundService"), "Dungeon_Clear")
	-- 1) 번쩍
	local flash = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.1, BorderSizePixel = 0, ZIndex = 81 }, root)
	TweenService:Create(flash, TweenInfo.new(0.9), { BackgroundTransparency = 1 }):Play()
	-- 2) 큰 제목
	local banner = label({ Size = UDim2.new(1, 0, 0, 70), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.26, 0), Text = "👑 THE FINAL LORD HAS FALLEN", TextSize = 38, Font = Enum.Font.GothamBlack,
		TextColor3 = GOLD, TextStrokeTransparency = 0.2, TextStrokeColor3 = Color3.fromRGB(90, 40, 10), TextTransparency = 1, ZIndex = 84 }, root)
	local bannerScale = create("UIScale", { Scale = 1.7 }, banner)
	TweenService:Create(banner, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
	TweenService:Create(bannerScale, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	sparkles(banner, GOLD, 26, 380)
	task.wait(1.2)
	-- 3) 보상 카드 (한 장씩 튀어나온다)
	local cards = {}
	local function addCard(width, build)
		local holder = create("Frame", { Size = UDim2.new(0, width, 0, 150), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.52, 0), BackgroundTransparency = 1, ZIndex = 82 }, root)
		local frame = create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(24, 20, 40), BorderSizePixel = 0, ZIndex = 83 }, holder)
		rounded(frame, 16)
		build(frame)
		local scale = create("UIScale", { Scale = 0 }, holder)
		table.insert(cards, { Holder = holder, Frame = frame, Scale = scale })
		return cards[#cards]
	end
	addCard(190, function(frame)
		create("UIStroke", { Color = GOLD, Thickness = 3 }, frame)
		label({ Size = UDim2.new(1, 0, 0, 50), Position = UDim2.new(0, 0, 0, 16), Text = "💰", TextSize = 40, ZIndex = 84 }, frame)
		label({ Size = UDim2.new(1, -10, 0, 40), Position = UDim2.new(0, 5, 0, 74), Text = string.format("+%s G", commaText(data.Gold)), TextSize = 21, Font = Enum.Font.GothamBlack, TextColor3 = GOLD, ZIndex = 84 }, frame)
	end)
	addCard(150, function(frame)
		create("UIStroke", { Color = Color3.fromRGB(215, 160, 255), Thickness = 3 }, frame)
		label({ Size = UDim2.new(1, 0, 0, 50), Position = UDim2.new(0, 0, 0, 16), Text = "🎫", TextSize = 40, ZIndex = 84 }, frame)
		label({ Size = UDim2.new(1, -10, 0, 40), Position = UDim2.new(0, 5, 0, 74), Text = string.format("+%d", data.Tickets or 0), TextSize = 26, Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(225, 180, 255), ZIndex = 84 }, frame)
	end)
	local item = data.Item
	if item then
		local slotDef = Config.GetGearSlot(item.Slot)
		local color = Config.Gear.RarityColors[item.Rarity or 5] or Color3.fromRGB(255, 120, 255)
		addCard(200, function(frame)
			local stroke = create("UIStroke", { Color = color, Thickness = 4 }, frame)
			local rainbow = create("UIGradient", { Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)), ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 80)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 255, 120)), ColorSequenceKeypoint.new(0.75, Color3.fromRGB(80, 200, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 80, 80)),
			}) }, stroke)
			TweenService:Create(rainbow, TweenInfo.new(2, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 }):Play()
			label({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 0, 8), Text = Config.Gear.RarityNames[item.Rarity or 5] or "", TextSize = 13, Font = Enum.Font.GothamBlack, TextColor3 = color, ZIndex = 84 }, frame)
			require(game:GetService("ReplicatedStorage"):WaitForChild("ClientKit")).medal(frame, { Size = 56, Position = UDim2.new(0.5, -28, 0, 28), Color = color, Icon = ICONS[item.Slot] or "🎁", TextSize = 28, Tier = item.Rarity or 5, ZIndex = 84 })
			label({ Size = UDim2.new(1, -10, 0, 30), Position = UDim2.new(0, 5, 0, 78), Text = slotDef and slotDef.Names[item.Rarity or 5] or "", TextSize = 14, Font = Enum.Font.GothamBlack, TextWrapped = true, TextColor3 = Color3.fromRGB(245, 245, 255), ZIndex = 84 }, frame)
			local setDef = item.Set and Config.Sets[item.Set]
			local uniqueDef = item.Unique and Config.Uniques[item.Unique]
			if setDef then label({ Size = UDim2.new(1, -10, 0, 16), Position = UDim2.new(0, 5, 0, 110), Text = (setDef.Icon or "★") .. " " .. setDef.Name, TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = setDef.Color, ZIndex = 84 }, frame) end
			if uniqueDef then label({ Size = UDim2.new(1, -10, 0, 16), Position = UDim2.new(0, 5, 0, 127), Text = "★ " .. uniqueDef.Name, TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(255, 190, 90), ZIndex = 84 }, frame) end
		end)
	end
	-- 가로로 펼친다
	local totalWidth, gap = 0, 18
	for _, card in ipairs(cards) do totalWidth += card.Holder.Size.X.Offset end
	totalWidth += gap * (#cards - 1)
	local cursor = -totalWidth / 2
	for index, card in ipairs(cards) do
		local width = card.Holder.Size.X.Offset
		card.Holder.Position = UDim2.new(0.5, cursor + width / 2, 0.52, 0)
		cursor += width + gap
		task.delay((index - 1) * 0.45, function()
			TweenService:Create(card.Scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			sparkles(card.Holder, index == 3 and Color3.fromRGB(255, 160, 255) or GOLD, index == 3 and 22 or 10, 120)
			pcall(SoundBank.Play, game:GetService("SoundService"), index == 3 and "Rare_Drop" or "Reel_Stop", { Pitch = 0.9 + 0.1 * index })
		end)
	end
	task.wait(#cards * 0.45 + 0.8)
	-- 4) 아래 줄: 이번 주 보상 안내 + 보스 러시 개방
	local note = data.Item and "🎁 This week's Mythic reward!" or "👑 This week's Mythic reward was already claimed (resets Thursday)"
	local noteLabel = label({ Size = UDim2.new(1, 0, 0, 24), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.52, 100), Text = note, TextSize = 14, Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(235, 230, 255), TextStrokeTransparency = 0.4, TextTransparency = 1, ZIndex = 84 }, root)
	local rushLabel = label({ Size = UDim2.new(1, 0, 0, 30), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.52, 132), Text = "🌀 The Boss Rush is open!", TextSize = 20, Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(220, 130, 255), TextStrokeTransparency = 0.3, TextTransparency = 1, ZIndex = 84 }, root)
	TweenService:Create(noteLabel, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	task.wait(0.8)
	TweenService:Create(rushLabel, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	task.wait(5)
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant:IsA("TextLabel") then
			TweenService:Create(descendant, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		elseif descendant:IsA("Frame") and descendant.BackgroundTransparency < 1 then
			TweenService:Create(descendant, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
		elseif descendant:IsA("UIStroke") then
			TweenService:Create(descendant, TweenInfo.new(0.6), { Transparency = 1 }):Play()
		end
	end
	task.wait(0.7)
	root:Destroy()
end

Remotes.Tutorial.OnClientEvent:Connect(function(action, data)
	if action == "Reel" then
		task.spawn(playReel, data)
		return
	end
	if action == "FinalVictory" then
		task.spawn(playFinalVictory, data)
		return
	end
	if action == "Prompt" then
		showPrompt(data)
		return
	elseif action == "PromptHide" then
		if activePrompt then
			activePrompt:Destroy()
			activePrompt = nil
		end
		return
	end
	if action == "Step" then
		runHighlight(data.Highlight)
	elseif action ~= "Cinema" and action ~= "Waypoint" and action ~= "WaypointClear" and action ~= "WaypointMove" then
		runHighlight(nil)
	end
	if action == "Cinema" then
		cinemaPlay(data)
		return
	end
	if action == "Freeze" then -- 연습장 NEAR MISS "시간 정지": 화면이 회색빛 푸른 톤으로 가라앉는다
		cinema.Color.Enabled = true
		if data then
			TweenService:Create(cinema.Color, TweenInfo.new(0.25), { Saturation = -0.85, Contrast = 0.2, Brightness = -0.06, TintColor = Color3.fromRGB(190, 210, 255) }):Play()
		else
			TweenService:Create(cinema.Color, TweenInfo.new(0.4), { Saturation = 0, Contrast = 0, Brightness = 0, TintColor = Color3.new(1, 1, 1) }):Play()
			task.delay(0.5, function() cinema.Color.Enabled = false end)
		end
		return
	end
	if action == "Prompt" or action == "PromptHide" or action == "Freeze" then return end -- 키 안내 카드는 위쪽 핸들러가 처리한다 (미션 표시는 건드리지 않는다)
	if action == "Waypoint" then
		placeWaypoint(data.Pos, data.Name)
		return
	elseif action == "WaypointClear" then
		clearWaypoint()
		return
	elseif action == "WaypointMove" then -- 움직이는 대상(첫 구역 군주)을 따라 길잡이 빛기둥도 같이 움직인다
		if waypoint and data and data.Pos then waypoint.Position = data.Pos + Vector3.new(0, 35, 0) end
		return
	end
	if action == "Step" then
		local newStep = current == nil or current.Index ~= data.Index or (current.Guide == true) ~= (data.Guide == true)
		current = data
		if newStep then
			placeBeacon(data.Target, data.TargetName)
			stroke.Color = Color3.fromRGB(120, 255, 150)
			TweenService:Create(stroke, TweenInfo.new(0.8), { Color = data.Guide and GUIDE_COLOR or Color3.fromRGB(255, 210, 90) }):Play()
		end
		refresh()
	else
		current = nil
		clearBeacon()
		refresh()
	end
end)

-- 시점 둘러보기 미션: 카메라가 좌우로 돈 각도를 모아서 30도(= 10%)마다 서버에 알린다
local lastYaw, lookAccum = nil, 0
RunService.RenderStepped:Connect(function()
	local camera = workspace.CurrentCamera
	if not (current and current.Look == true and camera) then
		lastYaw, lookAccum = nil, 0
		return
	end
	local look = camera.CFrame.LookVector
	local yaw = math.atan2(look.X, look.Z)
	if lastYaw then
		local delta = math.abs(math.atan2(math.sin(yaw - lastYaw), math.cos(yaw - lastYaw)))
		lookAccum += math.deg(delta)
		while lookAccum >= 30 do
			lookAccum -= 30
			Remotes.Tutorial:FireServer("Look")
		end
	end
	lastYaw = yaw
end)

RunService.RenderStepped:Connect(function()
	if waypoint and waypointLabel then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local flat = Vector3.new(root.Position.X - waypoint.Position.X, 0, root.Position.Z - waypoint.Position.Z).Magnitude
			waypointLabel.Text = string.format("▼ %s  %dm", waypoint:GetAttribute("Label") or "Next room", math.floor(flat + 0.5))
			local lobbyNow = player:GetAttribute("Zone") == "Lobby" -- 마을에서는 목표 표지 하나만 보이게 (다음 구역 길잡이는 숨긴다)
			waypoint.Transparency = lobbyNow and 1 or (flat < 30 and 0.92 or 0.6)
			local wGui = waypoint:FindFirstChildOfClass("BillboardGui")
			if wGui then wGui.Enabled = not lobbyNow end
		end
	end
	-- 마을에서는 미션 카드를 작게: 제목 한 줄 + 목표 한 줄 + 진행 막대
	local small = (player:GetAttribute("Zone") == "Lobby" or os.clock() - scriptStart > 20) and not (current and current.Guide) -- (다음 목표는 마을에서도 두 줄: 둘째 줄이 할 일 설명)
	local wantH = small and 80 or 116
	if cardH ~= wantH then
		cardH = wantH
		objective.Size = UDim2.new(0, 260, 0, wantH)
		descLabel.Size = small and UDim2.new(1, -20, 0, 18) or UDim2.new(1, -20, 0, 58)
		descLabel.TextSize = small and 13 or 14
		descLabel.TextWrapped = not small
		descLabel.TextTruncate = small and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None
		player:SetAttribute("TutorialCardH", wantH)
	end
	-- 던전 안에서는 던전 UI 와 겹치지 않게 숨긴다
	objective.Visible = current ~= nil and player:GetAttribute("Zone") ~= "Dungeon"
	if beacon and beaconLabel and current then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local flat = Vector3.new(root.Position.X - beacon.Position.X, 0, root.Position.Z - beacon.Position.Z).Magnitude
			beaconLabel.Text = string.format("▼ %s  %dm", current.TargetName or "Goal", math.floor(flat + 0.5))
			-- 메뉴 / 강화창이 화면을 가려도 상단 바에서 방향과 거리를 알 수 있게 한다 (북쪽 = -Z, 동쪽 = +X)
			local dx, dz = beacon.Position.X - root.Position.X, beacon.Position.Z - root.Position.Z
			local compass = { "east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast" }
			local index = math.floor((math.atan2(dz, dx) / (math.pi / 4)) % 8 + 0.5) % 8 + 1
			local where = compass[index]
			local camera = workspace.CurrentCamera
			local meters = math.floor(flat + 0.5)
			if camera then -- 보는 방향 기준으로 "앞 / 뒤 / 왼쪽 / 오른쪽" (가까울수록 "바로 ~에 있어요!")
				local rel = camera.CFrame:VectorToObjectSpace(Vector3.new(dx, 0, dz))
				local angle = math.deg(math.atan2(rel.X, -rel.Z))
				local side = math.abs(angle) <= 45 and "ahead" or math.abs(angle) >= 135 and "behind" or angle > 0 and "to the right" or "to the left"
				if flat < 45 then
					where = "Right " .. side .. "!"
				else
					where = side .. " (" .. where .. ")"
				end
			end
			local line = targetReached() and "👑 Hunt here and find the Lord!" or (guidesHidden() and "" or string.format("📍 %s  %s  %dm", current.TargetName or "Goal", where, meters))
			barText.Text = cardH <= 80 and string.format("%d / %d", current.Progress, current.Goal) or string.format("%d / %d     %s", current.Progress, current.Goal, line)
			if activeWhere and activeWhere.Parent then activeWhere.Text = line end
			beacon.Transparency = guidesHidden() and 1 or (flat < 40 and 0.85 or 0.35) -- 가까워지면 투명하게 (시야 방해 방지). 필드에 들어왔으면 입구 표지는 숨긴다
			local board = beacon:FindFirstChildOfClass("BillboardGui")
			if board then board.Enabled = not guidesHidden() end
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

-- 화면 가장자리 화살표: 목표가 화면 밖에 있으면 그쪽을 가리키는 화살표 + 이름 + 거리를 보여준다
-- (빛기둥이 멀리 있어서 안 보일 때도 어디로 가야 하는지 알 수 있게)
do
	local camera = workspace.CurrentCamera
	local function makeArrow(color)
		local frame = create("Frame", {
			Size = UDim2.new(0, 120, 0, 70), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false, ZIndex = 50,
		}, gui)
		local arrow = label({
			Size = UDim2.new(0, 56, 0, 56), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0),
			Text = "▶", TextSize = 46, Font = Enum.Font.GothamBlack, TextColor3 = color, TextStrokeTransparency = 0, ZIndex = 50,
		}, frame)
		local text = label({
			Size = UDim2.new(1, 0, 0, 20), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 52),
			Text = "", TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = color, TextStrokeTransparency = 0, ZIndex = 50,
		}, frame)
		return frame, arrow, text
	end
	local goalFrame, goalArrow, goalText = makeArrow(Color3.fromRGB(255, 225, 90))
	local wayFrame, wayArrow, wayText = makeArrow(Color3.fromRGB(130, 220, 255))

	local function point(frame, arrow, text, worldPosition, name)
		local viewport = camera.ViewportSize
		local uiScale = gui:FindFirstChildOfClass("UIScale")
		local k = uiScale and uiScale.Scale or 1 -- UI 자동 축소(UIScale) 때문에 화면 픽셀 좌표를 나눠서 맞춘다
		local screen, onScreen = camera:WorldToViewportPoint(worldPosition)
		local center = viewport / 2
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local distance = root and math.floor((root.Position - worldPosition).Magnitude + 0.5) or 0
		text.Text = string.format("%s  %dm", name or "Goal", distance)
		-- 카메라 뒤쪽이면 방향이 뒤집히므로 보정
		local direction = Vector2.new(screen.X, screen.Y) - center
		if screen.Z < 0 then
			direction = -direction
		end
		if onScreen and screen.Z > 0 and math.abs(direction.X) < viewport.X * 0.42 and math.abs(direction.Y) < viewport.Y * 0.38 then
			-- 화면 안에 보이면 목표 바로 위에 아래쪽 화살표
			frame.Position = UDim2.fromOffset(screen.X / k, math.max(60, screen.Y - 90) / k)
			arrow.Rotation = 90
			text.Visible = false -- 화면 안에서는 월드 글자가 이미 있으니 중복 글자를 뺀다
		else
			text.Visible = true
			if direction.Magnitude < 1 then
				direction = Vector2.new(0, -1)
			end
			local unit = direction.Unit
			local margin = 80
			local scaleX = (viewport.X / 2 - margin) / math.max(math.abs(unit.X), 0.001)
			local scaleY = (viewport.Y / 2 - margin) / math.max(math.abs(unit.Y), 0.001)
			local edge = center + unit * math.min(scaleX, scaleY)
			frame.Position = UDim2.fromOffset(edge.X / k, edge.Y / k)
			arrow.Rotation = math.deg(math.atan2(unit.Y, unit.X))
		end
		frame.Visible = true
	end

	RunService.RenderStepped:Connect(function()
		local inDungeon = player:GetAttribute("Zone") == "Dungeon"
		if current and current.Target and not inDungeon and not guidesHidden() then
			point(goalFrame, goalArrow, goalText, current.Target, current.TargetName)
		else
			goalFrame.Visible = false
		end
		if waypoint and player:GetAttribute("Zone") ~= "Lobby" then
			point(wayFrame, wayArrow, wayText, waypoint.Position - Vector3.new(0, 70, 0), "Next zone")
		else
			wayFrame.Visible = false
		end
	end)
end

-- 발밑 길 안내 화살표 (HUD 느낌): 캐릭터 발 앞 바닥에 겹화살표(»)가 떠서 미션 목표 쪽을 가리킨다. 내 화면에만 보인다 (Camera 안에 둔다)
-- 목표에 가까워지면(25m) / 던전 / 큰 창이 열려 있으면 숨는다. 눈부시지 않게 은은한 노란색 + 반투명.
do
	local GUIDE_COLOR = Color3.fromRGB(235, 195, 95)
	local folder = Instance.new("Folder")
	folder.Name = "TutorialGuideArrow"
	local bars = {} -- { Part, Local (화살표 기준 CFrame), Row (1 = 앞쪽 꺾쇠, 2 = 뒤쪽) }
	local function chevron(offsetZ, row)
		local tip = Vector3.new(0, 0, offsetZ - 1)
		for _, side in ipairs({ -1, 1 }) do
			local tail = Vector3.new(side * 1.3, 0, offsetZ + 0.3)
			local part = Instance.new("Part")
			part.Name = "GuideBar"
			part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
			part.Material = Enum.Material.Neon
			part.Color = GUIDE_COLOR
			part.Transparency = 1
			part.Size = Vector3.new(0.7, 0.16, (tip - tail).Magnitude + 0.3)
			part.Parent = folder
			table.insert(bars, { Part = part, Local = CFrame.lookAt((tip + tail) / 2, tip), Row = row })
		end
	end
	chevron(0, 1)
	chevron(1.3, 2)
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local shown = false
	local function hide()
		if not shown then return end
		shown = false
		for _, bar in ipairs(bars) do bar.Part.Transparency = 1 end
	end
	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if folder.Parent ~= camera then folder.Parent = camera end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local target = current and current.Target
		if not (root and humanoid and humanoid.Health > 0 and typeof(target) == "Vector3")
			or player:GetAttribute("Zone") == "Dungeon" or player:GetAttribute("ModalOpen") or player:GetAttribute("ChestOpening") or guidesHidden() then
			hide()
			return
		end
		local flat = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
		if flat.Magnitude < 25 then hide() return end
		local dir = flat.Unit
		-- 캐릭터에 가려지지 않게 머리 위 높이(캐릭터 앞쪽)에 떠 있는다: 어느 시점에서도 보이고, 살짝 위아래로 뛴다
		local ahead = root.Position + dir * 6
		local hover = root.Position.Y + 3.6 + 0.25 * math.sin(os.clock() * 3)
		local base = CFrame.lookAt(Vector3.new(ahead.X, hover, ahead.Z), Vector3.new(ahead.X, hover, ahead.Z) + dir)
		local t = os.clock() * 2.2
		for _, bar in ipairs(bars) do
			bar.Part.CFrame = base * bar.Local
			-- 앞뒤 꺾쇠가 번갈아 밝아져 "그쪽으로" 흐르는 느낌
			local wave = 0.5 + 0.5 * math.sin(t - (bar.Row == 1 and 0 or 1.4))
			bar.Part.Transparency = 0.35 + 0.3 * wave
		end
		shown = true
	end)
end

-- 필드로 걸어가는 길의 대시 힌트: "필드 입구" 미션 중 마을에서 걷고 있으면(대시를 아직 안 썼으면) 왼쪽 옆에 작게 "Q = 대시로 빨리 가요!" 가 떠 있다.
-- 대시를 쓰거나 필드에 들어서면 사라진다. (가운데 시야를 가리지 않는 측면 표시)
do
	local tip = create("Frame", {
		Size = UDim2.new(0, 330, 0, 64), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, -360, 1, -112),
		BackgroundColor3 = Color3.fromRGB(16, 18, 30), BackgroundTransparency = 0.1, BorderSizePixel = 0, ZIndex = 68, Visible = false,
	}, gui)
	rounded(tip, 14)
	create("UIStroke", { Color = Color3.fromRGB(120, 220, 255), Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, tip)
	local cap = create("Frame", { Size = UDim2.new(0, 46, 0, 46), Position = UDim2.new(0, 10, 0.5, -23), BackgroundColor3 = Color3.fromRGB(245, 245, 250), BorderSizePixel = 0, ZIndex = 69 }, tip)
	rounded(cap, 10)
	label({ Size = UDim2.new(1, 0, 1, 0), Text = "Q", TextSize = 27, Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(30, 34, 50), TextStrokeTransparency = 1, ZIndex = 70 }, cap)
	label({ Size = UDim2.new(1, -72, 0, 24), Position = UDim2.new(0, 66, 0, 8), Text = "Dash to get there fast!", TextSize = 17, Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(150, 230, 255), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 69 }, tip)
	label({ Size = UDim2.new(1, -72, 0, 22), Position = UDim2.new(0, 66, 0, 34), Text = (function(t) local ok, H = pcall(function() return require(game:GetService("ReplicatedStorage"):FindFirstChild("InputHints")) end) return (ok and type(H) == "table") and H.Safe(t) or t end)("Press Q to burst forward"), TextSize = 12, Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 69 }, tip)
	local shown = false
	local movingSince = nil
	local dashedStep = nil
	local function setShown(on)
		if on == shown then return end
		shown = on
		if on then tip.Visible = true end
		TweenService:Create(tip, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0, on and 172 or -360, 1, -112) }):Play()
		if not on then task.delay(0.4, function() if not shown then tip.Visible = false end end) end
	end
	RunService.Heartbeat:Connect(function()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local step = current
		local relevant = not compact() and root ~= nil and step ~= nil and step.TargetKey == "Field" and player:GetAttribute("Zone") == "Lobby" and not player:GetAttribute("SidePromptUp")
		if not relevant then
			movingSince = nil
			setShown(false)
			return
		end
		local velocity = root.AssemblyLinearVelocity
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		if speed > 85 then dashedStep = step.Index end -- 대시를 썼다
		if dashedStep == step.Index then
			setShown(false)
			return
		end
		if speed > 10 then
			movingSince = movingSince or os.clock()
		else
			movingSince = nil
		end
		setShown(movingSince ~= nil and os.clock() - movingSince > 1.2)
	end)
end
