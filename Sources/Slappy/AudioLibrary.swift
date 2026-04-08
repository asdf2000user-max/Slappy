import Foundation

struct SoundPack: Hashable {
    let id: String
    let name: String
    let files: [URL]
}

enum AudioLibraryError: Error, LocalizedError {
    case packageMissing(String)
    var errorDescription: String? {
        switch self {
        case .packageMissing(let m): return m
        }
    }
}

final class AudioLibrary {
    let baseDirectory: URL
    var onLog: ((String) -> Void)?

    private let fm = FileManager.default
    private(set) var packs: [SoundPack] = []

    /// Source folder on Desktop with Group1, Group2, Group3 subfolders.
    private let sourceDir: URL = {
        let bundle = URL(fileURLWithPath: ProcessInfo.processInfo.arguments[0])
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return bundle.appendingPathComponent("audio", isDirectory: true)
    }()

    init() {
        let sup = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        baseDirectory = sup.appendingPathComponent("Slappy", isDirectory: true)
    }

    func prepare() throws {
        try fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try seedFromDesktop(sourceID: "Female", packID: "female", packName: "Female")
        try seedFromDesktop(sourceID: "Male",   packID: "male",   packName: "Male")
        try seedFromDesktop(sourceID: "Goat",   packID: "goat",   packName: "Goat")
        packs = try loadPacks()
    }

    // MARK: - Copy from ~/Desktop/audio

    private let audioExts: Set<String> = ["mp3", "wav", "aiff", "caf", "m4a", "aac", "ogg"]

    private func seedFromDesktop(sourceID: String, packID: String, packName: String) throws {
        let src = sourceDir.appendingPathComponent(sourceID, isDirectory: true)
        guard fm.fileExists(atPath: src.path) else {
            onLog?("\(packName): source folder not found at \(src.path)")
            return
        }

        let dir = try ensureDir(packID)
        let srcFiles = (try? fm.contentsOfDirectory(at: src, includingPropertiesForKeys: nil))?
            .filter { audioExts.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []

        let existing = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil))?
            .filter { audioExts.contains($0.pathExtension.lowercased()) } ?? []

        guard existing.count < srcFiles.count else { return }

        onLog?("Copying \(packName) (\(srcFiles.count) files)…")
        for file in srcFiles {
            let dst = dir.appendingPathComponent(file.lastPathComponent)
            guard !fm.fileExists(atPath: dst.path) else { continue }
            try fm.copyItem(at: file, to: dst)
            onLog?("  + \(file.lastPathComponent)")
        }
        onLog?("\(packName) ready")
    }

    // MARK: - Loading

    private func loadPacks() throws -> [SoundPack] {
        let root = baseDirectory.appendingPathComponent("packs", isDirectory: true)
        let dirs = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        let nameMap = ["female": "Female", "male": "Male", "goat": "Goat"]

        var loaded: [SoundPack] = []
        for dir in dirs {
            let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]))?
                .filter { audioExts.contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []
            guard !files.isEmpty else { continue }
            let id = dir.lastPathComponent
            let name = nameMap[id] ?? id.capitalized
            loaded.append(SoundPack(id: id, name: name, files: files))
        }
        if loaded.isEmpty { throw AudioLibraryError.packageMissing("No packs under \(root.path)") }
        return loaded
    }

    private func ensureDir(_ id: String) throws -> URL {
        let d = baseDirectory.appendingPathComponent("packs/\(id)", isDirectory: true)
        try fm.createDirectory(at: d, withIntermediateDirectories: true); return d
    }
}
