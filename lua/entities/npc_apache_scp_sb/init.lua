AddCSLuaFile('cl_init.lua')
AddCSLuaFile('shared.lua')
AddCSLuaFile('apache/client.lua')
include('shared.lua')
include('apache/server.lua')

local aiDisabled = GetConVar('ai_disabled')

ENT.Alerted = false
ENT.AlertedCurTime = 0
ENT.AlertedCurTimeEnd = -1
ENT.Patrol = true
ENT.PatrolPoint = nil
ENT.FailStep = -1
ENT.FailStepUsed = {}
ENT.FailCurTime = 0
ENT.StartHealth = 650
ENT.PequodDown = false
ENT.State = 0
ENT.Enemy = NULL
ENT.EnemyIsVehicle = false
ENT.dead = false
ENT.DestAlt = 0
ENT.rocket_toggle = false
ENT.cooldownCheck = false
ENT.cooldown = false
ENT.cooldownTime = 3
ENT.shootTime = 10
ENT.EnabledFire = true
ENT.RemoveTimeProps = 30
ENT.Smoke = false
ENT.maxDistance = 1500
ENT.minDistance = 500
ENT.FindEnemyRadius = 7000
ENT.Tilt = false
ENT.ConstTarget = NULL
ENT.ConstOnly = false
ENT.RocketLock = false
ENT.NPCWhiteList = {
	'npc_cpt_scp_guard', 'npc_cpt_scp_ntf', 'npc_cpt_scp_snemtf',
	'SCP_garde', 'SCP_garde_1', 'SCP_garde_2', 'SCP_garde_3',
	'SCP_garde_4', 'SCP_garde_5', 'SCP_garde_6',
	'npc_combine_camera', 'npc_turret_ceiling', 'npc_turret_floor',
}
ENT.PlyWhiteSteamID = {}
ENT.PlyWhiteUserGroup = {}
ENT.PlyWhiteTeam = { TEAM_SCI, TEAM_GUARD }

function ENT:Initialize()
	self:SetModel('models/usmcapachelicopter.mdl')
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:CapabilitiesAdd(CAP_MOVE_FLY)
	self:SetPos(self:GetPos() + Vector(0, 0, 150))
	self.StartHealth = self.StartHealth / 2
	self:SetMaxHealth(self.StartHealth)
	self:SetHealth(self.StartHealth)
	self.Enemy = NULL
	self.LoopSound = CreateSound(self, Sound('npc/attack_helicopter/aheli_rotor_loop1.wav'))
	self.warningSound = CreateSound(self, Sound('apache/lowhealth.mp3'))
	self.pequod_down_sound = CreateSound(self, Sound('pequod_down_sound'))
	self.LoopSound:PlayEx(500, 100)
	self.DestAlt = self:GetPos().z + 500
	local phys = self:GetPhysicsObject()
	if phys:IsValid() then
		phys:Wake()
		phys:EnableGravity(false)
	end
end

function ENT:OnTakeDamage(dmg)
	if self.dead then return end
	local attacker = dmg:GetAttacker()
	if dmg:IsBulletDamage() then
		local class = attacker:GetClass()
		if class ~= 'npc_apache_scp_sb' and class ~= 'npc_apache_scp_sb_friend' and class ~= 'npc_combinegunship' and class ~= 'npc_helicopter' and class ~= 'npc_strider' then
			return
		end
		self:SetHealth(self:Health() - dmg:GetDamage() / 4)
	else
		self:SetHealth(self:Health() - dmg:GetDamage())
	end

	if self.PequodDown then
		self:BreakableCopter()
		return
	end

	if self:CanTarget(attacker) and math.random(0, 100) <= 90 and (dmg:IsExplosionDamage() or dmg:GetDamageType() == DMG_BURN) then
		self.Alerted = true
		self.Enemy = attacker
	end

	if self:Health() <= self.StartHealth / 2 then
		if not self.Smoke then self.Smoke = self:CreateSmoke() end
		if not self.warningSound:IsPlaying() then self.warningSound:PlayEx(1, 100) end
	end

	if self:Health() <= 0 and not self.dead then self:KilledDan(attacker) end
end

function ENT:FailMove()
	local phy = self:GetPhysicsObject()
	if phy:IsValid() then
		local forward1 = self:GetAngles():Forward() * 150
		local forward2 = self:GetAngles():Forward() * 550
		local startpos = self:GetPos() + forward1 - Vector(0, 0, 100)
		local endpos = self:GetPos() + forward2 - Vector(0, 0, -30)
		local forwardTrace = util.TraceLine({
			start = startpos,
			endpos = endpos,
			filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb' then return true end end
		})

		local ceiling = util.TraceLine({
			start = self:GetPos() + Vector(0, 0, 200),
			endpos = self:GetPos() + Vector(0, 0, 500),
			filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb' then return true end end
		})

		if ceiling.Entity ~= NULL then phy:AddVelocity(self:GetAngles():Up() * -40) end
		if forwardTrace.Entity ~= NULL and forwardTrace.Entity:GetClass() == 'worldspawn' then
			phy:AddVelocity(self:GetAngles():Forward() * -50)
			local rightStart = self:GetAngles():Right() * 150
			local rightEnd = self:GetAngles():Right() * 1000
			local rightTrace = util.TraceLine({
				start = self:GetPos() + rightStart - Vector(0, 0, 100),
				endpos = self:GetPos() + rightEnd - Vector(0, 0, 100),
				filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb' then return true end end
			})

			local leftStart = self:GetAngles():Right() * -150
			local leftEnd = self:GetAngles():Right() * -1000
			local leftTrace = util.TraceLine({
				start = self:GetPos() + leftStart - Vector(0, 0, 100),
				endpos = self:GetPos() + leftEnd - Vector(0, 0, 100),
				filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb' then return true end end
			})

			if rightTrace.Entity == NULL and self.FailCurTime < CurTime() and not table.HasValue(self.FailStepUsed, 1) then
				self.FailStep = 1
				self.FailCurTime = CurTime() + 4
				table.insert(self.FailStepUsed, 1)
			elseif leftTrace.Entity == NULL and self.FailCurTime < CurTime() and not table.HasValue(self.FailStepUsed, 2) then
				self.FailStep = 2
				self.FailCurTime = CurTime() + 4
				table.insert(self.FailStepUsed, 2)
			elseif self.FailCurTime < CurTime() and not table.HasValue(self.FailStepUsed, 3) then
				self.FailStep = 3
				self.FailCurTime = CurTime() + 4
				table.insert(self.FailStepUsed, 3)
			end
		elseif forwardTrace.Entity == NULL and self.FailCurTime < CurTime() and self.FailStep ~= -1 then
			self.FailStep = -1
			table.Empty(self.FailStepUsed)
		else
			local rightStart = self:GetAngles():Right() * 150
			local rightEnd = self:GetAngles():Right() * 350
			local rightTrace = util.TraceLine({
				start = self:GetPos() + rightStart - Vector(0, 0, 100),
				endpos = self:GetPos() + rightEnd - Vector(0, 0, 100),
				filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb' then return true end end
			})

			local leftStart = self:GetAngles():Right() * -150
			local leftEnd = self:GetAngles():Right() * -350
			local leftTrace = util.TraceLine({
				start = self:GetPos() + leftStart - Vector(0, 0, 100),
				endpos = self:GetPos() + leftEnd - Vector(0, 0, 100),
				filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb' then return true end end
			})

			if rightTrace.Entity ~= NULL then
				phy:AddVelocity(self:GetAngles():Right() * -50)
			elseif leftTrace.Entity ~= NULL then
				phy:AddVelocity(self:GetAngles():Right() * 50)
			end
		end
	end

	if self.FailStep == 1 then
		phy:AddVelocity(self:GetAngles():Right() * 40)
	elseif self.FailStep == 2 then
		phy:AddVelocity(self:GetAngles():Right() * -40)
	elseif self.FailStep == 3 then
		phy:AddVelocity(self:GetAngles():Up() * 20)
	end
end

function ENT:Think()
	if self.dead then return end
	-- Legacy Background Citizens can switch the actor to an NPC bounding box after spawn.
	if self.ConstOnly and self:GetSolid() == SOLID_BBOX then self:SetSolid(SOLID_VPHYSICS) end
	if self:Health() > 0 and (not aiDisabled or aiDisabled:GetFloat() == 0) then
		if self.ConstOnly then
			self:FindEnemyDan()
		elseif not self:CanTarget(self.Enemy) then
			self.Enemy = NULL
			self.Alerted = false
		end

		if self:WaterLevel() == 1 then
			local phy = self:GetPhysicsObject()
			if phy:IsValid() then phy:AddVelocity(self:GetAngles():Up() * 200) end
			if self.Patrol and self.PatrolPoint ~= nil then self.PatrolPoint = nil end
		elseif self:WaterLevel() >= 2 then
			self:BreakableCopter()
		end

		if self.cooldownCheck == false then
			self.cooldownCheck = true
			if IsValid(self) then
				timer.Simple(self.shootTime, function()
					self.cooldown = true
					if IsValid(self) then
						timer.Simple(self.cooldownTime, function()
							self.cooldownCheck = false
							self.cooldown = false
						end)
					end
				end)
			end
		end

		local phy = self:GetPhysicsObject()
		if phy:IsValid() then
			local velocity = phy:GetVelocity()
			phy:SetAngles(Angle(20, self:GetAngles().y, 0))
			phy:SetVelocity(velocity)
		end

		if self.Alerted and self.AlertedCurTime < CurTime() then
			local tr = util.TraceLine({
				start = self:GetPos() + Vector(0, 0, -100),
				endpos = self.Enemy:GetPos() + Vector(0, 0, self.Enemy:OBBCenter().z),
				filter = self
			})

			if tr.Entity == NULL then
				self.Alerted = false
			elseif tr.Entity == self.Enemy or (IsValid(tr.Entity) and tr.Entity:IsVehicle() and tr.Entity:GetDriver() == self.Enemy) then
				self.AlertedCurTime = CurTime() + 5
			elseif self.AlertedCurTimeEnd == -1 then
				self.AlertedCurTimeEnd = CurTime() + 10
			elseif self.AlertedCurTimeEnd < CurTime() then
				self.AlertedCurTimeEnd = -1
				self.Alerted = false
			end
		elseif not self.Alerted then
			self:FindEnemyDan()
		end

		if self.Enemy ~= NULL then
			local flightDirection = self.Enemy:GetPos() - self:GetPos() + Vector(0, 0, -80)
			local targetAngles = (self.Enemy:GetPos() - self:GetPos() + Vector(0, 0, 80)):Angle()
			local currentAngles = Angle(20, self:GetAngles().y, 0)
			local yawDifference = self:GetAngleDiff(targetAngles.y, currentAngles.y)
			local targetPitch = (self.Enemy:GetPos() - self:GetPos()):Angle().x
			local belowHelicopter = util.TraceLine({
				start = self:GetPos() + Vector(0, 0, -100),
				endpos = self:GetPos() + Vector(0, 0, -700),
			})

			if self.State == 0 and self.cooldown == false then
				local phy = self:GetPhysicsObject()
				if phy:IsValid() then
					local needsLift = belowHelicopter.Entity ~= NULL
					if math.abs(yawDifference) < 60 then phy:ApplyForceCenter(flightDirection * 40) end
					if needsLift then
						phy:AddVelocity(Vector(0, 0, math.random(25, 40)))
						self.PatrolPoint = nil
					end

					self:FailMove()
				end
			elseif self.State >= 1 then
				phy:ApplyForceCenter(flightDirection * -40)
			end

			if self:GetPos():Distance(self.Enemy:GetPos()) < self.maxDistance and self.cooldown == false then
				self:FireApacheCannon(flightDirection)
				local phy = self:GetPhysicsObject()
				if phy:IsValid() then
					if math.random(0, 100) > 10 then
						phy:AddVelocity(self:GetAngles():Up() * math.random(5, 30))
					else
						phy:AddVelocity(self:GetAngles():Up() * -math.random(5, 30))
					end
				end
			elseif not self.RocketLock and math.random(0, 200) <= 10
				and self.cooldown == false and belowHelicopter.Entity == NULL and targetPitch <= 100 then
				self:LaunchApacheRocket(flightDirection)
			elseif targetPitch > 100 then
				local phy = self:GetPhysicsObject()
				if phy:IsValid() then
					if math.random(0, 100) > 10 then
						phy:AddVelocity(self:GetAngles():Up() * math.random(5, 30))
					else
						phy:AddVelocity(self:GetAngles():Up() * -math.random(5, 30))
					end
				end
			end

			self:TurnApacheTowardYaw(yawDifference)
		elseif self.Enemy == NULL and self.Patrol then
			if self.PatrolPoint == nil then
				self.PatrolPoint = Vector(self:GetPos().x + math.random(-3000, 3000), self:GetPos().y + math.random(-3000, 3000), self:GetPos().z + math.random(-3000, 3000))
				if not util.IsInWorld(self.PatrolPoint) then
					self.PatrolPoint = nil
					return
				end
			end

			local objects = ents.FindInSphere(self.PatrolPoint, 1000)
			if table.HasValue(objects, self) then
				self.PatrolPoint = nil
				return
			end

			local flightDirection = self.PatrolPoint - self:GetPos() + Vector(0, 0, -80)
			local targetAngles = (self.PatrolPoint - self:GetPos() + Vector(0, 0, 80)):Angle()
			local currentAngles = Angle(20, self:GetAngles().y, 0)
			local yawDifference = self:GetAngleDiff(targetAngles.y, currentAngles.y)
			local belowHelicopter = util.TraceLine({
				start = self:GetPos() + Vector(0, 0, -100),
				endpos = self:GetPos() + Vector(0, 0, -700),
			})

			local phy = self:GetPhysicsObject()
			if phy:IsValid() then
				local needsLift = belowHelicopter.Entity ~= NULL
				if math.abs(yawDifference) < 60 then phy:ApplyForceCenter(flightDirection * 40) end
				if needsLift then
					phy:AddVelocity(Vector(0, 0, math.random(25, 40)))
				end

				self:FailMove()
			end

			self:TurnApacheTowardYaw(yawDifference)
		end

		if self.DestAlt + 100 > self:GetPos().z then
			local phy = self:GetPhysicsObject()
			if phy:IsValid() then phy:ApplyForceCenter(Vector(0.15, 0, 2) * 5000) end
		elseif self.DestAlt + 100 < self:GetPos().z then
			local phy = self:GetPhysicsObject()
			if phy:IsValid() then phy:ApplyForceCenter(Vector(0.15, 0, -2) * 5000) end
		end
	end
end

function ENT:ActionTransform(target, phy)
	-- Hold the desired position for the helicopter.
	if IsValid(phy) then
		local angle = self:GetAngles()
		local warn = false
		if angle.z < -80 or angle.z > 80 then
			phy:AddVelocity(self:GetAngles():Up() * math.random(30, 50))
			warn = true
			if not self.Tilt then self.Tilt = true end
		end

		if angle.x < -75 or angle.x > 60 then
			phy:AddVelocity(self:GetAngles():Up() * math.random(30, 50))
			warn = true
			if not self.Tilt then self.Tilt = true end
		end

		if not warn and self.Tilt then self.Tilt = false end
		if angle.x < 0 then
			phy:AddAngleVelocity(Vector(0, math.random(6, 16), 0))
		elseif angle.x > 40 then
			phy:AddAngleVelocity(Vector(0, math.random(-6, -16), 0))
		elseif angle.x < 18 then
			phy:AddAngleVelocity(Vector(0, math.random(1, 3), 0))
		elseif angle.x > 23 then
			phy:AddAngleVelocity(Vector(0, math.random(-1, -3), 0))
		end

		if angle.z < -30 then
			phy:AddAngleVelocity(Vector(math.random(10, 30), 0, 0))
		elseif angle.z > 30 then
			phy:AddAngleVelocity(Vector(math.random(-10, -30), 0, 0))
		elseif angle.z < -2 then
			phy:AddAngleVelocity(Vector(math.random(0.5, 1.5), 0, 0))
		elseif angle.z > 2 then
			phy:AddAngleVelocity(Vector(math.random(-0.5, -1.5), 0, 0))
		end
	end

	-- Turning the shooting on or off, depending on the angle
	-- Normalization of the angle of attack of the helicopter
	if IsValid(target) or self.Patrol then
		local targetAngles = Angle(0, 0, 0)
		if self.Patrol and self.PatrolPoint ~= nil then
			targetAngles = (self.PatrolPoint - self:GetPos() + Vector(0, 0, 80)):Angle()
		elseif IsValid(target) then
			targetAngles = (target:GetPos() - self:GetPos() + Vector(0, 0, 80)):Angle()
		end

		local yawDifference = self:GetAngleDiff(targetAngles.y, self:GetAngles().y)
		if yawDifference < 2 and yawDifference > -20 then
			phy:AddAngleVelocity(Vector(0, 0, math.random(-1, -2)))
		elseif yawDifference > -2 and yawDifference < 20 then
			phy:AddAngleVelocity(Vector(0, 0, math.random(1, 2)))
		elseif yawDifference < 20 then
			phy:AddAngleVelocity(Vector(0, 0, math.random(-5, -15)))
		elseif yawDifference > -20 then
			phy:AddAngleVelocity(Vector(0, 0, math.random(5, 15)))
		end
	end
end

function ENT:SelectSchedule()
	if self.Enemy:IsValid() == false then
		self.Enemy = NULL
	elseif self.Enemy:Health(health) <= 0 then
		self.Enemy = NULL
	end

	if self:Health() > 0 and self.cooldown == false then
		local distance = 0
		local enemy_pos = 0
		if self.Enemy:IsValid() == false then
			self.Enemy = NULL
		elseif self.Enemy:Health(health) <= 0 then
			self.Enemy = NULL
		elseif self.Enemy == self then
			self.Enemy = NULL
		end

		if IsValid(self.Enemy) then
			enemy_pos = self.Enemy:GetPos()
			distance = self:GetPos():Distance(enemy_pos)
			if distance > self.maxDistance then
				self.State = 0
			elseif distance < self.maxDistance and distance > self.minDistance then
				self.State = 1
			else
				self.State = 2
			end
		end
	end
end

function ENT:KilledDan(attacker)
	hook.Run('OnNPCKilled', self, attacker, attacker)
	local isBreak = false
	local velocityZAdd = -30
	local velocityAngleZAdd = 80
	self.cooldown = true
	self.cooldownCheck = true
	self.PequodDown = true
	if not self.Smoke then self.Smoke = self:CreateSmoke() end
	if math.random(0, 100) > 80 then
		self:BreakableCopter()
		return
	end

	local timerName = tostring(self:EntIndex()) .. '_copter_break_' .. tostring(CurTime())
	timer.Create(timerName, 0.1, 0, function()
		if self:IsValid() then
			local phy = self:GetPhysicsObject()
			phy:AddAngleVelocity(Vector(0, 0, velocityAngleZAdd))
			velocityAngleZAdd = velocityAngleZAdd + 0.5
			phy:SetVelocity(Vector(0, 0, velocityZAdd))
			velocityZAdd = velocityZAdd - math.random(3, 10)
			local tr = util.TraceLine({
				start = self:GetPos() + Vector(0, 0, -100),
				endpos = self:GetPos() + Vector(0, 0, -160),
			})

			if tr.Entity ~= NULL then isBreak = true end
			if isBreak then
				timer.Remove(timerName)
				self:BreakableCopter()
			end
		elseif self.dead then
			timer.Remove(timerName)
			return
		end
	end)

	self.pequod_down_sound:Play()
	self.pequod_down_sound:PlayEx(0.5, 100)
	-- timer.Simple(6, function()
	-- 	if self.dead then return end
	-- 	if (IsValid(self)) then
	-- 		self:EmitSound('pequod_down_sound')
	-- 		-- timer.Remove(timerName)
	-- 		-- self:BreakableCopter()
	-- 	end
	-- end)
end

function ENT:StopSounds()
	self:StopSound('pequod_down_sound')
end

function ENT:OnRemove()
	self:StopSound('npc/attack_helicopter/aheli_rotor_loop1.wav')
	self.LoopSound:Stop()
	self.warningSound:Stop()
	if self.Smoke then self.Smoke:Remove() end
	self:StopSounds()
	if self.warningSound:IsPlaying() then self.warningSound:Stop() end
end
