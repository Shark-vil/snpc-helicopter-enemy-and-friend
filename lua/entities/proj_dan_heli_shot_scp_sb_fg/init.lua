AddCSLuaFile('cl_init.lua')
AddCSLuaFile('shared.lua')
include('shared.lua')

function ENT:Initialize()
	self.firesound = CreateSound(self, 'weapons/rpg/rocket1.wav')
	self.exploded = false
	self:SetModel('models/weapons/w_missile_launch.mdl')
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	util.SpriteTrail(self, 0, Color(255, 255, 255, 179), false, 12, 1, 4, 1 / (10 + 1) * 0.5, 'trails/smoke.vmt')
	self.dietime = CurTime() + 4
	self.firesound:Play()
	local phys = self:GetPhysicsObject()
	if phys:IsValid() then
		phys:Wake()
		phys:EnableGravity(false)
	end
end

function ENT:OnTakeDamage(dmginfo)
	self:TakePhysicsDamage(dmginfo)
end

local function Explode(self)
	util.BlastDamage(self.Entity, self.Entity, self:GetPos(), 100, 250)
	local effect = EffectData()
	effect:SetOrigin(self:GetPos())
	util.Effect('Explosion', effect)
	self.exploded = true
	self:EmitSound('weapons/explode3.wav')
	self.firesound:Stop()
end

function ENT:PhysicsCollide()
	if self.exploded == false then Explode(self) end
end

function ENT:Think()
	if self.dietime < CurTime() then Explode(self) end
	if self.exploded == true then self:Remove() end
	self:NextThink(CurTime())
	return true
end
