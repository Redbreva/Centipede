import Foundation

public struct ArcadePalette: Equatable, Sendable {
    public let name: String
    public let sky: ColorRGBA
    public let mushroomCap: ColorRGBA
    public let mushroomStem: ColorRGBA
    public let poisonedCap: ColorRGBA
    public let poisonedStem: ColorRGBA
    public let centipedeHead: ColorRGBA
    public let centipedeBody: ColorRGBA
    public let centipedeLegs: ColorRGBA
    public let spiderColor: ColorRGBA
    public let fleaColor: ColorRGBA
    public let scorpionColor: ColorRGBA
    public let playerBody: ColorRGBA
    public let dartColor: ColorRGBA
    public let hudPrimary: ColorRGBA
    public let hudAccent: ColorRGBA
    public let lightBarRGB: (Float, Float, Float)

    public init(
        name: String,
        sky: ColorRGBA,
        mushroomCap: ColorRGBA,
        mushroomStem: ColorRGBA,
        poisonedCap: ColorRGBA,
        poisonedStem: ColorRGBA,
        centipedeHead: ColorRGBA,
        centipedeBody: ColorRGBA,
        centipedeLegs: ColorRGBA,
        spiderColor: ColorRGBA,
        fleaColor: ColorRGBA,
        scorpionColor: ColorRGBA,
        playerBody: ColorRGBA,
        dartColor: ColorRGBA,
        hudPrimary: ColorRGBA,
        hudAccent: ColorRGBA,
        lightBarRGB: (Float, Float, Float)
    ) {
        self.name = name
        self.sky = sky
        self.mushroomCap = mushroomCap
        self.mushroomStem = mushroomStem
        self.poisonedCap = poisonedCap
        self.poisonedStem = poisonedStem
        self.centipedeHead = centipedeHead
        self.centipedeBody = centipedeBody
        self.centipedeLegs = centipedeLegs
        self.spiderColor = spiderColor
        self.fleaColor = fleaColor
        self.scorpionColor = scorpionColor
        self.playerBody = playerBody
        self.dartColor = dartColor
        self.hudPrimary = hudPrimary
        self.hudAccent = hudAccent
        self.lightBarRGB = lightBarRGB
    }

    public static func == (lhs: ArcadePalette, rhs: ArcadePalette) -> Bool {
        lhs.name == rhs.name
    }
}

public enum ArcadePalettes {
    public static let all: [ArcadePalette] = [
        // Wave 1: Classic Green / Red / Cyan
        ArcadePalette(
            name: "Classic Meadow",
            sky: ColorRGBA(hex: 0x020308),
            mushroomCap: ColorRGBA(hex: 0x1CFF42),
            mushroomStem: ColorRGBA(hex: 0xFF3131),
            poisonedCap: ColorRGBA(hex: 0x38F8FF),
            poisonedStem: ColorRGBA(hex: 0xFF42E2),
            centipedeHead: ColorRGBA(hex: 0xFF2828),
            centipedeBody: ColorRGBA(hex: 0x26FF52),
            centipedeLegs: ColorRGBA(hex: 0xFFE63B),
            spiderColor: ColorRGBA(hex: 0xFF3CEB),
            fleaColor: ColorRGBA(hex: 0xFFE033),
            scorpionColor: ColorRGBA(hex: 0x29F2FF),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0xFF2E38),
            hudPrimary: ColorRGBA(hex: 0xFF3344),
            hudAccent: ColorRGBA(hex: 0x24FF66),
            lightBarRGB: (0.15, 1.0, 0.25)
        ),
        // Wave 2: Cyan / Magenta / Gold
        ArcadePalette(
            name: "Neon Cyan",
            sky: ColorRGBA(hex: 0x02050B),
            mushroomCap: ColorRGBA(hex: 0x22EEFF),
            mushroomStem: ColorRGBA(hex: 0xFF3CEB),
            poisonedCap: ColorRGBA(hex: 0xFFE838),
            poisonedStem: ColorRGBA(hex: 0xFFFFFF),
            centipedeHead: ColorRGBA(hex: 0xFFE838),
            centipedeBody: ColorRGBA(hex: 0xFF2ED4),
            centipedeLegs: ColorRGBA(hex: 0x29F2FF),
            spiderColor: ColorRGBA(hex: 0x29FF77),
            fleaColor: ColorRGBA(hex: 0xFF6622),
            scorpionColor: ColorRGBA(hex: 0xFFE838),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0x29F2FF),
            hudPrimary: ColorRGBA(hex: 0x29F2FF),
            hudAccent: ColorRGBA(hex: 0xFF42E2),
            lightBarRGB: (0.15, 0.90, 1.0)
        ),
        // Wave 3: Violet / Lime / Orange
        ArcadePalette(
            name: "Ultraviolet",
            sky: ColorRGBA(hex: 0x05020C),
            mushroomCap: ColorRGBA(hex: 0xAA47FF),
            mushroomStem: ColorRGBA(hex: 0x47FF69),
            poisonedCap: ColorRGBA(hex: 0xFF3D68),
            poisonedStem: ColorRGBA(hex: 0xFFE63B),
            centipedeHead: ColorRGBA(hex: 0xFF7B24),
            centipedeBody: ColorRGBA(hex: 0xB857FF),
            centipedeLegs: ColorRGBA(hex: 0x47FF69),
            spiderColor: ColorRGBA(hex: 0xFFE838),
            fleaColor: ColorRGBA(hex: 0x2EEBFF),
            scorpionColor: ColorRGBA(hex: 0xFF3D68),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0x47FF69),
            hudPrimary: ColorRGBA(hex: 0xB857FF),
            hudAccent: ColorRGBA(hex: 0xFFE63B),
            lightBarRGB: (0.68, 0.25, 1.0)
        ),
        // Wave 4: Crimson / Gold / Ice
        ArcadePalette(
            name: "Crimson Swarm",
            sky: ColorRGBA(hex: 0x090205),
            mushroomCap: ColorRGBA(hex: 0xFF2E54),
            mushroomStem: ColorRGBA(hex: 0xFFE033),
            poisonedCap: ColorRGBA(hex: 0x36F4FF),
            poisonedStem: ColorRGBA(hex: 0xFFFFFF),
            centipedeHead: ColorRGBA(hex: 0x36F4FF),
            centipedeBody: ColorRGBA(hex: 0xFF3B5C),
            centipedeLegs: ColorRGBA(hex: 0xFFE033),
            spiderColor: ColorRGBA(hex: 0x2BFF7A),
            fleaColor: ColorRGBA(hex: 0xFF9933),
            scorpionColor: ColorRGBA(hex: 0x36F4FF),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0xFFE033),
            hudPrimary: ColorRGBA(hex: 0xFF3B5C),
            hudAccent: ColorRGBA(hex: 0x36F4FF),
            lightBarRGB: (1.0, 0.18, 0.30)
        ),
        // Wave 5: Solar Orange / Blue
        ArcadePalette(
            name: "Solar Garden",
            sky: ColorRGBA(hex: 0x080302),
            mushroomCap: ColorRGBA(hex: 0xFF8C1A),
            mushroomStem: ColorRGBA(hex: 0x2B7BFF),
            poisonedCap: ColorRGBA(hex: 0xFF36EA),
            poisonedStem: ColorRGBA(hex: 0xFFFFFF),
            centipedeHead: ColorRGBA(hex: 0xFFFFFF),
            centipedeBody: ColorRGBA(hex: 0xFF8C1A),
            centipedeLegs: ColorRGBA(hex: 0x38E8FF),
            spiderColor: ColorRGBA(hex: 0xFF36EA),
            fleaColor: ColorRGBA(hex: 0x42FF6E),
            scorpionColor: ColorRGBA(hex: 0x38E8FF),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0xFF5522),
            hudPrimary: ColorRGBA(hex: 0xFF8C1A),
            hudAccent: ColorRGBA(hex: 0x38E8FF),
            lightBarRGB: (1.0, 0.50, 0.08)
        ),
        // Wave 6: Electric Blue / Acid Yellow
        ArcadePalette(
            name: "Cobalt Acid",
            sky: ColorRGBA(hex: 0x02040D),
            mushroomCap: ColorRGBA(hex: 0x3377FF),
            mushroomStem: ColorRGBA(hex: 0xEAFF29),
            poisonedCap: ColorRGBA(hex: 0xFF2E63),
            poisonedStem: ColorRGBA(hex: 0x33F6FF),
            centipedeHead: ColorRGBA(hex: 0xFF2E63),
            centipedeBody: ColorRGBA(hex: 0x3399FF),
            centipedeLegs: ColorRGBA(hex: 0xEAFF29),
            spiderColor: ColorRGBA(hex: 0xEAFF29),
            fleaColor: ColorRGBA(hex: 0xFF47B3),
            scorpionColor: ColorRGBA(hex: 0x33F6FF),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0xEAFF29),
            hudPrimary: ColorRGBA(hex: 0x4C94FF),
            hudAccent: ColorRGBA(hex: 0xEAFF29),
            lightBarRGB: (0.20, 0.48, 1.0)
        ),
        // Wave 7: Hot Pink / Mint
        ArcadePalette(
            name: "Synth Mint",
            sky: ColorRGBA(hex: 0x060208),
            mushroomCap: ColorRGBA(hex: 0xFF369B),
            mushroomStem: ColorRGBA(hex: 0x36FFC0),
            poisonedCap: ColorRGBA(hex: 0xFFE638),
            poisonedStem: ColorRGBA(hex: 0xFFFFFF),
            centipedeHead: ColorRGBA(hex: 0xFFE638),
            centipedeBody: ColorRGBA(hex: 0x36FFC0),
            centipedeLegs: ColorRGBA(hex: 0xFF369B),
            spiderColor: ColorRGBA(hex: 0x36C9FF),
            fleaColor: ColorRGBA(hex: 0xFFE638),
            scorpionColor: ColorRGBA(hex: 0xFF5436),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0xFF369B),
            hudPrimary: ColorRGBA(hex: 0xFF369B),
            hudAccent: ColorRGBA(hex: 0x36FFC0),
            lightBarRGB: (1.0, 0.22, 0.62)
        ),
        // Wave 8: Emerald / Amber
        ArcadePalette(
            name: "Amber Forest",
            sky: ColorRGBA(hex: 0x020704),
            mushroomCap: ColorRGBA(hex: 0x2BFF7A),
            mushroomStem: ColorRGBA(hex: 0xFFB81C),
            poisonedCap: ColorRGBA(hex: 0xFF2850),
            poisonedStem: ColorRGBA(hex: 0xFFFFFF),
            centipedeHead: ColorRGBA(hex: 0xFF3838),
            centipedeBody: ColorRGBA(hex: 0xFFB81C),
            centipedeLegs: ColorRGBA(hex: 0x2BFF7A),
            spiderColor: ColorRGBA(hex: 0x38EBFF),
            fleaColor: ColorRGBA(hex: 0xFF47C8),
            scorpionColor: ColorRGBA(hex: 0xFF3838),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0x2BFF7A),
            hudPrimary: ColorRGBA(hex: 0x2BFF7A),
            hudAccent: ColorRGBA(hex: 0xFFB81C),
            lightBarRGB: (0.18, 0.95, 0.45)
        ),
        // Wave 9: Ice Blue / Scarlet
        ArcadePalette(
            name: "Arctic Bite",
            sky: ColorRGBA(hex: 0x02060B),
            mushroomCap: ColorRGBA(hex: 0x70EFFF),
            mushroomStem: ColorRGBA(hex: 0xFF3030),
            poisonedCap: ColorRGBA(hex: 0xFFE63B),
            poisonedStem: ColorRGBA(hex: 0xFF47E0),
            centipedeHead: ColorRGBA(hex: 0xFF3030),
            centipedeBody: ColorRGBA(hex: 0x70EFFF),
            centipedeLegs: ColorRGBA(hex: 0xFFFFFF),
            spiderColor: ColorRGBA(hex: 0xFFE63B),
            fleaColor: ColorRGBA(hex: 0xFF47E0),
            scorpionColor: ColorRGBA(hex: 0x42FF7A),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0xFF3030),
            hudPrimary: ColorRGBA(hex: 0x70EFFF),
            hudAccent: ColorRGBA(hex: 0xFF3030),
            lightBarRGB: (0.44, 0.92, 1.0)
        ),
        // Wave 10: Gold / Indigo
        ArcadePalette(
            name: "Gilded Night",
            sky: ColorRGBA(hex: 0x05030A),
            mushroomCap: ColorRGBA(hex: 0xFFE033),
            mushroomStem: ColorRGBA(hex: 0x6952FF),
            poisonedCap: ColorRGBA(hex: 0x38F8FF),
            poisonedStem: ColorRGBA(hex: 0xFF3355),
            centipedeHead: ColorRGBA(hex: 0xFF3355),
            centipedeBody: ColorRGBA(hex: 0xFFE033),
            centipedeLegs: ColorRGBA(hex: 0x38F8FF),
            spiderColor: ColorRGBA(hex: 0x47FF78),
            fleaColor: ColorRGBA(hex: 0xFF7024),
            scorpionColor: ColorRGBA(hex: 0x38F8FF),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0xFFE033),
            hudPrimary: ColorRGBA(hex: 0xFFE033),
            hudAccent: ColorRGBA(hex: 0x8B78FF),
            lightBarRGB: (1.0, 0.88, 0.2)
        ),
        // Wave 11: Toxic Lime / Violet
        ArcadePalette(
            name: "Toxic Pulse",
            sky: ColorRGBA(hex: 0x040702),
            mushroomCap: ColorRGBA(hex: 0xA8FF24),
            mushroomStem: ColorRGBA(hex: 0xD438FF),
            poisonedCap: ColorRGBA(hex: 0xFF2E38),
            poisonedStem: ColorRGBA(hex: 0xFFFFFF),
            centipedeHead: ColorRGBA(hex: 0xFF2E38),
            centipedeBody: ColorRGBA(hex: 0xA8FF24),
            centipedeLegs: ColorRGBA(hex: 0xD438FF),
            spiderColor: ColorRGBA(hex: 0x29F2FF),
            fleaColor: ColorRGBA(hex: 0xFFE033),
            scorpionColor: ColorRGBA(hex: 0xFF2E38),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0xA8FF24),
            hudPrimary: ColorRGBA(hex: 0xA8FF24),
            hudAccent: ColorRGBA(hex: 0xD438FF),
            lightBarRGB: (0.66, 1.0, 0.14)
        ),
        // Wave 12: White-Hot Overdrive
        ArcadePalette(
            name: "Overdrive",
            sky: ColorRGBA(hex: 0x060409),
            mushroomCap: ColorRGBA(hex: 0xFFFFFF),
            mushroomStem: ColorRGBA(hex: 0xFF2E4C),
            poisonedCap: ColorRGBA(hex: 0x29F2FF),
            poisonedStem: ColorRGBA(hex: 0xFFE838),
            centipedeHead: ColorRGBA(hex: 0x29F2FF),
            centipedeBody: ColorRGBA(hex: 0xFF2E4C),
            centipedeLegs: ColorRGBA(hex: 0xFFE838),
            spiderColor: ColorRGBA(hex: 0xFFE838),
            fleaColor: ColorRGBA(hex: 0x29F2FF),
            scorpionColor: ColorRGBA(hex: 0x42FF6E),
            playerBody: ColorRGBA(hex: 0xFFFFFF),
            dartColor: ColorRGBA(hex: 0x29F2FF),
            hudPrimary: ColorRGBA(hex: 0xFFFFFF),
            hudAccent: ColorRGBA(hex: 0xFF2E4C),
            lightBarRGB: (1.0, 0.95, 0.98)
        )
    ]

    public static func palette(forWave wave: Int) -> ArcadePalette {
        let idx = (max(1, wave) - 1) % all.count
        return all[idx]
    }
}
