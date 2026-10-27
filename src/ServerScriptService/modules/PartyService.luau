-- SPDX-License-Identifier: MIT
--
-- Parties of up to four players on one server. The leader invites and kicks, and
-- challenges bosses for the party; when the leader leaves, the longest member leads. A
-- party lasts until its members leave the server.
--
-- Clients learn the parties from player attributes: PartyId (shared by the members),
-- PartyLeader (true on the leader), and PartyOrder (the join order). The Party remote
-- carries the requests ("Invite", "Respond", "Leave", "Kick") and the replies
-- ("Invited", "Notice").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PartyService = {}

PartyService.MaxSize = 4
-- Seconds an invite waits for an answer.
local inviteTime = 30

type Party = { Id: string, Members: { Player } }

local parties: { [string]: Party } = {}
local partyOf: { [Player]: Party } = {}
-- The open invite of each invited player: who sent it, and when it lapses.
local invites: { [Player]: { From: Player, Expires: number } } = {}
local nextId = 0

local remote = ReplicatedStorage.remotes:WaitForChild("Party") :: RemoteEvent

local function notice(player: Player, text: string)
	remote:FireClient(player, "Notice", text)
end

-- Writes the party onto its members' attributes, for the clients.
local function publish(party: Party)
	for i, member in ipairs(party.Members) do
		member:SetAttribute("PartyId", party.Id)
		member:SetAttribute("PartyLeader", i == 1)
		member:SetAttribute("PartyOrder", i)
	end
end

local function clear(player: Player)
	player:SetAttribute("PartyId", nil)
	player:SetAttribute("PartyLeader", nil)
	player:SetAttribute("PartyOrder", nil)
end

local function removeMember(player: Player)
	local party = partyOf[player]
	if not party then
		return
	end
	partyOf[player] = nil
	local index = table.find(party.Members, player)
	if index then
		table.remove(party.Members, index)
	end
	if player.Parent then
		clear(player)
	end
	-- A party of one is no party.
	if #party.Members <= 1 then
		for _, member in ipairs(party.Members) do
			partyOf[member] = nil
			clear(member)
			notice(member, "Your party has disbanded.")
		end
		parties[party.Id] = nil
		return
	end
	publish(party)
	for _, member in ipairs(party.Members) do
		notice(member, `{player.DisplayName} left the party.`)
	end
end

-- PartyService.GetMembers() - get a player's party
-- @player: the player
--
-- Return: the members in join order, leader first, or just the player when alone.
function PartyService.GetMembers(player: Player): { Player }
	local party = partyOf[player]
	return if party then table.clone(party.Members) else { player }
end

-- PartyService.IsLeader() - check whether a player may act for their party
-- @player: the player
--
-- Return: true for a party leader, or a player with no party.
function PartyService.IsLeader(player: Player): boolean
	local party = partyOf[player]
	return party == nil or party.Members[1] == player
end

-- PartyService.AreAllies() - check whether two players share a party
-- @a: a player, or nil
-- @b: a player, or nil
--
-- Return: true when both are players in the same party and not the same player.
function PartyService.AreAllies(a: Player?, b: Player?): boolean
	if not a or not b or a == b then
		return false
	end
	local party = partyOf[a]
	return party ~= nil and partyOf[b] == party
end

-- PartyService.MembersNear() - get a player's party members close to a point
-- @player: the player
-- @position: the point
-- @radius: the distance in studs
--
-- Return: the other members whose living character is within the radius.
function PartyService.MembersNear(player: Player, position: Vector3, radius: number): { Player }
	local found = {}
	for _, member in ipairs(PartyService.GetMembers(player)) do
		local character = member.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			member ~= player
			and root
			and humanoid
			and humanoid.Health > 0
			and (root.Position - position).Magnitude <= radius
		then
			table.insert(found, member)
		end
	end
	return found
end

local function invite(from: Player, target: Player)
	if target == from or not target.Parent then
		return
	end
	if not PartyService.IsLeader(from) then
		notice(from, "Only the party leader can invite.")
		return
	end
	if partyOf[target] then
		notice(from, `{target.DisplayName} is already in a party.`)
		return
	end
	if #PartyService.GetMembers(from) >= PartyService.MaxSize then
		notice(from, "Your party is full.")
		return
	end
	local open = invites[target]
	if open and open.From == from and os.clock() < open.Expires then
		return
	end
	invites[target] = { From = from, Expires = os.clock() + inviteTime }
	remote:FireClient(target, "Invited", from, inviteTime)
	notice(from, `Invited {target.DisplayName}.`)
end

local function respond(player: Player, accept: boolean)
	local open = invites[player]
	invites[player] = nil
	if not open or os.clock() > open.Expires then
		return
	end
	local from = open.From
	if not accept then
		if from.Parent then
			notice(from, `{player.DisplayName} declined your invite.`)
		end
		return
	end
	if not from.Parent or partyOf[player] or not PartyService.IsLeader(from) then
		notice(player, "That invite is no longer open.")
		return
	end

	local party = partyOf[from]
	if not party then
		nextId += 1
		party = { Id = tostring(nextId), Members = { from } }
		parties[party.Id] = party
		partyOf[from] = party
	end
	if #party.Members >= PartyService.MaxSize then
		notice(player, "That party is full.")
		return
	end
	table.insert(party.Members, player)
	partyOf[player] = party
	publish(party)
	for _, member in ipairs(party.Members) do
		notice(member, `{player.DisplayName} joined the party.`)
	end
end

local function kick(from: Player, target: Player)
	local party = partyOf[from]
	if not party or party.Members[1] ~= from or partyOf[target] ~= party or target == from then
		return
	end
	notice(target, "You were removed from the party.")
	removeMember(target)
end

remote.OnServerEvent:Connect(function(player, action, arg)
	if action == "Invite" and typeof(arg) == "Instance" and arg:IsA("Player") then
		invite(player, arg)
	elseif action == "Respond" and type(arg) == "boolean" then
		respond(player, arg)
	elseif action == "Leave" then
		removeMember(player)
	elseif action == "Kick" and typeof(arg) == "Instance" and arg:IsA("Player") then
		kick(player, arg)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	invites[player] = nil
	removeMember(player)
end)

return PartyService
