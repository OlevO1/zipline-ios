import Foundation

/// Writes a single-field (`file`) multipart/form-data body to a file in 1 MB blocks (the content is never in memory at once).
public enum Multipart {
    private static let blockSize = 1 << 20

    public static func contentType(boundary: String) -> String {
        "multipart/form-data; boundary=\(boundary)"
    }

    /// The multipart body of `source` (or of its `range`) written to `url`. Returns the total length of the written body.
    public static func writeBody(source: UploadSource, range: ClosedRange<Int64>?, boundary: String, to url: URL) throws(ZiplineError) -> Int64 {
        let head = "--\(boundary)\r\n"
            + "Content-Disposition: form-data; name=\"file\"; filename=\"\(asciiFallback(source.filename))\"; filename*=UTF-8''\(rfc5987(source.filename))\r\n"
            + "Content-Type: \(source.mimeType)\r\n\r\n"
        let tail = "\r\n--\(boundary)--\r\n"
        let start = range?.lowerBound ?? 0
        let count = range.map { $0.upperBound - $0.lowerBound + 1 } ?? source.size

        do {
            guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let output = try FileHandle(forWritingTo: url)
            defer { try? output.close() }
            let input = try FileHandle(forReadingFrom: source.fileURL)
            defer { try? input.close() }

            try output.write(contentsOf: Data(head.utf8))
            try input.seek(toOffset: UInt64(start))
            var remaining = count
            while remaining > 0 {
                let copied = try withAutoreleasePool {
                    guard let block = try input.read(upToCount: Int(min(Int64(blockSize), remaining))), !block.isEmpty else {
                        throw CocoaError(.fileReadCorruptFile)   // the file is shorter than expected
                    }
                    try output.write(contentsOf: block)
                    return block.count
                }
                remaining -= Int64(copied)
            }
            try output.write(contentsOf: Data(tail.utf8))
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw .file("Couldn't read the file to upload: \(source.filename)")
        }
        return Int64(head.utf8.count) + count + Int64(tail.utf8.count)
    }

    /// On Darwin `FileHandle.read` returns autoreleased NSData: without a pool they'd all live until the loop ends (share extension memory limit).
    private static func withAutoreleasePool<T>(_ body: () throws -> T) rethrows -> T {
        #if canImport(ObjectiveC)
        try autoreleasepool(invoking: body)
        #else
        try body()
        #endif
    }

    /// ASCII fallback for `filename="…"`: `_` in place of non-ASCII, control, `"` and `\` characters (this is what the server stores).
    private static func asciiFallback(_ name: String) -> String {
        String(String.UnicodeScalarView(name.unicodeScalars.map { scalar in
            scalar.isASCII && scalar.value >= 0x20 && scalar.value != 0x7F && scalar != "\"" && scalar != "\\" ? scalar : "_"
        }))
    }

    private static let attrChars = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!#$&+-.^_`|~")

    /// RFC 5987 `ext-value` (`'`, `(`, `)`, `*` are encoded too, because of the `filename*` delimiters).
    private static func rfc5987(_ name: String) -> String {
        name.addingPercentEncoding(withAllowedCharacters: attrChars) ?? name
    }
}
