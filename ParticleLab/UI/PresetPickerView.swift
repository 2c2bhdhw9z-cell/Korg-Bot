import SwiftUI

struct PresetPickerView: View {
    @ObservedObject var store: SimulationStore
    @Environment(\.dismiss) private var dismiss

    @State private var showSave = false
    @State private var draftName = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Factory presets") {
                    ForEach(Presets.all) { preset in
                        row(preset)
                    }
                }

                Section("Your presets") {
                    if store.userPresets.isEmpty {
                        Text("Nothing saved yet")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.userPresets) { preset in
                            row(preset)
                                .swipeActions {
                                    Button("Delete", role: .destructive) {
                                        store.deleteUserPreset(preset)
                                    }
                                }
                        }
                    }
                }

                Section {
                    Button("Save current as preset") {
                        draftName = store.presetName == "Custom" ? "" : "\(store.presetName) copy"
                        showSave = true
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Presets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .alert("Save preset", isPresented: $showSave) {
                TextField("Name", text: $draftName)
                Button("Save") {
                    store.saveCurrentPreset(named: draftName)
                    draftName = ""
                    dismiss()
                }
                Button("Cancel", role: .cancel) { draftName = "" }
            } message: {
                Text("Stores every parameter plus the current particle count.")
            }
        }
    }

    private func row(_ preset: Preset) -> some View {
        Button {
            store.apply(preset)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.name)
                        .font(.subheadline.weight(.semibold))
                    Text(preset.tagline)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Text(formatParticles(preset.count))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                if store.presetName == preset.name {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
