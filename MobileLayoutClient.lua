-- MobileLayoutClient (StarterPlayer > StarterPlayerScripts 안의 LocalScript, 이름: MobileLayoutClient)
-- 작은 화면(폰 가로 896x414, 740x360, 640x360 / 세로 414x896)에서 UI 가 겹치지 않게 한 곳에서 정리한다.
-- 데스크톱(화면 900x560 이상)에서는 아무것도 바꾸지 않는다: 작은 화면일 때만 적용하고, 커지면 원래대로 되돌린다.
--
-- 하는 일
--  1) 모든 HUD ScreenGui 의 UIScale 을 같은 값(0.7~1)으로 맞춘다. (예전에는 HUD / Goal / Rift / Tutorial 은 0.55 까지 줄고
--     HudClient / LevelStat / Pet 은 1 이라서 서로 다른 크기로 겹쳤다.) 글씨가 읽히도록 0.7 아래로는 줄이지 않는다.
--  2) 왼쪽 위 = HudClient 카드(줄인 모양) + 메뉴 / 설정 / 스탯 버튼 줄. 미션 카드는 위쪽 가운데로 (GoalClient / TutorialClient 가
--     PlayerGui 의 Ui* 속성을 읽어서 스스로 놓는다).
--  3) 오른쪽 위 = 작은 버튼(랭킹 / 파티, 던전에서는 특성) 으로 접어 둔 패널 + 작게 줄인 레이더.
--  4) 아래 가운데 = 스킬 바 + 자동 공격(R) 버튼 한 줄. 왼쪽 아래(조이스틱) / 오른쪽 아래(점프) 200x200 은 비워 둔다.
--  5) 키 안내 줄(ControlsHint) 숨김, 토스트 / 튜토리얼 안내 카드는 아래 가운데로, 큰 창(메뉴 등)은 화면에 맞게 줄임.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"))
local PHONE_PC = Config.PhonePcStyle == true and UserInputService.TouchEnabled and not UserInputService.MouseEnabled -- 폰도 PC 배치를 줄여 쓴다 (Config.PhonePcStyle)

-- 폰에서 화면을 자동으로 가로로 (센서: 폰을 왼쪽 / 오른쪽으로 돌려도 가로 유지). PC 에서는 아무 영향이 없다.
pcall(function() playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor end)

local THUMB = 200       -- 모바일 조이스틱 / 점프 버튼 영역 (실제 픽셀)
local MIN_SCALE = 0.7   -- 이보다 작게 줄이면 12px 글씨가 8px 아래로 내려간다
local PILL_Y = 6
local PANEL_Y = 52      -- 접이식 패널 / 레이더 시작 높이 (버튼 줄 아래)

-- UIScale 을 직접 가진 화면(자기 fit() 이 있다) / 가지고 있지 않은 화면
local THEIRS = { HUD = true, ShopGui = true, GoalHUD = true, RiftHUD = true, TutorialHUD = true }
local OWN = { HudGui = true, LevelStatGui = true, PetGui = true, HUDFx = true, EvolveFx = true, AugGui = true, MenuDockGui = true }

local GROW = { WeaponBarGui = true, DpsPanelGui = true, DepthGui = true, OnlineGui = true, BigHudGui = true } -- 데스크톱에서만 크게 키우는 화면
local st = { compact = false, s = 1 }
local saved = {}      -- [객체] = { [속성] = { 원래 값 } }
local cache = {}
local driven = {}     -- 이미 감시 중인 UIScale
local guarded = {}    -- 이미 감시 중인 객체 (보이면 안 되는 것)
local watched = {}    -- (P-4) 이미 Visible 을 지켜보는 창/패널
local watchedGuis = {} -- (P-4) 이미 Enabled 를 지켜보는 화면(ScreenGui)
local fitScales = {}  -- 큰 창에 붙인 UIScale
local open = nil      -- 펼쳐진 접이식 패널: "party" | "rank" | "stat" | nil
local ui, scaleObj, pillRank, pillParty, pillStat, pillShop, zoomIn, zoomOut
local layoutCompact, layoutCalm

local function make(class, props, parent)
	local instance = Instance.new(class)
	for key, value in pairs(props) do instance[key] = value end
	instance.Parent = parent
	return instance
end

local function set(obj, prop, value)
	if not obj or not obj.Parent then return end
	local rec = saved[obj]
	if not rec then
		rec = {}
		saved[obj] = rec
	end
	if rec[prop] == nil then rec[prop] = { obj[prop] } end
	if obj[prop] ~= value then obj[prop] = value end
end

local function restoreAll()
	for obj, rec in pairs(saved) do
		if obj.Parent then
			for prop, box in pairs(rec) do obj[prop] = box[1] end
		end
	end
	saved = {}
end

local function find(root, name)
	local found = cache[name]
	if found and found:IsDescendantOf(playerGui) then return found end
	cache[name] = nil
	if not root then return nil end
	found = root:FindFirstChild(name, true)
	cache[name] = found
	return found
end

-- 데스크톱 UI 확대 배수: 큰 화면에서 기본 1.3배(화면에 맞는 만큼만), 설정 창의 "UI Size" 로 0.85~1.5 를 곱한다. 폰(작은 화면)은 1 로 고정.
local function uiMul()
	if st.compact then return 1 end
	local pref = player:GetAttribute("UiPref")
	return 1.3 * math.clamp(type(pref) == "number" and pref or 1, 0.5, 1.6)
end

local function desktopScale(viewport)
	return math.clamp(math.min(viewport.X / 1100, viewport.Y / 720), 0.55, math.max(1, uiMul())) -- 다른 스크립트들의 fit() 과 같은 식
end

------------------------------------------------------------
-- 접이식 버튼 (오른쪽 위)
------------------------------------------------------------
local function pill(name, text, width, onClick)
	local button = make("TextButton", {
		Name = name, Size = UDim2.new(0, width, 0, 40), AnchorPoint = Vector2.new(1, 0), Text = text,
		Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.fromRGB(240, 242, 250),
		BackgroundColor3 = Color3.fromRGB(98, 72, 172), BackgroundTransparency = 0.04, BorderSizePixel = 0, AutoButtonColor = true, Visible = false,
	}, ui)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, button)
	make("UIStroke", { Color = Color3.fromRGB(16, 12, 34), Thickness = 3, Transparency = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, button)
	make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.76, 0.76, 0.86)), Rotation = 90 }, button)
	button.TextStrokeColor3 = Color3.fromRGB(16, 12, 34)
	button.TextStrokeTransparency = 0.45
	button.Activated:Connect(onClick)
	return button
end

local function ensureUi()
	if ui and ui.Parent then return end
	ui = make("ScreenGui", { Name = "MobileUi", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = -1, Enabled = false }, playerGui)
	scaleObj = make("UIScale", { Name = "MobileScale" }, ui)
	local function toggle(which)
		open = open ~= which and which or nil
		task.defer(function()
			local vp = workspace.CurrentCamera.ViewportSize
			if st.compact then layoutCompact(vp) else layoutCalm(vp) end
		end)
	end
	pillRank = pill("RankPill", "🏆 Ranking", 92, function() toggle("rank") end)
	pillParty = pill("PartyPill", "👥 Party", 116, function() toggle("party") end)
	pillStat = pill("StatPill", "✨ Traits / Exit", 150, function() toggle("stat") end)
	pillShop = pill("ShopPill", "🎁 Shop", 96, function() player:SetAttribute("OpenShop", os.clock()) end) -- PlayerClient 가 신호를 받아 상점 창을 연다
	pillShop.BackgroundColor3 = Color3.fromRGB(190, 70, 105)
	pillShop.TextSize = 16 -- 모바일 게임 상점 배너처럼 크고 굵게
	pillShop.Font = Enum.Font.GothamBlack
	pillShop.TextStrokeTransparency = 0.2
	pillShop.TextStrokeColor3 = Color3.fromRGB(40, 12, 24)
	local shopStroke = pillShop:FindFirstChildOfClass("UIStroke")
	if shopStroke then shopStroke.Color, shopStroke.Thickness, shopStroke.Transparency = Color3.fromRGB(30, 10, 20), 3, 0 end
	make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 190, 200)), Rotation = 90 }, pillShop)
	-- 카메라 거리 버튼 (왼쪽 가운데): 시점을 뒤로 빼거나 당긴다. 눌러도 손가락 두 개로 벌리고 오므리는 줌은 그대로 쓸 수 있다.
	local function zoomButton(name, text, offsetY, delta)
		local button = make("TextButton", {
			Name = name, Size = UDim2.new(0, 46, 0, 46), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, offsetY), Text = text,
			Font = Enum.Font.GothamBlack, TextSize = 24, TextColor3 = Color3.fromRGB(240, 242, 250),
			BackgroundColor3 = Color3.fromRGB(34, 40, 70), BackgroundTransparency = 0.25, BorderSizePixel = 0, AutoButtonColor = true, Visible = false,
		}, ui)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, button)
		make("UIStroke", { Color = Color3.fromRGB(110, 130, 220), Thickness = 1.5, Transparency = 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, button)
		button.Activated:Connect(function()
			local cam = workspace.CurrentCamera
			local current = (cam.CFrame.Position - cam.Focus.Position).Magnitude
			local target = math.clamp(current + delta, 10, 60)
			player.CameraMinZoomDistance = target -- 잠깐 그 거리로 고정했다가 풀면 그 거리에 머문다
			player.CameraMaxZoomDistance = target
			task.delay(0.35, function()
				player.CameraMinZoomDistance = 8
				player.CameraMaxZoomDistance = 60
			end)
		end)
		return button
	end
	zoomOut = zoomButton("ZoomOut", "-", 28, 8) -- 시점 뒤로 (멀리)
	zoomIn = zoomButton("ZoomIn", "+", -28, -8) -- 시점 앞으로 (가까이)
end

------------------------------------------------------------
-- 큰 창(메뉴 / 강화 / 장비 / 던전 선택 / 펫 / 스탯 ...)을 화면 안에 맞춘다
------------------------------------------------------------
local function isModal(f)
	return f:IsA("Frame") and f.AnchorPoint == Vector2.new(0.5, 0.5) and f.Size.X.Scale == 0 and f.Size.Y.Scale == 0
		and f.Size.Y.Offset >= 300 and math.abs(f.Position.X.Scale - 0.5) < 0.01 and f.Position.X.Offset == 0
end

local function fitModal(f, vw, vh, k)
	local own = f:FindFirstChild("FitScale")
	-- (12-05 4차 감사) 메뉴 창(860x630)은 화면 높이 0.55 자리에 놓여서, 높이만 재던 아래 맞춤으로는 폰 640x360 · 740x360 · 667x375 에서
	--   아래가 5~11px 화면 밖으로 나가고, 568x320 에서는 위가 Roblox 상단바 밑으로 들어갔다. 메뉴 창만: 원래 자리에서 상단바 + 8 / 아래 8 안에
	--   들어가면 예전 그대로 두고, 넘칠 때만 줄여서 상단바 아래 영역 가운데에 둔다. (k = 이 화면 좌표 1 이 실제 몇 px 인지의 역수)
	if k and (f.Name == "MenuPanel" or f.Name == "ShopPanel") then -- (12-05 4차: 상점 창도 같은 규칙. 568x320 위끝 상단바 겹침, 640x360 · 740x360 아래 2px)
		local tl, br = game:GetService("GuiService"):GetGuiInset()
		local topV, botV, pad = tl.Y * k, br.Y * k, 8 * k
		local rec = saved[f]
		local orig = rec and rec.Position and rec.Position[1] or f.Position
		local w, h = f.Size.X.Offset, f.Size.Y.Offset
		local cy = orig.Y.Scale * vh + orig.Y.Offset
		if cy - h / 2 >= topV + pad and cy + h / 2 <= vh - botV - pad and w <= vw - 12 then
			if own then own.Scale = 1 end
			if f.Position ~= orig then f.Position = orig end
			return
		end
		if not own then
			own = make("UIScale", { Name = "FitScale" }, f)
			table.insert(fitScales, own)
		end
		own.Scale = math.min(1, (vh - topV - botV - 2 * pad) / h, (vw - 12) / w)
		set(f, "Position", UDim2.new(0.5, 0, 0.5, (topV - botV) / 2))
		return
	end
	if not own and f:FindFirstChildOfClass("UIScale") then return end -- 스스로 크기를 쓰는 창(튜토리얼 안내 등)은 건드리지 않는다
	local m = math.min(1, (vh - 12) / f.Size.Y.Offset, (vw - 12) / f.Size.X.Offset)
	if m >= 1 and not own then return end
	if not own then
		own = make("UIScale", { Name = "FitScale" }, f)
		table.insert(fitScales, own)
	end
	own.Scale = m
	if m < 1 then set(f, "Position", UDim2.new(0.5, 0, 0.5, 0)) end
end

local function scanModals(vw, vh, realW, realH)
	for _, g in ipairs(playerGui:GetChildren()) do
		-- 목록에 없는 화면(도감 / 확률표 / 운영자 창 ...)도 자동으로 맞춘다: 화면 전체에 UIScale 이 이미 있으면(스스로 맞추는 화면) 건드리지 않는다
		if g:IsA("ScreenGui") and (THEIRS[g.Name] or OWN[g.Name] or (g.Name ~= "TouchGui" and not g:FindFirstChildOfClass("UIScale"))) then
			-- (12-05) 화면 전체 배율(UIScale)이 없는 화면은 실제 픽셀로 맞춘다. 예전엔 모든 화면을 "실제 / 0.55" 가상 크기로 재서
			--   배율이 없는 창(높이 300~650)은 360 높이 폰에서 줄어들지 않고 위아래가 화면 밖으로 나갔다
			local gs = g:FindFirstChildOfClass("UIScale")
			local vw, vh = vw, vh
			if not gs and realW then vw, vh = realW, realH end
			local k = realH and realH > 0 and vh / realH or nil -- (메뉴 창 맞춤용: 실제 1px 이 이 화면 좌표로 얼마인지. 작은 화면 배치(realH 없음)에서는 쓰지 않는다)
			for _, child in ipairs(g:GetChildren()) do
				if isModal(child) then
					fitModal(child, vw, vh, k)
				elseif child.Name == "LobbyFrame" or child.Name == "DungeonFrame" then
					for _, inner in ipairs(child:GetChildren()) do
						if isModal(inner) then fitModal(inner, vw, vh) end
					end
				end
			end
		end
	end
end

------------------------------------------------------------
-- 큰 창(메뉴 / 상점 / 도감 ...)이 열려 있는 동안은 창 뒤에 깔린 HUD 카드와 미션 글씨를 숨긴다 (작은 화면에서 창과 겹치지 않게)
------------------------------------------------------------
local MODAL_SKIP = { GoalHUD = true, TutorialHUD = true, RiftHUD = true, EvolveFx = true, WelcomeGui = true, MobileUi = true, TouchGui = true, HudGui = true }
local COVERED = { "HudGui", "GoalHUD" } -- 창이 열리면 숨기는 화면
local hiddenByModal = {}

local function anyModalOpen()
	for _, g in ipairs(playerGui:GetChildren()) do
		if g:IsA("ScreenGui") and (g.Enabled or hiddenByModal[g]) and not MODAL_SKIP[g.Name] then
			for _, child in ipairs(g:GetChildren()) do
				if isModal(child) and child.Visible then return true end
				if child.Name == "LobbyFrame" or child.Name == "DungeonFrame" then
					for _, inner in ipairs(child:GetChildren()) do
						if isModal(inner) and inner.Visible then return true end
					end
				end
			end
		end
	end
	return false
end

-- 큰 창(메뉴 / 상점 / 도감 ...)이 열려 있는 동안: 폰은 카드 + 미션을 숨기고, 큰 화면은 창 뒤에 깔려 겹쳐 보이는 미션 카드 / DPS 미터를 숨긴다 (창을 닫으면 돌아온다)
local COVERED_DESKTOP = { "GoalHUD", "TutorialHUD", "DpsPanelGui", "HudGui" } -- (왼쪽 위 카드 / 스탯 버튼이 큰 창의 왼쪽 가장자리와 겹쳐서 창이 열려 있는 동안만 숨긴다)
local COVER_BUTTONS = { "LevelStatGui", "AugGui" } -- (창이 이 화면 안에 같이 들어 있어서 화면째 숨길 수 없다: 떠 있는 버튼(스탯 T / 세트 Y)만 숨긴다)
local hiddenButtons = {}
local function updateModalCover(compact)
	local open = anyModalOpen()
	for _, name in ipairs(COVER_BUTTONS) do
		local g = playerGui:FindFirstChild(name)
		if g then
			for _, child in ipairs(g:GetChildren()) do
				if child:IsA("TextButton") then
					if open and not compact and child.Visible then
						child.Visible = false
						hiddenButtons[child] = true
					elseif (not open or compact) and hiddenButtons[child] then
						child.Visible = true
						hiddenButtons[child] = nil
					end
				end
			end
		end
	end
	local active = compact and COVERED or COVERED_DESKTOP
	local seen = {}
	for _, list in ipairs({ COVERED, COVERED_DESKTOP }) do
		for _, name in ipairs(list) do
			if not seen[name] then
				seen[name] = true
				local g = playerGui:FindFirstChild(name)
				if g then
					if open and table.find(active, name) then
						if g.Enabled then
							g.Enabled = false
							hiddenByModal[g] = true
						end
					elseif hiddenByModal[g] then
						g.Enabled = true
						hiddenByModal[g] = nil
					end
				end
			end
		end
	end
end

------------------------------------------------------------
-- UIScale 맞추기
------------------------------------------------------------
local function applyScales(viewport)
	local mul = uiMul()
	if player:GetAttribute("UiMul") ~= mul then player:SetAttribute("UiMul", mul) end -- 각 화면 스크립트의 fit() 이 읽는 값
	for _, g in ipairs(playerGui:GetChildren()) do
		if g:IsA("ScreenGui") then
			if THEIRS[g.Name] then
				local sc = g:FindFirstChildOfClass("UIScale")
				if sc then
					if not driven[sc] then
						driven[sc] = true
						sc:GetPropertyChangedSignal("Scale"):Connect(function()
							if st.compact and sc.Scale ~= st.s then sc.Scale = st.s end -- 각 스크립트의 fit() 이 덮어써도 바로 되돌린다
						end)
					end
					local want = st.compact and st.s or desktopScale(viewport)
					if sc.Scale ~= want then sc.Scale = want end
				end
			elseif OWN[g.Name] then
				local sc = g:FindFirstChild("MobileScale") or make("UIScale", { Name = "MobileScale" }, g)
				local want = st.compact and st.s or math.clamp(math.min(viewport.X / 1100, viewport.Y / 720), PHONE_PC and 0.55 or 1, math.max(1, mul))
				if sc.Scale ~= want then sc.Scale = want end
			elseif GROW[g.Name] then
				local sc = g:FindFirstChild("MobileScale") or make("UIScale", { Name = "MobileScale" }, g)
				local want = st.compact and 1 or math.clamp(math.min(viewport.X / 1100, viewport.Y / 720), PHONE_PC and 0.55 or 1, math.max(1, mul))
				if sc.Scale ~= want then sc.Scale = want end
			end
		end
	end
end

local function guardHidden(obj)
	if not obj or guarded[obj] then return end
	guarded[obj] = true
	obj:GetPropertyChangedSignal("Visible"):Connect(function()
		if (st.compact or PHONE_PC) and obj.Visible then obj.Visible = false end
	end)
end

------------------------------------------------------------
-- 배치 (가상 좌표 = 실제 픽셀 / s)
------------------------------------------------------------
function layoutCompact(viewport)
	local s = st.s
	local vw, vh = viewport.X / s, viewport.Y / s
	local zone = THUMB / s
	local narrow = viewport.Y > viewport.X
	local raised = vw - 2 * zone < 300         -- 스킬 줄이 양쪽 엄지 영역 사이에 안 들어가면 위로 올린다
	local topY = math.ceil(52 / s)            -- Roblox 왼쪽 위 아이콘(실제 약 48px) 아래
	local btnY = topY + 118
	local missionY = narrow and (btnY + 40) or 8
	-- 가로 화면이고 폭이 충분하면 스킬 바 + 자동 공격 버튼을 "오른쪽 아래, 점프 버튼 영역 바로 왼쪽"으로 옮긴다 (모바일 게임처럼 스킬은 오른손 쪽)
	local dockRight = (not narrow) and (vw - zone - 14 - (272 + 8 + 64) - 24) > 0 -- (점프 버튼을 없앴으므로 오른쪽 끝(5시 방향)까지 붙인다)
	local barBottom = raised and (math.ceil(zone) + 10) or 14
	local barTop = barBottom + 64
	if dockRight then
		barBottom = 22
		barTop = 6 -- 아래 가운데가 비므로 토스트 / 안내 카드가 거의 바닥까지 내려온다
	end

	-- 다른 스크립트가 읽는 값
	playerGui:SetAttribute("UiS", s)
	playerGui:SetAttribute("UiNarrow", narrow)
	playerGui:SetAttribute("UiMissionY", missionY)
	playerGui:SetAttribute("UiToastX", math.floor(vw / 2 - 160))
	playerGui:SetAttribute("UiToastY", -(barTop + 8))
	playerGui:SetAttribute("UiToastYUp", -(barTop + 8 + 104 + 8))
	playerGui:SetAttribute("UiPromptY", -(barTop + 8))
	playerGui:SetAttribute("UiCompact", true)

	local hud = playerGui:FindFirstChild("HUD")
	local hudGui = playerGui:FindFirstChild("HudGui")
	local statGui = playerGui:FindFirstChild("LevelStatGui")
	local riftGui = playerGui:FindFirstChild("RiftHUD")

	-- 왼쪽 위: 카드 (무기 / 위치 줄은 접는다) + 버튼 줄
	local card = find(hudGui, "HudCard")
	set(card, "Position", UDim2.new(0, 12, 0, topY))
	set(card, "Size", UDim2.new(0, 244, 0, 116))
	set(find(hudGui, "HudWeaponRow"), "Visible", false)
	set(find(hudGui, "HudZoneRow"), "Visible", false)
	set(find(hudGui, "HudSep"), "Visible", false)
	set(find(hud, "MenuButton"), "Position", UDim2.new(0, 12, 0, btnY))
	set(find(hud, "HelpButton"), "Position", UDim2.new(0, 94, 0, btnY))
	if statGui then
		for _, child in ipairs(statGui:GetChildren()) do
			if child:IsA("TextButton") then set(child, "Position", UDim2.new(0, 176, 0, btnY)) end
		end
	end

	-- 세트 효과 버튼: 왼쪽 메뉴 버튼 줄(MenuDockClient)에 있다 (창 위에 따로 떠 있던 SetsPill 은 11-25 A-3 에서 지웠다)

	-- 오른쪽 위: 접이식 패널 + 레이더
	local lobbyFrame, dungeonFrame = find(hud, "LobbyFrame"), find(hud, "DungeonFrame")
	local partyPanel, rankMini, statPanel = find(hud, "PartyPanel"), find(hud, "RankMini"), find(hud, "StatPanel")
	local lobbyOn = lobbyFrame ~= nil and lobbyFrame.Visible
	local dungeonOn = dungeonFrame ~= nil and dungeonFrame.Visible
	if (open == "party" or open == "rank") and not lobbyOn then open = nil end
	if open == "stat" and not dungeonOn then open = nil end

	ensureUi()
	ui.Enabled = true
	scaleObj.Scale = s
	pillRank.Position = UDim2.new(1, -(12 + 116 + 6), 0, PILL_Y)
	pillParty.Position = UDim2.new(1, -12, 0, PILL_Y)
	pillStat.Position = UDim2.new(1, -12, 0, PILL_Y)
	pillRank.Visible, pillParty.Visible, pillStat.Visible = lobbyOn, lobbyOn, dungeonOn
	pillShop.Size = UDim2.new(0, 96, 0, 40)
	pillShop.Position = UDim2.new(1, -(12 + 116 + 6 + 92 + 6), 0, PILL_Y) -- 랭킹 버튼 왼쪽 (위 줄)
	pillShop.Visible = lobbyOn and player:GetAttribute("UnlockShop") == true -- (11-29) 상점은 뽑기 미션(4번째)이 시작되는 순간부터 (메뉴 버튼 줄과 같은 규칙: TutorialService 가 UnlockShop 을 켠다)
	zoomIn.Visible, zoomOut.Visible = true, true
	-- (12-03) 파티 버튼 글자: 파티 창 제목을 이름으로 찾고, 아직 글자가 안 들어간 기본값("Label")이면 "Party" 로.
	--   예전엔 첫 번째 TextLabel 을 그대로 썼는데, 파티 정보가 한 번도 안 오면(혼자 놀 때) 그 칸이 기본값 "Label" 이라
	--   폰에서 "👥 Label" 이 보이고 [번역 누락] 줄까지 찍혔다.
	local partyTitle = partyPanel and (partyPanel:FindFirstChild("PartyTitle") or partyPanel:FindFirstChildOfClass("TextLabel"))
	local partyName = partyTitle and partyTitle.Text or ""
	if partyName == "" or partyName == "Label" then partyName = "Party" end
	pillParty.Text = "👥 " .. partyName
	local function tint(button, on)
		button.BackgroundColor3 = on and Color3.fromRGB(62, 96, 196) or Color3.fromRGB(34, 40, 70)
	end
	tint(pillRank, open == "rank")
	tint(pillParty, open == "party")
	tint(pillStat, open == "stat")

	if partyPanel then
		set(partyPanel, "Position", UDim2.new(1, -12, 0, PANEL_Y))
		partyPanel.Visible = open == "party"
	end
	if rankMini then
		set(rankMini, "Position", UDim2.new(1, -12, 0, PANEL_Y))
		rankMini.Visible = open == "rank"
	end
	if statPanel then
		set(statPanel, "AnchorPoint", Vector2.new(1, 0))
		set(statPanel, "Position", UDim2.new(1, -12, 0, PANEL_Y))
		statPanel.Visible = open == "stat"
	end

	local radar = find(hud, "RadarFrame")
	if radar then
		set(radar, "AnchorPoint", Vector2.new(1, 0))
		set(radar, "Position", UDim2.new(1, -12, 0, open and -600 or PANEL_Y)) -- 패널이 펼쳐져 있는 동안은 레이더를 치운다
		local rs = radar:FindFirstChild("MobileRadarScale") or make("UIScale", { Name = "MobileRadarScale" }, radar)
		rs.Scale = 0.66
	end

	-- 아래 가운데: 스킬 바 + 자동 공격 버튼 (양쪽 엄지 영역 밖)
	local bar, auto = find(hud, "SkillBar"), find(hud, "AutoButton")
	if bar and auto then
		local barW, autoW, gap = bar.Size.X.Offset, 64, 8
		local total = barW + gap + autoW
		if dockRight then
			local edge = 14 -- 오른쪽 끝에서 살짝 띄운다
			set(bar, "AnchorPoint", Vector2.new(1, 1))
			set(bar, "Position", UDim2.new(1, -edge, 1, -barBottom))
			set(auto, "AnchorPoint", Vector2.new(1, 1))
			set(auto, "Position", UDim2.new(1, -(edge + barW + gap), 1, -barBottom))
		else
			set(bar, "AnchorPoint", Vector2.new(0.5, 1))
			set(bar, "Position", UDim2.new(0.5, -total / 2 + barW / 2, 1, -barBottom))
			set(auto, "AnchorPoint", Vector2.new(0, 1))
			set(auto, "Position", UDim2.new(0.5, -total / 2 + barW + gap, 1, -barBottom))
		end
		set(auto, "Size", UDim2.new(0, autoW, 0, 54))
		for _, child in ipairs(auto:GetChildren()) do
			if child:IsA("Frame") then
				set(child, "Position", UDim2.new(0.5, -17, 0.5, -17))
			elseif child:IsA("TextLabel") then
				set(child, "Visible", false) -- 켜짐 / 꺼짐은 테두리 색(초록)으로 이미 보인다
			end
		end
	end

	-- 키 안내 줄은 터치 화면에서 필요 없다
	local hint = find(hud, "ControlsHint")
	if hint then
		guardHidden(hint)
		if hint.Visible then hint.Visible = false end
	end

	-- 토스트: 아래 가운데 (스킬 바 위)
	set(find(hud, "ToastLabel"), "Size", UDim2.new(0, 300, 0, 0)) -- (높이는 글 길이만큼: PlayerClient 가 AutomaticSize Y)

	-- 던전 위쪽 가운데: 배너 / 막대 (왼쪽 카드와 오른쪽 버튼 사이)
	local bw = narrow and math.min(360, vw - 24) or 360
	local by = missionY
	set(find(hud, "WaveBanner"), "Size", UDim2.new(0, bw, 0, 96))
	set(find(hud, "WaveBanner"), "Position", UDim2.new(0.5, 0, 0, by))
	set(find(hud, "BonusBar"), "Size", UDim2.new(0, bw, 0, 22))
	set(find(hud, "BonusBar"), "Position", UDim2.new(0.5, 0, 0, by + 100))
	set(find(hud, "LimitBar"), "Size", UDim2.new(0, bw, 0, 22))
	set(find(hud, "LimitBar"), "Position", UDim2.new(0.5, 0, 0, by + 126))
	set(find(hud, "BossBar"), "Size", UDim2.new(0, bw, 0, 26))
	set(find(hud, "BossBar"), "Position", UDim2.new(0.5, 0, 0, by + 102))
	set(find(riftGui, "RiftScore"), "Position", UDim2.new(0.5, 0, 0, by + 156))

	scanModals(vw, vh)
end

local function layoutDesktop()
	for _, key in ipairs({ "UiS", "UiNarrow", "UiMissionY", "UiToastX", "UiToastY", "UiToastYUp", "UiPromptY" }) do
		playerGui:SetAttribute(key, nil)
	end
	playerGui:SetAttribute("UiCompact", false)
	restoreAll()
	for _, sc in ipairs(fitScales) do
		if sc.Parent then sc:Destroy() end
	end
	fitScales = {}
	local hud = playerGui:FindFirstChild("HUD")
	local radar = find(hud, "RadarFrame")
	local rs = radar and radar:FindFirstChild("MobileRadarScale")
	if rs then rs:Destroy() end
	-- 접어 두었던 패널은 원래대로 항상 보이게
	for _, name in ipairs({ "PartyPanel", "RankMini", "StatPanel" }) do
		local obj = find(hud, name)
		if obj then obj.Visible = true end
	end
	local hint = find(hud, "ControlsHint")
	if hint then hint.Visible = (player:GetAttribute("Zone") or "Lobby") == "Lobby" end
	if ui and ui.Parent then ui.Enabled = false end
	open = nil
end

------------------------------------------------------------
-- 첫 화면 정리 (데스크톱 포함): 처음 6초는 HUD 카드 + 미션만, 나머지는 서서히 / 필요할 때만
--  - 마을 월드 글자(간판 / NPC 이름 등)는 처음 6초 숨겼다가 가까운 것부터 켠다
--  - 내 머리 위 이름표(Nameplate)는 내 화면에서만 숨긴다 (다른 사람 것은 그대로)
--  - 키 안내 줄은 intro 가 끝나면 나타났다가 12초 뒤 사라진다 (H 를 누르면 8초 다시 보인다)
--  - 파티 패널: 파티가 없으면 작은 "파티" 버튼 하나 (누르면 펼침) / 랭킹: 3줄, 내용 높이만큼
------------------------------------------------------------
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local calm = { t0 = nil, hidden = {}, wave2 = false, rehid = false, hintState = nil, hintInit = false, hintReq = nil, hintOff = 0, hintStroke = 0.5 }
local scriptStart = os.clock()
local INTRO = 6

local function introOver()
	return calm.t0 == false or (calm.t0 ~= nil and os.clock() - calm.t0 >= INTRO)
end

local function hideWorldLabels(root)
	for _, name in ipairs({ "Lobby", "LobbyDecor", "Dummies", "Npcs" }) do
		local folder = workspace:FindFirstChild(name)
		if folder then
			for _, d in ipairs(folder:GetDescendants()) do
				if d:IsA("BillboardGui") and d.Enabled and d.Name ~= "SealGui" and d.Parent and d.Parent.Name ~= "FieldGateSign" then
					local p = d.Parent
					local dist = p:IsA("BasePart") and (p.Position - root.Position).Magnitude or 0
					calm.hidden[d] = dist
					d.Enabled = false
				end
			end
		end
	end
end

local function revealWorldLabels(near)
	for d, dist in pairs(calm.hidden) do
		if (dist < 70) == near then
			if d.Parent then d.Enabled = true end
			calm.hidden[d] = nil
		end
	end
end

local function calmTick(hud)
	local now = os.clock()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	-- 내 이름표 숨김
	local head = character and character:FindFirstChild("Head")
	local nameplate = head and head:FindFirstChild("Nameplate")
	if nameplate and nameplate.Enabled then nameplate.Enabled = false end
	-- intro 시작
	if calm.t0 == nil then
		if root and player:GetAttribute("DataReady") then
			if player:GetAttribute("Zone") == "Lobby" then
				calm.t0 = now
				hideWorldLabels(root)
			else
				calm.t0 = false
			end
		elseif now - scriptStart > 25 then
			calm.t0 = false
		end
	elseif calm.t0 then
		if not calm.rehid and now - calm.t0 > 1.5 then
			calm.rehid = true
			if root then hideWorldLabels(root) end -- 늦게 생긴 글자도 함께
		end
		if not calm.near and now - calm.t0 >= INTRO then
			calm.near = true
			revealWorldLabels(true)
		end
		if not calm.far and now - calm.t0 >= INTRO + 2 then
			calm.far = true
			revealWorldLabels(false)
		end
	end
	-- 키 안내 줄
	local hint = find(hud, "ControlsHint")
	if hint then
		if not calm.hintState then
			calm.hintState = "hidden"
			calm.hintStroke = hint.TextStrokeTransparency
			hint.TextTransparency = 1
			hint.TextStrokeTransparency = 1
		end
		if introOver() and not calm.hintInit then
			calm.hintInit = true
			calm.hintReq = now + 12
		end
		if calm.hintReq then
			calm.hintOff = calm.hintReq
			calm.hintReq = nil
			if calm.hintState == "hidden" then
				calm.hintState = "shown"
				TweenService:Create(hint, TweenInfo.new(0.8), { TextTransparency = 0, TextStrokeTransparency = calm.hintStroke }):Play()
			end
		elseif calm.hintState == "shown" and now > calm.hintOff then
			calm.hintState = "hidden"
			TweenService:Create(hint, TweenInfo.new(1.2), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.H then calm.hintReq = os.clock() + 8 end
end)

-- 큰 창(메뉴 / 장화 / 세트 효과 / 깊이 / 모달)이 떠 있는가 — 그동안 오른쪽 위 래킹 카드는 숨긴다.
-- (PlayerClient 는 0.25초마다 점검해서 숨기는데, 이 배치는 1초마다 다시 돌아 래킹 카드를 다시 켰다 -> 메뉴 옆에서 깜박이며 겹쳤다)
local function bigWindowOpen()
	if player:GetAttribute("ModalOpen") == true then return true end
	local hud = playerGui:FindFirstChild("HUD")
	for _, name in ipairs({ "MenuPanel", "EnhancePanel" }) do
		local panel = hud and hud:FindFirstChild(name)
		if panel and panel:IsA("GuiObject") and panel.Visible then return true end
	end
	for _, name in ipairs({ "DepthGui", "AugGui" }) do
		local holder = playerGui:FindFirstChild(name)
		if holder then
			for _, child in ipairs(holder:GetChildren()) do
				if child:IsA("Frame") and child.Visible and child.AbsoluteSize.X > 300 then return true end
			end
		end
	end
	return false
end

-- 데스크톱: 파티가 없으면 작은 버튼, 랭킹은 3줄짜리 작은 상자
function layoutCalm(viewport)
	local hud = playerGui:FindFirstChild("HUD")
	local partyPanel, rankMini = find(hud, "PartyPanel"), find(hud, "RankMini")
	local lobbyFrame = find(hud, "LobbyFrame")
	if not (partyPanel and rankMini) then return end
	local lobbyOn = lobbyFrame ~= nil and lobbyFrame.Visible and introOver()
	local hasParty = (player:GetAttribute("PartyId") or 0) ~= 0
	if hasParty or not lobbyOn then open = nil end
	if open == "rank" or open == "stat" then open = nil end
	ensureUi()
	local showPill = lobbyOn and not hasParty
	ui.Enabled = lobbyOn
	scaleObj.Scale = desktopScale(viewport)
	pillRank.Visible, pillStat.Visible = false, false
	zoomIn.Visible, zoomOut.Visible = false, false
	pillParty.Visible = showPill
	pillParty.Text = "👥 Party"
	pillParty.Position = UDim2.new(1, -16, 0, 16)
	pillParty.BackgroundColor3 = open == "party" and Color3.fromRGB(62, 96, 196) or Color3.fromRGB(34, 40, 70)

	local partyShown = lobbyOn and (hasParty or open == "party")
	local panelY = showPill and 62 or 16
	set(partyPanel, "Position", UDim2.new(1, -16, 0, panelY))
	partyPanel.Visible = partyShown

	-- 랭킹: 최대 3줄, 내용 높이만큼
	local body = calm.rankBody
	if not body or not body.Parent then
		body = nil
		for _, child in ipairs(rankMini:GetChildren()) do
			if child:IsA("TextLabel") and child.RichText then body = child end
		end
		calm.rankBody = body
		if body then
			local function trim()
				local lines = string.split(body.Text, "\n")
				if #lines > 3 then body.Text = table.concat(lines, "\n", 1, 3) end
			end
			body:GetPropertyChangedSignal("Text"):Connect(trim)
			trim()
		end
	end
	local rows = body and math.min(3, #string.split(body.Text, "\n")) or 3
	local rankY = partyShown and (panelY + partyPanel.Size.Y.Offset + 8) or panelY
	set(rankMini, "Size", UDim2.new(0, 220, 0, 36 + 16 * rows))
	set(rankMini, "Position", UDim2.new(1, -16, 0, rankY))
	rankMini.Visible = lobbyOn and not bigWindowOpen() -- (메뉴 등 큰 창이 떠 있으면 겹치지 않게 숨김: 창을 닫으면 다음 배치에 다시 나온다)

	-- 🎁 상점 버튼: 랭킹 카드 바로 아래 (DPS 패널과 겹칠 것 같으면 랭킹 카드 왼쪽)
	local rankH = 36 + 16 * rows
	local scale = scaleObj.Scale
	local dpsGui = playerGui:FindFirstChild("DpsPanelGui")
	local dps = dpsGui and dpsGui:FindFirstChild("DpsPanel")
	local shopY = rankY + rankH + 8
	local beside = dps ~= nil and dps.Visible and (shopY + 40 + 6) * scale > dps.AbsolutePosition.Y
	pillShop.Size = UDim2.new(0, beside and 96 or 130, 0, 40)
	pillShop.Position = beside and UDim2.new(1, -(16 + 220 + 8), 0, rankY) or UDim2.new(1, -16, 0, shopY)
	pillShop.Visible = false -- 왼쪽 메뉴 버튼 줄(MenuDockClient)에 상점 버튼이 있어서 중복이라 숨긴다
end


-- 폰(PC 배치): 오른손 엄지가 점프 버튼 주변에서 바로 누르도록, 스킬 4개 + 자동 공격(R)을 점프 버튼을 둘러싼 호(원 모양)로 놓는다 (모바일 게임처럼).
-- 점프 버튼의 실제 자리(TouchGui)를 읽어서 그 바깥쪽에 놓으므로 기기마다 점프 버튼 위치가 달라도 맞는다.
local slotHome = setmetatable({}, { __mode = "k" }) -- [칸] = 원래 X (Dash 0 / 1번 스킬 68 / 2번 136 / 3번 204 순서를 알기 위해)
local function layoutPhoneSkills(viewport)
	local hud = playerGui:FindFirstChild("HUD")
	local bar, auto = find(hud, "SkillBar"), find(hud, "AutoButton")
	if not (bar and auto) then return end
	local hudScale = hud:FindFirstChildOfClass("UIScale")
	local ds = hudScale and hudScale.Scale or desktopScale(viewport)
	if ds <= 0 then return end

	-- 점프 버튼 자리 (실제 픽셀). 없으면 오른쪽 아래 구석으로 짐작
	local touchGui = playerGui:FindFirstChild("TouchGui")
	local jump = touchGui and touchGui:FindFirstChild("JumpButton", true)
	local cx, cy, jr
	if jump and jump:IsA("GuiObject") and jump.AbsoluteSize.X > 10 then
		cx, cy, jr = jump.AbsolutePosition.X + jump.AbsoluteSize.X / 2, jump.AbsolutePosition.Y + jump.AbsoluteSize.Y / 2, jump.AbsoluteSize.X / 2
	else
		cx, cy, jr = viewport.X - 80, viewport.Y - 90, 40
	end

	-- 칸 목록: 스킬 바 안의 칸들을 원래 순서(Dash, 힐, 정령, 궁극기)대로 + 자동 공격
	local slots = {}
	local gauges = bar:FindFirstChild("AugChargeGauges") -- (세트 효과 게이지: 스킬 칸이 아니다. 칸으로 세면 호 배치가 한 칸씩 밀렸다)
	for _, child in ipairs(bar:GetChildren()) do
		if child:IsA("Frame") and child ~= gauges then
			if slotHome[child] == nil then slotHome[child] = child.Position.X.Offset end
			table.insert(slots, child)
		end
	end
	table.sort(slots, function(l, r) return slotHome[l] < slotHome[r] end)

	set(bar, "AnchorPoint", Vector2.new(0, 0))
	set(bar, "Position", UDim2.new(0, 0, 0, 0)) -- 칸들이 이 원점 기준으로 자기 자리를 가진다
	local origin = bar.AbsolutePosition
	set(auto, "AnchorPoint", Vector2.new(0, 0))
	set(auto, "Size", UDim2.new(0, 62, 0, 62))
	for _, child in ipairs(auto:GetChildren()) do
		if child:IsA("Frame") then
			set(child, "Position", UDim2.new(0.5, -17, 0.5, -17))
		elseif child:IsA("TextLabel") then
			set(child, "Visible", false) -- 켜짐 / 꺼짐은 테두리 색으로 이미 보인다
		end
	end

	-- (12-05) 작은 폰(ds 0.55)에서는 칸이 34px 라 손가락(권장 44px)에 작았다: 화면에 보이는 칸을 최소 40px 로 키운다 (칸마다 UIScale, 위치 계산은 키운 크기로)
	local slotPx = math.max(62 * ds, 40)
	local grow = slotPx / (62 * ds)
	local items = {}
	for _, slot in ipairs(slots) do table.insert(items, slot) end
	table.insert(items, auto)
	for _, item in ipairs(items) do
		local sc = item:FindFirstChild("PhoneSlotScale")
		if grow > 1.001 then
			sc = sc or Instance.new("UIScale")
			sc.Name = "PhoneSlotScale"
			if sc.Scale ~= grow then sc.Scale = grow end
			sc.Parent = item
		elseif sc then
			sc:Destroy()
		end
	end
	-- (12-04) 칸은 네모라서 원 기준 간격(slotPx + 8)으로는 45도 근처에서 모서리끼리 겹쳤고, 호가 점프 버튼 오른쪽(약 40도)까지 돌아
	--   마지막 칸(자동 공격)이 화면 오른쪽 끝에 밀려 점프 버튼과 겹쳤다 (640x360: 겹친 넓이 126px², 896x414: 194px²).
	--   호를 195도(왼쪽 아래) ~ 90도(바로 위)로 고정하고, 칸 대각선(√2) 기준 간격과 점프 버튼 네모 모서리를 피하는 반지름 중 큰 값을 쓴다.
	local ARC_START, ARC_END = 195, 90
	local step = (ARC_START - ARC_END) / math.max(1, #items - 1)
	local radius = math.max((slotPx * 1.4142 + 6) / (2 * math.sin(math.rad(step / 2))), (jr + slotPx / 2) * 1.4142 + 6)
	local angle = ARC_START -- 왼쪽 약간 아래에서 시작해 위쪽으로 (점프 버튼의 왼쪽 위를 감싼다)
	local firstPx, firstPy
	local arcTop = math.huge
	for _, item in ipairs(items) do
		local rad = math.rad(angle)
		local px = math.clamp(cx + radius * math.cos(rad), slotPx / 2 + 4, viewport.X - slotPx / 2 - 4)
		local py = math.clamp(cy - radius * math.sin(rad), slotPx / 2 + 4, viewport.Y - slotPx / 2 - 4)
		local pos = UDim2.new(0, (px - slotPx / 2 - origin.X) / ds, 0, (py - slotPx / 2 - origin.Y) / ds)
		if item == auto then set(item, "Position", pos) else set(item, "Position", pos) end
		if not firstPx then firstPx, firstPy = px, py end
		arcTop = math.min(arcTop, py - slotPx / 2)
		angle -= step
	end
	if playerGui:GetAttribute("UiArcTop") ~= math.floor(arcTop) then playerGui:SetAttribute("UiArcTop", math.floor(arcTop)) end -- (12-05) DPS 미터가 펼칠 때 이 위로 비켜 선다
	-- 세트 효과 게이지: 호의 맨 왼쪽 칸(대시) 바로 왼쪽에 한 줄로. 화면 왼쪽 밖으로 나가지 않게 자른다
	if gauges and firstPx then
		local gw = gauges.AbsoluteSize.X > 0 and gauges.AbsoluteSize.X or 132 * ds
		local gh = 44 * ds
		local left = math.max(4, firstPx - slotPx / 2 - 8 - gw)
		local top = math.clamp(firstPy - gh / 2, 4, viewport.Y - gh - 4)
		set(gauges, "AnchorPoint", Vector2.new(0, 0))
		set(gauges, "Position", UDim2.new(0, (left - origin.X) / ds, 0, (top - origin.Y) / ds))
	end

	-- 터치 화면에서 필요 없는 키 안내 줄은 숨긴다
	local hint = find(hud, "ControlsHint")
	if hint then
		guardHidden(hint)
		if hint.Visible then hint.Visible = false end
	end

	-- 왼쪽 위 카드: Roblox 기본 아이콘 줄(약 52px) 아래로 내린다 (아이콘이 레벨 배지를 가리지 않게). 메뉴 ☰ 버튼도 같은 만큼 내려간다 (MenuDockClient)
	local card = find(playerGui:FindFirstChild("HudGui"), "HudCard")
	if card then set(card, "Position", UDim2.new(0, 16, 0, math.max(60, math.ceil(54 / ds)))) end
end

local introGuardStart = nil
local function introBusy()
	-- 오프닝/로딩 화면(IntroClient)이 화면을 들고 있는 동안은 배치를 쉬어 둔다: 로딩 화면이 깨지지 않게.
	-- (안전장치) 오류로 IntroPlaying 이 60초 넘게 붙잡혀 있으면 평소처럼 배치한다 (폰에서 배치가 영원히 안 되는 일 방지)
	if player:GetAttribute("IntroPlaying") ~= true then
		introGuardStart = nil
		return false
	end
	introGuardStart = introGuardStart or os.clock()
	return os.clock() - introGuardStart < 60
end

local lastRefresh = 0
local update0
local function update()
	local t0 = os.clock()
	update0()
	local ms = (os.clock() - t0) * 1000 -- (창 열 때 끊김 측정: 창이 열리고 닫힐 때마다 도는 화면 배치. Studio 에서 30ms 넘을 때만)
	if ms > 30 and game:GetService("RunService"):IsStudio() then print(string.format("[창 측정] 화면 배치(MobileLayout) %.0fms", ms)) end
end
function update0()
	if introBusy() then return end -- 오프닝(로딩 화면)이 화면을 잡고 있는 동안에는 아무것도 건드리지 않는다: 끝나면 아래 IntroPlaying 감시가 한 번에 맞춘다
	lastRefresh = os.clock()
	local camera = workspace.CurrentCamera
	if not camera then return end
	local viewport = camera.ViewportSize
	if viewport.X < 1 or viewport.Y < 1 then return end
	local compact = (viewport.Y < 560 or viewport.X < 900) and not PHONE_PC -- 폰도 PC 배치로 (Config.PhonePcStyle)
	if compact then
		st.s = math.clamp(math.min(viewport.Y / 560, viewport.X / 820), MIN_SCALE, 1)
	end
	local was = st.compact
	if compact and not was then restoreAll() end -- 데스크톱 정리에서 바꾼 크기 / 위치를 되돌린 뒤 작은 화면 배치를 적용
	st.compact = compact
	applyScales(viewport)
	calmTick(playerGui:FindFirstChild("HUD"))
	updateModalCover(compact)
	if compact then
		layoutCompact(viewport)
		-- 점프 버튼은 없앤다 (예전에는 이 일만 하는 1초 루프가 따로 돌았다 → 여기로 합쳤다: 배치할 때 같이 확인)
		local touchGui = playerGui:FindFirstChild("TouchGui")
		local jump = touchGui and touchGui:FindFirstChild("JumpButton", true)
		if jump then
			guardHidden(jump)
			if jump.Visible then jump.Visible = false end
		end
	else
		if was then layoutDesktop() end
		layoutCalm(viewport)
		if PHONE_PC then -- 폰: 큰 창이 화면 밖으로 나가지 않게 맞추고, 스킬은 점프 버튼 주변으로
			local hudScale = playerGui:FindFirstChild("HUD") and playerGui.HUD:FindFirstChildOfClass("UIScale")
			local ds = hudScale and hudScale.Scale or desktopScale(viewport)
			scanModals(viewport.X / ds, viewport.Y / ds, viewport.X, viewport.Y)
			layoutPhoneSkills(viewport)
		end
	end
end

local refreshAt = nil
local REFRESH_GAP = 0.25 -- 이벤트가 쌓여도 다시 배치하는 최소 간격 (예전 0.3초 폴링보다 자주 돌지 않게)
local function refresh() -- (P-4) 이벤트가 오면 잠깐 모아서 한 번만 다시 배치한다 (같은 순간에 여러 신호가 와도 배치는 1회)
	if refreshAt then return end
	local now = os.clock()
	refreshAt = math.max(now + 0.08, lastRefresh + REFRESH_GAP)
	task.delay(math.max(0, refreshAt - now), function()
		refreshAt = nil
		update()
	end)
end

local function hookLayoutObject(obj) -- 창/패널이 열리고 닫힐 때 (Visible) 바로 따라간다
	if not obj or watched[obj] then return end
	watched[obj] = true
	obj:GetPropertyChangedSignal("Visible"):Connect(refresh)
end

local function watchGui(gui) -- 화면(ScreenGui)이 켜지고 꺼질 때 + 그 안에 창이 새로 생길 때
	if not gui or not gui:IsA("ScreenGui") or watchedGuis[gui] then return end
	watchedGuis[gui] = true
	gui:GetPropertyChangedSignal("Enabled"):Connect(refresh)
	for _, child in ipairs(gui:GetChildren()) do
		if child:IsA("GuiObject") then hookLayoutObject(child) end
	end
	gui.ChildAdded:Connect(function(child)
		if child:IsA("GuiObject") then hookLayoutObject(child) end -- (새로 생긴 창은 Visible 이 켜질 때 잡힌다)
	end)
end

local function hook()
	local camera = workspace.CurrentCamera
	if camera then camera:GetPropertyChangedSignal("ViewportSize"):Connect(update) end
end
hook()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	hook()
	update()
end)
for _, gui in ipairs(playerGui:GetChildren()) do watchGui(gui) end
playerGui.ChildAdded:Connect(function(child)
	watchGui(child)
	refresh()
end)

-- 오프닝이 끝난 순간: 로딩 화면이 사라지고 HUD 들이 한 번에 켜진다. 그 직후에 바로 한 번, 그리고 늦게 켜지는
-- 창 / 위젯까지 잡도록 몇 번 더 맞춘다 (예전에는 0.3초 루프가 이 역할을 했다)
player:GetAttributeChangedSignal("IntroPlaying"):Connect(function()
	if introBusy() then return end
	update()
	task.delay(0.35, update)
	task.delay(1.2, update)
end)

update()
-- 다른 스크립트가 늦게 만든 위젯 / 다시 열린 패널도 따라가도록 가볍게 계속 맞춘다 (모두 값이 같으면 아무 일도 안 한다).
-- (P-4) 예전에는 0.3초마다 전체 재배치였다 → 이벤트로 처리하고, 놓친 것을 줍는 폴링은 1초로 늘렸다
task.spawn(function()
	while true do
		task.wait(1)
		if os.clock() - lastRefresh >= 0.9 then update() end -- 이벤트로 방금 맞췄으면 건너뛴다
	end
end)
-- 점프 버튼은 없애고(스킬 바를 5시 방향까지 옮겼다), 화면을 빠르게 두 번 터치하면 점프한다 (공중에서는 2단 점프). 실제 점프는 PlayerClient 가 "TapJump" 신호를 받아 처리한다.
local lastTapAt, lastTapPos = 0, Vector2.zero
UserInputService.TouchTap:Connect(function(positions, processed)
	if processed or not st.compact then return end
	local pos = positions[1]
	if not pos then return end
	local now = os.clock()
	if now - lastTapAt < 0.35 and (pos - lastTapPos).Magnitude < 90 then
		lastTapAt = 0
		player:SetAttribute("TapJump", (player:GetAttribute("TapJump") or 0) + 1)
	else
		lastTapAt, lastTapPos = now, pos
	end
end)
