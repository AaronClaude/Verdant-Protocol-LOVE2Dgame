-- turrets.lua  ·  Verdant Protocol
-- Laser turrets placed as tiles. Powered by Energy Cells.
-- Auto-targets and fires at blight creatures within range.

local B = require("src.core.blocks")

local Turrets = {}
Turrets.__index = Turrets

local TILE = 32

-- ── Tuning ────────────────────────────────────────────────────────────────────
local TURRET_RANGE    = 8      -- tile radius
local TURRET_FIRERATE = 2.0    -- seconds between shots
local TURRET_DAMAGE   = 1      -- damage per shot
local TURRET_MAX_FUEL = 90     -- shots per full tank (3 energy cells × 30)
local LASER_DURATION  = 0.12   -- seconds the beam is visible

-- ── Constructor ───────────────────────────────────────────────────────────────

function Turrets.new(world, particles, gameState)
    local self      = setmetatable({}, Turrets)
    self.world      = world
    self.particles  = particles
    self.gameState  = gameState
    self.list       = {}   -- keyed by "tx,ty"
    return self
end

local function key(tx, ty) return tx .. "," .. ty end

-- ── Placement ─────────────────────────────────────────────────────────────────

function Turrets:place(tx, ty)
    local k = key(tx, ty)
    if self.list[k] then return false end
    self.list[k] = {
        tx          = tx,
        ty          = ty,
        fuel        = 0,
        cooldown    = 0,
        laserTimer  = 0,
        laserTarget = nil,   -- {wx, wy}
        active      = false,
    }
    return true
end

function Turrets:remove(tx, ty)
    self.list[key(tx, ty)] = nil
end

function Turrets:addFuel(tx, ty, cells)
    local t = self.list[key(tx, ty)]
    if not t then return false end
    t.fuel = math.min(t.fuel + cells * 30, TURRET_MAX_FUEL)
    if self.gameState then
        self.gameState:addNotice("Turret refueled: " .. t.fuel .. " shots remaining.")
    end
    return true
end

function Turrets:getFuel(tx, ty)
    local t = self.list[key(tx, ty)]
    return t and t.fuel or 0
end

-- ── Update ────────────────────────────────────────────────────────────────────

function Turrets:update(dt, blight)
    for _, turret in pairs(self.list) do
        turret.cooldown   = math.max(0, turret.cooldown   - dt)
        turret.laserTimer = math.max(0, turret.laserTimer - dt)
        turret.active     = turret.fuel > 0

        if turret.active and turret.cooldown <= 0 and blight then
            -- find nearest creature in range
            local twx    = (turret.tx - 1) * TILE + TILE/2
            local twy    = (turret.ty - 1) * TILE + TILE/2
            local best, bestDist = nil, math.huge

            for i, c in ipairs(blight.creatures) do
                if c.state ~= "dead" then
                    local dx   = (c.x + c.w/2) - twx
                    local dy   = (c.y + c.h/2) - twy
                    local dist = math.sqrt(dx*dx + dy*dy)
                    if dist <= TURRET_RANGE * TILE and dist < bestDist then
                        bestDist = dist
                        best     = {idx=i, wx=c.x+c.w/2, wy=c.y+c.h/2}
                    end
                end
            end

            if best then
                -- fire
                turret.cooldown    = TURRET_FIRERATE
                turret.laserTimer  = LASER_DURATION
                turret.laserTarget = {wx=best.wx, wy=best.wy}
                turret.fuel        = turret.fuel - 1

                blight:damageCreature(best.idx, TURRET_DAMAGE)

                if self.particles then
                    self.particles:spawn(best.wx, best.wy,
                        {0.35, 0.90, 1.0},
                        {count=6, kind="circle", minSz=1, maxSz=3,
                         minSpd=40, maxSpd=120, gravity=80, upBias=60})
                end

                if turret.fuel <= 0 and self.gameState then
                    self.gameState:addNotice("Turret out of fuel! Craft Energy Cells.")
                end
            end
        end
    end
end

-- ── Draw ──────────────────────────────────────────────────────────────────────

function Turrets:draw()
    local T = TILE

    for _, turret in pairs(self.list) do
        local px  = (turret.tx - 1) * T
        local py  = (turret.ty - 1) * T
        local cx  = px + T/2
        local cy  = py + T/2
        local now = love.timer.getTime()

        -- base platform
        love.graphics.setColor(0.22, 0.18, 0.35)
        love.graphics.rectangle("fill", px+3, py+T-10, T-6, 10, 3)

        -- turret body
        local bc = turret.active and {0.18, 0.52, 0.72} or {0.22, 0.22, 0.30}
        love.graphics.setColor(bc[1], bc[2], bc[3])
        love.graphics.ellipse("fill", cx, cy, 10, 9)

        -- barrel (points right for now — TODO: rotate toward last target)
        love.graphics.setColor(bc[1]*0.7, bc[2]*0.7, bc[3]*0.7)
        love.graphics.rectangle("fill", cx, cy-2, 14, 4, 2)

        -- active glow
        if turret.active then
            local pulse = math.sin(now * 3) * 0.3 + 0.7
            love.graphics.setColor(0.25, 0.75, 1.0, 0.15 * pulse)
            love.graphics.circle("fill", cx, cy, 18)
            -- lens dot
            love.graphics.setColor(0.45, 0.95, 1.0, pulse)
            love.graphics.circle("fill", cx+12, cy, 3)
        end

        -- fuel bar (tiny, above turret)
        do
            local barW = T - 6
            local barX = px + 3
            local barY = py + 2
            love.graphics.setColor(0, 0, 0, 0.60)
            love.graphics.rectangle("fill", barX, barY, barW, 4, 2)
            local frac = turret.fuel / TURRET_MAX_FUEL
            local fr   = 0.20 + frac * 0.10
            local fg   = 0.55 + frac * 0.35
            love.graphics.setColor(fr, fg, 0.25)
            love.graphics.rectangle("fill", barX, barY, barW * frac, 4, 2)
        end

        -- laser beam
        if turret.laserTimer > 0 and turret.laserTarget then
            local alpha = turret.laserTimer / LASER_DURATION
            local tx2   = turret.laserTarget.wx
            local ty2   = turret.laserTarget.wy

            -- outer beam
            love.graphics.setColor(0.25, 0.78, 1.0, alpha * 0.55)
            love.graphics.setLineWidth(4)
            love.graphics.line(cx + 14, cy, tx2, ty2)

            -- core beam
            love.graphics.setColor(0.80, 0.95, 1.0, alpha * 0.90)
            love.graphics.setLineWidth(1.5)
            love.graphics.line(cx + 14, cy, tx2, ty2)
            love.graphics.setLineWidth(1)

            -- impact flash
            love.graphics.setColor(0.35, 0.90, 1.0, alpha * 0.70)
            love.graphics.circle("fill", tx2, ty2, 5 + alpha * 4)
            love.graphics.setColor(1, 1, 1, alpha * 0.60)
            love.graphics.circle("fill", tx2, ty2, 2)
        end
    end

    love.graphics.setColor(1, 1, 1)
end

-- ── Save / Load ───────────────────────────────────────────────────────────────

function Turrets:saveData()
    local out = {}
    for k, t in pairs(self.list) do
        out[k] = {tx=t.tx, ty=t.ty, fuel=t.fuel}
    end
    return out
end

function Turrets:loadData(data)
    if not data then return end
    self.list = {}
    for k, d in pairs(data) do
        self.list[k] = {
            tx          = d.tx,
            ty          = d.ty,
            fuel        = d.fuel or 0,
            cooldown    = 0,
            laserTimer  = 0,
            laserTarget = nil,
            active      = (d.fuel or 0) > 0,
        }
    end
end

return Turrets