-- OddsClient (StarterPlayer > StarterPlayerScripts 안의 LocalScript, 이름: OddsClient)
-- 유료 랜덤 아이템 정책: 구매 전에 모든 결과의 확률(%)을 보여 준다. "Odds" 버튼(상점 카드 / 장비 뽑기 / 던전 선택)이 이 창을 연다.
--   열기: player:SetAttribute("OddsKind", "Gacha" | "Chest" | "Luck") 후 player:SetAttribute("OddsOpen", os.clock())
-- 확률 계산은 ReplicatedStorage.Odds (서버가 실제로 뽑을 때도 같은 모듈을 쓴다). 행운 효과가 켜져 있으면 숫자가 같이 바뀐다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Odds = require(ReplicatedStorage:WaitForChild("Odds"))
local Kit = require(ReplicatedStorage:WaitForChild("ClientKit"))
local create, rounded, makePanel, makeLabel, makeButton = Kit.create, Kit.rounded, Kit.makePanel, Kit.makeLabel, Kit.makeButton

local player = Players.LocalPlayer

local gui = create("ScreenGui", { Name = "OddsGui", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 80 }, player:WaitForChild("PlayerGui"))
local uiScale = create("UIScale", {}, gui)
local oddsOffset = 0
local function fit()
	local viewport = workspace.CurrentCamera.ViewportSize
	local tl, br = game:GetService("GuiService"):GetGuiInset() -- (12-05) 상단바(폰 약 36) · 아래 인셋 + 8 여유를 빼고 맞춘다, 위·아래 여백이 같게 가운데를 내린다
	oddsOffset = (tl.Y - br.Y) / 2
	uiScale.Scale = math.clamp(math.min(viewport.X / 900, viewport.Y / 640, (viewport.Y - tl.Y - br.Y - 16) / 520), 0.6, math.max(1, game:GetService("Players").LocalPlayer:GetAttribute("UiMul") or 1))
end
fit()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
game:GetService("Players").LocalPlayer:GetAttributeChangedSignal("UiMul"):Connect(fit)

local panel = makePanel({
	Size = UDim2.new(0, 640, 0, 520), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0),
	BackgroundColor3 = Color3.fromRGB(22, 24, 38), BackgroundTransparency = 0.02, Visible = false, ZIndex = 10,
}, gui)
local function place() -- (12-05) 상단바 높이만큼 가운데를 내린다 (gui 전체 배율 안이라 배율로 나눈다)
	local s = math.max(0.01, uiScale.Scale)
	panel.Position = UDim2.new(0.5, 0, 0.5, oddsOffset / s)
	-- (12-05 3차) 최소 배율 0.6 에서도 안 들어가는 작은 화면: 배율(글자)은 그대로, 창 높이 · 폭만 줄인다 (안쪽은 스크롤)
	local camera = workspace.CurrentCamera -- (12-05 감사) 카메라가 잠깐 없을 때 모듈 전체가 멈추지 않게
	if not camera then return end
	local view = camera.ViewportSize
	local tl, br = game:GetService("GuiService"):GetGuiInset()
	panel.Size = UDim2.new(0, math.min(640, (view.X - 16) / s), 0, math.min(520, (view.Y - tl.Y - br.Y - 16) / s))
end
place()
uiScale:GetPropertyChangedSignal("Scale"):Connect(place)
if workspace.CurrentCamera then workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(place) end
create("UIStroke", { Color = Color3.fromRGB(120, 140, 230), Thickness = 2, Transparency = 0.25, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, panel)
local title = makeLabel({ Size = UDim2.new(1, -110, 0, 40), Position = UDim2.new(0, 18, 0, 10), Text = "Drop Odds", Font = Enum.Font.GothamBlack, TextSize = 20,
	TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 11 }, panel)
makeButton({ Size = UDim2.new(0, 72, 0, 30), Position = UDim2.new(1, -84, 0, 12), TextSize = 12, Text = "Close", BackgroundColor3 = Color3.fromRGB(54, 58, 82), ZIndex = 11 }, panel, function()
	panel.Visible = false
end)
local scroll = create("ScrollingFrame", {
	Size = UDim2.new(1, -28, 1, -64), Position = UDim2.new(0, 14, 0, 54), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 6, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 11,
}, panel)
local body = makeLabel({
	Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, RichText = true, TextSize = 14, TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 12, Text = "",
}, scroll)

local function hex(color) return color:ToHex() end

local function rarityLine(entries)
	local parts = {}
	for _, e in ipairs(entries) do
		table.insert(parts, string.format("<font color='#%s'><b>%s</b></font> %s", hex(e.Color), e.Name, Odds.Format(e.Pct)))
	end
	return table.concat(parts, "   ·   ")
end

local function total(entries)
	local sum = 0
	for _, e in ipairs(entries) do sum += e.Pct end
	return Odds.Format(sum)
end

local function luckText(luck)
	return string.format("%+.0f%%", luck * 100)
end

local function gachaText()
	local g = Odds.Gacha()
	local slots = {}
	for _, s in ipairs(g.Slots) do table.insert(slots, string.format("%s %s", s.Name, Odds.Format(s.Pct))) end
	return table.concat({
		"<b>🎰 Gear Gacha — each ticket gives 1 gear piece</b>",
		"",
		"<b>Rarity</b> (total " .. total(g.Rarities) .. ")",
		rarityLine(g.Rarities),
		"",
		"<b>Gear slot</b> (total 100.00%)",
		table.concat(slots, "   ·   "),
		"",
		string.format("<b>Pity</b>: if no Legendary or better drops in %d pulls, the %dth pull is a guaranteed Legendary. If no Mythic drops in %d pulls, the %dth pull is a guaranteed Mythic. The counts are saved.", Config.Gacha.Pity.Legendary, Config.Gacha.Pity.Legendary, Config.Gacha.Pity.Mythic, Config.Gacha.Pity.Mythic),
		"",
		string.format("Mythic gacha gear has a %d%% chance to carry a Unique effect. <b>Unique effects</b> (one of %d) come on Mythic gear: dungeon chests (see below), field drops (%s), the weekly Boss Rush chest and the weekly Final Lord reward.", math.floor((Config.Uniques.GachaChance or 0) * 100 + 0.5), #Config.Uniques.Order, Odds.Format((Config.Uniques.FieldChance or 0.08) * 100)),
		"",
		"Bonus stats on every piece roll randomly within a range that depends on its rarity (shown on the item).",
		"Every result is useful: gear you can't improve on is converted into Gold and Essence.",
		"Your Luck stat and Luck Booster do <b>not</b> change gacha odds.",
	}, "\n")
end

local function chestText()
	local luck = Odds.LuckOf(player)
	local lines = {
		string.format("<b>🏰 Dungeon boss chest — %d gear pieces, +1 every %d depth (max %d)</b>", Config.Loot.DungeonChestCount, Config.Loot.ChestPerDepth or 10, Config.Loot.ChestMax or 6),
		string.format("Your Luck right now: <b>%s</b>  (gear %s%s)", luckText(luck), luckText(player:GetAttribute("GearLuck") or 0),
			(player:GetAttribute("LuckBoostUntil") or 0) > os.time() and (" + Luck Booster " .. luckText(Config.Shop.LuckBoostBonus)) or ""),
		"Luck and the boss bonus multiply the weights of Epic and above; the percentages below already include them.",
		"",
	}
	local depths = { 1, 5, 9, 13, 17, 21, 30 }
	local best = player:GetAttribute("DepthBest_All") or 0
	table.insert(lines, string.format("<b>Dungeon depth</b>  (your record: depth %d · the dungeon theme is random, odds are the same)", best))
	for _, depth in ipairs({ 1, 5, 9, 13, 17, 21, 30 }) do
		local entries = Odds.Chest("Cave", Config.Dungeon.DepthKey(depth), luck)
		table.insert(lines, string.format("Depth %d (total %s, Unique %s, keys %d): %s", depth, total(entries),
			Odds.Format(Odds.ChestUnique(Config.Dungeon.DepthKey(depth))), Config.Dungeon.DepthKeyCost(depth), rarityLine(entries)))
	end
	table.insert(lines, "")
	table.insert(lines, "<b>Zone set gear</b> (each chest piece can be a field-zone set piece; only zones whose lord you have defeated can appear, the deepest 3 that fit the depth)")
	for _, depth in ipairs({ 1, 5, 9, 13, 17, 21, 30 }) do
		local chance, zones = Odds.ChestSet(Config.Dungeon.DepthKey(depth), player:GetAttribute("ClearedZone") or 0)
		table.insert(lines, string.format("Depth %d: %s%s", depth, Odds.Format(chance), #zones > 0 and (" (zones " .. zones[1] .. "–" .. zones[#zones] .. ")") or " (no zone cleared yet)"))
	end
	table.insert(lines, "")
	table.insert(lines, "Odds rise smoothly with every depth; the depth window shows the exact odds of the depth you pick.")
	table.insert(lines, "Gear slot is uniformly random (each slot equal chance). Every result is useful: gear you can't improve on is converted into Gold and Essence.")
	return table.concat(lines, "\n")
end

local function luckBoosterText()
	local base = Odds.LuckOf(player, false)
	local boosted = Odds.LuckOf(player, true)
	local active = (player:GetAttribute("LuckBoostUntil") or 0) > os.time()
	local lines = {
		"<b>🍀 Luck Booster — effect on gear drop odds</b>",
		string.format("Your Luck without the booster: <b>%s</b> · with the booster: <b>%s</b>%s", luckText(base), luckText(boosted), active and "   <font color='#78ff8c'>(active now)</font>" or ""),
		"Luck multiplies the weights of Epic, Legendary and Mythic drops (not Common / Rare). Elite monsters add x" .. Config.Loot.EliteBonus .. ", field lords x" .. Config.Loot.BossBonus .. ", dungeon chests x" .. (Config.Loot.DungeonBossBonus or Config.Loot.BossBonus) .. ". Field Mythic drops carry a Unique effect " .. Odds.Format((Config.Uniques.FieldChance or 0.08) * 100) .. " of the time (dungeon chests: much higher).",
		"Odds below are for a regular monster drop, per zone. These tables already update with your current Luck.",
		"",
		"<b>Without the booster</b>",
	}
	for zone = 1, #Config.Loot.ZoneRarity do
		table.insert(lines, string.format("Zone %d: %s", zone, rarityLine(Odds.Field(zone, "Normal", base))))
	end
	table.insert(lines, "")
	table.insert(lines, "<b>With the booster</b>")
	for zone = 1, #Config.Loot.ZoneRarity do
		table.insert(lines, string.format("Zone %d: %s", zone, rarityLine(Odds.Field(zone, "Normal", boosted))))
	end
	table.insert(lines, "")
	table.insert(lines, "The booster does not change gacha odds. Every drop is useful: gear you can't improve on is converted into Gold and Essence.")
	return table.concat(lines, "\n")
end

local TITLES = { Gacha = "Gear Gacha Odds", Chest = "Dungeon Chest Odds", Luck = "Luck Booster Odds" }

local function open()
	local kind = player:GetAttribute("OddsKind") or "Gacha"
	title.Text = "📊 " .. (TITLES[kind] or "Drop Odds")
	body.Text = kind == "Chest" and chestText() or (kind == "Luck" and luckBoosterText() or gachaText())
	scroll.CanvasPosition = Vector2.new(0, 0)
	panel.Visible = true
end

player:GetAttributeChangedSignal("OddsOpen"):Connect(open)
