import Foundation
import Observation
import VPNCore

@Observable final class ProfileAppearance {
    fileprivate(set) var accent: AccentID = .orange
}

/// The saved VPN profiles and which one is active. Single-profile users see exactly one entry; versions before
/// 1.1.0 kept one profile in flat UserDefaults keys, which is migrated on first launch.
@MainActor
final class ProfileStore: ObservableObject {
    static let shared = ProfileStore()
    private let d = UserDefaults.standard

    @Published private(set) var profiles: [VPNProfile] {
        didSet { save(); syncAppearance() }
    }
    @Published private(set) var activeID: String {
        didSet { d.set(activeID, forKey: "activeID"); syncAppearance() }
    }

    var active: VPNProfile { profiles.first { $0.id == activeID } ?? profiles[0] }
    let appearance = ProfileAppearance()

    private func syncAppearance() {
        let accent = active.accentID
        if appearance.accent != accent { appearance.accent = accent }
    }

    static func secretAccount(_ kind: String, _ id: String) -> String { "p/\(id)/\(kind)" }

    private init() {
        var list = (d.data(forKey: "profiles")
            .flatMap { try? JSONDecoder().decode([VPNProfile].self, from: $0) } ?? [])
            .filter { !$0.id.isEmpty }
        if list.isEmpty {
            var p = VPNProfile()
            p.host = d.string(forKey: "host") ?? ""
            p.port = d.string(forKey: "port") ?? ""
            p.proto = d.string(forKey: "proto") ?? "tcp-client"
            p.profilePath = d.string(forKey: "profilePath") ?? ""
            p.username = d.string(forKey: "username") ?? ""
            // Copy the shared secrets into the new per-profile slots; the originals stay as a safety net.
            for kind in ["password", "totp-seed"] {
                let value = Secrets.get(kind)
                if !value.isEmpty { Secrets.set(value, Self.secretAccount(kind, p.id)) }
            }
            list = [p]
        }
        profiles = list
        let saved = d.string(forKey: "activeID") ?? ""
        activeID = list.contains { $0.id == saved } ? saved : list[0].id
        // didSet does not run during init, so persist explicitly.
        save()
        d.set(activeID, forKey: "activeID")
        syncAppearance()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(profiles) { d.set(data, forKey: "profiles") }
    }

    func update(_ edit: (inout VPNProfile) -> Void) {
        var list = profiles
        guard let i = list.firstIndex(where: { $0.id == activeID }) else { return }
        edit(&list[i])
        guard list[i] != profiles[i] else { return }
        profiles = list
    }

    /// Only switches the stored choice; reconnecting is VPNController's job.
    func select(_ id: String) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        activeID = id
    }

    func add() -> VPNProfile {
        let p = VPNProfile()
        profiles.append(p)
        activeID = p.id
        return p
    }

    func removeActive() {
        guard profiles.count > 1 else { return }
        let id = activeID
        Secrets.set("", Self.secretAccount("password", id))
        Secrets.set("", Self.secretAccount("totp-seed", id))
        profiles.removeAll { $0.id == id }
        activeID = profiles[0].id
    }

    func secret(_ kind: String) -> String { Secrets.get(Self.secretAccount(kind, activeID)) }
    func setSecret(_ kind: String, _ value: String) { Secrets.set(value, Self.secretAccount(kind, activeID)) }
}
