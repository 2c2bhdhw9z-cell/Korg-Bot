import SwiftUI

struct PerformanceHubView: View {
    @ObservedObject var store: SimulationStore
    @Environment(\.dismiss) private var dismiss

    private var metrics: Metrics { store.metrics }
    private var totalGPUMs: Double { metrics.simMs + metrics.renderMs + metrics.postMs }

    private var fpsTint: Color {
        let target = Double(store.targetFPS)
        if metrics.fps >= target * 0.92 { return Color(red: 0.35, green: 0.95, blue: 0.55) }
        if metrics.fps >= target * 0.70 { return Color(red: 1.0, green: 0.80, blue: 0.30) }
        return Color(red: 1.0, green: 0.36, blue: 0.36)
    }

    private var thermalTint: Color {
        switch metrics.thermal {
        case "nominal": return .primary
        case "fair": return Color(red: 1.0, green: 0.80, blue: 0.30)
        default: return Color(red: 1.0, green: 0.36, blue: 0.36)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    tileGrid
                    frameGraph
                    stageCard
                    qualityCard
                    benchmarkCard
                }
                .padding(16)
            }
            .navigationTitle("Performance Hub")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - Tiles

    private var tileGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                  spacing: 10) {
            MetricTile(title: "Frame rate", value: String(format: "%.0f", metrics.fps), unit: "fps", tint: fpsTint)
            MetricTile(title: "1% low", value: String(format: "%.0f", metrics.fpsLow), unit: "fps")
            MetricTile(title: "Frame", value: formatMilliseconds(metrics.cpuMs + metrics.gpuMs), unit: "ms")
            MetricTile(title: "CPU submit", value: formatMilliseconds(metrics.cpuMs), unit: "ms")
            MetricTile(title: "GPU total", value: formatMilliseconds(metrics.gpuMs), unit: "ms")
            MetricTile(title: "Simulation", value: formatMilliseconds(metrics.simMs), unit: "ms")
            MetricTile(title: "Particles", value: formatParticles(metrics.particles), unit: "live")
            MetricTile(title: "Steps", value: formatParticles(Int(metrics.stepsPerSecond)), unit: "/s")
            MetricTile(title: "Thermal", value: metrics.thermal.capitalized, tint: thermalTint)
            MetricTile(title: "GPU memory", value: String(format: "%.0f", metrics.allocatedMB), unit: "MB")
        }
    }

    // MARK: - Graph

    private var frameGraph: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Frame time")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text(String(format: "budget %.1f ms", 1000.0 / Double(max(store.targetFPS, 1))))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Canvas { context, size in
                let samples = metrics.frameTimes
                guard samples.count > 1, size.width > 1 else { return }

                let budget = 1000.0 / Double(max(store.targetFPS, 1))
                let peak = max(max(samples.max() ?? budget, budget * 1.3), 0.001)

                let budgetY = size.height * (1 - CGFloat(budget / peak))
                var budgetPath = Path()
                budgetPath.move(to: CGPoint(x: 0, y: budgetY))
                budgetPath.addLine(to: CGPoint(x: size.width, y: budgetY))
                context.stroke(budgetPath,
                               with: .color(.white.opacity(0.20)),
                               style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                var path = Path()
                for (index, sample) in samples.enumerated() {
                    let x = size.width * CGFloat(index) / CGFloat(samples.count - 1)
                    let normalized = CGFloat(min(max(sample / peak, 0), 1))
                    let y = size.height * (1 - normalized)
                    if index == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                context.stroke(path,
                               with: .color(Color(red: 0.40, green: 0.95, blue: 0.60)),
                               style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
            }
            .frame(height: 110)
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text("Peak \(formatMilliseconds(metrics.frameTimes.max() ?? 0)) ms over the last \(metrics.frameTimes.count) frames")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .card()
    }

    // MARK: - Stages

    private var stageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("GPU STAGES")
                .font(.system(size: 10, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(.secondary)

            StageBar(title: "Simulate", value: metrics.simMs, total: max(totalGPUMs, 0.001),
                     tint: Color(red: 0.40, green: 0.75, blue: 1.00))
            StageBar(title: "Accumulate + particles", value: metrics.renderMs, total: max(totalGPUMs, 0.001),
                     tint: Color(red: 0.55, green: 0.95, blue: 0.60))
            StageBar(title: "Composite", value: metrics.postMs, total: max(totalGPUMs, 0.001),
                     tint: Color(red: 1.00, green: 0.80, blue: 0.35))

            Text("Simulated \(formatParticles(metrics.particles)) particles at \(String(format: "%.0f", metrics.stepsPerSecond)) integration steps per second.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .card()
    }

    // MARK: - Quality

    private var qualityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("QUALITY")
                .font(.system(size: 10, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("Target frame rate")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("Target frame rate", selection: $store.targetFPS) {
                    Text("30").tag(30)
                    Text("60").tag(60)
                    Text("120").tag(120)
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Render scale")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("Render scale", selection: $store.renderScale) {
                    Text("50%").tag(0.5)
                    Text("75%").tag(0.75)
                    Text("100%").tag(1.0)
                }
                .pickerStyle(.segmented)
            }

            Toggle("Adaptive quality", isOn: $store.adaptiveQuality)
                .font(.caption)

            HStack {
                Text("Requested")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(formatParticles(store.requestedCount))
                    .font(.caption.monospacedDigit())
            }
            HStack {
                Text("Currently live")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(formatParticles(store.activeCount))
                    .font(.caption.monospacedDigit())
            }

            HStack(spacing: 10) {
                qualityButton("-250k") { store.addParticles(-SimulationStore.countStep) }
                qualityButton("+250k") { store.addParticles(SimulationStore.countStep) }
                qualityButton("-1M") { store.addParticles(-1_000_000) }
                qualityButton("+1M") { store.addParticles(1_000_000) }
            }
        }
        .card()
    }

    // MARK: - Benchmark

    private var benchmarkCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("BENCHMARK")
                .font(.system(size: 10, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(.secondary)

            if let benchmark = store.benchmark {
                Text(benchmark.message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if benchmark.running {
                    ProgressView(value: benchmark.progress)
                        .tint(.white)
                }
                if !benchmark.running, benchmark.bestCount > 0 {
                    Text("Sustainable: \(formatParticles(benchmark.bestCount)) particles")
                        .font(.caption.weight(.semibold))
                }
            } else {
                Text("Ramps the particle count until the frame rate drops below 90% of target, then locks in the last stable count.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                qualityButton(store.isBenchmarking ? "Stop" : "Run benchmark") {
                    if store.isBenchmarking {
                        store.cancelBenchmark()
                    } else {
                        store.startBenchmark()
                    }
                }
                Spacer()
            }
        }
        .card()
    }

    private func qualityButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(.white.opacity(0.10), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
