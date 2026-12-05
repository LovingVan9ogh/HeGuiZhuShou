import Foundation

/// Stage 4 B1–B6: Pure-Swift, dependency-free `.xlsx` template generator.
/// Produces valid Office Open XML (.xlsx) workbooks with exact headers matching the app's importers,
/// requirement hints, example rows, and a dedicated `填写说明` worksheet.
/// Writes ONLY to the app's own sandbox Documents/导入模板 directory (never modifies user files).
enum ImportTemplateKind: String, CaseIterable, Identifiable, Sendable {
    case erp
    case gdv
    case ppl
    case vat
    case soTable

    var id: String { rawValue }

    var fileName: String {
        switch self {
        case .erp: return "合规助手-ERP导入模板.xlsx"
        case .gdv: return "合规助手-GDV导入模板.xlsx"
        case .ppl: return "合规助手-PPL导入模板.xlsx"
        case .vat: return "合规助手-VAT导入模板.xlsx"
        case .soTable: return "合规助手-对账表与批量新增SO模板.xlsx"
        }
    }

    var displayTitle: String {
        switch self {
        case .erp: return "ERP 导入模板（8列 · 不含SO号与厂家订单号）"
        case .gdv: return "GDV 导入模板（Simple表 · 店面ID默认4034802）"
        case .ppl: return "PPL 导入模板（9列 · 含预测单与阶段说明）"
        case .vat: return "VAT(ETI) 导入模板（8列 · 20位全电号）"
        case .soTable: return "对账表 / 批量新增SO模板（19列完整版）"
        }
    }
}

struct TemplateSheetSpec: Sendable {
    let name: String
    let rows: [[String]]
}

enum XLSXTemplateGenerator {

    /// Exports the requested `.xlsx` template into the app's sandbox Documents/导入模板 folder (or a custom directory for tests).
    static func exportTemplate(_ kind: ImportTemplateKind, toDirectory directory: URL? = nil) throws -> URL {
        let baseDir: URL
        if let directory {
            baseDir = directory
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            baseDir = docs.appendingPathComponent("导入模板", isDirectory: true)
        }
        try FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        let targetURL = baseDir.appendingPathComponent(kind.fileName)
        let data = generateWorkbookData(for: kind)
        try data.write(to: targetURL, options: [.atomic])
        return targetURL
    }

    static func generateWorkbookData(for kind: ImportTemplateKind) -> Data {
        let sheets = sheetSpecs(for: kind)
        return buildXLSX(sheets: sheets)
    }

    // MARK: - B1–B6 Exact Template Definitions

    static func sheetSpecs(for kind: ImportTemplateKind) -> [TemplateSheetSpec] {
        switch kind {
        case .erp:
            return [
                TemplateSheetSpec(
                    name: "ERP导入表",
                    rows: [
                        ["类型", "客户", "型号MPN", "数量", "日期", "出库单号", "序列号", "备注"],
                        ["必填：出库/入库/退货", "必填：客户全称", "必填：Apple MPN", "必填：整数", "必填：YYYY-MM-DD", "选填：XK-T-…(出库时填)", "选填：入库时填，逗号分隔", "选填：备注说明"],
                        ["出库", "示例客户科技有限公司", "MK2P4CH/A", "2", "2026-12-01", "XK-T-2026-12-01-0001", "", "示例行（填真实数据时请删除本行，可直接从第4行起填）"]
                    ]
                ),
                TemplateSheetSpec(
                    name: "填写说明",
                    rows: [
                        ["字段", "是否必填", "填写规范与说明"],
                        ["类型", "必填", "三选一：出库 / 入库 / 退货。"],
                        ["客户", "必填", "填写 ERP 内的客户全称（若是套货先报子公司，照实填子公司名称）。"],
                        ["型号MPN", "必填", "填写 Apple 产品代码（如 MK2P4CH/A、MG044CH/A）。"],
                        ["数量", "必填", "必须为整数（不能带单位或小数）。"],
                        ["日期", "必填", "格式 YYYY-MM-DD（如 2026-12-01）。"],
                        ["出库单号", "选填", "出库时填（如 XK-T-2026-12-01-0001）；入库/退货可留空。"],
                        ["序列号", "选填", "入库时可填，多台用英文逗号分隔；可留空。"],
                        ["备注", "选填", "可选补充说明。"],
                        ["特别提醒", "说明", "ERP 里没有 SO 号与厂家订单号，本模板不包含这两列；请不要编造。填好后在合规助手「导入ERP」中直接导入，无需改格式。"]
                    ]
                )
            ]

        case .gdv:
            // Exact Apple Reseller Template Simple sheet layout (A=storeID, B=MPN, C=sold, D=returns, E=stock, F..K reserved empty, L=type, M=error)
            return [
                TemplateSheetSpec(
                    name: "Simple",
                    rows: [
                        [
                            "公司或店面 ID",
                            "Apple 产品代码 MPN",
                            "渠道售出 - 已售数量",
                            "渠道售出 - 退货数量",
                            "可售产品库存量",
                            "", "", "", "", "", "",
                            "最终客户类型",
                            "错误"
                        ],
                        [
                            "选填：默认 4034802（留空自动补）",
                            "必填：Apple MPN",
                            "必填：已售整数(C)",
                            "必填：退货整数(D)",
                            "必填：可售库存整数(E)",
                            "", "", "", "", "", "",
                            "选填：最终客户类型(L，如 EN/BB/CQ)",
                            "选填：错误(M，可空)"
                        ],
                        [
                            "4034802",
                            "MK2P4CH/A",
                            "0",
                            "0",
                            "10",
                            "", "", "", "", "", "",
                            "EN",
                            "示例行（填真实数据时请删除本行，可直接从第4行起填）"
                        ]
                    ]
                ),
                TemplateSheetSpec(
                    name: "填写说明",
                    rows: [
                        ["列位与字段", "是否必填", "填写规范与说明"],
                        ["A列：公司或店面 ID", "选填（默认4034802）", "默认 4034802，留空导入时也会自动补为 4034802。"],
                        ["B列：Apple 产品代码 MPN", "必填", "填写 Apple 产品代码（如 MK2P4CH/A、MG044CH/A）。"],
                        ["C列：渠道售出 - 已售数量", "必填", "填写当周已售整数，无售出填 0。"],
                        ["D列：渠道售出 - 退货数量", "必填", "填写当周退货整数，无退货填 0。"],
                        ["E列：可售产品库存量", "必填", "填写截至该周的可售库存整数。"],
                        ["L列：最终客户类型", "选填", "按苹果模板填写最终客户类型代码（如 EN / BB / CQ / 2L），可留空。"],
                        ["M列：错误", "选填", "通常留空；若苹果校验报错会显示在此列。"],
                        ["自动计算与周次", "说明", "GDV 净售（C−D）由合规助手自动计算，不用填；所属周次在导入时通过日期选择器选定（不从文件名读），导入后自动锚定该周。"]
                    ]
                )
            ]

        case .ppl:
            return [
                TemplateSheetSpec(
                    name: "PPL导入表",
                    rows: [
                        ["OPTY编号", "客户", "型号MPN", "数量", "客户交付日期", "履单状态", "阶段", "销售订单编号", "采购订单编号"],
                        ["必填：OPTY-…", "必填：客户全称", "必填（预测单可空）", "必填整数（预测单可空）", "必填：YYYY-MM-DD", "选填：已履单/等待履单/已取消", "必填：见填写说明", "选填：可空", "选填：可空"],
                        ["OPTY-示例001", "示例客户科技有限公司", "MK2P4CH/A", "1", "2026-12-03", "等待履单", "客户已下单", "", ""]
                    ]
                ),
                TemplateSheetSpec(
                    name: "填写说明",
                    rows: [
                        ["字段", "是否必填", "填写规范与说明"],
                        ["OPTY编号", "必填", "如 OPTY-01525932。"],
                        ["客户", "必填", "请填写客户全称，与 ERP/PPL 系统保持一致。"],
                        ["型号MPN", "必填（预测单可空）", "无产品行的预测单（如办公用品预测）请留空，合规助手会自动归入「预测型 PPL」显示。"],
                        ["数量", "必填（预测单可空）", "整数；无产品行的预测单可留空。"],
                        ["客户交付日期", "必填", "格式 YYYY-MM-DD。"],
                        ["履单状态", "选填", "可选：已履单 / 等待履单 / 已取消。"],
                        ["阶段", "必填", "可选：资格审查 / 客户已下单 / 最终确定并批准 / 部分履单 / 已履单 / 交易失败。"],
                        ["销售订单编号", "选填", "可留空。"],
                        ["采购订单编号", "选填", "可留空。"],
                        ["特别提醒", "说明", "阶段为「交易失败」的 PPL 永不计入有效 PPL；无产品行的预测单（如办公用品）MPN 与数量留空即可。"]
                    ]
                )
            ]

        case .vat:
            return [
                TemplateSheetSpec(
                    name: "VAT导入表",
                    rows: [
                        ["发票号", "开票日期", "发票抬头", "价税合计", "查验状态", "查验结果", "查验时间", "上传日期"],
                        ["必填：20位全电号", "选填：YYYY-MM-DD", "选填：购方抬头全称", "选填：金额可空", "必填：查验成功/未查验/未查到/看不到", "选填：真票/…", "选填：YYYY-MM-DD HH:MM", "选填：YYYY-MM-DD可空"],
                        ["26222000000000000000", "2026-12-01", "示例客户科技有限公司", "9999.00", "查验成功", "示例行（真票，填真实数据时请删除本行）", "2026-12-02 10:00", "2026-12-02"]
                    ]
                ),
                TemplateSheetSpec(
                    name: "填写说明",
                    rows: [
                        ["字段", "是否必填", "填写规范与说明"],
                        ["发票号", "必填", "必须是 20 位全电发票号码（数字文本，避免科学计数法）。"],
                        ["开票日期", "选填", "格式 YYYY-MM-DD。"],
                        ["发票抬头", "选填", "开票购方企业全称。"],
                        ["价税合计", "选填", "可留空。"],
                        ["查验状态", "必填", "按 ETI 收票管理「查验状态」列如实填写：查验成功 / 未查验 / 未查到 / 看不到（也可填 查验失败）。"],
                        ["查验结果", "选填", "如实填 ETI 查验结果（如 真票 / 权限受限看不到 等）。"],
                        ["查验时间", "选填", "格式 YYYY-MM-DD HH:MM。"],
                        ["上传日期", "选填", "格式 YYYY-MM-DD，可留空。"],
                        ["特别提醒", "说明", "合规助手只读核对并每日提醒，绝不自动上传或修改 VAT(ETI) 系统。"]
                    ]
                )
            ]

        case .soTable:
            // Exact 19 columns from B5 & B6 matching taohuo-duizhang.xlsx
            return [
                TemplateSheetSpec(
                    name: "SO对账表",
                    rows: [
                        [
                            "SO号",
                            "订单编号",
                            "下单日",
                            "商品明细",
                            "PPL OPTY",
                            "PPL客户(建单时)",
                            "到货/ERP入库日",
                            "ERP报出日",
                            "ERP报出客户(先报子公司)",
                            "真实买家",
                            "GDV报送日",
                            "发票开票日",
                            "发票号",
                            "发票抬头",
                            "ETI上传日",
                            "30天截止日",
                            "剩几天",
                            "PPL要改成",
                            "状态"
                        ],
                        [
                            "必填(与订单编号至少填一项，出仓单号SO…无则留空)",
                            "必填(与SO号至少填一项，如LL…)",
                            "必填：YYYY-MM-DD",
                            "必填：型号×数量",
                            "选填：OPTY-…",
                            "选填：建单时客户",
                            "选填：YYYY-MM-DD",
                            "选填：YYYY-MM-DD",
                            "选填：ERP报出客户",
                            "选填：真实买家",
                            "选填：YYYY-MM-DD",
                            "选填：YYYY-MM-DD",
                            "选填：20位全电号",
                            "选填：发票抬头",
                            "选填：YYYY-MM-DD",
                            "自动算（不用填）",
                            "自动算（不用填）",
                            "选填：建议新PPL客户",
                            "选填：备注/状态"
                        ],
                        [
                            "示例-SO",
                            "LL20261201000001",
                            "2026-12-01",
                            "iPhone 17(MK2P4CH/A)×2",
                            "OPTY-示例",
                            "示例建单客户",
                            "2026-12-02",
                            "2026-12-03",
                            "示例子公司",
                            "示例真实买家",
                            "",
                            "",
                            "",
                            "",
                            "",
                            "",
                            "",
                            "示例真实买家",
                            "示例行（批量填真实数据时请删除本行，从第4行起填）"
                        ]
                    ]
                ),
                TemplateSheetSpec(
                    name: "填写说明",
                    rows: [
                        ["列号与字段", "是否必填", "填写规范与说明"],
                        ["1. SO号", "与订单编号至少填一项", "填写出仓单号（SO…）；还没有出仓单号就留空。"],
                        ["2. 订单编号", "与SO号至少填一项", "填写订单编号（如 LL…）。"],
                        ["3. 下单日", "必填", "格式 YYYY-MM-DD。"],
                        ["4. 商品明细", "必填", "填写 型号×数量（如 iPhone(MK2P4CH/A)×2），多型号可用分号分隔。"],
                        ["5–15. PPL/ERP/GDV/发票/ETI", "选填", "有多少填多少；日期统一 YYYY-MM-DD，发票号为 20 位全电号。"],
                        ["16. 30天截止日", "自动计算（不用填）", "由合规助手按「ERP报出日+30天」与「开票日+30天」取更早值自动计算。"],
                        ["17. 剩几天", "自动计算（不用填）", "由合规助手自动计算，不用手工填写。"],
                        ["18–19. PPL要改成 / 状态", "选填", "本地核对备注。"],
                        ["特别提醒", "说明", "ERP 里没有 SO 号与厂家订单号，请不要编造。本模板同样适用于「+ 新增SO」批量新增；批量导回时会先弹出差异预览（新增/修改明细），经您确认才写入，绝不静默覆盖。"]
                    ]
                )
            ]
        }
    }

    // MARK: - Minimal Valid OOXML (.xlsx) Builder (Uncompressed ZIP STORE + IEEE CRC-32)

    static func buildXLSX(sheets: [TemplateSheetSpec]) -> Data {
        var entries: [(name: String, data: Data)] = []

        // 1. [Content_Types].xml
        var sheetOverrides = ""
        for idx in sheets.indices {
            sheetOverrides += "<Override PartName=\"/xl/worksheets/sheet\(idx + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }
        let contentTypesXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
          <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
          \(sheetOverrides)
        </Types>
        """
        entries.append(("[Content_Types].xml", Data(contentTypesXML.utf8)))

        // 2. _rels/.rels
        let rootRelsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
        </Relationships>
        """
        entries.append(("_rels/.rels", Data(rootRelsXML.utf8)))

        // 3. xl/workbook.xml & xl/_rels/workbook.xml.rels
        var sheetTags = ""
        var relTags = ""
        for (idx, sheet) in sheets.enumerated() {
            let n = idx + 1
            sheetTags += "<sheet name=\"\(xmlEscape(sheet.name))\" sheetId=\"\(n)\" r:id=\"rId\(n)\"/>"
            relTags += "<Relationship Id=\"rId\(n)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(n).xml\"/>"
        }
        let styleRelId = sheets.count + 1
        relTags += "<Relationship Id=\"rId\(styleRelId)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"

        let workbookXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets>\(sheetTags)</sheets>
        </workbook>
        """
        entries.append(("xl/workbook.xml", Data(workbookXML.utf8)))

        let workbookRelsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          \(relTags)
        </Relationships>
        """
        entries.append(("xl/_rels/workbook.xml.rels", Data(workbookRelsXML.utf8)))

        // 4. xl/styles.xml (style 0 = normal, style 1 = bold header, style 2 = muted hint row)
        let stylesXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <fonts count="3">
            <font><sz val="11"/><name val="PingFang SC"/></font>
            <font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="PingFang SC"/></font>
            <font><i/><sz val="10"/><color rgb="FF475569"/><name val="PingFang SC"/></font>
          </fonts>
          <fills count="4">
            <fill><patternFill patternType="none"/></fill>
            <fill><patternFill patternType="gray125"/></fill>
            <fill><patternFill patternType="solid"><fgColor rgb="FF1E3A5F"/><bgColor indexed="64"/></patternFill></fill>
            <fill><patternFill patternType="solid"><fgColor rgb="FFF1F5F9"/><bgColor indexed="64"/></patternFill></fill>
          </fills>
          <borders count="1">
            <border><left/><right/><top/><bottom/><diagonal/></border>
          </borders>
          <cellStyleXfs count="1">
            <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
          </cellStyleXfs>
          <cellXfs count="3">
            <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
            <xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>
            <xf numFmtId="0" fontId="2" fillId="3" borderId="0" xfId="0" applyFont="1" applyFill="1"/>
          </cellXfs>
        </styleSheet>
        """
        entries.append(("xl/styles.xml", Data(stylesXML.utf8)))

        // 5. Worksheets using inlineStr (100% compatible with Excel, Numbers, WPS, and our SpreadsheetReader)
        for (idx, sheet) in sheets.enumerated() {
            let xml = buildWorksheetXML(rows: sheet.rows)
            entries.append(("xl/worksheets/sheet\(idx + 1).xml", Data(xml.utf8)))
        }

        return MiniZipWriter.createArchive(entries: entries)
    }

    private static func buildWorksheetXML(rows: [[String]]) -> String {
        let maxCols = rows.map(\.count).max() ?? 1
        var colsXML = "<cols>"
        for c in 1...maxCols {
            let width = (c <= 4) ? 24 : 20
            colsXML += "<col min=\"\(c)\" max=\"\(c)\" width=\"\(width)\" customWidth=\"1\"/>"
        }
        colsXML += "</cols>"

        var rowsXML = ""
        for (rIdx, cells) in rows.enumerated() {
            let excelRow = rIdx + 1
            let styleIdx = (excelRow == 1) ? 1 : (excelRow == 2 ? 2 : 0)
            rowsXML += "<row r=\"\(excelRow)\">"
            for (cIdx, val) in cells.enumerated() {
                guard !val.isEmpty else { continue }
                let ref = "\(columnLetters(for: cIdx))\(excelRow)"
                rowsXML += "<c r=\"\(ref)\" t=\"inlineStr\" s=\"\(styleIdx)\"><is><t>\(xmlEscape(val))</t></is></c>"
            }
            rowsXML += "</row>"
        }

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          \(colsXML)
          <sheetData>\(rowsXML)</sheetData>
        </worksheet>
        """
    }

    private static func columnLetters(for zeroBasedIndex: Int) -> String {
        var n = zeroBasedIndex + 1
        var result = ""
        while n > 0 {
            let rem = (n - 1) % 26
            result = String(UnicodeScalar(65 + rem)!) + result
            n = (n - 1) / 26
        }
        return result
    }

    private static func xmlEscape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

// MARK: - Minimal Pure-Swift ZIP Writer (STORE method 0 + IEEE 802.3 CRC-32)

private enum MiniZipWriter {
    private static let crcTable: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = crcTable[idx] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }

    static func createArchive(entries: [(name: String, data: Data)]) -> Data {
        var out = Data()
        var centralDirectory = Data()

        for entry in entries {
            let nameData = Data(entry.name.utf8)
            let payload = entry.data
            let crc = crc32(payload)
            let size = UInt32(payload.count)
            let localOffset = UInt32(out.count)

            // Local file header (30 bytes + name + data)
            appendUInt32(&out, 0x04034B50)
            appendUInt16(&out, 20)                // version needed
            appendUInt16(&out, 0x0800)            // UTF-8 filename flag
            appendUInt16(&out, 0)                 // compression method = STORE (0)
            appendUInt16(&out, 0)                 // mod time
            appendUInt16(&out, 0x5A21)            // mod date
            appendUInt32(&out, crc)
            appendUInt32(&out, size)
            appendUInt32(&out, size)
            appendUInt16(&out, UInt16(nameData.count))
            appendUInt16(&out, 0)                 // extra length
            out.append(nameData)
            out.append(payload)

            // Central directory header (46 bytes + name)
            appendUInt32(&centralDirectory, 0x02014B50)
            appendUInt16(&centralDirectory, 20)   // version made by
            appendUInt16(&centralDirectory, 20)   // version needed
            appendUInt16(&centralDirectory, 0x0800)
            appendUInt16(&centralDirectory, 0)    // STORE
            appendUInt16(&centralDirectory, 0)
            appendUInt16(&centralDirectory, 0x5A21)
            appendUInt32(&centralDirectory, crc)
            appendUInt32(&centralDirectory, size)
            appendUInt32(&centralDirectory, size)
            appendUInt16(&centralDirectory, UInt16(nameData.count))
            appendUInt16(&centralDirectory, 0)    // extra len
            appendUInt16(&centralDirectory, 0)    // comment len
            appendUInt16(&centralDirectory, 0)    // disk number
            appendUInt16(&centralDirectory, 0)    // internal attr
            appendUInt32(&centralDirectory, 0)    // external attr
            appendUInt32(&centralDirectory, localOffset)
            centralDirectory.append(nameData)
        }

        let cdOffset = UInt32(out.count)
        let cdSize = UInt32(centralDirectory.count)
        out.append(centralDirectory)

        // End of central directory record (22 bytes)
        appendUInt32(&out, 0x06054B50)
        appendUInt16(&out, 0)
        appendUInt16(&out, 0)
        appendUInt16(&out, UInt16(entries.count))
        appendUInt16(&out, UInt16(entries.count))
        appendUInt32(&out, cdSize)
        appendUInt32(&out, cdOffset)
        appendUInt16(&out, 0)

        return out
    }

    private static func appendUInt16(_ data: inout Data, _ value: UInt16) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private static func appendUInt32(_ data: inout Data, _ value: UInt32) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
}
