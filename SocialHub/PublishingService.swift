import Foundation

/// Contract for the multi-destination publisher.
/// A production implementation should send drafts to Social Hub's backend, not store
/// platform secrets in the app. Return destination-specific outcomes so retries
/// only target failed platforms and avoid duplicate successful posts.
struct PublishRequest: Codable {
    let message: String
    let destinations: [String]
    let idempotencyKey: UUID
}

enum DestinationPublishState: Equatable {
    case pending
    case publishing
    case succeeded(postURL: URL?)
    case failed(reason: String)
}

protocol PublishingService {
    func publish(_ request: PublishRequest) async throws -> [String: DestinationPublishState]
}
