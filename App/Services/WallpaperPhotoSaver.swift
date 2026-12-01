import Foundation
import Photos

/// The app's one add-only Photos writer for still images (library, AI Studio, Island Art).
/// `ExportService` keeps its own writer for rendered scenes and Live Photos.
enum StillPhotoLibrary {
    enum Source: Sendable {
        case file(URL)
        case data(Data)
    }

    /// Asks for add-only access, then adds one photo. Throws `ExportFailure.permission` when access is refused.
    static func save(_ source: Source) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw ExportFailure.permission }
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            switch source {
            case .file(let url): request.addResource(with: .photo, fileURL: url, options: nil)
            case .data(let data): request.addResource(with: .photo, data: data, options: nil)
            }
        }
    }
}

/// Saves a downloaded wallpaper file. A protocol so the library can be tested without Photos.
protocol WallpaperPhotoSaving: Sendable {
    func saveStill(at file: URL) async throws
}

struct WallpaperPhotoSaver: WallpaperPhotoSaving {
    func saveStill(at file: URL) async throws { try await StillPhotoLibrary.save(.file(file)) }
}
