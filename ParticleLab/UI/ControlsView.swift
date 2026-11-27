import SwiftUI

struct ControlsView: View {
    @ObservedObject var store: SimulationStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    particleCard
                    physicsCard
                    forcesCard
                    attractorsCard
                    spawnCard
                    renderCard
                    cameraCard
                }
                .padding(16)
            }
            .navigationTitle("Parameters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - Particles

    private var particleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Particles")

            HStack(spacing: 10) {
                actionButton("-250k") { store.addParticles(-SimulationStore.countStep) }

                VStack(spacing: 0) {
                    Text(formatParticles(store.requestedCount))
                        .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    Text("REQUESTED")
                        .font(.system(size: 8, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)

                actionButton("+250k") { store.addParticles(SimulationStore.countStep) }
            }

            Slider(
                value: Binding(
                    get: { Double(store.requestedCount) },
                    set: { store.setRequestedCount(Int($0)) }
                ),
                in: Double(SimulationStore.minCount)...Double(SimulationStore.maxCount)
            )

            HStack {
                Text("Active \(formatParticles(store.activeCount))")
                Spacer()
                Text("Buffer \(formatParticles(SimulationStore.maxCount)) max")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                actionButton("Reset particles") { store.resetParticles() }
                actionButton(store.isPaused ? "Resume" : "Pause") { store.isPaused.toggle() }
            }
        }
        .card()
    }

    // MARK: - Physics

    private var physicsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Physics")
            SliderRow(title: "Time scale",
                      value: store.binding(\.physics.timeScale),
                      range: 0...3,
                      format: "%.2fx")
            IntStepperRow(title: "Substeps", value: store.binding(\.physics.substeps), range: 1...4)
            SliderRow(title: "Damping",
                      value: store.binding(\.physics.damping),
                      range: 0.90...1.0,
                      format: "%.4f")
            SliderRow(title: "Drag",
                      value: store.binding(\.physics.drag),
                      range: 0...4,
                      format: "%.2f")
            SliderRow(title: "Max speed",
                      value: store.binding(\.physics.maxSpeed),
                      range: 1...200,
                      format: "%.0f")
            SliderRow(title: "World radius",
                      value: store.binding(\.physics.worldRadius),
                      range: 2...45,
                      format: "%.1f")
            SliderRow(title: "Bounce loss",
                      value: store.binding(\.physics.bounceLoss),
                      range: 0...0.99,
                      format: "%.2f")
            PickerRow(title: "Boundary",
                      selection: store.binding(\.physics.boundary),
                      options: BoundaryKind.allCases.map { $0.title })
        }
        .card()
    }

    // MARK: - Forces

    private var forcesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Forces")
            Vec3Row(title: "Gravity", value: store.binding(\.forces.gravity), range: -40...40)
            Vec3Row(title: "Wind", value: store.binding(\.forces.wind), range: -30...30)
            SliderRow(title: "Turbulence",
                      value: store.binding(\.forces.turbulence),
                      range: 0...20,
                      format: "%.2f")
            SliderRow(title: "Swirl",
                      value: store.binding(\.forces.swirl),
                      range: -20...20,
                      format: "%.2f")
            SliderRow(title: "Curl scale",
                      value: store.binding(\.forces.curlScale),
                      range: 0.02...2,
                      format: "%.3f")
            SliderRow(title: "Curl strength",
                      value: store.binding(\.forces.curlStrength),
                      range: 0...24,
                      format: "%.2f")
            SliderRow(title: "Curl speed",
                      value: store.binding(\.forces.curlSpeed),
                      range: 0...3,
                      format: "%.2f")
            IntStepperRow(title: "Curl octaves",
                          value: store.binding(\.forces.curlOctaves),
                          range: 1...3)
            SliderRow(title: "Attractor strength",
                      value: store.binding(\.forces.attractorStrength),
                      range: 0...10,
                      format: "%.2f")
            SliderRow(title: "Softening",
                      value: store.binding(\.forces.softening),
                      range: 0.05...4,
                      format: "%.2f")
            SliderRow(title: "Touch strength",
                      value: $store.touchStrength,
                      range: 0...600,
                      format: "%.0f")
        }
        .card()
    }

    // MARK: - Attractors

    private var attractorsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Attractors")

            ForEach(0..<8, id: \.self) { index in
                let slot = store.attractorBinding(index)

                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Enabled", isOn: slot.enabled)
                            .font(.caption)
                        Vec3Row(title: "Position", value: slot.position, range: -40...40)
                        SliderRow(title: "Mass", value: slot.mass, range: 0...240, format: "%.1f")
                        SliderRow(title: "Influence radius",
                                  value: slot.radius,
                                  range: 0...30,
                                  format: "%.1f")
                        SliderRow(title: "Orbit swirl", value: slot.swirl, range: -12...12, format: "%.2f")
                        SliderRow(title: "Polarity", value: slot.polarity, range: -1...1, format: "%.2f")
                    }
                    .padding(.top, 6)
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(slot.wrappedValue.enabled ? Color.green : Color.white.opacity(0.2))
                            .frame(width: 7, height: 7)
                        Text("Attractor \(index + 1)")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Text(String(format: "%.0f", slot.wrappedValue.mass))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(.secondary)
            }
        }
        .card()
    }

    // MARK: - Spawn

    private var spawnCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Spawn")
            PickerRow(title: "Volume",
                      selection: store.binding(\.spawn.shape),
                      options: SpawnShapeKind.allCases.map { $0.title })
            Vec3Row(title: "Origin", value: store.binding(\.spawn.origin), range: -30...30)
            SliderRow(title: "Radius", value: store.binding(\.spawn.radius), range: 0.1...30, format: "%.2f")
            SliderRow(title: "Thickness", value: store.binding(\.spawn.thickness), range: 0.01...1, format: "%.2f")
            SliderRow(title: "Launch speed", value: store.binding(\.spawn.speed), range: 0...40, format: "%.2f")
            SliderRow(title: "Orbital blend", value: store.binding(\.spawn.orbital), range: 0...1, format: "%.2f")
            SliderRow(title: "Direction jitter", value: store.binding(\.spawn.jitter), range: 0...1, format: "%.2f")
            SliderRow(title: "Respawn rate", value: store.binding(\.spawn.respawn), range: 0...4, format: "%.2f/s")
        }
        .card()
    }

    // MARK: - Render

    private var renderCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Rendering")
            PickerRow(title: "Primitive",
                      selection: store.binding(\.render.mode),
                      options: ParticleRenderMode.allCases.map { $0.title })
            PickerRow(title: "Blending",
                      selection: store.binding(\.render.blend),
                      options: BlendKind.allCases.map { $0.title })

            SliderRow(title: "Point size", value: store.binding(\.render.pointSize), range: 1...24, format: "%.1f px")
            SliderRow(title: "Sprite size", value: store.binding(\.render.quadSize), range: 0.005...0.4, format: "%.3f")
            SliderRow(title: "Size attenuation", value: store.binding(\.render.sizeAttenuation), range: 0...1, format: "%.2f")

            PickerRow(title: "Colour source",
                      selection: store.binding(\.render.colorMode),
                      options: ColorModeKind.allCases.map { $0.title })

            VStack(alignment: .leading, spacing: 8) {
                Text("PALETTE")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                ForEach(0..<4, id: \.self) { index in
                    ColorRow(title: "Stop \(index + 1)", color: store.paletteBinding(index))
                }
            }

            SliderRow(title: "Brightness", value: store.binding(\.render.brightness), range: 0...5, format: "%.2f")
            SliderRow(title: "Exposure", value: store.binding(\.render.exposure), range: 0.1...5, format: "%.2f")
            SliderRow(title: "Saturation", value: store.binding(\.render.saturation), range: 0...2, format: "%.2f")
            SliderRow(title: "Softness", value: store.binding(\.render.softness), range: 0.02...1, format: "%.2f")
            SliderRow(title: "Trail persistence", value: store.binding(\.render.persistence), range: 0...0.995, format: "%.3f")
            ColorRow(title: "Background", color: store.binding(\.render.background))
        }
        .card()
    }

    // MARK: - Camera

    private var cameraCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Camera")
            SliderRow(title: "Distance", value: store.binding(\.camera.distance), range: 3...160, format: "%.1f")
            SliderRow(title: "Field of view", value: store.binding(\.camera.fov), range: 20...110, format: "%.0f deg")
            SliderRow(title: "Yaw", value: store.binding(\.camera.yaw), range: -3.14...3.14, format: "%.2f")
            SliderRow(title: "Pitch", value: store.binding(\.camera.pitch), range: -1.5...1.5, format: "%.2f")
            SliderRow(title: "Auto orbit", value: store.binding(\.camera.autoOrbit), range: -1...1, format: "%.2f rad/s")
        }
        .card()
    }

    // MARK: - Helpers

    private func header(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .bold))
            .tracking(1.6)
            .foregroundStyle(.secondary)
    }

    private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.white.opacity(0.10), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
