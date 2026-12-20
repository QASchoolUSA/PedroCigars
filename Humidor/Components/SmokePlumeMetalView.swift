import SwiftUI
import MetalKit

/// Fullscreen Metal plume. Time advances inside MTKView — no per-frame SwiftUI invalidation.
struct SmokePlumeMetalView: UIViewRepresentable {
    var intensity: Float
    var isPaused: Bool
    /// When set, elapsed is frozen (Reduce Motion snapshot).
    var frozenElapsed: Float? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MTKView {
        SmokePlumeMetalResources.prewarm()

        let view = MTKView()
        view.device = SmokePlumeMetalResources.device ?? MTLCreateSystemDefaultDevice()
        view.preferredFramesPerSecond = 60
        view.isPaused = isPaused
        view.enableSetNeedsDisplay = isPaused
        view.framebufferOnly = true
        view.isOpaque = false
        view.backgroundColor = .clear
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.delegate = context.coordinator
        context.coordinator.attach(view: view)
        context.coordinator.intensity = intensity
        context.coordinator.frozenElapsed = frozenElapsed
        context.coordinator.resetClock()
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.intensity = intensity
        context.coordinator.frozenElapsed = frozenElapsed
        let shouldPause = isPaused || intensity <= 0.001
        if view.isPaused != shouldPause {
            view.isPaused = shouldPause
            if !shouldPause {
                context.coordinator.resetClock()
            }
        }
        if shouldPause {
            view.setNeedsDisplay()
        }
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        var intensity: Float = 1
        var frozenElapsed: Float?
        private var startMediaTime: CFTimeInterval = CACurrentMediaTime()

        func attach(view: MTKView) {
            // Ensure resources exist if prewarm hadn’t finished.
            if !SmokePlumeMetalResources.isReady {
                SmokePlumeMetalResources.prewarm()
            }
        }

        func resetClock() {
            startMediaTime = CACurrentMediaTime()
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard
                let drawable = view.currentDrawable,
                let pass = view.currentRenderPassDescriptor,
                let pipeline = SmokePlumeMetalResources.pipeline,
                let queue = SmokePlumeMetalResources.queue,
                let plateA = SmokePlumeMetalResources.plateA,
                let plateB = SmokePlumeMetalResources.plateB,
                let cmd = queue.makeCommandBuffer(),
                let enc = cmd.makeRenderCommandEncoder(descriptor: pass)
            else { return }

            var t: Float
            if let frozenElapsed {
                t = frozenElapsed
            } else {
                t = Float(CACurrentMediaTime() - startMediaTime)
            }
            var inten = intensity

            enc.setRenderPipelineState(pipeline)
            enc.setFragmentTexture(plateA, index: 0)
            enc.setFragmentTexture(plateB, index: 1)
            enc.setFragmentBytes(&t, length: MemoryLayout<Float>.stride, index: 0)
            enc.setFragmentBytes(&inten, length: MemoryLayout<Float>.stride, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
            cmd.present(drawable)
            cmd.commit()
        }
    }
}
