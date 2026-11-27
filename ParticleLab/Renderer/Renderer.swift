import Foundation
import Metal
import MetalKit
import QuartzCore
import simd

final class Renderer: NSObject, MTKViewDelegate {

    // MARK: - Metal objects

    let device: MTLDevice
    private let commandQueue: MTLCommandQueue

    private let simulatePipeline: MTLComputePipelineState
    private let resetPipeline: MTLComputePipelineState
    private let pointAdditivePipeline: MTLRenderPipelineState
    private let pointAlphaPipeline: MTLRenderPipelineState
    private let quadAdditivePipeline: MTLRenderPipelineState
    private let quadAlphaPipeline: MTLRenderPipelineState
    private let fadePipeline: MTLRenderPipelineState
    private let postPipeline: MTLRenderPipelineState

    // MARK: - Buffers

    private var positionBuffer: MTLBuffer
    private var velocityBuffer: MTLBuffer
    private let attractorBuffer: MTLBuffer
    private var capacity: Int
    private var initializedCount = 0
    private var lastResetToken = -1

    // MARK: - Targets

    private var accumulationTexture: MTLTexture?
    private var accumulationWidth = 0
    private var accumulationHeight = 0
    private var needsClear = true

    // MARK: - State

    private let store: SimulationStore
    private var lastFrameTime: CFTimeInterval = 0
    private var simulationTime: Float = 0
    private var orbit: Float = 0

    private let stageLock = NSLock()
    private var stageSimMs = 0.0
    private var stageRenderMs = 0.0
    private var stagePostMs = 0.0
    private var retiredBuffers: [MTLBuffer] = []

    private static let pipelineFormat: MTLPixelFormat = .rgba16Float
    static let drawableFormat: MTLPixelFormat = .bgra8Unorm_srgb
    private static let maxParticles = 8_388_608

    // MARK: - Init

    init?(store: SimulationStore) {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        guard let queue = device.makeCommandQueue() else { return nil }
        guard let library = device.makeDefaultLibrary() else { return nil }

        guard let simulateFunction = library.makeFunction(name: "simulateParticles"),
              let resetFunction = library.makeFunction(name: "resetParticles"),
              let pointVertexFunction = library.makeFunction(name: "particlePointVertex"),
              let pointFragmentFunction = library.makeFunction(name: "particlePointFragment"),
              let quadVertexFunction = library.makeFunction(name: "particleQuadVertex"),
              let quadFragmentFunction = library.makeFunction(name: "particleQuadFragment"),
              let fullscreenVertexFunction = library.makeFunction(name: "fullscreenVertex"),
              let fadeFragmentFunction = library.makeFunction(name: "fadeFragment"),
              let postFragmentFunction = library.makeFunction(name: "postFragment")
        else { return nil }

        let initialCapacity = 262_144
        guard let positions = device.makeBuffer(length: initialCapacity * 16, options: .storageModeShared),
              let velocities = device.makeBuffer(length: initialCapacity * 16, options: .storageModeShared),
              let attractors = device.makeBuffer(length: 8 * MemoryLayout<Attractor>.stride, options: .storageModeShared)
        else { return nil }

        let format = Renderer.pipelineFormat

        func buildRenderPipeline(vertex: MTLFunction,
                                 fragment: MTLFunction,
                                 source: MTLBlendFactor,
                                 destination: MTLBlendFactor,
                                 blending: Bool,
                                 target: MTLPixelFormat) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertex
            descriptor.fragmentFunction = fragment
            descriptor.colorAttachments[0].pixelFormat = target
            if blending {
                let attachment = descriptor.colorAttachments[0]!
                attachment.isBlendingEnabled = true
                attachment.rgbBlendOperation = .add
                attachment.alphaBlendOperation = .add
                attachment.sourceRGBBlendFactor = source
                attachment.sourceAlphaBlendFactor = source
                attachment.destinationRGBBlendFactor = destination
                attachment.destinationAlphaBlendFactor = destination
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }

        let simPipeline: MTLComputePipelineState
        let resetPipelineLocal: MTLComputePipelineState
        let pointAdd: MTLRenderPipelineState
        let pointAlpha: MTLRenderPipelineState
        let quadAdd: MTLRenderPipelineState
        let quadAlpha: MTLRenderPipelineState
        let fade: MTLRenderPipelineState
        let post: MTLRenderPipelineState

        do {
            simPipeline = try device.makeComputePipelineState(function: simulateFunction)
            resetPipelineLocal = try device.makeComputePipelineState(function: resetFunction)
            pointAdd = try buildRenderPipeline(vertex: pointVertexFunction,
                                               fragment: pointFragmentFunction,
                                               source: .one,
                                               destination: .one,
                                               blending: true,
                                               target: format)
            pointAlpha = try buildRenderPipeline(vertex: pointVertexFunction,
                                                 fragment: pointFragmentFunction,
                                                 source: .one,
                                                 destination: .oneMinusSourceAlpha,
                                                 blending: true,
                                                 target: format)
            quadAdd = try buildRenderPipeline(vertex: quadVertexFunction,
                                              fragment: quadFragmentFunction,
                                              source: .one,
                                              destination: .one,
                                              blending: true,
                                              target: format)
            quadAlpha = try buildRenderPipeline(vertex: quadVertexFunction,
                                                fragment: quadFragmentFunction,
                                                source: .one,
                                                destination: .oneMinusSourceAlpha,
                                                blending: true,
                                                target: format)
            fade = try buildRenderPipeline(vertex: fullscreenVertexFunction,
                                           fragment: fadeFragmentFunction,
                                           source: .one,
                                           destination: .oneMinusSourceAlpha,
                                           blending: true,
                                           target: format)
            post = try buildRenderPipeline(vertex: fullscreenVertexFunction,
                                           fragment: postFragmentFunction,
                                           source: .one,
                                           destination: .zero,
                                           blending: false,
                                           target: Renderer.drawableFormat)
        } catch {
            return nil
        }

        self.device = device
        self.commandQueue = queue
        self.store = store
        self.positionBuffer = positions
        self.velocityBuffer = velocities
        self.attractorBuffer = attractors
        self.capacity = initialCapacity
        self.simulatePipeline = simPipeline
        self.resetPipeline = resetPipelineLocal
        self.pointAdditivePipeline = pointAdd
        self.pointAlphaPipeline = pointAlpha
        self.quadAdditivePipeline = quadAdd
        self.quadAlphaPipeline = quadAlpha
        self.fadePipeline = fade
        self.postPipeline = post

        super.init()
    }

    // MARK: - Capacities

    var allocatedMegabytes: Double {
        let particleBytes = Double(capacity) * 32.0
        let targetBytes = Double(accumulationWidth) * Double(accumulationHeight) * 8.0
        return (particleBytes + targetBytes) / 1_048_576.0
    }

    private func ensureCapacity(_ needed: Int) {
        guard needed > capacity else { return }
        var newCapacity = max(capacity, 262_144)
        while newCapacity < needed { newCapacity *= 2 }
        newCapacity = min(newCapacity, Renderer.maxParticles)

        guard let positions = device.makeBuffer(length: newCapacity * 16, options: .storageModeShared),
              let velocities = device.makeBuffer(length: newCapacity * 16, options: .storageModeShared)
        else { return }

        retiredBuffers.append(positionBuffer)
        retiredBuffers.append(velocityBuffer)
        positionBuffer = positions
        velocityBuffer = velocities
        capacity = newCapacity
        initializedCount = 0
    }

    private func ensureAccumulation(width: Int, height: Int) {
        guard width > 0, height > 0 else { return }
        if accumulationTexture != nil, width == accumulationWidth, height == accumulationHeight {
            return
        }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Renderer.pipelineFormat,
                                                                  width: width,
                                                                  height: height,
                                                                  mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private

        accumulationTexture = device.makeTexture(descriptor: descriptor)
        accumulationWidth = width
        accumulationHeight = height
        needsClear = true
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
    }

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let drawablePass = view.currentRenderPassDescriptor
        else { return }

        let now = CACurrentMediaTime()
        let rawWall = lastFrameTime == 0
            ? 1.0 / Double(max(store.targetFPS, 60))
            : now - lastFrameTime
        lastFrameTime = now
        let wall = min(max(rawWall, 1.0 / 480.0), 0.25)

        if view.preferredFramesPerSecond != store.targetFPS {
            view.preferredFramesPerSecond = store.targetFPS
        }

        let cpuStart = CACurrentMediaTime()
        let params = store.params.normalized()
        let paused = store.isPaused

        if !paused {
            simulationTime += Float(wall) * Float(params.physics.timeScale)
            orbit += Float(params.camera.autoOrbit) * Float(wall)
            orbit = orbit.truncatingRemainder(dividingBy: 2 * .pi)
        }

        // ---- particle storage ----
        let wanted = min(max(store.activeCount, 1), Renderer.maxParticles)
        ensureCapacity(wanted)
        let count = min(wanted, capacity)

        var resetRange: Range<Int>?
        if store.resetToken != lastResetToken || initializedCount == 0 {
            lastResetToken = store.resetToken
            resetRange = 0..<count
            needsClear = true
        } else if count > initializedCount {
            resetRange = initializedCount..<count
        }
        if let range = resetRange {
            initializedCount = range.upperBound
        }

        // ---- camera ----
        let size = view.drawableSize
        let aspect = Float(max(size.width, 1) / max(size.height, 1))
        let pitch = Float(params.camera.pitch)
        let yaw = Float(params.camera.yaw) + orbit
        let distance = Float(max(params.camera.distance, 2))
        let center = SIMD3<Float>(0, 0, 0)
        let eye = center + distance * SIMD3<Float>(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
        let viewMatrix = Renderer.lookAt(eye: eye, target: center, up: SIMD3<Float>(0, 1, 0))
        let projection = Renderer.perspective(fovY: Float(params.camera.fov) * .pi / 180,
                                              aspect: aspect,
                                              near: 0.05,
                                              far: 900)
        let viewProjection = projection * viewMatrix

        // ---- simulation uniforms ----
        let substeps = min(max(params.physics.substeps, 1), 4)
        let steps = paused ? 0 : substeps
        let dt = Float(wall) * Float(params.physics.timeScale) / Float(substeps)

        var sim = SimUniforms()
        sim.timing = SIMD4<Float>(dt, simulationTime, Float(params.physics.damping), Float(params.physics.maxSpeed))
        sim.gravity = Renderer.vec4(params.forces.gravity.simd, Float(params.physics.drag))
        sim.wind = Renderer.vec4(params.forces.wind.simd, Float(params.forces.turbulence))
        sim.curl = SIMD4<Float>(Float(params.forces.curlScale),
                                Float(params.forces.curlStrength),
                                Float(params.forces.curlSpeed),
                                Float(params.forces.curlOctaves))
        sim.world = SIMD4<Float>(0, 0, 0, Float(params.physics.worldRadius))
        sim.spawn = Renderer.vec4(params.spawn.origin.simd, Float(params.spawn.radius))
        sim.spawnVel = SIMD4<Float>(Float(params.spawn.speed),
                                     Float(params.spawn.jitter),
                                     Float(params.spawn.thickness),
                                     Float(params.spawn.respawn))
        sim.spawnExtra = SIMD4<Float>(Float(params.spawn.orbital), 0, 0, 0)
        sim.misc = SIMD4<Float>(Float(params.forces.swirl),
                                Float(params.forces.attractorStrength),
                                Float(params.forces.softening),
                                Float(params.physics.bounceLoss))

        if store.touchActive {
            let point = Renderer.worldPoint(normalized: store.touchPoint,
                                            viewProjection: viewProjection,
                                            center: center)
            sim.touch = SIMD4<Float>(point.x, point.y, point.z, Float(store.touchStrength))
        } else {
            sim.touch = SIMD4<Float>(0, 0, 0, 0)
        }

        // ---- attractors ----
        // Enabled attractors are compacted to the front so the kernel loop is dense.
        let attractorSlots = params.forces.paddedAttractors()
        let attractorPointer = attractorBuffer.contents().bindMemory(to: Attractor.self, capacity: 8)
        var activeAttractors: Int32 = 0
        for slot in attractorSlots where slot.enabled {
            let index = Int(activeAttractors)
            guard index < 8 else { break }
            attractorPointer[index].position = SIMD4<Float>(Float(slot.position.x),
                                                            Float(slot.position.y),
                                                            Float(slot.position.z),
                                                            Float(slot.mass))
            attractorPointer[index].params = SIMD4<Float>(Float(slot.radius),
                                                          Float(slot.swirl),
                                                          1,
                                                          Float(slot.polarity))
            activeAttractors += 1
        }
        sim.modes = SIMD4<Int32>(Int32(params.physics.boundary),
                                 Int32(params.spawn.shape),
                                 activeAttractors,
                                 0)

        // ---- render uniforms ----
        let palette = params.render.paddedPalette()
        var render = RenderUniforms()
        render.viewProjection = viewProjection
        render.cameraPos = SIMD4<Float>(eye.x, eye.y, eye.z, Float(params.physics.worldRadius))
        let right = SIMD3<Float>(viewMatrix.columns.0.x, viewMatrix.columns.1.x, viewMatrix.columns.2.x)
        let up = SIMD3<Float>(viewMatrix.columns.0.y, viewMatrix.columns.1.y, viewMatrix.columns.2.y)
        render.cameraRight = SIMD4<Float>(right.x, right.y, right.z, Float(params.render.pointSize))
        render.cameraUp = SIMD4<Float>(up.x, up.y, up.z, Float(params.render.softness))
        render.worldCenter = SIMD4<Float>(0, 0, 0, Float(max(params.physics.maxSpeed, 0.001)))
        render.colorA = palette[0].simd
        render.colorB = palette[1].simd
        render.colorC = palette[2].simd
        render.colorD = palette[3].simd
        render.renderParams = SIMD4<Float>(Float(params.render.brightness),
                                           Float(params.render.sizeAttenuation),
                                           Float(params.render.saturation),
                                           simulationTime)
        render.quad = SIMD4<Float>(Float(params.render.quadSize), 0, 0, 0)
        render.modes = SIMD4<Int32>(Int32(params.render.colorMode),
                                    params.render.mode == ParticleRenderMode.quads.rawValue ? 1 : 0,
                                    0,
                                    0)

        // ---- post uniforms ----
        let persistence = Float(min(max(params.render.persistence, 0.0), 0.999))
        let faded = pow(persistence, Float(wall) * 60.0)
        let background = params.render.background.simd
        var post = PostUniforms()
        post.params = SIMD4<Float>(1.0 - faded, Float(params.render.exposure), 0, 0)
        post.background = SIMD4<Float>(pow(max(background.x, 0), 2.2),
                                       pow(max(background.y, 0), 2.2),
                                       pow(max(background.z, 0), 2.2),
                                       1)

        // ---- encode simulation ----
        let resetIsEmpty = (resetRange?.isEmpty ?? true)
        let needsSimCommand = steps > 0 || !resetIsEmpty

        if needsSimCommand, let commandBuffer = commandQueue.makeCommandBuffer() {
            commandBuffer.label = "sim"
            if let encoder = commandBuffer.makeComputeCommandEncoder() {
                encoder.label = "sim"

                if let range = resetRange, !range.isEmpty {
                    var base = UInt32(range.lowerBound)
                    encoder.setComputePipelineState(resetPipeline)
                    encoder.setBuffer(positionBuffer, offset: 0, index: 0)
                    encoder.setBuffer(velocityBuffer, offset: 0, index: 1)
                    encoder.setBytes(&sim, length: MemoryLayout<SimUniforms>.stride, index: 2)
                    encoder.setBytes(&base, length: MemoryLayout<UInt32>.stride, index: 3)
                    encoder.dispatchThreads(MTLSize(width: range.count, height: 1, depth: 1),
                                            threadsPerThreadgroup: Renderer.threadgroup(
                                                for: resetPipeline,
                                                width: range.count))
                }

                if steps > 0 {
                    encoder.setComputePipelineState(simulatePipeline)
                    encoder.setBuffer(positionBuffer, offset: 0, index: 0)
                    encoder.setBuffer(velocityBuffer, offset: 0, index: 1)
                    encoder.setBuffer(attractorBuffer, offset: 0, index: 3)

                    for step in 0..<steps {
                        var local = sim
                        local.timing.y = simulationTime - dt * Float(steps - 1 - step)
                        local.modes.w = Int32(step)
                        encoder.setBytes(&local, length: MemoryLayout<SimUniforms>.stride, index: 2)
                        encoder.dispatchThreads(MTLSize(width: count, height: 1, depth: 1),
                                                threadsPerThreadgroup: Renderer.threadgroup(for: simulatePipeline,
                                                                                           width: count))
                    }
                }

                encoder.endEncoding()
            }

            commandBuffer.addCompletedHandler { [weak self] buffer in
                guard let self else { return }
                let ms = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
                self.stageLock.lock()
                self.stageSimMs = ms
                self.stageLock.unlock()
            }
            commandBuffer.commit()
        }

        // ---- encode accumulation + composite ----
        let scale = min(max(store.renderScale, 0.25), 1.0)
        let targetWidth = max(Int(Double(size.width) * scale), 32)
        let targetHeight = max(Int(Double(size.height) * scale), 32)
        ensureAccumulation(width: targetWidth, height: targetHeight)

        guard let accumulation = accumulationTexture else {
            drawable.present()
            return
        }

        let renderPass = MTLRenderPassDescriptor()
        renderPass.colorAttachments[0].texture = accumulation
        renderPass.colorAttachments[0].loadAction = needsClear ? .clear : .load
        renderPass.colorAttachments[0].storeAction = .store
        renderPass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        needsClear = false

        if let renderBuffer = commandQueue.makeCommandBuffer() {
            renderBuffer.label = "accumulate"
            if let encoder = renderBuffer.makeRenderCommandEncoder(descriptor: renderPass) {
                encoder.label = "accumulate"

                if post.params.x > 0.0005 {
                    encoder.setRenderPipelineState(fadePipeline)
                    encoder.setFragmentBytes(&post, length: MemoryLayout<PostUniforms>.stride, index: 0)
                    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                }

                if count > 0 {
                    let quads = params.render.mode == ParticleRenderMode.quads.rawValue
                    let additive = params.render.blend == BlendKind.additive.rawValue
                    encoder.setRenderPipelineState(quads
                                                   ? (additive ? quadAdditivePipeline : quadAlphaPipeline)
                                                   : (additive ? pointAdditivePipeline : pointAlphaPipeline))
                    encoder.setVertexBuffer(positionBuffer, offset: 0, index: 0)
                    encoder.setVertexBuffer(velocityBuffer, offset: 0, index: 1)
                    encoder.setVertexBytes(&render, length: MemoryLayout<RenderUniforms>.stride, index: 2)

                    if quads {
                        encoder.drawPrimitives(type: .triangle,
                                               vertexStart: 0,
                                               vertexCount: 6,
                                               instanceCount: count)
                    } else {
                        encoder.drawPrimitives(type: .point,
                                               vertexStart: 0,
                                               vertexCount: count)
                    }
                }

                encoder.endEncoding()
            }

            renderBuffer.addCompletedHandler { [weak self] buffer in
                guard let self else { return }
                let ms = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
                self.stageLock.lock()
                self.stageRenderMs = ms
                self.stageLock.unlock()
            }
            renderBuffer.commit()
        }

        if let compositeBuffer = commandQueue.makeCommandBuffer() {
            compositeBuffer.label = "composite"
            if let encoder = compositeBuffer.makeRenderCommandEncoder(descriptor: drawablePass) {
                encoder.label = "composite"
                encoder.setRenderPipelineState(postPipeline)
                encoder.setFragmentTexture(accumulation, index: 0)
                encoder.setFragmentBytes(&post, length: MemoryLayout<PostUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                encoder.endEncoding()
            }

            compositeBuffer.present(drawable)
            compositeBuffer.addCompletedHandler { [weak self] buffer in
                guard let self else { return }
                let ms = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
                self.stageLock.lock()
                self.stagePostMs = ms
                self.stageLock.unlock()
                DispatchQueue.main.async {
                    self.retiredBuffers.removeAll(keepingCapacity: true)
                }
            }
            compositeBuffer.commit()
        }

        let cpuMs = (CACurrentMediaTime() - cpuStart) * 1000

        stageLock.lock()
        let simMs = stageSimMs
        let renderMs = stageRenderMs
        let postMs = stagePostMs
        stageLock.unlock()

        var stats = FrameStats()
        stats.wallMs = wall * 1000
        stats.cpuMs = cpuMs
        stats.simMs = simMs
        stats.renderMs = renderMs
        stats.postMs = postMs
        stats.gpuMs = simMs + renderMs + postMs
        stats.particles = count
        stats.steps = steps
        stats.allocatedMB = allocatedMegabytes
        store.ingest(stats)
    }

    // MARK: - Helpers

    private static func vec4(_ v: SIMD3<Float>, _ w: Float) -> SIMD4<Float> {
        SIMD4<Float>(v.x, v.y, v.z, w)
    }

    private static func threadgroup(for pipeline: MTLComputePipelineState, width: Int) -> MTLSize {
        let available = max(1, min(pipeline.maxTotalThreadsPerThreadgroup, 256))
        let chosen = max(1, min(available, width))
        return MTLSize(width: chosen, height: 1, depth: 1)
    }

    private static func lookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let zAxis = simd_normalize(eye - target)
        let xAxis = simd_normalize(simd_cross(up, zAxis))
        let yAxis = simd_cross(zAxis, xAxis)

        var matrix = simd_float4x4()
        matrix.columns.0 = SIMD4<Float>(xAxis.x, yAxis.x, zAxis.x, 0)
        matrix.columns.1 = SIMD4<Float>(xAxis.y, yAxis.y, zAxis.y, 0)
        matrix.columns.2 = SIMD4<Float>(xAxis.z, yAxis.z, zAxis.z, 0)
        matrix.columns.3 = SIMD4<Float>(-simd_dot(xAxis, eye),
                                        -simd_dot(yAxis, eye),
                                        -simd_dot(zAxis, eye),
                                        1)
        return matrix
    }

    private static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let yScale = 1 / tan(fovY * 0.5)
        let xScale = yScale / max(aspect, 0.0001)
        let zScale = far / (near - far)

        var matrix = simd_float4x4()
        matrix.columns.0 = SIMD4<Float>(xScale, 0, 0, 0)
        matrix.columns.1 = SIMD4<Float>(0, yScale, 0, 0)
        matrix.columns.2 = SIMD4<Float>(0, 0, zScale, -1)
        matrix.columns.3 = SIMD4<Float>(0, 0, zScale * near, 0)
        return matrix
    }

    private static func worldPoint(normalized: SIMD2<Float>,
                                   viewProjection: simd_float4x4,
                                   center: SIMD3<Float>) -> SIMD3<Float> {
        let inverse = viewProjection.inverse
        let centerClip = viewProjection * SIMD4<Float>(center.x, center.y, center.z, 1)
        let depth = centerClip.w != 0 ? centerClip.z / centerClip.w : 0.5

        let ndcX = normalized.x * 2 - 1
        let ndcY = 1 - normalized.y * 2
        var point = inverse * SIMD4<Float>(ndcX, ndcY, depth, 1)
        let w = abs(point.w) < 0.00001 ? 1 : point.w
        point /= w
        return SIMD3<Float>(point.x, point.y, point.z)
    }
}
