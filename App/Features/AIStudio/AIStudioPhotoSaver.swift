import Photos

enum AIStudioSaveFailure: Error, Equatable { case permission, failed }

protocol AIStudioPhotoSaving: Sendable {
    func save(_ data: Data) async throws
}

/// Add-only Photos save, matching the permission the app already requests for exports.
struct PhotoLibraryAIStudioSaver: AIStudioPhotoSaving {
    func save(_ data: Data) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw AIStudioSaveFailure.permission }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
        } catch {
            throw AIStudioSaveFailure.failed
        }
    }
}

/// Records saves without touching Photos, for tests and previews.
actor FakeAIStudioSaver: AIStudioPhotoSaving {
    private(set) var saved: [Data] = []
    private let failure: AIStudioSaveFailure?
    init(failure: AIStudioSaveFailure? = nil) { self.failure = failure }
    func save(_ data: Data) async throws {
        if let failure { throw failure }
        saved.append(data)
    }
}
