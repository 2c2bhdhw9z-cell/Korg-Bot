import Foundation

struct Preset: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var tagline: String
    var count: Int
    var params: SimParams
}

enum Presets {

    static func blank() -> SimParams {
        var p = SimParams()
        p.forces.attractors = AttractorParams.defaults
        p.forces.attractors[0].enabled = false
        p.render.palette = RenderParams.defaultPalette
        return p.normalized()
    }

    // MARK: - Factory presets

    static let galaxy: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.wrap.rawValue
        p.physics.worldRadius = 24
        p.physics.drag = 0.05
        p.physics.maxSpeed = 45
        p.physics.damping = 0.9995

        p.spawn.shape = SpawnShapeKind.disc.rawValue
        p.spawn.radius = 12
        p.spawn.thickness = 0.07
        p.spawn.speed = 2.75
        p.spawn.orbital = 1
        p.spawn.jitter = 0.05

        p.forces.attractors[0].enabled = true
        p.forces.attractors[0].mass = 40
        p.forces.attractors[0].radius = 0
        p.forces.attractors[0].swirl = 0.5
        p.forces.softening = 0.9

        p.render.colorMode = ColorModeKind.radius.rawValue
        p.render.palette = [
            RGBAColor(1.00, 0.97, 0.88),
            RGBAColor(1.00, 0.70, 0.36),
            RGBAColor(0.95, 0.33, 0.55),
            RGBAColor(0.42, 0.30, 1.00)
        ]
        p.render.pointSize = 2.2
        p.render.persistence = 0.86
        p.render.brightness = 1.2
        p.render.exposure = 1.35

        p.camera.distance = 34
        p.camera.pitch = 0.5
        p.camera.autoOrbit = 0.06

        return Preset(id: "galaxy",
                      name: "Galaxy",
                      tagline: "Orbital disc around a heavy core",
                      count: 1_500_000,
                      params: p.normalized())
    }()

    static let nebula: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.clamp.rawValue
        p.physics.worldRadius = 20
        p.physics.drag = 0.35
        p.physics.damping = 0.995
        p.physics.maxSpeed = 7

        p.spawn.shape = SpawnShapeKind.sphere.rawValue
        p.spawn.radius = 14
        p.spawn.thickness = 1
        p.spawn.speed = 0.5
        p.spawn.orbital = 0.2
        p.spawn.jitter = 1

        p.forces.attractors[0].enabled = false
        p.forces.curlScale = 0.15
        p.forces.curlStrength = 2.4
        p.forces.curlSpeed = 0.1
        p.forces.curlOctaves = 3
        p.forces.turbulence = 0.15

        p.render.colorMode = ColorModeKind.speed.rawValue
        p.render.palette = [
            RGBAColor(0.10, 0.85, 1.00),
            RGBAColor(0.35, 0.55, 1.00),
            RGBAColor(0.85, 0.35, 1.00),
            RGBAColor(1.00, 0.85, 0.55)
        ]
        p.render.pointSize = 2.4
        p.render.persistence = 0.90
        p.render.brightness = 1.1
        p.render.softness = 0.8

        p.camera.distance = 30
        p.camera.autoOrbit = 0.1

        return Preset(id: "nebula",
                      name: "Nebula",
                      tagline: "Curl noise turbulence, no gravity",
                      count: 2_000_000,
                      params: p.normalized())
    }()

    static let blackHole: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.kill.rawValue
        p.physics.worldRadius = 30
        p.physics.drag = 0.02
        p.physics.damping = 0.9998
        p.physics.maxSpeed = 70
        p.physics.substeps = 2

        p.spawn.shape = SpawnShapeKind.disc.rawValue
        p.spawn.radius = 7
        p.spawn.thickness = 0.04
        p.spawn.speed = 4.4
        p.spawn.orbital = 1
        p.spawn.jitter = 0.02

        p.forces.attractors[0].enabled = true
        p.forces.attractors[0].mass = 130
        p.forces.attractors[0].radius = 0
        p.forces.attractors[0].swirl = 1.1
        p.forces.softening = 1.4

        p.render.colorMode = ColorModeKind.speed.rawValue
        p.render.palette = [
            RGBAColor(1.00, 0.98, 0.92),
            RGBAColor(1.00, 0.62, 0.20),
            RGBAColor(0.95, 0.20, 0.28),
            RGBAColor(0.30, 0.10, 0.55)
        ]
        p.render.pointSize = 2.0
        p.render.persistence = 0.80
        p.render.exposure = 1.5

        p.camera.distance = 28
        p.camera.pitch = 0.16
        p.camera.autoOrbit = 0.04

        return Preset(id: "blackhole",
                      name: "Event Horizon",
                      tagline: "Steep gravity well, recycled matter",
                      count: 1_200_000,
                      params: p.normalized())
    }()

    static let supernova: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.bounce.rawValue
        p.physics.worldRadius = 28
        p.physics.bounceLoss = 0.2
        p.physics.drag = 0.3
        p.physics.damping = 0.996
        p.physics.maxSpeed = 34

        p.spawn.shape = SpawnShapeKind.point.rawValue
        p.spawn.radius = 0.5
        p.spawn.speed = 15
        p.spawn.orbital = 0
        p.spawn.jitter = 1

        p.forces.attractors[0].enabled = false

        p.render.colorMode = ColorModeKind.speed.rawValue
        p.render.palette = [
            RGBAColor(1.00, 1.00, 1.00),
            RGBAColor(1.00, 0.88, 0.45),
            RGBAColor(1.00, 0.40, 0.75),
            RGBAColor(0.40, 0.15, 0.90)
        ]
        p.render.pointSize = 2.3
        p.render.persistence = 0.88
        p.render.exposure = 1.4

        p.camera.distance = 32
        p.camera.pitch = 0.35
        p.camera.autoOrbit = 0.08

        return Preset(id: "supernova",
                      name: "Supernova",
                      tagline: "Radial blast, bouncing shockwave",
                      count: 1_000_000,
                      params: p.normalized())
    }()

    static let fountain: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.clamp.rawValue
        p.physics.worldRadius = 26
        p.physics.drag = 0.25
        p.physics.damping = 1.0
        p.physics.maxSpeed = 40

        p.spawn.shape = SpawnShapeKind.point.rawValue
        p.spawn.origin = Vec3(0, -12, 0)
        p.spawn.radius = 1.2
        p.spawn.speed = 15
        p.spawn.orbital = 0
        p.spawn.jitter = 0.18
        p.spawn.respawn = 0.75

        p.forces.gravity = Vec3(0, -9.8, 0)
        p.forces.attractors[0].enabled = false

        p.render.colorMode = ColorModeKind.speed.rawValue
        p.render.palette = [
            RGBAColor(0.85, 0.95, 1.00),
            RGBAColor(0.35, 0.75, 1.00),
            RGBAColor(0.20, 0.40, 1.00),
            RGBAColor(0.55, 0.30, 1.00)
        ]
        p.render.pointSize = 2.2
        p.render.persistence = 0.72

        p.camera.distance = 34
        p.camera.pitch = 0.1
        p.camera.autoOrbit = 0.03

        return Preset(id: "fountain",
                      name: "Fountain",
                      tagline: "Gravity plus continuous respawn",
                      count: 800_000,
                      params: p.normalized())
    }()

    static let vortex: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.wrap.rawValue
        p.physics.worldRadius = 18
        p.physics.drag = 0.55
        p.physics.damping = 0.997
        p.physics.maxSpeed = 30

        p.spawn.shape = SpawnShapeKind.ring.rawValue
        p.spawn.radius = 10
        p.spawn.thickness = 0.45
        p.spawn.speed = 1.0
        p.spawn.orbital = 0.9
        p.spawn.jitter = 0.2

        p.forces.attractors[0].enabled = false
        p.forces.swirl = 7
        p.forces.turbulence = 0.4

        p.render.colorMode = ColorModeKind.speed.rawValue
        p.render.palette = [
            RGBAColor(0.70, 1.00, 0.95),
            RGBAColor(0.20, 0.90, 0.95),
            RGBAColor(0.15, 0.45, 1.00),
            RGBAColor(0.35, 0.15, 0.90)
        ]
        p.render.pointSize = 2.1
        p.render.persistence = 0.84

        p.camera.distance = 30
        p.camera.pitch = 0.7
        p.camera.autoOrbit = 0.12

        return Preset(id: "vortex",
                      name: "Vortex",
                      tagline: "Tangential force only, wrapping world",
                      count: 1_200_000,
                      params: p.normalized())
    }()

    static let rain: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.wrap.rawValue
        p.physics.worldRadius = 24
        p.physics.drag = 0.02
        p.physics.damping = 1.0
        p.physics.maxSpeed = 44

        p.spawn.shape = SpawnShapeKind.box.rawValue
        p.spawn.radius = 18
        p.spawn.speed = 0
        p.spawn.orbital = 0
        p.spawn.jitter = 0

        p.forces.gravity = Vec3(0, -16, 0)
        p.forces.attractors[0].enabled = false

        p.render.colorMode = ColorModeKind.speed.rawValue
        p.render.palette = [
            RGBAColor(0.60, 0.75, 1.00),
            RGBAColor(0.35, 0.55, 0.95),
            RGBAColor(0.70, 0.85, 1.00),
            RGBAColor(0.20, 0.30, 0.65)
        ]
        p.render.pointSize = 1.7
        p.render.persistence = 0.55

        p.camera.distance = 36
        p.camera.pitch = 0.18
        p.camera.autoOrbit = 0.04

        return Preset(id: "rain",
                      name: "Downpour",
                      tagline: "Straight fall, wraparound volume",
                      count: 900_000,
                      params: p.normalized())
    }()

    static let fireflies: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.bounce.rawValue
        p.physics.worldRadius = 15
        p.physics.drag = 0.9
        p.physics.damping = 0.999
        p.physics.maxSpeed = 2.4

        p.spawn.shape = SpawnShapeKind.sphere.rawValue
        p.spawn.radius = 14
        p.spawn.thickness = 1
        p.spawn.speed = 0.25
        p.spawn.orbital = 0.3
        p.spawn.jitter = 1

        p.forces.attractors[0].enabled = false
        p.forces.turbulence = 0.4

        p.render.mode = ParticleRenderMode.quads.rawValue
        p.render.quadSize = 0.09
        p.render.softness = 0.95
        p.render.sizeAttenuation = 0.6
        p.render.colorMode = ColorModeKind.fixed.rawValue
        p.render.palette = [
            RGBAColor(1.00, 0.92, 0.55),
            RGBAColor(1.00, 0.80, 0.35),
            RGBAColor(0.95, 1.00, 0.65),
            RGBAColor(0.55, 1.00, 0.80)
        ]
        p.render.brightness = 2.4
        p.render.persistence = 0.94
        p.render.exposure = 1.2

        p.camera.distance = 26
        p.camera.pitch = 0.25
        p.camera.autoOrbit = 0.02

        return Preset(id: "fireflies",
                      name: "Fireflies",
                      tagline: "Soft sprites, long light trails",
                      count: 300_000,
                      params: p.normalized())
    }()

    static let warp: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.clamp.rawValue
        p.physics.worldRadius = 30
        p.physics.drag = 0.2
        p.physics.damping = 0.996
        p.physics.maxSpeed = 60

        p.spawn.shape = SpawnShapeKind.line.rawValue
        p.spawn.radius = 18
        p.spawn.thickness = 0.5
        p.spawn.speed = 9
        p.spawn.orbital = 0
        p.spawn.jitter = 0.03

        p.forces.attractors[0].enabled = false
        p.forces.curlScale = 0.07
        p.forces.curlStrength = 10
        p.forces.curlSpeed = 0.55
        p.forces.curlOctaves = 3

        p.render.colorMode = ColorModeKind.speed.rawValue
        p.render.palette = [
            RGBAColor(1.00, 1.00, 1.00),
            RGBAColor(0.45, 0.95, 1.00),
            RGBAColor(0.35, 0.40, 1.00),
            RGBAColor(0.80, 0.25, 1.00)
        ]
        p.render.pointSize = 1.9
        p.render.persistence = 0.92
        p.render.brightness = 1.1

        p.camera.distance = 44
        p.camera.pitch = 0.2
        p.camera.autoOrbit = 0.02

        return Preset(id: "warp",
                      name: "Warp",
                      tagline: "Extreme curl noise streaks",
                      count: 1_500_000,
                      params: p.normalized())
    }()

    static let zen: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.bounce.rawValue
        p.physics.worldRadius = 16
        p.physics.drag = 0.45
        p.physics.damping = 0.9995
        p.physics.maxSpeed = 3

        p.spawn.shape = SpawnShapeKind.sphere.rawValue
        p.spawn.radius = 11
        p.spawn.thickness = 1
        p.spawn.speed = 0.35
        p.spawn.orbital = 0.45
        p.spawn.jitter = 1

        p.forces.attractors[0].enabled = true
        p.forces.attractors[0].mass = 3
        p.forces.attractors[0].radius = 0
        p.forces.curlScale = 0.3
        p.forces.curlStrength = 0.6
        p.forces.curlSpeed = 0.06
        p.forces.softening = 2.0

        p.render.mode = ParticleRenderMode.quads.rawValue
        p.render.quadSize = 0.075
        p.render.softness = 0.95
        p.render.colorMode = ColorModeKind.radius.rawValue
        p.render.palette = [
            RGBAColor(1.00, 0.98, 0.94),
            RGBAColor(0.92, 0.86, 0.75),
            RGBAColor(0.70, 0.78, 0.80),
            RGBAColor(0.35, 0.45, 0.55)
        ]
        p.render.persistence = 0.95
        p.render.brightness = 1.1
        p.render.exposure = 1.1

        p.camera.distance = 28
        p.camera.pitch = 0.3
        p.camera.autoOrbit = 0.015

        return Preset(id: "zen",
                      name: "Zen",
                      tagline: "Slow drift, soft monochrome bloom",
                      count: 400_000,
                      params: p.normalized())
    }()

    static let shatter: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.bounce.rawValue
        p.physics.worldRadius = 22
        p.physics.bounceLoss = 0.92
        p.physics.drag = 0.06
        p.physics.damping = 0.9985
        p.physics.maxSpeed = 26

        p.spawn.shape = SpawnShapeKind.box.rawValue
        p.spawn.radius = 9
        p.spawn.speed = 8
        p.spawn.orbital = 0
        p.spawn.jitter = 0.55

        p.forces.attractors[0].enabled = false

        p.render.colorMode = ColorModeKind.direction.rawValue
        p.render.palette = [
            RGBAColor(1.00, 0.92, 0.75),
            RGBAColor(1.00, 0.55, 0.30),
            RGBAColor(0.85, 0.18, 0.30),
            RGBAColor(0.35, 0.08, 0.28)
        ]
        p.render.pointSize = 2.2
        p.render.persistence = 0.83

        p.camera.distance = 30
        p.camera.pitch = 0.4
        p.camera.autoOrbit = 0.09

        return Preset(id: "shatter",
                      name: "Shatter",
                      tagline: "Explosive cube, near elastic walls",
                      count: 1_000_000,
                      params: p.normalized())
    }()

    static let inferno: Preset = {
        var p = SimParams()
        p.physics.boundary = BoundaryKind.bounce.rawValue
        p.physics.worldRadius = 18
        p.physics.drag = 0.85
        p.physics.damping = 0.998
        p.physics.maxSpeed = 8

        p.spawn.shape = SpawnShapeKind.sphere.rawValue
        p.spawn.radius = 6
        p.spawn.thickness = 1
        p.spawn.speed = 1.6
        p.spawn.orbital = 0.2
        p.spawn.jitter = 1

        p.forces.attractors[0].enabled = false
        p.forces.gravity = Vec3(0, 2.2, 0)
        p.forces.turbulence = 3.0
        p.forces.curlScale = 0.5
        p.forces.curlStrength = 1.2
        p.forces.curlSpeed = 0.4
        p.forces.curlOctaves = 2

        p.render.colorMode = ColorModeKind.direction.rawValue
        p.render.palette = [
            RGBAColor(1.00, 0.98, 0.70),
            RGBAColor(1.00, 0.72, 0.20),
            RGBAColor(1.00, 0.30, 0.10),
            RGBAColor(0.45, 0.05, 0.05)
        ]
        p.render.pointSize = 2.6
        p.render.persistence = 0.90
        p.render.brightness = 1.3
        p.render.exposure = 1.4

        p.camera.distance = 28
        p.camera.pitch = 0.2
        p.camera.autoOrbit = 0.05

        return Preset(id: "inferno",
                      name: "Inferno",
                      tagline: "Buoyant turbulence, ember palette",
                      count: 900_000,
                      params: p.normalized())
    }()

    static let all: [Preset] = [
        galaxy,
        nebula,
        blackHole,
        supernova,
        fountain,
        vortex,
        rain,
        fireflies,
        warp,
        zen,
        shatter,
        inferno
    ]

    static var first: Preset { all[0] }
}
