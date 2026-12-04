-- MenuDockClient (StarterPlayer > StarterPlayerScripts 안의 LocalScript, 이름: MenuDockClient)
-- 왼쪽 아래 HUD 카드 밑에 모바일 게임처럼 큰 아이콘 버튼 줄을 만든다 (아이콘 + 굵은 글씨 + 진한 테두리).
-- 누를 수 있는 것이 한눈에 보이게, 할 일이 생긴 버튼에는 빨간 점이 뜨고 살짝 뛴다.
-- 실제 창은 PlayerClient / ShopClient / PetClient 가 연다: 여기서는 신호(Attribute)만 보낸다.
--   OpenMenuTab = "Character:Gear" 처럼 "탭:하위" / OpenHelp = 설정 창 / OpenShop / OpenPet
-- 데스크톱(큰 화면)에서만 보이고, 폰(작은 화면)은 기존 버튼 배치(MobileLayoutClient)를 그대로 쓴다.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Theme = require(ReplicatedStorage:WaitForChild("UiTheme")) -- (11-30) 메뉴 버튼 색 / 모서리 / 테두리는 공통 팔레트를 따른다
local okIcon, Icon = pcall(function() return require(ReplicatedStorage:WaitForChild("IconTable", 5)) end) -- (12-02) 손그림 아이콘 표: 없거나 깨지면 이모지 그대로
if not okIcon or type(Icon) ~= "table" then Icon = nil end
local MENU_ICON = { Gear = "Menu_Gear", Weapon = "Menu_Weapon", Growth = "Menu_Growth", Stats = "Menu_Stats", Quests = "Menu_Quests", Pets = "Menu_Pets",
	Sets = "Menu_Sets", Codex = "Menu_Codex", Shop = "Menu_Shop", Ranking = "Menu_Ranking", Tower = "Menu_Tower", Settings = "Menu_Settings" }

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local SIZE, GAP = 58, 5 -- (미션 카드 / 던전 상태창과 겹치지 않게 줄였다: 6줄 높이 = 6 * 63 - 5 = 373, 손을 올리면 1.1배)
local PHONE_PC = Config.PhonePcStyle == true and game:GetService("UserInputService").TouchEnabled and not game:GetService("UserInputService").MouseEnabled -- 폰: 메뉴 버튼 줄은 ☰ 하나로 접어 둔다
local TOP_Y = 226 -- HUD 카드(60 ~ 210, 전투력 / 경험치 줄을 아래로 옮겨 줄였다) 바로 아래

-- 색은 공통 팔레트(기본 1색 + 강조 2색)만 쓴다: 화면마다 색이 난립하지 않게 (아래 BUTTONS)
local function attr(name) return player:GetAttribute(name) end
local function gold() return attr("Gold") or 0 end

-- 빨간 점 조건 (전부 내 Attribute 로만 계산: 서버 호출 없음). 할 일이 생기면 true
-- 골드로 하는 일(무기 강화 / 스킬 / 펫)은 재화가 하나라서, 하나를 쓰면 다른 점이 한꺼번에 사라지면 어색하다.
-- 그래서 "우선순위대로 골드를 차례로 나눠 보고, 모두 함께 살 수 있는 것에만" 점을 켠다: 무기 -> 스킬 -> 펫.
-- (하나를 사면 그 점만 꺼지고, 나머지는 남은 골드로도 살 수 있을 때만 남는다. 세트는 골드가 아니라 수호석 -> 따로 setsReady)
local function weaponCost()
	local level = attr("WeaponLevel") or 0
	if attr("DataReady") ~= true or level >= Config.Weapon.MaxLevel then return nil end
	if attr("Zone") ~= "Lobby" then return nil end -- 무기 강화는 마을에서만 된다: 필드 / 던전에서는 눌러도 할 일이 없으니 점을 켜지 않는다
	local ok, cost = pcall(Config.GetEnhanceCost, level)
	return ok and cost or nil
end
local function skillCost()
	local best
	for _, key in ipairs(Config.Skills.UpgradeOrder) do
		local level = math.max(1, attr("SkillLv_" .. key) or 1)
		if level < Config.SkillUpgrade.MaxLevel then
			local cost = Config.GetSkillUpgradeCost(level)
			if not best or cost < best then best = cost end
		end
	end
	return best
end
local function petCost()
	if attr("DataReady") ~= true then return nil end
	local level = attr("PetLevel") or 0
	if level <= 0 then return Config.Pet.UnlockCost end
	return level < Config.Pet.MaxLevel and Config.GetPetLevelCost(level) or nil
end
-- (11-25 A-3) "🌟 Sets" 빨간 점: 세트 효과는 골드로 안 올린다. 방어 효과의 다음 단계 수호석이 모였고 + 마을(로비)에 있을 때만 점이 켜진다 (서버 AugService.townOnly 와 같은 규칙)
local function setsReady()
	if attr("DataReady") ~= true or attr("TutorialActive") == true then return false end
	if attr("Zone") ~= "Lobby" then return false end -- 수호석 강화는 마을에서만: 필드 / 던전에서는 눌러도 할 일이 없으니 점을 켜지 않는다
	local stones = attr("GuardStones") or 0
	for zone = 1, #Config.Sets.ZoneAug do
		local info = Config.AugInfo[Config.Sets.ZoneAug[zone]]
		if info and info.Defense and attr("AugOpenZ_" .. zone) == true then
			local need = Config.Guard.StoneCost[(attr("AugStoneZ_" .. zone) or 0) + 1]
			if need and stones >= need then return true end
		end
	end
	return false
end
-- (세트는 골드로 사는 것이 아니라서 골드 배분(GOLD_ORDER)에서 뺐다: 남은 골드로 스킬 / 펫 점이 더 정확해진다)
local GOLD_ORDER = { { "Weapon", weaponCost }, { "Growth", skillCost }, { "Pets", petCost } }
local goldDots = {}
local function computeGoldDots()
	if attr("TutorialActive") == true then -- 튜토리얼 중에는 골드 빨간 점을 켜지 않는다 (막 시작했는데 "강화하세요" 점이 먼저 뜨면 어색하다)
		for _, entry in ipairs(GOLD_ORDER) do goldDots[entry[1]] = false end
		return
	end
	local budget = gold()
	for _, entry in ipairs(GOLD_ORDER) do
		local cost = entry[2]()
		if cost and cost <= budget then
			goldDots[entry[1]] = true
			budget -= cost
		else
			goldDots[entry[1]] = false
		end
	end
end
local function dotGear() return attr("DotGear") == true end
local function dotQuest() return attr("DotQuest") == true end
local function dotWeapon() return goldDots.Weapon == true end
local function dotGrowth() return attr("GrowthNew") == true or goldDots.Growth == true end
local function dotPet() return goldDots.Pets == true end
local function dotSets() return setsReady() end
local function dotStats() return (attr("LvPointsLeft") or 0) > 0 and attr("TutorialActive") ~= true end -- 안 쓴 스탯 포인트가 있으면 (골드와 상관없다)

-- 새 유저에게 버튼이 한꺼번에 쏟아지지 않게: 진행도에 맞춰 하나씩 열린다 (한 번 열리면 계속 보인다). Unlock 이 없으면 처음부터 보인다.
local function lv() return attr("Level") or 1 end
local function cleared() return attr("ClearedZone") or 0 end
local function tutorialDone() return attr("DataReady") == true and attr("TutorialActive") ~= true end
local function anySetOpen()
	for zone = 1, Config.Field.ZoneCount do
		if attr("AugOpenZ_" .. zone) == true then return true end
	end
	return false
end
local UNLOCK = {
	Growth = function() return lv() >= 5 or cleared() >= 1 end,
	Stats = function() return lv() >= 5 end,
	Quests = function() return tutorialDone() or lv() >= 6 end,
	Pets = function() return cleared() >= 1 or lv() >= 8 end,
	Sets = function() return anySetOpen() end,
	Codex = function() return cleared() >= 2 or lv() >= 15 end,
	Ranking = function() return lv() >= 10 or cleared() >= 2 end,
	Tower = function() return cleared() >= 2 or lv() >= 15 end,
	-- (11-29) 상점은 뽑기 미션, 무기는 강화 미션이 시작되는 순간 열린다 (서버 TutorialService 가 저장해서 재접속해도 열린 채)
	Shop = function() return attr("UnlockShop") == true end,
	Weapon = function() return attr("UnlockWeapon") == true end,
}

local closeOtherWindows
local isUnlocked -- (아래에서 정의)
-- (11-30) 색: 기본 1색 + 강조 2색만 쓴다 (12개 버튼이 각각 다른 고채도 색이라 AI 프로토타입처럼 보이던 것을 정리).
--   BASE 기본 (차가운 강철 회색) / FORGE 식은 구리 = 돈을 쓰는 곳 (무기 강화 · 상점) / STEEL 푸른 강철 = 모으고 키우는 정보 (성장 · 세트 · 도감)
local BASE, FORGE, STEEL = Theme.BASE, Theme.FORGE, Theme.STEEL
local BUTTONS = {
	{ Icon = "🎒", Text = "Gear",     Color = BASE,  Tab = "Character:Gear", Window = "HUD", Dot = dotGear },
	{ Icon = "🔫", Text = "Weapon",   Color = FORGE, Tab = "Character:Weapon", Window = "HUD", LobbySignal = "OpenEnhance", Dot = dotWeapon },
	{ Icon = "📈", Text = "Growth",   Color = STEEL, Tab = "Growth", Window = "HUD", Dot = dotGrowth },
	{ Icon = "✨", Text = "Stats",    Color = BASE,  Signal = "OpenStats", Window = "LevelStatGui", Dot = dotStats },
	{ Icon = "📜", Text = "Quests",   Color = BASE,  Tab = "Quest", Window = "HUD", Dot = dotQuest },
	{ Icon = "🐾", Text = "Pets",     Color = BASE,  Signal = "OpenPet", Window = "PetGui", Dot = dotPet },
	{ Icon = "🌟", Text = "Sets",     Color = STEEL, Signal = "OpenAug", Window = "AugGui", Dot = dotSets },
	{ Icon = "📖", Text = "Codex",    Color = STEEL, Signal = "OpenCodex", Window = "CodexGui" },
	{ Icon = "🎁", Text = "Shop",     Color = FORGE, Signal = "OpenShop", Window = "ShopGui" },
	{ Icon = "🏆", Text = "Ranking",  Color = BASE,  Tab = "Rank", Window = "HUD" },
	{ Icon = "🗼", Text = "Tower",    Color = BASE,  Signal = "OpenTower", Window = "TowerGui" },
	{ Icon = "⚙", Text = "Settings", Color = BASE,  Signal = "OpenHelp" },
}

local gui = Instance.new("ScreenGui")
gui.Name = "MenuDockGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 2
gui.Enabled = false
gui.Parent = playerGui

local dots = {} -- [버튼 정의] = 빨간 점

local entries = {} -- { Button, Icon, Label } (위치 / 글자 크기는 layout() 이 화면에 맞게 정한다)
local menuOpen = false -- 폰: 접힌 메뉴(☰)가 열려 있나

-- 큰 창은 한 번에 하나: 어떤 버튼을 누르면 지금 열려 있는 다른 큰 창(펫 / 스탯 / 세트 / 도감 / 상점 / 메뉴)을 먼저 닫는다 (창끼리 겹쳐 보이지 않게). def.Window = 이 버튼이 여는 창이 들어 있는 화면 이름 (그 창은 그대로 둔다: 같은 버튼을 한 번 더 누르면 닫히는 토글이 유지된다)
local WINDOW_GUIS = { "PetGui", "ShopGui", "LevelStatGui", "CodexGui", "AugGui", "OddsGui", "TowerGui" }
function closeOtherWindows(keep)
	for _, name in ipairs(WINDOW_GUIS) do
		local g = playerGui:FindFirstChild(name)
		if g and name ~= keep then
			for _, child in ipairs(g:GetChildren()) do
				if child:IsA("Frame") and child.Visible and child.AbsoluteSize.Y >= 300 then child.Visible = false end
			end
		end
	end
	if keep ~= "HUD" then
		local hud = playerGui:FindFirstChild("HUD")
		local menu = hud and hud:FindFirstChild("MenuPanel")
		if menu and menu.Visible then menu.Visible = false end
	end
end

-- 버튼을 누른 것과 같은 일 (게임패드 버튼도 이 함수를 부른다: MenuDockClient 맨 아래 PadBind)
local function openDef(def)
	closeOtherWindows(def.Window)
	menuOpen = false -- (폰: 고르면 메뉴가 접힌다)
	if def.LobbySignal and player:GetAttribute("Zone") == "Lobby" then
		player:SetAttribute(def.LobbySignal, os.clock()) -- 마을에서는 무기 버튼이 곧바로 강화 창을 연다 (메뉴의 무기 탭은 고르기만 되고 강화는 못 한다)
	elseif def.Tab then
		player:SetAttribute("OpenMenuTab", def.Tab .. "|" .. tostring(os.clock())) -- (뒤에 시각을 붙여 매번 값이 달라지게: 같은 값을 다시 넣으면 변화 신호가 안 와서 "껐다 바로 다시 켜기"가 안 됐다)
	else
		player:SetAttribute(def.Signal, os.clock())
	end
end

local function build(index, def)
	local button = Instance.new("TextButton")
	button.Name = "Dock" .. def.Text
	button.Size = UDim2.new(0, SIZE, 0, SIZE)
	button.BackgroundColor3 = def.Color
	button.BorderSizePixel = 0
	button.Text = ""
	button.AutoButtonColor = false
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.RADIUS_BUTTON)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.INK
	stroke.Thickness = Theme.STROKE_BUTTON
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 190, 200))
	gradient.Rotation = 90
	gradient.Parent = button
	local scale = Instance.new("UIScale")
	scale.Parent = button
	-- 게임 아이콘 느낌: 윗면 광택 + 안쪽 흰 테 (스티커처럼 두툼하게)
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BorderSizePixel = 0
	gloss.Size = UDim2.new(1, -8, 0.42, 0)
	gloss.Position = UDim2.new(0, 4, 0, 3)
	gloss.Active = false
	gloss.Parent = button
	local glossCorner = Instance.new("UICorner")
	glossCorner.CornerRadius = UDim.new(0, Theme.RADIUS_BUTTON - 3)
	glossCorner.Parent = gloss
	local glossFade = Instance.new("UIGradient")
	glossFade.Rotation = 90
	glossFade.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.66), NumberSequenceKeypoint.new(1, 1) })
	glossFade.Parent = gloss
	local rim = Instance.new("Frame")
	rim.Name = "Rim"
	rim.BackgroundTransparency = 1
	rim.Size = UDim2.new(1, -6, 1, -6)
	rim.Position = UDim2.new(0, 3, 0, 3)
	rim.Active = false
	rim.Parent = button
	local rimCorner = Instance.new("UICorner")
	rimCorner.CornerRadius = UDim.new(0, Theme.RADIUS_BUTTON - 3)
	rimCorner.Parent = rim
	local rimStroke = Instance.new("UIStroke")
	rimStroke.Color = Color3.new(1, 1, 1)
	rimStroke.Thickness = 1.2
	rimStroke.Transparency = 0.62
	rimStroke.Parent = rim
	-- 이름표는 리본 띠 위에 (칸보다 조금 넓게 튀어나온 짙은 띠 + 굵은 테두리)
	local ribbon = Instance.new("Frame")
	ribbon.Name = "Ribbon"
	ribbon.BackgroundColor3 = def.Color:Lerp(Color3.fromRGB(20, 18, 40), 0.5) -- (조금 더 짙게: 흰 글자가 또렷하게)
	ribbon.BorderSizePixel = 0
	ribbon.Size = UDim2.new(1, 10, 0.27, 0)
	ribbon.Position = UDim2.new(0, -5, 0.69, 0)
	ribbon.ZIndex = 2
	ribbon.Active = false
	ribbon.Parent = button
	local ribbonCorner = Instance.new("UICorner")
	ribbonCorner.CornerRadius = UDim.new(0, 5)
	ribbonCorner.Parent = ribbon
	local ribbonStroke = Instance.new("UIStroke")
	ribbonStroke.Color = Theme.INK
	ribbonStroke.Thickness = Theme.STROKE_BUTTON
	ribbonStroke.Parent = ribbon
	local ribbonShine = Instance.new("UIGradient")
	ribbonShine.Rotation = 90
	ribbonShine.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(205, 205, 215)) -- (예전 175: 띠가 회색으로 바래 보였다)
	ribbonShine.Parent = ribbon

	local icon = Instance.new("TextLabel")
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.new(1, 0, 0.6, 0)
	icon.Position = UDim2.new(0, 0, 0.03, 0)
	icon.Text = def.Icon
	icon.TextSize = 30
	icon.Font = Enum.Font.GothamBold
	icon.Parent = button
	if Icon and MENU_ICON[def.Text] then pcall(Icon.Cover, icon, MENU_ICON[def.Text]) end -- (12-02) 그림이 있으면 이모지 대신 그림

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0.27, 0)
	label.Position = UDim2.new(0, 0, 0.69, 0)
	label.Text = def.Text
	label.TextSize = 14
	-- 굵은 글꼴: FredokaOne 에는 한글/일본어/중국어 글자가 없어서 번역되면 가늘고 작은 기본 글꼴로 바뀌어 어색했다.
	-- 굵기를 지정한 글꼴은 다른 나라 글자도 같은 굵기로 그려진다
	label.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
	label.ZIndex = 3
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = 1
	label.Parent = button
	local labelStroke = Instance.new("UIStroke") -- 글자 테두리: 기본 테두리보다 두껍고 부드럽게 (게임 버튼 글자 느낌)
	labelStroke.Color = Theme.INK
	labelStroke.Thickness = 1.6
	labelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	labelStroke.Parent = label

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.Size = UDim2.new(0, 20, 0, 20)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.new(1, -4, 0, 4)
	dot.BackgroundColor3 = Color3.fromRGB(225, 60, 60)
	dot.BorderSizePixel = 0
	dot.Visible = false
	dot.ZIndex = 5
	dot.Parent = button
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = dot
	local dotStroke = Instance.new("UIStroke")
	dotStroke.Color = Color3.fromRGB(255, 255, 255)
	dotStroke.Thickness = 2
	dotStroke.Parent = dot
	local dotMark = Instance.new("TextLabel")
	dotMark.BackgroundTransparency = 1
	dotMark.Size = UDim2.new(1, 0, 1, 0)
	dotMark.Text = "!"
	dotMark.TextSize = 14
	dotMark.Font = Enum.Font.GothamBlack
	dotMark.TextColor3 = Color3.fromRGB(255, 255, 255)
	dotMark.ZIndex = 6
	dotMark.Parent = dot
	local dotScale = Instance.new("UIScale")
	dotScale.Parent = dot
	TweenService:Create(dotScale, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.25 }):Play()
	dots[def] = dot
	entries[index] = { Button = button, Icon = icon, Label = label }

	button.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.1), { Scale = 1.08 }):Play()
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.1), { Scale = 1 }):Play()
	end)
	button.Activated:Connect(function()
		scale.Scale = 0.92
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		openDef(def)
	end)
end

for index, def in ipairs(BUTTONS) do build(index, def) end

-- (12-04 @PennyMcDev 피드백) 게임패드 / 콘솔: 창을 패드 버튼으로도 연다 (버튼을 누른 것과 같은 길)
--   DPadDown = Stats · ButtonL2 = Sets · ButtonR3 = Codex · ButtonL3 = Pets (키보드 T / Y / J / P 와 같음)
for signal, key in pairs({ OpenStats = Enum.KeyCode.DPadDown, OpenAug = Enum.KeyCode.ButtonL2, OpenCodex = Enum.KeyCode.ButtonR3, OpenPet = Enum.KeyCode.ButtonL3 }) do
	for _, def in ipairs(BUTTONS) do
		if def.Signal == signal then
			require(ReplicatedStorage:WaitForChild("PadBind")).Bind("Pad" .. signal, key, function() openDef(def) end)
			break
		end
	end
end

-- 할 일이 생겼는지 0.5초마다 확인해서 빨간 점을 켜고 끈다 (골드는 자주 바뀌어서 이벤트 대신 주기 확인)
local function refreshDots()
	computeGoldDots()
	for def, dot in pairs(dots) do
		local ok, on = pcall(function() return def.Dot ~= nil and def.Dot() end)
		dot.Visible = ok and on == true
	end
end

-- 폰(작은 화면)용: 왼쪽 위 카드 아래에 "☰ Menu" 버튼 하나만 두고, 누르면 작은 아이콘 5 x 2 격자가 펼쳐진다 (화면을 가리지 않게). 빨간 점이 하나라도 있으면 ☰ 버튼에도 점이 뜬다.
local toggle = Instance.new("TextButton")
toggle.Name = "DockToggle"
toggle.Size = UDim2.new(0, 84, 0, 34)
toggle.BackgroundColor3 = Theme.BASE
toggle.BorderSizePixel = 0
toggle.AutoButtonColor = true
toggle.Text = "📋 Menu"
toggle.TextSize = 14
toggle.Font = Enum.Font.GothamBlack
toggle.TextColor3 = Color3.new(1, 1, 1)
toggle.TextStrokeColor3 = Theme.INK
toggle.TextStrokeTransparency = 0.2
toggle.Visible = false
toggle.Parent = gui
do
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.RADIUS_BUTTON)
	corner.Parent = toggle
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.INK
	stroke.Thickness = Theme.STROKE_BUTTON
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = toggle
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 190, 200))
	gradient.Rotation = 90
	gradient.Parent = toggle
end
local toggleDot = Instance.new("Frame")
toggleDot.Size = UDim2.new(0, 18, 0, 18)
toggleDot.AnchorPoint = Vector2.new(0.5, 0.5)
toggleDot.Position = UDim2.new(1, -2, 0, 2)
toggleDot.BackgroundColor3 = Color3.fromRGB(225, 60, 60)
toggleDot.BorderSizePixel = 0
toggleDot.Visible = false
toggleDot.ZIndex = 5
toggleDot.Parent = toggle
do
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = toggleDot
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 2
	stroke.Parent = toggleDot
	local mark = Instance.new("TextLabel")
	mark.BackgroundTransparency = 1
	mark.Size = UDim2.new(1, 0, 1, 0)
	mark.Text = "!"
	mark.TextSize = 12
	mark.Font = Enum.Font.GothamBlack
	mark.TextColor3 = Color3.new(1, 1, 1)
	mark.ZIndex = 6
	mark.Parent = toggleDot
end
toggle.Activated:Connect(function() menuOpen = not menuOpen end)

-- 버튼이 열렸는가 (한 번 열리면 이번 접속 동안 계속 열림). 막 열린 순간에는 통통 튀며 빨간 점으로 알린다
local unlockedOnce = {}
local readyAt = nil
function isUnlocked(def)
	local check = UNLOCK[def.Text]
	if not check or unlockedOnce[def] then return true end
	local ok, open = pcall(check)
	if ok and open then
		unlockedOnce[def] = true
		if readyAt and os.clock() - readyAt > 3 then -- (접속 직후 저장된 진행도로 한꺼번에 열리는 것은 알리지 않는다)
			local entry
			for index, d in ipairs(BUTTONS) do if d == def then entry = entries[index] end end
			local scale = entry and entry.Button:FindFirstChildOfClass("UIScale")
			if scale then
				task.spawn(function()
					for _ = 1, 3 do
						TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.25 }):Play()
						task.wait(0.22)
						TweenService:Create(scale, TweenInfo.new(0.18), { Scale = 1 }):Play()
						task.wait(0.22)
					end
				end)
			end
		end
		return true
	end
	return false
end

-- 화면에 맞게 버튼 자리 / 크기를 정한다 (0.5초마다). 큰 화면: 왼쪽 카드 아래 2열 5줄 / 폰: ☰ 아래에 5열 2줄 (펼쳤을 때만)
local function layout(compact, hud)
	local size, gap, columns, x, y, iconSize, labelSize
	if compact then
		local old = hud and hud:FindFirstChild("MenuButton")
		local baseY = old and old.Position.Y.Offset or 190 -- MobileLayoutClient 가 정한 "메뉴 / 설정 버튼 줄" 높이를 그대로 쓴다
		if PHONE_PC then
			local sc = gui:FindFirstChild("MobileScale")
			local ds = sc and sc:IsA("UIScale") and sc.Scale or 1
			baseY = TOP_Y - 4 + math.max(0, math.ceil(54 / ds) - 60) -- Roblox 왼쪽 위 아이콘 줄(약 52px) 아래로 카드와 같이 내려간다 (MobileLayoutClient 와 같은 식)
		end -- 폰(PC 배치): 카드 바로 아래에 ☰ 버튼 (세로로 긴 버튼 줄이 왼쪽 조이스틱 자리를 가리지 않게)
		toggle.Position = UDim2.new(0, PHONE_PC and 16 or 12, 0, baseY)
		size, gap, columns, x, y, iconSize, labelSize = 50, 6, 5, PHONE_PC and 16 or 12, baseY + 42, 22, 10
	else
		size, gap, columns, x, y, iconSize, labelSize = SIZE, GAP, 2, 16, TOP_Y, 30, 13
	end
	-- 싸우는 중(필드 / 던전에서 콤보가 이어지거나 보스전)에는 메뉴 아이콘을 작게 접는다: 이름표를 숨기고 아이콘만 (화면을 덜 가리게.
	-- 모바일 게임 UI 원칙: 전투 중에는 꼭 필요한 정보만). 싸움이 끝나면 다시 펼쳐진다
	local zoneNow = player:GetAttribute("Zone")
	local fighting = (zoneNow == "Field" or zoneNow == "Dungeon") and (player:GetAttribute("BossFight") or (player:GetAttribute("Combo") or 0) > 0 or player:GetAttribute("InDoomArena") ~= nil)
	local slim = fighting and not compact
	if slim then size, gap, iconSize = math.floor(SIZE * 0.66), 5, 22 end
	toggle.Visible = compact
	local anyDot = false
	local slot = 0
	for index, entry in ipairs(entries) do
		local unlocked = isUnlocked(BUTTONS[index])
		local column = slot % columns
		local row = math.floor(slot / columns)
		if unlocked then slot += 1 end -- (잠긴 버튼은 자리를 차지하지 않는다: 열린 버튼끼리 빈칸 없이 모인다)
		entry.Button.Size = UDim2.new(0, size, 0, size)
		entry.Button.Position = UDim2.new(0, x + column * (size + gap), 0, y + row * (size + gap))
		entry.Button.Visible = unlocked and ((not compact) or menuOpen)
		entry.Icon.TextSize = iconSize
		entry.Label.TextSize = labelSize
		entry.Label.Visible = not slim
		local ribbon = entry.Button:FindFirstChild("Ribbon")
		if ribbon then ribbon.Visible = not slim end
		entry.Icon.Size = slim and UDim2.new(1, 0, 1, 0) or UDim2.new(1, 0, 0.6, 0)
		entry.Icon.Position = slim and UDim2.new(0, 0, 0, 0) or UDim2.new(0, 0, 0.03, 0)
		local dot = dots[BUTTONS[index]]
		if dot and dot.Visible and unlocked then anyDot = true end
	end
	toggleDot.Visible = compact and anyDot and not menuOpen
end

-- 기존 작은 Menu / Settings 버튼은 숨긴다 (단축키 B / H 는 그대로, 설정은 Settings 버튼으로)
local function sync()
	local compact = playerGui:GetAttribute("UiCompact") == true or PHONE_PC
	local hud = playerGui:FindFirstChild("HUD")
	local hudOn = hud ~= nil and hud.Enabled
	gui.Enabled = hudOn
	if not hudOn then return end
	if not compact then menuOpen = false end
	for _, name in ipairs({ "MenuButton", "HelpButton" }) do
		local old = hud:FindFirstChild(name)
		if old then old.Visible = false end
	end
	layout(compact, hud)
end
task.spawn(function()
	while true do
		if not readyAt and attr("DataReady") == true then readyAt = os.clock() end
		pcall(refreshDots)
		pcall(sync)
		task.wait(0.5)
	end
end)
