function ENT:StartRotorLoop()
	self.LoopSound = CreateSound(self, Sound('npc/attack_helicopter/aheli_rotor_loop1.wav'))
	if not self.LoopSound then return end
	self.LoopSound:SetSoundLevel(85)
	self.LoopSound:PlayEx(1, 100)
end

-- The police actor can change combat enemies between updates of ConstTarget.
function ENT:AssignedTarget()
	local actor = self.GetActor and self:GetActor()
	if not actor then return self.ConstTarget end

	local wanted = bgNPC and bgNPC.Modules and bgNPC.Modules.Get('wanted')
	local level = actor:GetData().wanted_level
	if wanted and level then
		local playerTarget
		for _, record in ipairs(wanted:GetAllWanted()) do
			local target = record.target
			if record.level >= level and IsValid(target) and target:IsPlayer()
				and target:Alive() and not actor:HasTeam(target) then
				if target == self.Enemy then return target end
				if not playerTarget or target == self.ConstTarget then playerTarget = target end
			end
		end
		if playerTarget then return playerTarget end
	end

	local enemy = actor:GetEnemy()
	if IsValid(enemy) then return enemy end
	local target = self.ConstTarget
	if IsValid(target) and not actor:HasTeam(target) and (not wanted or wanted:HasWanted(target)) then
		return target
	end
end

function ENT:ResetEnemy()
	local firstPlayer = self.Friendly and player.GetAll()[1]
	if self.Friendly and not firstPlayer then return end

	for _, npc in pairs(ents.FindByClass('npc_*')) do
		-- Background Citizens owns its actors' relationships.
		if npc:GetClass() ~= self:GetClass() and npc:IsNPC() and not (npc.GetActor and npc:GetActor()) then
			local disposition
			if self.Friendly then
				disposition = npc:Disposition(firstPlayer)
			else
				disposition = table.HasValue(self.NPCWhiteList, npc:GetClass()) and D_LI or D_HT
			end
			if disposition == D_HT or disposition == D_LI then
				npc:AddEntityRelationship(self, disposition, 100)
			end
		end
	end
end

local function IsEnemy(heli, candidate)
	if candidate:IsNPC() then
		local actor = candidate.GetActor and candidate:GetActor()
		if actor then return heli:IsActorHostile(actor) end
		return candidate:Disposition(heli) == D_HT
	end
	return not heli.Friendly and candidate:IsPlayer() and candidate:Alive()
		and GetConVarNumber('ai_ignoreplayers') == 0
		and not table.HasValue(heli.PlyWhiteUserGroup, candidate:GetUserGroup())
		and not table.HasValue(heli.PlyWhiteSteamID, candidate:SteamID())
		and not table.HasValue(heli.PlyWhiteTeam, candidate:Team())
end

function ENT:FindEnemyDan()
	if not self.Friendly and self.ConstOnly then
		local target = self:AssignedTarget()
		self.Alerted = IsValid(target)
		self.Enemy = self.Alerted and target or NULL
		if self.Alerted then return target end
		return
	end

	local opposite = self.Friendly and 'npc_apache_scp_sb' or 'npc_apache_scp_sb_friend'
	local origin = self:GetPos()
	local target, nearest = NULL, math.huge
	for _, candidate in pairs(ents.FindInSphere(origin, self.FindEnemyRadius)) do
		if IsValid(candidate) and candidate:GetClass() ~= self:GetClass() then
			if not self.Friendly and candidate:IsVehicle() then
				local driver = candidate:GetDriver()
				if IsValid(driver) and driver:IsPlayer() and driver:Alive() then
					self.Enemy = driver
					self.Alerted = true
					return true
				end
			end
			if candidate:GetClass() == opposite then
				self.Enemy = candidate
				self.Alerted = true
				return true
			end
			if IsEnemy(self, candidate) then
				local trace = util.TraceLine({
					start = origin - Vector(0, 0, 100),
					endpos = candidate:GetPos() + Vector(0, 0, candidate:OBBCenter().z),
					filter = function(ent)
						if self.Friendly then
							if not ent:IsNPC() or ent:GetClass() == self:GetClass() then return end
						elseif not ent:IsNPC() and not (ent:IsPlayer() and ent:Alive()) then
							return
						end
						self.Alerted = true
						return true
					end
				})
				if IsValid(trace.Entity) then
					local distance = origin:Distance(candidate:GetPos())
					if distance < nearest then
						target, nearest = candidate, distance
					end
				end
			end
		end
	end
	self.Enemy = target
end

function ENT:UpdateEnemy()
	if not self.Friendly and self.ConstOnly and self.GetActor and self:GetActor() then
		self:FindEnemyDan()
	elseif self.Alerted and self.AlertedCurTime < CurTime() then
		local trace = util.TraceLine({
			start = self:GetPos() - Vector(0, 0, 100),
			endpos = self.Enemy:GetPos() + Vector(0, 0, self.Enemy:OBBCenter().z),
			filter = function(ent)
				if not IsValid(ent) or ent:GetClass() == self:GetClass() then return end
				if ent:IsVehicle() then
					if not IsValid(ent:GetDriver()) then return end
					self.Enemy = ent:GetDriver()
					return true
				end
				return ent:IsNPC() or (not self.Friendly and ent:IsPlayer() and ent:Alive())
			end
		})
		if trace.Entity == NULL then
			self.Alerted = false
		elseif trace.Entity == self.Enemy then
			self.AlertedCurTime = CurTime() + 5
		elseif self.AlertedCurTimeEnd == -1 then
			self.AlertedCurTimeEnd = CurTime() + 10
		elseif self.AlertedCurTimeEnd < CurTime() then
			self.AlertedCurTimeEnd = -1
			self.Alerted = false
		end
	elseif not self.Alerted and not self.PequodBack then
		self:ResetEnemy()
		self:FindEnemyDan()
	end
end

local function ProtectedFromShot(heli, ent)
	if not IsValid(heli) or not IsValid(ent) then return false end
	if heli.ConstOnly and heli.GetActor and heli:GetActor() then
		return ent ~= heli.Enemy and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot())
	end
	local actor = ent.GetActor and ent:GetActor()
	return actor and ent ~= heli.Enemy and not actor:HasEnemy(heli)
end

hook.Add('EntityTakeDamage', 'ApacheProtectNonTargets', function(ent, damage)
	local rocket = damage:GetInflictor()
	if IsValid(rocket) and rocket.ApacheLauncher and ProtectedFromShot(rocket.ApacheLauncher, ent) then
		return true
	end
end)

function ENT:CheckFlightClearance()
	if self.dead or self.PequodDown or self:IsPlayerHolding() then return end
	local phys = self:GetPhysicsObject()
	if not IsValid(phys) or not phys:IsMotionEnabled() then return end
	local velocity = phys:GetVelocity()

	-- Sweep the fuselage along actual travel, including sideways drift.
	local pos = self:GetPos()
	local obstacle = util.TraceHull({
		start = pos,
		endpos = pos + velocity * 0.1,
		mins = Vector(-220, -220, -160),
		maxs = Vector(220, 220, 110),
		filter = self,
		mask = MASK_SOLID_BRUSHONLY
	})
	if obstacle.StartSolid then
		-- The clearance hull can overlap a nearby wall after spawning or a physgun drop.
		obstacle = util.TraceLine({
			start = pos,
			endpos = pos + velocity * 0.1 + velocity:GetNormalized() * 220,
			filter = self,
			mask = MASK_SOLID_BRUSHONLY
		})
	end
	if obstacle.Hit and not obstacle.StartSolid then
		local normal = obstacle.HitNormal
		local approach = velocity:Dot(normal)
		if approach < 0 then
			velocity = velocity - normal * approach
			phys:SetVelocity(velocity)
		end
	end
end

function ENT:Touch(ent)
	if ent:GetClass() == 'npc_grenade_rocket' then
		self:TakeDamage(200, ent)
		return
	end

	if self.State == 0 then ent:TakeDamage(100, self) end
end

function ENT:StartCrashDescent(spinIncrease)
	local phys = self:GetPhysicsObject()
	if not IsValid(phys) then
		self:BreakableCopter()
		return
	end

	local hit = false
	self:AddCallback('PhysicsCollide', function()
		hit = true
	end)

	local fallSpeed, spin = -30, 80
	local timerName = 'ApacheCrashDescent' .. self:EntIndex()
	timer.Create(timerName, 0.1, 0, function()
		if not IsValid(self) or self.dead then
			timer.Remove(timerName)
			return
		end
		local ground = util.TraceLine({
			start = self:GetPos() - Vector(0, 0, 100),
			endpos = self:GetPos() - Vector(0, 0, 160),
			filter = self
		})
		if hit or ground.Hit or not IsValid(phys) then
			timer.Remove(timerName)
			self:BreakableCopter()
			return
		end

		phys:AddAngleVelocity(Vector(0, 0, spin))
		spin = spin + spinIncrease
		phys:SetVelocity(Vector(0, 0, fallSpeed))
		fallSpeed = fallSpeed - math.random(3, 10)
	end)
end

function ENT:GetAngleDiff(angle1, angle2)
	local result = angle1 - angle2
	if result < -180 then result = result + 360 end
	if result > 180 then result = result - 360 end
	return result
end

function ENT:HasLOS()
	if self.Enemy == NULL then return false end

	local trace = util.TraceLine({
		start = self:GetPos(),
		endpos = self.Enemy:GetPos(),
		filter = self,
	})
	return trace.HitWorld == false
end

function ENT:CreateSmoke()
	local smoke = ents.Create('env_smokestack')
	smoke:SetPos(self:GetPos())
	smoke:SetAngles(self:GetAngles() + Angle(-90, 0, 0))
	smoke:SetKeyValue('InitialState', '1')
	smoke:SetKeyValue('WindAngle', '0 0 0')
	smoke:SetKeyValue('WindSpeed', '0')
	smoke:SetKeyValue('rendercolor', '170 170 170')
	smoke:SetKeyValue('renderamt', '170')
	smoke:SetKeyValue('SmokeMaterial', 'particle/smokesprites_0001.vmt')
	smoke:SetKeyValue('BaseSpread', '2')
	smoke:SetKeyValue('SpreadSpeed', '2')
	smoke:SetKeyValue('Speed', '50')
	smoke:SetKeyValue('StartSize', '10')
	smoke:SetKeyValue('EndSize', '150')
	smoke:SetKeyValue('roll', '10')
	smoke:SetKeyValue('Rate', '15')
	smoke:SetKeyValue('JetLength', '70')
	smoke:SetKeyValue('twist', '5')
	smoke:Spawn()
	smoke:SetParent(self.Entity)
	smoke:Activate()
	return smoke
end

function ENT:BreakableCopter()
	self.dead = true
	if self.Smoke then
		self.Smoke:Remove()
		self.Smoke = nil
	end

	self:StopSounds()
	if self.warningSound and self.warningSound:IsPlaying() then self.warningSound:Stop() end
	local body = ents.Create('prop_physics')
	body:SetModel('models/apgb/helicopter_brokenpiece_06_body.mdl')
	body:SetPos(self:GetPos())
	body:SetAngles(self:GetAngles())
	local fire = ents.Create('env_fire_trail')
	fire:SetPos(body:GetPos() + Vector(0, 0, 50))
	fire:SetParent(body)
	body:Spawn()
	fire:Spawn()
	body:SetSkin(self:GetSkin())
	body:SetColor(self:GetColor())
	body:SetMaterial(self:GetMaterial())
	if self.EnabledFire then body:Ignite(math.Rand(8, 10), 0) end
	timer.Simple(self.RemoveTimeProps, function() if IsValid(body) then body:Remove() end end)
	local debrisEffect = EffectData()
	debrisEffect:SetStart(body:GetPos())
	debrisEffect:SetOrigin(body:GetPos())
	debrisEffect:SetScale(50)
	util.Effect('Explosion', debrisEffect)
	util.Effect('grenade_explosion_01', debrisEffect)
	util.Effect('HelicopterMegaBomb', debrisEffect)
	util.Effect('cball_explode', debrisEffect)
	timer.Simple(0.5, function()
		if IsValid(body) then
			debrisEffect:SetStart(body:GetPos())
			debrisEffect:SetOrigin(body:GetPos())
			util.Effect('Explosion', debrisEffect)
			util.Effect('grenade_explosion_01', debrisEffect)
			util.Effect('HelicopterMegaBomb', debrisEffect)
			util.Effect('cball_explode', debrisEffect)
			util.BlastDamage(body, body, body:GetPos(), 300, 300)
		end
	end)

	timer.Simple(0.7, function()
		if IsValid(body) then
			debrisEffect:SetStart(body:GetPos())
			debrisEffect:SetOrigin(body:GetPos())
			util.Effect('Explosion', debrisEffect)
			util.Effect('grenade_explosion_01', debrisEffect)
			util.Effect('HelicopterMegaBomb', debrisEffect)
			util.Effect('cball_explode', debrisEffect)
			util.BlastDamage(body, body, body:GetPos(), 300, 300)
		end
	end)

	util.BlastDamage(body, body, body:GetPos(), 300, 300)
	local cockpit = ents.Create('prop_physics')
	cockpit:SetModel('models/apgb/helicopter_brokenpiece_04_cockpit.mdl')
	cockpit:SetPos(self:LocalToWorld(Vector(100, 0, 0)))
	cockpit:SetAngles(self:GetAngles())
	cockpit:Spawn()
	cockpit:SetSkin(self:GetSkin())
	cockpit:SetColor(self:GetColor())
	cockpit:SetMaterial(self:GetMaterial())
	if self.EnabledFire then cockpit:Ignite(math.Rand(8, 10), 0) end
	timer.Simple(self.RemoveTimeProps, function() if IsValid(cockpit) then cockpit:Remove() end end)
	timer.Simple(1, function()
		if IsValid(cockpit) then
			debrisEffect:SetStart(cockpit:GetPos())
			debrisEffect:SetOrigin(cockpit:GetPos())
			util.Effect('Explosion', debrisEffect)
			util.Effect('grenade_explosion_01', debrisEffect)
			util.Effect('HelicopterMegaBomb', debrisEffect)
			util.Effect('cball_explode', debrisEffect)
			util.BlastDamage(cockpit, cockpit, cockpit:GetPos(), 300, 300)
		end
	end)

	local pilot = ents.Create('prop_ragdoll')
	pilot:SetModel('models/player/ct_sas.mdl')
	pilot:SetPos(cockpit:GetPos() + Vector(-50, 0, 0))
	pilot:SetCollisionGroup(COLLISION_GROUP_WORLD)
	pilot:SetColor(Color(150, 150, 150, 255))
	pilot:Spawn()
	if self.EnabledFire then pilot:Ignite(self.RemoveTimeProps, 0) end
	timer.Simple(self.RemoveTimeProps, function() if IsValid(pilot) then pilot:Remove() end end)
	local copilot = ents.Create('prop_ragdoll')
	copilot:SetModel('models/player/ct_sas.mdl')
	copilot:SetPos(cockpit:GetPos() + Vector(50, 0, 0))
	copilot:SetCollisionGroup(COLLISION_GROUP_WORLD)
	copilot:SetColor(Color(150, 150, 150, 255))
	copilot:Spawn()
	if self.EnabledFire then copilot:Ignite(self.RemoveTimeProps, 0) end
	timer.Simple(self.RemoveTimeProps, function() if IsValid(copilot) then copilot:Remove() end end)
	local tail = ents.Create('prop_physics')
	tail:SetModel('models/apgb/helicopter_brokenpiece_05_tailfan.mdl')
	tail:SetPos(self:LocalToWorld(Vector(-100, 0, 0)))
	tail:SetAngles(self:GetAngles())
	tail:Spawn()
	tail:SetSkin(self:GetSkin())
	tail:SetColor(self:GetColor())
	tail:SetMaterial(self:GetMaterial())
	timer.Simple(self.RemoveTimeProps, function() if IsValid(tail) then tail:Remove() end end)
	if self.EnabledFire then tail:Ignite(math.Rand(8, 10), 0) end
	local cameraShake = ents.Create('env_shake')
	cameraShake:SetPos(self:GetPos())
	cameraShake:SetKeyValue('amplitude', '8')
	cameraShake:SetKeyValue('radius', '4000')
	cameraShake:SetKeyValue('duration', '0.75')
	cameraShake:SetKeyValue('frequency', '128')
	cameraShake:Fire('StartShake', 0, 0)
	timer.Simple(self.RemoveTimeProps, function() if IsValid(tail) then cameraShake:Remove() end end)
	local crashEffect = EffectData()
	crashEffect:SetStart(self:GetPos())
	crashEffect:SetOrigin(self:GetPos())
	crashEffect:SetScale(500)
	if self.LoopSound then self.LoopSound:Stop() end
	util.Effect('HelicopterMegaBomb', crashEffect)
	util.Effect('ThumperDust', crashEffect)
	self:StopSound('npc/attack_helicopter/aheli_rotor_loop1.wav')
	self:Remove()
end

function ENT:LaunchApacheRocket(direction)
	direction:Normalize()
	local rocket = ents.Create('proj_dan_heli_shot_scp_sb_fg')
	rocket.ApacheLauncher = self
	if self.rocket_toggle == true then
		rocket:SetPos(self:LocalToWorld(Vector(150, 40, -20)))
		self.rocket_toggle = false
	else
		rocket:SetPos(self:LocalToWorld(Vector(150, -40, -20)))
		self.rocket_toggle = true
	end

	rocket:SetAngles(direction:Angle())
	rocket:Activate()
	rocket:Spawn()
	local phy = rocket:GetPhysicsObject()
	if phy:IsValid() then phy:ApplyForceCenter(direction * 7500) end
end

function ENT:FireApacheCannon(direction)
	direction:Normalize()
	local bullet = {}
	bullet.Num = 4
	bullet.Src = self:GetPos() + self:GetForward() * 150
	bullet.Damage = math.random(5, 15)
	bullet.Force = 200
	bullet.Tracer = 1
	bullet.Spread = Vector(12 / 90, 12 / 90, 0)
	bullet.Dir = direction
	bullet.Callback = function(_, trace)
		if ProtectedFromShot(self, trace.Entity) then return { damage = false } end
	end
	self:FireBullets(bullet)
	self:EmitSound('apache/fire.wav', 500, 100)
end

function ENT:TurnApacheTowardYaw(yawDifference)
	local phys = self:GetPhysicsObject()
	if not phys:IsValid() then return end

	-- Brake the existing spin as the nose approaches the target.
	local rate = math.Clamp(yawDifference * 3, -60, 60)
	phys:AddAngleVelocity(Vector(0, 0, rate - phys:GetAngleVelocity().z))
end
