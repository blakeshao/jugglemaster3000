import AppKit
import MetalKit
import simd

/// The same depth-tested pass renders the desktop overlay and the offscreen tests.
final class MetalRenderer {
    struct Mesh {
        let buffer: MTLBuffer
        let indexOffset: Int
        let count: Int

        init(_ device: MTLDevice, _ name: String) {
            let data = try! Data(contentsOf: MetalRenderer.asset(name, "mesh"))
            let vertices = data.withUnsafeBytes { Int($0.loadUnaligned(as: UInt32.self)) }
            indexOffset = 4 + 24 * vertices
            count = (data.count - indexOffset) / 2
            buffer = data.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: data.count)! }
        }

        /// Closest triangle along an orthographic mouse ray in model space.
        func hit(_ point: SIMD3<Float>, _ direction: SIMD3<Float>) -> Float? {
            let bytes = buffer.contents()
            let vertices = bytes.advanced(by: 4).assumingMemoryBound(to: Float.self)
            let indices = bytes.advanced(by: indexOffset).assumingMemoryBound(to: UInt16.self)
            func position(_ i: Int) -> SIMD3<Float> {
                let k = Int(indices[i]) * 6
                return SIMD3(vertices[k], vertices[k+1], vertices[k+2])
            }
            var best = Float.infinity
            for i in stride(from: 0, to: count, by: 3) {
                let a = position(i), ab = position(i+1)-a, ac = position(i+2)-a
                let h = simd_cross(direction, ac)
                let det = simd_dot(ab, h)
                if abs(det) < 1e-7 { continue }
                let r = point - a
                let u = simd_dot(r, h) / det
                if u < 0 || u > 1 { continue }
                let q = simd_cross(r, ab)
                let v = simd_dot(direction, q) / det
                if v < 0 || u + v > 1 { continue }
                best = min(best, simd_dot(ac, q) / det)
            }
            return best.isFinite ? best : nil
        }
    }

    // Layout shared by the vertex and fragment functions in Kendama.metal.
    struct Frame {
        var model: simd_float4x4
        var view: simd_float4x4
        var ball: SIMD4<Float>
        var paint: SIMD4<Float>
        var projection: SIMD4<Float>
        var normal = matrix_identity_float3x3
        var trailColor = SIMD3<Float>(repeating: 1)
        var material: UInt32
    }

    struct Blur {
        struct Sweep {
            var pivot = SIMD2<Float>.zero
            var delta = SIMD2<Float>.zero
            var angle: Float = 0
            var strength: Float = 0
            var samples: UInt32 = 0
        }
        var ken = Sweep()
        var ball = Sweep()
    }

    private static func asset(_ name: String, _ ext: String) -> URL {
        let bundle: Bundle = Bundle.main.bundleURL.pathExtension == "app" ? .main : .module
        return bundle.url(forResource: name, withExtension: ext, subdirectory: "Artwork")!
    }

    let device = MTLCreateSystemDefaultDevice()!
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let surfacePipeline: MTLRenderPipelineState
    private let jellyPipeline: MTLRenderPipelineState
    private let blurPipeline: MTLRenderPipelineState
    private let ribbonPipeline: MTLRenderPipelineState
    private let lightPipeline: MTLRenderPipelineState
    private let depthState: MTLDepthStencilState
    private let surfaceDepthState: MTLDepthStencilState
    private let lightDepthState: MTLDepthStencilState
    private let roundSet: [Mesh]
    private let gothicSet: [Mesh]
    private let angelicSet: [Mesh]
    private let steelSet: [Mesh]
    private let blockSet: [Mesh]
    private let pebbleSet: [Mesh]
    private let jellySet: [Mesh]
    private let jadeSet: [Mesh]
    private let remoteSet: [Mesh]
    private let notebookSet: [Mesh]
    private let lidInlay: MTLTexture
    private let remotePhoto: MTLTexture
    private let packPhoto: MTLTexture
    private let gothicRelief: MTLTexture
    private let angelicRelief: MTLTexture

    /// Tangent slopes, height and cavity shadow, in the same order as solids.
    private static func loadRelief(_ name: String, gpu: MTLDevice, queue: MTLCommandQueue) -> MTLTexture {
        let side = 512, stride = side * side * 4
        let packed = try! NSData(contentsOf: asset(name, "relief"), options: [])
        let data = try! packed.decompressed(using: .zlib)
        precondition(data.length == 3 * stride)
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side,
                                                            height: side, mipmapped: true)
        desc.textureType = .type2DArray
        desc.arrayLength = 3
        desc.usage = .shaderRead
        let texture = gpu.makeTexture(descriptor: desc)!
        for i in 0..<3 {
            texture.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, slice: i,
                            withBytes: data.bytes.advanced(by: i * stride), bytesPerRow: side * 4,
                            bytesPerImage: stride)
        }
        let command = queue.makeCommandBuffer()!
        let blit = command.makeBlitCommandEncoder()!
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        command.commit()
        return texture
    }

    /// Rasterise the system Apple glyph once for the reflective lid inlay.
    private static func makeInlay(_ gpu: MTLDevice) -> MTLTexture {
        let side = 256
        let font = CTFontCreateWithName("Helvetica Neue" as CFString, 200, nil)
        var symbol: UniChar = 0xF8FF
        var glyph = CGGlyph()
        CTFontGetGlyphsForCharacters(font, &symbol, &glyph, 1)
        let path = CTFontCreatePathForGlyph(font, glyph, nil)!
        let box = path.boundingBoxOfPath
        let scale = 248 / max(box.width, box.height)
        let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                            bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        ctx.translateBy(x: 128, y: 128)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -box.midX, y: -box.midY)
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.addPath(path)
        ctx.fillPath()
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
                                                            width: side, height: side, mipmapped: false)
        let texture = gpu.makeTexture(descriptor: desc)!
        texture.replace(region: MTLRegionMake2D(0,0,side,side), mipmapLevel: 0,
                        withBytes: ctx.data!, bytesPerRow: side)
        return texture
    }

    private func solids(for material: UInt32) -> [Mesh] {
        switch Skin.Material(rawValue: material) {
        case .black: return gothicSet
        case .angelic: return angelicSet
        case .steel: return steelSet
        case .concrete: return blockSet
        case .pebble: return pebbleSet
        case .jelly: return jellySet
        case .jade: return jadeSet
        case .remote: return remoteSet
        case .macbook: return notebookSet
        case .wood, nil: return roundSet
        }
    }

    // Each scene draws on its own queue at a different resolution.
    final class Attachments {
        fileprivate var color: MTLTexture?
        fileprivate var depth: MTLTexture?
    }
    static let shared = MetalRenderer()

    func pick(at p: SIMD3<Float>, view: simd_float4x4, ken: simd_float4x4,
              tama: simd_float4x4, material: Skin.Material) -> Int? {
        var nearest = Float.infinity
        var hit: Int?
        for (part, mesh) in solids(for: material.rawValue).enumerated() {
            let transform = view * (part == 2 ? tama : ken)
            let delta = SIMD4(p, 1) - transform.columns.3
            // Include the widest part of the squash-and-stretch cycle.
            let radius: Float
            if part == 2 { radius = 48 }
            else if material == .macbook { radius = 135 }
            else if part == 0 || material == .remote { radius = 125 }
            else { radius = 52 }
            if delta.x * delta.x + delta.y * delta.y > radius * radius { continue }
            let inverse = transform.inverse
            let origin = (inverse * SIMD4(p, 1)).xyz
            let direction = -inverse.columns.2.xyz
            if let t = mesh.hit(origin, direction), t < nearest {
                nearest = t
                hit = part
            }
        }
        return hit
    }

    private init() {
        let gpu = device
        queue = gpu.makeCommandQueue()!
        gothicRelief = Self.loadRelief("Gothic", gpu: gpu, queue: queue)
        angelicRelief = Self.loadRelief("Angelic", gpu: gpu, queue: queue)
        let loader = MTKTextureLoader(device: gpu)
        let options: [MTKTextureLoader.Option: Any] = [.SRGB: false, .generateMipmaps: true]
        remotePhoto = try! loader.newTexture(URL: Self.asset("Remote", "png"), options: options)
        packPhoto = try! loader.newTexture(URL: Self.asset("Chunghwa", "png"), options: options)
        let source = try! String(contentsOf: Self.asset("Kendama", "metal"), encoding: .utf8)
        let library = try! gpu.makeLibrary(source: source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "turn")
        descriptor.rasterSampleCount = 4
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        descriptor.depthAttachmentPixelFormat = .depth32Float
        descriptor.colorAttachments[0].writeMask = []
        surfacePipeline = try! gpu.makeRenderPipelineState(descriptor: descriptor)
        descriptor.colorAttachments[0].writeMask = .all
        descriptor.fragmentFunction = library.makeFunction(name: "shade")
        pipeline = try! gpu.makeRenderPipelineState(descriptor: descriptor)
        // The gel transmits the layers behind it, including the desktop.
        let blend = descriptor.colorAttachments[0]!
        blend.isBlendingEnabled = true
        blend.sourceRGBBlendFactor = .one
        blend.sourceAlphaBlendFactor = .one
        blend.destinationRGBBlendFactor = .oneMinusSourceAlpha
        blend.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        jellyPipeline = try! gpu.makeRenderPipelineState(descriptor: descriptor)
        // Composite trailing samples under the sharp pose in the same MSAA pass.
        descriptor.vertexFunction = library.makeFunction(name: "sweep")
        descriptor.fragmentFunction = library.makeFunction(name: "trail")
        blend.sourceRGBBlendFactor = .oneMinusDestinationAlpha
        blend.sourceAlphaBlendFactor = .oneMinusDestinationAlpha
        blend.destinationRGBBlendFactor = .one
        blend.destinationAlphaBlendFactor = .one
        blurPipeline = try! gpu.makeRenderPipelineState(descriptor: descriptor)
        descriptor.vertexFunction = library.makeFunction(name: "lightParticle")
        descriptor.fragmentFunction = library.makeFunction(name: "particleGlow")
        blend.sourceRGBBlendFactor = .one
        blend.sourceAlphaBlendFactor = .one
        blend.destinationRGBBlendFactor = .oneMinusSourceAlpha
        blend.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        lightPipeline = try! gpu.makeRenderPipelineState(descriptor: descriptor)
        descriptor.vertexFunction = library.makeFunction(name: "lightRibbon")
        descriptor.fragmentFunction = library.makeFunction(name: "lightGlow")
        blend.destinationRGBBlendFactor = .one
        blend.destinationAlphaBlendFactor = .one
        blend.rgbBlendOperation = .max
        blend.alphaBlendOperation = .max
        ribbonPipeline = try! gpu.makeRenderPipelineState(descriptor: descriptor)
        let z = MTLDepthStencilDescriptor()
        z.depthCompareFunction = .less
        z.isDepthWriteEnabled = true
        depthState = gpu.makeDepthStencilState(descriptor: z)!
        z.isDepthWriteEnabled = false
        lightDepthState = gpu.makeDepthStencilState(descriptor: z)!
        z.depthCompareFunction = .equal
        surfaceDepthState = gpu.makeDepthStencilState(descriptor: z)!
        let tama = Mesh(gpu, "Tama")
        roundSet = [Mesh(gpu, "Ken"), Mesh(gpu, "Sarado"), tama]
        let cross = [Mesh(gpu, "Cross"), Mesh(gpu, "CrossSpike")]
        gothicSet = cross + [Mesh(gpu, "GothicTama")]
        angelicSet = cross + [Mesh(gpu, "AngelicTama")]
        steelSet = [Mesh(gpu, "SteelKen"), Mesh(gpu, "SteelSarado"), tama]
        blockSet = ["BlockKen", "BlockSarado", "Block"].map { Mesh(gpu, $0) }
        pebbleSet = ["PlainKen", "PlainSarado", "Pebble"].map { Mesh(gpu, $0) }
        jadeSet = ["SilverKen", "SilverBowl", "Jade"].map { Mesh(gpu, $0) }
        lidInlay = Self.makeInlay(gpu)
        notebookSet = ["Notebook","NotebookLid","Charger"].map { Mesh(gpu, $0) }
        remoteSet = ["Remote", "Keys", "Chunghwa"].map { Mesh(gpu, $0) }
        jellySet = [Mesh(gpu, "JellyKen"), Mesh(gpu, "JellySarado"), tama]
    }

    private func attachment(_ target: MTLTexture, _ format: MTLPixelFormat) -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: target.width,
                                                           height: target.height, mipmapped: false)
        desc.textureType = .type2DMultisample
        desc.sampleCount = 4
        desc.usage = .renderTarget
        desc.storageMode = device.supportsFamily(.apple1) ? .memoryless : .private
        return device.makeTexture(descriptor: desc)!
    }

    func render(to target: MTLTexture, attachments: Attachments, frame: Frame, tama: simd_float4x4,
                cord: [Float], indices: [UInt16], blur: Blur, lights: [LightParticle],
                ribbon: [ComboTrails.RibbonVertex]) -> MTLCommandBuffer {
        if attachments.color?.width != target.width || attachments.color?.height != target.height {
            attachments.color = attachment(target, .bgra8Unorm)
            attachments.depth = attachment(target, .depth32Float)
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = attachments.color
        pass.colorAttachments[0].resolveTexture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = attachments.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        let command = queue.makeCommandBuffer()!
        let encoder = command.makeRenderCommandEncoder(descriptor: pass)!
        let solids = solids(for: frame.material)
        var uniforms = frame
        if !ribbon.isEmpty {
            encoder.setRenderPipelineState(ribbonPipeline)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Frame>.stride, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Frame>.stride, index: 1)
            let bytes = ribbon.count * MemoryLayout<ComboTrails.RibbonVertex>.stride
            let buffer = device.makeBuffer(bytes: ribbon, length: bytes)!
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: ribbon.count / 2)
        }
        let jelly = frame.material == Skin.Material.jelly.rawValue
        encoder.setRenderPipelineState(pipeline)
        let relief = frame.material == Skin.Material.angelic.rawValue ? angelicRelief : gothicRelief
        let remote = frame.material == Skin.Material.remote.rawValue
        encoder.setFragmentTexture(relief, index: 0)
        if remote {
            encoder.setFragmentTexture(remotePhoto, index: 1)
            encoder.setFragmentTexture(packPhoto, index: 2)
        } else if frame.material == Skin.Material.macbook.rawValue {
            encoder.setFragmentTexture(lidInlay, index: 1)
        }
        encoder.setDepthStencilState(depthState)
        func prepare(_ part: Int) {
            uniforms.ball.w = Float(part)
            switch part {
            case 2: uniforms.model = tama
            case 3: uniforms.model = matrix_identity_float4x4  // cord already follows the deformed meshes
            default: uniforms.model = frame.model
            }
            let m = uniforms.model
            uniforms.normal = simd_float3x3(m.columns.0.xyz, m.columns.1.xyz, m.columns.2.xyz).inverse.transpose
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Frame>.stride, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Frame>.stride, index: 1)
        }
        func draw(_ i: Int, instances: Int = 1) {
            let mesh = solids[i]
            prepare(i)
            encoder.setVertexBuffer(mesh.buffer, offset: 4, index: 0)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.count, indexType: .uint16,
                                          indexBuffer: mesh.buffer, indexBufferOffset: mesh.indexOffset,
                                          instanceCount: instances)
        }
        if jelly {
            // The cups and grip share one continuous resin surface. Resolve
            // their depth together so a rear cup can't show through the joint.
            for body in [0...1, 2...2] {
                encoder.setRenderPipelineState(surfacePipeline)
                encoder.setDepthStencilState(depthState)
                for i in body { draw(i) }
                encoder.setRenderPipelineState(jellyPipeline)
                encoder.setDepthStencilState(surfaceDepthState)
                for i in body { draw(i) }
            }
            encoder.setRenderPipelineState(pipeline)
            encoder.setDepthStencilState(depthState)
        } else {
            for i in solids.indices { draw(i) }
        }
        if !remote {
            prepare(3)
            let vertices = device.makeBuffer(bytes: cord, length: cord.count * MemoryLayout<Float>.stride)!
            let elements = device.makeBuffer(bytes: indices, length: indices.count * MemoryLayout<UInt16>.stride)!
            encoder.setVertexBuffer(vertices, offset: 0, index: 0)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: indices.count, indexType: .uint16,
                                          indexBuffer: elements, indexBufferOffset: 0)
        }
        if !lights.isEmpty {
            // Each particle faces the camera but keeps its own depth at the landing.
            encoder.setDepthStencilState(lightDepthState)
            encoder.setRenderPipelineState(lightPipeline)
            let buffer = device.makeBuffer(bytes: lights, length: lights.count * MemoryLayout<LightParticle>.stride)!
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: lights.count)
        }
        if blur.ken.samples > 0 || blur.ball.samples > 0 {
            encoder.setDepthStencilState(depthState)
            encoder.setRenderPipelineState(blurPipeline)
            for i in solids.indices {
                var motion = i == 2 ? blur.ball : blur.ken
                guard motion.samples > 0 else { continue }
                encoder.setVertexBytes(&motion, length: MemoryLayout<Blur.Sweep>.stride, index: 2)
                draw(i, instances: Int(motion.samples))
            }
        }
        encoder.endEncoding()
        command.commit()
        return command
    }
}
