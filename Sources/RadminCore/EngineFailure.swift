// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What went wrong, independent of the engine's technical English wording.
public enum EngineFailure: Equatable, Sendable {
    public enum Activity: Sendable { case connection, adapter, installation, create, join, leave, ping, other }
    case nameTaken, createRefused, joinRefused, leaveRefused, lastAdministrator, operationRefused
    case wrongPassword, passwordLength, invalidNetworkInput, invalidDeviceName
    case busyQueue, noAnswer, serverUnreachable, connectionLost
    case keychain, registration, proxy
    case adapterUnavailable, adapterBusy, adapterFailed, adapterTimeout, administratorCancelled
    case installationFailed, serviceOwnedByAnotherUser, damagedApplication
    case peerNotResponding, peerNotConnected, engineStopped, unknown

    public static func classify(_ message: String, during activity: Activity) -> EngineFailure {
        let text = message.lowercased()
        func has(_ parts: String...) -> Bool { parts.contains(where: text.contains) }
        if activity == .installation {
            if has("(-128)") { return .administratorCancelled }
            if has("another user") { return .serviceOwnedByAnotherUser }
            if has("checksum") { return .damagedApplication }
            return .installationFailed
        }
        if has("proxy") { return .proxy }
        if has("network operation refused") {
            switch activity {
            // Observed on the live service for an existing name.
            case .create: return has("(server error 16)") ? .nameTaken : .createRefused
            case .leave: return has("(server error 19)") ? .lastAdministrator : .leaveRefused
            case .join: return .joinRefused
            default: return .operationRefused
            }
        }
        if has("network join refused") { return .joinRefused }
        if has("check the password") { return .wrongPassword }
        if has("registration") { return .registration }
        if has("keychain", "identity component") { return .keychain }
        if has("adapter service is busy") { return .adapterBusy }
        if has("adapter service is unavailable") { return .adapterUnavailable }
        if has("administrator authorization was cancelled") { return .administratorCancelled }
        if has("interface authorization timed out") { return .adapterTimeout }
        if has("radmin-bridge helper") { return .damagedApplication }
        if activity == .adapter { return .adapterFailed }
        if has("password must contain", "password is required", "password required") { return .passwordLength }
        if has("device name", "node name") { return .invalidDeviceName }
        if has("network name must", "control character", "text too long") { return .invalidNetworkInput }
        if has("too many network commands", "command queue is full") { return .busyQueue }
        if has("peer not responding") { return .peerNotResponding }
        if has("peer channel", "connect to this peer", "incoming request rejected") { return .peerNotConnected }
        if has("tcp endpoint", "no endpoint address", "dns ", "unreachable", "no route", "network is down", "connection refused") { return .serverUnreachable }
        if has("timed out", "timeout") { return activity == .connection ? .serverUnreachable : .noAnswer }
        if has("closed", "disconnected", "broken pipe", "connection reset", "connect first", "worker unavailable") { return .connectionLost }
        switch activity {
        case .create: return .createRefused
        case .join: return .joinRefused
        case .leave: return .leaveRefused
        default: return .unknown
        }
    }
}
