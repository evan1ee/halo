import Foundation
import UniformTypeIdentifiers

public enum MediaFileName {
    /// `name` with an extension the system knows. A message's text can stand in for the file's name ("Our trip"), and neither
    /// the video player nor Quick Look opens a file whose name says nothing about its type.
    public static func openable(_ name: String, mimeType: String?) -> String {
        let current = (name as NSString).pathExtension
        if !current.isEmpty, let known = UTType(filenameExtension: current), !known.isDynamic { return name }
        let mime = mimeType?.prefix { $0 != ";" }.trimmingCharacters(in: .whitespaces)
        guard let added = mime.flatMap({ UTType(mimeType: $0) })?.preferredFilenameExtension else { return name }
        return "\(name).\(added)"
    }
}
