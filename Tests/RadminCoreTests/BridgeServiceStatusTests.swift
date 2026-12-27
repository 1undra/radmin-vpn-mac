// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RadminCore

@Test func adapterServiceIsComparedWithTheBundledHelper() throws {
    let old = String(repeating: "a", count: 64), new = String(repeating: "b", count: 64)
    let definition = try PropertyListSerialization.data(fromPropertyList: [
        "ProgramArguments": ["/Library/PrivilegedHelperTools/dev.radminvpn.mac.bridge/versions/\(old)/radmin-bridge", "--daemon"]
    ], format: .xml, options: 0)
    #expect(BridgeServiceStatus(definition: nil, bundledDigest: new) == .missing)
    #expect(BridgeServiceStatus(definition: definition, bundledDigest: old + "\n") == .current)
    #expect(BridgeServiceStatus(definition: definition, bundledDigest: new) == .outdated)
    #expect(BridgeServiceStatus(definition: Data("damaged".utf8), bundledDigest: new) == .outdated)
    #expect(BridgeServiceStatus(definition: definition, bundledDigest: nil) == .current)
}
