import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// A video chosen in the Photos picker, copied into the app's own folder so it can be read at any time.
struct PickedMovie: Transferable {
    let url: URL
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let folder = Workspace.importsFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let target = folder.appendingPathComponent("Video.\(ext)")
            try FileManager.default.copyItem(at: received.file, to: target)
            return PickedMovie(url: target, name: target.lastPathComponent)
        }
    }
}

enum Importing {
    /// Copies a dropped or shared file into the imports folder and returns the copy.
    static func copyIntoImports(_ source: URL, name: String? = nil) throws -> URL {
        let folder = Workspace.importsFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(name ?? source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: target)
        return target
    }

    /// Handles items dropped on the Home screen (iPad drag and drop from Files, Photos, Safari and other apps).
    /// A dropped file can take a while to arrive, so `onResult` runs for each item once it has been added (true) or could
    /// not be read (false); the caller opens the setup screen from there instead of guessing a delay.
    @MainActor
    static func handleDrop(providers: [NSItemProvider], into queue: ConversionQueue, onResult: @escaping @MainActor (Bool) -> Void) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.item.identifier) {
            accepted = true
            provider.loadFileRepresentation(forTypeIdentifier: UTType.item.identifier) { url, _ in
                // The system deletes the provided file when this closure returns, so copy it first.
                let copy = url.flatMap { try? copyIntoImports($0) }
                Task { @MainActor in
                    if let copy { queue.addLocal(url: copy, displayName: copy.lastPathComponent) }
                    onResult(copy != nil)
                }
            }
        }
        return accepted
    }

    /// Loads the Photos picker selection into the queue. Returns how many items could not be loaded (for example an
    /// iCloud video while the device is offline), so the caller can say so instead of showing nothing.
    @MainActor
    @discardableResult
    static func load(_ items: [PhotosPickerItem], into queue: ConversionQueue) async -> Int {
        var failed = 0
        for item in items {
            if let movie = try? await item.loadTransferable(type: PickedMovie.self) {
                queue.addLocal(url: movie.url, displayName: movie.name)
            } else {
                failed += 1
            }
        }
        return failed
    }

    /// The message shown when some or all of the chosen Photos items could not be loaded. Nil when all loaded.
    static func photosFailureMessage(failed: Int, of total: Int) -> String? {
        guard failed > 0, total > 0 else { return nil }
        let hint = "If it is stored in iCloud, connect to the internet, wait for it to download in Photos and try again."
        if failed >= total {
            return total == 1
                ? "The video couldn't be loaded from Photos. \(hint)"
                : "The videos couldn't be loaded from Photos. If they are stored in iCloud, connect to the internet, wait for them to download in Photos and try again."
        }
        return "\(failed) of \(total) videos couldn't be loaded from Photos, so only the others were added. If they are stored in iCloud, connect to the internet, wait for them to download in Photos and try again."
    }
}

/// The three sample files bundled with the app, in three different formats, so anyone can try Fluxa without a file at hand.
/// They are made by tools/make_samples.py from FFmpeg's built-in generators (no third-party footage or sound).
struct SampleClip: Identifiable {
    let id: String
    let title: String
    let fileName: String
    let ext: String
    let caption: String

    static let all: [SampleClip] = [
        SampleClip(id: "sweep", title: "Colour sweep", fileName: "Colour-sweep", ext: "mp4", caption: "MP4 · H.264"),
        SampleClip(id: "fractal", title: "Fractal zoom", fileName: "Fractal-zoom", ext: "mkv", caption: "MKV · H.264"),
        SampleClip(id: "rings", title: "Soft rings", fileName: "Soft-rings", ext: "avi", caption: "AVI · MPEG-4")
    ]

    var bundleURL: URL? { Bundle.main.url(forResource: fileName, withExtension: ext) }

    /// A copy in the imports folder, named like a real file the person might have.
    func importCopy() -> URL? {
        guard let bundleURL else { return nil }
        return try? Importing.copyIntoImports(bundleURL, name: "\(title).\(ext)")
    }
}
