-- PartyUI (StarterPlayer > StarterPlayerScripts 안의 ModuleScript, 이름: PartyUI)
-- (12-05) PlayerClient 에서 떼어 낸 로비의 파티 창 + 초대 창 (파일 크기 한도 200,000자: PlayerClient 가 90% 에 닿았다).
--   동작 / 화면 / 문구는 예전 그대로다. PlayerClient 가 쓰던 값을 Init(env) 로 받는다.
local PartyUI = {}

function PartyUI.Init(env)
	local Config, GREEN, Players, RED, Remotes, clearChildren, create, gui, lobbyFrame, makeButton, makeLabel, makePanel, player = env.Config, env.GREEN, env.Players, env.RED, env.Remotes, env.clearChildren, env.create, env.gui, env.lobbyFrame, env.makeButton, env.makeLabel, env.makePanel, env.player

	local partyPanel = makePanel({
		Name = "PartyPanel", Size = UDim2.new(0, 270, 0, 420),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
	}, lobbyFrame)

	local partyTitle = makeLabel({
		Name = "PartyTitle", Text = "Party (1/1)", -- (12-03) 처음부터 제목 글자를 넣는다: 파티 정보가 안 오면 기본값 "Label" 이 폰 파티 버튼에 그대로 보였다
		Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 0, 8),
		Font = Enum.Font.GothamBlack, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left,
	}, partyPanel)

	local memberList = create("Frame", {
		Size = UDim2.new(1, -20, 0, 140), Position = UDim2.new(0, 10, 0, 40), BackgroundTransparency = 1,
	}, partyPanel)
	create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, memberList)

	local leaveButton = makeButton({
		Size = UDim2.new(1, -20, 0, 30), Position = UDim2.new(0, 10, 0, 186),
		Text = "Leave Party", BackgroundColor3 = RED,
	}, partyPanel, function()
		Remotes.Party:FireServer("Leave")
	end)

	makeLabel({
		Size = UDim2.new(1, -20, 0, 22), Position = UDim2.new(0, 10, 0, 224),
		Text = "Lobby Players (Invite)", Font = Enum.Font.GothamBold, TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(190, 190, 210),
	}, partyPanel)

	local playerList = create("ScrollingFrame", {
		Size = UDim2.new(1, -20, 1, -256), Position = UDim2.new(0, 10, 0, 248),
		BackgroundTransparency = 1, BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
	}, partyPanel)
	create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, playerList)

	local partyData = nil

	local function isPartyLeaderOrSolo()
		return partyData == nil or partyData.Leader == player.UserId
	end

	local function refreshParty()
		local count = partyData and #partyData.Members or 1
		partyTitle.Text = string.format("Party (%d/%d)", count, Config.Party.MaxSize)

		clearChildren(memberList)
		if partyData then
			for index, member in ipairs(partyData.Members) do
				local row = makePanel({ Size = UDim2.new(1, 0, 0, 30), LayoutOrder = index, BackgroundColor3 = Color3.fromRGB(36, 39, 58) }, memberList)
				local isLeader = member.UserId == partyData.Leader
				local target = Players:GetPlayerByUserId(member.UserId)
				local level = target and target:GetAttribute("WeaponLevel") or 0
				makeLabel({
					Size = UDim2.new(1, -60, 1, 0), Position = UDim2.new(0, 8, 0, 0),
					Text = string.format("%s%s  (+%d)", isLeader and "👑 " or "", member.Name, level),
					TextXAlignment = Enum.TextXAlignment.Left, TextSize = 12,
				}, row)
				if partyData.Leader == player.UserId and member.UserId ~= player.UserId then
					makeButton({
						Size = UDim2.new(0, 48, 0, 22), Position = UDim2.new(1, -52, 0.5, -11),
						Text = "Kick", TextSize = 10, BackgroundColor3 = RED,
					}, row, function()
						Remotes.Party:FireServer("Kick", member.UserId)
					end)
				end
			end
		else
			makeLabel({
				Size = UDim2.new(1, 0, 0, 40), Text = "No party yet.\nInvite someone below!",
				TextSize = 12, TextColor3 = Color3.fromRGB(190, 190, 210),
			}, memberList)
		end
		leaveButton.Visible = partyData ~= nil

		clearChildren(playerList)
		local canInvite = isPartyLeaderOrSolo() and (not partyData or #partyData.Members < Config.Party.MaxSize)
		local order = 0
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player and other:GetAttribute("Zone") == "Lobby" then
				order += 1
				local inParty = (other:GetAttribute("PartyId") or 0) ~= 0
				local row = makePanel({ Size = UDim2.new(1, 0, 0, 30), LayoutOrder = order, BackgroundColor3 = Color3.fromRGB(36, 39, 58) }, playerList)
				makeLabel({
					Size = UDim2.new(1, -64, 1, 0), Position = UDim2.new(0, 8, 0, 0),
					Text = string.format("%s  (+%d)", other.DisplayName, other:GetAttribute("WeaponLevel") or 0),
					TextXAlignment = Enum.TextXAlignment.Left, TextSize = 12,
				}, row)
				if inParty then
					makeLabel({
						Size = UDim2.new(0, 56, 1, 0), Position = UDim2.new(1, -60, 0, 0),
						Text = "In party", TextSize = 10, TextColor3 = Color3.fromRGB(150, 150, 170),
					}, row)
				elseif canInvite then
					makeButton({
						Size = UDim2.new(0, 48, 0, 22), Position = UDim2.new(1, -52, 0.5, -11),
						Text = "Invite", TextSize = 10, BackgroundColor3 = GREEN,
					}, row, function()
						Remotes.Party:FireServer("Invite", other.UserId)
					end)
				end
			end
		end
	end

	local partyRefreshQueued = false
	local function queuePartyRefresh()
		if partyRefreshQueued then return end
		partyRefreshQueued = true
		task.defer(function()
			partyRefreshQueued = false
			refreshParty()
		end)
	end

	do -- (이 구역의 지역 변수는 아래에서 쓰지 않는다: 맨 바깥 지역 변수 200개 한도 여유를 만들려고 블록으로 감쌌다)
	local watched = {}
	local function watchPlayer(other)
		if watched[other] then return end
		watched[other] = true
		other:GetAttributeChangedSignal("Zone"):Connect(queuePartyRefresh)
		other:GetAttributeChangedSignal("PartyId"):Connect(queuePartyRefresh)
		other:GetAttributeChangedSignal("WeaponLevel"):Connect(queuePartyRefresh)
	end

	for _, other in ipairs(Players:GetPlayers()) do
		watchPlayer(other)
	end
	Players.PlayerAdded:Connect(function(other)
		watchPlayer(other)
		queuePartyRefresh()
	end)
	Players.PlayerRemoving:Connect(function(other)
		watched[other] = nil
		queuePartyRefresh()
	end)

	end -- (지역 변수 범위 블록 끝)
	local invitePanel = makePanel({
		Size = UDim2.new(0, 340, 0, 100),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 160),
		Visible = false,
	}, gui)
	do -- (이 구역의 지역 변수는 아래에서 쓰지 않는다: 맨 바깥 지역 변수 200개 한도 여유를 만들려고 블록으로 감쌌다)
	local inviteLabel = makeLabel({
		Size = UDim2.new(1, -20, 0, 44), Position = UDim2.new(0, 10, 0, 6),
		Font = Enum.Font.GothamBold, TextSize = 14,
	}, invitePanel)
	local pendingInvite = nil

	local function closeInvite(decline)
		if pendingInvite and decline then
			Remotes.Party:FireServer("Decline", pendingInvite.UserId)
		end
		pendingInvite = nil
		invitePanel.Visible = false
	end

	makeButton({
		Size = UDim2.new(0, 140, 0, 36), Position = UDim2.new(0, 20, 1, -46),
		Text = "Accept", BackgroundColor3 = GREEN,
	}, invitePanel, function()
		if pendingInvite then
			Remotes.Party:FireServer("Accept", pendingInvite.UserId)
		end
		closeInvite(false)
	end)
	makeButton({
		Size = UDim2.new(0, 140, 0, 36), Position = UDim2.new(1, -160, 1, -46),
		Text = "Decline", BackgroundColor3 = RED,
	}, invitePanel, function()
		closeInvite(true)
	end)

	Remotes.Party.OnClientEvent:Connect(function(action, a, b)
		if action == "State" then
			partyData = a
			queuePartyRefresh()
		elseif action == "Invite" then
			local invite = { UserId = a, Name = b }
			pendingInvite = invite
			inviteLabel.Text = string.format("%s invited you to a party!", b)
			invitePanel.Visible = true
			task.delay(Config.Party.InviteTimeout, function()
				if pendingInvite == invite then
					closeInvite(false)
				end
			end)
		end
	end)


	makeLabel({
		Name = "ControlsHint", Size = UDim2.new(0, 760, 0, 40), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -78),
		Text = "North: Dungeon Gate · West: Training Dummy · Far East: Hunting Field   |   Q Dash · F Blade Bloom · C First Aid · V Deadeye · R Auto-Attack · Y Sets · T Stats · P Pets · I Menu · M Music · H Help",
		TextSize = 12, TextColor3 = Color3.fromRGB(220, 220, 235), TextStrokeTransparency = 0.5, TextWrapped = true,
	}, lobbyFrame)

	end -- (지역 변수 범위 블록 끝)

	return { QueuePartyRefresh = queuePartyRefresh, InvitePanel = invitePanel }
end

return PartyUI
