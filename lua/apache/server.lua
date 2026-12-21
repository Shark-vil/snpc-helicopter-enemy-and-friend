function ENT:CanTarget(ent)
	if not IsValid(ent) or ent == self or ent:Health() <= 0 then return false end

	local class = ent:GetClass()
	if class == self:GetClass() then return false end
	if ent:IsPlayer() then
		if self.Friendly or not ent:Alive() or GetConVarNumber("ai_ignoreplayers") ~= 0
			or table.HasValue(self.PlyWhiteUserGroup, ent:GetUserGroup())
			or table.HasValue(self.PlyWhiteSteamID, ent:SteamID())
			or table.HasValue(self.PlyWhiteTeam, ent:Team()) then return false end
	elseif self.NPCWhiteList and table.HasValue(self.NPCWhiteList, class) then
		return false
	end

	if self.ConstOnly then
		if ent ~= self.ConstTarget then return false end
		local actor = self.GetActor and self:GetActor()
		return not actor or (not actor:HasTeam(ent) and actor:HasEnemy(ent))
	end

	if class == "npc_apache_scp_sb" or class == "npc_apache_scp_sb_friend" then return true end
	if ent:IsPlayer() then return true end

	local actor = ent.GetActor and ent:GetActor()
	if actor then
		if actor:HasEnemy(self) then return true end
	elseif ent:IsNPC() and ent:Disposition(self) == D_HT then
		return true
	end

	if not self.Friendly then return false end
	local function HostileTo(ply)
		if actor then return actor:HasEnemy(ply) end
		return ent:IsNPC() and ent:Disposition(ply) == D_HT
	end
	if IsValid(self.PlayerHelpID) then return HostileTo(self.PlayerHelpID) end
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
				if not trace.Hit or trace.Entity == candidate
					or (IsValid(trace.Entity) and trace.Entity:IsVehicle() and trace.Entity:GetDriver() == candidate) then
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

hook.Add("EntityTakeDamage", "ApacheProtectNonTargets", function(ent, damage)
	local rocket = damage:GetInflictor()
	if IsValid(rocket) and rocket.ApacheLauncher and ProtectedFromShot(rocket.ApacheLauncher, ent) then
		return true
	end
end)
