import AppKit
import ImageIO
import Metal
import CentipedeCore
import UniformTypeIdentifiers

/// Renders staged scenes to PNG files without opening a window (`CentipedeApp --snapshot <dir>`).
enum Snapshot {
    static func run(outputDirectory: String) {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = Renderer(device: device) else {
            print("snapshot: no Metal device")
            return
        }
        let dir = URL(fileURLWithPath: outputDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let audio = AudioEngine()
        audio.masterMuted = true
        let input = InputManager()
        let scene = GameScene(renderer: renderer, audio: audio, input: input)
        let points = CGSize(width: 1440, height: 900)
        let px = (w: 1920, h: 1200)
        scene.debugSetView(points, pixelHeight: CGFloat(px.h))
        let frame = FrameData()

        func shoot(_ name: String) {
            scene.buildFrame(frame)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: renderer.outputFormat, width: px.w, height: px.h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: d), let cb = renderer.queue.makeCommandBuffer() else { return }
            renderer.render(frame, to: tex, commandBuffer: cb)
            cb.commit()
            cb.waitUntilCompleted()
            var bytes = [UInt8](repeating: 0, count: px.w * px.h * 4)
            tex.getBytes(&bytes, bytesPerRow: px.w * 4, from: MTLRegionMake2D(0, 0, px.w, px.h), mipmapLevel: 0)
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            guard let ctx = CGContext(data: &bytes, width: px.w, height: px.h, bitsPerComponent: 8, bytesPerRow: px.w * 4, space: cs,
                                      bitmapInfo: info), let img = ctx.makeImage() else { return }
            let url = dir.appendingPathComponent(name + ".png")
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
            }
            print("wrote \(url.path)")
        }

        scene.debugAdvanceTitle(3)
        shoot("00_title")
        scene.debugAdvanceTitle(8)
        shoot("01_title_scores")

        // Wave 1: Lumen firing up into the advancing wyrm
        scene.startGame()
        var pi = PlayerInput()
        pi.fire = true
        pi.dx = 0.3
        scene.debugPump(input: pi, seconds: 3.5)
        shoot("02_wave1")

        // Mid-fight with a stiltmite, sporedrop and blightmoth all out
        let e = scene.engine
        e.spawnTestStiltmite(pos: Vec2(200, 640))
        e.spawnTestSporedrop(pos: Vec2(480, 200))
        e.spawnTestBlightmoth(row: 12, pos: GridSpec.tileCenter(col: 4, row: 12), vx: 120)
        pi.dx = -0.4
        scene.debugPump(input: pi, seconds: 0.9)
        shoot("03_creatures")
        scene.displayMode = .crt
        shoot("03b_arcade_crt")
        scene.displayMode = .micro
        shoot("03c_8bit")
        scene.displayMode = .modern

        // A later wave and palette
        e.setWaveForTesting(3)
        scene.debugPump(input: pi, seconds: 2.0)
        shoot("04_wave3")
        e.setWaveForTesting(6)
        pi.dx = 0.5
        scene.debugPump(input: pi, seconds: 2.0)
        shoot("05_wave6")

        scene.displayMode = .crt
        shoot("10_crt")
        scene.displayMode = .micro
        shoot("11_micro")
        scene.displayMode = .modern
        scene.debugPause()
        shoot("12_pause")
    }
}
