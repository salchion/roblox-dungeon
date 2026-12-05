-- DungeonResultUI (StarterPlayer > StarterPlayerScripts 안의 ModuleScript, 이름: DungeonResultUI)
-- (12-05) PlayerClient 에서 떼어 낸 던전 결과 창 (파일 크기 한도 200,000자). 본문은 예전 그대로다.
--   창 / 표시 토큰(resultToken)은 이 모듈이 갖는다. PlayerClient 는 Show(결과) · Cancel()(토큰을 올리고 숨김) · Panel 만 쓴다.
local DungeonResultUI = {}

function DungeonResultUI.Init(env)
	local Config, Remotes, create, dungeonFrame, lobbyFrame, makeButton, makeLabel, makePanel = env.Config, env.Remotes, env.create, env.dungeonFrame, env.lobbyFrame, env.makeButton, env.makeLabel, env.makePanel

	local resultPanel = makePanel({
		Size = UDim2.new(0, 460, 0, 340), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.45, 0), Visible = false,
	}, dungeonFrame)
	local resultTitle = makeLabel({
		Size = UDim2.new(1, 0, 0, 56), Position = UDim2.new(0, 0, 0, 12), Font = Enum.Font.GothamBlack, TextSize = 31,
	}, resultPanel)
	-- 결과 칩: 번 골드 / 티켓을 큼직하게 (표처럼 줄글로 나열하지 않는다)
	local function resultChip(xScale, xOffset, color)
		local chip = makeLabel({
			Size = UDim2.new(0.5, -22, 0, 46), Position = UDim2.new(xScale, xOffset, 0, 74), RichText = true, TextSize = 21, Font = Enum.Font.GothamBlack,
			BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(30, 28, 48), TextColor3 = color,
		}, resultPanel)
		create("UICorner", { CornerRadius = UDim.new(0, 12) }, chip)
		create("UIStroke", { Color = color, Thickness = 1.5, Transparency = 0.35 }, chip)
		return chip
	end
	local resultGold = resultChip(0, 14, Color3.fromRGB(255, 220, 110))
	local resultTickets = resultChip(0.5, 8, Color3.fromRGB(220, 170, 255))
	local resultInfo = makeLabel({
		Size = UDim2.new(1, -20, 0, 130), Position = UDim2.new(0, 10, 0, 128), TextSize = 13, RichText = true, TextYAlignment = Enum.TextYAlignment.Top,
	}, resultPanel)
	local resultBack = makeButton({
		Size = UDim2.new(0, 200, 0, 40), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14),
		Text = "Back to Lobby", TextSize = 14,
	}, resultPanel, function()
		Remotes.Dungeon:FireServer("Leave")
		resultPanel:SetAttribute("Keep", nil)
		resultPanel.Visible = false -- (소탕 결과는 던전 안이 아니라서 서버가 돌려보내지 않는다: 창을 직접 닫는다)
	end)

	local resultToken = 0
	local function showResult(result)
		if result.Fever then return end -- 피버 타임은 FeverResultClient 의 황금 결과 카드
		if result.Victory and #(result.Loot or {}) > 0 then return end -- 보스 상자 연출(ChestOpenClient)이 카드 / 골드 / 버튼을 한 화면에 보여 준다 (결과 창을 또 띄우지 않는다)
		resultToken += 1
		local token = resultToken
		resultPanel.Visible = true
		resultTitle.Text = result.Sweep and "⚡ Sweep Complete!" or (result.Victory and "🏆 Dungeon Cleared!" or "💀 Dungeon Failed")
		resultBack.Text = result.Sweep and "Close" or "Back to Lobby"
		resultPanel.Parent = result.Sweep and lobbyFrame or dungeonFrame -- (결과 창은 던전 화면 묶음 안에 있어서 마을에서는 통째로 숨겨져 있었다: 소탕 결과는 마을 화면 묶음으로 옮겨 띄운다)
		resultPanel:SetAttribute("Keep", result.Sweep == true or nil) -- 소탕 결과는 마을에서 뜬다: 구역 갱신이 바로 닫지 않게 표시
		resultTitle.TextColor3 = result.Victory and Color3.fromRGB(255, 220, 90) or Color3.fromRGB(255, 110, 110)
		do -- 번 골드 / 티켓 칩 (세 자리마다 쉼표)
			local goldText = tostring(math.floor(result.Gold or 0)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
			resultGold.Text = "💰 +" .. goldText .. " G"
			resultTickets.Text = "🎫 +" .. tostring(result.Tickets or 0)
		end

		if result.Sweep then -- 소탕: 카운트다운 없이 한 줄 요약 (전리품은 상자 카드로 이미 보여 준다)
			resultInfo.Text = string.format("Depth %d sweep: gold, tickets and boss chest received", result.Depth or 0)
			return
		end
		task.spawn(function()
			for remaining = result.ReturnDelay, 1, -1 do
				if token ~= resultToken or not resultPanel.Visible then return end
				local lootLines = {} -- 승리: 전리품은 상자 연출(ChestOpenClient)의 카드로 이미 보여 줬으니 결과 창에서는 되풀이하지 않는다
				if not result.Victory then
					for _, entry in ipairs(result.Loot or {}) do
						table.insert(lootLines, string.format("<font color='#%s' size='13'>%s</font>", Config.Gear.RarityColors[entry.Rarity]:ToHex(), entry.Text))
					end
				end
				resultInfo.Text = string.format(
					"%s\n%s\n<font size='11' color='#9a9ab8'>Returning to lobby in %ds</font>",
					(result.Victory and "Survived and defeated the boss!" or "You couldn't hold out"),
					#lootLines > 0 and ("<b>📦 Boss Chest</b>\n" .. table.concat(lootLines, "\n")) or "", remaining
				)
				task.wait(1)
			end
		end)
	end

	return {
		Panel = resultPanel,
		Show = showResult,
		Cancel = function() -- (예전 PlayerClient 구역 갱신의 "resultToken += 1; resultPanel.Visible = false" 그대로)
			resultToken += 1
			resultPanel.Visible = false
		end,
	}
end

return DungeonResultUI
