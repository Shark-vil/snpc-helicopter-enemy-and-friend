-- Run from the addon root with LuaJIT.
local function noop() end
GetConVar, AddCSLuaFile, IsValid = noop, noop, function(v) return v ~= nil end
hook = { Add = noop }
function include(path)
	if path == 'apache/server.lua' then dofile('lua/' .. path) end
end

function math.Clamp(n,lo,hi) return math.max(lo,math.min(hi,n)) end
local mt = {
	__index = {Dot = function(a,b) return a.x*b.x + a.y*b.y + a.z*b.z end},
	__add = function(a,b) return Vector(a.x+b.x, a.y+b.y, a.z+b.z) end,
	__sub = function(a,b) return Vector(a.x-b.x, a.y-b.y, a.z-b.z) end,
	__mul = function(a,k) return Vector(a.x*k, a.y*k, a.z*k) end
}
function Vector(x,y,z) return setmetatable({x=x,y=y,z=z}, mt) end

for _, suffix in ipairs({'_friend', ''}) do
	ENT = {}
	dofile('lua/entities/npc_apache_scp_sb' .. suffix .. '/init.lua')
	local phys = {}
	function phys:IsMotionEnabled() return true end
	function phys:GetVelocity() return self.velocity end
	function phys:SetVelocity(v) self.velocity = v end
	function ENT:GetPhysicsObject() return phys end
	function ENT:GetPos() return Vector(0,0,180) end
	ENT.IsPlayerHolding = noop
	local spin = 100
	function phys:IsValid() return true end
	function phys:GetAngleVelocity() return Vector(0,0,spin) end
	function phys:AddAngleVelocity(delta) spin = spin + delta.z end
	local error = -100
	for i = 1, 40 do
		ENT:TurnApacheTowardYaw(error)
		error = error - spin * 0.1
		assert(error <= 0)
	end
	assert(math.abs(error) < 0.1 and math.abs(spin) < 0.1)
	util = {TraceHull = function(t)
		assert(t.filter == ENT)
		if t.endpos.x + t.maxs.x >= 300 then return {Hit=true, HitNormal=Vector(-1,0,0)} end
		if t.endpos.z + t.mins.z <= 0 then return {Hit=true, HitNormal=Vector(0,0,1)} end
		return {Hit=false}
	end}
	phys.velocity = Vector(1300,50,0)
	ENT:CheckFlightClearance()
	assert(phys.velocity.x == 0 and phys.velocity.y == 50)
	phys.velocity = Vector(50,0,-2000)
	ENT:CheckFlightClearance()
	assert(phys.velocity.z == 0 and phys.velocity.x == 50)
	phys.velocity = Vector(50,0,-100)
	ENT:CheckFlightClearance()
	assert(phys.velocity.z == -100)
end

local suspect, actor, wanted = {}, {}, {}
function suspect:IsPlayer() return true end
function suspect:Alive() return true end
ENT.ConstOnly, ENT.ConstTarget = true, suspect
assert(ENT:FindEnemyDan() == suspect)
function ENT:GetActor() return actor end
function actor:GetEnemy() return self.enemy end
function actor:GetData() return {wanted_level=5} end
function actor:HasTeam() return self.ally end
function wanted:HasWanted(ent) return ent == self.target end
bgNPC = {Modules={Get=function() return wanted end}}
function wanted:GetAllWanted()
	return {{target = self.target, level = 5}}
end

-- The wanted list, assigned target and actor enemy list update independently.
wanted.target = suspect
ENT:UpdateEnemy()
assert(ENT.Enemy == suspect and ENT.Alerted)
ENT.ConstTarget, actor.enemy = nil, {}
ENT:UpdateEnemy()
assert(ENT.Enemy == suspect)
actor.ally, actor.enemy = true, nil
ENT:UpdateEnemy()
assert(not ENT.Alerted)
actor.ally, ENT.ConstTarget, wanted.target = false, suspect, nil
ENT:UpdateEnemy()
assert(not ENT.Enemy and not ENT.Alerted)
actor.enemy = {}
ENT:UpdateEnemy()
assert(ENT.Enemy == actor.enemy)
