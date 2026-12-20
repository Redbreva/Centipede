import AppKit
import BBCFrame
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
        // The BBC frame at 2x: a 2048 x 1536 picture over the 128-pixel strip.
        let points = FrameLayout.logical
        let px = (w: 2048, h: 1664)
        let layout = FrameLayout.fit(points)
        scene.debugSetView(layout.picture.size, pixelHeight: layout.picture.height * 2)
        scene.stripRect = layout.strip
        scene.hostViewSize = points
        let frame = FrameData()

        func shoot(_ name: String) {
            scene.buildFrame(frame)
            frame.picturePx = layout.picturePixels(viewSize: points, targetWidth: px.w, targetHeight: px.h)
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
        scene.pressKey(5)
        shoot("06_high_scores")
        scene.pressKey(6)
        shoot("07_controls")
        scene.pressKey(7)
        shoot("08_scoring")
        scene.displayMode = .micro
        shoot("08b_scoring_micro")
        scene.pressKey(7)
        shoot("01_title_micro")
        scene.displayMode = .modern

        // Wave 1: Lumen firing up into the advancing wyrm
        scene.startGame()
        var pi = PlayerInput()
        pi.fire = true
        pi.dx = 0.3
        scene.debugPump(input: pi, seconds: 3.5)
        shoot("02_wave1")

        // Mid-fight with a stiltmite, sporedrop and blightmoth all out
        let e = scene.engine
        e.spawnTestStiltmite(pos: Vec2(380, 640))
        e.spawnTestSporedrop(pos: Vec2(760, 200))
        e.spawnTestBlightmoth(row: 12, pos: GridSpec.tileCenter(col: 10, row: 12), vx: 120)
        pi.dx = -0.4
        scene.debugPump(input: pi, seconds: 0.9)
        shoot("03_creatures")
        scene.displayMode = .micro
        shoot("03b_creatures_micro")
        scene.displayMode = .modern

        // A later wave and palette
        e.setWaveForTesting(3)
        scene.debugPump(input: pi, seconds: 2.0)
        shoot("04_wave3")
        e.setWaveForTesting(6)
        pi.dx = 0.5
        scene.debugPump(input: pi, seconds: 2.0)
        shoot("05_wave6")

        scene.displayMode = .micro
        shoot("11_micro")
        scene.displayMode = .modern
        scene.debugPause()
        shoot("12_pause")
        scene.displayMode = .micro
        shoot("12b_pause_micro")
        scene.displayMode = .modern
    }
}
