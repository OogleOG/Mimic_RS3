local API = require("api")

-- Get configuration from CONFIG table (populated by config.lua)
local function getConfig()
    if not CONFIG then
        print("[Giant Mimic] ERROR: CONFIG not found! Make sure config.lua is in the script directory.")
        return nil
    end
    
    local difficulty = "BEGINNER" -- default
    
    -- Debug: print what we're getting
    print("[Giant Mimic] CONFIG.difficulty raw value = " .. tostring(CONFIG.difficulty) .. " (type: " .. type(CONFIG.difficulty) .. ")")
    
    if CONFIG.difficulty ~= nil then
        -- Check if it's already a string (Elite, Hard, etc)
        if type(CONFIG.difficulty) == "string" then
            local diffStr = CONFIG.difficulty:upper()
            if diffStr == "BEGINNER" or diffStr == "MEDIUM" or diffStr == "HARD" or diffStr == "ELITE" then
                difficulty = diffStr
            end
        else
            -- It's a number (dropdown index 0-3)
            local difficultyMap = {
                [0] = "BEGINNER",
                [1] = "MEDIUM", 
                [2] = "HARD",
                [3] = "ELITE"
            }
            local diffIndex = tonumber(CONFIG.difficulty)
            if diffIndex then
                difficulty = difficultyMap[diffIndex] or "BEGINNER"
            end
        end
    end
    
    print("[Giant Mimic] Selected difficulty: " .. difficulty)
    
    return {
        difficulty = difficulty,
        activateSoulSplit = CONFIG.activateSoulSplit or false,
        useSurge = CONFIG.useSurge or false,
        activateOverloads = CONFIG.activateOverloads or false,
        useFood = CONFIG.useFood or false,
        useExcalibur = CONFIG.useExcalibur or false,
        useElvenRitualShard = false, -- Disabled
        useAltar = CONFIG.useAltar or false,
        useInvokeDeath = CONFIG.useInvokeDeath or false,
        
        -- Necro prayers
        activateSanctity = CONFIG.activateSanctity or false,
        activateHandOfDoom = CONFIG.activateHandOfDoom or false,
        activateAcceleratedDecay = CONFIG.activateAcceleratedDecay or false,
        
        -- Range prayers
        activateRigour = CONFIG.activateRigour or false,
        activateEagleEye = CONFIG.activateEagleEye or false,
        activateOverpoweringForce = CONFIG.activateOverpoweringForce or false,
        
        -- Melee prayers
        activatePiety = CONFIG.activatePiety or false,
        activateChivalry = CONFIG.activateChivalry or false,
        
        -- Magic prayers
        activateOvercharge = CONFIG.activateOvercharge or false,
        activateMysticMight = CONFIG.activateMysticMight or false,
        activateAugury = CONFIG.activateAugury or false,
        
        -- Curses
        activateAnguish = CONFIG.activateAnguish or false,
        activateTurmoil = CONFIG.activateTurmoil or false,
        activateTorment = CONFIG.activateTorment or false,
        activateSorrow = CONFIG.activateSorrow or false,
        activateMalevolence = CONFIG.activateMalevolence or false,
        activateDesolation = CONFIG.activateDesolation or false,
        activateAffliction = CONFIG.activateAffliction or false,
        activateRuination = CONFIG.activateRuination or false
    }
end

local config = getConfig()
if not config then
    print("[Giant Mimic] Script stopped - config.lua not found or CONFIG is nil")
    return
end

-- State variables
local botState = "NOT_LOGGED_IN"
local mimicKillCounter = 0
local lastSurgeTime = 0
local invokeDeathUsed = false
local scriptStartTime = API.SystemTime()
local presetLoaded = false
local waitingForPreset = false
local mimicSpawned = false
local lastPrayerSwitch = 0
local lastSeenAnimation = -1
local lastAnimationTime = 0
local lastAttackTime = 0
local seenProjectiles = {}  -- Track which projectiles we've already reacted to

-- Constants
local SURGE_COOLDOWN = 2500
local PRAYER_SWITCH_COOLDOWN = 600
local ATTACK_COOLDOWN = 3000  -- Don't spam attack more than once per 3 seconds

-- Animation IDs from Java script
local CHARGE_ANIMATION_ID = 28071  -- Charge attack (melee)
local LEAP_ANIMATION_ID = 28074    -- Leap attack (melee) 
local COIN_ATTACK_ANIMATION_ID = 28080  -- Coin attack (magic)

-- Projectile IDs (use these instead of animations)
local PROJECTILE_COINS = 2263   -- Magic coins - appears in groups of 3-8
local PROJECTILE_JUMP = 6042    -- Jump/Leap attack - need to surge
local PROJECTILE_UNKNOWN = 8044 -- Unknown attack type

local lastCoinDodge = 0
local lastJumpDodge = 0
local COIN_DODGE_COOLDOWN = 3000 -- Don't dodge coins more than once per 3 seconds
local JUMP_DODGE_COOLDOWN = 5000 -- Don't surge more than once per 5 seconds

-- ==================== HELPER FUNCTIONS (DEFINE FIRST) ====================

local function log(message)
    print("[Giant Mimic] " .. message)
end

local function getElapsedTime()
    return (API.SystemTime() - scriptStartTime) / 1000
end

local function getHealthPercentage()
    local hp = API.GetHP_()
    local maxHp = API.GetHPMax_()
    if hp >= 0 and maxHp > 0 then
        return (hp / maxHp) * 100
    end
    return 0
end

local function getPrayerPercentage()
    local prayer = API.GetPray_()
    local maxPrayer = API.GetPrayMax_()
    if prayer >= 0 and maxPrayer > 0 then
        return (prayer / maxPrayer) * 100
    end
    return 0
end

local function isOverloadActive()
    local overloadIds = {49039, 33210, 26093}
    for _, id in ipairs(overloadIds) do
        local buff = API.Buffbar_GetIDstatus(id, false)
        if buff.id ~= 0 then
            return true
        end
    end
    return false
end

local function isExcaliburOnCooldown()
    return API.VB_GetBit(22838, 0) ~= 0
end

-- ==================== PRAYER FUNCTIONS ====================

local function enablePrayer(prayerName)
    local ab = API.GetABs_name(prayerName, true)
    if ab.id ~= 0 then
        API.DoAction_Ability(prayerName, 1, API.OFF_ACT_GeneralInterface_route)
        API.RandomSleep2(1550, 150, 350)
        log("Enabled " .. prayerName)
        return true
    end
    return false
end

local function switchToMeleePrayer()
    if API.GetVarbitValue(16768) == 0 then
        enablePrayer("Deflect Melee")
    elseif API.GetVarbitValue(16743) == 0 then
        enablePrayer("Protect from Melee")
    end
end

local function switchToMagicPrayer()
    if API.GetVarbitValue(16770) == 0 then
        enablePrayer("Deflect Magic")
    elseif API.GetVarbitValue(16745) == 0 then
        enablePrayer("Protect from Magic")
    end
end

local function switchToRangedPrayer()
    if API.GetVarbitValue(16769) == 0 then
        enablePrayer("Deflect Missiles")
    elseif API.GetVarbitValue(16744) == 0 then
        enablePrayer("Protect from Missiles")
    end
end

local function activateSelectedPrayers()
    if config.activateSorrow and API.GetVarbitValue(53279) == 0 then
        enablePrayer("Sorrow")
    end
    if config.activateSoulSplit and API.GetVarbitValue(16779) == 0 then
        enablePrayer("Soul Split")
    end
    if config.activateSanctity and API.GetVarbitValue(53273) == 0 then
        enablePrayer("Sanctity")
    end
    if config.activateHandOfDoom and API.GetVarbitValue(53271) == 0 then
        enablePrayer("Hand of Doom")
    end
    if config.activateAcceleratedDecay and API.GetVarbitValue(53272) == 0 then
        enablePrayer("Accelerated Decay")
    end
    if config.activateRigour and API.GetVarbitValue(16760) == 0 then
        enablePrayer("Rigour")
    end
    if config.activateEagleEye and API.GetVarbitValue(16751) == 0 then
        enablePrayer("Eagle Eye")
    end
    if config.activateOverpoweringForce and API.GetVarbitValue(16753) == 0 then
        enablePrayer("Overpowering Force")
    end
    if config.activatePiety and API.GetVarbitValue(16757) == 0 then
        enablePrayer("Piety")
    end
    if config.activateChivalry and API.GetVarbitValue(16756) == 0 then
        enablePrayer("Chivalry")
    end
    if config.activateOvercharge and API.GetVarbitValue(16754) == 0 then
        enablePrayer("Overcharge")
    end
    if config.activateMysticMight and API.GetVarbitValue(16752) == 0 then
        enablePrayer("Mystic Might")
    end
    if config.activateAugury and API.GetVarbitValue(16759) == 0 then
        enablePrayer("Augury")
    end
    if config.activateAnguish and API.GetVarbitValue(16783) == 0 then
        enablePrayer("Anguish")
    end
    if config.activateTurmoil and API.GetVarbitValue(16780) == 0 then
        enablePrayer("Turmoil")
    end
    if config.activateTorment and API.GetVarbitValue(16784) == 0 then
        enablePrayer("Torment")
    end
    if config.activateMalevolence and API.GetVarbitValue(34866) == 0 then
        enablePrayer("Malevolence")
    end
    if config.activateDesolation and API.GetVarbitValue(34867) == 0 then
        enablePrayer("Desolation")
    end
    if config.activateAffliction and API.GetVarbitValue(34868) == 0 then
        enablePrayer("Affliction")
    end
    if config.activateRuination and API.GetVarbitValue(53280) == 0 then
        enablePrayer("Ruination")
    end
end

-- ==================== HEALING & UTILITY ====================

local function healIfNecessary()
    local healthPerc = getHealthPercentage()
    
    if config.useExcalibur and healthPerc < 90 and not isExcaliburOnCooldown() then
        if API.DoAction_Inventory1("Augmented enhanced Excalibur", 0, 1, API.OFF_ACT_GeneralInterface_route) then
            log("Used Excalibur")
            API.RandomSleep2(800, 100, 200)
            return true
        end
    end
    
    if config.useFood and healthPerc < 70 then
        local inv = Inventory:GetItems()
        for _, item in ipairs(inv) do
            if item.name:find("food") or item.name:find("shark") or item.name:find("rocktail") or item.name:find("sailfish") then
                if API.DoAction_Inventory1(item.id, 0, 1, API.OFF_ACT_GeneralInterface_route) then
                    log("Ate food: " .. item.name)
                    API.RandomSleep2(1600, 200, 400)
                    return true
                end
            end
        end
    end
    
    return false
end

local function restorePrayerIfNecessary()
    -- Elven Shard disabled - doesn't work properly
    return false
end

-- ==================== COMBAT FUNCTIONS ====================

local function checkMimicSpawn()
    local npcs = API.ReadAllObjectsArray({1}, {-1}, {"Giant Mimic"})
    return #npcs > 0
end

local function getMimic()
    local npcs = API.ReadAllObjectsArray({1}, {-1}, {"Giant Mimic"})
    if #npcs > 0 then
        local mimic = npcs[1]
        
        -- Try to read animation from multiple possible fields
        local anim = mimic.Animation or -1
        local animId = mimic.AnimationId or -1
        
        -- Log if we find any animation
        if anim ~= -1 or animId ~= -1 then
            log("DEBUG: Mimic.Animation=" .. tostring(anim) .. ", Mimic.AnimationId=" .. tostring(animId))
        end
        
        return mimic
    end
    return nil
end

local function getMinimic()
    local npcs = API.ReadAllObjectsArray({1}, {-1}, {"Minimic"})
    if #npcs > 0 then
        return npcs[1]
    end
    return nil
end

local function useSurge()
    log("DEBUG: Attempting to use Surge...")
    local ab = API.GetABs_name("Surge", false)
    if ab then
        log("DEBUG: Surge ability found, ID: " .. tostring(ab.id))
        if ab.id ~= 0 then
            log("DEBUG: Using Surge ability!")
            API.DoAction_Ability_Direct(ab, 1, API.OFF_ACT_GeneralInterface_route)
            API.RandomSleep2(600, 0, 0)
            return true
        else
            log("DEBUG: Surge ability ID is 0!")
        end
    else
        log("DEBUG: Surge ability NOT FOUND!")
    end
    return false
end

local function movePlayerToSide(distance)
    log("DEBUG: movePlayerToSide called with distance: " .. distance)
    local player = API.PlayerCoordfloat()
    if not player then
        log("DEBUG: Player position is nil!")
        return false
    end
    
    log("DEBUG: Player at X:" .. player.x .. " Y:" .. player.y .. " Z:" .. player.z)
    
    local offsets = {
        {distance, 0}, {-distance, 0}, {0, distance}, {0, -distance}
    }
    
    -- Shuffle
    for i = #offsets, 2, -1 do
        local j = math.random(i)
        offsets[i], offsets[j] = offsets[j], offsets[i]
    end
    
    for _, offset in ipairs(offsets) do
        local newX = player.x + offset[1]
        local newY = player.y + offset[2]
        log("DEBUG: Trying to move to X:" .. newX .. " Y:" .. newY)
        local targetTile = API.CreateFFPOINT(newX, newY, player.z)
        API.DoAction_WalkerF(targetTile)
        log("DEBUG: Movement command sent!")
        return true
    end
    
    log("DEBUG: Failed to find valid movement!")
    return false
end

local function checkForSpecialAttacks()
    local projectiles = API.ReadAllObjectsArray({5}, {-1}, {})
    
    if #projectiles == 0 then
        return nil
    end
    
    -- Count projectile types
    local coinCount = 0
    local jumpCount = 0
    local unknownCount = 0
    
    for _, proj in ipairs(projectiles) do
        local projId = proj.Id
        if projId == PROJECTILE_COINS then
            coinCount = coinCount + 1
        elseif projId == PROJECTILE_JUMP then
            jumpCount = jumpCount + 1
        elseif projId == PROJECTILE_UNKNOWN then
            unknownCount = unknownCount + 1
        end
    end
    
    local currentTime = API.SystemTime()
    
    -- Coin attack = multiple 2263 projectiles (usually 5+, not just 3)
    -- Make it more strict so we don't false detect
    if coinCount >= 5 and (currentTime - lastCoinDodge) >= COIN_DODGE_COOLDOWN then
        log("!!! COIN ATTACK DETECTED (" .. coinCount .. " projectiles)! MOVING NOW !!!")
        movePlayerToSide(2)
        lastCoinDodge = currentTime
        return "COINS"
    end
    
    -- Log what we see for debugging (reduced frequency)
    if math.random(1, 50) == 1 and #projectiles > 0 then
        log("Projectiles: Coins=" .. coinCount .. ", Jump=" .. jumpCount .. ", Unknown=" .. unknownCount)
    end
    
    return nil
end

local function handleCombat()
    if not mimicSpawned then
        mimicSpawned = checkMimicSpawn()
        if not mimicSpawned then
            botState = "WAIT_FOR_SPAWN"
            return
        end
    end
    
    local mimic = getMimic()
    local minimic = getMinimic()
    
    if mimic then
        local mimicHealth = mimic.Health or 0
        local mimicMaxHealth = mimic.HealthMax or 100000
        local currentTime = API.SystemTime()
        
        local isInteracting = API.ReadLpInteracting()
        
        -- Check for animations
        local animationId = mimic.Animation or -1
        local animationId2 = mimic.AnimationId or -1
        
        -- Try both animation fields
        local activeAnim = (animationId ~= -1) and animationId or animationId2
        
        -- ONLY surge on LEAP animation (28074) - NOT charge
        if activeAnim == LEAP_ANIMATION_ID and config.useSurge and (currentTime - lastJumpDodge) >= JUMP_DODGE_COOLDOWN then
            log("!!! LEAP/JUMP ANIMATION (28074)! USING SURGE !!!")
            if useSurge() then
                lastJumpDodge = currentTime
                lastSurgeTime = currentTime
            end
        end
        
        -- Check for projectile attacks (coins only now)
        checkForSpecialAttacks()
        
        -- Attack minimic first if present
        if minimic then
            if not isInteracting or isInteracting.Id ~= minimic.Id then
                API.DoAction_NPC__Direct(0x29, API.OFF_ACT_InteractNPC_route, minimic)
                API.RandomSleep2(600, 100, 200)
            end
            return
        end
        
        -- Attack mimic (with cooldown to prevent spam)
        if (not isInteracting or isInteracting.Id ~= mimic.Id) and (currentTime - lastAttackTime) > ATTACK_COOLDOWN then
            API.DoAction_NPC__Direct(0x29, API.OFF_ACT_InteractNPC_route, mimic)
            lastAttackTime = currentTime
            API.RandomSleep2(600, 100, 200)
        end
        
        -- Healing & prayer
        if healIfNecessary() then return end
        if restorePrayerIfNecessary() then return end
        
        -- Overload
        if config.activateOverloads and not isOverloadActive() then
            if API.DoAction_Inventory1(15332, 0, 1, API.OFF_ACT_GeneralInterface_route) then
                log("Used Overload")
                API.RandomSleep2(1200, 200, 400)
                return
            end
        end
        
        -- Invoke Death
        if config.useInvokeDeath and not invokeDeathUsed and mimicMaxHealth > 0 then
            local healthPercent = (mimicHealth / mimicMaxHealth)
            if healthPercent <= 0.205 then
                log("Using Invoke Death at " .. math.floor(healthPercent * 100) .. "% HP!")
                API.DoAction_Ability("Invoke Death", 1, API.OFF_ACT_GeneralInterface_route)
                invokeDeathUsed = true
                return
            end
        end
        
        activateSelectedPrayers()
        API.RandomSleep2(100, 50, 100)
    else
        mimicSpawned = false
        mimicKillCounter = mimicKillCounter + 1
        invokeDeathUsed = false
        log("Mimic killed! Total kills: " .. mimicKillCounter)
        botState = "PICKUP_LOOT"
    end
end

-- ==================== BANKING & SETUP ====================

local function navigateToWarsRetreat()
    log("Navigating to War's Retreat")
    
    local bankChest = API.GetAllObjArray1({114750}, 50, {12})
    if bankChest and #bankChest > 0 then
        log("Already at War's Retreat")
        API.RandomSleep2(1000, 200, 300)
        botState = "LOAD_PRESET"
        return
    end
    
    log("Teleporting to War's Retreat")
    local teleAb = API.GetABs_name("War's Retreat Teleport", false)
    if teleAb and teleAb.id ~= 0 then
        API.DoAction_Ability_Direct(teleAb, 1, API.OFF_ACT_GeneralInterface_route)
        log("Teleport initiated...")
        API.RandomSleep2(8000, 500, 1000)
    else
        log("ERROR: War's Retreat Teleport not found!")
        botState = "STOPPED"
        return
    end
    
    botState = "LOAD_PRESET"
end

local function loadPreset()
    log("Loading preset")
    
    local bankChest = API.GetAllObjArray1({114750}, 50, {12})
    
    if not bankChest or #bankChest == 0 then
        log("ERROR: Bank chest not found!")
        API.RandomSleep2(2000, 300, 500)
        botState = "NAVIGATING_TO_WARS_RETREAT"
        return
    end
    
    log("Using Load Last Preset option on bank chest")
    API.DoAction_Object_Direct(0x2e, API.OFF_ACT_GeneralObject_route3, bankChest[1])
    API.RandomSleep2(3000, 500, 800)
    
    presetLoaded = true
    botState = "REFILL_PRAYER"
    log("Preset loaded!")
end

local function refillPrayer()
    if not config.useAltar then
        log("Skipping altar (disabled)")
        botState = "USE_TOKEN"
        return
    end
    
    log("Refilling prayer at altar")
    
    local altar = API.GetAllObjArray1({114748}, 20, {0})
    if altar and #altar > 0 then
        log("Praying at altar")
        API.DoAction_Object_Direct(0x29, API.OFF_ACT_GeneralObject_route0, altar[1])
        API.RandomSleep2(3000, 300, 500)
        botState = "USE_TOKEN"
    else
        log("Altar not found, skipping")
        botState = "USE_TOKEN"
    end
end

local function useToken()
    log("Using Mimic kill token")
    
    if API.DoAction_Inventory1("Mimic kill token", 0, 1, API.OFF_ACT_GeneralInterface_route) then
        log("Token used, waiting for dialog...")
        API.RandomSleep2(2000, 200, 400)
        
        local dialogOpen = false
        for i = 1, 10 do
            if API.Check_Dialog_Open() then
                dialogOpen = true
                log("Dialog opened")
                break
            end
            API.RandomSleep2(300, 50, 100)
        end
        
        if not dialogOpen then
            log("Dialog didn't open, retrying...")
            return
        end
        
        log("Pressing 1 to confirm")
        API.KeyboardPress32(0x31, 0)
        API.RandomSleep2(1500, 200, 300)
        
        local difficultyKey = 0x31
        if config.difficulty == "BEGINNER" then
            difficultyKey = 0x31
            log("Selecting BEGINNER")
        elseif config.difficulty == "MEDIUM" then
            difficultyKey = 0x32
            log("Selecting MEDIUM")
        elseif config.difficulty == "HARD" then
            difficultyKey = 0x33
            log("Selecting HARD")
        elseif config.difficulty == "ELITE" then
            difficultyKey = 0x34
            log("Selecting ELITE")
        end
        
        API.KeyboardPress32(difficultyKey, 0)
        API.RandomSleep2(3000, 500, 800)
        
        log("Teleported to arena!")
        botState = "WAIT_FOR_SPAWN"
    else
        log("No tokens found!")
        botState = "STOPPED"
    end
end

local function pickupLoot()
    log("Picking up loot")
    
    local lootNames = {
        "Small loot chest",
        "Medium loot chest",
        "Large loot chest",
        "Huge loot chest",
        "Mimic plushie",
        "Mimic tongue cape"
    }
    
    for _, name in ipairs(lootNames) do
        local items = API.ReadAllObjectsArray({3}, {-1}, {name})
        if #items > 0 then
            API.DoAction_G_Items_Direct(0x35, API.OFF_ACT_Pickup_route, items[1])
            API.RandomSleep2(2000, 300, 500)
        end
    end
    
    botState = "NAVIGATING_TO_WARS_RETREAT"
end

-- ==================== MAIN LOOP ====================

local function mainLoop()
    if not API.PlayerLoggedIn() then
        botState = "NOT_LOGGED_IN"
        API.RandomSleep2(3000, 500, 1000)
        return
    end
    
    if botState == "NOT_LOGGED_IN" then
        botState = "NAVIGATING_TO_WARS_RETREAT"
    elseif botState == "NAVIGATING_TO_WARS_RETREAT" then
        navigateToWarsRetreat()
    elseif botState == "LOAD_PRESET" then
        loadPreset()
    elseif botState == "REFILL_PRAYER" then
        refillPrayer()
    elseif botState == "USE_TOKEN" then
        useToken()
    elseif botState == "WAIT_FOR_SPAWN" then
        if checkMimicSpawn() then
            botState = "COMBAT"
        else
            API.RandomSleep2(100, 50, 100)
        end
    elseif botState == "COMBAT" then
        handleCombat()
    elseif botState == "PICKUP_LOOT" then
        pickupLoot()
    elseif botState == "STOPPED" then
        log("Script stopped")
        return false
    end
    
    return true
end

-- ==================== SCRIPT START ====================

log("Giant Mimic Script Started")
log("Difficulty: " .. config.difficulty)

while API.Read_LoopyLoop() do
    if not mainLoop() then
        break
    end
    API.RandomSleep2(600, 100, 200)
end

log("Script ended. Total kills: " .. mimicKillCounter)