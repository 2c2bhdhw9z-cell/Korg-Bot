import SwiftUI
import UIKit

// MARK: - Small value types

struct Vec3: Codable, Hashable {
    var x: Double
    var y: Double
    var z: Double

    init(_ x: Double = 0, _ y: Double = 0, _ z: Double = 0) {
        self.x = x
        self.y = y
        self.z = z
    }

    var simd: SIMD3<Float> { SIMD3<Float>(Float(x), Float(y), Float(z)) }

    static let zero = Vec3()
}

struct RGBAColor: Codable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    var swiftUI: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }

    var simd: SIMD4<Float> { SIMD4<Float>(Float(r), Float(g), Float(b), Float(a)) }

    static func from(_ color: Color) -> RGBAColor {
        let ui = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 1
        ui.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return RGBAColor(Double(red), Double(green), Double(blue), Double(alpha))
    }

    static let black = RGBAColor(0, 0, 0, 1)
    static let white = RGBAColor(1, 1, 1, 1)
}

// MARK: - Enums surfaced in the UI

enum BoundaryKind: Int, CaseIterable, Identifiable {
    case wrap, bounce, clamp, kill

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .wrap: return "Wrap"
        case .bounce: return "Bounce"
        case .clamp: return "Clamp"
        case .kill: return "Recycle"
        }
    }
}

enum SpawnShapeKind: Int, CaseIterable, Identifiable {
    case point, sphere, box, disc, ring, line

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .point: return "Point"
        case .sphere: return "Sphere"
        case .box: return "Box"
        case .disc: return "Disc"
        case .ring: return "Ring"
        case .line: return "Line"
        }
    }
}

enum ColorModeKind: Int, CaseIterable, Identifiable {
    case speed, radius, direction, fixed

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .speed: return "Speed"
        case .radius: return "Radius"
        case .direction: return "Heading"
        case .fixed: return "Fixed"
        }
    }
}

enum ParticleRenderMode: Int, CaseIterable, Identifiable {
    case points, quads

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .points: return "Points"
        case .quads: return "Sprites"
        }
    }
}

enum BlendKind: Int, CaseIterable, Identifiable {
    case additive, alpha

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .additive: return "Additive"
        case .alpha: return "Alpha"
        }
    }
}

// MARK: - Parameters

struct PhysicsParams: Codable, Hashable {
    var timeScale: Double = 1.0
    var substeps: Int = 1
    var damping: Double = 0.999
    var drag: Double = 0.05
    var maxSpeed: Double = 60
    var boundary: Int = 0
    var worldRadius: Double = 22
    var bounceLoss: Double = 0.55
}

struct AttractorParams: Codable, Hashable, Identifiable {
    var id = UUID()
    var enabled: Bool = false
    var position = Vec3()
    var mass: Double = 20
    var radius: Double = 0
    var swirl: Double = 0
    var polarity: Double = 1

    private enum CodingKeys: String, CodingKey {
        case id, enabled, position, mass, radius, swirl, polarity
    }
}

struct ForceParams: Codable, Hashable {
    var gravity = Vec3(0, 0, 0)
    var wind = Vec3(0, 0, 0)
    var turbulence: Double = 0
    var curlScale: Double = 0.3
    var curlStrength: Double = 0
    var curlSpeed: Double = 0.25
    var curlOctaves: Int = 2
    var swirl: Double = 0
    var attractorStrength: Double = 1
    var softening: Double = 0.9
    var attractors: [AttractorParams] = AttractorParams.defaults

    func paddedAttractors() -> [AttractorParams] {
        var out = Array(attractors.prefix(8))
        while out.count < 8 { out.append(AttractorParams()) }
        return out
    }
}

extension AttractorParams {
    static var defaults: [AttractorParams] {
        var list = (0..<8).map { _ in AttractorParams() }
        list[0].enabled = true
        list[0].mass = 40
        list[0].radius = 0
        return list
    }
}

struct SpawnParams: Codable, Hashable {
    var shape: Int = SpawnShapeKind.disc.rawValue
    var origin = Vec3()
    var radius: Double = 12
    var thickness: Double = 0.08
    var speed: Double = 2.6
    var orbital: Double = 1
    var jitter: Double = 0.03
    var respawn: Double = 0
}

struct RenderParams: Codable, Hashable {
    var mode: Int = ParticleRenderMode.points.rawValue
    var pointSize: Double = 2.2
    var quadSize: Double = 0.055
    var sizeAttenuation: Double = 0.85
    var softness: Double = 0.55
    var blend: Int = BlendKind.additive.rawValue
    var colorMode: Int = ColorModeKind.radius.rawValue
    var palette: [RGBAColor] = RenderParams.defaultPalette
    var brightness: Double = 1.15
    var exposure: Double = 1.3
    var saturation: Double = 1.15
    var persistence: Double = 0.82
    var background: RGBAColor = RGBAColor(0.008, 0.010, 0.020)

    static let defaultPalette: [RGBAColor] = [
        RGBAColor(1.00, 0.96, 0.86),
        RGBAColor(1.00, 0.72, 0.38),
        RGBAColor(0.98, 0.36, 0.52),
        RGBAColor(0.46, 0.32, 1.00)
    ]

    func paddedPalette() -> [RGBAColor] {
        var out = Array(palette.prefix(4))
        while out.count < 4 { out.append(RGBAColor.white) }
        return out
    }
}

struct CameraParams: Codable, Hashable {
    var distance: Double = 30
    var fov: Double = 55
    var yaw: Double = 0.55
    var pitch: Double = 0.55
    var autoOrbit: Double = 0.05
}

struct SimParams: Codable, Hashable {
    var physics = PhysicsParams()
    var forces = ForceParams()
    var spawn = SpawnParams()
    var render = RenderParams()
    var camera = CameraParams()

    func normalized() -> SimParams {
        var copy = self
        copy.forces.attractors = copy.forces.attractors.paddedAttractors()
        copy.render.palette = copy.render.palette.paddedPalette()
        copy.physics.substeps = min(max(copy.physics.substeps, 1), 4)
        copy.forces.curlOctaves = min(max(copy.forces.curlOctaves, 1), 3)
        copy.spawn.shape = min(max(copy.spawn.shape, 0), 5)
        copy.physics.boundary = min(max(copy.physics.boundary, 0), 3)
        copy.render.mode = min(max(copy.render.mode, 0), 1)
        copy.render.colorMode = min(max(copy.render.colorMode, 0), 3)
        copy.render.blend = min(max(copy.render.blend, 0), 1)
        return copy
    }

    var attractorSlots: [AttractorParams] { forces.paddedAttractors() }

    var paletteSlots: [RGBAColor] { render.paddedPalette() }
}
