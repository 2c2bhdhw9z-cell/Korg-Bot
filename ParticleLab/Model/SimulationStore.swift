import Foundation
import SwiftUI
import QuartzCore

struct FrameStats {
    var wallMs: Double = 16
    var cpuMs: Double = 0
    var gpuMs: Double = 0
    var simMs: Double = 0
    var renderMs: Double = 0
    var postMs: Double = 0
    var particles: Int = 0
    var steps: Int = 0
    var allocatedMB: Double = 0
}

struct Metrics {
    var fps: Double = 0
    var fpsLow: Double = 0
    var cpuMs: Double = 0
    var gpuMs: Double = 0
    var simMs: Double = 0
    var renderMs: Double = 0
    var postMs: Double = 0
    var particles: Int = 0
    var requested: Int = 0
    var stepsPerSecond: Double = 0
    var frameTimes: [Double] = []
    var thermal: String = "nominal"
    var allocatedMB: Double = 0
    var targetFPS: Int = 120
    var renderScale: Double = 1
}

struct BenchmarkState {
    var running = false
    var currentCount = 0
    var bestCount = 0
    var message = ""
    var progress: Double = 0
}

final class SimulationStore: ObservableObject {

    static let defaultCount = 1_500_000
    static let countStep = 250_000
    static let minCount = 1_000
    static let maxCount = 8_000_000

    @Published var params: SimParams
    @Published var presetName: String
    @Published var requestedCount: Int
    @Published var activeCount: Int
    @Published var isPaused = false
    @Published var renderScale: Double = 1.0
    @Published var targetFPS: Int = 120
    @Published var adaptiveQuality = true
    @Published var metrics = Metrics()
    @Published var touchActive = false
    @Published var touchPoint = SIMD2<Float>(0.5, 0.5)
    @Published var touchStrength: Double = 180
    @Published var resetToken = 0
    @Published var userPresets: [Preset] = []
    @Published var benchmark: BenchmarkState?
    @Published var toast: String?

    private var frameTimes: [Double] = []
    private var lastPublish: CFTimeInterval = 0
    private var stepsSincePublish = 0.0
    private var benchmarkStageStart: CFTimeInterval = 0
    private var restoreAdaptive = true

    private static let userPresetKey = "particlelab.userPresets.v1"

    init() {
        let preset = Presets.first
        params = preset.params
        presetName = preset.name
        requestedCount = preset.count
        activeCount = preset.count
        loadUserPresets()
    }

    // MARK: - Presets

    func apply(_ preset: Preset) {
        params = preset.params.normalized()
        presetName = preset.name
        let target = min(max(preset.count, Self.minCount), Self.maxCount)
        requestedCount = target
        activeCount = target
        resetToken += 1
    }

    func resetParticles() {
        resetToken += 1
    }

    func loadUserPresets() {
        guard let data = UserDefaults.standard.data(forKey: Self.userPresetKey) else { return }
        if let decoded = try? JSONDecoder().decode([Preset].self, from: data) {
            userPresets = decoded
        }
    }

    func saveCurrentPreset(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let preset = Preset(id: UUID().uuidString,
                            name: trimmed,
                            tagline: "Custom preset",
                            count: requestedCount,
                            params: params.normalized())
        userPresets.removeAll { $0.name == trimmed }
        userPresets.insert(preset, at: 0)
        persistUserPresets()
        presetName = trimmed
        toast = "Saved \"\(trimmed)\""
    }

    func deleteUserPreset(_ preset: Preset) {
        userPresets.removeAll { $0.id == preset.id }
        persistUserPresets()
        if presetName == preset.name { presetName = "Custom" }
    }

    private func persistUserPresets() {
        if let data = try? JSONEncoder().encode(userPresets) {
            UserDefaults.standard.set(data, forKey: Self.userPresetKey)
        }
    }

    // MARK: - Bindings

    func binding<T>(_ keyPath: WritableKeyPath<SimParams, T>) -> Binding<T> {
        Binding(
            get: { self.params[keyPath: keyPath] },
            set: { value in
                self.params[keyPath: keyPath] = value
                self.presetName = "Custom"
            }
        )
    }

    func attractorBinding(_ index: Int) -> Binding<AttractorParams> {
        Binding(
            get: {
                let slots = self.params.forces.paddedAttractors()
                return slots[min(max(index, 0), 7)]
            },
            set: { value in
                var slots = self.params.forces.paddedAttractors()
                slots[min(max(index, 0), 7)] = value
                self.params.forces.attractors = slots
                self.presetName = "Custom"
            }
        )
    }

    func paletteBinding(_ index: Int) -> Binding<RGBAColor> {
        Binding(
            get: {
                let slots = self.params.render.paddedPalette()
                return slots[min(max(index, 0), 3)]
            },
            set: { value in
                var slots = self.params.render.paddedPalette()
                slots[min(max(index, 0), 3)] = value
                self.params.render.palette = slots
                self.presetName = "Custom"
            }
        )
    }

    // MARK: - Particle counts

    func addParticles(_ delta: Int) {
        let target = min(max(requestedCount + delta, Self.minCount), Self.maxCount)
        requestedCount = target
        activeCount = target
    }

    func setRequestedCount(_ value: Int) {
        let target = min(max(value, Self.minCount), Self.maxCount)
        requestedCount = target
        activeCount = target
    }

    // MARK: - Touch

    func setTouch(_ point: SIMD2<Float>, active: Bool) {
        touchPoint = SIMD2<Float>(min(max(point.x, 0), 1), min(max(point.y, 0), 1))
        touchActive = active
    }

    // MARK: - Benchmark

    var isBenchmarking: Bool { benchmark?.running == true }

    func startBenchmark() {
        restoreAdaptive = adaptiveQuality
        adaptiveQuality = false
        isPaused = false
        frameTimes.removeAll()
        benchmarkStageStart = CACurrentMediaTime()
        requestedCount = 250_000
        activeCount = 250_000
        resetToken += 1
        benchmark = BenchmarkState(running: true,
                                   currentCount: 250_000,
                                   bestCount: 0,
                                   message: "Measuring baseline at 0.25M",
                                   progress: 0)
    }

    func cancelBenchmark() {
        benchmark = nil
        adaptiveQuality = restoreAdaptive
    }

    // MARK: - Frame ingestion

    func ingest(_ stats: FrameStats) {
        frameTimes.append(min(max(stats.wallMs, 0.05), 500))
        if frameTimes.count > 180 {
            frameTimes.removeFirst(frameTimes.count - 180)
        }
        stepsSincePublish += Double(stats.steps)

        let now = CACurrentMediaTime()
        guard now - lastPublish >= 0.1 else { return }
        let elapsed = max(now - lastPublish, 0.001)
        lastPublish = now

        let recent = Array(frameTimes.suffix(45))
        let averageMs = recent.isEmpty ? stats.wallMs : recent.reduce(0, +) / Double(recent.count)
        let fps = averageMs > 0.001 ? 1000.0 / averageMs : 0
        let worstMs = frameTimes.suffix(90).max() ?? averageMs
        let lowFPS = worstMs > 0.001 ? 1000.0 / worstMs : 0
        let stepsPerSecond = stepsSincePublish / elapsed
        stepsSincePublish = 0

        var m = Metrics()
        m.fps = fps
        m.fpsLow = lowFPS
        m.cpuMs = stats.cpuMs
        m.gpuMs = stats.gpuMs
        m.simMs = stats.simMs
        m.renderMs = stats.renderMs
        m.postMs = stats.postMs
        m.particles = activeCount
        m.requested = requestedCount
        m.stepsPerSecond = stepsPerSecond
        m.frameTimes = Array(frameTimes.suffix(120))
        m.thermal = Self.thermalDescription()
        m.allocatedMB = stats.allocatedMB
        m.targetFPS = targetFPS
        m.renderScale = renderScale

        if benchmark?.running == true {
            advanceBenchmark(fps: fps, now: now, metrics: &m)
        } else if isPaused {
            activeCount = requestedCount
        } else if adaptiveQuality {
            applyAdaptiveQuality(fps: fps)
        } else {
            activeCount = requestedCount
        }

        metrics = m
    }

    private func applyAdaptiveQuality(fps: Double) {
        let target = Double(targetFPS)
        if fps < target * 0.93, activeCount > Self.minCount {
            let next = max(Self.minCount, Int(Double(activeCount) * 0.93))
            if next < activeCount { activeCount = next }
        } else if fps > target * 0.985, activeCount < requestedCount {
            let step = max(4_096, activeCount / 40)
            let next = min(requestedCount, activeCount + step)
            if next > activeCount { activeCount = next }
        }
    }

    private func advanceBenchmark(fps: Double, now: CFTimeInterval, metrics m: inout Metrics) {
        guard var state = benchmark else { return }
        state.progress = min(1, Double(activeCount) / Double(Self.maxCount))
        m.particles = activeCount

        guard now - benchmarkStageStart >= 1.0 else {
            benchmark = state
            return
        }

        let threshold = Double(targetFPS) * 0.90
        if fps < threshold || activeCount >= Self.maxCount {
            let sustainable = max(Self.minCount, Int(Double(activeCount) * 0.9))
            state.running = false
            state.bestCount = sustainable
            state.message = String(format: "%.2fM particles held %.0f fps (%.2f ms)",
                                   Double(activeCount) / 1_000_000.0, fps, 1000.0 / max(fps, 1))
            requestedCount = sustainable
            activeCount = sustainable
            adaptiveQuality = restoreAdaptive
            benchmark = state
            toast = "Benchmark complete"
        } else {
            var next = min(Self.maxCount, activeCount + 250_000)
            if next == activeCount { next = Self.maxCount }
            requestedCount = next
            activeCount = next
            state.currentCount = next
            state.message = String(format: "Testing %.2fM particles", Double(next) / 1_000_000.0)
            benchmarkStageStart = now
            benchmark = state
        }
    }

    private static func thermalDescription() -> String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }
}
