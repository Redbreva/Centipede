import Foundation

public struct GardenPalette: Equatable, Sendable {
    public let name: String
    public let sky: ColorRGBA
    public let podCap: ColorRGBA
    public let podStem: ColorRGBA
    public let poisonedCap: ColorRGBA
    public let poisonedStem: ColorRGBA
    public let wyrmHead: ColorRGBA
    public let wyrmBody: ColorRGBA
    public let wyrmLegs: ColorRGBA
    public let stiltmiteColor: ColorRGBA
    public let sporedropColor: ColorRGBA
    public let blightmothColor: ColorRGBA
    public let playerBody: ColorRGBA
    public let thornColor: ColorRGBA
    public let hudPrimary: ColorRGBA
    public let hudAccent: ColorRGBA
    public let lightBarRGB: (Float, Float, Float)

    public init(
        name: String,
        sky: ColorRGBA,
        podCap: ColorRGBA,
        podStem: ColorRGBA,
        poisonedCap: ColorRGBA,
        poisonedStem: ColorRGBA,
        wyrmHead: ColorRGBA,
        wyrmBody: ColorRGBA,
        wyrmLegs: ColorRGBA,
        stiltmiteColor: ColorRGBA,
        sporedropColor: ColorRGBA,
        blightmothColor: ColorRGBA,
        playerBody: ColorRGBA,
        thornColor: ColorRGBA,
        hudPrimary: ColorRGBA,
        hudAccent: ColorRGBA,
        lightBarRGB: (Float, Float, Float)
    ) {
        self.name = name
        self.sky = sky
        self.podCap = podCap
        self.podStem = podStem
        self.poisonedCap = poisonedCap
        self.poisonedStem = poisonedStem
        self.wyrmHead = wyrmHead
        self.wyrmBody = wyrmBody
        self.wyrmLegs = wyrmLegs
        self.stiltmiteColor = stiltmiteColor
        self.sporedropColor = sporedropColor
        self.blightmothColor = blightmothColor
        self.playerBody = playerBody
        self.thornColor = thornColor
        self.hudPrimary = hudPrimary
        self.hudAccent = hudAccent
        self.lightBarRGB = lightBarRGB
    }

    public static func == (lhs: GardenPalette, rhs: GardenPalette) -> Bool {
        lhs.name == rhs.name
    }
}

public enum GardenPalettes {
    public static let all: [GardenPalette] = [
        // Wave 1: teal pods under a pale moon
        GardenPalette(
            name: "Moonlit Glade",
            sky: ColorRGBA(hex: 0x04090B),
            podCap: ColorRGBA(hex: 0x3FE8C8),
            podStem: ColorRGBA(hex: 0xD8E6D0),
            poisonedCap: ColorRGBA(hex: 0x9A4CFF),
            poisonedStem: ColorRGBA(hex: 0x3A1D55),
            wyrmHead: ColorRGBA(hex: 0xE8A23A),
            wyrmBody: ColorRGBA(hex: 0x8FBF4A),
            wyrmLegs: ColorRGBA(hex: 0x3B2A18),
            stiltmiteColor: ColorRGBA(hex: 0xD04E8C),
            sporedropColor: ColorRGBA(hex: 0xF2C94C),
            blightmothColor: ColorRGBA(hex: 0xB57CFF),
            playerBody: ColorRGBA(hex: 0xF4E6B8),
            thornColor: ColorRGBA(hex: 0xFFD36A),
            hudPrimary: ColorRGBA(hex: 0x7FE8D0),
            hudAccent: ColorRGBA(hex: 0xFFD36A),
            lightBarRGB: (0.25, 0.9, 0.8)
        ),
        // Wave 2: amber caps and smouldering soil
        GardenPalette(
            name: "Ember Hollow",
            sky: ColorRGBA(hex: 0x0B0604),
            podCap: ColorRGBA(hex: 0xFF9A3C),
            podStem: ColorRGBA(hex: 0xF0D6B0),
            poisonedCap: ColorRGBA(hex: 0x5CE0FF),
            poisonedStem: ColorRGBA(hex: 0x143A4A),
            wyrmHead: ColorRGBA(hex: 0xD8463A),
            wyrmBody: ColorRGBA(hex: 0xC9A04A),
            wyrmLegs: ColorRGBA(hex: 0x2E1D10),
            stiltmiteColor: ColorRGBA(hex: 0x8EE85A),
            sporedropColor: ColorRGBA(hex: 0xFF6B4A),
            blightmothColor: ColorRGBA(hex: 0x5CE0FF),
            playerBody: ColorRGBA(hex: 0xF8EAD0),
            thornColor: ColorRGBA(hex: 0xFFE08A),
            hudPrimary: ColorRGBA(hex: 0xFFB070),
            hudAccent: ColorRGBA(hex: 0x8EE85A),
            lightBarRGB: (1.0, 0.55, 0.2)
        ),
        // Wave 3: bruised violet bog
        GardenPalette(
            name: "Violet Fen",
            sky: ColorRGBA(hex: 0x07040B),
            podCap: ColorRGBA(hex: 0xC77DFF),
            podStem: ColorRGBA(hex: 0xE2D4F0),
            poisonedCap: ColorRGBA(hex: 0x9CFF57),
            poisonedStem: ColorRGBA(hex: 0x1F3A10),
            wyrmHead: ColorRGBA(hex: 0xFF5C8A),
            wyrmBody: ColorRGBA(hex: 0x7A6CE0),
            wyrmLegs: ColorRGBA(hex: 0x241A33),
            stiltmiteColor: ColorRGBA(hex: 0xFFC34D),
            sporedropColor: ColorRGBA(hex: 0x5CF2D6),
            blightmothColor: ColorRGBA(hex: 0xFF5C8A),
            playerBody: ColorRGBA(hex: 0xEDE6FF),
            thornColor: ColorRGBA(hex: 0xD7B8FF),
            hudPrimary: ColorRGBA(hex: 0xC7A6FF),
            hudAccent: ColorRGBA(hex: 0x9CFF57),
            lightBarRGB: (0.75, 0.45, 1.0)
        ),
        // Wave 4: rime-blue bracken
        GardenPalette(
            name: "Frost Bracken",
            sky: ColorRGBA(hex: 0x03070C),
            podCap: ColorRGBA(hex: 0x8FD8FF),
            podStem: ColorRGBA(hex: 0xE6F2FA),
            poisonedCap: ColorRGBA(hex: 0xFF7A5C),
            poisonedStem: ColorRGBA(hex: 0x4A1A12),
            wyrmHead: ColorRGBA(hex: 0xFFE07A),
            wyrmBody: ColorRGBA(hex: 0x5FA6C9),
            wyrmLegs: ColorRGBA(hex: 0x182633),
            stiltmiteColor: ColorRGBA(hex: 0xFF8FD8),
            sporedropColor: ColorRGBA(hex: 0xB5FF7A),
            blightmothColor: ColorRGBA(hex: 0xFFE07A),
            playerBody: ColorRGBA(hex: 0xF0F8FF),
            thornColor: ColorRGBA(hex: 0xCFF0FF),
            hudPrimary: ColorRGBA(hex: 0xA8E2FF),
            hudAccent: ColorRGBA(hex: 0xFF8FD8),
            lightBarRGB: (0.55, 0.85, 1.0)
        ),
        // Wave 5: blush caps and briar
        GardenPalette(
            name: "Rose Thicket",
            sky: ColorRGBA(hex: 0x0A0406),
            podCap: ColorRGBA(hex: 0xFF7FA8),
            podStem: ColorRGBA(hex: 0xF4DCE2),
            poisonedCap: ColorRGBA(hex: 0x7CF0A6),
            poisonedStem: ColorRGBA(hex: 0x143A26),
            wyrmHead: ColorRGBA(hex: 0xFFB84D),
            wyrmBody: ColorRGBA(hex: 0xD96A8A),
            wyrmLegs: ColorRGBA(hex: 0x331822),
            stiltmiteColor: ColorRGBA(hex: 0x6CC8FF),
            sporedropColor: ColorRGBA(hex: 0xFFD06A),
            blightmothColor: ColorRGBA(hex: 0x7CF0A6),
            playerBody: ColorRGBA(hex: 0xFFEFF4),
            thornColor: ColorRGBA(hex: 0xFFC2D6),
            hudPrimary: ColorRGBA(hex: 0xFF9FBF),
            hudAccent: ColorRGBA(hex: 0x6CC8FF),
            lightBarRGB: (1.0, 0.45, 0.6)
        ),
        // Wave 6: verdigris and copper
        GardenPalette(
            name: "Copper Mire",
            sky: ColorRGBA(hex: 0x050805),
            podCap: ColorRGBA(hex: 0x4FE08A),
            podStem: ColorRGBA(hex: 0xD8E8C8),
            poisonedCap: ColorRGBA(hex: 0xFF6A3D),
            poisonedStem: ColorRGBA(hex: 0x4A1C0E),
            wyrmHead: ColorRGBA(hex: 0x4FC6E0),
            wyrmBody: ColorRGBA(hex: 0xC98A4A),
            wyrmLegs: ColorRGBA(hex: 0x2A1E12),
            stiltmiteColor: ColorRGBA(hex: 0xF0E05A),
            sporedropColor: ColorRGBA(hex: 0xFF7EE0),
            blightmothColor: ColorRGBA(hex: 0xFF6A3D),
            playerBody: ColorRGBA(hex: 0xF2F4E6),
            thornColor: ColorRGBA(hex: 0x9AF7C0),
            hudPrimary: ColorRGBA(hex: 0x8AF0B0),
            hudAccent: ColorRGBA(hex: 0xF0E05A),
            lightBarRGB: (0.3, 0.95, 0.5)
        ),
        // Wave 7: gold under a deep sky
        GardenPalette(
            name: "Starfall Meadow",
            sky: ColorRGBA(hex: 0x03040A),
            podCap: ColorRGBA(hex: 0xFFD84A),
            podStem: ColorRGBA(hex: 0xF2EAC8),
            poisonedCap: ColorRGBA(hex: 0x5C8CFF),
            poisonedStem: ColorRGBA(hex: 0x161E4A),
            wyrmHead: ColorRGBA(hex: 0xE86AFF),
            wyrmBody: ColorRGBA(hex: 0x5CE0A8),
            wyrmLegs: ColorRGBA(hex: 0x1A2230),
            stiltmiteColor: ColorRGBA(hex: 0xFF6A6A),
            sporedropColor: ColorRGBA(hex: 0x8FE8FF),
            blightmothColor: ColorRGBA(hex: 0x5C8CFF),
            playerBody: ColorRGBA(hex: 0xFFFAE6),
            thornColor: ColorRGBA(hex: 0xFFF0A0),
            hudPrimary: ColorRGBA(hex: 0xFFE27A),
            hudAccent: ColorRGBA(hex: 0xE86AFF),
            lightBarRGB: (1.0, 0.85, 0.3)
        ),
        // Wave 8: the garden fights back
        GardenPalette(
            name: "Blight Tide",
            sky: ColorRGBA(hex: 0x080305),
            podCap: ColorRGBA(hex: 0xFF5A4A),
            podStem: ColorRGBA(hex: 0xF0D0C8),
            poisonedCap: ColorRGBA(hex: 0xC8FF4A),
            poisonedStem: ColorRGBA(hex: 0x2E3A0A),
            wyrmHead: ColorRGBA(hex: 0x6AF0FF),
            wyrmBody: ColorRGBA(hex: 0xE04AA8),
            wyrmLegs: ColorRGBA(hex: 0x2E1020),
            stiltmiteColor: ColorRGBA(hex: 0xFFAA3A),
            sporedropColor: ColorRGBA(hex: 0x9A7CFF),
            blightmothColor: ColorRGBA(hex: 0xC8FF4A),
            playerBody: ColorRGBA(hex: 0xFFF2EE),
            thornColor: ColorRGBA(hex: 0xFFB8A8),
            hudPrimary: ColorRGBA(hex: 0xFF8A7A),
            hudAccent: ColorRGBA(hex: 0x6AF0FF),
            lightBarRGB: (1.0, 0.35, 0.3)
        )
    ]

    public static func palette(forWave wave: Int) -> GardenPalette {
        let idx = (max(1, wave) - 1) % all.count
        return all[idx]
    }
}
