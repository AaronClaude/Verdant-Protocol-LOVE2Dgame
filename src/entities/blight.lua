-- blight.lua  ·  Verdant Protocol
-- Handles blight terrain spread and blight creature AI.
-- Build order: implement terrain spread first, creatures second.

local B = require("src.core.blocks")

local Blight = {}
Blight.__index = Blight

local TILE = 32

-- ── Tuning ────────────────────────────────────────────────────────────────────
local SPREAD_INTERVAL  = 18.0   -- seconds between each spread tick
local SPREAD_CHANCE    = 0.15   -- chance a blight tile converts a neighbour
local SPAWN_INTERVAL   = 30.0   -- seconds between creature spawns
local CREATURE_HP      = 3      -- hits to kill a basic blight creature
local CREATURE_SPEED   = 38     -- pixels per second
local CREATURE_ATTACK  = 6.0    -- seconds between plant attacks
local BLIGHT_START_STAGE = 3    -- wrStage at which blight activates

-- ── Constructor ───────────────────────────────────────────────────────────────

function Blight.new(world, particles, gameState)
    local self       = setmetatable({}, Blight)
    self.world       = world
    self.particles   = particles
    self.gameState   = gameState
    self.creatures   = {}
    self.spreadTimer = SPREAD_INTERVAL
    self.spawnTimer  = SPAWN_INTERVAL
    self.active      = false   -- flips true at wrStage >= BLIGHT_START_STAGE
    self.killCount   = 0
    return self
end

-- ── Terrain ───────────────────────────────────────────────────────────────────

-- Seed initial blight tiles at world edges (called once when blight activates)
function Blight:seedEdges()
    local W = self.world.WORLD_W
    local H = self.world.WORLD_H
    for x = 1, W do
        for y = 1, H do
            local t = self.world:getTile(x, y)
            if (x <= 6 or x >= W-5) and B.BLIGHTABLE[t] then
                self.world:setTile(x, y, B.BLIGHT[t])
            end
        end
    end
end

-- Spread blight one tick: each blight tile tries to corrupt a neighbour
function Blight:spreadTick()
    local W   = self.world.WORLD_W
    local H   = self.world.WORLD_H
    local ops = {}   -- collect changes, apply after scan to avoid cascade

    for y = 1, H do
        for x = 1, W do
            local t = self.world:getTile(x, y)
            if B.IS_BLIGHT[t] and math.random() < SPREAD_CHANCE then
                local dirs = {{1,0},{-1,0},{0,1},{0,-1}}
                local d    = dirs[math.random(#dirs)]
                local nx, ny = x+d[1], y+d[2]
                local nt = self.world:getTile(nx, ny)
                if B.BLIGHTABLE[nt] then
                    table.insert(ops, {x=nx, y=ny, t=B.BLIGHT[nt]})
                end
            end
        end
    end

    for _, op in ipairs(ops) do
        self.world:setTile(op.x, op.y, op.t)
        -- kill any plant sitting on this tile
        -- TODO: plants:killAt(op.x, op.y) when plants reference available
    end

    if #ops > 0 and self.gameState then
        self.gameState:addNotice("Blight is spreading!")
    end
end

-- Cleanse a single tile (called by Sprout Defender or Ashweed spread)
function Blight:cleanseTile(tx, ty)
    local t  = self.world:getTile(tx, ty)
    local lv = B.CLEANSED[t]
    if lv then
        self.world:setTile(tx, ty, lv)
        if self.particles then
            local wx = (tx-1)*TILE + TILE/2
            local wy = (ty-1)*TILE + TILE/2
            self.particles:spawnPlant(wx, wy)
        end
        return true
    end
    return false
end

-- ── Creatures ─────────────────────────────────────────────────────────────────

function Blight:spawnCreature(wx, wy)
    table.insert(self.creatures, {
        x           = wx,
        y           = wy,
        vx          = 0,
        vy          = 0,
        hp          = CREATURE_HP,
        maxHp       = CREATURE_HP,
        target      = nil,   -- {tx, ty} of target plant tile
        state       = "walk",
        attackTimer = CREATURE_ATTACK,
        deathTimer  = 0,
        animTime    = 0,
        onGround    = false,
        w           = 18,
        h           = 20,
    })
end

function Blight:_findCreatureTarget(c, plants)
    if not plants then return nil end
    local cx  = math.floor(c.x / TILE) + 1
    local cy  = math.floor(c.y / TILE) + 1
    local best, bestDist = nil, math.huge
    for _, p in pairs(plants.list) do
        local dx   = p.tx - cx
        local dy   = p.ty - cy
        local dist = dx*dx + dy*dy
        if dist < bestDist then bestDist = dist; best = p end
    end
    return best
end

function Blight:damageCreature(idx, amount)
    local c = self.creatures[idx]
    if not c or c.state == "dead" then return end
    c.hp = c.hp - amount
    if c.hp <= 0 then
        c.state      = "dead"
        c.deathTimer = 0.45
        self.killCount = self.killCount + 1
        if self.particles then
            self.particles:spawn(c.x + c.w/2, c.y + c.h/2,
                {0.55, 0.25, 0.70}, {count=14, kind="star",
                minSpd=80, maxSpd=220, gravity=180, upBias=120})
        end
    end
end

-- ── Update ────────────────────────────────────────────────────────────────────

function Blight:update(dt, plants, turrets)
    -- activate when wrStage threshold reached
    local stage = self.gameState and self.gameState.wrStage or 1
    if not self.active and stage >= BLIGHT_START_STAGE then
        self.active = true
        self:seedEdges()
        if self.gameState then
            self.gameState:addNotice("WARNING: Blight detected at world edges!")
            self.gameState:addNotice("Build walls and turrets to defend your plants.")
        end
    end

    if not self.active then return end

    -- terrain spread
    self.spreadTimer = self.spreadTimer - dt
    if self.spreadTimer <= 0 then
        self.spreadTimer = SPREAD_INTERVAL
        self:spreadTick()
    end

    -- creature spawning
    self.spawnTimer = self.spawnTimer - dt
    if self.spawnTimer <= 0 then
        self.spawnTimer = SPAWN_INTERVAL - (stage - BLIGHT_START_STAGE) * 4
        self.spawnTimer = math.max(self.spawnTimer, 10)
        -- spawn from a random blight tile on the left or right edge
        local side = math.random() < 0.5 and 1 or self.world.WORLD_W
        for y = 1, self.world.WORLD_H do
            local t = self.world:getTile(side, y)
            if B.IS_BLIGHT[t] then
                local wx = (side-1)*TILE
                local wy = (y-1)*TILE
                self:spawnCreature(wx, wy)
                break
            end
        end
    end

    -- update creatures
    for i = #self.creatures, 1, -1 do
        local c = self.creatures[i]
        c.animTime = c.animTime + dt

        if c.state == "dead" then
            c.deathTimer = c.deathTimer - dt
            if c.deathTimer <= 0 then
                table.remove(self.creatures, i)
            end

        elseif c.state == "walk" or c.state == "attack" then
            -- find target plant
            c.target = self:_findCreatureTarget(c, plants)

            if c.target then
                local targetWX = (c.target.tx - 1) * TILE + TILE/2
                local dx       = targetWX - (c.x + c.w/2)
                local dist     = math.abs(dx)

                if dist > TILE * 1.5 then
                    c.state = "walk"
                    c.vx    = (dx > 0) and CREATURE_SPEED or -CREATURE_SPEED
                else
                    c.state = "attack"
                    c.vx    = 0
                    c.attackTimer = c.attackTimer - dt
                    if c.attackTimer <= 0 then
                        c.attackTimer = CREATURE_ATTACK
                        -- TODO: plants:damageAt(c.target.tx, c.target.ty)
                        if self.gameState then
                            self.gameState:addNotice("A plant is under attack!")
                        end
                    end
                end
            else
                -- no plants: wander inward
                c.vx = (c.x > 400) and -CREATURE_SPEED or CREATURE_SPEED
            end

            -- gravity
            c.vy = math.min(c.vy + 700 * dt, 600)
            c.x  = c.x + c.vx * dt
            c.y  = c.y + c.vy * dt

            -- simple ground collision
            local T   = self.world.TILE
            local tx1 = math.floor((c.x + 2)       / T) + 1
            local tx2 = math.floor((c.x + c.w - 2) / T) + 1
            local ty2 = math.floor((c.y + c.h)     / T) + 1
            for tx = tx1, tx2 do
                if self.world:isSolid(tx, ty2) then
                    c.y        = (ty2-1)*T - c.h
                    c.vy       = 0
                    c.onGround = true
                    break
                end
            end
        end
    end
end

-- ── Draw ──────────────────────────────────────────────────────────────────────

function Blight:draw()
    -- Blight tiles are drawn by world.lua draw pass (uses B.COLOR[17/18])
    -- Here we only draw creatures

    for _, c in ipairs(self.creatures) do
        local cx = math.floor(c.x + c.w/2)
        local cy = math.floor(c.y + c.h/2)
        local alpha = (c.state == "dead") and
            math.max(0, c.deathTimer / 0.45) or 1.0

        -- body glow
        local pulse = math.sin(c.animTime * 3) * 0.3 + 0.7
        love.graphics.setColor(0.45, 0.15, 0.60, 0.18 * alpha * pulse)
        love.graphics.circle("fill", cx, cy, 18)

        -- main body
        love.graphics.setColor(0.32, 0.10, 0.42, alpha)
        love.graphics.ellipse("fill", cx, cy, 9, 8)

        -- highlight
        love.graphics.setColor(0.55, 0.25, 0.72, alpha * 0.70)
        love.graphics.ellipse("fill", cx-2, cy-2, 5, 4)

        -- eyes (red, menacing)
        love.graphics.setColor(0.95, 0.15, 0.15, alpha)
        love.graphics.circle("fill", cx-3, cy-1, 2)
        love.graphics.circle("fill", cx+3, cy-1, 2)
        love.graphics.setColor(1, 0.6, 0.6, alpha * 0.8)
        love.graphics.circle("fill", cx-2.5, cy-1.5, 0.8)
        love.graphics.circle("fill", cx+3.5, cy-1.5, 0.8)

        -- hp bar (only when damaged)
        if c.hp < c.maxHp and c.state ~= "dead" then
            local barW = 20
            local barX = cx - barW/2
            local barY = cy - 18
            love.graphics.setColor(0, 0, 0, 0.65)
            love.graphics.rectangle("fill", barX, barY, barW, 4, 2)
            local frac = c.hp / c.maxHp
            love.graphics.setColor(0.85, 0.20, 0.20)
            love.graphics.rectangle("fill", barX, barY, barW * frac, 4, 2)
        end
    end

    love.graphics.setColor(1, 1, 1)
end

-- ── Save / Load ───────────────────────────────────────────────────────────────

function Blight:saveData()
    return {
        active     = self.active,
        killCount  = self.killCount,
        spawnTimer = self.spawnTimer,
        -- creatures are not saved (they respawn naturally)
    }
end

function Blight:loadData(data)
    if not data then return end
    self.active     = data.active     or false
    self.killCount  = data.killCount  or 0
    self.spawnTimer = data.spawnTimer or SPAWN_INTERVAL
end

return Blight