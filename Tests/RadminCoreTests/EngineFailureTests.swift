// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RadminCore

@Test func serverRefusalsDependOnTheRequestedOperation() {
    let refused = "Network operation refused (server error 16)"
    #expect(EngineFailure.classify(refused, during: .create) == .nameTaken)
    #expect(EngineFailure.classify(refused, during: .join) == .joinRefused)
    #expect(EngineFailure.classify(refused, during: .leave) == .leaveRefused)
    #expect(EngineFailure.classify("Network operation refused (server error 1)", during: .create) == .createRefused)
    #expect(EngineFailure.classify("Network operation refused (server error 161)", during: .create) == .createRefused)
    #expect(EngineFailure.classify("Network operation refused (server error 19); grant admin to another member before leaving, or delete the network", during: .leave) == .lastAdministrator)
    #expect(EngineFailure.classify("Network join refused (server status 0x1); check the network name and password", during: .join) == .joinRefused)
    #expect(EngineFailure.classify("Network password authentication failed; check the password", during: .join) == .wrongPassword)
}

@Test func connectionFailuresAreRecognized() {
    let cases: [(String, EngineFailure)] = [
        ("TCP endpoint 192.0.2.1:443: Connection refused (os error 61)", .serverUnreachable),
        ("resolve TCP endpoint: failed to lookup address information", .serverUnreachable),
        ("DNS resolution timeout", .serverUnreachable), ("TCP connect timeout", .serverUnreachable),
        ("remote endpoint closed the connection", .connectionLost),
        ("server disconnected the session", .connectionLost),
        ("sending network command: Broken pipe (os error 32)", .connectionLost),
        ("Saved Keychain identity is missing for a previously registered device; automatic registration is disabled", .registration),
        ("Keychain identity access was not authorized; previous device preserved", .keychain),
        ("Device name cannot be empty", .invalidDeviceName),
        ("proxy refused the connection (HTTP 407)", .proxy),
        ("Cannot reach the proxy: TCP endpoint 192.0.2.1:443: Connection refused (os error 61)", .proxy),
        ("missing field 0x1230", .unknown)
    ]
    for (message, expected) in cases { #expect(EngineFailure.classify(message, during: .connection) == expected, "\(message)") }
}

@Test func otherFailuresAreRecognized() {
    #expect(EngineFailure.classify("network operation timed out; reconnect to reload server membership", during: .create) == .noAnswer)
    #expect(EngineFailure.classify("network password must contain 6–256 characters", during: .create) == .passwordLength)
    #expect(EngineFailure.classify("network name contains a control character", during: .join) == .invalidNetworkInput)
    #expect(EngineFailure.classify("Peer not responding — they may be using a strict firewall.", during: .ping) == .peerNotResponding)
    #expect(EngineFailure.classify("Adapter service is busy; disconnect the other Radmin session first", during: .adapter) == .adapterBusy)
    #expect(EngineFailure.classify("Installed adapter service is unavailable; reinstall it from connection settings: No such file", during: .adapter) == .adapterUnavailable)
    #expect(EngineFailure.classify("Native interface setup: utun failed", during: .adapter) == .adapterFailed)
    #expect(EngineFailure.classify("0:120: execution error: User canceled. (-128)", during: .installation) == .administratorCancelled)
    #expect(EngineFailure.classify("Helper checksum mismatch.", during: .installation) == .damagedApplication)
    #expect(EngineFailure.classify("Adapter service belongs to another user. No replacement performed.", during: .installation) == .serviceOwnedByAnotherUser)
}
