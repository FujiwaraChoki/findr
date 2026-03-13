import AppKit

final class FileItem {
    let url: URL
    let name: String
    let isDirectory: Bool
    let isPackage: Bool
    let isHidden: Bool
    let isSymlink: Bool
    let size: Int64
    let dateModified: Date
    let dateCreated: Date
    let kind: String
    let icon: NSImage

    init(url: URL) {
        self.url = url
        self.name = url.lastPathComponent

        let resourceKeys: Set<URLResourceKey> = [
            .isDirectoryKey, .isPackageKey, .isHiddenKey, .isSymbolicLinkKey,
            .fileSizeKey, .contentModificationDateKey, .creationDateKey,
            .localizedTypeDescriptionKey, .effectiveIconKey
        ]

        let values = try? url.resourceValues(forKeys: resourceKeys)

        self.isDirectory = values?.isDirectory ?? false
        self.isPackage = values?.isPackage ?? false
        self.isHidden = values?.isHidden ?? false
        self.isSymlink = values?.isSymbolicLink ?? false
        self.size = Int64(values?.fileSize ?? 0)
        self.dateModified = values?.contentModificationDate ?? Date.distantPast
        self.dateCreated = values?.creationDate ?? Date.distantPast
        self.kind = values?.localizedTypeDescription ?? "Unknown"

        if let icon = values?.effectiveIcon as? NSImage {
            self.icon = icon
        } else {
            self.icon = NSWorkspace.shared.icon(forFile: url.path)
        }
        self.icon.size = NSSize(width: 16, height: 16)
    }

    var displaySize: String {
        if isDirectory && !isPackage {
            return "--"
        }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    var displayDate: String {
        FileItem.dateFormatter.string(from: dateModified)
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()
}
