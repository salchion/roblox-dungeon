-- FirstMinutesClient (StarterPlayer > StarterPlayerScripts 안의 LocalScript, 이름: FirstMinutesClient)
-- 🕒 첫 15분 "화면 쪽" 타임라인을 출력 창에 찍는다 (서버 FunnelLog 의 "[첫 10분]" 줄과 같이 보면 어디서 헤맸는지 보인다)
--   [첫 10분 · 화면] 1:23 · 인트로 끝 / 처음 움직임 / 가만히 7초 / 창 열림 · 닫힘(몇 초) / 받은 알림
--   게임에는 아무 영향이 없다 (읽기만 한다). 15분이 지나면 멈춘다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then return end -- (Studio 테스트용: 게시된 게임에서는 아무것도 안 한다)

local player = Players.LocalPlayer
local START = os.clock()
local LIMIT = 15 * 60

local function stamp(text)
	local t = os.clock() - START
	if t > LIMIT then return end
	print(string.format("[첫 10분 · 화면] %d:%02d · %s · %s", math.floor(t / 60), math.floor(t % 60), text, tostring(player:GetAttribute("Zone") or "?")))
end

stamp("접속 (클라이언트 시작)")

-- 인트로
local introSeen = false
local function introCheck()
	if player:GetAttribute("IntroPlaying") then
		if not introSeen then introSeen = true stamp("인트로 시작") end
	elseif introSeen then
		introSeen = false
		stamp("인트로 끝")
	end
end
player:GetAttributeChangedSignal("IntroPlaying"):Connect(introCheck)
introCheck()

-- 받은 알림 (토스트): 무엇을 보고 있었는지
task.spawn(function()
	local ok, Remotes = pcall(function() return require(ReplicatedStorage:WaitForChild("Remotes", 20)) end)
	if ok and Remotes and Remotes.Notify then
		Remotes.Notify.OnClientEvent:Connect(function(text)
			if type(text) == "string" then stamp("알림: " .. string.sub(string.gsub(text, "\n", " / "), 1, 90)) end
		end)
	end
end)

local okAim, aim = pcall(function() return require(script.Parent:WaitForChild("AimShare", 10)) end)
if not okAim then aim = nil end
-- 움직임 / 가만히 서 있기 (창이 열려 있거나 인트로 중이면 세지 않는다)
task.spawn(function()
	local moved, stillSince = false, nil
	while os.clock() - START < LIMIT do
		task.wait(0.5)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if player:GetAttribute("IntroPlaying") then stillSince = nil end -- (인트로 동안 서 있던 시간은 "가만히" 로 세지 않는다: 첫 기록에 27초로 잘못 찍혔다)
		if humanoid and not player:GetAttribute("IntroPlaying") then
			local moving = humanoid.MoveDirection.Magnitude > 0.1
			local busy = player:GetAttribute("ModalOpen") == true
			if aim and aim.At and os.clock() - aim.At < 1.5 then busy = true end -- (제자리에서 쏘는 중 = 헤매는 게 아니다: 자동 공격으로 서서 싸운 시간이 "가만히 63초" 로 찍혔다)
			if moving then
				if not moved then moved = true stamp("처음 움직임") end
				if stillSince then
					local stood = os.clock() - stillSince
					if stood >= 5 then stamp(string.format("가만히 %d초 서 있다가 움직임", math.floor(stood))) end
					stillSince = nil
				end
			elseif not busy then
				stillSince = stillSince or os.clock()
			else
				stillSince = nil
			end
		end
	end
end)

-- 큰 창 열림 / 닫힘 (300x200 이상): 어떤 창을 몇 초 보고 있었는지
local openedAt = {}
local function watchWindow(obj)
	if not obj:IsA("GuiObject") then return end
	local function check()
		local big = obj.Visible and obj.AbsoluteSize.X >= 300 and obj.AbsoluteSize.Y >= 200
		local gui = obj:FindFirstAncestorWhichIsA("ScreenGui")
		local name = (gui and gui.Name or "?") .. "/" .. obj.Name
		if big and not openedAt[obj] then
			openedAt[obj] = os.clock()
			stamp("창 열림: " .. name)
		elseif not obj.Visible and openedAt[obj] then
			stamp(string.format("창 닫힘: %s (%d초)", name, math.floor(os.clock() - openedAt[obj])))
			openedAt[obj] = nil
		end
	end
	obj:GetPropertyChangedSignal("Visible"):Connect(check)
end
task.spawn(function()
	local playerGui = player:WaitForChild("PlayerGui")
	task.wait(3) -- (화면들이 만들어진 뒤)
	local function hook(gui)
		if not gui:IsA("ScreenGui") then return end
		for _, child in ipairs(gui:GetChildren()) do watchWindow(child) end
		gui.ChildAdded:Connect(watchWindow)
	end
	for _, gui in ipairs(playerGui:GetChildren()) do hook(gui) end
	playerGui.ChildAdded:Connect(hook)
end)

-- 끝: 15분 요약 한 줄
task.delay(LIMIT, function()
	stamp("15분 기록 끝 (서버 [첫 10분] 줄과 같이 보내 주세요)")
end)
