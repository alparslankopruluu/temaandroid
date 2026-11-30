import AVFoundation
import ImageIO
import XCTest
@testable import ScreenMotion

final class ExportTests: XCTestCase {
    /// The 1.0.4 layout stays reproducible: `LivePhotoCompatibility.original` depends on it.
    func testLegacyLivePhotoResourcesContainMatchingIdentifierAndTimedTrack() async throws {
        let writer = ExportWriter()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try await writer.prepare(directory, removing: nil)
        let imageURL = directory.appendingPathComponent("still.jpg")
        let movieURL = directory.appendingPathComponent("paired.mov")
        let identifier = UUID().uuidString
        let image = try Self.gray(0, width: 64, height: 96)
        do {
            try await writer.writePhoto(image, to: imageURL, identifier: identifier)
            try await writer.beginVideo(at: movieURL, size: CGSize(width: 64, height: 96), identifier: identifier)
            for frame in 0..<90 { try await writer.append(image, frame: frame) }
            try await writer.finishVideo()
            XCTAssertEqual(try Self.makerApple(imageURL)["17"] as? String, identifier)
            let asset = AVURLAsset(url: movieURL)
            let metadata = try await asset.load(.metadata)
            let identity = try XCTUnwrap(metadata.first { ($0.key as? String) == "com.apple.quicktime.content.identifier" })
            let stringValue = try await identity.load(.stringValue)
            XCTAssertEqual(stringValue, identifier)
            let keys = Set(metadata.compactMap { $0.key as? String })
            XCTAssertTrue(keys.isSuperset(of: ["com.apple.quicktime.live-photo.auto",
                                               "com.apple.quicktime.live-photo.vitality-score",
                                               "com.apple.quicktime.live-photo.vitality-scoring-version"]))
            let tracks = try await asset.loadTracks(withMediaType: .metadata)
            XCTAssertEqual(tracks.count, 1)
            let group = try XCTUnwrap(try Self.groups(asset, tracks[0]).first { $0.items.contains { ($0.key as? String) == LivePhotoMetadata.stillImageTimeKey } })
            XCTAssertEqual(CMTimeGetSeconds(group.timeRange.start), 1.5, accuracy: 0.04)
            let duration = try await asset.load(.duration)
            XCTAssertEqual(duration.seconds, 3, accuracy: 0.04)
            // The saved movie keeps its pixel size, frame rate, frame count and codec.
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            let video = try XCTUnwrap(videoTracks.first)
            let (naturalSize, frameRate, formats) = try await video.load(.naturalSize, .nominalFrameRate, .formatDescriptions)
            XCTAssertEqual(naturalSize, CGSize(width: 64, height: 96))
            XCTAssertEqual(frameRate, 30, accuracy: 0.01)
            XCTAssertEqual(formats.first.map(CMFormatDescriptionGetMediaSubType), kCMVideoCodecType_H264)
            let frameReader = try AVAssetReader(asset: asset)
            let frames = AVAssetReaderTrackOutput(track: video, outputSettings: nil)
            frameReader.add(frames)
            XCTAssertTrue(frameReader.startReading())
            var sampleCount = 0
            while let sample = frames.copyNextSampleBuffer() { sampleCount += CMSampleBufferGetNumSamples(sample) }
            XCTAssertEqual(sampleCount, 90)
            let stillSource = try XCTUnwrap(CGImageSourceCreateWithURL(imageURL as CFURL, nil))
            XCTAssertEqual(CGImageSourceGetType(stillSource) as String?, "public.jpeg")
            let still = try XCTUnwrap(CGImageSourceCreateImageAtIndex(stillSource, 0, nil))
            XCTAssertEqual(still.width, 64)
            XCTAssertEqual(still.height, 96)
            await writer.remove(directory)
        } catch {
            await writer.abort()
            await writer.remove(directory)
            throw error
        }
    }

    /// The properties the Lock Screen wallpaper recipe depends on (docs/qa/live-photo-wallpaper-motion.md).
    @MainActor
    func testWallpaperRecipeWritesCameraLayout() async throws {
        var recipe = LivePhotoRecipe.wallpaper
        recipe.size = CGSize(width: 216, height: 384)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = try await ExportService().writeLivePhoto(recipe: recipe, in: directory) { time in
            try Self.gray(Int((time * 30).rounded()) * 2, width: 216, height: 384)
        }

        // Key photo: same size as the movie, paired by MakerApple 17, and the movie's own frame at 1.5 s.
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(files.photo as CFURL, nil))
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
        XCTAssertEqual(properties[kCGImagePropertyPixelWidth as String] as? Int, 216)
        XCTAssertEqual(properties[kCGImagePropertyPixelHeight as String] as? Int, 384)
        XCTAssertEqual(try Self.makerApple(files.photo)["17"] as? String, files.identifier)
        let photoPixels = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        // Frames are grey levels 0, 2, 4 …; colour management shifts levels a little, so compare neighbours.
        let photoLevel = Self.level(photoPixels)
        XCTAssertLessThan(abs(photoLevel - 90), 20, "the key photo must show frame 45, got level \(photoLevel)")

        let asset = AVURLAsset(url: files.movie)
        let duration = try await asset.load(.duration)
        XCTAssertEqual(duration.seconds, 3, accuracy: 0.01)
        let metadata = try await asset.load(.metadata)
        let identity = try XCTUnwrap(metadata.first { ($0.key as? String) == "com.apple.quicktime.content.identifier" })
        let identityValue = try await identity.load(.stringValue)
        XCTAssertEqual(identityValue, files.identifier)

        // Video: HEVC, 30 fps, 90 frames, upright 9:16 at the requested size.
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let video = try XCTUnwrap(videoTracks.first)
        let codec = try await Self.codec(video)
        XCTAssertEqual(codec, kCMVideoCodecType_HEVC)
        let videoFormat = try await video.load(.formatDescriptions)
        let bits = videoFormat.first.flatMap { CMFormatDescriptionGetExtension($0, extensionKey: kCMFormatDescriptionExtension_BitsPerComponent) as? Int }
        XCTAssertEqual(bits ?? 8, 8, "8-bit HEVC Main; Main 10 is treated as HDR")
        let fullRange = videoFormat.first.flatMap { CMFormatDescriptionGetExtension($0, extensionKey: kCMFormatDescriptionExtension_FullRangeVideo) as? Bool }
        XCTAssertNotEqual(fullRange, true, "video-range 4:2:0 like the camera")
        let primaries = videoFormat.first.flatMap { CMFormatDescriptionGetExtension($0, extensionKey: kCMFormatDescriptionExtension_ColorPrimaries) as? String }
        XCTAssertEqual(primaries, kCMFormatDescriptionColorPrimaries_ITU_R_709_2 as String)
        let (natural, rate, transform) = try await video.load(.naturalSize, .nominalFrameRate, .preferredTransform)
        XCTAssertEqual(natural, CGSize(width: 216, height: 384))
        XCTAssertTrue(transform.isIdentity)
        XCTAssertEqual(Double(rate), 30, accuracy: 0.1)
        XCTAssertEqual(try Self.sampleTimes(asset, video).count, 90)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let frame45 = try await generator.image(at: CMTime(value: 45, timescale: 30)).image
        XCTAssertEqual(Double(Self.level(frame45)), Double(photoLevel), accuracy: 12)

        // Timed metadata: live-photo-info on every frame, still-image-time (-1) + transform at 1.5 s in 1/600.
        let tracks = try await asset.loadTracks(withMediaType: .metadata)
        XCTAssertEqual(tracks.count, 2)
        var infoTrack: AVAssetTrack?
        var stillTrack: AVAssetTrack?
        for track in tracks {
            let descriptions = try await track.load(.formatDescriptions)
            let identifiers = descriptions.flatMap { (CMMetadataFormatDescriptionGetIdentifiers($0) as? [String]) ?? [] }
            if identifiers.contains("mdta/\(LivePhotoMetadata.infoKey)") { infoTrack = track }
            if identifiers.contains("mdta/\(LivePhotoMetadata.stillImageTimeKey)") {
                XCTAssertTrue(identifiers.contains("mdta/\(LivePhotoMetadata.stillImageTransformKey)"))
                stillTrack = track
            }
        }
        let info = try XCTUnwrap(infoTrack)
        let infoTimes = try Self.sampleTimes(asset, info)
        XCTAssertEqual(infoTimes.count, 90)
        XCTAssertEqual(infoTimes.first?.seconds ?? -1, 0, accuracy: 0.001)
        let still = try XCTUnwrap(stillTrack)
        let timescale = try await still.load(.naturalTimeScale)
        XCTAssertEqual(timescale, 600)
        let group = try XCTUnwrap(try Self.groups(asset, still).first)
        XCTAssertEqual(group.timeRange.start.seconds, 1.5, accuracy: 0.001)
        let stillValue = try XCTUnwrap(group.items.first { ($0.key as? String) == LivePhotoMetadata.stillImageTimeKey })
        let number = try await stillValue.load(.numberValue)
        XCTAssertEqual(number?.intValue, -1)
    }

    /// The 1.0.5 save path for scenes, pixel scenes and the user's clips defaults to the wallpaper recipe.
    @MainActor
    func testShippedRecipeIsTheWallpaperRecipe() {
        XCTAssertEqual(LivePhotoCompatibility.standard.recipe, .wallpaper)
        XCTAssertEqual(LivePhotoCompatibility.original.recipe, .legacy104)
        let recipe = LivePhotoRecipe.wallpaper
        XCTAssertEqual(recipe.codec, .hevc)
        XCTAssertTrue(recipe.wallpaperTracks)
        XCTAssertEqual(recipe.frameRate, 30)
        XCTAssertEqual(recipe.duration, 3)
        XCTAssertEqual(recipe.stillTime, 1.5)
        XCTAssertEqual(recipe.size, CGSize(width: 1080, height: 1920))
        XCTAssertEqual(ExportService.size, recipe.size)
        XCTAssertLessThanOrEqual(max(recipe.size.width, recipe.size.height), 1920, "larger movies lose Lock Screen motion")
        XCTAssertGreaterThanOrEqual(recipe.stillTime, 0.5, "a key photo in the first 0.33 s loses Lock Screen motion")
    }

    /// Every compatibility version writes a valid, paired Live Photo with its own codec, timing and metadata.
    @MainActor
    func testEveryCompatibilityVersionWritesItsLayout() async throws {
        let expectations: [LivePhotoCompatibility: (codec: FourCharCode, frames: Int, still: Double, tracks: Int, cameraKeys: Bool)] = [
            .standard: (kCMVideoCodecType_HEVC, 90, 1.5, 2, true),
            .short: (kCMVideoCodecType_H264, 28, 0.5, 2, false),
            .original: (kCMVideoCodecType_H264, 90, 1.5, 1, true),
        ]
        for compatibility in LivePhotoCompatibility.allCases {
            let expected = try XCTUnwrap(expectations[compatibility])
            var recipe = compatibility.recipe
            recipe.size = CGSize(width: 216, height: 384)
            let files = try await Self.write(recipe)
            defer { try? FileManager.default.removeItem(at: files.movie.deletingLastPathComponent()) }
            XCTAssertEqual(try Self.makerApple(files.photo)["17"] as? String, files.identifier, "\(compatibility)")
            let asset = AVURLAsset(url: files.movie)
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            let video = try XCTUnwrap(videoTracks.first)
            let codec = try await Self.codec(video)
            XCTAssertEqual(codec, expected.codec, "\(compatibility)")
            XCTAssertEqual(try Self.sampleTimes(asset, video).count, expected.frames, "\(compatibility)")
            let duration = try await asset.load(.duration)
            XCTAssertEqual(duration.seconds, Double(expected.frames) / 30, accuracy: 0.01, "\(compatibility)")
            let metadataTracks = try await asset.loadTracks(withMediaType: .metadata)
            XCTAssertEqual(metadataTracks.count, expected.tracks, "\(compatibility)")
            var stillStart: Double?
            for track in metadataTracks {
                for group in try Self.groups(asset, track) where group.items.contains(where: { ($0.key as? String) == LivePhotoMetadata.stillImageTimeKey }) {
                    stillStart = group.timeRange.start.seconds
                }
            }
            XCTAssertEqual(try XCTUnwrap(stillStart, "\(compatibility)"), expected.still, accuracy: 0.001, "\(compatibility)")
            let metadata = try await asset.load(.metadata)
            let keys = Set(metadata.compactMap { $0.key as? String })
            XCTAssertTrue(keys.contains("com.apple.quicktime.content.identifier"))
            XCTAssertEqual(keys.contains("com.apple.quicktime.live-photo.vitality-score"), expected.cameraKeys, "\(compatibility)")
        }
    }

    /// The optional donor path copies a camera movie's timed metadata onto the export and adopts its timing.
    @MainActor
    func testDonorMetadataIsCopiedOntoFrames() async throws {
        // Stand-in donor: any Live Photo movie with the camera tracks; a real camera capture replaces it.
        var donorRecipe = LivePhotoRecipe.wallpaper
        donorRecipe.size = CGSize(width: 216, height: 384)
        donorRecipe.frameCount = 60
        donorRecipe.stillFrame = 40
        let donorFiles = try await Self.write(donorRecipe)
        defer { try? FileManager.default.removeItem(at: donorFiles.movie.deletingLastPathComponent()) }
        let donor = try await LivePhotoDonor(url: donorFiles.movie)
        XCTAssertEqual(donor.frameRate, 30)
        XCTAssertEqual(donor.frameCount, 60)
        XCTAssertEqual(donor.stillFrame, 40)
        XCTAssertEqual(donor.tracks.count, 2)

        var recipe = LivePhotoRecipe.wallpaper.matching(donor)
        recipe.size = CGSize(width: 216, height: 384)
        let files = try await Self.write(recipe)
        defer { try? FileManager.default.removeItem(at: files.movie.deletingLastPathComponent()) }
        let asset = AVURLAsset(url: files.movie)
        let tracks = try await asset.loadTracks(withMediaType: .metadata)
        XCTAssertEqual(tracks.count, 2)
        var counts: [Int] = []
        var stillStart: Double?
        for track in tracks {
            let groups = try Self.groups(asset, track)
            counts.append(groups.count)
            if let still = groups.first(where: { $0.items.contains { ($0.key as? String) == LivePhotoMetadata.stillImageTimeKey } }) {
                stillStart = still.timeRange.start.seconds
            }
        }
        XCTAssertEqual(counts.sorted(), [1, 60])
        XCTAssertEqual(try XCTUnwrap(stillStart), 40.0 / 30, accuracy: 0.002)
    }

    /// Writes real outputs for inspection when LIVEPHOTO_DUMP names a folder (pass TEST_RUNNER_LIVEPHOTO_DUMP to xcodebuild) (skipped otherwise).
    @MainActor
    func testDumpRealOutputs() async throws {
        guard let path = ProcessInfo.processInfo.environment["LIVEPHOTO_DUMP"] else { throw XCTSkip("LIVEPHOTO_DUMP not set") }
        let root = URL(fileURLWithPath: path, isDirectory: true)
        let themes = ThemeCatalog.bundled.themes
        let midnight = try XCTUnwrap(themes.first { $0.id == "midnight" })
        let pixel = try XCTUnwrap(themes.first { $0.id == "pixel-koi" })
        let clip = try XCTUnwrap(themes.first { $0.id == "neon-rain" }?.loopResource)
        for (name, recipe) in [("before", LivePhotoRecipe.legacy104), ("after", LivePhotoRecipe.wallpaper)] {
            let clipSource = VideoFrameSource(url: clip, start: 1, zoom: 1, style: 0, fit: true, size: recipe.size)
            let sources: [(String, (Double) async throws -> CGImage?)] = [
                ("midnight", try await ExportService.frames(theme: midnight, configuration: SceneConfiguration(), size: recipe.size)),
                ("pixel-koi", try await ExportService.frames(theme: pixel, configuration: SceneConfiguration(), size: recipe.size)),
                ("clip", { time in try await clipSource.frame(at: time) })
            ]
            for (label, frame) in sources {
                let directory = root.appendingPathComponent("\(name)-\(label)", isDirectory: true)
                try? FileManager.default.removeItem(at: directory)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                _ = try await ExportService().writeLivePhoto(recipe: recipe, in: directory, frame: frame)
            }
        }
    }

    // MARK: Helpers

    @MainActor
    private static func write(_ recipe: LivePhotoRecipe) async throws -> LivePhotoFiles {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let width = Int(recipe.size.width)
        let height = Int(recipe.size.height)
        let rate = Double(recipe.frameRate)
        return try await ExportService().writeLivePhoto(recipe: recipe, in: directory) { time in
            try gray(Int((time * rate).rounded()) * 2, width: width, height: height)
        }
    }

    private static func gray(_ level: Int, width: Int, height: Int) throws -> CGImage {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw ExportFailure.encoding }
        let value = CGFloat(min(255, max(0, level))) / 255
        context.setFillColor(red: value, green: value, blue: value, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else { throw ExportFailure.encoding }
        return image
    }

    /// The green level of the centre pixel, in sRGB-ish device space.
    private static func level(_ image: CGImage) -> Int {
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
            let center = CGRect(x: -CGFloat(image.width) / 2, y: -CGFloat(image.height) / 2, width: CGFloat(image.width), height: CGFloat(image.height))
            context.draw(image, in: center)
        }
        return Int(pixel[1])
    }

    private static func makerApple(_ url: URL) throws -> [String: Any] {
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
        return try XCTUnwrap(properties[kCGImagePropertyMakerAppleDictionary as String] as? [String: Any])
    }

    private static func codec(_ track: AVAssetTrack) async throws -> FourCharCode? {
        let descriptions = try await track.load(.formatDescriptions)
        return descriptions.first.map { CMFormatDescriptionGetMediaSubType($0) }
    }

    private static func sampleTimes(_ asset: AVAsset, _ track: AVAssetTrack) throws -> [CMTime] {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var times: [CMTime] = []
        while let sample = output.copyNextSampleBuffer() {
            if CMSampleBufferGetNumSamples(sample) > 0 { times.append(CMSampleBufferGetPresentationTimeStamp(sample)) }
        }
        return times
    }

    private static func groups(_ asset: AVAsset, _ track: AVAssetTrack) throws -> [AVTimedMetadataGroup] {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        let adaptor = AVAssetReaderOutputMetadataAdaptor(assetReaderTrackOutput: output)
        XCTAssertTrue(reader.startReading())
        var groups: [AVTimedMetadataGroup] = []
        while let group = adaptor.nextTimedMetadataGroup() { if !group.items.isEmpty { groups.append(group) } }
        return groups
    }
}
