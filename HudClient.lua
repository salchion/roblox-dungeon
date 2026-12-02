-- HudClient (StarterPlayer > StarterPlayerScripts 안의 LocalScript, 이름: HudClient)
-- 왼쪽 위 상태 카드: 레벨 배지 + 경험치 막대 + 전투력 + 골드 / 티켓 / 열쇠 칩 + 무기 + 위치.
-- 값은 모두 서버가 정한 플레이어 Attribute 에서 읽는다 (서버 호출 없음). 예전의 글자뭉치 패널(PlayerClient)을 대신한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local okIcon, Icon = pcall(function() return require(ReplicatedStorage:WaitForChild("IconTable", 5)) end) -- (12-02) 손그림 아이콘 표: 없거나 깨지면 이모지 그대로
if not okIcon or type(Icon) ~= "table" then Icon = nil end
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "HudGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 4
gui.IgnoreGuiInset = true -- 다른 HUD 와 같은 좌표 기준 (위쪽 Roblox 바 아래로 밀리지 않게)
gui.Parent = playerGui

local function make(class, props, parent)
	local instance = Instance.new(class)
	for key, value in pairs(props) do instance[key] = value end
	instance.Parent = parent
	return instance
end

local function round(parent, radius)
	return make("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, parent)
end

local function text(props, parent)
	props.BackgroundTransparency = 1
	props.Font = props.Font or Enum.Font.GothamBold
	props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
	props.TextSize = props.TextSize or 13
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.TextStrokeColor3 = props.TextStrokeColor3 or Color3.fromRGB(10, 12, 24) -- 굵은 외곽선 글씨 (모바일 게임처럼 또렷하게)
	props.TextStrokeTransparency = props.TextStrokeTransparency or 0.35
	return make("TextLabel", props, parent)
end

local function comma(n)
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

------------------------------------------------------------
-- 카드 (240 x 176): 아래의 메뉴 / 설정 버튼 위치는 그대로 두었다
------------------------------------------------------------
local card = make("Frame", {
	Name = "HudCard", Size = UDim2.new(0, 244, 0, 176), Position = UDim2.new(0, 16, 0, 60),
	BackgroundColor3 = Color3.fromRGB(98, 72, 172), BackgroundTransparency = 0.04, BorderSizePixel = 0,
}, gui)
round(card, 12)
make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.6, 0.55, 0.72)), Rotation = 90 }, card)
local cardStroke = make("UIStroke", { Color = Color3.fromRGB(14, 16, 30), Thickness = 3, Transparency = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)

-- 레벨 배지
local badge = make("Frame", { Size = UDim2.new(0, 50, 0, 50), Position = UDim2.new(0, 10, 0, 10), BackgroundColor3 = Color3.fromRGB(70, 120, 230), BorderSizePixel = 0 }, card)
round(badge, 12)
make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(110, 170, 255), Color3.fromRGB(60, 80, 200)), Rotation = 90 }, badge)
make("UIStroke", { Color = Color3.fromRGB(190, 215, 255), Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, badge)
text({ Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 0, 4), Text = "LV", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.fromRGB(220, 235, 255) }, badge)
local levelText = text({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(0, 0, 0, 16), Text = "1", TextSize = 22, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Center }, badge)

-- 이름 + 전투력
local nameText = text({ Size = UDim2.new(1, -76, 0, 16), Position = UDim2.new(0, 68, 0, 9), Text = player.DisplayName, TextSize = 10, TextColor3 = Color3.fromRGB(175, 185, 220), TextTruncate = Enum.TextTruncate.AtEnd }, card)
-- (12-03) 전투력도 그림이 있으면 칩처럼 20px 그림 + 숫자 (RichText 안에는 그림을 넣을 수 없다). 없으면 예전처럼 ⚡ + 숫자
local powerImage = Icon and Icon.Id("Cur_Power")
if powerImage then
	make("ImageLabel", { Size = UDim2.new(0, 20, 0, 20), Position = UDim2.new(0, 66, 0, 27), BackgroundTransparency = 1, Image = powerImage, ScaleType = Enum.ScaleType.Fit }, card)
end
local powerText = text({ Size = UDim2.new(1, powerImage and -100 or -76, 0, 26), Position = UDim2.new(0, powerImage and 90 or 68, 0, 24), Text = "⚡ 0", TextSize = 22, Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(255, 225, 110), RichText = true }, card)

-- 경험치 막대 (글자를 막대 안에)
local xpBack = make("Frame", { Size = UDim2.new(1, -20, 0, 16), Position = UDim2.new(0, 10, 0, 66), BackgroundColor3 = Color3.fromRGB(34, 38, 58), BorderSizePixel = 0 }, card)
round(xpBack, 8)
make("UIStroke", { Color = Color3.fromRGB(10, 12, 24), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, xpBack)
local xpFill = make("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(110, 200, 255), BorderSizePixel = 0 }, xpBack)
round(xpFill, 7)
make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(150, 225, 255), Color3.fromRGB(80, 150, 255)) }, xpFill)
local xpText = text({ Size = UDim2.new(1, 0, 1, 0), Text = "", TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3 }, xpBack)
xpText.TextStrokeTransparency = 0.2

-- 자원 칩 3개: 골드 / 티켓 / 열쇠
-- (12-02) 손그림 아이콘이 있으면 칩 왼쪽에 16px 그림 + 숫자 (RichText 안에는 그림을 넣을 수 없어서 따로 둔다). 없으면 예전처럼 이모지 + 숫자
local iconOn = {}
local function chip(x, width, color, iconKey)
	local frame = make("Frame", { Size = UDim2.new(0, width, 0, 26), Position = UDim2.new(0, x, 0, 88), BackgroundColor3 = Color3.fromRGB(56, 42, 104), BorderSizePixel = 0 }, card)
	round(frame, 8)
	make("UIStroke", { Color = color, Thickness = 1, Transparency = 0.55, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, frame)
	local image = Icon and iconKey and Icon.Id(iconKey)
	if image then
		make("ImageLabel", { Size = UDim2.new(0, 16, 0, 16), Position = UDim2.new(0, 5, 0.5, -8), BackgroundTransparency = 1, Image = image, ScaleType = Enum.ScaleType.Fit }, frame)
		iconOn[iconKey] = true
		return text({ Size = UDim2.new(1, -26, 1, 0), Position = UDim2.new(0, 23, 0, 0), Text = "", TextSize = 11, RichText = true }, frame)
	end
	return text({ Size = UDim2.new(1, -8, 1, 0), Position = UDim2.new(0, 6, 0, 0), Text = "", TextSize = 11, RichText = true }, frame)
end
local function lead(iconKey, emoji) return iconOn[iconKey] and "" or (emoji .. " ") end
local goldText = chip(10, 106, Color3.fromRGB(255, 215, 90), "Cur_Gold")
local ticketText = chip(120, 54, Color3.fromRGB(215, 160, 255), "Cur_Ticket")
local keyText = chip(178, 56, Color3.fromRGB(150, 240, 200), "Cur_Key")

-- 무기 / 위치
local weaponText = text({ Name = "HudWeaponRow", Size = UDim2.new(1, -20, 0, 18), Position = UDim2.new(0, 10, 0, 122), Text = "", TextSize = 10, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd }, card)
local zoneText = text({ Name = "HudZoneRow", Size = UDim2.new(1, -20, 0, 18), Position = UDim2.new(0, 10, 0, 146), Text = "", TextSize = 10, TextColor3 = Color3.fromRGB(175, 185, 220), RichText = true }, card)
make("Frame", { Name = "HudSep", Size = UDim2.new(1, -20, 0, 1), Position = UDim2.new(0, 10, 0, 118), BackgroundColor3 = Color3.fromRGB(60, 66, 100), BackgroundTransparency = 0.5, BorderSizePixel = 0 }, card)

local function refresh()
	local level = player:GetAttribute("Level") or 1
	local xp, needed = player:GetAttribute("XP") or 0, player:GetAttribute("XPNeeded") or 1
	local maxed = level >= Config.Level.Max
	local blocked = not maxed and level >= Config.GetLevelCap(player:GetAttribute("GatePassed") or 0)
	levelText.Text = tostring(level)
	local title = player:GetAttribute("Title") or ""
	nameText.Text = (title ~= "" and ("『" .. title .. "』 ") or "") .. player.DisplayName -- 내 머리 위 이름표는 내 화면에서 숨기므로 칭호는 여기서 보인다
	if maxed then -- 최대 레벨 이후: 패러건 막대 (다 차면 포인트 +1)
		local pxp, pneed = player:GetAttribute("ParagonXp") or 0, math.max(1, player:GetAttribute("ParagonXpNeeded") or 1)
		local earned = player:GetAttribute("ParagonEarned") or 0
		xpFill.Size = UDim2.new(earned >= Config.ParagonMaxPoints and 1 or math.clamp(pxp / pneed, 0, 1), 0, 1, 0)
		xpFill.BackgroundColor3 = Color3.fromRGB(120, 190, 255)
		xpText.Text = string.format("★ Paragon %d", earned)
	else
		xpFill.Size = UDim2.new(blocked and 1 or math.clamp(xp / needed, 0, 1), 0, 1, 0)
		xpFill.BackgroundColor3 = blocked and Color3.fromRGB(255, 170, 60) or Color3.fromRGB(110, 200, 255)
		xpText.Text = blocked and "Breakthrough needed!" or string.format("%s / %s XP", comma(xp), comma(needed))
	end
	powerText.Text = (powerImage and "" or "⚡ ") .. comma(player:GetAttribute("Power") or 0) .. " <font size='9' color='#9aa4cc'>Power</font>"
	goldText.Text = lead("Cur_Gold", "💰") .. "<font color='#ffd966'>" .. comma(player:GetAttribute("Gold") or 0) .. "</font>"
	ticketText.Text = lead("Cur_Ticket", "🎫") .. "<font color='#d9a6ff'>" .. comma(player:GetAttribute("Tickets") or 0) .. "</font>"
	local keys = (player:GetAttribute("Keys") or 0) + (player:GetAttribute("KeysNormal") or 0) + (player:GetAttribute("KeysHard") or 0)
	keyText.Text = lead("Cur_Key", "🗝") .. "<font color='#a6f0c8'>" .. keys .. "</font>"

	local weaponLevel = player:GetAttribute("WeaponLevel") or 0
	local tier = Config.GetWeaponTier(weaponLevel)
	weaponText.Text = string.format("⚔ <font color='#%s'>%s</font>", tier.Color:ToHex(), Config.FormatWeapon(weaponLevel, player:GetAttribute("WeaponType")))

	if not player:GetAttribute("DataReady") then -- 저장된 정보를 불러오는 동안은 멈춘 게 아니라는 걸 바로 알려 준다
		zoneText.Text = "⏳ <font color='#ffe16e'>Loading your data...</font>"
		return
	end
	local zone = player:GetAttribute("Zone") or "Lobby"
	local zoneName = zone == "Lobby" and "Town" or zone == "Dungeon" and (player:GetAttribute("DungeonLabel") or "Dungeon") or string.format("Field · Best Zone %d", player:GetAttribute("MaxZone") or 0)
	zoneText.Text = string.format("📍 %s   <font color='#8fd8ff'>🎟 Free %d/%d</font>", zoneName, player:GetAttribute("DungeonFree") or 0, Config.Keys.FreeDaily)
end

for _, name in ipairs({ "DataReady", "Level", "XP", "XPNeeded", "ParagonXp", "ParagonXpNeeded", "ParagonEarned", "GatePassed", "Power", "Gold", "Tickets", "Keys", "KeysNormal", "KeysHard", "WeaponLevel", "Zone", "MaxZone", "Title", "DungeonFree", "DungeonLabel" }) do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end
refresh()

-- 레벨업: 배지가 톡 튄다
local lastLevel = player:GetAttribute("Level") or 1
player:GetAttributeChangedSignal("Level"):Connect(function()
	local level = player:GetAttribute("Level") or 1
	if level > lastLevel then
		badge.Size = UDim2.new(0, 64, 0, 64)
		badge.Position = UDim2.new(0, 3, 0, 3)
		TweenService:Create(badge, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(0, 50, 0, 50), Position = UDim2.new(0, 10, 0, 10) }):Play()
		cardStroke.Transparency = 0
		TweenService:Create(cardStroke, TweenInfo.new(1.2), { Transparency = 0.35 }):Play()
	end
	lastLevel = level
end)

-- 내 머리 위 칭호 글자(예: 🏆 Hall of Fame #1)는 내 화면에서는 숨긴다: 화면 가운데를 가리고, 칭호는 이 카드 이름 앞에 이미 보인다 (다른 사람에게는 보인다)
local function hideOwnTitle(character)
	local head = character:WaitForChild("Head", 10)
	if not head then return end
	local function check(child)
		if child.Name == "TitleTag" and child:IsA("BillboardGui") then child.Enabled = false end
	end
	for _, child in ipairs(head:GetChildren()) do check(child) end
	head.ChildAdded:Connect(check)
end
player.CharacterAdded:Connect(hideOwnTitle)
if player.Character then task.spawn(hideOwnTitle, player.Character) end

-- 데스크톱: 전투력 / 경험치는 화면 아래 가운데(무기 바와 스킬 바 사이, BigHudClient)로 옮겼다. 카드에서는 그 두 줄을 숨기고 아래 줄들을 끌어올린다.
-- 폰(작은 화면)은 아래 가운데가 좁아서 예전처럼 카드 안에 그대로 둔다 (MobileLayoutClient 의 UiCompact 속성으로 구분).
local chipFrames = { goldText.Parent, ticketText.Parent, keyText.Parent }
local sepLine = card:FindFirstChild("HudSep")
local function applyCardLayout()
	local desktop = playerGui:GetAttribute("UiCompact") ~= true
	powerText.Visible = not desktop
	xpBack.Visible = not desktop
	for _, frame in ipairs(chipFrames) do
		frame.Position = UDim2.new(0, frame.Position.X.Offset, 0, desktop and 66 or 88)
	end
	if sepLine then sepLine.Position = UDim2.new(0, 10, 0, desktop and 96 or 118) end
	weaponText.Position = UDim2.new(0, 10, 0, desktop and 100 or 122)
	zoneText.Position = UDim2.new(0, 10, 0, desktop and 124 or 146)
	nameText.Position = desktop and UDim2.new(0, 68, 0, 18) or UDim2.new(0, 68, 0, 9)
	nameText.TextSize = desktop and 15 or 10
	nameText.Size = desktop and UDim2.new(1, -76, 0, 22) or UDim2.new(1, -76, 0, 16)
	if desktop then card.Size = UDim2.new(0, 244, 0, 150) end
end
task.spawn(function()
	while true do
		applyCardLayout()
		task.wait(0.5)
	end
end)
