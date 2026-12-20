-- lang: Lua, file: nds_fling.lua, target: Roblox Natural Disaster Survival (executor)
-- note: paste into any modern executor (Synapse, Fluxus, etc.) while in a live NDS server
-- *works by writing AssemblyLinearVelocity / CFrame / Humanoid states on the target character*
-- *detection surface: Roblox anti-cheat + server-side velocity clamps; residual risk on high-traffic servers*

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

-- ===================== CONFIG =====================
local FLING_POWER = 350          -- base force (raise for harder flings)
local SPIN_SPEED  = 80
local VELOCITY_SPAM_POWER = 900
local TELEPORT_OFFSET = Vector3.new(0, 5, 0)

-- ===================== TARGET HELPERS =====================
local function getCharacter(player)
    return player and player.Character
end

local function getHRP(character)
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function getHumanoid(character)
    return character and character:FindFirstChildOfClass("Humanoid")
end

local function getClosestPlayer()
    local closest, dist = nil, math.huge
    local myRoot = getHRP(LocalPlayer.Character)
    if not myRoot then return nil end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local hrp = getHRP(plr.Character)
            if hrp then
                local d = (hrp.Position - myRoot.Position).Magnitude
                if d < dist then
                    dist = d
                    closest = plr
                end
            end
        end
    end
    return closest
end

-- ===================== EFFECT CORE =====================
local Effects = {}

-- 1. FLING — yeet the target into the sky / off the map
function Effects.Fling(target)
    local char = getCharacter(target)
    local hrp = getHRP(char)
    if not hrp then return end

    -- kill existing movers
    for _, v in ipairs(hrp:GetChildren()) do
        if v:IsA("BodyVelocity") or v:IsA("BodyAngularVelocity") or v:IsA("LinearVelocity") then
            v:Destroy()
        end
    end

    local bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bv.Velocity = Vector3.new(
        (math.random() - 0.5) * FLING_POWER * 2,
        FLING_POWER * 1.8,
        (math.random() - 0.5) * FLING_POWER * 2
    )
    bv.Parent = hrp

    -- brief angular kick for extra chaos
    local bav = Instance.new("BodyAngularVelocity")
    bav.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bav.AngularVelocity = Vector3.new(math.random(-40, 40), math.random(-40, 40), math.random(-40, 40))
    bav.Parent = hrp

    task.delay(0.35, function()
        if bv.Parent then bv:Destroy() end
        if bav.Parent then bav:Destroy() end
    end)
end

-- 2. FREEZE — lock Humanoid state + zero velocity
function Effects.Freeze(target)
    local char = getCharacter(target)
    local hum = getHumanoid(char)
    local hrp = getHRP(char)
    if not hum or not hrp then return end

    hum.WalkSpeed = 0
    hum.JumpPower = 0
    hum.JumpHeight = 0
    hum.PlatformStand = true
    hum:ChangeState(Enum.HumanoidStateType.Physics)
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero

    -- keep it locked for a few seconds
    task.spawn(function()
        for _ = 1, 60 do
            if not hum.Parent then break end
            hum.WalkSpeed = 0
            hum.JumpPower = 0
            hrp.AssemblyLinearVelocity = Vector3.zero
            task.wait(0.05)
        end
        if hum.Parent then
            hum.PlatformStand = false
            hum.WalkSpeed = 16
            hum.JumpPower = 50
        end
    end)
end

-- 3. FREEZE SCREEN — spam CameraSubject / CFrame lock on local view (client-side only)
function Effects.FreezeScreen(target)
    -- client-side effect: forces local camera to stare at a fixed point
    -- real server-side screen freeze requires a remote the game doesn't expose
    local cam = workspace.CurrentCamera
    local fixed = cam.CFrame
    local conn
    conn = RunService.RenderStepped:Connect(function()
        cam.CFrame = fixed
    end)
    task.delay(4, function()
        if conn then conn:Disconnect() end
    end)
end

-- 4. INVISIBLE — force transparency on all BaseParts + hide tools
function Effects.Invisible(target)
    local char = getCharacter(target)
    if not char then return end

    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") or part:IsA("Decal") then
            part.Transparency = 1
            if part:IsA("BasePart") then
                part.CanCollide = false
            end
        elseif part:IsA("ParticleEmitter") or part:IsA("Trail") then
            part.Enabled = false
        end
    end
end

-- 5. ANCHOR — freeze HRP in place
function Effects.Anchor(target)
    local hrp = getHRP(getCharacter(target))
    if not hrp then return end
    hrp.Anchored = true
    task.delay(6, function()
        if hrp.Parent then hrp.Anchored = false end
    end)
end

-- 6. TELEPORT TO ME
function Effects.TeleportToMe(target)
    local myRoot = getHRP(LocalPlayer.Character)
    local hrp = getHRP(getCharacter(target))
    if not myRoot or not hrp then return end
    hrp.CFrame = myRoot.CFrame * CFrame.new(TELEPORT_OFFSET)
end

-- 7. TELEPORT TO VOID
function Effects.TeleportToVoid(target)
    local hrp = getHRP(getCharacter(target))
    if not hrp then return end
    hrp.CFrame = CFrame.new(0, -500, 0)   -- deep under the map
end

-- 8. SPIN — violent continuous rotation
function Effects.Spin(target)
    local hrp = getHRP(getCharacter(target))
    if not hrp then return end

    local bav = Instance.new("BodyAngularVelocity")
    bav.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bav.AngularVelocity = Vector3.new(0, SPIN_SPEED, 0)
    bav.Parent = hrp

    task.delay(5, function()
        if bav.Parent then bav:Destroy() end
    end)
end

-- 9. VELOCITY SPAM — random high-speed kicks
function Effects.VelocitySpam(target)
    local hrp = getHRP(getCharacter(target))
    if not hrp then return end

    task.spawn(function()
        for _ = 1, 25 do
            if not hrp.Parent then break end
            hrp.AssemblyLinearVelocity = Vector3.new(
                (math.random() - 0.5) * VELOCITY_SPAM_POWER,
                (math.random() - 0.5) * VELOCITY_SPAM_POWER,
                (math.random() - 0.5) * VELOCITY_SPAM_POWER
            )
            task.wait(0.04)
        end
    end)
end

-- 10. SIZE CHANGE
function Effects.SizeChange(target, scale)
    scale = scale or 0.3
    local char = getCharacter(target)
    local hum = getHumanoid(char)
    if not hum then return end
    hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
            part.Size = part.Size * scale
        end
    end
end

-- 11. TRANSPARENCY FLICKER
function Effects.TransparencyFlicker(target)
    local char = getCharacter(target)
    if not char then return end
    task.spawn(function()
        for _ = 1, 40 do
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.Transparency = (part.Transparency == 0) and 1 or 0
                end
            end
            task.wait(0.08)
        end
        -- restore
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
                part.Transparency = 0
            end
        end
    end)
end

-- 12. CAMERA LOCK (local)
function Effects.CameraLock(target)
    local hrp = getHRP(getCharacter(target))
    if not hrp then return end
    local cam = workspace.CurrentCamera
    local conn
    conn = RunService.RenderStepped:Connect(function()
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, hrp.Position)
    end)
    task.delay(5, function()
        if conn then conn:Disconnect() end
    end)
end

-- 13. INPUT BLOCK (local only — real remote input block needs a vulnerable remote)
function Effects.InputBlock()
    local conn
    conn = UserInputService.InputBegan:Connect(function(input, gp)
        if not gp then
            -- swallow movement keys
        end
    end)
    task.delay(4, function()
        if conn then conn:Disconnect() end
    end)
end

-- 14 / 15. Server freeze / Kick-Crash are server-side only.
-- Without a vulnerable RemoteEvent exposed by the game, pure client scripts cannot
-- freeze the entire server or force-kick other players. Those two require either
-- a backdoor or an executor with higher privileges that the current Roblox client
-- no longer grants. Left as stubs so the interface stays complete.

function Effects.ServerFreeze()
    warn("[nds_fling] ServerFreeze requires a vulnerable RemoteEvent — not present in current NDS.")
end

function Effects.KickCrash(target)
    warn("[nds_fling] Kick/Crash requires server authority or a backdoor Remote — not available from pure client.")
end

-- ===================== SIMPLE COMMAND INTERFACE =====================
local function resolveTarget(name)
    if not name or name == "" or name:lower() == "closest" then
        return getClosestPlayer()
    end
    name = name:lower()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Name:lower():find(name, 1, true) or plr.DisplayName:lower():find(name, 1, true) then
            return plr
        end
    end
    return nil
end

-- chat commands (executor chat or /console)
local commands = {
    fling      = Effects.Fling,
    freeze     = Effects.Freeze,
    freezescreen = Effects.FreezeScreen,
    inv        = Effects.Invisible,
    anchor     = Effects.Anchor,
    tptome     = Effects.TeleportToMe,
    void       = Effects.TeleportToVoid,
    spin       = Effects.Spin,
    vspam      = Effects.VelocitySpam,
    size       = function(t) Effects.SizeChange(t, 0.25) end,
    flicker    = Effects.TransparencyFlicker,
    camlock    = Effects.CameraLock,
    inputblock = function() Effects.InputBlock() end,
}

LocalPlayer.Chatted:Connect(function(msg)
    local cmd, arg = msg:match("^/(%w+)%s*(.*)")
    if not cmd then return end
    cmd = cmd:lower()
    local fn = commands[cmd]
    if not fn then return end

    local target = resolveTarget(arg)
    if not target and cmd ~= "inputblock" then
        warn("[nds_fling] no target found for:", arg)
        return
    end
    fn(target)
    print(string.format("[nds_fling] %s → %s", cmd, target and target.Name or "self"))
end)

-- ===================== OPTIONAL KEYBINDS =====================
-- F = fling closest
-- G = freeze closest
-- H = void closest
UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    local closest = getClosestPlayer()
    if not closest then return end

    if input.KeyCode == Enum.KeyCode.F then
        Effects.Fling(closest)
        print("[nds_fling] Fling →", closest.Name)
    elseif input.KeyCode == Enum.KeyCode.G then
        Effects.Freeze(closest)
        print("[nds_fling] Freeze →", closest.Name)
    elseif input.KeyCode == Enum.KeyCode.H then
        Effects.TeleportToVoid(closest)
        print("[nds_fling] Void →", closest.Name)
    end
end)

print([[
[nds_fling] loaded
Chat commands:
  /fling [name|closest]
  /freeze [name]
  /inv [name]
  /anchor [name]
  /tptome [name]
  /void [name]
  /spin [name]
  /vspam [name]
  /size [name]
  /flicker [name]
  /camlock [name]

Keybinds:
  F = fling closest
  G = freeze closest
  H = void closest
]])