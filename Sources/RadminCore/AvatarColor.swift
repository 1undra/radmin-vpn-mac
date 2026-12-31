// SPDX-License-Identifier: GPL-3.0-only

/// Color of a member, the same as the one every Windows client shows for that member.
/// It follows from the Radmin identifier alone, so it survives a change of name.
public enum AvatarColor {
    /// Named web colors, in the order the Windows client numbers them.
    private static let palette: [UInt32] = [
        0x808000, 0x556B2F, 0xC0C0C0, 0xFF0000, 0xDC143C, 0x66CDAA, 0xFFFF00, 0xFF00FF, 0x00FFFF, 0xFF6347, 0xFF7F50, 0xFF4500,
        0xFFD700, 0x9ACD32, 0x20B2AA, 0x32CD32, 0xFFB6C1, 0xF0E68C, 0xDDA0DD, 0xEE82EE, 0x5F9EA0, 0x6495ED, 0x00FF7F, 0xFF1493,
        0xFFFACD, 0x87CEEB, 0x1E90FF, 0x4682B4, 0x7B68EE, 0xEEE8AA, 0x8A2BE2, 0xFFE4C4, 0xFFFACD, 0xCD853F, 0xD2B48C,
    ]
    /// 0xRRGGBB
    public static func rgb(of member: UInt64) -> UInt32 { darkened(palette[Int(mixed(member) % UInt64(palette.count))]) }
    /// SplitMix64, which spreads neighboring identifiers over the palette.
    static func mixed(_ value: UInt64) -> UInt64 {
        var mix = value &+ 0x9E37_79B9_7F4A_7C15
        mix = (mix ^ (mix >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mix = (mix ^ (mix >> 27)) &* 0x94D0_49BB_1331_11EB
        return mix ^ (mix >> 31)
    }
    /// Two thirds of the brightness, which keeps the white initial readable.
    static func darkened(_ color: UInt32) -> UInt32 {
        [16, 8, 0].reduce(0) { $0 | ((((color >> $1) & 0xFF) * 2 + 1) / 3) << $1 }
    }
}
