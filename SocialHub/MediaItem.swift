import SwiftUI
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers
import ImageIO

/// A photo or video attached to a Mega Post, copied into a temporary file in a
/// format every network accepts (JPEG for photos, MP4 for videos).
struct MediaItem: Identifiable, Equatable {
    enum Kind: Equatable { case image, video }

    let id = UUID()
    let kind: Kind
    let fileURL: URL
    let mimeType: String
    let fileName: String
    let byteCount: Int
    let pixelSize: CGSize
    let duration: Double?
    let thumbnail: UIImage?

    static func == (lhs: MediaItem, rhs: MediaItem) -> Bool { lhs.id == rhs.id }

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
    }

    func data() throws -> Data { try Data(contentsOf: fileURL, options: .mappedIfSafe) }

    func deleteFile() { try? FileManager.default.removeItem(at: fileURL) }
}

enum MediaError: LocalizedError {
    case unreadable
    case tooMany

    var errorDescription: String? {
        switch self {
        case .unreadable: return "That photo or video couldn't be opened. If it's stored in iCloud, wait for it to download and try again."
        case .tooMany: return "Attach up to 4 photos or 1 video."
        }
    }
}

/// Receives a picked video as a file instead of loading it all into memory.
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let copy = MediaLoader.tempURL(ext: ext)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedMovie(url: copy)
        }
    }
}

enum MediaLoader {
    static let directory: URL = {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("MegaPostMedia", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func tempURL(ext: String) -> URL {
        directory.appendingPathComponent("\(UUID().uuidString).\(ext)")
    }

    /// Removes media left over from earlier posts.
    /// Only files created before `cutoff` are removed, so this can run in the
    /// background without touching media the person is picking right now.
    static func clearLeftovers(olderThan cutoff: Date = Date()) {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey])) ?? []
        for file in files {
            let created = (try? file.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
            if created < cutoff { try? FileManager.default.removeItem(at: file) }
        }
    }

    static func load(_ item: PhotosPickerItem) async throws -> MediaItem {
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
            guard let movie = try await item.loadTransferable(type: PickedMovie.self) else { throw MediaError.unreadable }
            return try await makeVideo(from: movie.url)
        }
        guard let data = try await item.loadTransferable(type: Data.self),
              let image = downsampled(data, maxPixels: 4096) ?? UIImage(data: data) else { throw MediaError.unreadable }
        return try makeImage(from: image)
    }

    /// Decodes a photo straight to at most `maxPixels` on its longest side, upright.
    /// A 48-megapixel photo would take about 200 MB to decode in full; this keeps
    /// memory low and is much faster.
    static func downsampled(_ data: Data, maxPixels: Int) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    static func makeImage(from image: UIImage) throws -> MediaItem {
        let normalized = image.normalizedForUpload(maxDimension: 4096)
        guard let jpeg = normalized.jpegData(compressionQuality: 0.9) else { throw MediaError.unreadable }
        let url = tempURL(ext: "jpg")
        try jpeg.write(to: url)
        return MediaItem(kind: .image, fileURL: url, mimeType: "image/jpeg",
                         fileName: "photo-\(Int(Date().timeIntervalSince1970)).jpg",
                         byteCount: jpeg.count, pixelSize: normalized.pixelSize, duration: nil,
                         thumbnail: normalized.preparingThumbnail(of: CGSize(width: 240, height: 240)) ?? normalized)
    }

    static func makeVideo(from source: URL) async throws -> MediaItem {
        let mp4 = await convertToMP4(source) ?? source
        if mp4 != source { try? FileManager.default.removeItem(at: source) }
        let asset = AVURLAsset(url: mp4)
        let duration = try? await asset.load(.duration).seconds
        var size = CGSize(width: 1080, height: 1920)
        if let track = try? await asset.loadTracks(withMediaType: .video).first {
            let natural = try await track.load(.naturalSize)
            let transform = try await track.load(.preferredTransform)
            let rotated = natural.applying(transform)
            size = CGSize(width: abs(rotated.width), height: abs(rotated.height))
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 480)
        let thumbnail = (try? await generator.image(at: CMTime(seconds: 0.1, preferredTimescale: 600)).image)
            .map { UIImage(cgImage: $0) }
        let bytes = (try? FileManager.default.attributesOfItem(atPath: mp4.path)[.size] as? Int) ?? 0
        let isMP4 = mp4.pathExtension.lowercased() == "mp4"
        return MediaItem(kind: .video, fileURL: mp4, mimeType: isMP4 ? "video/mp4" : "video/quicktime",
                         fileName: "video-\(Int(Date().timeIntervalSince1970)).\(isMP4 ? "mp4" : "mov")",
                         byteCount: bytes, pixelSize: size, duration: duration, thumbnail: thumbnail)
    }

    /// Rewraps an iPhone .mov as .mp4 without re-encoding (fast, no quality loss).
    private static func convertToMP4(_ source: URL) async -> URL? {
        if source.pathExtension.lowercased() == "mp4" { return source }
        let asset = AVURLAsset(url: source)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough),
              session.supportedFileTypes.contains(.mp4) else { return nil }
        let output = tempURL(ext: "mp4")
        session.outputURL = output
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { continuation.resume() }
        }
        return session.status == .completed ? output : nil
    }
}

extension UIImage {
    var pixelSize: CGSize { CGSize(width: size.width * scale, height: size.height * scale) }

    /// Upright, opaque, and no larger than `maxDimension` pixels on its longest side.
    func normalizedForUpload(maxDimension: CGFloat) -> UIImage {
        let pixels = pixelSize
        let factor = min(1, maxDimension / max(pixels.width, pixels.height, 1))
        let target = CGSize(width: floor(pixels.width * factor), height: floor(pixels.height * factor))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// JPEG data no bigger than `maxBytes`, shrinking quality and then size as needed.
    func jpegData(maxBytes: Int) -> Data? {
        var image = self
        for _ in 0..<6 {
            for quality in [0.85, 0.7, 0.55, 0.4] as [CGFloat] {
                if let data = image.jpegData(compressionQuality: quality), data.count <= maxBytes { return data }
            }
            image = image.normalizedForUpload(maxDimension: max(image.pixelSize.width, image.pixelSize.height) * 0.75)
        }
        return nil
    }
}
