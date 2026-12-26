
local Spawner = loadstring(game:HttpGet("https://raw.githubusercontent.com/RegularVynixu/DOORS-Entity-Spawner-V2/main/init.luau"))()
local Communicator = loadstring(game:HttpGet("https://raw.githubusercontent.com/RegularVynixu/Communicator/main/init.luau"))()

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local Host = nil
local ActiveClients = {}

Communicator.Config.ExcludeSelf = false

task.spawn(function()
    while true do
        local clients = Communicator:Ping(1, true)

        table.sort(clients, function(a, b)
            return a.UserId < b.UserId
        end)

        ActiveClients = clients
        Host = clients[1]

        if Host then
            print("VynixuSync Host:", Host.Name)
        end

        task.wait(10)
    end
end)

print("VynixuSync initialized")
