import Foundation
import Compression

struct ParsedRow: Equatable, Sendable {
    let excelRowNumber: Int          // 1-based Excel row number (preserves exact row index for traceability)
    let cells: [String]              // Rectangularized 0-based column array
}

struct ParsedSheet: Equatable, Sendable {
    let name: String
    let rows: [ParsedRow]
}

enum SpreadsheetReadError: LocalizedError {
    case unreadableFile(String)
    case invalidZipArchive(String)
    case unsupportedCompression(UInt16)
    case decompressionFailed(String)
    case emptyWorkbook
    case missingExpectedSheet(String)

    var errorDescription: String? {
        switch self {
        case .unreadableFile(let msg): return "无法读取文件：\(msg)"
        case .invalidZipArchive(let msg): return "Excel (.xlsx) 格式解析失败：\(msg)"
        case .unsupportedCompression(let method): return "不支持的 ZIP 压缩方式（\(method)）"
        case .decompressionFailed(let name): return "解压工作簿条目失败：\(name)"
        case .emptyWorkbook: return "文件中没有可读取的工作表或数据行"
        case .missingExpectedSheet(let name): return "找不到预期工作表「\(name)」"
        }
    }
}

/// Pure-Swift, 100% read-only .xlsx and .csv/.tsv reader using Apple's Compression framework + XMLParser.
/// Never modifies source files.
enum SpreadsheetReader {

    static func readFile(at url: URL) throws -> [ParsedSheet] {
        let ext = url.pathExtension.lowercased()
        let data: Data
        do {
            data = try Data(contentsOf: url, options: [.mappedIfSafe])
        } catch {
            throw SpreadsheetReadError.unreadableFile(error.localizedDescription)
        }

        if ext == "xlsx" || (data.count >= 4 && data[0] == 0x50 && data[1] == 0x4B) {
            return try readXLSX(data: data)
        }

        let delimiter: Character = (ext == "tsv") ? "\t" : ","
        let sheet = parseDelimited(data: data, defaultName: url.deletingPathExtension().lastPathComponent, delimiter: delimiter)
        guard !sheet.rows.isEmpty else { throw SpreadsheetReadError.emptyWorkbook }
        return [sheet]
    }

    static func readXLSX(data: Data) throws -> [ParsedSheet] {
        let entries = try MiniZipReader.extractEntries(from: data)

        var sharedStrings: [String] = []
        if let ssData = entries["xl/sharedStrings.xml"] {
            sharedStrings = SharedStringsParser.parse(data: ssData)
        }

        var rels: [String: String] = [:]
        if let relsData = entries["xl/_rels/workbook.xml.rels"] {
            rels = WorkbookRelsParser.parse(data: relsData)
        }

        var sheetDefs: [(name: String, path: String)] = []
        if let wbData = entries["xl/workbook.xml"] {
            let rawSheets = WorkbookSheetsParser.parse(data: wbData)
            for (idx, item) in rawSheets.enumerated() {
                if let target = rels[item.rId] {
                    let normalized: String
                    if target.hasPrefix("/") {
                        normalized = String(target.dropFirst())
                    } else if target.hasPrefix("xl/") {
                        normalized = target
                    } else {
                        normalized = "xl/\(target)"
                    }
                    sheetDefs.append((name: item.name, path: normalized))
                } else {
                    sheetDefs.append((name: item.name, path: "xl/worksheets/sheet\(idx + 1).xml"))
                }
            }
        }

        if sheetDefs.isEmpty {
            let worksheetKeys = entries.keys.filter { $0.hasPrefix("xl/worksheets/sheet") && $0.hasSuffix(".xml") }.sorted()
            for (i, key) in worksheetKeys.enumerated() {
                sheetDefs.append((name: "Sheet\(i + 1)", path: key))
            }
        }

        var sheets: [ParsedSheet] = []
        for def in sheetDefs {
            guard let xmlData = entries[def.path] else { continue }
            let rows = WorksheetParser.parse(data: xmlData, sharedStrings: sharedStrings)
            sheets.append(ParsedSheet(name: def.name, rows: rows))
        }

        guard !sheets.isEmpty else { throw SpreadsheetReadError.emptyWorkbook }
        return sheets
    }

    // MARK: - CSV / TSV Parsing (UTF-8, UTF-8 BOM, GB18030)

    static func parseDelimited(data: Data, defaultName: String, delimiter: Character) -> ParsedSheet {
        let text = decodeText(data: data)
        var rawRows: [(Int, [String])] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false
        var lineNum = 1

        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" && currentField.isEmpty {
                    inQuotes = true
                } else if ch == delimiter {
                    currentRow.append(currentField.trimmingCharacters(in: .whitespaces))
                    currentField = ""
                } else if ch == "\r" || ch == "\n" {
                    if ch == "\r" && i + 1 < chars.count && chars[i + 1] == "\n" {
                        i += 1
                    }
                    currentRow.append(currentField.trimmingCharacters(in: .whitespaces))
                    currentField = ""
                    if currentRow.contains(where: { !$0.isEmpty }) {
                        rawRows.append((lineNum, currentRow))
                    }
                    currentRow = []
                    lineNum += 1
                } else {
                    currentField.append(ch)
                }
            }
            i += 1
        }
        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField.trimmingCharacters(in: .whitespaces))
            if currentRow.contains(where: { !$0.isEmpty }) {
                rawRows.append((lineNum, currentRow))
            }
        }

        let maxCols = rawRows.map { $0.1.count }.max() ?? 0
        let parsedRows = rawRows.map { (num, row) -> ParsedRow in
            let padded = row.count < maxCols ? (row + Array(repeating: "", count: maxCols - row.count)) : row
            return ParsedRow(excelRowNumber: num, cells: padded)
        }
        return ParsedSheet(name: defaultName, rows: parsedRows)
    }

    private static func decodeText(data: Data) -> String {
        var working = data
        if working.count >= 3 && working[0] == 0xEF && working[1] == 0xBB && working[2] == 0xBF {
            working = working.dropFirst(3)
        }
        if let utf8 = String(data: working, encoding: .utf8) {
            return utf8
        }
        let gbEnc = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        if let gb = String(data: working, encoding: String.Encoding(rawValue: gbEnc)) {
            return gb
        }
        return String(decoding: working, as: UTF8.self)
    }
}

// MARK: - Minimal Pure-Swift ZIP Reader

private enum MiniZipReader {
    static func extractEntries(from data: Data) throws -> [String: Data] {
        let bytes = [UInt8](data)
        guard bytes.count >= 22 else {
            throw SpreadsheetReadError.invalidZipArchive("文件太小，不是有效的 .xlsx 压缩包")
        }

        let minEOCD = max(0, bytes.count - 65557)
        var eocdOffset: Int?
        var pos = bytes.count - 22
        while pos >= minEOCD {
            if bytes[pos] == 0x50 && bytes[pos + 1] == 0x4B && bytes[pos + 2] == 0x05 && bytes[pos + 3] == 0x06 {
                eocdOffset = pos
                break
            }
            pos -= 1
        }
        guard let eocd = eocdOffset else {
            throw SpreadsheetReadError.invalidZipArchive("找不到 ZIP 中央目录结束标记")
        }

        let totalEntries = Int(readUInt16(bytes, at: eocd + 10))
        let cdOffset = Int(readUInt32(bytes, at: eocd + 16))
        guard cdOffset >= 0, cdOffset < bytes.count else {
            throw SpreadsheetReadError.invalidZipArchive("中央目录偏移越界")
        }

        var result: [String: Data] = [:]
        var cursor = cdOffset

        for _ in 0..<totalEntries {
            guard cursor + 46 <= bytes.count,
                  bytes[cursor] == 0x50, bytes[cursor + 1] == 0x4B,
                  bytes[cursor + 2] == 0x01, bytes[cursor + 3] == 0x02 else {
                break
            }

            let compressionMethod = readUInt16(bytes, at: cursor + 10)
            let compressedSize = Int(readUInt32(bytes, at: cursor + 20))
            let uncompressedSize = Int(readUInt32(bytes, at: cursor + 24))
            let nameLen = Int(readUInt16(bytes, at: cursor + 28))
            let extraLen = Int(readUInt16(bytes, at: cursor + 30))
            let commentLen = Int(readUInt16(bytes, at: cursor + 32))
            let localHeaderOffset = Int(readUInt32(bytes, at: cursor + 42))

            guard cursor + 46 + nameLen <= bytes.count else { break }
            let nameBytes = bytes[(cursor + 46)..<(cursor + 46 + nameLen)]
            let entryName = String(bytes: nameBytes, encoding: .utf8) ?? ""
            cursor += 46 + nameLen + extraLen + commentLen

            guard entryName.hasSuffix(".xml") || entryName.hasSuffix(".rels") else { continue }
            guard localHeaderOffset + 30 <= bytes.count,
                  bytes[localHeaderOffset] == 0x50, bytes[localHeaderOffset + 1] == 0x4B,
                  bytes[localHeaderOffset + 2] == 0x03, bytes[localHeaderOffset + 3] == 0x04 else {
                continue
            }

            let localNameLen = Int(readUInt16(bytes, at: localHeaderOffset + 26))
            let localExtraLen = Int(readUInt16(bytes, at: localHeaderOffset + 28))
            let dataStart = localHeaderOffset + 30 + localNameLen + localExtraLen
            let dataEnd = dataStart + compressedSize
            guard dataStart >= 0, dataEnd <= bytes.count else { continue }

            let slice = Data(bytes[dataStart..<dataEnd])
            switch compressionMethod {
            case 0:
                result[entryName] = slice
            case 8:
                if uncompressedSize == 0 {
                    result[entryName] = Data()
                } else {
                    result[entryName] = try inflateRawDeflate(slice, expectedSize: uncompressedSize, entryName: entryName)
                }
            default:
                throw SpreadsheetReadError.unsupportedCompression(compressionMethod)
            }
        }
        return result
    }

    private static func inflateRawDeflate(_ compressed: Data, expectedSize: Int, entryName: String) throws -> Data {
        let capacity = max(expectedSize + 128, 4096)
        var destination = Data(count: capacity)
        let decodedSize = destination.withUnsafeMutableBytes { dstBuf -> Int in
            compressed.withUnsafeBytes { srcBuf -> Int in
                guard let dstBase = dstBuf.bindMemory(to: UInt8.self).baseAddress,
                      let srcBase = srcBuf.bindMemory(to: UInt8.self).baseAddress else {
                    return 0
                }
                return compression_decode_buffer(dstBase, capacity, srcBase, compressed.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard decodedSize > 0 else {
            throw SpreadsheetReadError.decompressionFailed(entryName)
        }
        destination.count = decodedSize
        return destination
    }

    private static func readUInt16(_ bytes: [UInt8], at offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readUInt32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }
}

// MARK: - XML Parsers

private final class SharedStringsParser: NSObject, XMLParserDelegate {
    private var strings: [String] = []
    private var currentSI = ""
    private var insideSI = false
    private var insideT = false

    static func parse(data: Data) -> [String] {
        let delegate = SharedStringsParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.strings
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        if elementName == "si" {
            insideSI = true
            currentSI = ""
        } else if insideSI && elementName == "t" {
            insideT = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if insideT { currentSI.append(string) }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "t" {
            insideT = false
        } else if elementName == "si" {
            strings.append(currentSI)
            insideSI = false
        }
    }
}

private final class WorkbookRelsParser: NSObject, XMLParserDelegate {
    private var rels: [String: String] = [:]

    static func parse(data: Data) -> [String: String] {
        let delegate = WorkbookRelsParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.rels
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        if elementName == "Relationship", let id = attributes["Id"], let target = attributes["Target"] {
            rels[id] = target
        }
    }
}

private final class WorkbookSheetsParser: NSObject, XMLParserDelegate {
    private var sheets: [(name: String, rId: String)] = []

    static func parse(data: Data) -> [(name: String, rId: String)] {
        let delegate = WorkbookSheetsParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.sheets
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        if elementName == "sheet", let name = attributes["name"] {
            let rId = attributes["r:id"] ?? attributes["id"] ?? ""
            sheets.append((name: name, rId: rId))
        }
    }
}

private final class WorksheetParser: NSObject, XMLParserDelegate {
    private let sharedStrings: [String]
    private var rawRows: [(rowIndex: Int, cells: [Int: String])] = []
    private var currentRowIndex = 0
    private var currentRowCells: [Int: String] = [:]
    private var nextFallbackCol = 0

    private var currentCellCol = 0
    private var currentCellType = ""
    private var currentValue = ""
    private var insideV = false
    private var insideInlineT = false
    private var insideIS = false

    init(sharedStrings: [String]) {
        self.sharedStrings = sharedStrings
    }

    static func parse(data: Data, sharedStrings: [String]) -> [ParsedRow] {
        let delegate = WorksheetParser(sharedStrings: sharedStrings)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()

        let maxCol = delegate.rawRows.flatMap { $0.cells.keys }.max() ?? -1
        guard maxCol >= 0 else { return [] }

        var output: [ParsedRow] = []
        for entry in delegate.rawRows {
            var line = Array(repeating: "", count: maxCol + 1)
            for (col, val) in entry.cells {
                line[col] = val
            }
            if line.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                output.append(ParsedRow(excelRowNumber: entry.rowIndex, cells: line))
            }
        }
        return output
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        switch elementName {
        case "row":
            currentRowIndex = Int(attributes["r"] ?? "") ?? (rawRows.count + 1)
            currentRowCells = [:]
            nextFallbackCol = 0
        case "c":
            if let ref = attributes["r"], let col = Self.columnIndex(fromCellRef: ref) {
                currentCellCol = col
                nextFallbackCol = col + 1
            } else {
                currentCellCol = nextFallbackCol
                nextFallbackCol += 1
            }
            currentCellType = attributes["t"] ?? ""
            currentValue = ""
        case "v":
            insideV = true
        case "is":
            insideIS = true
        case "t":
            if insideIS { insideInlineT = true }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if insideV || insideInlineT { currentValue.append(string) }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "v":
            insideV = false
        case "t":
            insideInlineT = false
        case "is":
            insideIS = false
        case "c":
            let resolved: String
            if currentCellType == "s",
               let idx = Int(currentValue.trimmingCharacters(in: .whitespacesAndNewlines)),
               idx >= 0, idx < sharedStrings.count {
                resolved = sharedStrings[idx]
            } else {
                resolved = currentValue
            }
            let trimmed = resolved.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                currentRowCells[currentCellCol] = trimmed
            }
        case "row":
            if !currentRowCells.isEmpty {
                rawRows.append((rowIndex: currentRowIndex, cells: currentRowCells))
            }
        default:
            break
        }
    }

    static func columnIndex(fromCellRef ref: String) -> Int? {
        var col = 0
        var sawLetter = false
        for scalar in ref.unicodeScalars {
            if scalar.value >= 65 && scalar.value <= 90 {
                col = col * 26 + Int(scalar.value - 64)
                sawLetter = true
            } else if scalar.value >= 97 && scalar.value <= 122 {
                col = col * 26 + Int(scalar.value - 96)
                sawLetter = true
            } else {
                break
            }
        }
        return sawLetter ? (col - 1) : nil
    }
}
