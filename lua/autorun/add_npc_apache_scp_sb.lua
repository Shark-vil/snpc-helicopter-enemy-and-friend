sound.Add({
	name = 'pequod_pequod_down_1',
	channel = CHAN_STATIC,
	volume = 1.0,
	level = 130,
	pitch = 100,
	sound = 'apache/pequod_down_1.wav'
})

sound.Add({
	name = 'pequod_pequod_down_2',
	channel = CHAN_STATIC,
	volume = 1.0,
	level = 130,
	pitch = 100,
	sound = 'apache/pequod_down_2.mp3'
})

sound.Add({
	name = 'pequod_target_shoot',
	channel = CHAN_STATIC,
	volume = 1.0,
	level = 130,
	pitch = 100,
	sound = 'apache/target_shoot.mp3'
})

sound.Add({
	name = 'pequod_this_is_pequod_1',
	channel = CHAN_STATIC,
	volume = 1.0,
	level = 130,
	pitch = 100,
	sound = 'apache/this_is_pequod_1.mp3'
})

sound.Add({
	name = 'pequod_this_is_pequod_2',
	channel = CHAN_STATIC,
	volume = 1.0,
	level = 130,
	pitch = 100,
	sound = 'apache/this_is_pequod_2.mp3'
})

sound.Add({
	name = 'pequod_back',
	channel = CHAN_STATIC,
	volume = 1.0,
	level = 130,
	pitch = 100,
	sound = 'apache/back.mp3'
})

sound.Add({
	name = 'pequod_down_sound',
	channel = CHAN_STATIC,
	volume = 0.5,
	level = 130,
	pitch = 100,
	sound = 'apache/down_sound.wav'
})

sound.Add({
	name = 'pequod_marker',
	channel = CHAN_STATIC,
	volume = 1.0,
	level = 130,
	pitch = 100,
	sound = 'apache/marker.mp3'
})

sound.Add({
	name = 'support_helicopter_requested',
	channel = CHAN_STATIC,
	volume = 1.0,
	level = 130,
	pitch = 100,
	sound = 'apache/support_helicopter_requested.mp3'
})

local hostileHelicopter = {
	Name = 'Black Helicopter',
	Class = 'npc_apache_scp_sb',
	Category = 'SCP:CB',
}

local friendlyClass = 'npc_apache_scp_sb_friend'
local friendlyHelicopter = {
	Name = 'Black Helicopter (Friend)',
	Class = friendlyClass,
	Category = 'SCP:CB (Friend)',
}

list.Set('NPC', hostileHelicopter.Class, hostileHelicopter)
list.Set('NPC', friendlyHelicopter.Class, friendlyHelicopter)

local supportCommands = {
	'not helicopter support',
	'not support helicopter',
	'not pequod support',
	'/helicopter support',
	'/support helicopter',
	'/pequod support',
}

local requestWords = { 'нужна', 'требуется', 'запрашиваю', 'need', 'air', 'request' }
local supportWords = { 'огневая', 'поддержка', 'подержка', 'fire', 'support', 'helicopter' }
local airSupportWords = {
	'воздуха', 'поддержка', 'ввертолет', 'вертолета', 'ввертолёт', 'вертолёта',
	'support', 'air', 'request', 'helicopter',
}

local function ContainsKeyword(text, keywords)
	for _, keyword in ipairs(keywords) do
		if text:find(keyword:lower(), 1, true) then return true end
	end
	return false
end

local function RequestSupport(ply)
	for _, helicopter in pairs(ents.GetAll()) do
		if helicopter:GetClass() == friendlyClass and helicopter.Enemy == NULL and not helicopter.PlayerHelp then
			helicopter.PlayerHelp = true
			helicopter.PlayerHelpID = ply
			helicopter.PatrolPoint = ply:GetPos()
			helicopter.HelpPosition = false
			helicopter.PlayerHelpSoundPlay = true
			ply:EmitSound('apache/support_helicopter_requested.mp3')
			ply:SendLua([[chat.AddText(Color(0, 255, 0), 'The helicopter is on the way.')]])
			return
		end
	end

	ply:SendLua([[chat.AddText(Color(255, 0, 0), 'No helicopters are available right now.')]])
end

hook.Add('PlayerSay', 'HOOK.FG.Black.Helicopter.PequodFriendSupport', function(ply, text)
	local message = text:lower()
	if table.HasValue(supportCommands, message)
		or (ContainsKeyword(message, requestWords) and ContainsKeyword(message, supportWords)
			and ContainsKeyword(message, airSupportWords)) then
		RequestSupport(ply)
		return text
	end
end)
