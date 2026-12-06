import SwiftUI

@main
struct ApartmentApp: App {
    @StateObject private var model = HomeModel()

    init() {
        HomeModel.configureSDK()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .task { await model.start() }
        }
    }
}

enum Theme {
    static let bg = Color(red: 0.08, green: 0.094, blue: 0.10)
    static let panel = Color(red: 0.11, green: 0.13, blue: 0.14)
    static let line = Color(red: 0.18, green: 0.20, blue: 0.22)
    static let glow = Color(red: 1.0, green: 0.79, blue: 0.47)
    static let dim = Color(red: 0.60, green: 0.64, blue: 0.65)
}

struct ContentView: View {
    @EnvironmentObject var model: HomeModel
    @AppStorage("night") private var night = true
    @State private var zoom: CGFloat = 1
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                PanoView(night: night, zoom: zoom)
                topBar
            }
            .frame(maxHeight: .infinity)
            .layoutPriority(1)
            SwitchList()
                .frame(height: 300)
        }
        .background(Theme.bg.ignoresSafeArea())
        .sheet(isPresented: $showSettings) { SettingsView() }
        .overlay(alignment: .bottom) { errorBanner }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Text("Apartment").font(.title2.bold()).shadow(radius: 4)
            statusPill
            Spacer()
            roundButton(night ? "moon.fill" : "sun.max.fill", label: night ? "Night look on" : "Night look off") { night.toggle() }
            roundButton("minus.magnifyingglass", label: "Zoom out") { zoom = max(1, zoom / 1.3) }
            roundButton("plus.magnifyingglass", label: "Zoom in") { zoom = min(2.6, zoom * 1.3) }
            roundButton("gearshape.fill", label: "Settings") { showSettings = true }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }

    private var statusPill: some View {
        let (text, color): (String, Color) = {
            switch model.phase {
            case .starting: return ("Starting…", Theme.dim)
            case .signedOut: return ("Not signed in", Color.orange)
            case .connecting: return ("Signing in…", Theme.dim)
            case .ready: return ("Google Home · live", Theme.glow)
            case .failed: return ("Sign-in failed", Color.red)
            }
        }()
        return Text(text)
            .font(.caption)
            .foregroundStyle(color)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(.black.opacity(0.55), in: Capsule())
            .onTapGesture { if model.phase != .ready { showSettings = true } }
    }

    private func roundButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 40, height: 40)
                .background(.black.opacity(0.55), in: Circle())
        }
        .foregroundStyle(.white)
        .accessibilityLabel(label)
    }

    @ViewBuilder private var errorBanner: some View {
        if let err = model.lastError {
            Text(err)
                .font(.callout)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 12))
                .padding(12)
                .onTapGesture { model.lastError = nil }
                .task(id: err) {
                    try? await Task.sleep(for: .seconds(5))
                    if model.lastError == err { model.lastError = nil }
                }
        }
    }
}

/// The real photo; lit spots fade in from the "lights on" photo, and soft pools of light open up the night darkening.
struct PanoView: View {
    @EnvironmentObject var model: HomeModel
    let night: Bool
    let zoom: CGFloat

    private static let offImage = UIImage(named: "off.jpg") ?? UIImage()
    private static let patches: [String: UIImage] = Dictionary(uniqueKeysWithValues: Pano.areas.map { ($0.id, UIImage(named: $0.patch) ?? UIImage()) })

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height * zoom
            let s = h / Pano.size.height
            let w = Pano.size.width * s
            ScrollView([.horizontal, .vertical], showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    Image(uiImage: Self.offImage).resizable().frame(width: w, height: h)
                    darkness(s: s, w: w, h: h)
                    ForEach(Pano.areas) { area in
                        let on = model.isOn(area)
                        ForEach(area.washes) { wash in
                            Circle()
                                .fill(RadialGradient(colors: [wash.color.opacity(0.8 * wash.strength), wash.color.opacity(0)], center: .center, startRadius: 0, endRadius: wash.radius * s))
                                .frame(width: wash.radius * 2 * s, height: wash.radius * 2 * s)
                                .position(x: wash.center.x * s, y: wash.center.y * s)
                                .blendMode(.softLight)
                                .opacity(on ? 1 : 0)
                        }
                        Image(uiImage: Self.patches[area.id] ?? UIImage())
                            .resizable()
                            .frame(width: area.patchFrame.width * s, height: area.patchFrame.height * s)
                            .offset(x: area.patchFrame.minX * s, y: area.patchFrame.minY * s)
                            .opacity(on ? 1 : 0)
                    }
                    ForEach(Pano.areas) { area in
                        label(area).position(x: area.labelPoint.x * s, y: area.labelPoint.y * s)
                    }
                }
                .frame(width: w, height: h, alignment: .topLeading)
                .animation(.easeInOut(duration: 0.45), value: model.isOn)
                .animation(.easeInOut(duration: 0.45), value: night)
                .contentShape(Rectangle())
                .onTapGesture { loc in
                    if let area = Pano.area(at: CGPoint(x: loc.x / s, y: loc.y / s)) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        model.toggle(area)
                    }
                }
            }
            .defaultScrollAnchor(UnitPoint(x: Pano.kitchenX / Pano.size.width, y: 0.5))
        }
        .clipped()
    }

    private func darkness(s: CGFloat, w: CGFloat, h: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Color(red: 0.02, green: 0.03, blue: 0.09).opacity(0.66))
            ForEach(Pano.areas) { area in
                let on = model.isOn(area)
                ForEach(area.washes) { wash in
                    Circle()
                        .fill(RadialGradient(stops: [
                            .init(color: .black.opacity(wash.strength), location: 0),
                            .init(color: .black.opacity(wash.strength * 0.65), location: 0.5),
                            .init(color: .black.opacity(0), location: 1),
                        ], center: .center, startRadius: 0, endRadius: wash.radius * s))
                        .frame(width: wash.radius * 2 * s, height: wash.radius * 2 * s)
                        .position(x: wash.center.x * s, y: wash.center.y * s)
                        .blendMode(.destinationOut)
                        .opacity(on ? 1 : 0)
                }
            }
        }
        .frame(width: w, height: h)
        .compositingGroup()
        .opacity(night ? 1 : 0)
        .allowsHitTesting(false)
    }

    private func label(_ area: Area) -> some View {
        let on = model.isOn(area)
        return HStack(spacing: 5) {
            Circle().fill(on ? Theme.glow : Color.gray).frame(width: 8, height: 8)
                .shadow(color: on ? Theme.glow : .clear, radius: 4)
            Text(area.name).font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(.black.opacity(0.6), in: Capsule())
        .fixedSize()
        .allowsHitTesting(false)
    }
}

struct SwitchList: View {
    @EnvironmentObject var model: HomeModel

    private var rooms: [String] {
        var seen: [String] = []
        for a in Pano.areas where !seen.contains(a.room) { seen.append(a.room) }
        return seen
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Switches").font(.headline)
                    Spacer()
                    Button("All off") { model.allOff() }
                        .buttonStyle(.bordered)
                }
                ForEach(rooms, id: \.self) { room in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(room).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.dim)
                        ForEach(Pano.areas.filter { $0.room == room }) { area in
                            Toggle(isOn: Binding(get: { model.isOn(area) }, set: { model.set(area, on: $0) })) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(area.name)
                                    Text(model.isLinked(area) ? linkedNames(area) : "Not matched yet")
                                        .font(.caption).foregroundStyle(Theme.dim)
                                }
                            }
                            .tint(Theme.glow)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Theme.bg, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Theme.panel)
    }

    private func linkedNames(_ area: Area) -> String {
        let ids = model.deviceIDs(for: area)
        return "Google: " + model.devices.filter { ids.contains($0.id) }.map(\.name).joined(separator: ", ")
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: HomeModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Google Home") {
                    switch model.phase {
                    case .ready:
                        Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.glow)
                        Button("Choose which devices this app can use") { Task { await model.changePermissions() } }
                        Button("Sign out", role: .destructive) { Task { await model.signOut() } }
                    case .connecting, .starting:
                        ProgressView()
                    case .failed(let msg):
                        Text(msg).font(.callout).foregroundStyle(.red)
                        Button("Try again") { Task { await model.signIn() } }
                    case .signedOut:
                        Button("Sign in with Google") { Task { await model.signIn() } }
                    }
                }
                if model.phase == .ready {
                    Section {
                        ForEach(Pano.areas) { area in
                            NavigationLink {
                                LinkPicker(area: area)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(area.name)
                                    Text(linked(area)).font(.caption).foregroundStyle(Theme.dim)
                                }
                            }
                        }
                    } header: {
                        Text("Tap areas")
                    } footer: {
                        Text("Each area in the photo is matched to Google Home devices by name. Pick different ones if a match is wrong.")
                    }
                    Section("Everything Google shared (\(model.allDevices.count))") {
                        ForEach(Array(model.allDevices.enumerated()), id: \.offset) { _, d in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(d.name)
                                    if !d.room.isEmpty { Text(d.room).font(.caption).foregroundStyle(Theme.dim) }
                                }
                                Spacer()
                                Text(d.switchable ? "on/off" : "can't switch")
                                    .font(.caption)
                                    .foregroundStyle(d.switchable ? Theme.glow : Theme.dim)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func linked(_ area: Area) -> String {
        let ids = model.deviceIDs(for: area)
        let names = model.devices.filter { ids.contains($0.id) }.map(\.name)
        let auto = model.manualLinks[area.id]?.isEmpty ?? true
        return names.isEmpty ? "Not matched" : names.joined(separator: ", ") + (auto ? " (auto)" : "")
    }
}

struct LinkPicker: View {
    @EnvironmentObject var model: HomeModel
    let area: Area

    var body: some View {
        List {
            Section {
                Button("Match automatically by name") { model.manualLinks[area.id] = nil }
            }
            Section("Google Home devices") {
                ForEach(model.devices) { d in
                    let picked = model.deviceIDs(for: area).contains(d.id)
                    Button {
                        var ids = model.deviceIDs(for: area)
                        if picked { ids.removeAll { $0 == d.id } } else { ids.append(d.id) }
                        model.manualLinks[area.id] = ids
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(d.name).foregroundStyle(.primary)
                                if !d.roomName.isEmpty { Text(d.roomName).font(.caption).foregroundStyle(Theme.dim) }
                            }
                            Spacer()
                            if picked { Image(systemName: "checkmark").foregroundStyle(Theme.glow) }
                        }
                    }
                }
            }
        }
        .navigationTitle(area.name)
    }
}
