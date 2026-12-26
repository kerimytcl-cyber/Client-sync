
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
local ActiveClients = {}
local ReceivedEvents = {}

local Sync = {}

local function HandleMessage(sender, packet)
    if not Running then
        return
    end

    if typeof(sender) ~= "Instance" or not sender:IsA("Player") then
        return
    end

    if typeof(packet) ~= "table" then
        return
    end

    if packet.Version ~= 1 then
        return
    end

    if typeof(packet.ID) ~= "string" then
        return
    end

    if typeof(packet.Event) ~= "string" then
        return
    end

    if ReceivedEvents[packet.ID] then
        return
    end

    ReceivedEvents[packet.ID] = true

    print(
        "VynixuSync RECEIVED:",
        packet.Event,
        "From:",
        sender.Name,
        "ID:",
        packet.ID
    )
end

Communicator:Listen("VynixuSync", HandleMessage)

function Sync.SendTest()
    if not Running then
        return
    end

    local packet = {
        Version = 1,
        ID = HttpService:GenerateGUID(false),
        Event = "TransportTest",
        SenderUserId = LocalPlayer.UserId
    }

    local success, err = pcall(function()
        Communicator:Send("VynixuSync", packet)
    end)

    if success then
        print("VynixuSync SENT:", packet.ID)
    else
        warn("VynixuSync SEND FAILED:", err)
    end
end

function Sync.Status()
    print("VynixuSync Status")
    print("Running:", Running)
    print("Local Player:", LocalPlayer.Name)
    print("Host:", Host and Host.Name or "None")
    print("Active Clients:", #ActiveClients)
    print("Received Events:", #ReceivedEvents)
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

            local NewHost = clients[1]

            if NewHost ~= Host then
                Host = NewHost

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

task.delay(2, function()
    if Running then
        Sync.SendTest()
    end
end)

print("VynixuSync initialized")
