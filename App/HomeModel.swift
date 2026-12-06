import Combine
import Foundation
import GoogleHomeSDK
import GoogleHomeTypes
import SwiftUI

/// One Google Home device that can be switched on and off.
struct SwitchableDevice: Identifiable, Hashable {
    let id: String
    let name: String
    let roomName: String
}

/// Talks to Google Home through Google's own Home APIs: sign-in, the device list, live on/off state, and switching.
@MainActor
final class HomeModel: ObservableObject {
    enum Phase: Equatable {
        case starting
        case signedOut
        case connecting
        case ready
        case failed(String)
    }

    @Published var phase: Phase = .starting
    /// Devices that have an on/off switch, by name.
    @Published var devices: [SwitchableDevice] = []
    /// Every device Google shared with the app, for the diagnostics list.
    @Published var allDevices: [(name: String, room: String, switchable: Bool)] = []
    /// Live state, keyed by device id.
    @Published var isOn: [String: Bool] = [:]
    @Published var lastError: String?
    /// Areas the person re-linked by hand: area id -> device ids.
    @Published var manualLinks: [String: [String]] {
        didSet { UserDefaults.standard.set(manualLinks, forKey: "manualLinks") }
    }

    private var home: Home?
    private var roomNames: [String: String] = [:]
    private var listSub: AnyCancellable?
    private var traitSubs: [String: AnyCancellable] = [:]
    private var traits: [String: Matter.OnOffTrait] = [:]

    init() {
        manualLinks = UserDefaults.standard.dictionary(forKey: "manualLinks") as? [String: [String]] ?? [:]
    }

    static func configureSDK() {
        let info = Bundle.main.infoDictionary ?? [:]
        Home.configure {
            $0.teamID = info["GHTeamID"] as? String ?? ""
            $0.clientID = info["GHClientID"] as? String ?? ""
            $0.strictOperationValidation = false
            $0.referencedAutomationTypes = ReferencedAutomationTypes(
                deviceTypes: [OnOffLightDeviceType.self, OnOffPluginUnitDeviceType.self],
                traits: [Matter.OnOffTrait.self]
            )
        }
    }

    // MARK: Sign-in

    func start() async {
        if let restored = await Home.restoreSession() {
            attach(restored)
        } else {
            phase = .signedOut
        }
    }

    func signIn() async {
        phase = .connecting
        do {
            let h = try await Home.connect()
            attach(h)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func changePermissions() async {
        guard let home else { return }
        await home.permissions.presentPermissionsUpdate()
    }

    func signOut() async {
        await home?.disconnect()
        home = nil
        listSub = nil
        traitSubs = [:]
        traits = [:]
        devices = []
        allDevices = []
        isOn = [:]
        phase = .signedOut
    }

    // MARK: Devices

    private func attach(_ h: Home) {
        home = h
        phase = .ready
        Task {
            if let rooms = try? await h.rooms().list() {
                var names: [String: String] = [:]
                for r in rooms { names[r.id] = r.name }
                self.roomNames = names
            }
            self.listSub = h.devices().batched()
                .receive(on: DispatchQueue.main)
                .sink(
                    receiveCompletion: { [weak self] completion in
                        if case .failure(let e) = completion {
                            self?.lastError = "Couldn't load devices: \(e.localizedDescription)"
                        }
                    },
                    receiveValue: { [weak self] set in
                        self?.update(Array(set))
                    })
        }
    }

    private func update(_ list: [HomeDevice]) {
        var all: [(name: String, room: String, switchable: Bool)] = []
        for d in list {
            let room = roomNames[d.roomID ?? ""] ?? ""
            let switchable = d.traits.contains(Matter.OnOffTrait.self)
            all.append((d.name, room, switchable))
            guard switchable, traitSubs[d.id] == nil else { continue }
            let id = d.id
            let entry = SwitchableDevice(id: id, name: d.name, roomName: room)
            if !devices.contains(where: { $0.id == id }) { devices.append(entry) }
            traitSubs[id] = d.traits.subscribe(Matter.OnOffTrait.self)
                .receive(on: DispatchQueue.main)
                .sink(
                    receiveCompletion: { _ in },
                    receiveValue: { [weak self] trait in
                        self?.traits[id] = trait
                        if let v = trait.attributes.onOff { self?.isOn[id] = v }
                    })
        }
        allDevices = all.sorted { $0.room == $1.room ? $0.name < $1.name : $0.room < $1.room }
        devices.sort { $0.roomName == $1.roomName ? $0.name < $1.name : $0.roomName < $1.roomName }
    }

    // MARK: Areas

    private static func norm(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// Which Google devices a tap area switches: the hand-picked ones, or else a name / room match.
    func deviceIDs(for area: Area) -> [String] {
        if let manual = manualLinks[area.id], !manual.isEmpty { return manual }
        let names = Set(area.googleNames.map(Self.norm))
        var ids = devices.filter { names.contains(Self.norm($0.name)) }.map(\.id)
        if let room = area.googleRoom.map(Self.norm) {
            ids += devices.filter { Self.norm($0.roomName) == room && !ids.contains($0.id) }.map(\.id)
        }
        return ids
    }

    func isOn(_ area: Area) -> Bool {
        deviceIDs(for: area).contains { isOn[$0] == true }
    }

    func isLinked(_ area: Area) -> Bool { !deviceIDs(for: area).isEmpty }

    func toggle(_ area: Area) {
        set(area, on: !isOn(area))
    }

    func set(_ area: Area, on: Bool) {
        let ids = deviceIDs(for: area)
        guard !ids.isEmpty else {
            lastError = phase == .ready
                ? "\(area.name) isn't matched to a Google Home device yet. Open Settings to pick one."
                : "Sign in to Google Home first."
            return
        }
        for id in ids { isOn[id] = on }
        for id in ids {
            guard let trait = traits[id] else { continue }
            Task {
                do {
                    if on { try await trait.on() } else { try await trait.off() }
                } catch {
                    self.isOn[id] = !on
                    self.lastError = "\(area.name): \(error.localizedDescription)"
                }
            }
        }
    }

    func allOff() {
        for area in Pano.areas where isOn(area) { set(area, on: false) }
    }
}
