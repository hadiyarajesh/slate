import Foundation
import SlateResources

/// The result of reading a file: text with `\n` line breaks, plus what is needed to write it
/// back the way it came.
public struct DecodedText: Sendable {
    public var text: String
    public var encoding: TextEncoding
    public var lineEnding: LineEnding
    public var indentation: Indentation
}

public enum TextCodecError: LocalizedError, Equatable {
    case binary
    case cannotEncode(String)

    public var errorDescription: String? {
        switch self {
        case .binary:
            Strings.Error.binaryFile(AppInfo.name)
        case .cannotEncode(let name):
            Strings.Error.cannotEncode(name)
        }
    }
}

public enum TextCodec {
    /// Decodes file bytes: BOM first, then strict UTF-8, then Foundation's detector, then Latin-1
    /// (which accepts every byte). Files with NUL bytes and no UTF-16/32 BOM are treated as binary.
    public static func decode(_ data: Data, defaultIndentation: Indentation = .default) throws -> DecodedText {
        let bytes = [UInt8](data.prefix(4))
        let (bomEncoding, bomLength) = detectBOM(bytes)

        let raw: String
        let encoding: TextEncoding
        if let bomEncoding {
            let body = data.dropFirst(bomLength)
            guard let text = String(data: body, encoding: bomEncoding) else { throw TextCodecError.binary }
            raw = text
            encoding = TextEncoding(bomEncoding, hasBOM: true)
        } else {
            if data.prefix(8000).contains(0) { throw TextCodecError.binary }
            if let text = String(validating: data, as: UTF8.self) {
                raw = text
                encoding = .utf8
            } else {
                (raw, encoding) = decodeLegacy(data)
            }
        }

        let lineEnding = LineEnding.detect(in: raw)
        let text = LineEnding.normalize(raw)
        return DecodedText(
            text: text,
            encoding: encoding,
            lineEnding: lineEnding,
            indentation: Indentation.detect(in: text, fallback: defaultIndentation)
        )
    }

    /// Encodes `\n` text for disk with the given line ending and encoding.
    public static func encode(_ text: String, encoding: TextEncoding, lineEnding: LineEnding) throws -> Data {
        let converted = lineEnding.apply(to: text)
        guard let body = converted.data(using: encoding.encoding, allowLossyConversion: false) else {
            throw TextCodecError.cannotEncode(encoding.label)
        }
        // Foundation adds its own BOM for plain `.utf16`/`.utf32`; we only use the explicit-endian forms.
        let bom = encoding.bom
        return bom.isEmpty ? body : Data(bom) + body
    }

    static func detectBOM(_ b: [UInt8]) -> (String.Encoding?, Int) {
        if b.count >= 4, b[0] == 0xFF, b[1] == 0xFE, b[2] == 0, b[3] == 0 { return (.utf32LittleEndian, 4) }
        if b.count >= 4, b[0] == 0, b[1] == 0, b[2] == 0xFE, b[3] == 0xFF { return (.utf32BigEndian, 4) }
        if b.count >= 3, b[0] == 0xEF, b[1] == 0xBB, b[2] == 0xBF { return (.utf8, 3) }
        if b.count >= 2, b[0] == 0xFF, b[1] == 0xFE { return (.utf16LittleEndian, 2) }
        if b.count >= 2, b[0] == 0xFE, b[1] == 0xFF { return (.utf16BigEndian, 2) }
        return (nil, 0)
    }

    private static func decodeLegacy(_ data: Data) -> (String, TextEncoding) {
        var converted: NSString?
        var lossy: ObjCBool = false
        let options: [StringEncodingDetectionOptionsKey: Any] = [
            .suggestedEncodingsKey: [
                String.Encoding.windowsCP1252.rawValue,
                String.Encoding.isoLatin1.rawValue,
                String.Encoding.macOSRoman.rawValue,
            ],
            .allowLossyKey: false,
        ]
        let raw = NSString.stringEncoding(for: data, encodingOptions: options, convertedString: &converted, usedLossyConversion: &lossy)
        if raw != 0, let converted, !lossy.boolValue {
            return (converted as String, TextEncoding(String.Encoding(rawValue: raw)))
        }
        // Latin-1 maps every byte to a character, so this never fails.
        return (String(data: data, encoding: .isoLatin1) ?? "", TextEncoding(.isoLatin1))
    }
}
