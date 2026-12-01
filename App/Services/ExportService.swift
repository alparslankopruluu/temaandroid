import AVFoundation
import CoreImage
import ImageIO
import Observation
import Photos
import UIKit
import UniformTypeIdentifiers
import VideoToolbox

/// Every save becomes something iOS can use as a moving wallpaper: a Live Photo, or the still a Spatial Scene
/// needs on iOS 26. Plain video was removed because iOS cannot set a video as wallpaper.
/// Files remain available for sharing until the next export or the OS purges temporary storage.
enum ExportFormat: String, Sendable {
    case still, livePhoto
}

enum ExportFailure: LocalizedError {
    case busy, permission, renderer, storage, encoding, cancelled

    /// A short analytics label; unknown errors keep their domain so new failure modes stay visible.
    static func reason(_ error: Error) -> String {
        if let failure = error as? ExportFailure { return "\(failure)" }
        let nsError = error as NSError
        return "\(nsError.domain):\(nsError.code)"
    }
    var errorDescription: String? {
        let key: String
        switch self {
        case .busy: key = "export.error.busy"
        case .permission: key = "export.error.permission"
        case .renderer: key = "export.error.renderer"
        case .storage: key = "export.error.storage"
        case .encoding: key = "export.error.encoding"
        case .cancelled: key = "export.error.cancelled"
        }
        return NSLocalizedString(key, comment: "")
    }
}

/// Which Live Photo layout a save uses. `.standard` is the default; the alternates let the app re-save a scene
/// in a "compatibility version" when iOS refuses motion, and record which one worked.
/// Research, sources and confidence: docs/qa/live-photo-wallpaper-motion.md.
enum LivePhotoCompatibility: String, CaseIterable, Sendable {
    /// Camera layout: 3 s HEVC 8-bit video-range at 30 fps, key photo 1.5 s in and identical to that frame,
    /// HEIC still, `live-photo-info` on every frame, `still-image-time` (-1) + identity transform at 1/600 s,
    /// and the camera's top-level keys.
    case standard
    /// Video2LivePhoto-style timing that users report working: 1080×1920 H.264, about 0.93 s (28 frames at
    /// 30 fps), key photo at 0.5 s, only the content identifier at top level, same camera timed metadata.
    case short
    /// Exactly what 1.0.4 saved (H.264, JPEG, only a still-image-time track). iOS refused motion for it;
    /// kept as the control and for anyone whose device accepts it.
    case original

    var recipe: LivePhotoRecipe {
        switch self {
        case .standard: return .wallpaper
        case .short: return LivePhotoRecipe(codec: .h264, frameCount: 28, stillFrame: 15, cameraTopLevelKeys: false)
        case .original: return .legacy104
        }
    }
}

/// How a Live Photo pair is written. Use `LivePhotoCompatibility` to pick one.
struct LivePhotoRecipe: Sendable, Equatable {
    enum Codec: String, Sendable { case h264, hevc }
    enum StillFormat: String, Sendable { case jpeg, heic }

    var size = CGSize(width: 1080, height: 1920)
    var codec = Codec.hevc
    var stillFormat = StillFormat.heic
    var frameRate: Int32 = 30
    var frameCount = 90
    /// The movie frame the key photo shows; the Lock Screen plays the clip up to it and settles there.
    var stillFrame = 45
    /// The camera's timed metadata: `live-photo-info` per frame plus `still-image-time` (-1) with the
    /// still transform at 1/600 s. Without it the Lock Screen reports "Motion Not Available".
    var wallpaperTracks = true
    /// 1.0.4's `still-image-time` (int8 0) track written in the 1/30 s timescale.
    var legacyStillTrack = false
    /// `live-photo.auto` and the vitality keys the camera writes next to the content identifier.
    var cameraTopLevelKeys = true
    /// Copies the timed metadata tracks of a genuine camera Live Photo (`LivePhotoDonor`) instead of the
    /// built-in `LivePhotoMetadata` samples. Match frame rate, length and key frame to the donor (`matching`).
    var donor: URL?

    var duration: Double { Double(frameCount) / Double(frameRate) }
    var stillTime: Double { Double(stillFrame) / Double(frameRate) }

    /// The recipe the app saves since 1.0.5: 3 s HEVC at 30 fps, key photo 1.5 s in and identical to
    /// that frame, HEIC still, and the camera's wallpaper metadata tracks.
    static let wallpaper = LivePhotoRecipe()
    /// What 1.0.4 saved: H.264, JPEG, only a still-image-time track. iOS refused it as a moving wallpaper.
    static let legacy104 = LivePhotoRecipe(codec: .h264, stillFormat: .jpeg, wallpaperTracks: false, legacyStillTrack: true)

    /// This recipe with the donor's timed metadata and its frame rate, frame count and key-frame position.
    func matching(_ donor: LivePhotoDonor) -> LivePhotoRecipe {
        var recipe = self
        recipe.donor = donor.url
        recipe.frameRate = donor.frameRate
        recipe.frameCount = donor.frameCount
        recipe.stillFrame = donor.stillFrame
        return recipe
    }
}

/// The still and movie of one Live Photo, written but not yet saved.
struct LivePhotoFiles: Sendable {
    let photo: URL
    let movie: URL
    let identifier: String
}

@MainActor @Observable final class ExportService {
    private(set) var progress = 0.0
    private(set) var isExporting = false
    private var cancelled = false
    private var previousDirectory: URL?

    func cancel() { cancelled = true }

    func export(theme: Theme, configuration: SceneConfiguration, format: ExportFormat,
                compatibility: LivePhotoCompatibility = .standard) async throws -> URL {
        let recipe = compatibility.recipe
        let frame = try await Self.frames(theme: theme, configuration: configuration, size: recipe.size)
        if format == .still { return try await writeStill(frame) }
        return try await saveLivePhoto(recipe: recipe, frame: frame)
    }

    /// Turns three seconds of the user's own clip, starting at `start`, into a Live Photo.
    func exportClip(_ url: URL, start: Double, fit: Bool = false, compatibility: LivePhotoCompatibility = .standard) async throws -> URL {
        let recipe = compatibility.recipe
        let source = VideoFrameSource(url: url, start: start, zoom: 1, style: 0, fit: fit, size: recipe.size)
        return try await saveLivePhoto(recipe: recipe) { time in try await source.frame(at: time) }
    }

    static let size = LivePhotoRecipe.wallpaper.size

    /// Frames for a scene at `size`: its bundled loop when it has one, else the deterministic renderer.
    static func frames(theme: Theme, configuration: SceneConfiguration, size: CGSize) async throws -> (Double) async throws -> CGImage? {
        if let loop = theme.loopResource {
            let source = VideoFrameSource(url: loop, start: 0, zoom: configuration.zoom, style: configuration.style, size: size)
            return { time in try await source.frame(at: time) }
        }
        guard await SceneFrameRenderer.prepare(theme: theme) else { throw ExportFailure.renderer }
        return { time in
            autoreleasepool {
                SceneFrameRenderer.image(theme: theme, configuration: configuration, size: size, time: time)?.cgImage
            }
        }
    }

    /// Writes the pair for `recipe` and saves it to Photos as one Live Photo. Returns the key photo.
    func saveLivePhoto(recipe: LivePhotoRecipe, frame: (Double) async throws -> CGImage?) async throws -> URL {
        try await run { directory in
            let files = try await self.writeLivePhoto(recipe: recipe, in: directory, frame: frame)
            try self.checkCancellation()
            // PhotoKit commits atomically. Once submitted, cancellation cannot claim the save was undone.
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, fileURL: files.photo, options: nil)
                request.addResource(with: .pairedVideo, fileURL: files.movie, options: nil)
            }
            return files.photo
        }
    }

    /// Encodes the still and movie into `directory` without touching Photos (tests and the lab use it).
    func writeLivePhoto(recipe: LivePhotoRecipe, in directory: URL, frame: (Double) async throws -> CGImage?) async throws -> LivePhotoFiles {
        let writer = ExportWriter()
        let identifier = UUID().uuidString
        let movie = directory.appendingPathComponent("ScreenMotion.mov")
        do {
            try await writer.beginVideo(at: movie, size: recipe.size, identifier: identifier, recipe: recipe)
            var still: CGImage?
            for index in 0..<recipe.frameCount {
                try checkCancellation()
                guard let rendered = try await frame(Double(index) / Double(recipe.frameRate)) else { throw ExportFailure.renderer }
                if index == recipe.stillFrame { still = rendered }
                try await writer.append(rendered, frame: index)
                progress = Double(index + 1) / Double(recipe.frameCount) * 0.9
            }
            try await writer.finishVideo()
            guard let still else { throw ExportFailure.renderer }
            // The key photo is the movie's own frame at the still time, at the movie's size.
            let photo = try await writer.writePhoto(still, to: directory.appendingPathComponent("ScreenMotion"), identifier: identifier,
                                                    format: recipe.stillFormat, size: recipe.size)
            return LivePhotoFiles(photo: photo, movie: movie, identifier: identifier)
        } catch {
            await writer.abort()
            throw error
        }
    }

    private func writeStill(_ frame: (Double) async throws -> CGImage?) async throws -> URL {
        try await run { directory in
            guard let image = try await frame(0) else { throw ExportFailure.renderer }
            let photo = try await ExportWriter().writePhoto(image, to: directory.appendingPathComponent("ScreenMotion"), identifier: nil)
            try self.checkCancellation()
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: photo, options: nil)
            }
            return photo
        }
    }

    /// Shared permission, busy, cancellation and temporary-folder handling for every save.
    private func run(_ body: (URL) async throws -> URL) async throws -> URL {
        guard !isExporting else { throw ExportFailure.busy }
        isExporting = true
        cancelled = false
        progress = 0
        defer { isExporting = false }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw ExportFailure.permission }
        try checkCancellation()
        let writer = ExportWriter()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("screenmotion-\(UUID().uuidString)", isDirectory: true)
        var committed = false
        defer {
            if !committed { Task { await writer.remove(directory) } }
        }
        do {
            try await writer.prepare(directory, removing: previousDirectory)
            previousDirectory = nil
            let result = try await body(directory)
            committed = true
            previousDirectory = directory
            progress = 1
            return result
        } catch {
            if error is CancellationError { throw ExportFailure.cancelled }
            throw error
        }
    }

    private func checkCancellation() throws {
        if cancelled || Task.isCancelled { throw ExportFailure.cancelled }
    }
}

/// Reads exact frames from a movie and fills the export canvas, so loops and user clips share the Live Photo writer.
actor VideoFrameSource {
    private let url: URL
    private let start: Double
    private let zoom: Double
    private let style: Int
    /// Fit keeps the whole frame over a blurred fill of itself, so landscape clips are not cropped.
    private let fit: Bool
    private let target: CGSize
    private var generator: AVAssetImageGenerator?
    private var duration: Double = 0
    private let context = CIContext(options: [.cacheIntermediates: false])

    init(url: URL, start: Double, zoom: Double, style: Int, fit: Bool = false, size: CGSize = LivePhotoRecipe.wallpaper.size) {
        self.url = url
        self.start = max(0, start)
        self.zoom = max(1, zoom)
        self.style = style
        self.fit = fit
        self.target = size
    }

    func frame(at time: Double) async throws -> CGImage? {
        let generator = try await prepared()
        // Loops are seamless, so wrapping keeps a short source valid for the full clip.
        let offset = duration > 0 ? (start + time).truncatingRemainder(dividingBy: duration) : start + time
        let (image, _) = try await generator.image(at: CMTime(seconds: offset, preferredTimescale: 600))
        return fill(image)
    }

    private func prepared() async throws -> AVAssetImageGenerator {
        if let generator { return generator }
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard !tracks.isEmpty else { throw ExportFailure.renderer }
        duration = try await asset.load(.duration).seconds
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = CGSize(width: 2160, height: 2160)
        self.generator = generator
        return generator
    }

    private func fill(_ image: CGImage) -> CGImage? {
        var input = CIImage(cgImage: image)
        if style != 0 {
            let filter = CIFilter(name: "CITemperatureAndTint")
            filter?.setValue(input, forKey: kCIInputImageKey)
            filter?.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            filter?.setValue(CIVector(x: style == 1 ? 8200 : 4800, y: 0), forKey: "inputTargetNeutral")
            input = filter?.outputImage ?? input
        }
        let canvas = CGRect(origin: .zero, size: target)
        let filled = Self.centered(input, scale: max(target.width / input.extent.width, target.height / input.extent.height) * zoom, in: canvas)
        guard fit else { return context.createCGImage(filled, from: canvas) }
        let backdrop = filled.clampedToExtent().applyingGaussianBlur(sigma: 40).cropped(to: canvas)
            .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: -0.12])
        let whole = Self.centered(input, scale: min(target.width / input.extent.width, target.height / input.extent.height), in: canvas)
        return context.createCGImage(whole.composited(over: backdrop), from: canvas)
    }
}

extension VideoFrameSource {
    /// Scales `image` and moves its centre onto the centre of `canvas`.
    static func centered(_ image: CIImage, scale: CGFloat, in canvas: CGRect) -> CIImage {
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return scaled.transformed(by: CGAffineTransform(translationX: canvas.midX - scaled.extent.midX, y: canvas.midY - scaled.extent.midY))
    }
}

/// Serializes file IO, pixel conversion and AVFoundation encoding away from the main actor.
actor ExportWriter {
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var infoInput: AVAssetWriterInput?
    private var donorInputs: [(AVAssetWriterInput, LivePhotoDonor.Track)] = []
    private var recipe = LivePhotoRecipe.legacy104
    private var size = CGSize.zero

    func prepare(_ directory: URL, removing oldDirectory: URL?) throws {
        if let oldDirectory { remove(oldDirectory) }
        let values = try FileManager.default.temporaryDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let bytes = values.volumeAvailableCapacityForImportantUsage, bytes < 150_000_000 { throw ExportFailure.storage }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func remove(_ directory: URL) { try? FileManager.default.removeItem(at: directory) }

    /// Writes `image` at `url` with the extension of the format actually used and returns that URL.
    /// HEIC falls back to JPEG where the encoder is missing (some simulators).
    @discardableResult
    func writePhoto(_ image: CGImage, to url: URL, identifier: String?, format: LivePhotoRecipe.StillFormat = .jpeg,
                    size: CGSize? = nil) throws -> URL {
        var image = image
        if let size, image.width != Int(size.width) || image.height != Int(size.height) {
            image = try Self.redraw(image, size: size)
        }
        var metadata: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: format == .heic ? 0.92 : 0.96]
        if let identifier { metadata[kCGImagePropertyMakerAppleDictionary] = ["17": identifier] }
        let base = url.pathExtension.isEmpty ? url : url.deletingPathExtension()
        let candidates: [(UTType, String)] = format == .heic ? [(.heic, "heic"), (.jpeg, "jpg")] : [(.jpeg, "jpg")]
        for (type, fileExtension) in candidates {
            let target = base.appendingPathExtension(fileExtension)
            guard let destination = CGImageDestinationCreateWithURL(target as CFURL, type.identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(destination, image, metadata as CFDictionary)
            if CGImageDestinationFinalize(destination) { return target }
            try? FileManager.default.removeItem(at: target)
        }
        throw ExportFailure.storage
    }

    func beginVideo(at url: URL, size: CGSize, identifier: String?, recipe: LivePhotoRecipe = .legacy104) async throws {
        var donor: LivePhotoDonor?
        if let donorURL = recipe.donor { donor = try await LivePhotoDonor(url: donorURL) }
        self.recipe = recipe
        self.size = size
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let stored = size
        var compression: [String: Any] = [AVVideoAverageBitRateKey: recipe.codec == .hevc ? 12_000_000 : 8_000_000]
        if recipe.codec == .hevc {
            // 8-bit Main: from RGB buffers the encoder otherwise picks Main 10, which Photos treats as HDR.
            compression[AVVideoProfileLevelKey] = kVTProfileLevel_HEVC_Main_AutoLevel as String
            compression[AVVideoExpectedSourceFrameRateKey] = Int(recipe.frameRate)
            compression[AVVideoMaxKeyFrameIntervalKey] = Int(recipe.frameRate)
            compression[AVVideoAllowFrameReorderingKey] = false
        }
        var settings: [String: Any] = [
            AVVideoCodecKey: recipe.codec == .hevc ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
            AVVideoWidthKey: Int(stored.width), AVVideoHeightKey: Int(stored.height),
            AVVideoCompressionPropertiesKey: compression
        ]
        if recipe.wallpaperTracks {
            settings[AVVideoColorPropertiesKey] = [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ]
        }
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else { throw ExportFailure.encoding }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        // The wallpaper recipe hands the encoder video-range 4:2:0, as the camera records; RGB buffers make
        // VideoToolbox write full-range video.
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: recipe.wallpaperTracks ? kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange : kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: Int(stored.width),
            kCVPixelBufferHeightKey as String: Int(stored.height),
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ])
        guard writer.canAdd(input) else { throw ExportFailure.encoding }
        writer.add(input)
        var stillInput: AVAssetWriterInput?
        var legacyAdaptor: AVAssetWriterInputMetadataAdaptor?
        if let identifier {
            writer.metadata = [Self.contentIdentifier(identifier)] + (recipe.cameraTopLevelKeys ? Self.cameraTopLevelMetadata : [])
            if let donor, recipe.wallpaperTracks {
                donorInputs = []
                for track in donor.tracks {
                    let metadataInput = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: track.format)
                    metadataInput.expectsMediaDataInRealTime = false
                    guard writer.canAdd(metadataInput) else { throw ExportFailure.encoding }
                    writer.add(metadataInput)
                    metadataInput.addTrackAssociation(withTrackOf: input, type: AVAssetTrack.AssociationType.metadataReferent.rawValue)
                    donorInputs.append((metadataInput, track))
                }
            } else if recipe.wallpaperTracks {
                let info = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: try LivePhotoMetadata.infoFormat)
                let still = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: try LivePhotoMetadata.stillFormat)
                for metadataInput in [info, still] {
                    metadataInput.expectsMediaDataInRealTime = false
                    guard writer.canAdd(metadataInput) else { throw ExportFailure.encoding }
                    writer.add(metadataInput)
                }
                // Like the camera, the metadata tracks describe the video track (`tref cdsc`).
                info.addTrackAssociation(withTrackOf: input, type: AVAssetTrack.AssociationType.metadataReferent.rawValue)
                still.addTrackAssociation(withTrackOf: input, type: AVAssetTrack.AssociationType.metadataReferent.rawValue)
                infoInput = info
                stillInput = still
            } else if recipe.legacyStillTrack {
                var description: CMFormatDescription?
                let specification: [String: Any] = [
                    kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String: "mdta/com.apple.quicktime.still-image-time",
                    kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String: "com.apple.metadata.datatype.int8"
                ]
                guard CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: kCFAllocatorDefault, metadataType: kCMMetadataFormatType_Boxed, metadataSpecifications: [specification] as CFArray, formatDescriptionOut: &description) == noErr,
                      let description else { throw ExportFailure.encoding }
                let metadataInput = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: description)
                guard writer.canAdd(metadataInput) else { throw ExportFailure.encoding }
                writer.add(metadataInput)
                stillInput = metadataInput
                legacyAdaptor = AVAssetWriterInputMetadataAdaptor(assetWriterInput: metadataInput)
            }
        }
        guard writer.startWriting() else { throw writer.error ?? ExportFailure.encoding }
        writer.startSession(atSourceTime: .zero)
        self.writer = writer
        self.input = input
        self.adaptor = adaptor
        for (metadataInput, track) in donorInputs where !track.perFrame {
            // Single samples: the still marker goes to the key frame, anything else covers the clip.
            let duration = CMTime(value: Int64(recipe.frameCount), timescale: recipe.frameRate)
            let time = track.isStill ? CMTime(value: Int64(recipe.stillFrame) * 600 / Int64(recipe.frameRate), timescale: 600) : .zero
            let sample = try LivePhotoDonor.retimed(track.samples[0], at: time, duration: track.isStill ? CMTime(value: 1, timescale: 600) : duration)
            guard metadataInput.append(sample) else { throw writer.error ?? ExportFailure.encoding }
            metadataInput.markAsFinished()
        }
        if let stillInput, recipe.wallpaperTracks {
            // In the 1/600 timescale the writer keeps the edit that places the sample at the still time;
            // in the video's own timescale it can drop it and the still lands at 0 s, which the Lock Screen rejects.
            let time = CMTime(value: Int64(recipe.stillFrame) * 600 / Int64(recipe.frameRate), timescale: 600)
            guard stillInput.append(try LivePhotoMetadata.stillSample(at: time)) else { throw writer.error ?? ExportFailure.encoding }
            stillInput.markAsFinished()
        } else if let stillInput, let legacyAdaptor {
            let still = AVMutableMetadataItem()
            still.keySpace = .quickTimeMetadata
            still.key = "com.apple.quicktime.still-image-time" as NSString
            still.value = NSNumber(value: Int8(0))
            still.dataType = "com.apple.metadata.datatype.int8"
            let range = CMTimeRange(start: CMTime(value: Int64(recipe.stillFrame), timescale: recipe.frameRate), duration: CMTime(value: 1, timescale: recipe.frameRate))
            guard legacyAdaptor.append(AVTimedMetadataGroup(items: [still], timeRange: range)) else { throw ExportFailure.encoding }
            stillInput.markAsFinished()
        }
    }

    func append(_ image: CGImage, frame: Int) async throws {
        guard let writer, let input, let adaptor else { throw ExportFailure.encoding }
        try await waitUntilReady(input, writer)
        guard let pool = adaptor.pixelBufferPool else { throw ExportFailure.encoding }
        var possibleBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &possibleBuffer) == kCVReturnSuccess, let buffer = possibleBuffer else { throw ExportFailure.storage }
        if recipe.wallpaperTracks {
            let stored = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
            var source = CIImage(cgImage: image)
            source = source.transformed(by: CGAffineTransform(scaleX: stored.width / source.extent.width, y: stored.height / source.extent.height))
            Self.yuvContext.render(source, to: buffer, bounds: CGRect(origin: .zero, size: stored), colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            CVBufferSetAttachment(buffer, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
            CVBufferSetAttachment(buffer, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
            CVBufferSetAttachment(buffer, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
        } else {
            try Self.drawRGB(image, into: buffer, size: size)
        }
        let time = CMTime(value: Int64(frame), timescale: recipe.frameRate)
        guard adaptor.append(buffer, withPresentationTime: time) else { throw writer.error ?? ExportFailure.encoding }
        for (metadataInput, track) in donorInputs where track.perFrame {
            try await waitUntilReady(metadataInput, writer)
            let sample = try LivePhotoDonor.retimed(track.samples[min(frame, track.samples.count - 1)], at: time,
                                                    duration: CMTime(value: 1, timescale: recipe.frameRate))
            guard metadataInput.append(sample) else { throw writer.error ?? ExportFailure.encoding }
        }
        if let infoInput {
            try await waitUntilReady(infoInput, writer)
            let sample = try LivePhotoMetadata.infoSample(at: time, duration: CMTime(value: 1, timescale: recipe.frameRate))
            guard infoInput.append(sample) else { throw writer.error ?? ExportFailure.encoding }
        }
    }

    func finishVideo() async throws {
        guard let writer, let input else { throw ExportFailure.encoding }
        input.markAsFinished()
        infoInput?.markAsFinished()
        for (metadataInput, track) in donorInputs where track.perFrame { metadataInput.markAsFinished() }
        writer.endSession(atSourceTime: CMTime(value: Int64(recipe.frameCount), timescale: recipe.frameRate))
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? ExportFailure.encoding }
    }

    func abort() { writer?.cancelWriting() }

    private func waitUntilReady(_ input: AVAssetWriterInput, _ writer: AVAssetWriter) async throws {
        var attempts = 0
        while !input.isReadyForMoreMediaData {
            guard writer.status == .writing, attempts < 500 else { throw writer.error ?? ExportFailure.encoding }
            try await Task.sleep(for: .milliseconds(10))
            attempts += 1
        }
    }

    private static let yuvContext = CIContext(options: [.cacheIntermediates: false])

    private static func drawRGB(_ image: CGImage, into buffer: CVPixelBuffer, size: CGSize) throws {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) else {
            throw ExportFailure.encoding
        }
        context.draw(image, in: CGRect(origin: .zero, size: size))
    }

    private static func redraw(_ image: CGImage, size: CGSize) throws -> CGImage {
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw ExportFailure.encoding }
        context.draw(image, in: CGRect(origin: .zero, size: size))
        guard let result = context.makeImage() else { throw ExportFailure.encoding }
        return result
    }

    private static func contentIdentifier(_ identifier: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.keySpace = .quickTimeMetadata
        item.key = "com.apple.quicktime.content.identifier" as NSString
        item.value = identifier as NSString
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        return item
    }

    /// Keys an iPhone camera writes on every Live Photo movie next to the content identifier, with the data types
    /// AVMetadataIdentifiers.h gives (UInt8 auto flag, Float32 score of 0…1, UInt32 scoring version). The header
    /// says apps should show an auto Live Photo's motion only when its score is at least 0.5.
    private static var cameraTopLevelMetadata: [AVMetadataItem] {
        func item(_ key: String, _ value: NSNumber, _ type: CFString) -> AVMetadataItem {
            let item = AVMutableMetadataItem()
            item.keySpace = .quickTimeMetadata
            item.key = key as NSString
            item.value = value
            item.dataType = type as String
            return item
        }
        return [
            item("com.apple.quicktime.live-photo.auto", NSNumber(value: UInt8(1)), kCMMetadataBaseDataType_UInt8),
            item("com.apple.quicktime.live-photo.vitality-score", NSNumber(value: Float(1)), kCMMetadataBaseDataType_Float32),
            item("com.apple.quicktime.live-photo.vitality-scoring-version", NSNumber(value: UInt32(4)), kCMMetadataBaseDataType_UInt32),
        ]
    }
}

/// The timed metadata tracks of a genuine camera Live Photo, read from a movie that holds them (the app bundle's
/// `LivePhotoDonor.mov`, made from an unmodified camera capture with only its metadata tracks kept). Each export
/// copies them into its own movie, retimed onto its frames, as working converters do with a camera reference.
/// Immutable after `init`; its sample buffers are only read and copied with new timing, so sharing it is safe.
final class LivePhotoDonor: @unchecked Sendable {
    struct Track {
        let format: CMFormatDescription
        let samples: [CMSampleBuffer]
        let identifiers: [String]
        var isStill: Bool { identifiers.contains("mdta/\(LivePhotoMetadata.stillImageTimeKey)") }
        var perFrame: Bool { samples.count > 1 }
    }

    static var bundled: URL? { Bundle.main.url(forResource: "LivePhotoDonor", withExtension: "mov") }

    let url: URL
    let tracks: [Track]
    let frameRate: Int32
    let frameCount: Int
    let stillFrame: Int

    init(url: URL) async throws {
        self.url = url
        let asset = AVURLAsset(url: url)
        var tracks: [Track] = []
        var perFrameTimes: [CMTime] = []
        var stillTime: CMTime?
        for track in try await asset.loadTracks(withMediaType: .metadata) {
            guard let format = try await track.load(.formatDescriptions).first else { continue }
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
            reader.add(output)
            guard reader.startReading() else { throw reader.error ?? ExportFailure.encoding }
            var samples: [CMSampleBuffer] = []
            while let sample = output.copyNextSampleBuffer() {
                if CMSampleBufferGetNumSamples(sample) > 0, CMSampleBufferGetTotalSampleSize(sample) > 0 { samples.append(sample) }
            }
            let identifiers = (CMMetadataFormatDescriptionGetIdentifiers(format) as? [String]) ?? []
            // The still marker sits behind an empty edit, which the reader also returns; the marker is the last sample.
            if identifiers.contains("mdta/\(LivePhotoMetadata.stillImageTimeKey)"), let marker = samples.last { samples = [marker] }
            guard !samples.isEmpty else { continue }
            let entry = Track(format: format, samples: samples, identifiers: identifiers)
            if entry.isStill {
                // Raw samples carry media time; the edit list's last segment places the marker in the movie.
                let segments = try await track.load(.segments)
                stillTime = segments.last { !$0.isEmpty }?.timeMapping.target.start ?? CMSampleBufferGetPresentationTimeStamp(samples[0])
            }
            if entry.perFrame, samples.count > perFrameTimes.count { perFrameTimes = samples.map { CMSampleBufferGetPresentationTimeStamp($0) } }
            tracks.append(entry)
        }
        guard let stillTime, perFrameTimes.count > 1, let first = perFrameTimes.first, let last = perFrameTimes.last else { throw ExportFailure.renderer }
        // A donor whose samples share one timestamp has no frame rate; refuse it rather than divide by zero.
        let span = (last - first).seconds
        guard span.isFinite, span > 0 else { throw ExportFailure.renderer }
        let rate = Double(perFrameTimes.count - 1) / span
        self.tracks = tracks
        frameRate = Int32(rate.rounded())
        frameCount = perFrameTimes.count
        stillFrame = min(perFrameTimes.count - 1, max(0, Int(((stillTime - first).seconds * rate).rounded())))
    }

    static func retimed(_ sample: CMSampleBuffer, at time: CMTime, duration: CMTime) throws -> CMSampleBuffer {
        var timing = CMSampleTimingInfo(duration: duration, presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var copy: CMSampleBuffer?
        guard CMSampleBufferCreateCopyWithNewTiming(allocator: kCFAllocatorDefault, sampleBuffer: sample, sampleTimingEntryCount: 1,
                                                    sampleTimingArray: &timing, sampleBufferOut: &copy) == noErr,
              let copy else { throw ExportFailure.encoding }
        return copy
    }
}

/// The two timed-metadata tracks an iPhone camera writes into every Live Photo movie and the Lock Screen
/// wallpaper editor checks before it offers motion:
/// - `live-photo-info`: one sample per video frame, the camera's own record repeated as is;
/// - `still-image-time` (-1) with `live-photo-still-image-transform` (identity 3×3): one sample at the key
///   photo's frame, in the 1/600 s timescale.
/// Apple does not document them. The byte layout and the camera reference values were measured on an iPhone
/// by LivePaper (Yuyang Zeng) and written this way by Glitter Live (Buddha Nag) and Bayer, all MIT-licensed
/// (notice below). Evidence and the open questions: docs/qa/live-photo-wallpaper-motion.md.
///
/// MIT License, Copyright (c) 2026 Yuyang Zeng. Permission is hereby granted, free of charge, to any person
/// obtaining a copy of this software and associated documentation files (the "Software"), to deal in the
/// Software without restriction, including without limitation the rights to use, copy, modify, merge, publish,
/// distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
/// furnished to do so, subject to the following conditions: The above copyright notice and this permission
/// notice shall be included in all copies or substantial portions of the Software. THE SOFTWARE IS PROVIDED
/// "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
/// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
/// COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
/// TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
/// THE SOFTWARE.
enum LivePhotoMetadata {
    static let infoKey = "com.apple.quicktime.live-photo-info"
    /// The doubled prefix is what the camera writes.
    private static let infoDataType = "com.apple.quicktime.com.apple.quicktime.live-photo-info"
    static let stillImageTimeKey = "com.apple.quicktime.still-image-time"
    static let stillImageTransformKey = "com.apple.quicktime.live-photo-still-image-transform"
    private static let rawDataType: UInt32 = 0
    private static let int8DataType: UInt32 = 0x41
    private static let float64MatrixDataType: UInt32 = 0x53

    static var infoFormat: CMFormatDescription {
        get throws {
            var dimensions = Data()
            dimensions.appendBigEndian(UInt32(1920))
            dimensions.appendBigEndian(UInt32(1440))
            let setup = atom("cfgv", cameraSetupPlist) + atom("dims", dimensions)
            let key = keyDeclaration(infoKey) + atom("dtyp", reverseDNSType(infoDataType)) + atom("setu", setup)
                + atom("ctps", atom("dtyp", wellKnownType(rawDataType)))
            return try formatDescription(keys: atom(keyID: 1, key))
        }
    }

    static var stillFormat: CMFormatDescription {
        get throws {
            let time = keyDeclaration(stillImageTimeKey) + atom("dtyp", wellKnownType(int8DataType))
            let transform = keyDeclaration(stillImageTransformKey) + atom("dtyp", wellKnownType(float64MatrixDataType))
            return try formatDescription(keys: atom(keyID: 1, time) + atom(keyID: 2, transform))
        }
    }

    static func infoSample(at time: CMTime, duration: CMTime) throws -> CMSampleBuffer {
        try sample(atom(keyID: 1, cameraInfoPayload), format: infoFormat, time: time, duration: duration)
    }

    /// `still-image-time` = -1, as the camera writes it, plus an identity transform (the crop is baked in).
    static func stillSample(at time: CMTime) throws -> CMSampleBuffer {
        var identity = Data()
        for value in [1.0, 0, 0, 0, 1, 0, 0, 0, 1] { identity.appendBigEndian(value.bitPattern) }
        let payload = atom(keyID: 1, Data([0xFF])) + atom(keyID: 2, identity)
        return try sample(payload, format: stillFormat, time: time, duration: CMTime(value: 1, timescale: 600))
    }

    private static func keyDeclaration(_ key: String) -> Data { atom("keyd", Data("mdta".utf8) + Data(key.utf8)) }

    private static func wellKnownType(_ type: UInt32) -> Data {
        var data = Data()
        data.appendBigEndian(UInt32(0))
        data.appendBigEndian(type)
        return data
    }

    private static func reverseDNSType(_ type: String) -> Data {
        var data = Data()
        data.appendBigEndian(UInt32(1))
        data.append(Data(type.utf8))
        return data
    }

    /// A `mebx` sample description: 6 reserved bytes, data reference index 1, then the key table.
    private static func formatDescription(keys: Data) throws -> CMFormatDescription {
        var body = Data(count: 6)
        body.appendBigEndian(UInt16(1))
        body.append(atom("keys", keys))
        let data = atom("mebx", body)
        var description: CMFormatDescription?
        let status = data.withUnsafeBytes { buffer -> OSStatus in
            guard let base = buffer.bindMemory(to: UInt8.self).baseAddress else { return -1 }
            return CMMetadataFormatDescriptionCreateFromBigEndianMetadataDescriptionData(
                allocator: kCFAllocatorDefault, bigEndianMetadataDescriptionData: base, size: data.count,
                flavor: nil, formatDescriptionOut: &description)
        }
        guard status == noErr, let description else { throw ExportFailure.encoding }
        return description
    }

    private static func sample(_ bytes: Data, format: CMFormatDescription, time: CMTime, duration: CMTime) throws -> CMSampleBuffer {
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: bytes.count,
                                                 blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
                                                 dataLength: bytes.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr,
              let block else { throw ExportFailure.encoding }
        let copied = bytes.withUnsafeBytes { buffer -> OSStatus in
            guard let base = buffer.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(with: base, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes.count)
        }
        guard copied == noErr else { throw ExportFailure.encoding }
        var timing = CMSampleTimingInfo(duration: duration, presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var size = bytes.count
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReady(allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format, sampleCount: 1,
                                        sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1,
                                        sampleSizeArray: &size, sampleBufferOut: &sample) == noErr,
              let sample else { throw ExportFailure.encoding }
        return sample
    }

    private static func atom(_ fourCC: String, _ payload: Data) -> Data {
        var data = Data()
        data.appendBigEndian(UInt32(8 + payload.count))
        data.append(Data(fourCC.utf8))
        data.append(payload)
        return data
    }

    /// Key tables and metadata samples use the local key ID in place of a four-character type.
    private static func atom(keyID: UInt32, _ payload: Data) -> Data {
        var data = Data()
        data.appendBigEndian(UInt32(8 + payload.count))
        data.appendBigEndian(keyID)
        data.append(payload)
        return data
    }

    /// Binary plist naming iPhone OS 17.0 (21A5277h) and the capture framework versions (camera setup data).
    private static let cameraSetupPlist = Data(hexString:
        "62706c6973743030d301020304050c5f10214c69766550686f746f4d65746164" +
        "61746153657475704461746156657273696f6e5d53797374656d56657273696f" +
        "6e5f10114672616d65776f726b56657273696f6e731001d3060708090a0b5f10" +
        "1350726f647563744275696c6456657273696f6e5b50726f647563744e616d65" +
        "5e50726f6475637456657273696f6e583231413532373768596950686f6e6520" +
        "4f535431372e30d40d0e0f10111213145a436f72654d6f74696f6e5d434d4361" +
        "7074757265436f72655e483130495350536572766963657359436f72654d6564" +
        "696158323836382e302e32573434362e352e335432302e325e333034352e3639" +
        "2e322e31312e340008000f0033004100550057005e00740080008f009800a200" +
        "a700b000bb00c900d800e200eb00f300f8000000000000020100000000000000" +
        "1500000000000000000000000000000107")

    /// One camera-info record, repeated in every frame as the camera does.
    static let cameraInfoPayload = Data(hexString:
        "03000000bdc36d3ce3b5eb6d800000007b80ad425a2d64410a08cb3e7feea6bd" +
        "79e9f63f000080400400ff000000000000000000000000000000000000000000" +
        "07000000525e873ee66e52bf1b2a6ac4d37862bf761ed23dde3f8ec313f52f39" +
        "b2f04439ff309dbf1a17f1ed1b070000206796ed1b0700000000000000000000" +
        "0000000000000000")
}

private extension Data {
    init(hexString: String) {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(hexString.count / 2)
        var index = hexString.startIndex
        while index < hexString.endIndex {
            let next = hexString.index(index, offsetBy: 2)
            bytes.append(UInt8(hexString[index..<next], radix: 16) ?? 0)
            index = next
        }
        self.init(bytes)
    }

    mutating func appendBigEndian(_ value: UInt32) { Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) } }
    mutating func appendBigEndian(_ value: UInt16) { Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) } }
    mutating func appendBigEndian(_ value: UInt64) { Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) } }
}
