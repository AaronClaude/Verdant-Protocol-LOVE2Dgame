-- main.lua  ·  Verdant Protocol
local B         = require("src.core.blocks")
local World     = require("src.core.world")
local Player    = require("src.entities.player")
local Inventory = require("src.ui.inventory")
local Particles = require("src.fx.particles")
local Sprouts   = require("src.entities.sprouts")
local GS        = require("src.ui.gamestate")
local Plants    = require("src.entities.plants")
local Crafting  = require("src.ui.crafting")

local world, player, inventory, particles, sprouts, gs, plants, crafting

local ending      = false
local endingTimer = 0
local zoom        = 1.0

-- MENU & INTRO
local STATE_MENU    = 1
local STATE_INTRO   = 2
local STATE_PLAYING = 3
local STATE_PAUSED  = 4
local gameState     = STATE_MENU
local menuSelection = 1
local menuOptions   = {"NEW GAME", "CONTINUE", "QUIT"}

-- Pause menu state
local pauseSelection = 1
local pauseHover     = 0
local pauseOptions   = {"RESUME", "SAVE", "LOAD", "QUIT TO MENU"}
local pauseBtnRects  = {}

-- Menu animation state
local menuTime     = 0
local menuHover    = 0   -- which button the mouse is over (0 = none)
local btnRects     = {}  -- {x,y,w,h} for each button, filled in draw

-- Button dimensions
local BTN_W  = 220
local BTN_H  = 46
local BTN_X  = (800 - BTN_W) / 2
local BTN_Y0 = 290   -- y of first button
local BTN_GAP = 58

local introLines = {
    "CRASH LOG — CASS-07",
    "Planet Verdis. Dead. No signal.",
    "Worldroot is silent.",
    "My only hope: plant. Grow. Restore.",
    "The beacon must fire.",
    "",
    "Press any key to begin..."
}
local introTimer = 0
local introLine  = 1

-- ── Fonts ────────────────────────────────────────────────────────────────────
-- To use a custom font, put a .ttf in your game folder and replace the path below.
-- Great free options:
--   "Press Start 2P"  → https://fonts.google.com/specimen/Press+Start+2P
--   "Kenney Pixel"    → https://kenney.nl/assets/kenney-fonts
--   "Oxanium"         → https://fonts.google.com/specimen/Oxanium
--
-- Example (once downloaded):
--   titleFont  = love.graphics.newFont("PressStart2P-Regular.ttf", 28)
--   menuFont   = love.graphics.newFont("PressStart2P-Regular.ttf", 13)
--   introFont  = love.graphics.newFont("PressStart2P-Regular.ttf", 11)
--
-- Without a custom font the game uses LÖVE's built-in font at different sizes,
-- which already looks much cleaner than before.

local titleFont   -- large, for "VERDANT PROTOCOL"
local menuFont    -- medium, for button labels
local introFont   -- for intro crawl
local subtitleFont-- small flavour text
local normalFont  -- gameplay / HUD (unchanged)

-- ── Init Game ────────────────────────────────────────────────────────────────
local function initGame(newGame)
    particles = Particles.new()
    world     = World.new(particles)
    inventory = Inventory.new(particles)   -- particles passed for drop spawning
    gs        = GS.new(particles)
    crafting  = Crafting.new(inventory, gs)
    sprouts   = Sprouts.new(world, particles, gs)
    plants    = Plants.new(world, particles, gs)

    world:generate()

    player  = Player.new(world, inventory, particles, gs, sprouts, plants, crafting)
    inventory:setPlayer(player)            -- give inventory the player ref for drop position
    sprouts:setPlants(plants)

    if newGame then
        gs:addNotice("Welcome to Planet Verdis, CASS.")
        gs:addNotice("Plant a seed on dirt or grass to begin.")
        gs:addNotice("Right-click the Workbench to craft defenses.")
    end

    ending = false
    endingTimer = 0
    zoom = 1.0
end

local function startIntro()
    gameState = STATE_INTRO
    introTimer = 0
    introLine  = 1
end

local function activateMenuOption(idx)
    if idx == 1 then                    -- NEW GAME
        love.filesystem.remove("verdant_save.lua")
        initGame(true)
        startIntro()
    elseif idx == 2 then                -- CONTINUE
        if love.filesystem.getInfo("verdant_save.lua") then
            initGame(false)
            local ok, msg = gs:load(world, player, inventory, sprouts, plants)
            if ok then
                gameState = STATE_PLAYING
            else
                gs:addNotice("Load failed → starting new game")
                initGame(true)
                startIntro()
            end
        else
            gs:addNotice("No save found → new game")
            initGame(true)
            startIntro()
        end
    elseif idx == 3 then
        love.event.quit()
    end
end

local function activatePauseOption(idx)
    if idx == 1 then                    -- RESUME
        gameState = STATE_PLAYING
    elseif idx == 2 then                -- SAVE
        gs:save(world, player, inventory, sprouts, plants)
        gameState = STATE_PLAYING
    elseif idx == 3 then                -- LOAD
        local ok, msg = gs:load(world, player, inventory, sprouts, plants)
        if not ok then gs:addNotice(msg or "Load failed.") end
        gameState = STATE_PLAYING
    elseif idx == 4 then                -- QUIT TO MENU
        gameState = STATE_MENU
        menuTime  = 0
    end
end

-- ── Love Callbacks ───────────────────────────────────────────────────────────

function love.load()
    love.window.setTitle("Verdant Protocol")
    love.window.setMode(800, 600, {resizable=false, vsync=true})
    love.graphics.setDefaultFilter("nearest", "nearest")
    math.randomseed(os.time())

    -- Fonts — swap paths here if you have a custom .ttf
    local customFont = nil   -- e.g. "PressStart2P-Regular.ttf"

    if customFont and love.filesystem.getInfo(customFont) then
        titleFont    = love.graphics.newFont(customFont, 36)
        menuFont     = love.graphics.newFont(customFont, 13)
        introFont    = love.graphics.newFont(customFont, 11)
        subtitleFont = love.graphics.newFont(customFont, 9)
    else
        titleFont    = love.graphics.newFont(46)
        menuFont     = love.graphics.newFont(18)
        introFont    = love.graphics.newFont(15)
        subtitleFont = love.graphics.newFont(11)
    end

    normalFont = love.graphics.getFont()

    GS.setFonts({
        title  = titleFont,
        menu   = menuFont,
        sub    = subtitleFont,
        normal = normalFont,
    })
    Crafting.setFonts({
        title  = titleFont,
        menu   = menuFont,
        sub    = subtitleFont,
        normal = normalFont,
    })

    gameState  = STATE_MENU
    menuTime   = 0
end

-- ── Menu helpers ─────────────────────────────────────────────────────────────

-- Returns which button index the mouse (mx,my) is over, or 0.
local function menuButtonAt(mx, my)
    for i = 1, #menuOptions do
        local r = btnRects[i]
        if r and mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
            return i
        end
    end
    return 0
end

-- Draw one menu button. Returns nothing.
local function drawMenuButton(i, label, selected, hovered, t)
    local r   = btnRects[i]
    if not r then return end

    -- Gentle bob when selected
    local bobY = selected and math.sin(t * 3) * 3 or 0

    local bx = r.x
    local by = r.y + bobY
    local bw = r.w
    local bh = r.h

    -- Shadow
    love.graphics.setColor(0, 0, 0, 0.35)
    love.graphics.rectangle("fill", bx+3, by+4, bw, bh, 8)

    -- Button body
    if selected then
        love.graphics.setColor(0.20, 0.12, 0.36, 0.96)
    elseif hovered then
        love.graphics.setColor(0.14, 0.09, 0.26, 0.90)
    else
        love.graphics.setColor(0.08, 0.05, 0.16, 0.82)
    end
    love.graphics.rectangle("fill", bx, by, bw, bh, 8)

    -- Top gloss
    love.graphics.setColor(1, 1, 1, selected and 0.12 or 0.06)
    love.graphics.rectangle("fill", bx+2, by+2, bw-4, bh/3, 6)

    -- Border
    if selected then
        love.graphics.setColor(0.68, 0.48, 1.0, 1.0)
    elseif hovered then
        love.graphics.setColor(0.50, 0.35, 0.80, 0.85)
    else
        love.graphics.setColor(0.30, 0.20, 0.52, 0.55)
    end
    love.graphics.setLineWidth(selected and 2 or 1)
    love.graphics.rectangle("line", bx, by, bw, bh, 8)
    love.graphics.setLineWidth(1)

    -- Arrow indicator
    if selected then
        local pulse = math.sin(t * 5) * 0.25 + 0.75
        love.graphics.setColor(0.72, 0.52, 1.0, pulse)
        love.graphics.print("▶", bx + 14, by + bh/2 - 9)
    end

    -- Label
    love.graphics.setFont(menuFont)
    if selected then
        love.graphics.setColor(0.85, 0.65, 1.0)
    elseif hovered then
        love.graphics.setColor(0.72, 0.52, 0.95)
    else
        love.graphics.setColor(0.48, 0.36, 0.72)
    end
    love.graphics.printf(label, bx, by + bh/2 - menuFont:getHeight()/2, bw, "center")
end

-- ── Background star field ─────────────────────────────────────────────────────
local stars = {}
local function buildStars()
    math.randomseed(42)
    for _ = 1, 90 do
        table.insert(stars, {
            x = math.random(0, 800),
            y = math.random(0, 400),
            r = math.random() * 1.4 + 0.3,
            s = math.random() * 0.6 + 0.4,
            p = math.random() * math.pi * 2,
        })
    end
    math.randomseed(os.time())
end

-- ── Parallax game background ──────────────────────────────────────────────────
-- All layers are deterministic tables built once, drawn every frame in screen
-- space with a per-layer horizontal offset based on player world position.

local bgStars     = {}   -- layer 1: tiny pixel stars
local bgMountains = {}   -- layer 2: far jagged silhouette
local bgSpires    = {}   -- layer 3: mid broken alien spires
local bgDebris    = {}   -- layer 4: near foreground rocks

local function buildBackground()
    math.randomseed(7)

    -- pixel stars: x,y,size (1 or 2px)
    for _ = 1, 120 do
        table.insert(bgStars, {
            x    = math.random(0, 1600),
            y    = math.random(4, 280),
            sz   = math.random() < 0.25 and 2 or 1,
            twk  = math.random() * math.pi * 2,   -- twinkle phase
        })
    end

    -- far mountains: series of peaks defined as {peakX, peakY, baseW}
    -- drawn as filled pixel trapezoids using stacked rectangles
    for i = 0, 28 do
        local bx = i * 60 + math.random(-10, 10)
        local h  = math.random(55, 130)
        table.insert(bgMountains, {x=bx, h=h, w=math.random(28, 55)})
    end

    -- mid spires: ruined alien towers {x, h, w, hasGap}
    for i = 0, 18 do
        local bx = i * 95 + math.random(-15, 15)
        local h  = math.random(35, 90)
        local w  = math.random(8, 20)
        table.insert(bgSpires, {
            x      = bx,
            h      = h,
            w      = w,
            broken = math.random() < 0.55,   -- jagged top
            notch  = math.random() < 0.35,   -- window notch
        })
    end

    -- near foreground debris: low boulders
    for i = 0, 14 do
        local bx = i * 120 + math.random(-20, 20)
        local h  = math.random(8, 22)
        local w  = math.random(18, 48)
        table.insert(bgDebris, {x=bx, h=h, w=w})
    end

    math.randomseed(os.time())
end

-- Pixel-art circle approximation using stacked rectangles.
-- cx,cy = centre, r = radius, filled.
local function pixelCircle(cx, cy, r)
    for row = -r, r do
        local hw = math.floor(math.sqrt(r*r - row*row) + 0.5)
        love.graphics.rectangle("fill",
            math.floor(cx - hw), math.floor(cy + row), hw*2, 1)
    end
end

local function drawGameBackground(playerWX)
    local W, H = 800, 600

    -- ── sky gradient (static, 3 bands) ───────────────────────────────────────
    love.graphics.setColor(0.06, 0.03, 0.12)
    love.graphics.rectangle("fill", 0, 0, W, H)
    love.graphics.setColor(0.08, 0.04, 0.16)
    love.graphics.rectangle("fill", 0, H*0.3, W, H*0.7)
    love.graphics.setColor(0.10, 0.05, 0.18)
    love.graphics.rectangle("fill", 0, H*0.6, W, H*0.4)

    local now = love.timer.getTime()

    -- ── pixel stars (parallax 0.02) ───────────────────────────────────────────
    local offS = (playerWX * 0.02) % 1600
    for _, st in ipairs(bgStars) do
        local sx = (st.x - offS) % 1600
        if sx < W + 4 then
            local twk = math.sin(now * 1.2 + st.twk) * 0.3 + 0.7
            love.graphics.setColor(0.82, 0.75, 1.00, twk)
            love.graphics.rectangle("fill", math.floor(sx), st.y, st.sz, st.sz)
        end
    end

    -- ── moon (fixed upper-right, very slow parallax 0.04) ────────────────────
    local moonX  = 620 - (playerWX * 0.04) % 80   -- drifts slightly
    local moonY  = 55
    local moonR  = 48   -- big moon

    -- moon glow (soft outer halo using a few semi-transparent rings)
    for i = 3, 1, -1 do
        love.graphics.setColor(0.75, 0.68, 0.95, 0.06 * (4-i))
        pixelCircle(moonX, moonY, moonR + i*5)
    end

    -- moon body
    love.graphics.setColor(0.72, 0.65, 0.88)
    pixelCircle(moonX, moonY, moonR)

    -- moon highlight (top-left bright band)
    love.graphics.setColor(0.88, 0.84, 1.00)
    pixelCircle(moonX - 8, moonY - 10, moonR - 12)

    -- pixel craters (dark recessed circles)
    love.graphics.setColor(0.52, 0.46, 0.68)
    pixelCircle(moonX + 14, moonY + 8,  10)
    pixelCircle(moonX - 16, moonY + 18,  7)
    pixelCircle(moonX + 6,  moonY - 20,  5)
    pixelCircle(moonX - 6,  moonY + 4,   4)

    -- crater inner shadow
    love.graphics.setColor(0.38, 0.32, 0.52)
    pixelCircle(moonX + 14, moonY + 8,   7)
    pixelCircle(moonX - 16, moonY + 18,  4)
    pixelCircle(moonX + 6,  moonY - 20,  3)

    -- moon dark edge (gives it a sphere feel)
    love.graphics.setColor(0.28, 0.22, 0.40)
    for row = -moonR, moonR do
        local hw = math.floor(math.sqrt(moonR*moonR - row*row) + 0.5)
        -- right-side 4px dark strip
        love.graphics.rectangle("fill",
            math.floor(moonX + hw - 4), math.floor(moonY + row), 4, 1)
        -- bottom 3px dark strip
        if row >= moonR - 5 then
            love.graphics.rectangle("fill",
                math.floor(moonX - hw), math.floor(moonY + row), hw*2, 1)
        end
    end

    -- ── far mountains (parallax 0.08) ─────────────────────────────────────────
    local horizonY = 310   -- screen Y where ground layer starts
    local offM = (playerWX * 0.08) % 1600
    love.graphics.setColor(0.12, 0.07, 0.22)
    for _, m in ipairs(bgMountains) do
        local sx = math.floor(m.x - offM) % 1600
        -- draw as solid filled triangle approximation via stacked rows
        for row = 0, m.h do
            local halfW = math.floor(m.w * 0.5 * (1 - row/m.h))
            local rx    = sx - halfW
            local ry    = horizonY - m.h + row
            if ry >= 0 and ry < H then
                love.graphics.rectangle("fill", rx, ry, halfW*2+1, 1)
            end
        end
        -- also draw mirror at sx+1600 to handle wrap
        local sx2 = sx + 1600
        if sx2 < W + m.w then
            for row = 0, m.h do
                local halfW = math.floor(m.w * 0.5 * (1 - row/m.h))
                local ry = horizonY - m.h + row
                if ry >= 0 and ry < H then
                    love.graphics.rectangle("fill", sx2-halfW, ry, halfW*2+1, 1)
                end
            end
        end
    end

    -- ── mid spires (parallax 0.18) ────────────────────────────────────────────
    local offSp = (playerWX * 0.18) % 1710
    love.graphics.setColor(0.08, 0.05, 0.16)
    for _, sp in ipairs(bgSpires) do
        for pass = 0, 1 do
            local sx = math.floor(sp.x - offSp + pass*1710)
            if sx > -sp.w and sx < W + sp.w then
                local baseY = horizonY
                local topY  = baseY - sp.h

                -- main body
                love.graphics.rectangle("fill", sx, topY, sp.w, sp.h)

                -- broken jagged top
                if sp.broken then
                    local jag = math.floor(sp.w * 0.35)
                    love.graphics.setColor(0.06, 0.03, 0.12)
                    -- bite out of top-right corner
                    love.graphics.rectangle("fill", sx + sp.w - jag, topY, jag, jag+2)
                    -- bite out of top-left corner (smaller)
                    love.graphics.rectangle("fill", sx, topY, math.floor(jag*0.5), math.floor(jag*0.6))
                    love.graphics.setColor(0.08, 0.05, 0.16)
                end

                -- window notch (dark rectangular hole)
                if sp.notch and sp.h > 30 then
                    love.graphics.setColor(0.04, 0.02, 0.08)
                    love.graphics.rectangle("fill",
                        sx + math.floor(sp.w*0.25),
                        topY + math.floor(sp.h*0.35),
                        math.floor(sp.w*0.5),
                        math.floor(sp.h*0.22))
                    love.graphics.setColor(0.08, 0.05, 0.16)
                end
            end
        end
    end

    -- ── near debris / boulders (parallax 0.30) ───────────────────────────────
    local offD = (playerWX * 0.30) % 1800
    love.graphics.setColor(0.07, 0.04, 0.13)
    for _, d in ipairs(bgDebris) do
        for pass = 0, 1 do
            local sx = math.floor(d.x - offD + pass*1800)
            if sx > -d.w and sx < W + d.w then
                local baseY = horizonY
                -- boulder: wide flat rect with slightly rounded pixel top
                love.graphics.rectangle("fill", sx, baseY - d.h, d.w, d.h)
                -- pixel highlight on top-left
                love.graphics.setColor(0.14, 0.09, 0.22, 0.60)
                love.graphics.rectangle("fill", sx+1, baseY - d.h, d.w - 2, 2)
                love.graphics.setColor(0.07, 0.04, 0.13)
            end
        end
    end

    -- ── thin horizon dust haze (static screen-space strip) ───────────────────
    for i = 1, 5 do
        local a = (0.12 / i)
        love.graphics.setColor(0.32, 0.18, 0.48, a)
        love.graphics.rectangle("fill", 0, horizonY - i*4, W, 4)
    end
end

local function drawMenuBackground(t)
    -- Deep dark purple space background
    love.graphics.setColor(0.04, 0.02, 0.10)
    love.graphics.rectangle("fill", 0, 0, 800, 600)
    love.graphics.setColor(0.06, 0.03, 0.14)
    love.graphics.rectangle("fill", 0, 200, 800, 400)
    love.graphics.setColor(0.08, 0.04, 0.18)
    love.graphics.rectangle("fill", 0, 380, 800, 220)

    -- Stars — lavender-white tint
    for _, st in ipairs(stars) do
        local a = (math.sin(t * st.s + st.p) * 0.35 + 0.65)
        love.graphics.setColor(0.80, 0.72, 1.00, a)
        love.graphics.circle("fill", st.x, st.y, st.r)
    end

    -- Nebula blobs — purple/violet hues
    local function blob(x, y, r, gr, gg, gb, a)
        love.graphics.setColor(gr, gg, gb, a * (0.6 + math.sin(t*0.4)*0.2))
        love.graphics.circle("fill", x, y, r)
    end
    blob(620, 80,  140, 0.18, 0.06, 0.28, 0.20)
    blob(150, 130, 100, 0.12, 0.05, 0.22, 0.16)
    blob(400, 50,   90, 0.20, 0.08, 0.30, 0.14)

    -- Horizon ground glow — deep violet
    for i = 1, 6 do
        local a = (0.10 / i) * (0.7 + math.sin(t*0.7)*0.2)
        love.graphics.setColor(0.28, 0.10, 0.45, a)
        love.graphics.rectangle("fill", 0, 600 - i*18, 800, 18)
    end

    -- Distant terrain silhouette — near-black purple
    love.graphics.setColor(0.06, 0.03, 0.12)
    local pts = {0,530, 60,510, 130,480, 200,505, 290,460,
                 370,490, 430,455, 520,478, 600,450,
                 680,468, 750,485, 800,475, 800,600, 0,600}
    love.graphics.polygon("fill", pts)
end

-- ── Update ───────────────────────────────────────────────────────────────────

function love.update(dt)
    dt = math.min(dt, 0.05)

    if gameState == STATE_MENU then
        menuTime = menuTime + dt
        -- Track mouse hover
        local mx, my = love.mouse.getPosition()
        menuHover = menuButtonAt(mx, my)
        -- If hovering, highlight that button (but keyboard selection stays)
        if menuHover > 0 then
            menuSelection = menuHover
        end
        return
    end

    if gameState == STATE_PAUSED then
        local mx, my = love.mouse.getPosition()
        -- check pause button hover
        pauseHover = 0
        for i, r in ipairs(pauseBtnRects) do
            if r and mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
                pauseHover     = i
                pauseSelection = i
            end
        end
        return
    end

    if gameState == STATE_INTRO then
        introTimer = introTimer + dt
        if introTimer > 0.8 and introLine < #introLines then
            introLine = introLine + 1
            introTimer = 0
        end
        return
    end

    -- PLAYING
    if ending then
        endingTimer = endingTimer + dt
        particles:update(dt, nil)
        if endingTimer % 0.3 < dt then
            particles:spawnGlow(math.random(100, 700), math.random(100, 500))
        end
        return
    end

    player:update(dt, world, gs, sprouts)
    world:update(dt)
    plants:update(dt)
    sprouts:update(dt, player.x + player.w/2, player.y + player.h/2)
    particles:update(dt, world)
    inventory:update(dt)
    gs:update(dt)
    if crafting then
        local mx, my = love.mouse.getPosition()
        crafting:update(mx, my)
        inventory:updateHover(mx, my)
    else
        local mx, my = love.mouse.getPosition()
        inventory:updateHover(mx, my)
    end

    if gs.wrStage >= 6 and not ending then
        ending      = true
        endingTimer = 0
    end
end

-- ── Draw ─────────────────────────────────────────────────────────────────────

function love.draw()
    -- ── MENU ──────────────────────────────────────────────────────────────────
    if gameState == STATE_MENU then
        local t = menuTime

        drawMenuBackground(t)

        -- Build button rects (used by hit-test too)
        for i = 1, #menuOptions do
            btnRects[i] = {
                x = BTN_X,
                y = BTN_Y0 + (i-1) * BTN_GAP,
                w = BTN_W,
                h = BTN_H,
            }
        end

        -- ── Title ────────────────────────────────────────────────────────────
        local titleY   = 110 + math.sin(t * 1.2) * 4
        local glowPulse = math.sin(t * 2.0) * 0.5 + 0.5

        -- Title glow layers
        for i = 3, 1, -1 do
            local ga = (0.12 / i) * (0.5 + glowPulse * 0.5)
            love.graphics.setColor(0.55, 0.25, 0.90, ga)
            love.graphics.setFont(titleFont)
            love.graphics.printf("VERDANT PROTOCOL", -i*2, titleY + i, 800, "center")
            love.graphics.printf("VERDANT PROTOCOL",  i*2, titleY + i, 800, "center")
        end

        -- Title main text
        love.graphics.setFont(titleFont)
        love.graphics.setColor(0.78, 0.55, 1.00)
        love.graphics.printf("VERDANT PROTOCOL", 0, titleY, 800, "center")

        -- Highlight sheen
        love.graphics.setColor(1, 1, 1, 0.12 + glowPulse * 0.08)
        love.graphics.printf("VERDANT PROTOCOL", 0, titleY, 800, "center")

        -- Subtitle
        love.graphics.setFont(subtitleFont)
        love.graphics.setColor(0.55, 0.40, 0.80, 0.80)
        love.graphics.printf("Restore the Worldroot. Save Planet Verdis.", 0, titleY + titleFont:getHeight() + 6, 800, "center")

        -- Divider line
        local lineY = BTN_Y0 - 20
        love.graphics.setColor(0.40, 0.25, 0.60, 0.45)
        love.graphics.setLineWidth(1)
        love.graphics.line(250, lineY, 550, lineY)
        love.graphics.setLineWidth(1)

        -- Buttons
        for i, opt in ipairs(menuOptions) do
            local sel = (i == menuSelection)
            local hov = (i == menuHover)
            drawMenuButton(i, opt, sel, hov, t)
        end

        -- Footer hint
        love.graphics.setFont(subtitleFont)
        love.graphics.setColor(0.42, 0.30, 0.62, 0.70)
        love.graphics.printf("↑↓ / Mouse to select   ENTER or Click to confirm", 0, 560, 800, "center")

        -- Version tag
        love.graphics.setColor(0.30, 0.20, 0.48, 0.55)
        love.graphics.printf("v0.5", 0, 580, 790, "right")

        love.graphics.setColor(1, 1, 1)
        love.graphics.setFont(normalFont)
        return
    end

    -- ── INTRO ─────────────────────────────────────────────────────────────────
    if gameState == STATE_INTRO then
        -- Deep dark purple background
        love.graphics.setColor(0.04, 0.02, 0.10)
        love.graphics.rectangle("fill", 0, 0, 800, 600)

        -- Subtle purple vignette gradient
        for i = 1, 5 do
            love.graphics.setColor(0.12, 0.06, 0.22, 0.06 * (6-i))
            love.graphics.rectangle("fill", 0, 0, 800, i * 60)
            love.graphics.rectangle("fill", 0, 600 - i*60, 800, i*60)
        end

        -- Scanlines
        for sy = 0, 600, 4 do
            love.graphics.setColor(0, 0, 0, 0.10)
            love.graphics.rectangle("fill", 0, sy, 800, 1)
        end

        love.graphics.setFont(introFont)
        for i = 1, introLine do
            local isCurrent = (i == introLine)
            local isHeader  = (i == 1)
            local alpha     = isCurrent and 1.0 or 0.50

            if introLines[i] == "" then goto continueIntro end

            if isHeader then
                love.graphics.setColor(0.78, 0.55, 1.0, alpha)
                love.graphics.setFont(menuFont)
            else
                love.graphics.setColor(0.58, 0.42, 0.88, alpha)
                love.graphics.setFont(introFont)
            end
            love.graphics.printf(introLines[i], 0, 130 + (i-1)*40, 800, "center")
            ::continueIntro::
        end

        -- Blinking cursor
        if introLine >= #introLines then
            local blink = math.floor(love.timer.getTime() * 2) % 2 == 0
            if blink then
                love.graphics.setColor(0.68, 0.48, 1.0, 0.85)
                love.graphics.printf("_", 0, 130 + (#introLines)*40, 800, "center")
            end
        end

        love.graphics.setColor(1, 1, 1)
        love.graphics.setFont(normalFont)
        return
    end

    -- ── PLAYING ───────────────────────────────────────────────────────────────
    if ending then
        drawEnding()
        return
    end

    -- draw the world (shared by playing + paused)
    drawGameBackground(player.x)

    local playerScreenX = 400
    local playerScreenY = 300 + inventory:getCameraOffset()

    love.graphics.push()
    love.graphics.translate(playerScreenX, playerScreenY)
    love.graphics.scale(zoom, zoom)
    love.graphics.translate(-player.x - player.w/2, -player.y - player.h/2)

    local mx, my = love.mouse.getPosition()
    local mwx = mx / zoom - playerScreenX/zoom + player.x + player.w/2
    local mwy = my / zoom - playerScreenY/zoom + player.y + player.h/2

    world:draw(player.x + player.w/2, player.y + player.h/2, gs.wrStage, mwx, mwy, zoom)
    plants:draw()
    sprouts:draw()
    particles:draw()
    player:draw()
    love.graphics.pop()

    player:drawHUD()
    inventory:draw()
    gs:drawHUD()
    gs:drawChestUI(inventory)
    if crafting then crafting:draw() end

    -- ── PAUSE OVERLAY ─────────────────────────────────────────────────────────
    if gameState == STATE_PAUSED then
        -- dim backdrop
        love.graphics.setColor(0.02, 0.01, 0.06, 0.72)
        love.graphics.rectangle("fill", 0, 0, 800, 600)

        -- panel — matches inventory style exactly
        local PW, PH = 260, 260
        local PX     = (800 - PW) / 2
        local PY     = (600 - PH) / 2
        local R      = 9

        love.graphics.setColor(0.06, 0.04, 0.12, 0.95)
        love.graphics.rectangle("fill", PX, PY, PW, PH, R)
        love.graphics.setColor(0.40, 0.28, 0.65, 0.75)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", PX, PY, PW, PH, R)
        love.graphics.setLineWidth(1)

        -- top gloss strip
        love.graphics.setColor(1, 1, 1, 0.05)
        love.graphics.rectangle("fill", PX+3, PY+3, PW-6, 14, R-2)

        -- title
        love.graphics.setFont(menuFont)
        love.graphics.setColor(0.72, 0.52, 1.0)
        love.graphics.printf("PAUSED", PX, PY+16, PW, "center")

        -- divider
        love.graphics.setColor(0.35, 0.25, 0.55, 0.50)
        love.graphics.rectangle("fill", PX+20, PY+42, PW-40, 1)

        -- buttons
        local BW, BH = PW - 40, 38
        local BX     = PX + 20
        local BY0    = PY + 52
        local BGAP   = 46

        for i, opt in ipairs(pauseOptions) do
            local by  = BY0 + (i-1)*BGAP
            local sel = (i == pauseSelection)
            local hov = (i == pauseHover)

            pauseBtnRects[i] = {x=BX, y=by, w=BW, h=BH}

            -- shadow
            love.graphics.setColor(0, 0, 0, 0.30)
            love.graphics.rectangle("fill", BX+2, by+3, BW, BH, 7)

            -- body
            if sel then
                love.graphics.setColor(0.20, 0.12, 0.36, 0.98)
            elseif hov then
                love.graphics.setColor(0.14, 0.09, 0.26, 0.90)
            else
                love.graphics.setColor(0.09, 0.06, 0.16, 0.90)
            end
            love.graphics.rectangle("fill", BX, by, BW, BH, 7)

            -- gloss
            love.graphics.setColor(1, 1, 1, sel and 0.10 or 0.04)
            love.graphics.rectangle("fill", BX+2, by+2, BW-4, BH/2-2, 5)

            -- border
            if sel then
                love.graphics.setColor(0.68, 0.48, 1.0, 1.0)
                love.graphics.setLineWidth(2)
            else
                love.graphics.setColor(0.30, 0.22, 0.50, 0.60)
                love.graphics.setLineWidth(1)
            end
            love.graphics.rectangle("line", BX, by, BW, BH, 7)
            love.graphics.setLineWidth(1)

            -- arrow
            if sel then
                local pulse = math.sin(love.timer.getTime() * 5) * 0.25 + 0.75
                love.graphics.setColor(0.68, 0.48, 1.0, pulse)
                love.graphics.print("▶", BX+10, by + BH/2 - 9)
            end

            -- label
            love.graphics.setFont(menuFont)
            if sel then
                love.graphics.setColor(0.85, 0.65, 1.0)
            elseif hov then
                love.graphics.setColor(0.72, 0.52, 0.95)
            else
                love.graphics.setColor(0.48, 0.36, 0.72)
            end
            love.graphics.printf(opt, BX, by + BH/2 - menuFont:getHeight()/2, BW, "center")
        end

        -- hint
        love.graphics.setFont(subtitleFont)
        love.graphics.setColor(0.35, 0.26, 0.55, 0.65)
        love.graphics.printf("ESC to resume   ENTER or Click to select", PX, PY+PH-18, PW, "center")

        love.graphics.setFont(normalFont)
    end

    love.graphics.setColor(1, 1, 1)
end

-- ── Ending ────────────────────────────────────────────────────────────────────

function drawEnding()
    local t    = endingTimer
    local fade = math.min(1, t / 2)

    love.graphics.setColor(0.08*fade, 0.18*fade, 0.08*fade)
    love.graphics.rectangle("fill", 0, 0, 800, 600)

    for i = 8, 1, -1 do
        local r = i*40 + math.sin(t*0.8)*15
        local a = (0.06/i) * fade
        love.graphics.setColor(0.2, 0.95, 0.35, a)
        love.graphics.circle("fill", 400, 320, r)
    end

    particles:draw()

    local ta = math.min(1, math.max(0, (t-1.5)/1.5))
    love.graphics.setColor(0.4, 1.0, 0.5, ta)
    love.graphics.printf("WORLDROOT RESTORED", 0, 200, 800, "center")

    love.graphics.setColor(0.8, 1.0, 0.8, ta * 0.85)
    love.graphics.printf("The beacon fires. Rescue is on its way.", 0, 245, 800, "center")

    love.graphics.setColor(0.55, 0.85, 0.60, ta * 0.7)
    love.graphics.printf("Planet Verdis will live on.", 0, 270, 800, "center")

    local pr = (t * 80) % 300
    love.graphics.setColor(0.3, 1, 0.4, math.max(0, 0.5 - pr/300))
    love.graphics.circle("line", 400, 320, pr)

    if t > 3 then
        love.graphics.setColor(1, 1, 1, math.min(1, t-3))
        love.graphics.printf("Thank you for playing  ·  Press ESC to quit", 0, 560, 800, "center")
    end
end

-- ── Input ────────────────────────────────────────────────────────────────────

function love.keypressed(key)
    if gameState == STATE_MENU then
        if key == "up" or key == "w" then
            menuSelection = math.max(1, menuSelection - 1)
            menuHover = 0
        elseif key == "down" or key == "s" then
            menuSelection = math.min(#menuOptions, menuSelection + 1)
            menuHover = 0
        elseif key == "return" or key == "kpenter" then
            activateMenuOption(menuSelection)
        end
        return
    end

    if gameState == STATE_INTRO then
        gameState = STATE_PLAYING
        return
    end

    if ending then
        if key == "escape" then love.event.quit() end
        return
    end

    -- Crafting menu
    if crafting and crafting.open then
        crafting:keypressed(key)
        return
    end

    -- Pause menu navigation
    if gameState == STATE_PAUSED then
        if key == "escape" then
            gameState = STATE_PLAYING
        elseif key == "up" or key == "w" then
            pauseSelection = math.max(1, pauseSelection - 1)
            pauseHover = 0
        elseif key == "down" or key == "s" then
            pauseSelection = math.min(#pauseOptions, pauseSelection + 1)
            pauseHover = 0
        elseif key == "return" or key == "kpenter" then
            activatePauseOption(pauseSelection)
        end
        return
    end

    -- Normal gameplay
    if key == "escape" then
        -- close crafting first if open
        if crafting and crafting.open then
            crafting.open = false
            return
        end
        pauseSelection = 1
        pauseHover     = 0
        gameState      = STATE_PAUSED
        return
    end

    -- route keys to crafting panel if open
    if crafting and crafting.open then
        crafting:keypressed(key)
        return
    end

    inventory:keypressed(key)

    if key == "tab" then return end  -- consumed by inventory

    if key == "e" then
        local job = sprouts:interactNearest()
        if job then gs:addNotice("Sprout job: " .. job) end
    end

    if key == "f5" then
        gs:save(world, player, inventory, sprouts, plants)
    end

    if key == "f9" then
        local ok, msg = gs:load(world, player, inventory, sprouts, plants)
        if not ok then gs:addNotice(msg or "Load failed.") end
    end
end

function love.mousepressed(x, y, button)
    -- always let inventory handle context menu close first
    if gameState == STATE_PLAYING and not ending then
        if inventory.ctxOpen then
            inventory:mousepressed(x, y, button)
            return
        end
    end

    if button ~= 1 then
        if gameState == STATE_PLAYING and not ending then
            if gs.chestOpen then
                gs:chestClick(x, y, inventory, sprouts, world)
                return
            end
            if crafting and crafting.open then return end
            -- right-click on hotbar: open context menu
            if inventory:mousepressed(x, y, button) then return end
            local cx = math.floor(player.x - 400 + player.w/2)
            local cy = math.floor(player.y - 300 + player.h/2)
            player:mousepressed(x + cx, y + cy, button, world, inventory, gs, sprouts)
        end
        return
    end

    -- Left click
    if gameState == STATE_MENU then
        local idx = menuButtonAt(x, y)
        if idx > 0 then
            menuSelection = idx
            activateMenuOption(idx)
        end
        return
    end

    if gameState == STATE_INTRO then
        gameState = STATE_PLAYING
        return
    end

    if gameState == STATE_PAUSED then
        for i, r in ipairs(pauseBtnRects) do
            if r and x >= r.x and x <= r.x+r.w and y >= r.y and y <= r.y+r.h then
                pauseSelection = i
                activatePauseOption(i)
                return
            end
        end
        return
    end

    if ending then return end

    if crafting and crafting.open then
        crafting:mousepressed(x, y)
        return
    end

    if gs.chestOpen then
        gs:chestClick(x, y, inventory, sprouts, world)
        return
    end

    -- left click on hotbar selects slot
    if inventory:mousepressed(x, y, button) then return end

    local cx = math.floor(player.x - 400 + player.w/2)
    local cy = math.floor(player.y - 300 + player.h/2)
    player:mousepressed(x + cx, y + cy, button, world, inventory, gs, sprouts)
end

function love.mousereleased(x, y, button)
    if inventory then inventory:mousereleased(x, y, button) end
    if gameState ~= STATE_PLAYING then return end
    if button == 1 then
        player:stopMining(world)
    end
end

function love.mousemoved(x, y)
    if inventory then inventory:mousemoved(x, y) end
end

function love.wheelmoved(x, y)
    if gameState ~= STATE_PLAYING then return end
    if y > 0 then
        zoom = math.min(2.0, zoom * 1.15)
    elseif y < 0 then
        zoom = math.max(0.7, zoom / 1.15)
    end
end

-- Build star and background tables on load (after math.randomseed)
buildStars()
buildBackground()