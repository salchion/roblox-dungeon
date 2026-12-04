-- DungeonBossPatterns (ServerScriptService > Modules 안의 ModuleScript, 이름: DungeonBossPatterns)
-- 던전 보스 패턴 묶음: 공용 9종(부채꼴 / 고리 / 나선 / 메테오 / 내려찍기 / 소환 / 차선 / 휩쓸기 / 양옆 부하) + 던전 종류별 고유 패턴(DungeonBossUnique),
--   패턴 고르기(pickBossPattern), 광폭화(enrageBoss).
--   DungeonService.lua 가 크기 한도(200,000자)에 닿아 따로 뺐다 (12-04 분할). 함수 몸통은 그대로 옮겼다.
--   DungeonService 의 지역 값 / 함수는 Make(ctx) 로 받는다: ctx 키 = 원래 이름 그대로 (DungeonFever / DungeonBossUnique 와 같은 방식)
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local M = {}

function M.Make(ctx)
local Config, Effects, Guard, sfxAt = ctx.Config, ctx.Effects, ctx.Guard, ctx.sfxAt
local fireProjectile, spawnMonster, getNearestTarget = ctx.fireProjectile, ctx.spawnMonster, ctx.getNearestTarget
local rotateY, groundAt, walkable, bossAlive, getAliveParts = ctx.rotateY, ctx.groundAt, ctx.walkable, ctx.bossAlive, ctx.getAliveParts

-- 패턴 시작 전 예고: 보스 색을 잠깐 바꿈
local function bossWarn(run, part, data, color, seconds)
	part.Color = color
	task.wait(seconds)
	if bossAlive(run, part, data) then
		part.Color = data.BaseColor
	end
end

local function flatOrigin(run, part)
	return Vector3.new(part.Position.X, groundAt(run, part.Position.X, part.Position.Z, part.Position.Y) + 3, part.Position.Z)
end

-- 1) 부채꼴 조준 연발: 가장 가까운 플레이어를 향해 5갈래 탄을 2~3번
local function bossFan(run, part, data)
	bossWarn(run, part, data, Color3.fromRGB(255, 220, 80), 0.5)
	-- 5갈래 -> 3갈래 수정탄(-40%) + 두 번째 일제 사격부터 느린 유도 미사일 한 발. 피해는 +20%
	for volley = 1, data.Enraged and 3 or 2 do
		if not bossAlive(run, part, data) then return end
		local target = getNearestTarget(run, part.Position)
		if not target then return end
		local direction = (target.Position - part.Position).Unit
		for _, angle in ipairs({ -22, 0, 22 }) do -- (가운데는 불덩이, 양옆은 수정)
			fireProjectile(run, part.Position, rotateY(direction, angle), data.Stats.ShotSpeed * 0.9, math.floor(data.Stats.ShotDamage * 1.2), 3.2, angle == 0 and Color3.fromRGB(255, 140, 60) or Color3.fromRGB(235, 110, 100), angle == 0 and "Ember" or "Crystal")
		end
		if volley >= 2 then
			fireProjectile(run, part.Position + Vector3.new(0, 2, 0), direction, 28, math.floor(data.Stats.ShotDamage * 1.1), 2.6, Color3.fromRGB(240, 170, 90), "Missile", { Kind = "homing", Turn = 1.7, Life = 3.5 })
		end
		task.wait(0.5)
	end
end

-- 2) 전방위 탄막: 고리 모양 탄을 2번 (두 번째는 엇갈리게)
local function bossRing(run, part, data)
	bossWarn(run, part, data, Color3.new(1, 1, 1), 0.8)
	-- 개수 -30%, 더 느리게, 피해 +20%. 1번째 고리는 곧은 수정, 2번째 고리는 엇갈리게 휘어 도는 후광 (격노하면 후광이 더 크게 휜다)
	local count = math.max(8, math.floor((data.Enraged and 24 or Config.Boss.RingCount) * 0.56)) -- (0.7 -> 0.56: 고리 탄 수 -20%, 대신 탄 속도 +17%)
	local radius = part.Size.X / 2 + 1
	for wave = 0, 1 do
		if not bossAlive(run, part, data) then return end
		local offset = wave * (math.pi / count)
		for i = 0, count - 1 do
			local angle = offset + (i / count) * math.pi * 2
			local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
			fireProjectile(run, flatOrigin(run, part) + direction * radius, direction, 25, math.floor(data.Stats.ShotDamage * 0.85), 2.7, Color3.fromRGB(235, 175, 90),
				wave == 0 and "Crystal" or "Halo", wave == 1 and { Kind = "curve", W = data.Enraged and 0.5 or 0.35, Life = 4 } or nil)
		end
		task.wait(0.6)
	end
end

-- 3) 나선 탄막: 두 갈래 탄이 빙글빙글 돌며 계속 나옴
local function bossSpiral(run, part, data)
	bossWarn(run, part, data, Color3.fromRGB(190, 90, 255), 0.7)
	local duration = data.Enraged and 4.5 or 3.2
	local started = os.clock()
	local angle = math.random() * math.pi * 2
	while os.clock() - started < duration and bossAlive(run, part, data) do
		for arm = 0, 1 do
			local a = angle + arm * math.pi
			local direction = Vector3.new(math.cos(a), 0, math.sin(a))
			fireProjectile(run, flatOrigin(run, part) + direction * (part.Size.X / 2 + 1), direction, 26, math.floor(data.Stats.ShotDamage * 0.72), 2.4, Color3.fromRGB(190, 120, 235), arm == 0 and "Star" or "Skull") -- 팔마다 모양이 다르다
		end
		angle += 0.6
		task.wait(0.18) -- 탄 수 약 -50% (0.14 -> 0.18)
	end
end

-- 4) 메테오: 플레이어 발밑에 붉은 원이 나타나고, 1.4초 뒤 폭발 (그 안에 서 있으면 큰 피해)
local function bossMeteor(run, part, data)
	part.Color = Color3.fromRGB(255, 120, 40)
	local radius = 9
	local markers = {}

	for _, member in ipairs(run.Members) do
		local root = getAliveParts(member)
		if root then
			for i = 1, data.Enraged and 3 or 2 do
				local jitter = i == 1 and Vector3.zero or Vector3.new(math.random(-18, 18), 0, math.random(-18, 18))
				local center = Vector3.new(root.Position.X + jitter.X, groundAt(run, root.Position.X + jitter.X, root.Position.Z + jitter.Z, root.Position.Y) + 0.3, root.Position.Z + jitter.Z)

				local marker = Instance.new("Part")
				marker.Shape = Enum.PartType.Cylinder
				marker.Anchored = true
				marker.CanCollide = false
				marker.CanQuery = false
				marker.CanTouch = false
				marker.Material = Enum.Material.Neon
				marker.Color = Color3.fromRGB(255, 50, 40)
				marker.Transparency = 0.55
				marker.Size = Vector3.new(0.4, radius * 2, radius * 2)
				marker.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
				marker.Parent = run.Folder
				table.insert(markers, { Part = marker, Center = center })
			end
		end
	end

	task.wait(1.4)
	if bossAlive(run, part, data) then
		part.Color = data.BaseColor
		for _, marker in ipairs(markers) do
			for _, member in ipairs(run.Members) do
				local root, humanoid = getAliveParts(member)
				if root then
					local flat = Vector3.new(root.Position.X - marker.Center.X, 0, root.Position.Z - marker.Center.Z)
					if flat.Magnitude <= radius then
						Guard.Take(humanoid, math.floor(data.Stats.ShotDamage * 1.6))
					end
				end
			end
			Effects.Burst(marker.Center + Vector3.new(0, 2, 0), Color3.fromRGB(255, 120, 50), 40)
		end
	end
	for _, marker in ipairs(markers) do
		marker.Part:Destroy()
	end
end

-- 5) 대지 강타: 보스를 중심으로 충격파 고리가 퍼져 나간다. 땅에 닿아 있으면 맞으니 고리가 올 때 점프!
local function bossSlam(run, part, data)
	bossWarn(run, part, data, Color3.fromRGB(255, 70, 50), 0.8)
	if not bossAlive(run, part, data) then return end
	local center = Vector3.new(part.Position.X, groundAt(run, part.Position.X, part.Position.Z, part.Position.Y), part.Position.Z)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 90, 60)
	ring.Transparency = 0.35
	ring.Parent = run.Folder
	local hit = {}
	local radius, speed, maxRadius = 6, 48, 70
	local last = os.clock()
	while radius < maxRadius and bossAlive(run, part, data) do
		local now = os.clock()
		radius += speed * (now - last)
		last = now
		ring.Size = Vector3.new(1.2, radius * 2, radius * 2)
		ring.CFrame = CFrame.new(center + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, 0, math.rad(90))
		for _, member in ipairs(run.Members) do
			local root, humanoid = getAliveParts(member)
			if root and not hit[member] then
				local flatDist = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z).Magnitude
				local height = root.Position.Y - groundAt(run, root.Position.X, root.Position.Z, root.Position.Y)
				if math.abs(flatDist - radius) < 3 and height < 4.5 then
					hit[member] = true
					Guard.Take(humanoid, math.floor(data.Stats.ShotDamage * 1.3))
					Effects.Burst(root.Position, Color3.fromRGB(255, 90, 60), 25)
				end
			end
		end
		task.wait(0.03)
	end
	ring:Destroy()
end

-- 6) 소환: 쫄병을 불러낸다 (이미 몬스터가 많으면 생략)
local function bossSummon(run, part, data)
	bossWarn(run, part, data, Color3.fromRGB(190, 90, 255), 0.7)
	if not bossAlive(run, part, data) or run.MonsterCount >= 14 then return end
	local level = math.max(1, Config.Boss.MinionLevel + run.LevelBonus + 2)
	for i = 1, data.Enraged and 5 or 3 do
		local angle = (i / 5) * math.pi * 2 + math.random()
		local x, z = part.Position.X + math.cos(angle) * 22, part.Position.Z + math.sin(angle) * 22
		local stats = Config.Monster.GetStats(level)
		spawnMonster(run, level, Vector3.new(x, groundAt(run, x, z, part.Position.Y) + stats.Size / 2, z))
		Effects.Burst(Vector3.new(x, part.Position.Y, z), Color3.fromRGB(190, 90, 255), 20)
	end
end

-- 7) 화염 줄기 (디아블로 벨리알식): 보스 앞에 붉은 줄기 여러 개가 예고된 뒤 불길이 치솟는다. 줄기 "사이"로 피하고, 두 번째는 줄기 위치가 어긋난다
local function bossLanes(run, part, data)
	bossWarn(run, part, data, Color3.fromRGB(255, 120, 50), 0.5)
	if not bossAlive(run, part, data) then return end
	local target = getNearestTarget(run, part.Position)
	if not target then return end
	local origin = Vector3.new(part.Position.X, groundAt(run, part.Position.X, part.Position.Z, part.Position.Y) + 0.3, part.Position.Z)
	local dir = Vector3.new(target.Position.X - origin.X, 0, target.Position.Z - origin.Z)
	dir = dir.Magnitude > 1 and dir.Unit or Vector3.new(-1, 0, 0)
	local perp = Vector3.new(-dir.Z, 0, dir.X)
	local width, length = 9, 120
	for wave = 0, 1 do
		if not bossAlive(run, part, data) then return end
		local strips = {}
		for k = -3, 3 do
			local offset = k * 18 + wave * 9
			local center = origin + dir * (length / 2 + part.Size.X * 0.4) + perp * offset
			local strip = Instance.new("Part")
			strip.Anchored, strip.CanCollide, strip.CanQuery, strip.CanTouch = true, false, false, false
			strip.Material = Enum.Material.Neon
			strip.Color = Color3.fromRGB(255, 60, 40)
			strip.Transparency = 0.6
			strip.Size = Vector3.new(width, 0.4, length)
			strip.CFrame = CFrame.lookAt(center, center + dir)
			strip.Parent = run.Folder
			table.insert(strips, strip)
		end
		task.wait(1.5)
		if not bossAlive(run, part, data) then
			for _, strip in ipairs(strips) do strip:Destroy() end
			return
		end
		for _, strip in ipairs(strips) do
			strip.Color = Color3.fromRGB(255, 170, 60)
			strip.Transparency = 0.1
			strip.Size = Vector3.new(width, 6, length)
			strip.CFrame = strip.CFrame * CFrame.new(0, 3, 0)
			TweenService:Create(strip, TweenInfo.new(0.45), { Transparency = 1 }):Play()
			Effects.Burst(strip.Position, Color3.fromRGB(255, 140, 50), 18)
			Debris:AddItem(strip, 0.5)
		end
		for _, member in ipairs(run.Members) do
			local root, humanoid = getAliveParts(member)
			if root then
				local flat = Vector3.new(root.Position.X - origin.X, 0, root.Position.Z - origin.Z)
				local along = flat:Dot(dir)
				local lateral = flat:Dot(perp)
				local height = root.Position.Y - groundAt(run, root.Position.X, root.Position.Z, root.Position.Y)
				if along > 0 and along < length + part.Size.X and height < 7 then
					for k = -3, 3 do
						if math.abs(lateral - (k * 18 + wave * 9)) < width / 2 then
							Guard.Take(humanoid, math.floor(data.Stats.ShotDamage * 1.5))
							break
						end
					end
				end
			end
		end
		task.wait(0.4)
	end
end

-- 8) 회전 레이저 (엔더 드래곤식 브레스): 가는 붉은 선이 방향을 잡은 뒤 굵은 빛줄기가 부채꼴로 휩쓴다. 빛줄기를 따라 돌거나 뒤로 빠져서 피한다
local function bossSweep(run, part, data)
	bossWarn(run, part, data, Color3.fromRGB(255, 80, 80), 0.4)
	if not bossAlive(run, part, data) then return end
	local target = getNearestTarget(run, part.Position)
	if not target then return end
	local origin = Vector3.new(part.Position.X, groundAt(run, part.Position.X, part.Position.Z, part.Position.Y) + 2, part.Position.Z)
	local toTarget = Vector3.new(target.Position.X - origin.X, 0, target.Position.Z - origin.Z)
	local baseAngle = math.atan2(toTarget.Z, toTarget.X)
	local sign = math.random() < 0.5 and -1 or 1
	local span = math.rad(100)
	local length = 130
	local beam = Instance.new("Part")
	beam.Anchored, beam.CanCollide, beam.CanQuery, beam.CanTouch = true, false, false, false
	beam.Material = Enum.Material.Neon
	beam.Parent = run.Folder
	local function place(angle, thickness, color, transparency)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		beam.Color = color
		beam.Transparency = transparency
		beam.Size = Vector3.new(thickness, thickness, length)
		beam.CFrame = CFrame.lookAt(origin, origin + dir) * CFrame.new(0, 0, -length / 2)
		return dir
	end
	local startAngle = baseAngle - sign * span / 2
	place(startAngle, 0.6, Color3.fromRGB(255, 60, 60), 0.35) -- 예고선
	task.wait(1.0)
	local duration = data.Enraged and 3.2 or 4.0
	local started = os.clock()
	local lastHit = {}
	while bossAlive(run, part, data) do
		local t = (os.clock() - started) / duration
		if t >= 1 then break end
		local angle = startAngle + sign * span * t
		local dir = place(angle, 6, Color3.fromRGB(255, 230, 170), 0.1)
		for _, member in ipairs(run.Members) do
			local root, humanoid = getAliveParts(member)
			if root and os.clock() - (lastHit[member] or 0) > 0.5 then
				local flat = Vector3.new(root.Position.X - origin.X, 0, root.Position.Z - origin.Z)
				local along = flat:Dot(dir)
				local lateral = (flat - dir * along).Magnitude
				local height = root.Position.Y - groundAt(run, root.Position.X, root.Position.Z, root.Position.Y)
				if along > 0 and along < length and lateral < 3.8 and height < 6 then
					lastHit[member] = os.clock()
					Guard.Take(humanoid, math.floor(data.Stats.ShotDamage * 0.9))
					Effects.Burst(root.Position, Color3.fromRGB(255, 200, 120), 15)
				end
			end
		end
		task.wait(0.03)
	end
	beam:Destroy()
end

-- 9) 양옆 부하 소환: 보스방 좌우 가장자리에서 빛기둥이 솟으며 쫄병이 몰려나와 중앙으로 달려든다 (체력 75 / 50 / 25% 에서도 자동 발동)
local function bossSideAdds(run, part, data, announce)
	if not bossAlive(run, part, data) then return end
	local center = run.ArenaCenter or run.BossPos or part.Position
	if announce then
	end
	local level = math.max(1, Config.Boss.MinionLevel + run.LevelBonus + 1)
	local spots = {}
	for _, side in ipairs({ -1, 1 }) do
		for i = 1, 3 do
			local x, z = center.X - 48 + i * 22, center.Z + side * (62 - i * 4)
			if walkable(run, x, z) then
				table.insert(spots, Vector3.new(x, 0, z))
			end
		end
	end
	for _, spot in ipairs(spots) do
		local ground = groundAt(run, spot.X, spot.Z, run.Origin.Y + 10)
		local column = Instance.new("Part")
		column.Anchored, column.CanCollide, column.CanQuery, column.CanTouch = true, false, false, false
		column.Material = Enum.Material.Neon
		column.Color = Color3.fromRGB(190, 90, 255)
		column.Transparency = 0.5
		column.Size = Vector3.new(5, 60, 5)
		column.Position = Vector3.new(spot.X, ground + 30, spot.Z)
		column.Parent = run.Folder
		TweenService:Create(column, TweenInfo.new(1.0), { Transparency = 1 }):Play()
		Debris:AddItem(column, 1.1)
	end
	task.wait(1.0)
	if not bossAlive(run, part, data) then return end
	for _, spot in ipairs(spots) do
		if run.MonsterCount >= 24 then break end
		local stats = Config.Monster.GetStats(level)
		local ground = groundAt(run, spot.X, spot.Z, run.Origin.Y + 10)
		spawnMonster(run, level, Vector3.new(spot.X, ground + stats.Size / 2, spot.Z))
		Effects.Burst(Vector3.new(spot.X, ground + 2, spot.Z), Color3.fromRGB(190, 90, 255), 20)
	end
end


------------------------------------------------------------
-- 던전 군주마다 다른 고유 패턴 -> Server/DungeonBossUnique.lua (11-19 분할: 크기 한도)
------------------------------------------------------------
local UNIQUE = require(script.Parent:WaitForChild("DungeonBossUnique")).Make({ GetNearestTarget = getNearestTarget, GroundAt = groundAt, Walkable = walkable, BossAlive = bossAlive, GetAliveParts = getAliveParts })


local BOSS_PATTERNS = { Fan = bossFan, Ring = bossRing, Spiral = bossSpiral, Meteor = bossMeteor, Slam = bossSlam, Summon = bossSummon,
	Lanes = bossLanes, Sweep = bossSweep, SideAdds = function(run, part, data) bossSideAdds(run, part, data, true) end,
	Rush = UNIQUE.Rush, CoinRain = UNIQUE.CoinRain, EmberFall = UNIQUE.EmberFall, SpikeLines = UNIQUE.SpikeLines, Dive = UNIQUE.Dive }

-- 던전 종류마다 패턴 비중이 다르다 (Config.Dungeon.Types[..].Boss.Weights).
-- 직전과 같은 패턴은 피하고, 광폭화하면 나선 / 메테오 비중이 커진다.
local function pickBossPattern(run, data)
	local weights = (data.BossType or run.Type.Boss).Weights
	local entries, total = {}, 0
	for name, weight in pairs(weights) do
		weight *= (data.Variant or run.BossVariant).Weights[name] or 1
		if name ~= data.LastPattern then
			if data.Enraged and (name == "Spiral" or name == "Meteor") then
				weight *= 1.7
			end
			table.insert(entries, { Name = name, Weight = weight })
			total += weight
		end
	end
	local roll = math.random() * total
	for _, entry in ipairs(entries) do
		roll -= entry.Weight
		if roll <= 0 then
			return entry.Name
		end
	end
	return entries[#entries].Name
end

local function enrageBoss(run, part, data)
	data.Enraged = true
	sfxAt(run, part.Position, "Boss_Enrage", nil, 1)
	data.BaseColor = Color3.fromRGB(255, 60, 20)
	part.Color = data.BaseColor
	for _ = 1, Config.Boss.MinionCount do
		local angle = math.random() * math.pi * 2
		local position = part.Position + Vector3.new(math.cos(angle) * 20, 0, math.sin(angle) * 20)
		local minionLevel = math.max(1, Config.Boss.MinionLevel + run.LevelBonus)
		local minionStats = Config.Monster.GetStats(minionLevel)
		spawnMonster(run, minionLevel, Vector3.new(position.X, groundAt(run, position.X, position.Z, position.Y) + minionStats.Size / 2, position.Z))
	end
end

-- 다른 곳에서 쓰는 것만 돌려준다 (나머지 패턴 함수는 BOSS_PATTERNS 안에 들어 있다)
return { Patterns = BOSS_PATTERNS, Pick = pickBossPattern, Enrage = enrageBoss, SideAdds = bossSideAdds }
end

return M
