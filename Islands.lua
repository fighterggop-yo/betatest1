-- Islands.lua | Island destinations.
-- Values cross-checked against public coordinate tables (see AGENTS.md).
-- Confidence = "verified" (two sources agree / spawn data matches) or
-- "uncertain" (single source or sources disagree). The Teleport page marks
-- uncertain islands, and landings are lifted +6 studs to avoid spawning inside
-- geometry.

return function(Context)
    local function Island(Name, X, Y, Z, Confidence, Note)
        return {
            Name = Name,
            Position = Vector3.new(X, Y, Z),
            Confidence = Confidence,
            Note = Note,
        }
    end

    return {
        [1] = {
            Island("Starter Island", 1037, 16, 1430, "verified"),
            Island("Marine Fortress", -2674.5, 32.1, 2187.0, "uncertain", "single source"),
            Island("Middle Town", -1193.9, 12, -549.8, "uncertain", "single source"),
            Island("Jungle", -1866.3, 29.9, 21.6, "verified"),
            Island("Pirate Village", -981.0, 30.4, 3966.8, "verified"),
            Island("Desert", 999.9, 7.6, 4490.3, "verified"),
            Island("Frozen Village", 1519.5, 78.0, -1510.9, "verified"),
            Island("Marine Ford", -4500, 20, 4300, "verified"),
            Island("Skylands", -4973.7, 280.7, -1119.4, "uncertain", "height varies"),
            Island("Prison", 4850, 5, 740, "uncertain", "sources differ"),
            Island("Colosseum", -1500, 7, -3000, "verified"),
            Island("Magma Village", -5300, 12, 8500, "verified"),
            Island("Underwater City", 61000, 10, 1900, "uncertain", "height varies"),
            Island("Fountain City", 5200, 10, 4050, "verified"),
        },
        [2] = {
            Island("Kingdom of Rose", -390, 73, 160, "verified"),
            Island("Green Zone", -2340.8, 155.3, -3396.3, "uncertain", "z differs by source"),
            Island("Graveyard", -5577.9, 87.6, -782.2, "verified"),
            Island("Snow Mountain", 856.2, 50.3, -5278.3, "verified"),
            Island("Hot and Cold", -5734.3, 49.4, -5146.4, "verified"),
            Island("Cursed Ship", 900.9, 144.0, 33072.6, "verified"),
            Island("Ice Castle", 5400, 28, -6230, "uncertain", "sources differ"),
            Island("Forgotten Island", -3050, 315, -10150, "verified", "out at sea"),
        },
        [3] = {
            Island("Port Town", -290, 45, 5350, "verified"),
            Island("Hydra Island", 5200, 600, 500, "uncertain", "height varies"),
            Island("Great Tree", 2276, 25, -6490, "verified"),
            Island("Castle on the Sea", -5436.6, 815.6, -2701.7, "uncertain", "sources differ"),
            Island("Haunted Castle", -9530.6, 100, 5763.1, "uncertain", "height unconfirmed"),
            Island("Sea of Treats", -1505.3, 57.8, -10724.1, "uncertain", "sources differ"),
            Island("Tiki Outpost", -16641.5, 213.3, 435.4, "verified"),
            Island("Floating Turtle", -12164.6, -548.9, -8454.9, "verified"),
        },
    }
end
