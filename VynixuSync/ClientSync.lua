
local Spawner = loadstring(game:HttpGet("https://raw.githubusercontent.com/RegularVynixu/DOORS-Entity-Spawner-V2/main/init.luau"))()
local Communicator = loadstring(game:HttpGet("https://raw.githubusercontent.com/RegularVynixu/Communicator/main/init.luau"))()

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local Environment = getgenv()

if Environment.VynixuSync and Environment.VynixuSync.Shutdown then
    pcall(Environment.VynixuSync.Shutdown)
end

Communicator.Config.ExcludeSelf = false

local Running = true
local Host = nil
local HostUserId = nil
local ActiveClients = {}

local Entities = {}
local SeenEvents = {}
local EventQueue = {}
local ReceivedEventCount = 0

local Sync = {}

local function IsValidEntityId(id)
    return typeof(id) == "string" and #id > 0 and #id <= 100
end

local function IsHostEvent(eventName)
    return eventName == "SpawnEntity"
        or eventName == "DespawnEntity"
        or eventName == "SetMovement"
end

local function ProcessPacket(senderUserId, senderName, packet)
    if not Running then
        return false
    end

    if typeof(senderUserId) ~= "number" then
        return false
    end

    if typeof(packet) ~= "table" then
        return false
    end

    if packet.Version ~= 1 then
        return false
    end

    if typeof(packet.ID) ~= "string" or #packet.ID == 0 then
        return false
    end

    if typeof(packet.Event) ~= "string" then
        return false
    end

    if not IsValidEntityId(packet.EntityId) then
        return false
    end

    if SeenEvents[packet.ID] then
        print("VynixuSync DUPLICATE IGNORED:", packet.ID)
        return false
    end

    if IsHostEvent(packet.Event) and senderUserId ~= HostUserId then
        warn("VynixuSync: Rejected non-host event:", packet.Event)
        return false
    end

    local data = packet.Data

    if typeof(data) ~= "table" then
        return false
    end

    SeenEvents[packet.ID] = true
    table.insert(EventQueue, packet.ID)
    ReceivedEventCount += 1

    if #EventQueue > 500 then
        local oldId = table.remove(EventQueue, 1)
        SeenEvents[oldId] = nil
    end

    local entityId = packet.EntityId
    local eventName = packet.Event
    local entity = Entities[entityId]

    if eventName == "SpawnEntity" then
        Entities[entityId] = {
            Spawned = true,
            Despawned = false,
            Crucified = false,
            Speed = nil,
            Watchers = {},
            IsWatched = false
        }

    elseif eventName == "DespawnEntity" then
        if not entity or not entity.Spawned then
            return false
        end

        entity.Despawned = true
        entity.Spawned = false
        entity.Watchers = {}
        entity.IsWatched = false

    elseif eventName == "SetMovement" then
        if not entity or not entity.Spawned or entity.Despawned then
            return false
        end

        if typeof(data.Speed) ~= "number" or data.Speed <= 0 or data.Speed > 1000 then
            return false
        end

        entity.Speed = data.Speed

    elseif eventName == "SetGaze" then
        if not entity or not entity.Spawned or entity.Despawned then
            return false
        end

        if typeof(data.Watching) ~= "boolean" then
            return false
        end

        local watcherId = tostring(senderUserId)

        if data.Watching then
            entity.Watchers[watcherId] = true
        else
            entity.Watchers[watcherId] = nil
        end

        entity.IsWatched = next(entity.Watchers) ~= nil

    elseif eventName == "Crucifix" then
        if not entity or not entity.Spawned or entity.Despawned then
            return false
        end

        entity.Crucified = true

    else
        warn("VynixuSync: Unknown event:", eventName)
        return false
    end

    print(
        "VynixuSync EVENT:",
        eventName,
        "Entity:",
        entityId,
        "From:",
        senderName
    )

    return true
end

Communicator:Listen("VynixuSync", function(sender, packet)
    if not sender then
        return
    end

    ProcessPacket(sender.UserId, sender.Name, packet)
end)

function Sync.SendEvent(eventName, entityId, data)
    if not Running then
        return false
    end

    local packet = {
        Version = 1,
        ID = HttpService:GenerateGUID(false),
        Event = eventName,
        EntityId = entityId,
        Data = data or {}
    }

    local success, err = pcall(function()
        Communicator:Send("VynixuSync", packet)
    end)

    if not success then
        warn("VynixuSync SEND FAILED:", err)
        return false
    end

    print("VynixuSync SENT:", eventName, entityId, packet.ID)

    return true
end

function Sync.SimulateEvent(eventName, entityId, data, senderUserId)
    local simulatedSenderId = senderUserId or LocalPlayer.UserId

    local packet = {
        Version = 1,
        ID = HttpService:GenerateGUID(false),
        Event = eventName,
        EntityId = entityId,
        Data = data or {}
    }

    return ProcessPacket(
        simulatedSenderId,
        simulatedSenderId == LocalPlayer.UserId and LocalPlayer.Name or "Simulated Player",
        packet
    )
end

function Sync.TestDuplicate()
    local entityId = "DUPLICATE_TEST_ENTITY"

    if not Entities[entityId] then
        Sync.SimulateEvent("SpawnEntity", entityId)
    end

    local packet = {
        Version = 1,
        ID = HttpService:GenerateGUID(false),
        Event = "Crucifix",
        EntityId = entityId,
        Data = {}
    }

    local first = ProcessPacket(
        LocalPlayer.UserId + 1,
        "Simulated Player",
        packet
    )

    local second = ProcessPacket(
        LocalPlayer.UserId + 1,
        "Simulated Player",
        packet
    )

    print("Duplicate test:", first, second)
end

function Sync.RunSoloTests()
    if not HostUserId then
        warn("VynixuSync: Wait for host election first")
        return
    end

    local entityId = "SOLO_TEST_" .. HttpService:GenerateGUID(false)
    local simulatedPlayerId = LocalPlayer.UserId + 1

    print("VynixuSync: Starting solo tests")

    local results = {}

    results.Spawn = Sync.SimulateEvent("SpawnEntity", entityId)

    results.Movement = Sync.SimulateEvent(
        "SetMovement",
        entityId,
        {Speed = 150}
    )

    results.GazeOn = Sync.SimulateEvent(
        "SetGaze",
        entityId,
        {Watching = true},
        simulatedPlayerId
    )

    results.GazeCheck = Entities[entityId].IsWatched == true

    results.GazeOff = Sync.SimulateEvent(
        "SetGaze",
        entityId,
        {Watching = false},
        simulatedPlayerId
    )

    results.Crucifix = Sync.SimulateEvent(
        "Crucifix",
        entityId,
        {},
        simulatedPlayerId
    )

    local duplicatePacket = {
        Version = 1,
        ID = HttpService:GenerateGUID(false),
        Event = "Crucifix",
        EntityId = entityId,
        Data = {}
    }

    local first = ProcessPacket(
        simulatedPlayerId,
        "Simulated Player",
        duplicatePacket
    )

    local second = ProcessPacket(
        simulatedPlayerId,
        "Simulated Player",
        duplicatePacket
    )

    results.DuplicateProtection = first == true and second == false

    results.Despawn = Sync.SimulateEvent(
        "DespawnEntity",
        entityId
    )

    results.DespawnCheck = Entities[entityId].Despawned == true

    print("VynixuSync SOLO TEST RESULTS")

    for name, passed in pairs(results) do
        print(name .. ":", passed and "PASS" or "FAIL")
    end

    print("Solo tests completed")
end

function Sync.Status()
    local entityCount = 0

    for _ in pairs(Entities) do
        entityCount += 1
    end

    print("VynixuSync STATUS")
    print("Running:", Running)
    print("Host:", Host and Host.Name or "None")
    print("Active Clients:", #ActiveClients)
    print("Tracked Entities:", entityCount)
    print("Received Events:", ReceivedEventCount)
end

function Sync.Shutdown()
    if not Running then
        return
    end

    Running = false
    Communicator:Destroy()

    print("VynixuSync stopped")
end

Environment.VynixuSync = Sync

task.spawn(function()
    while Running do
        local success, clients = pcall(function()
            return Communicator:Ping(1, true)
        end)

        if success and typeof(clients) == "table" then
            table.sort(clients, function(a, b)
                return a.UserId < b.UserId
            end)

            ActiveClients = clients

            local newHost = clients[1]

            if newHost ~= Host then
                Host = newHost
                HostUserId = Host and Host.UserId or nil

                if Host then
                    print("VynixuSync NEW HOST:", Host.Name)
                end
            end
        else
            warn("VynixuSync: Host discovery failed")
        end

        task.wait(10)
    end
end)

print("VynixuSync initialized")
