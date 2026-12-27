// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The privileged service is installed separately from the application, so replacing
/// the application leaves the previous service running until it is updated.
public enum BridgeServiceStatus: Sendable, Equatable {
    case missing, outdated, current

    /// - Parameters:
    ///   - definition: contents of the installed launchd property list, if any.
    ///   - bundledDigest: SHA-256 of the helper shipped in this application.
    ///     Without one (a bare development build) nothing newer can be offered.
    public init(definition: Data?, bundledDigest: String?) {
        guard let definition else { self = .missing; return }
        guard let digest = bundledDigest?.trimmingCharacters(in: .whitespacesAndNewlines), digest.utf8.count == 64 else {
            self = .current; return
        }
        let plist = try? PropertyListSerialization.propertyList(from: definition, format: nil) as? [String: Any]
        let program = (plist?["ProgramArguments"] as? [String])?.first
        self = program?.hasSuffix("/versions/\(digest)/radmin-bridge") == true ? .current : .outdated
    }
}
