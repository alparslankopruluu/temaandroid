import Foundation
import Photos

/// Saves a still image file to Photos with add-only access. `ExportService` keeps its writer private and
/// renders scenes, so the library needs this small saver for a ready-made file.
protocol WallpaperPhotoSaving: Sendable {
    func saveStill(at file: URL) async throws
}

struct WallpaperPhotoSaver: WallpaperPhotoSaving {
    func saveStill(at file: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw ExportFailure.permission }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: file, options: nil)
        }
    }
}
