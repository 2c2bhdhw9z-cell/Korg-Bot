import SwiftUI

func formatParticles(_ count: Int) -> String {
    if count >= 1_000_000 {
        return String(format: "%.2fM", Double(count) / 1_000_000)
    }
    if count >= 10_000 {
        return String(format: "%.0fk", Double(count) / 1_000)
    }
    return "\(count)"
}

func formatMilliseconds(_ ms: Double) -> String {
    if ms <= 0 { return "--" }
    if ms < 1 { return String(format: "%.2f", ms) }
    return String(format: "%.1f", ms)
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.white.opacity(0.07), lineWidth: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = 14) -> some View {
        modifier(CardBackground(padding: padding))
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var format: String = "%.2f"
    var tint: Color = .white

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Text(String(format: format, value))
                    .font(.caption.monospacedDigit())
            }
            Slider(value: $value, in: range)
                .tint(tint)
        }
    }
}

struct IntStepperRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Stepper(value: $value, in: range) {
                Text("\(value)")
                    .font(.caption.monospacedDigit())
            }
            .fixedSize()
        }
    }
}

struct Vec3Row: View {
    let title: String
    @Binding var value: Vec3
    let range: ClosedRange<Double>

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            axis("X", binding: Binding(get: { value.x }, set: { value.x = $0 }), tint: .red)
            axis("Y", binding: Binding(get: { value.y }, set: { value.y = $0 }), tint: .green)
            axis("Z", binding: Binding(get: { value.z }, set: { value.z = $0 }), tint: .blue)
        }
    }

    private func axis(_ label: String, binding: Binding<Double>, tint: Color) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .bold).monospaced())
                .foregroundStyle(tint)
                .frame(width: 12)
            Slider(value: binding, in: range)
                .tint(tint)
            Text(String(format: "%.1f", binding.wrappedValue))
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
        }
    }
}

struct PickerRow: View {
    let title: String
    @Binding var selection: Int
    let options: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker(title, selection: $selection) {
                ForEach(options.indices, id: \.self) { index in
                    Text(options[index]).tag(index)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}

struct ColorRow: View {
    let title: String
    @Binding var color: RGBAColor

    var body: some View {
        ColorPicker(title,
                    selection: Binding(
                        get: { color.swiftUI },
                        set: { color = RGBAColor.from($0) }
                    ),
                    supportsOpacity: false)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

struct MetricTile: View {
    let title: String
    let value: String
    var unit: String = ""
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tint)
                Text(unit)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

struct StageBar: View {
    let title: String
    let value: Double
    let total: Double
    var tint: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(formatMilliseconds(value)) ms")
                    .font(.caption.monospacedDigit())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.08))
                    Capsule()
                        .fill(tint)
                        .frame(width: max(2, geo.size.width * CGFloat(min(value / max(total, 0.001), 1))))
                }
            }
            .frame(height: 5)
        }
    }
}
