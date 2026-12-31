// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RadminCore

@Test func avatarColorsMatchTheWindowsClient() {
    // Reference sequence of SplitMix64 started at zero.
    #expect(AvatarColor.mixed(0) == 0xE220_A839_7B1D_CDAF)
    // Measured on the Windows client: deep pink and sky blue.
    #expect(AvatarColor.darkened(0xFF1493) == 0xAA0D62)
    #expect(AvatarColor.darkened(0x87CEEB) == 0x5A899D)
    #expect(AvatarColor.rgb(of: 11) == AvatarColor.darkened(0x00FFFF))
    #expect(AvatarColor.rgb(of: 10) == AvatarColor.darkened(0x556B2F))
}
