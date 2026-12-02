-- ConfigCodex (ReplicatedStorage 안의 ModuleScript, 이름: ConfigCodex)
-- Config.Codex (도감 표): Config.lua 가 Roblox 스크립트 한 개 최대 크기(200,000자)에 닿아 따로 뺐다 (11-19 분할).
--   Config.lua 가 require 해서 Config.Codex 에 넣는다. 다른 Config 값을 참조하지 않는 순수 데이터 표 (뒤에서 Config 가 키를 더 붙이는 것은 그대로).
return {
	Monsters = {
		Slime = { Name = "Slime", Icon = "🟢", Desc = "A squishy droplet. Approaches slowly and shoots one shot at a time." },
		Spitter = { Name = "Spiny Venomworm", Icon = "🐛", Desc = "Spits thorns from afar. Keeps its distance while shooting." },
		Bat = { Name = "Bat", Icon = "🦇", Desc = "Flies around quickly, throwing crescent-moon shots." },
		Mage = { Name = "Mage Ghost", Icon = "👻", Desc = "Fires homing shots from afar. Shoots slowly but relentlessly." },
		Golem = { Name = "Rock Golem", Icon = "🗿", Desc = "Slow but tough, and its smash really hurts." },
		Charger = { Name = "Charging Boar", Icon = "🐗", Desc = "Lowers its tusks and charges. Watch for the tell before the charge and dodge!" },
		Bomber = { Name = "Bomber", Icon = "💣", Desc = "Runs up and explodes. Take it out before it gets close." },
		Imp = { Name = "Sniper Imp", Icon = "😈", Desc = "Hurls fast spears from very far away. Some shots split apart." },
		Turret = { Name = "Magic Turret", Icon = "🔫", Desc = "Stays put and fires beams. Long range." },
		Spider = { Name = "Venom Spider", Icon = "🕷", Desc = "Rushes in fast, firing poison stingers in succession." },
		Wisp = { Name = "Will-o'-Wisp", Icon = "🔥", Desc = "Floats around quickly, emitting ring-shaped shots." },
		Healer = { Name = "Healing Priest", Icon = "💚", Desc = "Heals nearby monsters. Best to take it out first." },
		Totem = { Name = "Curse Totem", Icon = "🗿", Desc = "Fires ring shots in all directions from a fixed spot." },
	},
	Bosses = { "Vine Giant", "Ancient Stag Spirit", "One-Eyed Rock Giant", "Giant Scorpion", "Ice Crystal Lord", "Lava Demon", "Dark Reaper", "Eye of the Abyss" },
	-- 구역 도감 완성 기준 (11-30 종태 님: "한 마리씩 잡아서 도감 오픈하는 게 조건이면 너무 쉬워" + 클로드 합의):
	--   [n] = 그 구역에서 잡아야 하는 몬스터 총 마릿수 (그 구역 몬스터 종류별로 1마리씩 만난 것 + 그 구역 군주 1마리는 그대로 조건).
	--   종류별로 따로 요구하지 않는 이유: 종류별 같은 수를 요구하면 가장 드문 종류가 완성 시간을 정해서 노가다가 된다 (8구역 Spitter 6% = 30마리에 약 500마리 사냥).
	--   값 = 관문 처치 수(Field.Gate.KillsNeeded 40/55/70/85/100/120/140) x 3바퀴. 8구역은 관문이 없어 7구역 + 60.
	--   1구역만 400 (12-03): 처치 속도가 분당 84~240마리라 관문 3바퀴(120)면 사냥 1분 만에 완성됐다 (Studio 로그 1:13, 아직 튜토리얼 안).
	--   튜토리얼이 끝나고 그 구역을 다시 파밍할 때 완성되는 값으로 올렸다 (약 3~5분). 2구역부터는 관문 3바퀴 그대로.
	ZoneKillsNeeded = { 400, 165, 210, 255, 300, 360, 420, 480 },
}
