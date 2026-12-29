import CoreGraphics
import Foundation
import Metal
import simd

/// Render each new pose once, using the same meshes for the shadow and camera
/// passes. ComboCrowd caches the resolved images at the animation's 12 Hz.
final class CrowdRenderer {
    static let shared = CrowdRenderer()

    // Shared with Crowd.metal. Each joint has its own rigid transform.
    private struct Instance {
        let center, radius: SIMD3<Float>
        let rotation, color: SIMD4<Float>
    }

    private struct Mesh {
        let vertices, indices: MTLBuffer
        let count: Int
    }

    private struct Batch {
        let mesh: Mesh
        let instances: [Instance]
    }

    // Scripts/export-crowd.py writes packed little-endian records. Each key
    // consists of four bytes (style, role, variant, cel). UInt16 indices can
    // leave the following record unaligned.
    private static func load(_ gpu: MTLDevice, from url: URL) throws -> [SIMD4<UInt8>: [Batch]] {
        try Data(contentsOf: url).withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var offset = 0
            func read<T: BitwiseCopyable>(_ type: T.Type) -> T {
                defer { offset += MemoryLayout<T>.stride }
                return bytes.loadUnaligned(fromByteOffset: offset, as: T.self)
            }
            func count() -> Int { Int(read(UInt32.self)) }
            func buffer(_ size: Int) -> MTLBuffer {
                precondition(size <= bytes.count - offset)
                defer { offset += size }
                return gpu.makeBuffer(bytes: bytes.baseAddress! + offset, length: size)!
            }
            precondition(read(UInt32.self) == 0x31575243, "Expected CRW1")
            let meshCount = count(), poseCount = count()
            let meshes = (0..<meshCount).map { _ in
                let vertices = count(), indices = count()
                return Mesh(vertices: buffer(vertices * 2 * MemoryLayout<SIMD3<Float>>.stride),
                            indices: buffer(indices * MemoryLayout<UInt16>.stride), count: indices)
            }
            var poses = [SIMD4<UInt8>: [Batch]]()
            for _ in 0..<poseCount {
                let key = read(SIMD4<UInt8>.self)
                poses[key] = (0..<count()).map { _ in
                    let mesh = meshes[count()]
                    let instances = (0..<count()).map { _ in read(Instance.self) }
                    return Batch(mesh: mesh, instances: instances)
                }
            }
            precondition(offset == bytes.count)
            return poses
        }
    }

    private let queue: MTLCommandQueue
    private let poses: [SIMD4<UInt8>: [Batch]]
    private let camera, shadow: MTLRenderPipelineState
    private let depth: MTLDepthStencilState

    private init() {
        let gpu = MTLCreateSystemDefaultDevice()!
        queue = gpu.makeCommandQueue()!
        let bundle: Bundle = Bundle.main.bundleURL.pathExtension == "app" ? .main : .module
        let meshURL = bundle.url(forResource: "Crowd", withExtension: "mesh", subdirectory: "Artwork")!
        poses = try! Self.load(gpu, from: meshURL)
        let url = bundle.url(forResource: "Crowd", withExtension: "metal", subdirectory: "Artwork")!
        let library = try! gpu.makeLibrary(source: String(contentsOf: url, encoding: .utf8), options: nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "castShadow")
        desc.depthAttachmentPixelFormat = .depth32Float
        shadow = try! gpu.makeRenderPipelineState(descriptor: desc)
        desc.vertexFunction = library.makeFunction(name: "pose")
        desc.fragmentFunction = library.makeFunction(name: "material")
        desc.colorAttachments[0].pixelFormat = .rgba8Unorm
        desc.rasterSampleCount = 4
        camera = try! gpu.makeRenderPipelineState(descriptor: desc)
        let z = MTLDepthStencilDescriptor()
        z.depthCompareFunction = .less
        z.isDepthWriteEnabled = true
        depth = gpu.makeDepthStencilState(descriptor: z)!
    }

    func render(_ key: SIMD4<UInt8>, view: simd_quatf, scale: Float,
                canvas: (width: Int, height: Int), pitch: Int) -> CGImage {
        let gpu = queue.device
        let w = canvas.width * pitch, h = canvas.height * pitch
        func target(_ format: MTLPixelFormat, samples: Int = 1, map: Bool = false) -> MTLTexture {
            let size = min(512, max(w, h)*2)
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: map ? size : w,
                                                                height: map ? size : h, mipmapped: false)
            desc.usage = map ? [.shaderRead, .renderTarget] : .renderTarget
            desc.storageMode = map ? .private : .shared
            if samples > 1 {
                desc.textureType = .type2DMultisample
                desc.sampleCount = samples
                desc.storageMode = gpu.supportsFamily(.apple1) ? .memoryless : .private
            }
            return gpu.makeTexture(descriptor: desc)!
        }
        let map = target(.depth32Float, map: true)
        let output = target(.rgba8Unorm)
        let command = queue.makeCommandBuffer()!
        let batches = poses[key]!.map { batch in
            let instances = batch.instances.map { part in
                Instance(center: view.act(part.center) * scale, radius: part.radius * scale,
                         rotation: (view * simd_quatf(vector: part.rotation)).vector, color: part.color)
            }
            let buffer = gpu.makeBuffer(bytes: instances, length: instances.count * MemoryLayout<Instance>.stride)!
            return (batch.mesh, buffer, instances.count)
        }
        var size = SIMD2<Float>(Float(canvas.width), Float(canvas.height))
        for light in [true, false] {
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = light ? map : target(.depth32Float, samples: 4)
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.storeAction = light ? .store : .dontCare
            if !light {
                let c = pass.colorAttachments[0]!
                c.texture = target(.rgba8Unorm, samples: 4)
                c.resolveTexture = output
                c.loadAction = .clear
                c.clearColor = MTLClearColorMake(0, 0, 0, 0)
                c.storeAction = .multisampleResolve
            }
            let encoder = command.makeRenderCommandEncoder(descriptor: pass)!
            encoder.setRenderPipelineState(light ? shadow : camera)
            encoder.setDepthStencilState(depth)
            encoder.setVertexBytes(&size, length: MemoryLayout.size(ofValue: size), index: 2)
            if !light { encoder.setFragmentTexture(map, index: 0) }
            for (mesh, instances, count) in batches {
                encoder.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
                encoder.setVertexBuffer(instances, offset: 0, index: 1)
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.count, indexType: .uint16,
                                              indexBuffer: mesh.indices, indexBufferOffset: 0, instanceCount: count)
            }
            encoder.endEncoding()
        }
        command.commit()
        let ctx = CrowdArt.context(width: w, height: h)
        command.waitUntilCompleted()
        output.getBytes(ctx.data!, bytesPerRow: ctx.bytesPerRow, from: MTLRegionMake2D(0,0,w,h), mipmapLevel: 0)
        return ctx.makeImage()!
    }
}
