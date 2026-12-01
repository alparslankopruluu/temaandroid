import Foundation

enum AIStudioSaveFailure: Error, Equatable { case permission, failed }

protocol AIStudioPhotoSaving: Sendable {
    func save(_ data: Data) async throws
}

/// Saves through the shared add-only writer and maps its errors to the states AI Studio shows.
struct PhotoLibraryAIStudioSaver: AIStudioPhotoSaving {
    func save(_ data: Data) async throws {
        do {
            try await StillPhotoLibrary.save(.data(data))
        } catch ExportFailure.permission {
            throw AIStudioSaveFailure.permission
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
