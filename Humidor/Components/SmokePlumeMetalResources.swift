import MetalKit
import UIKit

/// Shared Metal assets for the smoke celebration — loaded once, reused forever.
enum SmokePlumeMetalResources {
    private static let lock = NSLock()
    private static var _device: MTLDevice?
    private static var _queue: MTLCommandQueue?
    private static var _pipeline: MTLRenderPipelineState?
    private static var _plateA: MTLTexture?
    private static var _plateB: MTLTexture?
    private static var didWarm = false
    private static var isWarming = false

    static var device: MTLDevice? {
        lock.lock(); defer { lock.unlock() }
        return _device
    }

    static var queue: MTLCommandQueue? {
        lock.lock(); defer { lock.unlock() }
        return _queue
    }

    static var pipeline: MTLRenderPipelineState? {
        lock.lock(); defer { lock.unlock() }
        return _pipeline
    }

    static var plateA: MTLTexture? {
        lock.lock(); defer { lock.unlock() }
        return _plateA
    }

    static var plateB: MTLTexture? {
        lock.lock(); defer { lock.unlock() }
        return _plateB
    }

    static var isReady: Bool {
        lock.lock(); defer { lock.unlock() }
        return _pipeline != nil && _plateA != nil && _plateB != nil && _queue != nil
    }

    /// Call at launch so the first smoked celebration doesn’t hitch.
    static func prewarm() {
        lock.lock()
        if didWarm || isWarming {
            lock.unlock()
            return
        }
        isWarming = true
        lock.unlock()

        DispatchQueue.global(qos: .userInitiated).async {
            guard let device = MTLCreateSystemDefaultDevice() else {
                lock.lock()
                isWarming = false
                lock.unlock()
                return
            }

            let queue = device.makeCommandQueue()
            let library = device.makeDefaultLibrary()
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = library?.makeFunction(name: "smoke_vertex")
            desc.fragmentFunction = library?.makeFunction(name: "smoke_fragment")
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm
            desc.colorAttachments[0].isBlendingEnabled = true
            desc.colorAttachments[0].rgbBlendOperation = .add
            desc.colorAttachments[0].alphaBlendOperation = .add
            desc.colorAttachments[0].sourceRGBBlendFactor = .one
            desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            desc.colorAttachments[0].sourceAlphaBlendFactor = .one
            desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

            let pipeline = try? device.makeRenderPipelineState(descriptor: desc)
            let loader = MTKTextureLoader(device: device)
            let opts: [MTKTextureLoader.Option: Any] = [
                .SRGB: false,
                .generateMipmaps: false,
                .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue)
            ]

            var a: MTLTexture?
            var b: MTLTexture?
            if let url = Bundle.main.url(forResource: "SmokePlateA", withExtension: "png") {
                a = try? loader.newTexture(URL: url, options: opts)
            }
            if let url = Bundle.main.url(forResource: "SmokePlateB", withExtension: "png") {
                b = try? loader.newTexture(URL: url, options: opts)
            }

            lock.lock()
            _device = device
            _queue = queue
            _pipeline = pipeline
            _plateA = a
            _plateB = b
            didWarm = pipeline != nil && a != nil && b != nil
            isWarming = false
            lock.unlock()
        }
    }
}
