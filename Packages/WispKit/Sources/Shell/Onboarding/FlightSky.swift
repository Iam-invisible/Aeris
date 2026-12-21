import MetalKit

/// Render the sky from the rider's current position, including the instant setup finishes.
/// Created only for first run. No Metal toolchain or shader compiler is needed at build time.
struct FlightSky {
    private let pipeline: MTLRenderPipelineState
    private let weather: MTLTexture
    private let ridge: MTLTexture
    private let vapor: MTLTexture
    let queue: MTLCommandQueue

    init?(device: MTLDevice, resources: URL) throws {
        let source = try String(contentsOf: resources.appending(path: "Sky.metal"), encoding: .utf8)
        let library = try device.makeLibrary(source: source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "skyVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "skyFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let loader = MTKTextureLoader(device: device)
        let options: [MTKTextureLoader.Option: Any] = [.SRGB: false, .textureUsage: MTLTextureUsage.shaderRead.rawValue]
        weather = try loader.newTexture(URL: resources.appending(path: "Weather.jpg"), options: options)
        ridge = try loader.newTexture(URL: resources.appending(path: "Ridge.png"), options: options)

        // A repeating 3D noise field. Trilinear sampling keeps the wisps anchored in the cloud.
        let size = 64
        let volume = MTLTextureDescriptor()
        volume.textureType = .type3D
        volume.pixelFormat = .r8Unorm
        volume.width = size
        volume.height = size
        volume.depth = size
        volume.storageMode = .shared
        volume.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: volume),
              let queue = device.makeCommandQueue() else { return nil }
        var seed: UInt32 = 9827
        let field = (0..<(size * size * size)).map { _ -> UInt8 in
            seed = 1664525 &* seed &+ 1013904223
            return UInt8(seed >> 24)
        }
        field.withUnsafeBytes { data in
            texture.replace(region: MTLRegionMake3D(0, 0, 0, size, size, size), mipmapLevel: 0, slice: 0,
                            withBytes: data.baseAddress!, bytesPerRow: size, bytesPerImage: size * size)
        }
        vapor = texture
        self.queue = queue
    }

    func encode(_ camera: FlightCamera, into encoder: MTLRenderCommandEncoder) {
        var camera = camera
        let size = MemoryLayout<FlightCamera>.stride
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBytes(&camera, length: size, index: 0)
        encoder.setFragmentBytes(&camera, length: size, index: 0)
        encoder.setFragmentTexture(weather, index: 0)
        encoder.setFragmentTexture(ridge, index: 1)
        encoder.setFragmentTexture(vapor, index: 2)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }
}
