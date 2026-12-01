import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import XCTest
@testable import ScreenMotion

final class IslandGeometryTests: XCTestCase {
    func testEveryIslandScreenResolvesInBothOrientations() throws {
        let expected: [(CGFloat, CGFloat, CGFloat)] = [(1179, 2556, 11.33), (1290, 2796, 11.33), (1206, 2622, 14), (1320, 2868, 14), (1260, 2736, 17)]
        for (width, height, top) in expected {
            let portrait = try XCTUnwrap(IslandGeometry.device(nativePixels: CGSize(width: width, height: height)))
            let landscape = try XCTUnwrap(IslandGeometry.device(nativePixels: CGSize(width: height, height: width)))
            XCTAssertEqual(portrait, landscape)
            XCTAssertEqual(portrait.island.minY, top, accuracy: 0.01)
            XCTAssertEqual(portrait.pointSize.width, width / 3, accuracy: 0.001)
            XCTAssertEqual(portrait.pointSize.width.rounded(), portrait.pointSize.width, "point size must be whole for exact pixels")
        }
    }

    func testIslandIsCentredPillInsideTheStatusArea() {
        for device in IslandGeometry.devices {
            let island = device.island
            XCTAssertEqual(island.midX, device.pointSize.width / 2, accuracy: 0.001, device.id)
            XCTAssertTrue((120...130).contains(island.width), device.id)
            XCTAssertTrue((35...39).contains(island.height), device.id)
            XCTAssertLessThan(island.maxY, 59, device.id)
            XCTAssertEqual(device.islandPixels.width, island.width * 3, accuracy: 0.001)
            XCTAssertEqual(device.islandPixels.minY, island.minY * 3, accuracy: 0.001)
        }
        XCTAssertEqual(Set(IslandGeometry.devices.map(\.id)).count, IslandGeometry.devices.count)
    }

    func testDevicesWithoutAnIslandAreHidden() {
        // Notch phones (X to 16e), home-button phones, iPads.
        let others: [CGSize] = [CGSize(width: 1170, height: 2532), CGSize(width: 1284, height: 2778), CGSize(width: 1125, height: 2436),
                                CGSize(width: 1080, height: 2340), CGSize(width: 828, height: 1792), CGSize(width: 1242, height: 2688),
                                CGSize(width: 750, height: 1334), CGSize(width: 2048, height: 2732), CGSize(width: 1640, height: 2360)]
        for size in others { XCTAssertNil(IslandGeometry.device(nativePixels: size), "\(size)") }
        XCTAssertNil(IslandGeometry.islandFrame(nativePixels: CGSize(width: 1179, height: 2556), topSafeArea: 20))
        XCTAssertNotNil(IslandGeometry.islandFrame(nativePixels: CGSize(width: 1179, height: 2556), topSafeArea: 59))
    }

    func testNudgeClampsAndScalesAroundTheCentre() {
        let frame = CGRect(x: 100, y: 10, width: 120, height: 36)
        XCTAssertEqual(IslandNudge.zero.apply(to: frame), frame)
        let moved = IslandNudge(dx: 3, dy: -2, size: 1.1).apply(to: frame)
        XCTAssertEqual(moved.midX, frame.midX + 3, accuracy: 0.001)
        XCTAssertEqual(moved.midY, frame.midY - 2, accuracy: 0.001)
        XCTAssertEqual(moved.width, 132, accuracy: 0.001)
        let wild = IslandNudge(dx: 50, dy: -50, size: 3).clamped()
        XCTAssertEqual(wild, IslandNudge(dx: 8, dy: -8, size: 1.1))
        XCTAssertEqual(IslandNudge(dx: .nan, dy: .infinity, size: .nan).clamped(), IslandNudge(dx: 0, dy: 0, size: 1))
    }

    func testNudgeStoreRoundTripsPerDevice() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "island-tests-\(UUID().uuidString)"))
        let store = IslandNudgeDefaultsStore(defaults: defaults)
        XCTAssertEqual(store.nudge(for: "a"), .zero)
        store.setNudge(IslandNudge(dx: 2, dy: 20, size: 1), for: "a")
        XCTAssertEqual(store.nudge(for: "a"), IslandNudge(dx: 2, dy: 8, size: 1))
        XCTAssertEqual(store.nudge(for: "b"), .zero)
    }
}

final class IslandAccessTests: XCTestCase {
    func testTwoAccessoriesAreFreeAndTheRestNeedPro() {
        let free = IslandAccessory.allCases.filter(IslandAccess.isFree)
        XCTAssertEqual(free, [.halo, .neon])
        XCTAssertGreaterThanOrEqual(IslandAccessory.allCases.count, 8)
        for accessory in IslandAccessory.allCases {
            XCTAssertTrue(IslandAccess.canSave(accessory, isPro: true))
            XCTAssertEqual(IslandAccess.canSave(accessory, isPro: false), free.contains(accessory))
            XCTAssertEqual(IslandAccess.showsLock(accessory, isPro: false), !free.contains(accessory))
            XCTAssertFalse(IslandAccess.showsLock(accessory, isPro: true))
            XCTAssertGreaterThanOrEqual(accessory.palettes.count, 3, accessory.rawValue)
        }
    }

    func testEveryUserVisibleKeyIsLocalized() {
        var keys = IslandAccessory.allCases.map(\.titleKey) + IslandGradient.allCases.map(\.titleKey)
        keys += ["island.title", "island.subtitle", "island.preview", "island.background", "island.base.original", "island.base.photo",
                 "island.base.black", "island.accessories", "island.color", "island.colorOption", "island.locked", "island.fit.open",
                 "island.fit.note", "island.fit.title", "island.fit.horizontal", "island.fit.vertical", "island.fit.size",
                 "island.fit.reset", "island.fit.done", "island.save", "island.unlock", "island.saved", "island.howto.title",
                 "island.howto.1", "island.howto.2", "island.howto.3", "island.unavailable"]
        for key in keys { XCTAssertNotEqual(L(key), key, key) }
    }
}

/// No accessory may draw over the Lock Screen date and clock. Blur tails up to 10 % opacity are tolerated.
@MainActor final class IslandKeepOutTests: XCTestCase {
    func testKeepOutSitsBelowTheIslandAndStatusBar() {
        for device in IslandGeometry.devices {
            let keepOut = device.lockScreenKeepOut
            XCTAssertGreaterThan(keepOut.minY, device.island.maxY + 10, device.id)
            XCTAssertEqual(keepOut.minY, device.topSafeArea + IslandGeometry.keepOutMargin)
            XCTAssertEqual(keepOut.width, device.pointSize.width)
        }
    }

    func testNoAccessoryDrawsIntoTheDateAndClock() throws {
        var failures: [String] = []
        for device in IslandGeometry.devices {
            for accessory in IslandAccessory.allCases {
                for (index, palette) in accessory.palettes.enumerated() {
                    let alpha = try maximumAlpha(accessory, palette, device)
                    if alpha.value > 0.1 {
                        failures.append("\(accessory.rawValue)#\(index) on \(device.id): alpha \(alpha.value) at y \(alpha.y) (keep-out from \(device.lockScreenKeepOut.minY))")
                    }
                }
            }
        }
        XCTAssertTrue(failures.isEmpty, failures.prefix(12).joined(separator: "\n"))
    }

    /// Guards against a check that can never fail: art pushed down into the area must be detected.
    func testCheckDetectsArtInsideTheArea() throws {
        let device = IslandGeometry.devices[0]
        let lowered = device.island.offsetBy(dx: 0, dy: 40)
        let alpha = try maximumAlpha(.halo, IslandAccessory.halo.palettes[0], device, island: lowered)
        XCTAssertGreaterThan(alpha.value, 0.5)
    }

    /// Renders the accessory alone on a transparent canvas at 1x and returns the strongest pixel inside the keep-out area.
    private func maximumAlpha(_ accessory: IslandAccessory, _ palette: IslandPalette, _ device: IslandDevice,
                              island: CGRect? = nil) throws -> (value: Double, y: Int) {
        let size = device.pointSize
        let frame = island ?? device.island
        let view = Canvas { context, _ in IslandArt.draw(accessory, palette: palette, island: frame, in: &context) }
            .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        renderer.isOpaque = false
        let image = try XCTUnwrap(renderer.cgImage)
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let keepOut = device.lockScreenKeepOut
        var best = (value: 0.0, y: -1)
        // Bitmap memory is top-down, so row index equals the point y at 1x.
        for y in Int(keepOut.minY.rounded(.up))..<min(height, Int(keepOut.maxY)) {
            for x in 0..<width {
                let value = Double(pixels[(y * width + x) * 4 + 3]) / 255
                if value > best.value { best = (value, y) }
            }
        }
        return best
    }
}

actor FakeIslandSaver: IslandPhotoSaving {
    private(set) var saved: [CGSize] = []
    var failure: Error?
    func fail(with error: Error?) { failure = error }
    func save(_ image: CGImage) async throws {
        if let failure { throw failure }
        saved.append(CGSize(width: image.width, height: image.height))
    }
}

final class MemoryNudgeStore: IslandNudgeStoring {
    var values: [String: IslandNudge] = [:]
    func nudge(for deviceID: String) -> IslandNudge { values[deviceID] ?? .zero }
    func setNudge(_ nudge: IslandNudge, for deviceID: String) { values[deviceID] = nudge }
}

@MainActor final class IslandComposerModelTests: XCTestCase {
    private func makeModel(saver: FakeIslandSaver, store: MemoryNudgeStore = MemoryNudgeStore()) throws -> IslandComposerModel {
        let device = try XCTUnwrap(IslandGeometry.device(nativePixels: CGSize(width: 1206, height: 2622)))
        return IslandComposerModel(device: device, baseImage: nil, saver: saver, nudgeStore: store, log: { _, _ in })
    }

    func testFreeAccessorySavesAtTheExactPixelSize() async throws {
        let saver = FakeIslandSaver()
        let model = try makeModel(saver: saver)
        let outcome = await model.save(isPro: false)
        XCTAssertEqual(outcome, .saved)
        XCTAssertEqual(model.state, .saved)
        let saved = await saver.saved
        XCTAssertEqual(saved, [CGSize(width: 1206, height: 2622)])
    }

    func testLockedAccessoryAsksForProWithoutSaving() async throws {
        let saver = FakeIslandSaver()
        let model = try makeModel(saver: saver)
        model.select(.cat)
        let outcome = await model.save(isPro: false)
        XCTAssertEqual(outcome, .needsPro)
        let saved = await saver.saved
        XCTAssertTrue(saved.isEmpty)
        let proOutcome = await model.save(isPro: true)
        XCTAssertEqual(proOutcome, .saved)
    }

    func testFailedSaveIsReported() async throws {
        let saver = FakeIslandSaver()
        await saver.fail(with: ExportFailure.permission)
        let model = try makeModel(saver: saver)
        let outcome = await model.save(isPro: true)
        XCTAssertEqual(outcome, .failed)
        XCTAssertEqual(model.state, .failed(ExportFailure.permission.localizedDescription))
    }

    func testNudgeIsRememberedAndClamped() throws {
        let store = MemoryNudgeStore()
        store.values["1206x2622"] = IslandNudge(dx: 1, dy: 0, size: 1)
        let model = try makeModel(saver: FakeIslandSaver(), store: store)
        XCTAssertEqual(model.nudge.dx, 1)
        model.nudge.dy = 30
        XCTAssertEqual(model.nudge.dy, 8)
        XCTAssertEqual(store.values["1206x2622"]?.dy, 8)
        model.resetNudge()
        XCTAssertEqual(store.values["1206x2622"], .zero)
    }

    func testChoosingAnAccessoryResetsTheColour() throws {
        let model = try makeModel(saver: FakeIslandSaver())
        model.paletteIndex = 2
        model.select(.planet)
        XCTAssertEqual(model.paletteIndex, 0)
        XCTAssertEqual(model.palette, IslandAccessory.planet.palettes[0])
    }
}

/// Writes PNGs for visual review when `TEST_RUNNER_ISLAND_RENDER_DIR` is set; otherwise only checks sizes.
@MainActor final class IslandRenderTests: XCTestCase {
    private var outputDirectory: URL? {
        ProcessInfo.processInfo.environment["ISLAND_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    func testEveryAccessoryRendersOnEveryDevice() throws {
        for device in IslandGeometry.devices {
            for accessory in IslandAccessory.allCases {
                let image = try XCTUnwrap(IslandRenderer.render(base: .gradient(.dusk), accessory: accessory, palette: accessory.palettes[0],
                                                                 device: device, nudge: .zero), "\(device.id) \(accessory)")
                XCTAssertEqual(image.width, device.pixelWidth)
                XCTAssertEqual(image.height, device.pixelHeight)
            }
        }
    }

    func testWriteReviewRenders() throws {
        guard let directory = outputDirectory else { throw XCTSkip("Set TEST_RUNNER_ISLAND_RENDER_DIR to write renders") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let small = try XCTUnwrap(IslandGeometry.device(nativePixels: CGSize(width: 1179, height: 2556)))
        let large = try XCTUnwrap(IslandGeometry.device(nativePixels: CGSize(width: 1320, height: 2868)))
        // Every accessory and colour, cropped to the top of the screen, for close review.
        for accessory in IslandAccessory.allCases {
            for (index, palette) in accessory.palettes.enumerated() {
                let image = try XCTUnwrap(IslandRenderer.render(base: .black, accessory: accessory, palette: palette, device: large, nudge: .zero))
                let crop = try XCTUnwrap(image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: 900)))
                try write(withIsland(crop, device: large), to: directory.appendingPathComponent("top-\(accessory.rawValue)-\(index).png"))
            }
        }
        // Four finished wallpapers on two device sizes, plus a contact sheet.
        let picks: [(IslandAccessory, IslandBase, Int)] = [(.cat, .gradient(.dusk), 0), (.lights, .gradient(.ocean), 1),
                                                           (.planet, .black, 0), (.vines, .gradient(.aurora), 0)]
        var sheet: [CGImage] = []
        for device in [small, large] {
            for (accessory, base, palette) in picks {
                let image = try XCTUnwrap(IslandRenderer.render(base: base, accessory: accessory, palette: accessory.palettes[palette],
                                                                 device: device, nudge: .zero))
                try write(image, to: directory.appendingPathComponent("wallpaper-\(device.id)-\(accessory.rawValue).png"))
                sheet.append(try lockScreenMock(image, device: device))
            }
        }
        try write(contactSheet(sheet, columns: 4), to: directory.appendingPathComponent("contact-sheet.png"))
    }

    func testWriteComposerScreen() async throws {
        guard let directory = outputDirectory else { throw XCTSkip("Set TEST_RUNNER_ISLAND_RENDER_DIR to write renders") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let device = try XCTUnwrap(IslandGeometry.device(nativePixels: CGSize(width: 1206, height: 2622)))
        let model = IslandComposerModel(device: device, baseImage: nil, saver: FakeIslandSaver(), nudgeStore: MemoryNudgeStore(), log: { _, _ in })
        model.select(.lights)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 1900)
        let host = UIHostingController(rootView: IslandComposerScreen(model: model, isPro: false, onPro: {}).preferredColorScheme(.dark))
        window.rootViewController = host
        window.isHidden = false
        try await Task.sleep(for: .seconds(2))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        try write(XCTUnwrap(image.cgImage), to: directory.appendingPathComponent("composer.png"))
    }

    // MARK: Helpers

    /// Paints the hardware island over a render, as the person will see it on the phone.
    private func withIsland(_ image: CGImage, device: IslandDevice) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let height = CGFloat(image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let island = device.islandPixels
        let flipped = CGRect(x: island.minX, y: height - island.maxY, width: island.width, height: island.height)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.addPath(CGPath(roundedRect: flipped, cornerWidth: island.height / 2, cornerHeight: island.height / 2, transform: nil))
        context.fillPath()
        return try XCTUnwrap(context.makeImage())
    }

    /// The wallpaper under a simulated island and Lock Screen clock.
    private func lockScreenMock(_ wallpaper: CGImage, device: IslandDevice) throws -> CGImage {
        let size = device.pointSize
        let view = ZStack(alignment: .topLeading) {
            Image(decorative: wallpaper, scale: device.scale)
            Capsule().fill(.black).frame(width: device.island.width, height: device.island.height)
                .offset(x: device.island.minX, y: device.island.minY)
            LockScreenClock(compact: false).frame(width: size.width).offset(y: device.lockScreenKeepOut.minY)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 55))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return try XCTUnwrap(renderer.cgImage)
    }

    private func contactSheet(_ images: [CGImage], columns: Int) throws -> CGImage {
        let cell = CGSize(width: 460, height: 990)
        let rows = (images.count + columns - 1) / columns
        let gap: CGFloat = 30
        let width = Int(CGFloat(columns) * (cell.width + gap) + gap)
        let height = Int(CGFloat(rows) * (cell.height + gap) + gap)
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.1, green: 0.1, blue: 0.12, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for (index, image) in images.enumerated() {
            let column = index % columns
            let row = index / columns
            let scale = min(cell.width / CGFloat(image.width), cell.height / CGFloat(image.height))
            let drawn = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            let x = gap + CGFloat(column) * (cell.width + gap) + (cell.width - drawn.width) / 2
            let top = gap + CGFloat(row) * (cell.height + gap)
            context.draw(image, in: CGRect(x: x, y: CGFloat(height) - top - drawn.height, width: drawn.width, height: drawn.height))
        }
        return try XCTUnwrap(context.makeImage())
    }

    private func write(_ image: CGImage, to url: URL) throws {
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
}
