-- CharacterMotionClient (StarterPlayer > StarterPlayerScripts 안의 LocalScript, 이름: CharacterMotionClient)
-- 내 캐릭터의 몸놀림: 달리는 방향으로 기울고, 맞힐 때 반동으로 살짝 젖혀지고, 대시 때 숙이고, 착지하면 낮아졌다 올라온다.
-- 허리 관절(Waist, R6 는 RootJoint)의 Transform 에 작은 회전만 준다 (C0 는 읽기 전용이라 쓰면 오류가 났다) (애니메이션 / 부품은 건드리지 않아서 부담이 없다).
-- (12-01) 새 R15 아바타(Avatar Joint Upgrade)는 Waist 가 Motor6D 가 아니라 AnimationConstraint 다. 둘 다 지원한다:
--   * Motor6D            : 지금까지처럼 RenderStepped 에서 Transform 을 "덮어쓴다" (체감 그대로)
--   * AnimationConstraint: PreSimulation 에서 Animator 가 쓴 Transform 위에 "곱해서 얹는다" (엔진 권장 방식)
--     - Animator 가 매 프레임(PreAnimation~PreSimulation) Transform 을 다시 쓰기 때문에 덮어쓰면 그 프레임에 지워진다.
--     - Attachment(RigAttachment).CFrame 은 건드리지 않는다 (애니메이션 리타기팅이 깨진다).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local AimShare = require(script.Parent:WaitForChild("AimShare"))
local player = Players.LocalPlayer

-- 이동 중 사격: 몸은 이동 방향(AutoRotate), 상체만 조준점 쪽으로 돈다. 마지막 사격 뒤 AIM_HOLD 초가 지나면 0 으로 돌아온다
--   R15: Waist(상체만) ±70° / R6: RootJoint 가 다리까지 돌려서 ±35° 로 작게 (어색하면 스트레이프 방식으로 바꿀 후보)
local AIM_HOLD = 0.6
local isR6, rigLogged, rigFailLogged, aimFailLogged = false, false, false, false
local yaw = 0

local joint, humanoid, root, animator
local jointKind -- "constraint" (AnimationConstraint) | "motor" (Motor6D)
local upLocal = Vector3.new(0, 1, 0) -- 관절 좌표계에서 "위" 축 (Transform 회전축). 관절을 찾을 때 한 번만 계산한다
local pitch, roll = 0, 0 -- 지금 적용 중인 기울임 (부드럽게 따라간다)
local recoil, landing, dashUntil = 0, 0, 0

local function release()
	if joint and jointKind ~= "constraint" then
		-- (AnimationConstraint 의 Transform 은 Animator 가 다음 프레임에 다시 쓰므로 되돌릴 필요가 없다)
		pcall(function() joint.Transform = CFrame.identity end)
	end
	joint, humanoid, root, animator, jointKind = nil, nil, nil, nil, nil
	pitch, roll, recoil, landing, dashUntil = 0, 0, 0, 0, 0
	yaw = 0
end

-- 이 관절을 움직여도 되는가 (예전 R15/R6 는 Motor6D, 새 R15 아바타는 AnimationConstraint)
local function isUsable(candidate)
	return candidate ~= nil and (candidate:IsA("Motor6D") or candidate:IsA("AnimationConstraint"))
end

local function findJoint(character)
	-- (R6 는 UpperTorso 가 없어서 예전에는 WaitForChild 가 3초를 기다렸다: R15 일 때만 기다린다)
	local upper = character:FindFirstChild("UpperTorso")
	if not upper and humanoid and humanoid.RigType ~= Enum.HumanoidRigType.R6 then
		upper = character:WaitForChild("UpperTorso", 3)
	end
	local found = upper and upper:FindFirstChild("Waist")
	if isUsable(found) then return found end
	-- R6 (RootJoint) — 그리고 위 이름으로 못 찾는 리그를 위한 안전망 (LowerTorso 쪽 Waist / RootJoint)
	local parts = {}
	for _, name in ipairs({ "Torso", "LowerTorso" }) do
		local part = character:FindFirstChild(name)
		if part then table.insert(parts, part) end
	end
	if root then table.insert(parts, root) end
	for _, part in ipairs(parts) do
		if part then
			local candidate = part:FindFirstChild("RootJoint") or part:FindFirstChild("Waist")
			if isUsable(candidate) then return candidate end
		end
	end
	return nil
end

local function bind(character)
	release()
	humanoid = character:WaitForChild("Humanoid", 10)
	root = character:WaitForChild("HumanoidRootPart", 10)
	joint = findJoint(character)
	isR6 = (humanoid ~= nil and humanoid.RigType == Enum.HumanoidRigType.R6) or (joint ~= nil and joint.Name == "RootJoint")
	if not (humanoid and root and joint) then
		-- 조용히 꺼지면 "상체 회전이 실제로 켜졌는지"를 알 수 없어서, 왜 못 켰는지 한 줄 남긴다 (Studio 진단)
		if RunService:IsStudio() and not rigFailLogged then
			rigFailLogged = true
			local rigType = humanoid and (humanoid.RigType == Enum.HumanoidRigType.R6 and "R6" or "R15") or "리그 판별 불가"
			local why = {}
			if not humanoid then table.insert(why, "Humanoid 없음(10초)") end
			if not root then table.insert(why, "HumanoidRootPart 없음(10초)") end
			if not joint then
				local upper, torso = character:FindFirstChild("UpperTorso"), character:FindFirstChild("Torso")
				local waist = upper and upper:FindFirstChild("Waist")
				if waist then
					table.insert(why, string.format("Waist 가 Motor6D 도 AnimationConstraint 도 아님 (%s)", waist.ClassName))
				else
					table.insert(why, string.format("Waist/RootJoint 없음 (UpperTorso %s · Torso %s)", upper and "있음" or "없음", torso and "있음" or "없음"))
				end
			end
			print("[Rig] 이동 중 사격 상체 회전 꺼짐 · " .. rigType .. " · " .. table.concat(why, " · "))
		end
		release()
		return
	end
	jointKind = joint:IsA("AnimationConstraint") and "constraint" or "motor"
	animator = humanoid:FindFirstChildOfClass("Animator")
	-- Transform 은 C0 좌표 기준이라, 몸의 위쪽 축을 C0 좌표로 옮겨 그 축으로 돌린다 (R15 Waist / R6 RootJoint 같은 식)
	--   (AnimationConstraint 의 C0 는 Attachment0.CFrame 의 읽기 전용 별칭이다: 읽기만 한다)
	local okC0, c0 = pcall(function() return joint.C0 end)
	if okC0 and typeof(c0) == "CFrame" then
		upLocal = c0:VectorToObjectSpace(Vector3.new(0, 1, 0))
	else
		upLocal = Vector3.new(0, 1, 0)
	end
	if RunService:IsStudio() and not rigLogged then
		rigLogged = true
		-- Workspace.UseFixedSimulation 이 켜져 있으면 엔진 버그(2026-10 보고)로 AnimationConstraint 의 Transform 쓰기가 화면에 안 나온다.
		--   (NotScriptable 속성이라 읽을 수 있는 환경에서만 찍는다: 못 읽으면 "알 수 없음")
		local okFixed, fixed = pcall(function() return workspace.UseFixedSimulation end)
		print(string.format("[Rig] %s · 이동 중 사격 상체 회전 ±%d° · 관절 %s(%s)%s · UseFixedSimulation %s", isR6 and "R6" or "R15", isR6 and 35 or 70, joint.Name, joint.ClassName,
			jointKind == "constraint" and " · PreSimulation 에 곱해서 얹기" or "", okFixed and tostring(fixed) or "알 수 없음"))
	end
	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed then landing = 0.35 end
	end)
	root.ChildAdded:Connect(function(child)
		if child:IsA("LinearVelocity") then dashUntil = os.clock() + 0.28 end -- 대시는 이 속도 장치로 구현돼 있다
	end)
end

Remotes.Hit.OnClientEvent:Connect(function(isCrit, killed)
	recoil = math.max(recoil, killed and 0.2 or (isCrit and 0.15 or 0.08))
end)

local function applyOffset()
	if jointKind == "constraint" then
		-- Animator 가 이번 프레임에 쓴 Transform 위에 곱한다 (덮어쓰면 달리기 애니메이션의 허리 움직임이 사라진다)
		if animator and animator.EvaluationThrottled then return end -- (애니메이션이 LOD 로 꺼진 프레임: 엔진 권장대로 건너뛴다)
		joint.Transform = CFrame.Angles(pitch, 0, roll) * CFrame.fromAxisAngle(upLocal, yaw) * joint.Transform
	else
		-- 오른손 법칙: 위쪽 축으로 + 회전 = 앞(-Z)이 왼쪽으로. 오른쪽 조준이면 atan2(-x, -z) < 0 이라 오른쪽으로 돈다
		joint.Transform = CFrame.Angles(pitch, 0, roll) * CFrame.fromAxisAngle(upLocal, yaw)
	end
end

local function step(dt)
	if not joint or not joint.Parent or not humanoid or humanoid.Health <= 0 or humanoid.Sit then
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local forward = velocity:Dot(root.CFrame.LookVector)
	local side = velocity:Dot(root.CFrame.RightVector)
	-- X 회전: 음수 = 앞으로 숙임 / 양수 = 뒤로 젖힘, Z 회전: 음수 = 오른쪽으로 기움
	local targetPitch = -math.clamp(forward / 16, -0.6, 1.2) * 0.14
	local targetRoll = -math.clamp(side / 16, -1, 1) * 0.12
	if os.clock() < dashUntil then targetPitch = -0.5 end
	targetPitch += recoil - landing
	recoil = math.max(0, recoil - dt * 0.7)
	landing = math.max(0, landing - dt * 1.4)
	local k = math.min(1, dt * 12)
	pitch += (targetPitch - pitch) * k
	roll += (targetRoll - roll) * k
	local state = humanoid:GetState()
	if state == Enum.HumanoidStateType.Seated then return end
	-- 조준 회전 (정지 중에는 PlayerClient.fireAt 이 몸 전체를 돌리므로 여기 각도는 거의 0 이 된다)
	local targetYaw = 0
	local point = AimShare.Point
	if point and os.clock() - AimShare.At < AIM_HOLD and os.clock() >= dashUntil
		and state ~= Enum.HumanoidStateType.PlatformStanding and state ~= Enum.HumanoidStateType.Physics then
		local rel = root.CFrame:VectorToObjectSpace(Vector3.new(point.X - root.Position.X, 0, point.Z - root.Position.Z))
		if rel.Magnitude > 1 then
			local limit = math.rad(isR6 and 35 or 70)
			targetYaw = math.clamp(math.atan2(-rel.X, -rel.Z), -limit, limit)
		end
	end
	yaw += (targetYaw - yaw) * math.min(1, dt * 14)
	local ok = pcall(applyOffset)
	if not ok then
		-- 쓸 수 없는 관절이면 한 번만 실패하고 멈춘다 (출력창에 오류가 반복되지 않게)
		if RunService:IsStudio() and not aimFailLogged then
			aimFailLogged = true
			print("[Rig] 상체 회전 쓰기 실패 · " .. tostring(joint and joint.ClassName) .. " · 상체 회전을 껐습니다")
		end
		joint = nil
	end
end

-- AnimationConstraint 는 PreSimulation 에서(Animator 가 쓴 뒤), Motor6D 는 지금까지처럼 RenderStepped 에서 적용한다
RunService.PreSimulation:Connect(function(dt)
	if jointKind == "constraint" then step(dt) end
end)
RunService.RenderStepped:Connect(function(dt)
	if jointKind ~= "constraint" then step(dt) end
end)

player.CharacterAdded:Connect(bind)
if player.Character then task.spawn(bind, player.Character) end
