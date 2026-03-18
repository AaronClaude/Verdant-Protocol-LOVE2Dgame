-- particles.lua
local Particles = {}
Particles.__index = Particles

function Particles.new()
    local self = setmetatable({}, Particles)
    self.list  = {}   -- visual burst particles
    self.items = {}   -- dropped item entities
    return self
end

-- ── Burst particles ───────────────────────────────────────────────────────────

function Particles:spawn(wx, wy, col, opts)
    opts = opts or {}
    local count   = opts.count   or math.random(6, 12)
    local minSpd  = opts.minSpd  or 50
    local maxSpd  = opts.maxSpd  or 200
    local minSz   = opts.minSz   or 2
    local maxSz   = opts.maxSz   or 5
    local upBias  = opts.upBias  or 60
    local gravity = opts.gravity or 380
    local kind    = opts.kind    or "square"
    for _ = 1, count do
        local angle = math.random() * math.pi * 2
        local speed = math.random(minSpd, maxSpd)
        local sz    = math.random() * (maxSz - minSz) + minSz
        table.insert(self.list, {
            x       = wx + math.random(-10, 10),
            y       = wy + math.random(-10, 10),
            vx      = math.cos(angle) * speed,
            vy      = math.sin(angle) * speed - upBias,
            r       = col[1] * (0.75 + math.random() * 0.25),
            g       = col[2] * (0.75 + math.random() * 0.25),
            b       = col[3] * (0.75 + math.random() * 0.25),
            sz      = sz,
            life    = 0,
            maxLife = 0.3 + math.random() * 0.4,
            gravity = gravity,
            kind    = kind,
        })
    end
end

function Particles:spawnBreak(wx, wy, col)
    self:spawn(wx, wy, col, {
        count=18, kind="square",
        minSpd=200, maxSpd=380,
        minSz=3,   maxSz=8,
        gravity=600, upBias=140,
    })
    self:spawn(wx, wy, col, {
        count=24, kind="square",
        minSpd=80,  maxSpd=200,
        minSz=1,    maxSz=4,
        gravity=200, upBias=180,
    })
    self:spawn(wx, wy, {
        math.min(1, col[1]*1.4),
        math.min(1, col[2]*1.4),
        math.min(1, col[3]*1.4),
    }, {
        count=12, kind="circle",
        minSpd=150, maxSpd=320,
        minSz=2,    maxSz=6,
        gravity=500, upBias=160,
    })
end

function Particles:spawnPlant(wx, wy)
    self:spawn(wx, wy, {0.3, 0.9, 0.2}, {count=12, kind="star", upBias=120, gravity=100})
end

function Particles:spawnShard(wx, wy)
    self:spawn(wx, wy, {0.7, 0.5, 1.0}, {count=8, kind="star", maxSpd=120, upBias=100, gravity=80})
end

function Particles:spawnGlow(wx, wy)
    self:spawn(wx, wy, {0.2, 0.95, 0.85}, {count=15, kind="circle", minSz=2, maxSz=6, maxSpd=80, gravity=20, upBias=60})
end

-- ── Item drops ────────────────────────────────────────────────────────────────

function Particles:spawnItemDrop(wx, wy, blockID, color)
    table.insert(self.items, {
        x       = wx,
        y       = wy,
        vx      = (math.random() - 0.5) * 150,
        vy      = -180 - math.random() * 100,
        blockID = blockID,
        color   = color,
        picked  = false,
        w       = 12,
        h       = 12,
    })
end

-- ── Update ────────────────────────────────────────────────────────────────────

function Particles:update(dt, world)
    dt = math.min(dt, 0.05)

    -- burst particles
    for i = #self.list, 1, -1 do
        local p = self.list[i]
        p.life = p.life + dt
        if p.life >= p.maxLife then
            table.remove(self.list, i)
        else
            p.x  = p.x + p.vx * dt
            p.y  = p.y + p.vy * dt
            p.vy = p.vy + p.gravity * dt
            p.vx = p.vx * (1 - dt * 2.5)
        end
    end

    -- item drops
    for i = #self.items, 1, -1 do
        local item = self.items[i]
        if item.picked then
            table.remove(self.items, i)
        elseif world then
            local T = world.TILE

            -- apply gravity and horizontal friction
            item.vy = item.vy + 450 * dt
            item.vx = item.vx * (1 - dt * 3)

            -- horizontal move + collision
            item.x = item.x + item.vx * dt
            local hx1 = math.floor((item.x - item.w/2) / T) + 1
            local hx2 = math.floor((item.x + item.w/2) / T) + 1
            local hy1 = math.floor((item.y + 2)        / T) + 1
            local hy2 = math.floor((item.y + item.h-2) / T) + 1
            local hitH = false
            for ty = hy1, hy2 do
                for tx = hx1, hx2 do
                    if world:isSolid(tx, ty) then
                        item.x  = item.vx > 0 and (tx-1)*T - item.w/2 or tx*T + item.w/2
                        item.vx = 0
                        hitH    = true
                        break
                    end
                end
                if hitH then break end
            end

            -- vertical move + collision
            item.y = item.y + item.vy * dt
            local vx1 = math.floor((item.x - item.w/2 + 1) / T) + 1
            local vx2 = math.floor((item.x + item.w/2 - 1) / T) + 1
            local vy1 = math.floor(item.y             / T) + 1
            local vy2 = math.floor((item.y + item.h)  / T) + 1
            local hitV = false
            for tx = vx1, vx2 do
                for ty = vy1, vy2 do
                    if world:isSolid(tx, ty) then
                        item.y  = item.vy > 0 and (ty-1)*T - item.h or ty*T
                        item.vy = 0
                        hitV    = true
                        break
                    end
                end
                if hitV then break end
            end
        end
    end
end

function Particles:updateItemMagnetism(playerX, playerY, playerW, playerH, dt)
    dt = dt or 0.016
    local pcx = playerX + playerW / 2
    local pcy = playerY + playerH / 2

    for _, item in ipairs(self.items) do
        if not item.picked then
            local dx   = pcx - item.x
            local dy   = pcy - item.y
            local dist = math.sqrt(dx*dx + dy*dy)
            if dist < 120 then
                if dist < 18 then
                    item.picked = true
                else
                    local attract = (1 - dist / 120) * 400 * dt
                    item.vx = item.vx + (dx / dist) * attract
                    item.vy = item.vy + (dy / dist) * attract
                end
            end
        end
    end
end

function Particles:getPickedItems()
    local result = {}
    for i = #self.items, 1, -1 do
        if self.items[i].picked then
            table.insert(result, {id = self.items[i].blockID, count = 1})
            table.remove(self.items, i)
        end
    end
    return result
end

-- ── Draw ──────────────────────────────────────────────────────────────────────

function Particles:draw()
    -- burst particles
    for _, p in ipairs(self.list) do
        local t = p.life / p.maxLife
        local a = 1 - t
        local s = p.sz * (1 - t * 0.4)
        love.graphics.setColor(p.r, p.g, p.b, a)
        if p.kind == "circle" then
            love.graphics.circle("fill", p.x, p.y, s)
        elseif p.kind == "star" then
            love.graphics.rectangle("fill", p.x - s/2, p.y - 1, s, 2)
            love.graphics.rectangle("fill", p.x - 1, p.y - s/2, 2, s)
        else
            love.graphics.rectangle("fill", p.x - s/2, p.y - s/2, s, s)
        end
    end

    -- item drops
    for _, item in ipairs(self.items) do
        if not item.picked then
            local col = item.color
            local ix  = math.floor(item.x - item.w/2)
            local iy  = math.floor(item.y - item.h/2)
            local isSeed = (item.blockID == 6 or item.blockID == 7
                         or item.blockID == 8 or item.blockID == 13)
            if isSeed then
                love.graphics.setColor(col[1], col[2], col[3], 0.9)
                love.graphics.circle("fill", item.x, item.y, 6)
                love.graphics.setColor(col[1], col[2], col[3], 0.4)
                love.graphics.circle("line", item.x, item.y, 8)
            else
                love.graphics.setColor(col[1], col[2], col[3])
                love.graphics.rectangle("fill", ix, iy, item.w, item.h)
                love.graphics.setColor(
                    math.min(1, col[1]*1.3),
                    math.min(1, col[2]*1.3),
                    math.min(1, col[3]*1.3))
                love.graphics.rectangle("fill", ix, iy, item.w, 2)
            end
        end
    end

    love.graphics.setColor(1, 1, 1)
end

return Particles