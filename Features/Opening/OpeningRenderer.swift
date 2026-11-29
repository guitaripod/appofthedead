import Metal
import QuartzCore

/// Mirrors `OpeningUniforms` in Opening.metal byte for byte: a float2 then six floats, 32 bytes.
nonisolated struct OpeningUniforms {
    var resolution: SIMD2<Float>
    var time: Float
    var sky: Float
    var approach: Float
    var lantern: Float
    var bloom: Float
    var embers: Float
}

/// Draws one frame of the opening: the night, the river and the lantern in one full-screen pass, then the stars and
/// the embers as soft sprites added over it. Everything comes from the frame's numbers and the time, so there are no
/// buffers or textures to upload and the first frame costs only the pipelines, which are built before it.
nonisolated final class OpeningRenderer: @unchecked Sendable {
    static let starCount = 520
    static let emberCount = 90

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let background: MTLRenderPipelineState
    private let stars: MTLRenderPipelineState
    private let embers: MTLRenderPipelineState

    enum Failure: Error {
        case noQueue, noLibrary, missingFunction(String)
    }

    init(device: MTLDevice, pixelFormat: MTLPixelFormat) throws {
        self.device = device
        guard let queue = device.makeCommandQueue() else { throw Failure.noQueue }
        self.queue = queue
        guard let library = try? device.makeDefaultLibrary(bundle: .main) else { throw Failure.noLibrary }
        func function(_ name: String) throws -> MTLFunction {
            guard let function = library.makeFunction(name: name) else { throw Failure.missingFunction(name) }
            return function
        }
        let opaque = MTLRenderPipelineDescriptor()
        opaque.vertexFunction = try function("openingBackgroundVertex")
        opaque.fragmentFunction = try function("openingBackgroundFragment")
        opaque.colorAttachments[0].pixelFormat = pixelFormat
        background = try device.makeRenderPipelineState(descriptor: opaque)
        let sprite = try function("openingSpriteFragment")
        stars = try device.makeRenderPipelineState(descriptor: Self.additive(vertex: try function("openingStarVertex"), fragment: sprite, pixelFormat: pixelFormat))
        embers = try device.makeRenderPipelineState(descriptor: Self.additive(vertex: try function("openingEmberVertex"), fragment: sprite, pixelFormat: pixelFormat))
    }

    private static func additive(vertex: MTLFunction, fragment: MTLFunction, pixelFormat: MTLPixelFormat) -> MTLRenderPipelineDescriptor {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = pixelFormat
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .add
        attachment.alphaBlendOperation = .add
        attachment.sourceRGBBlendFactor = .one
        attachment.destinationRGBBlendFactor = .one
        attachment.sourceAlphaBlendFactor = .zero
        attachment.destinationAlphaBlendFactor = .one
        return descriptor
    }

    /// Encodes `frame` into `texture` and hands the command buffer to `present` before committing it.
    func render(frame: OpeningTimeline.Frame, to texture: MTLTexture, present: (MTLCommandBuffer) -> Void) {
        guard let commandBuffer = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var uniforms = OpeningUniforms(
            resolution: SIMD2(Float(texture.width), Float(texture.height)),
            time: frame.drift,
            sky: frame.sky,
            approach: frame.approach,
            lantern: frame.lantern,
            bloom: frame.bloom,
            embers: frame.embers
        )
        let size = MemoryLayout<OpeningUniforms>.stride
        encoder.setRenderPipelineState(background)
        encoder.setFragmentBytes(&uniforms, length: size, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if frame.sky > 0 {
            encoder.setRenderPipelineState(stars)
            encoder.setVertexBytes(&uniforms, length: size, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: Self.starCount)
        }
        if frame.embers > 0 {
            encoder.setRenderPipelineState(embers)
            encoder.setVertexBytes(&uniforms, length: size, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: Self.emberCount)
        }
        encoder.endEncoding()
        present(commandBuffer)
        commandBuffer.commit()
    }
}
