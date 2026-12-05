-- DungeonDepthClient (StarterPlayer > StarterPlayerScripts 안의 LocalScript, 이름: DungeonDepthClient)
-- 던전 입장구 앞에서 뜨는 "깊이 고르기" 창 (설계: DUNGEON_DEPTH.md).
--   ◀ ▶ 로 깊이를 고르면 그 깊이의 보스 상자 확률(%)과 유니크 확률 / 열쇠 / 보상이 바로 보인다. 깊이는 "최고 깊이 + 1" 까지.
--   서버(DungeonService)가 Remotes.Dungeon "OpenDepth" 로 창을 열고, [입장]은 "StartDepth" 로 보낸다 (서버가 레벨 / 깊이 / 열쇠를 다시 검사한다).
--   확률 계산은 ReplicatedStorage.Odds (서버가 실제로 뽑을 때도 같은 모듈).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local Odds = require(ReplicatedStorage:WaitForChild("Odds"))
local Kit = require(ReplicatedStorage:WaitForChild("ClientKit"))
local create, rounded, makePanel, makeLabel, makeButton = Kit.create, Kit.rounded, Kit.makePanel, Kit.makeLabel, Kit.makeButton

local player = Players.LocalPlayer

local gui = create("ScreenGui", { Name = "DepthGui", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 9 }, player:WaitForChild("PlayerGui"))
-- 게임 느낌의 입장 화면 (표처럼 보이던 것을 바꿨다):
--   왼쪽 큰 그림판(던전 이름 / 보스 / 소개 + 깊이 고르기) · 오른쪽 보상(상자 등급 막대) · 아래 정보 줄 + 큰 [입장] 버튼
local W, H = 780, 520 -- (460 -> 520: 깊이별 예상 시간 줄을 넣었다)
local panel = makePanel({
	Size = UDim2.new(0, W, 0, H), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0),
	BackgroundColor3 = Color3.fromRGB(16, 16, 26), BackgroundTransparency = 0.02, Visible = false, ZIndex = 10, ClipsDescendants = true,
}, gui)
create("UIStroke", { Color = Color3.fromRGB(214, 170, 90), Thickness = 2, Transparency = 0.15, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, panel)
local fit = create("UIScale", {}, panel) -- (작은 화면: 창 전체를 화면에 맞게 줄인다)
local function refit()
	local size = gui.AbsoluteSize
	local tl, br = game:GetService("GuiService"):GetGuiInset() -- (12-05) 상단바(폰 약 36) · 아래 인셋 + 8 여유를 빼고 맞춘다, 위·아래 여백이 같게 가운데를 내린다
	local outer = gui:FindFirstChild("MobileScale")
	local g = (outer and outer.Scale > 0) and outer.Scale or 1
	fit.Scale = math.min(1, (size.X - 24) / W, (size.Y - tl.Y - br.Y - 16) / H)
	panel.Position = UDim2.new(0.5, 0, 0.5, (tl.Y - br.Y) / 2 / g)
end
refit()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)

local THEME = { -- 던전마다 그림판 색 / 상징
	Cave = { Top = Color3.fromRGB(70, 110, 50), Bottom = Color3.fromRGB(26, 22, 18), Icon = "👺", Accent = Color3.fromRGB(170, 230, 110) },
	Ice = { Top = Color3.fromRGB(60, 120, 190), Bottom = Color3.fromRGB(14, 22, 40), Icon = "❄", Accent = Color3.fromRGB(150, 220, 255) },
	Fire = { Top = Color3.fromRGB(190, 70, 30), Bottom = Color3.fromRGB(36, 14, 10), Icon = "🔥", Accent = Color3.fromRGB(255, 170, 90) },
	All = { Top = Color3.fromRGB(92, 50, 150), Bottom = Color3.fromRGB(18, 12, 30), Icon = "👺", Accent = Color3.fromRGB(255, 200, 110) },
}

-- ===== 왼쪽 그림판 =====
local hero = create("Frame", { Size = UDim2.new(0, 470, 0, 340), Position = UDim2.new(0, 14, 0, 14), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 11, ClipsDescendants = true }, panel)
rounded(hero, 14)
local heroGrad = create("UIGradient", { Rotation = 90 }, hero)
local heroStroke = create("UIStroke", { Thickness = 1.5, Transparency = 0.4 }, hero)
-- 뒤쪽에서 퍼지는 빛줄기 (그림 대신 분위기)
local raysHolder = create("Frame", { Size = UDim2.new(0, 520, 0, 520), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.78, 0, 0.42, 0), BackgroundTransparency = 1, ZIndex = 11 }, hero)
local rays = {}
for k = 0, 11 do
	local ray = create("Frame", { Size = UDim2.new(0, 26, 0.5, 0), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.5, 0), Rotation = k * 30, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.9, BorderSizePixel = 0, ZIndex = 11 }, raysHolder)
	create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) }) }, ray)
	rays[#rays + 1] = ray
end
-- 던전 입구(돌 아치 + 안에서 소용돌이치는 빛): 큰 이모지 얼굴이 어색해 보여서 그림으로 그린 문으로 바꿨다
local gate = create("Frame", { Size = UDim2.new(0, 170, 0, 230), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.78, 0, 0.44, 0), BackgroundTransparency = 1, ZIndex = 12 }, hero)
local function arch(parent, w, h, color, z)
	local holder = create("Frame", { Size = UDim2.new(0, w, 0, h), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1, ZIndex = z }, parent)
	local top = create("Frame", { Size = UDim2.new(0, w, 0, w), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = z }, holder)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, top)
	local body = create("Frame", { Size = UDim2.new(0, w, 0, h - w / 2), Position = UDim2.new(0, 0, 0, w / 2), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = z }, holder)
	return holder, top, body
end
arch(gate, 170, 230, Color3.fromRGB(62, 56, 70), 12) -- 바깥 돌
for k = 0, 6 do -- 아치 둘레의 돌 조각 (윤곽)
	local a = math.pi * (k / 6)
	local stone = create("Frame", { Size = UDim2.new(0, 22, 0, 14), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, -math.cos(a) * 76, 0, 85 - math.sin(a) * 76), Rotation = math.deg(a) - 90, BackgroundColor3 = Color3.fromRGB(88, 80, 96), BorderSizePixel = 0, ZIndex = 13 }, gate)
	create("UICorner", { CornerRadius = UDim.new(0, 3) }, stone)
end
local _, innerTop, innerBody = arch(gate, 128, 200, Color3.new(1, 1, 1), 13) -- 안쪽 빛 (테마색)
local swirlA = create("UIGradient", { Rotation = 0 }, innerTop)
local swirlB = create("UIGradient", { Rotation = 90 }, innerBody)
local core = create("Frame", { Size = UDim2.new(0, 46, 0, 46), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 120), BackgroundColor3 = Color3.fromRGB(10, 6, 16), BackgroundTransparency = 0.2, BorderSizePixel = 0, ZIndex = 14 }, gate)
create("UICorner", { CornerRadius = UDim.new(1, 0) }, core)
local coreRing = create("UIStroke", { Thickness = 3, Transparency = 0.2 }, core)
create("Frame", { Size = UDim2.new(0, 200, 0, 12), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, -4), BackgroundColor3 = Color3.fromRGB(40, 36, 46), BorderSizePixel = 0, ZIndex = 14 }, gate) -- 문턱
-- 깊이가 깊을수록 문이 무서워진다: 가시 -> 눈 -> 뿔 / 금 간 돌 -> 핏빛 물방울 (scary 단계 1~4)
local spikes, cracks, drips, horns = {}, {}, {}, {}
for k = 0, 8 do -- 아치 둘레에서 바깥으로 솟은 가시
	local a = math.pi * (k / 8)
	local spike = create("Frame", { Size = UDim2.new(0, 8, 0, 26), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, -math.cos(a) * 88, 0, 85 - math.sin(a) * 88), Rotation = math.deg(a) - 90, BackgroundColor3 = Color3.fromRGB(70, 60, 74), BorderSizePixel = 0, Visible = false, ZIndex = 12 }, gate)
	create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0) }) }, spike)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, spike)
	spikes[#spikes + 1] = spike
end
for _, side in ipairs({ -1, 1 }) do -- 아치 위 양쪽의 휜 뿔 (마디 세 개)
	for j = 0, 2 do
		local horn = create("Frame", { Size = UDim2.new(0, 14 - j * 4, 0, 26), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, side * (52 + j * 14), 0, 22 - j * 18), Rotation = side * (20 + j * 22), BackgroundColor3 = Color3.fromRGB(214, 200, 176), BorderSizePixel = 0, Visible = false, ZIndex = 12 }, gate)
		create("UICorner", { CornerRadius = UDim.new(1, 0) }, horn)
		horns[#horns + 1] = horn
	end
end
for _, spec in ipairs({ { -60, 120, 40, 18 }, { 58, 150, 34, -22 }, { -48, 190, 26, 30 }, { 62, 70, 28, 12 } }) do -- 돌에 간 붉은 금
	local crack = create("Frame", { Size = UDim2.new(0, 2, 0, spec[3]), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, spec[1], 0, spec[2]), Rotation = spec[4], BackgroundColor3 = Color3.fromRGB(255, 60, 40), BorderSizePixel = 0, Visible = false, ZIndex = 13 }, gate)
	cracks[#cracks + 1] = crack
end
for k = 1, 5 do -- 안쪽 위에서 흘러내리는 핏빛 물방울
	local drip = create("Frame", { Size = UDim2.new(0, 5, 0, 10 + k * 3), Position = UDim2.new(0.5, -50 + k * 18, 0, 36 + (k % 2) * 8), BackgroundColor3 = Color3.fromRGB(150, 10, 20), BorderSizePixel = 0, Visible = false, ZIndex = 14 }, gate)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, drip)
	drips[#drips + 1] = drip
end
local eyes = {}
for _, side in ipairs({ -1, 1 }) do -- 구멍 속에서 노려보는 두 눈
	local eye = create("Frame", { Size = UDim2.new(0, 10, 0, 4), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, side * 9, 0.5, -2), Rotation = side * -14, BackgroundColor3 = Color3.fromRGB(255, 60, 40), BorderSizePixel = 0, Visible = false, ZIndex = 15 }, core)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, eye)
	eyes[#eyes + 1] = eye
end
local scary = 1
local function setScary(level)
	scary = level
	for _, x in ipairs(spikes) do x.Visible = level >= 2 x.BackgroundColor3 = level >= 3 and Color3.fromRGB(90, 30, 34) or Color3.fromRGB(70, 60, 74) end
	for _, x in ipairs(eyes) do x.Visible = level >= 2 end
	for _, x in ipairs(horns) do x.Visible = level >= 3 end
	for _, x in ipairs(cracks) do x.Visible = level >= 3 end
	for _, x in ipairs(drips) do x.Visible = level >= 4 end
end
local function paintGate(accent, deep)
	local seq = ColorSequence.new({ ColorSequenceKeypoint.new(0, accent), ColorSequenceKeypoint.new(0.5, deep), ColorSequenceKeypoint.new(1, accent) })
	swirlA.Color, swirlB.Color = seq, ColorSequence.new(deep, accent:Lerp(deep, 0.4))
	coreRing.Color = accent
end
-- 아래쪽 어둡게 (글자가 잘 보이게)
local shade = create("Frame", { Size = UDim2.new(1, 0, 0.62, 0), Position = UDim2.new(0, 0, 0.38, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 12 }, hero)
create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.25) }) }, shade)

local typeName = makeLabel({ Size = UDim2.new(1, -28, 0, 46), Position = UDim2.new(0, 16, 0, 14), Text = "", TextSize = 38, Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 244, 220), ZIndex = 14 }, hero)
create("UIStroke", { Color = Color3.fromRGB(20, 14, 10), Thickness = 3 }, typeName)
local bossLine = makeLabel({ Size = UDim2.new(1, -28, 0, 22), Position = UDim2.new(0, 18, 0, 62), Text = "", TextSize = 15, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 14 }, hero)
create("UIStroke", { Color = Color3.fromRGB(20, 14, 10), Thickness = 1.5 }, bossLine)
local descLine = makeLabel({ Size = UDim2.new(0.62, -18, 0, 70), Position = UDim2.new(0, 18, 0, 92), Text = "", TextSize = 12, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = Color3.fromRGB(232, 228, 240), ZIndex = 14 }, hero)
create("UIStroke", { Color = Color3.fromRGB(10, 10, 14), Thickness = 1, Transparency = 0.3 }, descLine)

-- 깊이 고르기 (그림판 아래쪽)
local depthBar = create("Frame", { Size = UDim2.new(1, -28, 0, 56), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40), BackgroundColor3 = Color3.fromRGB(10, 10, 16), BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 14 }, hero)
rounded(depthBar, 12)
create("UIStroke", { Color = Color3.fromRGB(214, 170, 90), Thickness = 1, Transparency = 0.5 }, depthBar)
local depthLabel = makeLabel({ Size = UDim2.new(0, 170, 1, 0), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Text = "", Font = Enum.Font.FredokaOne, TextSize = 30, ZIndex = 15 }, depthBar)
create("UIStroke", { Color = Color3.fromRGB(20, 14, 10), Thickness = 2 }, depthLabel)
local info = makeLabel({ Size = UDim2.new(1, -28, 0, 16), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Text = "", TextSize = 11, TextColor3 = Color3.fromRGB(255, 225, 130), ZIndex = 14 }, hero)
local stepInfo = makeLabel({ Size = UDim2.new(1, -28, 0, 14), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -4), Text = "", TextSize = 10, TextColor3 = Color3.fromRGB(190, 190, 210), ZIndex = 14 }, hero)

local typeKey, depth = nil, 1
local function bestOf(key) return player:GetAttribute("DepthBest_" .. tostring(key)) or 0 end

-- ===== 예상 보스 처치 시간 (시안 Docs/preview/depth-pace-preview.svg) =====
--   마지막 클리어 기록(PaceDepth / PaceSecs / PacePower, 서버 DepthPace)과 지금 전투력으로 Config.Dungeon.PaceEstimate 를 계산해 보스 제한 시간과 비교한다
--   초록 = 제한의 절반 이하(여유) · 노랑 = 제한 안(빠듯) · 빨강 = 제한 초과
local PACE_GREEN, PACE_YELLOW, PACE_RED, PACE_GRAY = Color3.fromRGB(91, 217, 138), Color3.fromRGB(242, 201, 76), Color3.fromRGB(255, 107, 107), Color3.fromRGB(140, 140, 160)
local function paceLimit() return Config.Dungeon.BossTimeLimit or 60 end
local function paceOf(d) -- 예상 초 (기록 없으면 nil · 옛 형식 기록도 없음으로)
	if player:GetAttribute("PaceVer") ~= Config.Dungeon.PaceVer then return nil end
	return Config.Dungeon.PaceEstimate(d, player:GetAttribute("PaceDepth"), player:GetAttribute("PaceSecs"), player:GetAttribute("PacePower"), player:GetAttribute("Power"))
end
local function paceColor(secs)
	if not secs then return PACE_GRAY end
	secs = math.floor(secs + 0.5)
	return secs <= paceLimit() * 0.5 and PACE_GREEN or (secs <= paceLimit() and PACE_YELLOW or PACE_RED)
end
local paceBox = create("Frame", { Size = UDim2.new(0, 250, 0, 70), Position = UDim2.new(0, 16, 0, 166), BackgroundColor3 = Color3.fromRGB(12, 16, 14), BackgroundTransparency = 0.15, BorderSizePixel = 0, ZIndex = 14 }, hero)
rounded(paceBox, 12)
local paceStroke = create("UIStroke", { Thickness = 2, Color = PACE_GRAY }, paceBox)
local paceTitle = makeLabel({ Size = UDim2.new(1, -16, 0, 24), Position = UDim2.new(0, 10, 0, 6), Text = "", TextSize = 17, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 15 }, paceBox)
local paceSub = makeLabel({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.new(0, 10, 0, 30), Text = "", TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(225, 220, 240), ZIndex = 15 }, paceBox)
local paceBack = create("Frame", { Size = UDim2.new(1, -20, 0, 8), Position = UDim2.new(0, 10, 1, -16), BackgroundColor3 = Color3.fromRGB(44, 40, 80), BorderSizePixel = 0, ZIndex = 15 }, paceBox)
rounded(paceBack, 4)
local paceFill = create("Frame", { Size = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0, ZIndex = 16 }, paceBack)
rounded(paceFill, 4)
local PACE_SCALE = 1.5 -- 막대 끝 = 제한 시간 x 1.5
create("Frame", { Size = UDim2.new(0, 2, 1, 6), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5 / PACE_SCALE, 0, 0.5, 0), BackgroundColor3 = PACE_GREEN, BorderSizePixel = 0, ZIndex = 17 }, paceBack)
create("Frame", { Size = UDim2.new(0, 3, 1, 8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1 / PACE_SCALE, 0, 0.5, 0), BackgroundColor3 = PACE_RED, BorderSizePixel = 0, ZIndex = 17 }, paceBack)
-- 깊이별 띠 (지금 깊이 앞뒤 4칸) + 추천 깊이 버튼: 그림판 / 보상 칸 아래
local paceChips = {}
local refresh -- (아래에서 정의)
for k = 1, 9 do
	local chip = create("TextButton", { Size = UDim2.new(0, 48, 0, 50), Position = UDim2.new(0, 14 + (k - 1) * 52.5, 0, 362), BackgroundColor3 = Color3.fromRGB(20, 18, 32), Text = "", AutoButtonColor = true, ZIndex = 12 }, panel)
	rounded(chip, 9)
	local stroke = create("UIStroke", { Thickness = 1.5, Color = Color3.fromRGB(58, 49, 114), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, chip)
	local num = makeLabel({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0, 3), Text = "", TextSize = 14, Font = Enum.Font.GothamBlack, ZIndex = 13 }, chip)
	-- (예상 초 숫자 대신: 작은 막대(제한 시간까지 얼마나 찼나) + 한 단어 "쉬움 / 빠듯 / 무리")
	local barBack = create("Frame", { Size = UDim2.new(1, -14, 0, 5), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 24), BackgroundColor3 = Color3.fromRGB(44, 40, 80), BorderSizePixel = 0, ZIndex = 13 }, chip)
	rounded(barBack, 3)
	local dot = create("Frame", { Size = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0, ZIndex = 14 }, barBack)
	rounded(dot, 3)
	local secs = makeLabel({ Size = UDim2.new(1, -2, 0, 14), Position = UDim2.new(0, 1, 0, 33), Text = "", TextSize = 10, Font = Enum.Font.GothamBlack, TextScaled = false, ZIndex = 13 }, chip)
	local entry = { Button = chip, Stroke = stroke, Num = num, Dot = dot, Secs = secs, Depth = 1 }
	chip.Activated:Connect(function() depth = entry.Depth if refresh then refresh() end end)
	paceChips[k] = entry
end
local bestPick
local bestButton = makeButton({ Size = UDim2.new(0, W - 470 - 42, 0, 50), Position = UDim2.new(0, 470 + 28, 0, 362), Text = "", TextSize = 13, TextWrapped = true, BackgroundColor3 = Color3.fromRGB(30, 60, 42), ZIndex = 12 }, panel, function()
	if bestPick then depth = bestPick if refresh then refresh() end end
end)
local bestStroke = create("UIStroke", { Color = PACE_GREEN, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, bestButton)
local function paintPace()
	local limit = paceLimit()
	local est = paceOf(depth)
	local color = paceColor(est)
	paceStroke.Color = color
	if est then
		local s = math.floor(est + 0.5)
		paceTitle.Text = string.format("⏱ Est. boss kill %ds", math.min(s, 999))
		paceTitle.TextColor3 = color
		paceSub.Text = s <= limit * 0.5 and string.format("Limit %ds · Comfortable", limit) or (s <= limit and string.format("Limit %ds · Tight", limit) or string.format("Over the %ds limit!", limit))
		paceFill.Size = UDim2.new(math.clamp(est / (limit * PACE_SCALE), 0, 1), 0, 1, 0)
		paceFill.BackgroundColor3 = color
	else
		paceTitle.Text = "⏱ Est. boss kill: —"
		paceTitle.TextColor3 = PACE_GRAY
		paceSub.Text = "Clear one run to see an estimate"
		paceFill.Size = UDim2.new(0, 0, 1, 0)
	end
	local first = math.max(1, depth - 4)
	for k, chip in ipairs(paceChips) do
		local d = first + k - 1
		local e = paceOf(d)
		local c = paceColor(e)
		chip.Depth = d
		chip.Num.Text = tostring(d)
		chip.Dot.BackgroundColor3 = c
		local lim = paceLimit()
		chip.Dot.Size = UDim2.new(e and math.clamp(e / lim, 0.06, 1) or 0, 0, 1, 0)
		local r = e and math.floor(e + 0.5)
		chip.Secs.Text = not e and "—" or (r <= lim * 0.5 and "Easy" or (r <= lim and "Tight" or "Too hard"))
		chip.Secs.TextColor3 = c
		chip.Stroke.Color = d == depth and c or Color3.fromRGB(58, 49, 114)
		chip.Stroke.Thickness = d == depth and 3 or 1.5
	end
	-- 추천 깊이: 제한 시간 안에 깰 수 있는 가장 깊은 곳 (예상 시간은 깊이마다 늘어나므로 한 번 넘으면 멈춘다)
	bestPick = nil
	if paceOf(1) then
		for d = 1, Config.Dungeon.Depth.MaxDepth do
			local e = paceOf(d)
			if not e or math.floor(e + 0.5) > limit then break end
			bestPick = d
		end
	end
	if bestPick then
		bestButton.Text = string.format("★ Recommended: Depth %d (deepest you can clear in %ds)", bestPick, limit)
		bestButton.BackgroundColor3 = Color3.fromRGB(30, 70, 46)
		bestStroke.Color = PACE_GREEN
	else
		bestButton.Text = paceOf(1) and "★ Recommended: Depth 1" or "★ Recommended depth: clear one run first"
		bestButton.BackgroundColor3 = Color3.fromRGB(46, 44, 60)
		bestStroke.Color = PACE_GRAY
	end
end

-- ===== 오른쪽 보상 =====
local side = create("Frame", { Size = UDim2.new(0, W - 470 - 42, 0, 340), Position = UDim2.new(0, 470 + 28, 0, 14), BackgroundColor3 = Color3.fromRGB(26, 24, 38), BorderSizePixel = 0, ZIndex = 11 }, panel)
rounded(side, 14)
create("UIStroke", { Color = Color3.fromRGB(90, 80, 130), Thickness = 1, Transparency = 0.4 }, side)
makeButton({ Size = UDim2.new(0, 64, 0, 26), Position = UDim2.new(1, -72, 0, 8), TextSize = 11, Text = "Close", BackgroundColor3 = Color3.fromRGB(54, 58, 82), ZIndex = 13 }, side, function()
	panel.Visible = false
end)
local title = makeLabel({ Size = UDim2.new(1, -90, 0, 26), Position = UDim2.new(0, 14, 0, 8), Text = "", Font = Enum.Font.GothamBlack, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, side)
local chestHead = makeLabel({ Size = UDim2.new(1, -28, 0, 20), Position = UDim2.new(0, 14, 0, 42), Text = "", RichText = true, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, side)
local rarityChips = {}
for index = 1, #Config.Gear.RarityNames do
	local y = 70 + (index - 1) * 34
	local nameLabel = makeLabel({ Size = UDim2.new(0, 70, 0, 18), Position = UDim2.new(0, 14, 0, y), Text = "", TextSize = 12, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, side)
	local pctLabel = makeLabel({ Size = UDim2.new(0, 70, 0, 18), Position = UDim2.new(1, -84, 0, y), Text = "", TextSize = 12, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 12 }, side)
	local barBack = create("Frame", { Size = UDim2.new(1, -28, 0, 6), Position = UDim2.new(0, 14, 0, y + 21), BackgroundColor3 = Color3.fromRGB(44, 42, 60), BorderSizePixel = 0, ZIndex = 12 }, side)
	rounded(barBack, 3)
	local bar = create("Frame", { Size = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0, ZIndex = 13 }, barBack)
	rounded(bar, 3)
	rarityChips[index] = { Name = nameLabel, Pct = pctLabel, Bar = bar, Back = barBack }
end
local uniqueChip = makeLabel({ Size = UDim2.new(0.5, -18, 0, 28), Position = UDim2.new(0, 14, 1, -74), Text = "", TextSize = 11, Font = Enum.Font.GothamBold, BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(52, 42, 30), TextColor3 = Color3.fromRGB(255, 200, 110), ZIndex = 12 }, side)
rounded(uniqueChip, 14)
local setChip = makeLabel({ Size = UDim2.new(0.5, -18, 0, 28), Position = UDim2.new(0.5, 4, 1, -74), Text = "", TextSize = 11, Font = Enum.Font.GothamBold, BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(32, 48, 40), TextColor3 = Color3.fromRGB(150, 235, 170), ZIndex = 12 }, side)
rounded(setChip, 14)
-- 🎯 선호 세트 (AugService "PrefSet"): 누를 때마다 다음 세트로 (없음 -> 1구역 -> ... -> 깬 구역 -> 없음). 상자의 세트 장비가 그 세트 50%. 저장된다
local prefButton = makeButton({ Size = UDim2.new(1, -28, 0, 26), Position = UDim2.new(0, 14, 1, -104), Text = "", TextSize = 11, BackgroundColor3 = Color3.fromRGB(70, 56, 30), ZIndex = 13 }, side, function()
	local cleared = math.min(Config.Field.ZoneCount, player:GetAttribute("ClearedZone") or 0)
	if cleared <= 0 then return end
	local now = player:GetAttribute("AugPrefSet") or 0
	Remotes.Aug:FireServer("PrefSet", now >= cleared and 0 or now + 1)
end)
local function paintPref()
	local z = player:GetAttribute("AugPrefSet") or 0
	local def = z > 0 and Config.Sets[Config.Sets.ZoneKeys[z]]
	prefButton.Text = def and string.format("🎯 Preferred set: %s %s (%d%%) ▶", def.Icon or "★", def.Name, math.floor(Config.Sets.DungeonPrefChance * 100 + 0.5)) or "🎯 Preferred set: none (random) ▶"
end
player:GetAttributeChangedSignal("AugPrefSet"):Connect(paintPref)
paintPref()
makeButton({ Size = UDim2.new(1, -28, 0, 30), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Text = "📊 Odds", TextSize = 12, BackgroundColor3 = Color3.fromRGB(60, 72, 130), ZIndex = 13 }, side, function()
	player:SetAttribute("OddsKind", "Chest") -- OddsClient 가 확률 창을 연다
	player:SetAttribute("OddsOpen", os.clock())
end)

-- ===== 아래 정보 줄 + 버튼 =====
local function infoCell(index, caption)
	local x = 14 + (index - 1) * 108
	local value = makeLabel({ Size = UDim2.new(0, 110, 0, 24), Position = UDim2.new(0, x, 1, -88), Text = "", TextSize = 18, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, panel)
	makeLabel({ Size = UDim2.new(0, 110, 0, 14), Position = UDim2.new(0, x, 1, -62), Text = caption, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(160, 160, 182), ZIndex = 12 }, panel)
	if index > 1 then
		create("Frame", { Size = UDim2.new(0, 1, 0, 34), Position = UDim2.new(0, x - 8, 1, -86), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.85, BorderSizePixel = 0, ZIndex = 12 }, panel)
	end
	return value
end
local tileKey = infoCell(1, "Entry key")
local tileTickets = infoCell(2, "Boss tickets")
local tileGold = infoCell(3, "Gold / XP")
local tileMonster = infoCell(4, "Monster HP / Damage")
tileMonster.TextSize = 15

local sweepButton = makeButton({ Size = UDim2.new(0, 146, 0, 50), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -176, 1, -16), Text = "⚡ Sweep", TextSize = 12, TextWrapped = true, BackgroundColor3 = Color3.fromRGB(150, 110, 40), ZIndex = 12 }, panel, function()
	if not typeKey then return end
	panel.Visible = false
	Remotes.Dungeon:FireServer("Sweep")
end)
local enterButton = makeButton({ Size = UDim2.new(0, 150, 0, 50), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Text = "Enter", TextSize = 20, Font = Enum.Font.GothamBlack, BackgroundColor3 = Color3.fromRGB(206, 150, 50), ZIndex = 12 }, panel, function()
	if not typeKey then return end
	panel.Visible = false
	Remotes.Dungeon:FireServer("StartDepth", typeKey, depth)
end)
create("UIStroke", { Color = Color3.fromRGB(255, 226, 150), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, enterButton)

function refresh()
	if not typeKey then return end
	local frontier = bestOf(typeKey) + 1
	depth = math.clamp(depth, 1, Config.Dungeon.Depth.MaxDepth) -- 아무 깊이나 고를 수 있다
	local key = Config.Dungeon.DepthKey(depth)
	local difficulty = Config.Dungeon.GetDifficulty(key)
	local typeInfo = Config.Dungeon.Types[typeKey]
	local theme = THEME[typeKey] or THEME.All
	heroGrad.Color = ColorSequence.new(theme.Top, theme.Bottom)
	heroStroke.Color = theme.Accent
	for _, ray in ipairs(rays) do ray.BackgroundColor3 = theme.Accent end
	if typeInfo then
		paintGate(theme.Accent, theme.Bottom:Lerp(theme.Top, 0.4))
		typeName.Text = typeInfo.Name
		bossLine.Text = string.format("👑 Boss: %s", typeInfo.Boss.Name)
		descLine.Text = typeInfo.Desc or ""
	else -- 깊이 던전: 매번 던전 / 보스가 무작위 (고블린 동굴 / 얼음 성채 / 화염 신전)
		-- 깊이가 깊어질수록: 보라 -> 자줏빛 붉음 -> 핏빛 -> 검붉은 심연 (그림판 색도 같이 어두워진다)
		local level = depth >= 25 and 4 or (depth >= 13 and 3 or (depth >= 6 and 2 or 1))
		local looks = {
			{ Color3.fromRGB(200, 140, 255), Color3.fromRGB(60, 20, 110), Color3.fromRGB(92, 50, 150), Color3.fromRGB(255, 200, 110) },
			{ Color3.fromRGB(235, 90, 170), Color3.fromRGB(70, 14, 60), Color3.fromRGB(110, 34, 90), Color3.fromRGB(255, 150, 190) },
			{ Color3.fromRGB(255, 70, 60), Color3.fromRGB(70, 8, 18), Color3.fromRGB(110, 18, 26), Color3.fromRGB(255, 120, 100) },
			{ Color3.fromRGB(200, 20, 30), Color3.fromRGB(14, 2, 6), Color3.fromRGB(44, 6, 10), Color3.fromRGB(255, 80, 70) },
		}
		local look = looks[level]
		paintGate(look[1], look[2])
		heroGrad.Color = ColorSequence.new(look[3], Color3.fromRGB(14, 8, 16))
		heroStroke.Color = look[4]
		for _, ray in ipairs(rays) do ray.BackgroundColor3 = look[1] end
		bossLine.TextColor3 = look[4]
		setScary(level)
		typeName.Text = "The Depths"
		local names = {}
		for _, key in ipairs(Config.Dungeon.Types.Order) do
			local t = Config.Dungeon.Types[key]
			if t and t.Boss then table.insert(names, t.Boss.Name) end
		end
		bossLine.Text = string.format("👑 Boss: %s", table.concat(names, " / "))
		descLine.Text = "A random dungeon awaits each run: Goblin Cave, Ice Fortress or Flame Temple. Go deeper for stronger monsters and better chests!"
	end
	if typeInfo then bossLine.TextColor3 = theme.Accent end
	title.Text = "🎁 Rewards"
	depthLabel.Text = "Depth " .. depth
	depthLabel.TextColor3 = difficulty.Color
	info.Text = string.format("Cleared up to depth %d  ·  next: %d", bestOf(typeKey), frontier)

	local G = Config.Dungeon.Depth
	stepInfo.Text = string.format("Each depth up: monster HP +%d%% · damage +%d%% · gold +%d%% · better chest odds", math.floor((G.HealthGrowth - 1) * 100 + 0.5), math.floor((G.DamageGrowth - 1) * 100 + 0.5), math.floor((G.GoldGrowth - 1) * 100 + 0.5))
	tileKey.Text = string.format("🔑 %d", difficulty.KeyCost)
	tileKey.TextColor3 = Color3.fromRGB(255, 224, 138)
	tileTickets.Text = string.format("🎫 %d", difficulty.Tickets)
	tileTickets.TextColor3 = Color3.fromRGB(220, 170, 255)
	tileGold.Text = string.format("💰 x%.1f", difficulty.GoldMult)
	tileGold.TextColor3 = Color3.fromRGB(255, 220, 110)
	tileMonster.Text = string.format("👹 x%.1f / x%.1f", difficulty.HealthMult, difficulty.DamageMult)
	tileMonster.TextColor3 = Color3.fromRGB(255, 140, 130)

	chestHead.Text = string.format("<b>🎁 Boss chest · %d gear pieces</b>", Config.Loot.DungeonChestCount)
	local entries = Odds.Chest(typeKey, key, Odds.LuckOf(player))
	local top = 0
	for _, e in ipairs(entries) do top = math.max(top, e.Pct or 0) end
	for index, chip in ipairs(rarityChips) do
		local e = entries[index]
		chip.Name.Visible, chip.Pct.Visible, chip.Back.Visible = e ~= nil, e ~= nil, e ~= nil
		if e then
			chip.Name.Text, chip.Name.TextColor3 = e.Name, e.Color
			chip.Pct.Text, chip.Pct.TextColor3 = Odds.Format(e.Pct), Color3.new(1, 1, 1)
			chip.Bar.BackgroundColor3 = e.Color
			chip.Bar.Size = UDim2.new(top > 0 and math.clamp((e.Pct or 0) / top, 0, 1) or 0, 0, 1, 0)
		end
	end
	do -- 소탕 버튼: 깬 최고 깊이 기준 (열쇠 / 받을 골드)
		local best = bestOf(typeKey)
		local gold = player:GetAttribute("SweepDepth") == best and player:GetAttribute("SweepGold") or 0
		if best >= 1 and gold and gold > 0 then
			sweepButton.Text = string.format("⚡ Sweep D%d  🔑%d", best, Config.Dungeon.DepthKeyCost(best))
			sweepButton.BackgroundColor3 = Color3.fromRGB(150, 110, 40)
		else
			sweepButton.Text = best >= 1 and "⚡ Sweep (clear once more)" or "⚡ Sweep (locked)"
			sweepButton.BackgroundColor3 = Color3.fromRGB(70, 66, 80)
		end
	end
	uniqueChip.Text = string.format("★ Unique %.1f%%", Odds.ChestUnique(key))
	local chance, zones = Odds.ChestSet(key, player:GetAttribute("ClearedZone") or 0)
	setChip.Text = #zones == 0 and "🧩 Set: clear a zone lord" or string.format("🧩 Set %.0f%%", chance)
	paintPace()
end

local function stepper(text, delta, x)
	makeButton({ Size = UDim2.new(0, 40, 0, 38), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, x, 0.5, 0), Text = text, TextSize = 15, BackgroundColor3 = Color3.fromRGB(70, 60, 40), ZIndex = 15 }, depthBar, function()
		depth += delta
		refresh()
	end)
end
stepper("«", -10, -170)
stepper("◀", -1, -122)
stepper("▶", 1, 122)
stepper("»", 10, 170)

task.spawn(function() -- 빛줄기가 천천히 돈다
	local t = 0
	while true do
		if panel.Visible then
			t += 0.05
			raysHolder.Rotation = t * 6
			swirlA.Rotation = (t * (90 + scary * 50)) % 360 -- 소용돌이 (깊을수록 빨리)
			if scary >= 2 then -- 눈이 가끔 깜빡인다
				local open = math.sin(t * 0.9) > -0.9
				for _, eye in ipairs(eyes) do eye.Size = UDim2.new(0, 10 + scary, 0, open and 4 or 1) end
			end
			if scary >= 4 then for k, drip in ipairs(drips) do drip.Size = UDim2.new(0, 5, 0, 10 + k * 3 + (math.sin(t * 1.3 + k) + 1) * 6) end end
			core.Size = UDim2.new(0, 46 + math.sin(t * 3) * 6, 0, 46 + math.sin(t * 3) * 6)
		end
		task.wait(0.05)
	end
end)

Remotes.Dungeon.OnClientEvent:Connect(function(action, data)
	if action ~= "OpenDepth" or typeof(data) ~= "table" or typeof(data.Type) ~= "string" then return end
	typeKey = data.Type
	depth = bestOf(typeKey) + 1 -- 기본은 최전선
	refresh()
	panel.Visible = true
end)

-- (11-29 종태 님) 소탕한 뒤 던전 창이 꺼져 버려 불편했다: 상자 연출(ChestGui)이 끝나면 같은 던전 창을 다시 열어 바로 또 소탕 / 입장할 수 있게
local sweepReopen = 0
Remotes.Dungeon.OnClientEvent:Connect(function(action, data)
	if action ~= "Result" or typeof(data) ~= "table" or data.Sweep ~= true or not typeKey then return end
	sweepReopen += 1
	local token = sweepReopen
	task.spawn(function()
		task.wait(0.5) -- (상자 연출이 켜질 틈)
		local chestGui = player.PlayerGui:FindFirstChild("ChestGui")
		local waited = 0
		while chestGui and chestGui.Enabled and waited < 60 do waited += task.wait(0.2) end
		if token ~= sweepReopen or panel.Visible or player:GetAttribute("Zone") ~= "Lobby" then return end
		refresh()
		panel.Visible = true
	end)
end)

player:GetAttributeChangedSignal("DepthBest_All"):Connect(function()
	if panel.Visible then refresh() end
end)
player:GetAttributeChangedSignal("SweepGold"):Connect(function()
	if panel.Visible then refresh() end
end)
for _, attr in ipairs({ "PaceSecs", "Power" }) do -- (기록 / 전투력이 바뀌면 예상 시간도 다시)
	player:GetAttributeChangedSignal(attr):Connect(function() if panel.Visible then refresh() end end)
end
player:GetAttributeChangedSignal("Zone"):Connect(function()
	if player:GetAttribute("Zone") ~= "Lobby" then panel.Visible = false end
end)
