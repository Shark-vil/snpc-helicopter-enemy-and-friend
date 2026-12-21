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
ENT.Friendly = true
ENT.StartHealth = 650
ENT.PequodDown = false
ENT.State = 0
ENT.Enemy = NULL
ENT.PequodBack = false
ENT.EnemyIsVehicle = false
ENT.dead = false
ENT.DestAlt = 0
ENT.PlayerHelp = false
ENT.PlayerHelpID = NULL
ENT.PlayerHelpSoundPlay = false
ENT.rocket_toggle = false
ENT.cooldownCheck = false
ENT.cooldown = false
ENT.HelpPosition = false
ENT.cooldownTime = 3
ENT.shootTime = 10
ENT.EnabledFire = true
ENT.RemoveTimeProps = 30
ENT.Smoke = false
ENT.maxDistance = 1000
ENT.minDistance = 300
ENT.FindEnemyRadius = 7000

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
	self.LoopSound:PlayEx(1, 100)
	self.warningSound = CreateSound(self, Sound('apache/lowhealth.mp3'))
	self.pequod_pequod_down_1 = CreateSound(self, Sound('pequod_pequod_down_1'))
	self.pequod_pequod_down_2 = CreateSound(self, Sound('pequod_pequod_down_2'))
	self.pequod_target_shoot = CreateSound(self, Sound('pequod_target_shoot'))
	self.pequod_this_is_pequod_1 = CreateSound(self, Sound('pequod_this_is_pequod_1'))
	self.pequod_this_is_pequod_2 = CreateSound(self, Sound('pequod_this_is_pequod_2'))
	self.pequod_back = CreateSound(self, Sound('pequod_back'))
	self.pequod_down_sound = CreateSound(self, Sound('pequod_down_sound'))
	self.pequod_marker = CreateSound(self, Sound('pequod_marker'))
	self.DestAlt = self:GetPos().z + 500
	local phys = self:GetPhysicsObject()
	if phys:IsValid() then
		phys:Wake()
		phys:EnableGravity(false)
	end
end

function ENT:OnTakeDamage(dmg)
	if self.dead then return end
	if dmg:IsBulletDamage() then
		local class = dmg:GetAttacker():GetClass()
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

	if self:CanTarget(dmg:GetAttacker()) and math.random(0, 100) <= 90 and (dmg:IsExplosionDamage() or dmg:GetDamageType() == DMG_BURN) then
		self.Alerted = true
		self.Enemy = dmg:GetAttacker()
	end

	if self:Health() <= self.StartHealth / 2 then
		if not self.Smoke then self.Smoke = self:CreateSmoke() end
		if not self.warningSound:IsPlaying() then self.warningSound:PlayEx(1, 100) end
	end

	if self:Health() <= 0 and not self.dead then
		self:KilledDan()
	elseif self:Health() <= 75 and not self.PequodBack and self.PlayerHelp then
		self.PlayerHelp = false
		self.PlayerHelpID = NULL
		self.Enemy = NULL
		self.pequod_back:Play()
		self.pequod_back:PlayEx(1, 100)
		timer.Simple(5, function()
			if not IsValid(self) then return end
			self.pequod_back:Stop()
		end)

		self.PequodBack = true
		self.PatrolPoint = self:GetAngles():Forward() * -5000
		timer.Simple(15, function()
			if not IsValid(self) then return end
			self.PequodBack = true
			self.PatrolPoint = nil
		end)
		return
	end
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
			filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb_friend' then return true end end
		})

		local ceiling = util.TraceLine({
			start = self:GetPos() + Vector(0, 0, 200),
			endpos = self:GetPos() + Vector(0, 0, 500),
			filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb_friend' then return true end end
		})

		if ceiling.Entity ~= NULL then phy:AddVelocity(self:GetAngles():Up() * -40) end
		if forwardTrace.Entity ~= NULL and forwardTrace.Entity:GetClass() == 'worldspawn' then
			phy:AddVelocity(self:GetAngles():Forward() * -50)
			local rightStart = self:GetAngles():Right() * 150
			local rightEnd = self:GetAngles():Right() * 1000
			local rightTrace = util.TraceLine({
				start = self:GetPos() + rightStart - Vector(0, 0, 100),
				endpos = self:GetPos() + rightEnd - Vector(0, 0, 100),
				filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb_friend' then return true end end
			})

			local leftStart = self:GetAngles():Right() * -150
			local leftEnd = self:GetAngles():Right() * -1000
			local leftTrace = util.TraceLine({
				start = self:GetPos() + leftStart - Vector(0, 0, 100),
				endpos = self:GetPos() + leftEnd - Vector(0, 0, 100),
				filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb_friend' then return true end end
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
				filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb_friend' then return true end end
			})

			local leftStart = self:GetAngles():Right() * -150
			local leftEnd = self:GetAngles():Right() * -350
			local leftTrace = util.TraceLine({
				start = self:GetPos() + leftStart - Vector(0, 0, 100),
				endpos = self:GetPos() + leftEnd - Vector(0, 0, 100),
				filter = function(ent) if ent:GetClass() ~= 'npc_apache_scp_sb_friend' then return true end end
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
		phy:AddVelocity(self:GetAngles():Up() * 100)
	end
end

function ENT:Think()
	if self.dead then return end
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
			if not self.PequodBack then self:FindEnemyDan() end
		end

		if self.PlayerHelpSoundPlay and self.PlayerHelpID ~= NULL and self:GetPos():Distance(self.PlayerHelpID:GetPos()) <= 2000 then
			self.pequod_marker:Play()
			self.pequod_marker:PlayEx(1, 100)
			timer.Simple(20, function()
				if not IsValid(self) then return end
				self.pequod_marker:Stop()
			end)

			self.PlayerHelpSoundPlay = false
			self.HelpPosition = true
		elseif self.PlayerHelpSoundPlay and self.PlayerHelpID ~= NULL and self:GetPos():Distance(self.PlayerHelpID:GetPos()) <= 5000 then
			if math.random(0, 1) == 1 then
				self.pequod_this_is_pequod_1:Play()
				self.pequod_this_is_pequod_1:PlayEx(1, 100)
				timer.Simple(20, function()
					if not IsValid(self) then return end
					self.pequod_this_is_pequod_1:Stop()
				end)
			else
				self.pequod_this_is_pequod_2:Play()
				self.pequod_this_is_pequod_2:PlayEx(1, 100)
				timer.Simple(20, function()
					if not IsValid(self) then return end
					self.pequod_this_is_pequod_2:Stop()
				end)
			end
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

			if math.abs(yawDifference) < 50
				and self:GetPos():Distance(self.Enemy:GetPos()) < self.maxDistance
				and self.cooldown == false and targetPitch <= 100 then
				if not self.pequod_target_shoot:IsPlaying() then
					self.pequod_target_shoot:Play()
					self.pequod_target_shoot:PlayEx(1, 100)
					timer.Simple(math.random(10, 20), function()
						if not IsValid(self) then return end
						self.pequod_target_shoot:Stop()
					end)
				end

				self:FireApacheCannon(flightDirection)
				if math.random(0, 200) <= 2 and self.cooldown == false then
					self:LaunchApacheRocket(flightDirection)
				end
			elseif math.abs(yawDifference) < 30 and math.random(0, 200) <= 25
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

			if self.PlayerHelp and self.HelpPosition then
				self.PlayerHelpID = NULL
				self.PlayerHelp = false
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

function ENT:SelectSchedule()
	if self.Enemy:IsValid() == false then
		self.Enemy = NULL
	elseif self.Enemy:Health(health) <= 0 then
		self.Enemy = NULL
	end

	if self:Health() > 0 and self.cooldown == false then
		local haslos = self:HasLOS()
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
				self.State = 1
			end
		end
	end
end

function ENT:KilledDan()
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

	if math.random(0, 1) == 1 then
		self.pequod_pequod_down_1:Play()
		self.pequod_pequod_down_1:PlayEx(1, 100)
	else
		self.pequod_pequod_down_2:Play()
		self.pequod_pequod_down_2:PlayEx(1, 100)
	end

	local timerName = tostring(self:EntIndex()) .. '_copter_break_' .. tostring(CurTime())
	timer.Create(timerName, 0.1, 0, function()
		if self:IsValid() then
			local phy = self:GetPhysicsObject()
			phy:AddAngleVelocity(Vector(0, 0, velocityAngleZAdd))
			velocityAngleZAdd = velocityAngleZAdd + 1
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
	-- 		self.pequod_down_sound:Play()
	-- 		-- timer.Remove(timerName)
	-- 		-- self:BreakableCopter()
	-- 	end
	-- end)
end

function ENT:StopSounds()
	self.pequod_pequod_down_1:Stop()
	self.pequod_pequod_down_2:Stop()
	self.pequod_target_shoot:Stop()
	self.pequod_this_is_pequod_1:Stop()
	self.pequod_this_is_pequod_2:Stop()
	self.pequod_back:Stop()
	self.pequod_down_sound:Stop()
	self.pequod_marker:Stop()
	self.LoopSound:Stop()
	self.warningSound:Stop()
end

function ENT:OnRemove()
	self:StopSound('npc/attack_helicopter/aheli_rotor_loop1.wav')
	if self.Smoke then self.Smoke:Remove() end
	self:StopSounds()
end
