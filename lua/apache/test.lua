-- Run with lua_openscript apache/test.lua on a peaceful single-player map with an Apache.
assert(SERVER and game.SinglePlayer())
local count = 0
for _, heli in ipairs(ents.FindByClass('npc_apache_scp_sb*')) do
	count = count + 1
	local function trace(a, b, expected)
		local tr = util.TraceLine({
			start = heli:LocalToWorld(a),
			endpos = heli:LocalToWorld(b),
			filter = function(ent) return ent == heli end,
			ignoreworld = true,
			mask = MASK_SOLID
		})
		assert((tr.Entity == heli) == expected, tostring(a) .. ' to ' .. tostring(b))
	end

	for _, point in ipairs({{-360, 145}, {-310, 80}, {-265, 54}, {-190, 38}, {-80, 15}, {0, 0}, {110, -35}, {185, -85}}) do
		local x, z = unpack(point)
		trace(Vector(x, -150, z), Vector(x, 150, z), true)
	end
	for _, y in ipairs({-81, -55, 55, 81}) do
		trace(Vector(10, y, -100), Vector(10, y, -26), true)
	end
	trace(Vector(10, 200, -100), Vector(10, 200, 200), false)
	trace(Vector(-320, -100, 160), Vector(-320, 100, 160), false)

	if heli.Friendly and bgNPC and bgNPC.Modules then
		assert(not bgNPC.Modules.Get('wanted'):HasWanted(heli))
		assert(not IsValid(heli.Enemy))
		for _, actor in ipairs(bgNPC.actors) do
			local npc = actor:GetNPC()
			if IsValid(npc) then
				assert(heli:Disposition(npc) ~= D_HT and not heli:CanTarget(npc), tostring(npc))
			end
		end
	end
end
assert(count > 0, 'Spawn an Apache before running this test')
print('Apache checks passed', count)
