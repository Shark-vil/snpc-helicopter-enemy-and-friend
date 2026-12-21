local ignorePlayers = GetConVar('ai_ignoreplayers')

function ENT:StartRotorLoop()
	self.LoopSound = CreateSound(self, Sound('npc/attack_helicopter/aheli_rotor_loop1.wav'))
	self.LoopSound:SetSoundLevel(85)
	self.LoopSound:PlayEx(1, 100)
end

function ENT:CanTarget(ent)
	if not IsValid(ent) or ent == self or not isfunction(ent.Health) or ent:Health() <= 0 then
		return false
	end

	local class = ent:GetClass()
	if class == self:GetClass() then return false end

	if ent:IsPlayer() then
		if self.Friendly or not ent:Alive() or (ignorePlayers and ignorePlayers:GetFloat() ~= 0)
			or table.HasValue(self.PlyWhiteUserGroup, ent:GetUserGroup())
			or table.HasValue(self.PlyWhiteSteamID, ent:SteamID())
			or table.HasValue(self.PlyWhiteTeam, ent:Team()) then
			return false
		end
	elseif self.NPCWhiteList and table.HasValue(self.NPCWhiteList, class) then
		return false
	end

	if self.ConstOnly then
		if ent ~= self.ConstTarget then return false end

		local actor = self.GetActor and self:GetActor()
		return not actor or (not actor:HasTeam(ent) and actor:HasEnemy(ent))
	end

	if ent:IsPlayer() then return true end

	local actor = ent.GetActor and ent:GetActor()
	if actor then
		if not self.Friendly then return actor:HasEnemy(self) end
	elseif class == 'npc_apache_scp_sb' or class == 'npc_apache_scp_sb_friend' then
		return true
	elseif ent:IsNPC() and ent:Disposition(self) == D_HT then
		return true
	end

	if not self.Friendly then return false end
	local function HostileTo(ply)
		if actor then
			if not actor:HasEnemy(ply) then return false end
			local body = actor.GetBody and actor:GetBody()
			return not body or (body:GetEnemy() == ply and body:GetDisposition(ply) == D_HT)
		end
		return ent:IsNPC() and ent:Disposition(ply) == D_HT
	end

	if IsValid(self.PlayerHelpID) then
		return HostileTo(self.PlayerHelpID)
	end

	for _, ply in ipairs(player.GetAll()) do
		if HostileTo(ply) then return true end
	end

	return false
end

function ENT:FindEnemyDan()
	local target = self.ConstTarget
	if not self.ConstOnly then
		target = NULL
		local nearest = math.huge
		local origin = self:GetPos()
		for _, candidate in ipairs(ents.FindInSphere(origin, self.FindEnemyRadius)) do
			local distance = origin:DistToSqr(candidate:GetPos())
			if distance < nearest and self:CanTarget(candidate) then
				local trace = util.TraceLine({
					start = origin + Vector(0, 0, -100),
					endpos = candidate:WorldSpaceCenter(),
					filter = self
				})

				local hit = trace.Entity
				if not trace.Hit or hit == candidate
					or (IsValid(hit) and hit:IsVehicle() and hit:GetDriver() == candidate) then
					target = candidate
					nearest = distance
				end
			end
		end
	end

	self.Enemy = self:CanTarget(target) and target or NULL
	self.Alerted = IsValid(self.Enemy)
end

local function ProtectedFromShot(heli, ent)
	return IsValid(ent) and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot())
		and (not IsValid(heli) or not heli:CanTarget(ent))
end

function ENT:FilterShot(trace)
	if ProtectedFromShot(self, trace.Entity) then
		return { damage = false }
	end
end

hook.Add('EntityTakeDamage', 'ApacheProtectNonTargets', function(ent, damage)
	local rocket = damage:GetInflictor()

	if IsValid(rocket) and rocket.ApacheLauncher and ProtectedFromShot(rocket.ApacheLauncher, ent) then
		return true
	end
end)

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

	local diveAngle = Angle(55, phys:GetAngles().y, 0)
	local diveDirection = diveAngle:Forward()
	local diveSpeed, spin = 160, 30
	phys:SetAngles(diveAngle)
	phys:SetAngleVelocity(phys:WorldToLocalVector(Vector(0, 0, spin)))
	phys:SetVelocity(diveDirection * diveSpeed)
	local timerName = 'ApacheCrashDescent' .. self:EntIndex()
	timer.Create(timerName, 0.1, 0, function()
		if not IsValid(self) or self.dead then
			timer.Remove(timerName)
			return
		end
		if hit or not IsValid(phys) then
			timer.Remove(timerName)
			self:BreakableCopter()
			return
		end

		spin = spin + spinIncrease
		diveSpeed = diveSpeed + math.random(3, 10)
		phys:SetAngleVelocity(phys:WorldToLocalVector(Vector(0, 0, spin)))
		phys:SetVelocity(diveDirection * diveSpeed)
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
	if self.warningSound:IsPlaying() then self.warningSound:Stop() end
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
	self.LoopSound:Stop()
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
	bullet.Callback = function(_, trace) return self:FilterShot(trace) end
	self:FireBullets(bullet)
	self:EmitSound('apache/fire.wav', 500, 100)
end

function ENT:TurnApacheTowardYaw(yawDifference)
	if yawDifference >= -0.5 and yawDifference <= 0.5 then
		local phy = self:GetPhysicsObject()
		if phy:IsValid() then phy:AddAngleVelocity(Vector(0, 0, 0)) end
	elseif yawDifference > 5 then
		local phy = self:GetPhysicsObject()
		if phy:IsValid() then phy:AddAngleVelocity(Vector(0, 0, 5)) end
	elseif yawDifference < -5 then
		local phy = self:GetPhysicsObject()
		if phy:IsValid() then phy:AddAngleVelocity(Vector(0, 0, -5)) end
	end
end
