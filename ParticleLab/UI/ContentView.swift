import SwiftUI

struct ContentView: View {
    @StateObject private var store = SimulationStore()
    @State private var renderer: Renderer?
    @State private var showControls = false
    @State private var showHub = false
    @State private var showPresets = false
    @State private var zoomBase: Double?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let renderer {
                MetalView(renderer: renderer)
                    .ignoresSafeArea()
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                    Text("Metal is unavailable on this device")
                        .font(.footnote)
                }
                .foregroundStyle(.secondary)
            }

            touchLayer

            VStack(spacing: 0) {
                HUDView(store: store) { showHub = true }
                    .padding(.horizontal, 14)
                    .padding(.top, 6)

                Spacer(minLength: 0)

                PresetStrip(store: store) { showPresets = true }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)

                ControlDock(store: store,
                            openControls: { showControls = true },
                            openHub: { showHub = true })
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }

            if let toast = store.toast {
                Text(toast)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.top, 64)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .transition(.opacity)
            }
        }
        .onAppear {
            if renderer == nil {
                renderer = Renderer(store: store)
            }
        }
        .task(id: store.toast) {
            guard store.toast != nil else { return }
            try? await Task.sleep(for: .seconds(1.9))
            store.toast = nil
        }
        .sheet(isPresented: $showControls) {
            ControlsView(store: store)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showHub) {
            PerformanceHubView(store: store)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showPresets) {
            PresetPickerView(store: store)
                .presentationDetents([.medium, .large])
        }
    }

    private var touchLayer: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let width = max(geo.size.width, 1)
                            let height = max(geo.size.height, 1)
                            store.setTouch(SIMD2<Float>(Float(value.location.x / width),
                                                        Float(value.location.y / height)),
                                           active: true)
                        }
                        .onEnded { _ in
                            store.setTouch(store.touchPoint, active: false)
                        }
                )
                .simultaneousGesture(
                    MagnifyGesture()
                        .onChanged { value in
                            let binding = store.binding(\.camera.distance)
                            let base = zoomBase ?? binding.wrappedValue
                            if zoomBase == nil { zoomBase = base }
                            binding.wrappedValue = min(max(base / Double(value.magnification), 3), 160)
                        }
                        .onEnded { _ in zoomBase = nil }
                )
        }
        .ignoresSafeArea()
    }
}

// MARK: - HUD

struct HUDView: View {
    @ObservedObject var store: SimulationStore
    var onTap: () -> Void

    private var fpsColor: Color {
        let target = Double(store.targetFPS)
        let fps = store.metrics.fps
        if fps >= target * 0.92 { return Color(red: 0.35, green: 0.95, blue: 0.55) }
        if fps >= target * 0.70 { return Color(red: 1.0, green: 0.80, blue: 0.30) }
        return Color(red: 1.0, green: 0.36, blue: 0.36)
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(format: "%.0f", store.metrics.fps))
                        .font(.system(size: 27, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(fpsColor)
                    Text("FPS")
                        .font(.system(size: 8, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(.secondary)
                }

                Rectangle()
                    .fill(.white.opacity(0.12))
                    .frame(width: 1, height: 26)

                VStack(alignment: .leading, spacing: 0) {
                    Text(formatMilliseconds(store.metrics.cpuMs + store.metrics.gpuMs))
                        .font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
                    Text("FRAME MS")
                        .font(.system(size: 8, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(.secondary)
                }

                Rectangle()
                    .fill(.white.opacity(0.12))
                    .frame(width: 1, height: 26)

                VStack(alignment: .leading, spacing: 0) {
                    Text(formatParticles(store.metrics.particles))
                        .font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
                    Text("PARTICLES")
                        .font(.system(size: 8, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Dock

struct ControlDock: View {
    @ObservedObject var store: SimulationStore
    var openControls: () -> Void
    var openHub: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            dockButton("minus", "250k", action: { store.addParticles(-SimulationStore.countStep) })
            dockButton("plus", "+250k", action: { store.addParticles(SimulationStore.countStep) })
            dockButton(store.isPaused ? "play.fill" : "pause.fill",
                       store.isPaused ? "Play" : "Pause",
                       action: { store.isPaused.toggle() })
            dockButton("arrow.counterclockwise", "Reset", action: { store.resetParticles() })
            dockButton("slider.horizontal.3", "Tune", action: openControls)
            dockButton("speedometer", "Perf", action: openHub)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
        )
    }

    private func dockButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(height: 20)
                Text(label)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Preset strip

struct PresetStrip: View {
    @ObservedObject var store: SimulationStore
    var onBrowse: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(Presets.all) { preset in
                    chip(preset.name, selected: store.presetName == preset.name) {
                        store.apply(preset)
                    }
                }
                if store.presetName == "Custom" {
                    chip("Custom", selected: true) { }
                }
                Button(action: onBrowse) {
                    HStack(spacing: 4) {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 10, weight: .semibold))
                        Text("All")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(selected ? Color.black : Color.primary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background {
                    if selected {
                        Capsule().fill(.white)
                    } else {
                        Capsule().fill(.ultraThinMaterial)
                    }
                }
                .overlay(Capsule().strokeBorder(.white.opacity(selected ? 0 : 0.1), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
