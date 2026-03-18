-- player.lua
local B = require("blocks")

local Player = {}
Player.__index = Player

local TILE       = 32
local GRAVITY    = 860
local JUMP_FORCE = -400
local SPEED      = 165
local REACH      = 5

local function lerp(a, b, t) return a + (b-a)*t end

function Player.new(world, inventory, particles, gameState, sprouts, plants)
    local self = setmetatable({}, Player)
    self.world     = world
    self.inventory = inventory
    self.particles = particles
    self.gameState = gameState
    self.sprouts   = sprouts
    self.plants    = plants

    local spawnTX = math.floor(world.WORLD_W / 2)
    local spawnTY = world.heights[spawnTX] or 34
    for dx = 0, 10 do
        local h = world.heights[spawnTX - dx]
        if h then spawnTY = h; break end
    end

    self.x  = (spawnTX - 1) * TILE
    self.y  = (spawnTY - 5) * TILE
    self.w  = 22
    self.h  = 42
    self.vx = 0
    self.vy = 0
    self.onGround = false
    self.rx = self.x
    self.ry = self.y

    self.facing   = 1
    self.animTime = 0
    self.anim     = "idle"

    self.punching  = false
    self.punchTime = 0
    self.punchDur  = 0.28

    self.landSquash = 0
    self.dustTimer  = 0

    self.mining  = false
    self.mineTx  = 0
    self.mineTy  = 0

    self.hasPlantedFirst = false

    self:resolveY(world)
    return self
end

-- ── Input ─────────────────────────────────────────────────────────────────────

function Player:mousepressed(wx, wy, button, world, inventory, gameState, sprouts)
    if gameState.chestOpen then
        gameState:chestClick(wx, wy, inventory, sprouts, world)
        return
    end

    local tx, ty = world:worldToTile(wx, wy)

    if button == 1 then
        local t = world:getTile(tx, ty)
        if t ~= B.ID.AIR and (B.HARD[t] or 0) > 0 and self:canReach(tx, ty) then
            self.mining = true
            self.mineTx = tx
            self.mineTy = ty
            world:startBreak(tx, ty)
            self:startPunch()
        else
            self:startPunch()
        end

    elseif button == 2 then
        if not self:canReach(tx, ty) then return end
        local t = world:getTile(tx, ty)

        -- ── Open chest ──────────────────────────────────────────────────────
        if t == B.ID.CHEST then
            gameState.chestOpen = true
            gameState.shopTab   = 1
            return
        end

        -- ── Interact with existing plant (right-click the dirt/grass tile
        --    OR the air tile directly above it) ────────────────────────────
        if self.plants then
            local result = self.plants:interact(tx, ty)
            if result == "collected" then
                self:startPunch()
                return
            elseif result == "growing" or result == "notready" then
                if result == "notready" then
                    gameState:addNotice("Plant is growing its next fruit…")
                end
                return
            end
            -- nil → no plant on this tile, fall through
        end

        -- ── Plant a seed on dirt or grass ────────────────────────────────────
        local sel    = inventory:getSelected()
        local isSeed = sel and (
            sel == B.ID.SEED_GRASS or sel == B.ID.SEED_WOOD or
            sel == B.ID.SEED_STONE or sel == B.ID.SEED_DIRT)

        if isSeed and self.plants then
            -- Seeds go onto the dirt/grass tile directly
            -- If player clicked the air above, shift down one tile
            local plantTX, plantTY = tx, ty
            if t == B.ID.AIR then
                plantTY = ty + 1   -- try the tile below
            end

            local ok = self.plants:plant(plantTX, plantTY, sel)
            if ok then
                -- First seed ever hatches the Sprout companion
                if not self.hasPlantedFirst then
                    self.hasPlantedFirst = true
                    local wx2 = (plantTX - 1) * TILE + TILE / 2
                    local wy2 = (plantTY - 1) * TILE
                    sprouts:hatchFirst(wx2, wy2)
                    gameState:addNotice("A Sprout hatched from your first seed!")
                    gameState:addNotice("Assign its job with [E] near it.")
                end
                inventory:removeSelected()
                self:startPunch()
            end
            return
        end

        -- ── Normal block placement (non-seed item in hand) ──────────────────
        if world:getTile(tx, ty) == B.ID.AIR then
            if sel then
                local px1 = math.floor(self.x / TILE) + 1
                local px2 = math.floor((self.x + self.w) / TILE) + 1
                local py1 = math.floor(self.y / TILE) + 1
                local py2 = math.floor((self.y + self.h) / TILE) + 1
                if tx < px1 or tx > px2 or ty < py1 or ty > py2 then
                    world:setTile(tx, ty, sel)
                    inventory:removeSelected()
                end
            end
        end
    end
end

function Player:stopMining(world)
    if self.mining then
        world:cancelBreak(self.mineTx, self.mineTy)
        self.mining = false
    end
end

function Player:startPunch()
    self.punching  = true
    self.punchTime = 0
end

function Player:canReach(tx, ty)
    local px = math.floor((self.x + self.w/2) / TILE) + 1
    local py = math.floor((self.y + self.h/2) / TILE) + 1
    return math.abs(tx-px) <= REACH and math.abs(ty-py) <= REACH
end

-- ── Update ────────────────────────────────────────────────────────────────────

function Player:update(dt, world, gameState, sprouts)
    local wasGround = self.onGround

    local left  = love.keyboard.isDown("a", "left")
    local right = love.keyboard.isDown("d", "right")
    local jump  = love.keyboard.isDown("w", "up", "space")

    self.vx = 0
    if left  then self.vx = -SPEED; self.facing = -1 end
    if right then self.vx =  SPEED; self.facing =  1 end

    if jump and self.onGround then
        self.vy       = JUMP_FORCE
        self.onGround = false
        self.landSquash = -0.18
    end

    self.vy = math.min(self.vy + GRAVITY * dt, 900)
    self:moveAndCollide(dt, world)

    if not wasGround and self.onGround then self.landSquash = 0.28 end
    self.landSquash = self.landSquash * (1 - dt * 14)

    self.rx = lerp(self.rx, self.x, math.min(1, dt * 30))
    self.ry = lerp(self.ry, self.y, math.min(1, dt * 30))

    if self.punching then
        self.punchTime = self.punchTime + dt
        if self.punchTime >= self.punchDur then
            self.punching  = false
            self.punchTime = 0
        end
    end

    if self.particles then
        self.particles:updateItemMagnetism(self.x, self.y, self.w, self.h, dt)
        local pickedItems = self.particles:getPickedItems()
        for _, item in ipairs(pickedItems) do
            self.inventory:addItem(item.id, item.count)
        end
    end

    if love.mouse.isDown(1) and not gameState.chestOpen then
        if self.mining then
            local mx, my = love.mouse.getPosition()
            local cx = math.floor(self.x - 400 + self.w/2)
            local cy = math.floor(self.y - 300 + self.h/2)
            local tx2, ty2 = world:worldToTile(mx+cx, my+cy)
            if tx2 ~= self.mineTx or ty2 ~= self.mineTy then
                world:cancelBreak(self.mineTx, self.mineTy)
                self.mining = false
                local nt = world:getTile(tx2, ty2)
                if nt ~= B.ID.AIR and (B.HARD[nt] or 0) > 0 and self:canReach(tx2, ty2) then
                    self.mining = true
                    self.mineTx = tx2
                    self.mineTy = ty2
                    world:startBreak(tx2, ty2)
                end
            else
                local dropped = world:tickBreak(self.mineTx, self.mineTy, dt)
                if dropped then
                    self.inventory:addItem(dropped)
                    self.mining = false
                    self:startPunch()
                end
            end
        end
    else
        if self.mining then
            world:cancelBreak(self.mineTx, self.mineTy)
            self.mining = false
        end
    end

    self.animTime = self.animTime + dt
    if self.punching then
        self.anim = "punch"
    elseif not self.onGround then
        self.anim = self.vy < 0 and "jump" or "fall"
    elseif math.abs(self.vx) > 5 then
        self.anim = "walk"
    else
        self.anim = "idle"
    end

    if self.anim == "walk" and self.onGround then
        self.dustTimer = self.dustTimer + dt
        if self.dustTimer > 0.22 then
            self.dustTimer = 0
            if self.particles then
                local fx = self.x + self.w/2 + (self.facing == 1 and -8 or 8)
                local fy = self.y + self.h
                self.particles:spawn(fx, fy, {0.70,0.60,0.44},
                    {count=4, kind="circle", minSz=2, maxSz=5, gravity=60, upBias=20})
            end
        end
    end

    for i = #gameState.chestQueue, 1, -1 do
        local it = gameState.chestQueue[i]
        self.inventory:addItem(it.id, it.count)
        table.remove(gameState.chestQueue, i)
    end

    if gameState.sproutSpeedBought then
        for _, s in ipairs(sprouts.list) do
            s.actionCooldown = 1.5
        end
    end
end

-- ── Collision ─────────────────────────────────────────────────────────────────

function Player:moveAndCollide(dt, world)
    dt = math.min(dt, 0.016)
    self.x = self.x + self.vx * dt
    self:resolveX(world)
    self.y = self.y + self.vy * dt
    self.onGround = false
    self:resolveY(world)
end

function Player:resolveX(world)
    local T  = world.TILE
    local x1 = math.floor(self.x / T) + 1
    local x2 = math.floor((self.x + self.w - 1) / T) + 1
    local y1 = math.floor((self.y + 3) / T) + 1
    local y2 = math.floor((self.y + self.h - 3) / T) + 1
    for ty = y1, y2 do
        for tx = x1, x2 do
            if world:isSolid(tx, ty) then
                if self.vx > 0 then self.x = (tx-1)*T - self.w
                else                 self.x = tx * T
                end
                self.vx = 0
                return
            end
        end
    end
end

function Player:resolveY(world)
    local T  = world.TILE
    local x1 = math.floor((self.x + 2) / T) + 1
    local x2 = math.floor((self.x + self.w - 2) / T) + 1
    local y1 = math.floor(self.y / T) + 1
    local y2 = math.floor((self.y + self.h) / T) + 1
    for tx = x1, x2 do
        for ty = y1, y2 do
            if world:isSolid(tx, ty) then
                if self.vy > 0 then
                    self.y = (ty-1)*T - self.h
                    self.onGround = true
                else
                    self.y = ty * T
                end
                self.vy = 0
                return
            end
        end
    end
end

-- ── Draw ──────────────────────────────────────────────────────────────────────

function Player:draw()
    local rx = math.floor(self.rx)
    local ry = math.floor(self.ry)
    local hw = self.w / 2
    local hh = self.h / 2
    local scX = 1 + self.landSquash * 0.5
    local scY = 1 - self.landSquash

    love.graphics.push()
    love.graphics.translate(rx + hw, ry + hh)
    love.graphics.scale(self.facing, 1)
    love.graphics.scale(scX, scY)

    local wf  = 10
    local wp  = self.animTime * wf
    local isW = (self.anim == "walk")
    local leg = isW and math.sin(wp) * 9 or 0
    local arm = isW and math.sin(wp + math.pi) * 7 or 0
    local bob
    if isW then
        bob = math.abs(math.sin(wp)) * -2
    elseif self.anim == "idle" then
        bob = math.sin(self.animTime * 1.8) * 1.5
    else
        bob = 0
    end
    local tilt
    if     self.anim == "jump" then tilt = -0.10
    elseif self.anim == "fall" then tilt =  0.09
    else                            tilt =  0
    end

    local pAngle, pExt = 0, 0
    if self.punching then
        local pt = self.punchTime / self.punchDur
        pAngle   = -math.sin(pt * math.pi) * math.pi * 0.55
        pExt     =  math.sin(pt * math.pi) * 12
    end

    love.graphics.setColor(0, 0, 0, 0.16)
    love.graphics.ellipse("fill", 0, hh+2, hw*1.1, 3.5)

    love.graphics.setColor(0.22, 0.30, 0.72)
    love.graphics.push()
    love.graphics.translate(-5, hh-14+bob)
    love.graphics.rotate(leg * 0.10)
    love.graphics.rectangle("fill", -5, 0, 10, 18, 2)
    love.graphics.setColor(0.18, 0.14, 0.10)
    love.graphics.rectangle("fill", -6, 15, 12, 5, 2)
    love.graphics.pop()

    love.graphics.setColor(0.18, 0.25, 0.65)
    love.graphics.push()
    love.graphics.translate(5, hh-14+bob)
    love.graphics.rotate(-leg * 0.10)
    love.graphics.rectangle("fill", -5, 0, 10, 18, 2)
    love.graphics.setColor(0.18, 0.14, 0.10)
    love.graphics.rectangle("fill", -6, 15, 12, 5, 2)
    love.graphics.pop()

    love.graphics.push()
    love.graphics.rotate(tilt)
    love.graphics.translate(0, bob)

    love.graphics.setColor(0.25, 0.55, 0.35)
    love.graphics.rectangle("fill", -hw+1, -8, self.w-2, 22, 3)
    love.graphics.setColor(0.35, 0.70, 0.45, 0.5)
    love.graphics.rectangle("fill", -hw+2, -7, self.w-6, 8, 2)
    love.graphics.setColor(0.55, 0.85, 0.60, 0.7)
    love.graphics.rectangle("fill", -4, 0, 8, 4, 2)
    love.graphics.setColor(0.18, 0.14, 0.10)
    love.graphics.rectangle("fill", -hw+1, 12, self.w-2, 4)

    love.graphics.setColor(0.22, 0.50, 0.32)
    love.graphics.push()
    love.graphics.translate(-hw+1, -4)
    love.graphics.rotate(arm * 0.10)
    love.graphics.rectangle("fill", -7, 0, 7, 15, 2)
    love.graphics.setColor(0.85, 0.70, 0.50)
    love.graphics.rectangle("fill", -8, 13, 9, 8, 2)
    love.graphics.pop()

    love.graphics.setColor(0.28, 0.56, 0.38)
    love.graphics.push()
    love.graphics.translate(hw-1, -4)
    love.graphics.rotate(-arm * 0.10 + pAngle)
    love.graphics.rectangle("fill", 0, 0, 7, 15, 2)
    love.graphics.setColor(0.85, 0.70, 0.50)
    love.graphics.rectangle("fill", -1 + pExt*0.4, 13, 9, 8, 2)
    love.graphics.setColor(0.70, 0.55, 0.38)
    for k = 0, 2 do
        love.graphics.rectangle("fill", 1 + k*2.5 + pExt*0.4, 14, 2, 3, 1)
    end
    love.graphics.pop()

    love.graphics.setColor(0.85, 0.70, 0.50)
    love.graphics.rectangle("fill", -9, -hh, 18, 20, 4)
    love.graphics.setColor(1, 0.85, 0.65, 0.45)
    love.graphics.rectangle("fill", -8, -hh, 16, 6, 3)

    love.graphics.setColor(0.25, 0.52, 0.35)
    love.graphics.rectangle("fill", -9, -hh, 18, 8, 4)
    love.graphics.setColor(0.18, 0.14, 0.10)
    love.graphics.rectangle("fill", -9, -hh, 18, 3, 3)
    love.graphics.setColor(0.3, 0.8, 0.7, 0.6)
    love.graphics.rectangle("fill", -6, -hh+3, 12, 6, 2)

    love.graphics.setColor(0.12, 0.12, 0.14)
    love.graphics.rectangle("fill", 1, -hh+8, 5, 5, 1)
    love.graphics.setColor(0.4, 0.9, 0.8)
    love.graphics.rectangle("fill", 2, -hh+9, 2, 2)
    love.graphics.setColor(1, 1, 1, 0.8)
    love.graphics.rectangle("fill", 4, -hh+8, 1, 1)

    local bt = self.animTime % 4.0
    if self.anim == "idle" and bt > 3.85 then
        love.graphics.setColor(0.85, 0.70, 0.50)
        love.graphics.rectangle("fill", 1, -hh+8, 5, 3)
    end

    local mex = self.punching and 2 or 0
    love.graphics.setColor(0.50, 0.18, 0.18)
    love.graphics.rectangle("fill", 0, -hh+15, 5+mex, 2+mex, 1)

    love.graphics.pop()
    love.graphics.pop()
    love.graphics.setColor(1, 1, 1)
end

function Player:drawHUD()
    -- tutorial panel removed
end

return Player