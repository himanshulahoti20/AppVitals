import Foundation

public struct MultipartPart: Equatable, Sendable {
    public var name: String
    public var fileName: String?
    public var contentType: String?
    public var data: Data
    /// Byte range of `data` inside the original body.
    public var range: Range<Int>
}

public enum MultipartBody {
    /// Splits a `multipart/*` body into parts. A body cut off by the capture limit yields a shortened last part.
    public static func parse(_ body: Data, contentType: String?) -> [MultipartPart] {
        guard let contentType, contentType.lowercased().hasPrefix("multipart/"),
              let boundary = parameter("boundary", in: contentType)
        else { return [] }

        let body = Data(body) // re-base indices to zero
        let delimiter = Data("--\(boundary)".utf8)
        let headerEnd = Data("\r\n\r\n".utf8)
        var parts: [MultipartPart] = []
        var cursor = body.range(of: delimiter)?.upperBound

        while let start = cursor {
            guard let headers = body.range(of: headerEnd, in: start ..< body.endIndex) else { break }
            let next = body.range(of: Data("\r\n--\(boundary)".utf8), in: headers.upperBound ..< body.endIndex)
            let range = headers.upperBound ..< (next?.lowerBound ?? body.endIndex)
            let lines = (String(bytes: body[start ..< headers.lowerBound], encoding: .utf8) ?? "")
                .components(separatedBy: "\r\n")
            let disposition = header("content-disposition", in: lines) ?? ""
            parts.append(MultipartPart(
                name: parameter("name", in: disposition) ?? "",
                fileName: parameter("filename", in: disposition),
                contentType: header("content-type", in: lines),
                data: body.subdata(in: range),
                range: range
            ))
            cursor = next?.upperBound
        }
        return parts
    }

    private static func header(_ name: String, in lines: [String]) -> String? {
        lines.first { $0.lowercased().hasPrefix(name + ":") }
            .map { String($0.dropFirst(name.count + 1)).trimmingCharacters(in: .whitespaces) }
    }

    private static func parameter(_ name: String, in header: String) -> String? {
        for field in header.split(separator: ";") {
            let pair = field.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if pair.count == 2, pair[0].lowercased() == name {
                return pair[1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }
        return nil
    }
}
