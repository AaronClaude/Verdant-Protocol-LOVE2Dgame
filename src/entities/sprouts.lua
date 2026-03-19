-- sprouts.lua  ·  Verdant Protocol (short chat bubbles above head)
local B = require("src.core.blocks")

local Sprouts = {}
Sprouts.__index = Sprouts

local TILE        = 32
local SPEED       = 62
local MAX_SPROUTS = 6
local GRAVITY     = 700

local JUMP_WALL    = -430
local JUMP_TRAVEL  = -380
local JUMP_ACQUIRE = -390
local JUMP_IDLE    = -195
local JUMP_STUCK   = -520

local JUMP_INTERVAL = 1.2

local JOB = {IDLE="idle", WATERER="waterer", HARVESTER="harvester", DEFENDER="defender"}

local JOB_COLOR = {
    idle      = {0.7,  0.9,  0.5},
    waterer   = {0.3,  0.7,  1.0},
    harvester = {1.0,  0.75, 0.2},
    defender  = {1.0,  0.50, 0.18},
}
local JOB_LABEL = {
    idle      = "Idle",
    waterer   = "Waterer",
    harvester = "Harvester",
    defender  = "Defender",
}

-- ── Constructor ──────────────────────────────────────────────────────────────

function Sprouts.new(world, particles, gameState)
    local self      = setmetatable({}, Sprouts)
    self.world      = world
    self.particles  = particles
    self.gameState  = gameState
    self.plants     = nil
    self.list       = {}
    self.hasHatched = false
    self.nearSprout = nil
    return self
end

function Sprouts:setPlants(plants)
    self.plants = plants
end

-- ── Helpers ───────────────────────────────────────────────────────────────────

local function isOnGround(s, world)
    local T   = world.TILE
    local x1  = math.floor((s.x + 2)         / T) + 1
    local x2  = math.floor((s.x + s.w - 2)   / T) + 1
    for probe = 1, 6 do
        local row = math.floor((s.y + s.h + probe) / T) + 1
        for tx = x1, x2 do
            if world:isSolid(tx, row) then return true end
        end
    end
    return false
end

local function isAgainstWall(s, world)
    local T   = world.TILE
    local txL = math.floor((s.x - 3) / T) + 1
    local txR = math.floor((s.x + s.w + 2) / T) + 1
    local ty1 = math.floor((s.y + 4) / T) + 1
    local ty2 = math.floor((s.y + s.h - 4) / T) + 1
    for ty = ty1, ty2 do
        if world:isSolid(txL, ty) or world:isSolid(txR, ty) then return true end
    end
    return false
end

-- ── Spawn ─────────────────────────────────────────────────────────────────────

function Sprouts:_spawn(wx, wy, job, name)
    if #self.list >= MAX_SPROUTS then return nil end
    local s = {
        x             = wx - 7,
        y             = wy - 28,
        vx            = 0,
        vy            = 0,
        onGround      = false,
        job           = job or JOB.IDLE,
        activeJob     = job or JOB.IDLE,   -- resolved each tick by _findTarget
        name          = name or ("Sprout " .. tostring(#self.list + 1)),
        wanderTimer   = math.random(2, 4),
        wanderDir     = 0,
        actionTimer   = 0,
        actionCooldown= 1.8,
        bobTime       = math.random() * math.pi * 2,
        glowTime      = math.random() * math.pi * 2,
        w             = 14,
        h             = 14,
        targetPlant   = nil,
        prevTarget    = nil,
        jumpTimer     = JUMP_INTERVAL,
        exclamTimer   = 0,
        exclamScale   = 0,
        spawnScale    = 0.0,
        spawnDur      = 0.45,
        spawnElapsed  = 0.0,
        stuckTimer         = 0,
        wallJumpCooldown   = 0,

        -- NEW: chat bubble
        chatText   = "",
        chatTimer  = 0,
    }
    table.insert(self.list, s)
    return s
end

function Sprouts:hatchFirst(wx, wy)
    if self.hasHatched then return end
    self.hasHatched = true
    local s = self:_spawn(wx, wy, JOB.WATERER, "Pip")
    if s and self.particles then
        self.particles:spawn(wx, wy, {0.3, 0.95, 0.55}, {count=22, kind="star", minSz=2, maxSz=7, minSpd=55, maxSpd=220, gravity=90, upBias=140})
        self.particles:spawnGlow(wx, wy)
    end
    s.chatText  = "Hi CASS!"
    s.chatTimer = 3.0
end

function Sprouts:buyNew(wx, wy)
    if #self.list >= MAX_SPROUTS then return false end
    local s = self:_spawn(wx, wy, JOB.WATERER)
    if s and self.particles then
        self.particles:spawn(wx, wy, {0.3, 0.95, 0.55}, {count=16, kind="star", minSz=2, maxSz=5, minSpd=50, maxSpd=170, gravity=90, upBias=110})
        self.particles:spawnGlow(wx, wy)
    end
    s.chatText  = "Hi CASS!"
    s.chatTimer = 3.0
    return true
end

-- Save / Load
function Sprouts:saveData()
    local clean = {}
    for _, s in ipairs(self.list) do
        table.insert(clean, {
            x=s.x, y=s.y, job=s.job, name=s.name,
            wanderTimer=s.wanderTimer, actionCooldown=s.actionCooldown,
            bobTime=s.bobTime, glowTime=s.glowTime, w=s.w, h=s.h,
        })
    end
    return {list=clean, hasHatched=self.hasHatched}
end

function Sprouts:loadData(data)
    if not data then return end
    self.hasHatched = data.hasHatched or false
    self.list = {}
    for _, d in ipairs(data.list or {}) do
        table.insert(self.list, {
            x=d.x or 0, y=d.y or 0, vx=0, vy=0, onGround=false,
            job=d.job or JOB.IDLE, activeJob=d.job or JOB.IDLE,
            wanderTimer=d.wanderTimer or 2, wanderDir=0,
            actionTimer=0, actionCooldown=d.actionCooldown or 1.8,
            bobTime=math.random()*math.pi*2, glowTime=math.random()*math.pi*2,
            w=d.w or 14, h=d.h or 14,
            targetPlant=nil, prevTarget=nil,
            jumpTimer=JUMP_INTERVAL, exclamTimer=0, exclamScale=0,
            spawnScale=1.0, spawnDur=0, spawnElapsed=1.0,
            stuckTimer=0, wallJumpCooldown=0,
            chatText="", chatTimer=0,
        })
    end
end

function Sprouts:getCount() return #self.list end
function Sprouts:atMax()    return #self.list >= MAX_SPROUTS end

function Sprouts:interactNearest()
    local s = self.nearSprout
    if not s then return nil end
    if     s.job == JOB.IDLE      then s.job = JOB.WATERER
    elseif s.job == JOB.WATERER   then s.job = JOB.HARVESTER
    elseif s.job == JOB.HARVESTER then s.job = JOB.DEFENDER
    else                               s.job = JOB.IDLE
    end
    s.activeJob   = s.job
    s.targetPlant = nil
    s.prevTarget  = nil
    s.jumpTimer   = JUMP_INTERVAL
    return s.job
end

function Sprouts:_findTarget(s)
    if not self.plants or s.job == JOB.IDLE then
        s.activeJob = JOB.IDLE
        return nil
    end

    -- Defender: look for blight tiles to cleanse near current position
    if s.job == JOB.DEFENDER then
        s.activeJob = JOB.DEFENDER
        local stx   = math.floor((s.x + s.w/2) / TILE) + 1
        local sty   = math.floor((s.y + s.h/2) / TILE) + 1
        local best, bestDist = nil, math.huge
        for dy = -6, 6 do
            for dx = -6, 6 do
                local tx = stx + dx
                local ty = sty + dy
                local t  = self.world:getTile(tx, ty)
                if B.IS_BLIGHT and B.IS_BLIGHT[t] then
                    local dist = dx*dx + dy*dy
                    if dist < bestDist then
                        bestDist = dist
                        best = {tx=tx, ty=ty}
                    end
                end
            end
        end
        -- return a fake "plant-like" target table so movement code works
        if best and bestDist < 64 then return best end
        -- fallback: if no blight, auto-switch to waterer behaviour
        s.activeJob = JOB.WATERER
    end

    -- Count what's available across all plants
    local seedsNeedWater = 0
    local fruitsReady    = 0
    for _, p in pairs(self.plants.list) do
        if not p.mature then seedsNeedWater = seedsNeedWater + 1 end
        if p.mature and p.hasFruit then fruitsReady = fruitsReady + 1 end
    end

    -- Resolve activeJob: honour preference but fall back when nothing to do
    if s.activeJob == JOB.WATERER or s.job == JOB.WATERER then
        if seedsNeedWater > 0 then
            s.activeJob = JOB.WATERER
        elseif fruitsReady > 0 then
            s.activeJob = JOB.HARVESTER
        else
            s.activeJob = JOB.IDLE
        end
    elseif s.job == JOB.HARVESTER then
        if fruitsReady > 0 then
            s.activeJob = JOB.HARVESTER
        elseif seedsNeedWater > 0 then
            s.activeJob = JOB.WATERER
        else
            s.activeJob = JOB.IDLE
        end
    end

    if s.activeJob == JOB.IDLE then return nil end

    local stx = math.floor((s.x + s.w/2) / TILE) + 1
    local sty = math.floor((s.y + s.h/2) / TILE) + 1
    local best, bestDist = nil, math.huge

    for _, p in pairs(self.plants.list) do
        local relevant = false
        if s.activeJob == JOB.WATERER then
            relevant = not p.mature and (not p.tendedBy or p.tendedBy == "waterer") and p.waterCount < 3
        elseif s.activeJob == JOB.HARVESTER then
            relevant = p.mature and p.hasFruit
        end
        if relevant then
            local dx   = p.tx - stx
            local dy   = (p.ty - 1) - sty
            local dist = dx*dx + dy*dy
            if dist < bestDist then bestDist = dist; best = p end
        end
    end
    if best and bestDist < 2500 then return best end
    return nil
end

function Sprouts:_doJob(s)
    if not self.plants then return end
    local tx = math.floor((s.x + s.w/2) / TILE) + 1
    local ty = math.floor((s.y + s.h/2) / TILE) + 1
    local aj = s.activeJob or s.job

    if aj == JOB.DEFENDER then
        -- cleanse adjacent blight tiles
        local cleansed = false
        for dy = -1, 1 do
            for dx = -1, 1 do
                local t = self.world:getTile(tx+dx, ty+dy)
                if B.IS_BLIGHT and B.IS_BLIGHT[t] then
                    local lv = B.CLEANSED and B.CLEANSED[t]
                    if lv then
                        self.world:setTile(tx+dx, ty+dy, lv)
                        if self.particles then
                            local wx = (tx+dx-1)*TILE + TILE/2
                            local wy = (ty+dy-1)*TILE + TILE/2
                            self.particles:spawnPlant(wx, wy)
                        end
                        cleansed = true
                    end
                end
            end
        end
        if cleansed and self.gameState then
            self.gameState:addNotice("Sprout cleansed blight!")
        end
        return
    end

    if aj == JOB.WATERER then
        self.plants:tryClaim(tx, ty, "waterer")
        self.plants:waterNearby(tx, ty)
    elseif aj == JOB.HARVESTER then
        self.plants:tryClaim(tx, ty, "harvester")
        self.plants:harvestNearby(tx, ty)
    end
end

-- ── Physics (unchanged) ──────────────────────────────────────────────────────

function Sprouts:_moveAndCollide(s, dt)
    local world = self.world
    local T     = world.TILE
    s.wallJumpCooldown = math.max(0, s.wallJumpCooldown - dt)

    s.x = s.x + s.vx * dt
    local tx1 = math.floor(s.x / T) + 1
    local tx2 = math.floor((s.x + s.w - 1) / T) + 1
    local ty1 = math.floor((s.y + 2) / T) + 1
    local ty2 = math.floor((s.y + s.h - 2) / T) + 1

    for ity = ty1, ty2 do
        for itx = tx1, tx2 do
            if world:isSolid(itx, ity) then
                if s.vx > 0 then s.x = (itx-1)*T - s.w else s.x = itx * T end
                s.vx = 0

                local onGround = isOnGround(s, world)
                if s.targetPlant and s.wallJumpCooldown <= 0 then
                    local targetPY = (s.targetPlant.ty - 1) * TILE + TILE / 2
                    local myY      = s.y + s.h / 2
                    if targetPY < myY - 15 then s.vy = JUMP_WALL - 110 else s.vy = JUMP_WALL end
                    local myTX = math.floor((s.x + s.w/2) / T) + 1
                    local kick = (s.targetPlant.tx > myTX) and 1 or -1
                    s.vx = kick * 85
                    s.wallJumpCooldown = 0.25
                elseif (onGround or s.vy >= -20) and s.wallJumpCooldown <= 0 then
                    s.vy = JUMP_WALL
                    s.wallJumpCooldown = 0.18
                end
                return
            end
        end
    end

    s.y = s.y + s.vy * dt
    s.onGround = false
    local sx1 = math.floor((s.x + 2) / T) + 1
    local sx2 = math.floor((s.x + s.w - 2) / T) + 1
    local sy1 = math.floor(s.y / T) + 1
    local sy2 = math.floor((s.y + s.h) / T) + 1
    for itx = sx1, sx2 do
        for ity = sy1, sy2 do
            if world:isSolid(itx, ity) then
                if s.vy > 0 then
                    s.y = (ity-1)*T - s.h
                    s.onGround = true
                else
                    s.y = ity * T
                end
                s.vy = 0
                return
            end
        end
    end
end

-- ── Update (short chat bubbles) ──────────────────────────────────────────────

function Sprouts:update(dt, playerX, playerY)
    self.nearSprout = nil

    for _, s in ipairs(self.list) do
        if s.spawnElapsed < s.spawnDur then
            s.spawnElapsed = s.spawnElapsed + dt
            s.spawnScale   = math.min(1.0, s.spawnElapsed / s.spawnDur)
            s.vy = math.min(s.vy + GRAVITY * dt, 600)
            s.bobTime  = s.bobTime  + dt * 2.5
            s.glowTime = s.glowTime + dt * 1.8
            self:_moveAndCollide(s, dt)
            if math.abs(s.x - playerX) < 40 and math.abs(s.y - playerY) < 40 then self.nearSprout = s end
            goto continue
        end
        s.spawnScale = 1.0

        s.bobTime  = s.bobTime  + dt * 2.5
        s.glowTime = s.glowTime + dt * 1.8
        s.vy       = math.min(s.vy + GRAVITY * dt, 600)
        s.chatTimer = math.max(0, s.chatTimer - dt)

        if s.exclamTimer > 0 then
            s.exclamTimer = s.exclamTimer - dt
            s.exclamScale = math.min(1.0, s.exclamScale + dt * 8)
        else
            s.exclamScale = 0
        end

        local target = self:_findTarget(s)
        local newTarget = (target ~= nil and s.prevTarget == nil)

        if newTarget and s.chatTimer <= 0 then
            s.exclamTimer = 1.2
            local aj = s.activeJob or s.job
            if aj == JOB.WATERER then
                s.chatText = "Watering!"
            elseif aj == JOB.HARVESTER then
                s.chatText = "Harvest!"
            elseif aj == JOB.DEFENDER then
                s.chatText = "Defending!"
            end
            s.chatTimer = 2.2
        end

        s.prevTarget  = target
        s.targetPlant = target

        if target then
            local targetPX  = (target.tx - 1) * TILE + TILE / 2
            local myPX      = s.x + s.w / 2
            local horizDist = math.abs(targetPX - myPX)

            local stopDistance = (s.activeJob == JOB.HARVESTER) and 6 or 10

            if horizDist > stopDistance then
                s.wanderDir = (targetPX < myPX) and -1 or 1
                s.jumpTimer = s.jumpTimer - dt
                if s.jumpTimer <= 0 then
                    s.jumpTimer = JUMP_INTERVAL
                    if s.vy >= -30 then
                        s.vy = (s.activeJob == JOB.HARVESTER) and JUMP_TRAVEL - 40 or JUMP_TRAVEL
                    end
                end
            else
                s.wanderDir = 0
                s.jumpTimer = JUMP_INTERVAL
                s.actionTimer = s.actionTimer - dt
                if s.actionTimer <= 0 then
                    s.actionTimer = s.actionCooldown
                    self:_doJob(s)
                end
                if s.activeJob == JOB.HARVESTER and s.onGround and math.random() < 0.3 then
                    s.vy = -140
                end
            end
        else
            s.jumpTimer   = JUMP_INTERVAL
            s.actionTimer = math.max(0, s.actionTimer - dt)
            s.wanderTimer = s.wanderTimer - dt
            if s.wanderTimer <= 0 then
                s.wanderTimer = math.random(2, 5)
                local r = math.random()
                if r < 0.25 then s.wanderDir = 0 elseif r < 0.625 then s.wanderDir = -1 else s.wanderDir = 1 end
                if isOnGround(s, self.world) and math.random() < 0.22 then s.vy = JUMP_IDLE end
            end
        end

        s.vx = s.wanderDir * SPEED

        -- Anti-stuck (unchanged)
        if s.targetPlant and math.abs(s.vx) < 8 and not s.onGround and s.vy > -40 then
            if isAgainstWall(s, self.world) then
                s.stuckTimer = s.stuckTimer + dt
                if s.stuckTimer > 0.55 then
                    s.vy = JUMP_STUCK
                    s.stuckTimer = 0
                    s.wallJumpCooldown = 0.35
                    s.vx = (math.random() - 0.5) * 120
                end
            else
                s.stuckTimer = 0
            end
        else
            s.stuckTimer = 0
        end

        self:_moveAndCollide(s, dt)

        -- Passing-by greeting bubble
        if math.abs(s.x - playerX) < 40 and math.abs(s.y - playerY) < 40 and s.chatTimer <= 0 then
            self.nearSprout = s
            s.chatText  = "Hi!"
            s.chatTimer = 2.2
        end

        ::continue::
    end
end

-- ── Draw (chat bubble above head) ────────────────────────────────────────────

function Sprouts:draw()
    local now = love.timer.getTime()

    for _, s in ipairs(self.list) do
        local col  = JOB_COLOR[s.job] or {0.7, 0.9, 0.5}
        local bob  = math.sin(s.bobTime)  * 2
        local glow = math.sin(s.glowTime) * 0.5 + 0.5
        local sc   = s.spawnScale or 1.0
        local cx   = s.x + s.w / 2
        local cy   = s.y + s.h / 2 + bob

        love.graphics.push()
        love.graphics.translate(cx, cy)
        love.graphics.scale(sc, sc)
        love.graphics.translate(-cx, -cy)

        love.graphics.setColor(col[1], col[2], col[3], (0.18 + glow*0.18) * sc)
        love.graphics.circle("fill", cx, cy, 18 + glow*4)
        love.graphics.setColor(col[1]*0.85, col[2]*0.85, col[3]*0.85)
        love.graphics.ellipse("fill", cx, cy, 9, 8)
        love.graphics.setColor(math.min(1, col[1]*1.3), math.min(1, col[2]*1.3), math.min(1, col[3]*1.3))
        love.graphics.ellipse("fill", cx-2, cy-2, 5, 4)
        love.graphics.setColor(0.1, 0.1, 0.15)
        love.graphics.circle("fill", cx-3, cy-1, 2)
        love.graphics.circle("fill", cx+3, cy-1, 2)
        love.graphics.setColor(1, 1, 1, 0.8)
        love.graphics.circle("fill", cx-2.5, cy-1.5, 0.8)
        love.graphics.circle("fill", cx+3.5, cy-1.5, 0.8)
        love.graphics.setColor(0.2, 0.75, 0.2)
        love.graphics.ellipse("fill", cx, cy-9+bob*0.3, 4, 3)
        love.graphics.setColor(col[1], col[2], col[3], 0.85)
        love.graphics.circle("fill", cx, cy-16+bob, 3)
        love.graphics.pop()

        -- Exclamation bubble (unchanged)
        if s.exclamTimer > 0 and sc >= 1.0 then
            local esc   = s.exclamScale
            local fade  = math.min(1.0, s.exclamTimer / 0.35)
            local alpha = esc * fade
            local ebob  = math.sin(now * 9) * 2 * math.min(1, s.exclamTimer * 4)
            local bx    = cx
            local by    = cy - 28 + ebob

            love.graphics.push()
            love.graphics.translate(bx, by)
            love.graphics.scale(esc, esc)
            love.graphics.translate(-bx, -by)

            love.graphics.setColor(1.0, 0.95, 0.25, 0.92 * alpha)
            love.graphics.rectangle("fill", bx-7, by-9, 14, 14, 4)
            love.graphics.setColor(0.85, 0.65, 0.10, alpha)
            love.graphics.setLineWidth(1.5)
            love.graphics.rectangle("line", bx-7, by-9, 14, 14, 4)
            love.graphics.setLineWidth(1)
            love.graphics.setColor(1.0, 0.95, 0.25, 0.92 * alpha)
            love.graphics.polygon("fill", bx-3, by+5, bx+3, by+5, bx, by+9)
            love.graphics.setColor(0.15, 0.10, 0.05, alpha)
            love.graphics.printf("!", bx-7, by-7, 14, "center")
            love.graphics.pop()
        end

        -- NEW: Short chat bubble above head
        if s.chatTimer > 0 and sc >= 1.0 then
            local alpha = math.min(1, s.chatTimer / 0.6)
            local by    = cy - 42 + math.sin(now*8)*1.5

            love.graphics.setColor(1, 1, 0.95, 0.95 * alpha)
            love.graphics.rectangle("fill", cx-28, by-11, 56, 22, 6)

            love.graphics.setColor(0.2, 0.2, 0.25, 0.9 * alpha)
            love.graphics.rectangle("line", cx-28, by-11, 56, 22, 6)

            -- tail
            love.graphics.polygon("fill", cx-6, by+11, cx+6, by+11, cx, by+18)

            love.graphics.setColor(0.1, 0.1, 0.15, alpha)
            love.graphics.printf(s.chatText, cx-27, by-8, 54, "center")
        end

        -- Target dashed line & name tag (unchanged)
        if s.targetPlant and sc >= 1.0 then
            local targetX = (s.targetPlant.tx - 1) * TILE + TILE/2
            local targetY = (s.targetPlant.ty - 2) * TILE + TILE/2
            love.graphics.setColor(col[1], col[2], col[3], 0.28)
            love.graphics.setLineWidth(1)
            for i = 0, 9 do
                if i % 2 == 0 then
                    local t0 = i / 10
                    local t1 = (i+0.5) / 10
                    love.graphics.line(cx + (targetX-cx)*t0, cy + (targetY-cy)*t0,
                                       cx + (targetX-cx)*t1, cy + (targetY-cy)*t1)
                end
            end
            love.graphics.setLineWidth(1)
        end

        if self.nearSprout == s and sc >= 1.0 then
            local aj      = s.activeJob or s.job
            local dispJob = JOB_LABEL[aj]    or "Idle"
            local prefJob = JOB_LABEL[s.job] or "Idle"
            local tag     = (aj ~= s.job)
                            and (s.name .. " [" .. dispJob .. "]*")
                            or  (s.name .. " [" .. prefJob .. "]")
            local tagW    = math.max(80, #tag * 6 + 12)
            love.graphics.setColor(0, 0, 0, 0.55)
            love.graphics.rectangle("fill", cx - tagW/2, cy-32, tagW, 20, 4)
            love.graphics.setColor(JOB_COLOR[aj] or JOB_COLOR.idle)
            love.graphics.printf(tag, cx - tagW/2, cy-30, tagW, "center")
        end
    end
    love.graphics.setColor(1, 1, 1)
end

return Sprouts