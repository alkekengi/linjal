// Saves every frame of the animation: swift web/demo/record.swift <folder> [frames per second] [only this second]
import AppKit
import WebKit

@MainActor final class Recorder: NSObject, NSApplicationDelegate {
    let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1600, height: 1000)), folder = CommandLine.arguments[1]
    let rate = CommandLine.arguments.count > 2 ? Double(CommandLine.arguments[2])! : 20, only = CommandLine.arguments.count > 3 ? Double(CommandLine.arguments[3]) : nil
    func applicationDidFinishLaunching(_ notification: Notification) {
        let page = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("index.html")
        view.configuration.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        view.loadFileURL(URL(string: page.absoluteString + "#record")!, allowingReadAccessTo: page.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent())
        _ = Task { @MainActor in
            for _ in 0..<100 where view.title != "ready" { try await Task.sleep(nanoseconds: 50_000_000) }
            guard view.title == "ready" else { print("The page did not load"); exit(1) }
            let length = try await view.evaluateJavaScript("LENGTH") as! Double
            let times = only.map { [$0] } ?? (0..<Int((length * rate).rounded())).map { Double($0) / rate }
            for (n, time) in times.enumerated() {
                _ = try await view.evaluateJavaScript("render(\(time)); 1")
                let picture = try await view.takeSnapshot(configuration: nil)
                let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1600, pixelsHigh: 1000, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                picture.draw(in: NSRect(x: 0, y: 0, width: 1600, height: 1000)); NSGraphicsContext.current?.flushGraphics()
                try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder + String(format: "/%04d.png", n)))
            }
            print("\(times.count) frames"); exit(0)
        }
    }
}
MainActor.assumeIsolated { let app = NSApplication.shared, recorder = Recorder(); app.delegate = recorder; app.setActivationPolicy(.prohibited); app.run() }
