import Foundation

// MARK: - 1. SO Reconciliation Table Importer (taohuo-duizhang.xlsx, strictly read-only)

struct SOImportResult: Sendable {
    let fileName: String
    let sheetName: String
    let records: [SORecord]
    let workflowNotes: [(title: String, body: String)]
}

enum SOExcelImporter {

    static func importFile(at url: URL) throws -> SOImportResult {
        let sheets = try SpreadsheetReader.readFile(at: url)
        let fileName = url.lastPathComponent

        // Prefer "SO对账表" sheet, else first sheet with SO号 header
        let targetSheet = sheets.first { $0.name.contains("SO") || $0.name.contains("对账") } ?? sheets[0]
        guard let headerRow = targetSheet.rows.first else {
            throw SpreadsheetReadError.emptyWorkbook
        }

        let colMap = buildColumnMap(headers: headerRow.cells)
        let soCol = colMap["so"] ?? 0

        var records: [SORecord] = []
        for parsedRow in targetSheet.rows.dropFirst() {
            let cells = parsedRow.cells
            let soNum = cell(cells, at: soCol)
            let orderNum = cell(cells, at: colMap["orderNumber"])
            let productDetails = cell(cells, at: colMap["productDetails"])

            // Skip blank rows or template header-hint rows (Row 2 in blank Stage 4 xlsx template)
            guard !soNum.isEmpty || !orderNum.isEmpty else { continue }
            if soNum.contains("必填") || soNum.contains("至少填一项") || orderNum.contains("必填") || orderNum.contains("至少填一项") {
                continue
            }

            let statusNote = cell(cells, at: colMap["status"])
            let isTemplate = soNum.contains("示例") || orderNum.contains("示例") || statusNote.contains("示例行")

            let rec = SORecord(
                soNumber: soNum,
                orderNumber: orderNum.isEmpty ? nil : orderNum,
                orderDate: DateParsing.parse(cell(cells, at: colMap["orderDate"])),
                productDetails: productDetails.isEmpty ? nil : productDetails,
                pplOpty: cell(cells, at: colMap["pplOpty"]),
                pplInitialCustomer: cell(cells, at: colMap["pplInitialCustomer"]),
                erpInboundDate: DateParsing.parse(cell(cells, at: colMap["erpInboundDate"])),
                erpOutboundDate: DateParsing.parse(cell(cells, at: colMap["erpOutboundDate"])),
                erpReportedCustomer: cell(cells, at: colMap["erpReportedCustomer"]),
                realBuyer: cell(cells, at: colMap["realBuyer"]),
                gdvReportedDate: DateParsing.parse(cell(cells, at: colMap["gdvReportedDate"])),
                invoiceDate: DateParsing.parse(cell(cells, at: colMap["invoiceDate"])),
                invoiceNumber: cell(cells, at: colMap["invoiceNumber"]),
                invoiceTitle: cell(cells, at: colMap["invoiceTitle"]),
                etiUploadDate: DateParsing.parse(cell(cells, at: colMap["etiUploadDate"])),
                pplTargetCustomer: cell(cells, at: colMap["pplTargetCustomer"]),
                manualStatusNote: statusNote,
                localStoreID: {
                    let s = cell(cells, at: colMap["storeID"])
                    return s.isEmpty ? ComplianceDefaults.defaultStoreID : s
                }(),
                localMPN: cell(cells, at: colMap["mpn"]),
                localNetOutboundQty: parseInt(cell(cells, at: colMap["qty"])),
                localVendorOrderNumber: cell(cells, at: colMap["vendorOrder"]),
                localOutboundNumber: cell(cells, at: colMap["outboundNumber"]),
                isTemplateRow: isTemplate,
                sourceFileName: fileName
            )
            records.append(rec)
        }

        // Also parse optional "流程对照" reference sheet if present
        var notes: [(String, String)] = []
        if let guideSheet = sheets.first(where: { $0.name.contains("流程") }) {
            for row in guideSheet.rows.dropFirst() {
                let k = cell(row.cells, at: 0)
                let v = cell(row.cells, at: 1)
                if !k.isEmpty && !v.isEmpty {
                    notes.append((k, v))
                }
            }
        }

        return SOImportResult(
            fileName: fileName,
            sheetName: targetSheet.name,
            records: records,
            workflowNotes: notes
        )
    }

    private static func buildColumnMap(headers: [String]) -> [String: Int] {
        var map: [String: Int] = [:]
        for (idx, raw) in headers.enumerated() {
            let h = raw.replacingOccurrences(of: " ", with: "").lowercased()
            if h.contains("so号") || h == "so" { map["so"] = idx }
            else if h.contains("订单编号") || h == "ordernumber" { map["orderNumber"] = idx }
            else if h.contains("下单日") { map["orderDate"] = idx }
            else if h.contains("商品明细") || h.contains("产品明细") { map["productDetails"] = idx }
            else if h.contains("opty") { map["pplOpty"] = idx }
            else if h.contains("ppl客户") || h.contains("建单时") || h.contains("假ppl") { map["pplInitialCustomer"] = idx }
            else if h.contains("入库日") || h.contains("到货") { map["erpInboundDate"] = idx }
            else if h.contains("报出日") { map["erpOutboundDate"] = idx }
            else if h.contains("报出客户") || h.contains("子公司") { map["erpReportedCustomer"] = idx }
            else if h.contains("真实买家") || h.contains("真买家") { map["realBuyer"] = idx }
            else if h.contains("gdv") { map["gdvReportedDate"] = idx }
            else if h.contains("开票日") { map["invoiceDate"] = idx }
            else if h.contains("发票号") { map["invoiceNumber"] = idx }
            else if h.contains("发票抬头") || h.contains("抬头") { map["invoiceTitle"] = idx }
            else if h.contains("eti") || h.contains("vat") || h.contains("上传日") { map["etiUploadDate"] = idx }
            else if h.contains("要改成") || h.contains("改成") { map["pplTargetCustomer"] = idx }
            else if h == "状态" || h.contains("备注") { map["status"] = idx }
            else if h.contains("店面id") || h.contains("公司id") || h.contains("storeid") { map["storeID"] = idx }
            else if h.contains("mpn") || h.contains("产品代码") { map["mpn"] = idx }
            else if h.contains("数量") || h.contains("净出库") { map["qty"] = idx }
            else if h.contains("厂家订单") { map["vendorOrder"] = idx }
            else if h.contains("出库号") { map["outboundNumber"] = idx }
        }
        return map
    }

    private static func cell(_ cells: [String], at index: Int?) -> String {
        guard let idx = index, idx >= 0, idx < cells.count else { return "" }
        return cells[idx].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseInt(_ raw: String) -> Int? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if let i = Int(t) { return i }
        if let d = Double(t) { return Int(d.rounded()) }
        return nil
    }
}

// MARK: - 2. GDV Apple Reseller Template Importer (/tmp/gdv-template.xlsx, Simple sheet)

enum GDVTemplateImporter {

    /// Parses Apple Reseller Template:
    /// - Sheet: `Simple` (Row 1 = column names, Row 2 = descriptions, Row 3+ = data)
    /// - Columns: A(0) storeID, B(1) MPN, C(2) soldQty, D(3) returnQty, E(4) stockQty, L(11) customerType, M(12) error
    /// - Stage 3 Item 13: Week is ALWAYS picked by user via date picker (NOT read from filename).
    static func importFile(at url: URL, selectedWeekDate: Date? = nil, calendar: Calendar = .current) throws -> GDVDataset {
        let sheets = try SpreadsheetReader.readFile(at: url)
        let fileName = url.lastPathComponent

        let simpleSheet = sheets.first { $0.name.caseInsensitiveCompare("Simple") == .orderedSame }
            ?? sheets.first { sheet in
                guard let first = sheet.rows.first else { return false }
                let joined = first.cells.joined(separator: " ").uppercased()
                return joined.contains("MPN") || joined.contains("公司或店面")
            }

        guard let sheet = simpleSheet else {
            throw SpreadsheetReadError.missingExpectedSheet("Simple（苹果 Reseller Template）")
        }

        // Determine column indices from Row 1 headers with exact template defaults (A=0, B=1, C=2, D=3, E=4, L=11, M=12)
        var colStore = 0
        var colMPN = 1
        var colSold = 2
        var colReturn = 3
        var colStock = 4
        var colCustomerType = 11
        var colError = 12

        if let headerRow = sheet.rows.first {
            for (idx, raw) in headerRow.cells.enumerated() {
                let h = raw.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if h.contains("公司或店面") || h.contains("店面id") || h.contains("store id") { colStore = idx }
                else if h.contains("mpn") || h.contains("产品代码") { colMPN = idx }
                else if h.contains("已售") || h.contains("sold") { colSold = idx }
                else if h.contains("退货") || h.contains("return") { colReturn = idx }
                else if (!h.contains("非可售") && (h.contains("可售产品库存") || h.contains("gdv库存"))) || (h.contains("sellable") && !h.contains("non-sellable")) { colStock = idx }
                else if h.contains("最终客户类型") || h.contains("类型") || h.contains("customer type") { colCustomerType = idx }
                else if h == "错误" || h.hasPrefix("错误") || h == "error" { colError = idx }
            }
        }

        // Data starts at Excel Row 3 (Row 1 = headers, Row 2 = field descriptions in Apple Reseller Template)
        var parsedRows: [GDVTemplateRow] = []
        for row in sheet.rows {
            if row.excelRowNumber <= 2 { continue }
            let rawStoreID = safeCell(row.cells, colStore)
            let mpn = safeCell(row.cells, colMPN)
            let errorMsg = safeCell(row.cells, colError)

            // Guard against non-data description or template example rows
            if mpn.isEmpty { continue }
            if rawStoreID.contains("公司或店面") || rawStoreID.contains("仓库、商店") || rawStoreID.contains("必填")
                || mpn.contains("Apple 产品代码") || mpn.contains("必填") || mpn.contains("示例")
                || errorMsg.contains("示例行") {
                continue
            }
            let storeID = rawStoreID.isEmpty ? ComplianceDefaults.defaultStoreID : rawStoreID

            let soldQty = parseInt(safeCell(row.cells, colSold)) ?? 0
            let returnQty = parseInt(safeCell(row.cells, colReturn)) ?? 0
            let stockQty = parseInt(safeCell(row.cells, colStock))
            let customerType = safeCell(row.cells, colCustomerType)

            parsedRows.append(GDVTemplateRow(
                rowNumber: row.excelRowNumber,
                storeID: storeID,
                mpn: mpn,
                soldQty: soldQty,
                returnQty: returnQty,
                stockQty: stockQty,
                customerType: customerType,
                errorMessage: errorMsg
            ))
        }

        let chosenDate = calendar.startOfDay(for: selectedWeekDate ?? DateParsing.previousGDVWeekMonday(before: Date(), calendar: calendar))
        let window = DateParsing.gdvWeekWindow(containing: chosenDate, calendar: calendar)
        return GDVDataset(
            fileName: fileName,
            weekLabel: window.shortLabel,
            weekAnchorDate: window.monday,
            selectedWeekDate: chosenDate,
            fileWeekDate: chosenDate,
            sheetName: sheet.name,
            importedAt: Date(),
            rows: parsedRows
        )
    }

    private static func safeCell(_ cells: [String], _ index: Int) -> String {
        guard index >= 0, index < cells.count else { return "" }
        return cells[index].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseInt(_ raw: String) -> Int? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if let i = Int(t) { return i }
        if let d = Double(t) { return Int(d.rounded()) }
        return nil
    }
}

// MARK: - 3. Assistant ERP Read-Only File Importer (JSON / XLSX / CSV — NO SQL, NO Tailscale, NO passwords)

enum ERPImportError: LocalizedError {
    case unreadable(String)
    case invalidFormat(String)

    var errorDescription: String? {
        switch self {
        case .unreadable(let m): return "无法读取助理 ERP 文件：\(m)"
        case .invalidFormat(let m): return "ERP 文件格式无法解析：\(m)"
        }
    }
}

enum ERPFileImporter {

    static func importFile(at url: URL) throws -> ERPDataset {
        let ext = url.pathExtension.lowercased()
        let fileName = url.lastPathComponent

        if ext == "json" {
            let data: Data
            do {
                data = try Data(contentsOf: url, options: [.mappedIfSafe])
            } catch {
                throw ERPImportError.unreadable(error.localizedDescription)
            }
            return try parseJSON(data: data, fileName: fileName)
        }

        // XLSX / CSV / TSV
        let sheets = try SpreadsheetReader.readFile(at: url)
        guard let sheet = sheets.first, let headerRow = sheet.rows.first else {
            throw ERPImportError.invalidFormat("表格为空")
        }
        return parseSpreadsheet(sheet: sheet, headers: headerRow.cells, fileName: fileName)
    }

    static func parseJSON(data: Data, fileName: String) throws -> ERPDataset {
        let jsonObj: Any
        do {
            jsonObj = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            throw ERPImportError.invalidFormat("JSON 语法错误：\(error.localizedDescription)")
        }

        var rawArray: [[String: Any]] = []
        var exportedAt: Date?
        var sourceLabel = "助理只读拉取（muse_ro）"

        if let arr = jsonObj as? [[String: Any]] {
            rawArray = arr
        } else if let dict = jsonObj as? [String: Any] {
            if let ts = stringValue(dict, keys: ["exportedAt", "exported_at", "fetchedAt", "fetched_at", "generatedAt", "拉取时间", "导出时间"]) {
                exportedAt = DateParsing.parseTimestamp(ts)
            }
            if let src = stringValue(dict, keys: ["source", "account", "来源", "口径"]), !src.isEmpty {
                sourceLabel = src
            }
            let listKeys = ["records", "rows", "data", "items", "soList", "orders"]
            for k in listKeys {
                if let arr = dict[k] as? [[String: Any]] {
                    rawArray = arr
                    break
                }
            }
        } else {
            throw ERPImportError.invalidFormat("JSON 顶层需为数组或包含 records/rows/data 数组的对象")
        }

        let records = rawArray.compactMap { parseJSONRecord($0) }
        return ERPDataset(
            fileName: fileName,
            importedAt: Date(),
            exportedAt: exportedAt,
            sourceLabel: sourceLabel,
            records: records
        )
    }

    private static func parseJSONRecord(_ dict: [String: Any]) -> ERPFileRecord? {
        let so = stringValue(dict, keys: ["soNumber", "so_number", "so", "SO", "SO号", "soNo", "orderNo"]) ?? ""
        let rawStoreID = stringValue(dict, keys: ["storeId", "storeID", "store_id", "companyId", "公司ID", "店面ID", "公司或店面ID"]) ?? ""
        let mpn = stringValue(dict, keys: ["mpn", "MPN", "productCode", "产品代码", "料号"]) ?? ""

        // Allow rows keyed by SO or by MPN (storeID defaults to 4034802)
        guard !so.isEmpty || !mpn.isEmpty else { return nil }
        let storeID = rawStoreID.isEmpty ? ComplianceDefaults.defaultStoreID : rawStoreID

        return ERPFileRecord(
            soNumber: so,
            vendorOrderNumber: stringValue(dict, keys: ["vendorOrderNumber", "vendor_order_number", "vendorOrderNo", "factoryOrderNo", "厂家订单号"]) ?? "",
            outboundNumber: stringValue(dict, keys: ["outboundNumber", "outbound_number", "outboundNo", "出库号", "出库单号"]) ?? "",
            storeID: storeID,
            mpn: mpn,
            isInbound: boolValue(dict, keys: ["isInbound", "is_inbound", "inbound", "入没入库", "已入库", "入库状态"]),
            inboundDate: DateParsing.parse(stringValue(dict, keys: ["inboundDate", "inbound_date", "erpInboundDate", "入库日", "入库日期", "到货日"])),
            isOutboundReported: boolValue(dict, keys: ["isOutboundReported", "is_outbound_reported", "isOutbound", "reported", "报没报出", "已报出", "报出状态"]),
            outboundDate: DateParsing.parse(stringValue(dict, keys: ["outboundDate", "outbound_date", "erpOutboundDate", "报出日", "出库日", "出库日期"])),
            outboundCustomer: stringValue(dict, keys: ["outboundCustomer", "outbound_customer", "customer", "erpCustomer", "报出客户", "出库客户", "客户名称"]) ?? "",
            inboundQuantity: intValue(dict, keys: ["inboundQuantity", "inbound_quantity", "inboundQty", "入库数量", "已入库数"]),
            outboundQuantity: intValue(dict, keys: ["outboundQuantity", "outbound_quantity", "outboundQty", "qty", "quantity", "出库数量", "已出库数"]),
            returnQuantity: intValue(dict, keys: ["returnQuantity", "return_quantity", "returnQty", "returns", "退货数量"]),
            netOutboundQuantity: intValue(dict, keys: ["netOutboundQuantity", "net_outbound_quantity", "netOutbound", "netQty", "净出库", "净出库数"]),
            stockBalance: intValue(dict, keys: ["stockBalance", "stock_balance", "cumulativeStock", "库存结余", "结余库存", "当前库存"]),
            isFakeOutbound: boolValue(dict, keys: ["isFakeOutbound", "is_fake_outbound", "fakeOutbound", "isSubsidiary", "是否假出库", "假出库"]),
            modelSpec: stringValue(dict, keys: ["modelSpec", "model_spec", "model", "productName", "型号", "商品名称"]) ?? ""
        )
    }

    private static func parseSpreadsheet(sheet: ParsedSheet, headers: [String], fileName: String) -> ERPDataset {
        var col: [String: Int] = [:]
        for (idx, raw) in headers.enumerated() {
            let h = raw.replacingOccurrences(of: " ", with: "").lowercased()
            if h.contains("so号") || h == "so" || h == "sonumber" || h == "so_number" { col["so"] = idx }
            else if h == "类型" || h.contains("单据类型") || h == "type" || h == "recordtype" { col["type"] = idx }
            else if h.contains("厂家订单") || h.contains("vendororder") { col["vendor"] = idx }
            else if h.contains("出库号") || h.contains("出库单号") || h.contains("outboundno") || h.contains("outboundnumber") { col["outboundNo"] = idx }
            else if h.contains("店面id") || h.contains("公司id") || h.contains("storeid") || h.contains("store_id") { col["storeID"] = idx }
            else if h.contains("mpn") || h.contains("产品代码") || h.contains("型号mpn") { col["mpn"] = idx }
            else if h.contains("入没入库") || h.contains("入库状态") || h == "isinbound" { col["isInbound"] = idx }
            else if h.contains("入库日") || h.contains("inbounddate") { col["inboundDate"] = idx }
            else if h.contains("报没报出") || h.contains("报出状态") || h == "isoutboundreported" { col["isOutbound"] = idx }
            else if h.contains("报出日") || h.contains("出库日") || h.contains("outbounddate") { col["outboundDate"] = idx }
            else if h == "日期" || h == "date" { col["date"] = idx }
            else if h.contains("报出客户") || h.contains("出库客户") || h.contains("客户") || h.contains("customer") { col["customer"] = idx }
            else if h.contains("净出库") || h.contains("netoutbound") { col["netQty"] = idx }
            else if h.contains("退货") || h.contains("return") { col["retQty"] = idx }
            else if h.contains("入库数") || h == "inboundqty" || h == "inboundquantity" { col["inQty"] = idx }
            else if h.contains("库存结余") || h.contains("结余库存") || h == "stockbalance" { col["stockBalance"] = idx }
            else if h.contains("假出库") || h == "isfakeoutbound" { col["isFake"] = idx }
            else if h.contains("序列号") || h == "serial" || h == "serialnumbers" { col["serial"] = idx }
            else if h.contains("备注") || h == "note" || h == "remark" { col["note"] = idx }
            else if h.contains("出库数") || h.contains("数量") || h == "qty" || h == "outboundqty" { col["outQty"] = idx }
            else if h.contains("型号") || h.contains("商品") || h.contains("model") { col["model"] = idx }
        }

        var records: [ERPFileRecord] = []
        for row in sheet.rows.dropFirst() {
            let cells = row.cells
            let so = cell(cells, col["so"])
            let rawSid = cell(cells, col["storeID"])
            let mpn = cell(cells, col["mpn"])
            let recType = cell(cells, col["type"])
            let customer = cell(cells, col["customer"])
            let note = cell(cells, col["note"])
            // Skip template instruction/example helper rows
            if recType.contains("必填") || mpn.contains("必填") || customer.contains("示例") || note.contains("示例行") { continue }
            guard !so.isEmpty || !mpn.isEmpty else { continue }
            let sid = rawSid.isEmpty ? ComplianceDefaults.defaultStoreID : rawSid

            let genericDate = DateParsing.parse(cell(cells, col["date"]))
            let qtyVal = parseIntString(cell(cells, col["outQty"]))
            var isInbound = parseBoolString(cell(cells, col["isInbound"]))
            var inboundDate = DateParsing.parse(cell(cells, col["inboundDate"]))
            var isOutbound = parseBoolString(cell(cells, col["isOutbound"]))
            var outboundDate = DateParsing.parse(cell(cells, col["outboundDate"]))
            var inboundQty = parseIntString(cell(cells, col["inQty"]))
            var outboundQty = qtyVal
            var returnQty = parseIntString(cell(cells, col["retQty"]))
            var netQty = parseIntString(cell(cells, col["netQty"]))

            // Support Stage 4 B1 template `类型` column (出库 / 入库 / 退货)
            if recType == "入库" {
                isInbound = true
                inboundDate = inboundDate ?? genericDate
                inboundQty = inboundQty ?? qtyVal
                isOutbound = false
                outboundQty = nil
                netQty = nil
            } else if recType == "退货" {
                isOutbound = true
                outboundDate = outboundDate ?? genericDate
                returnQty = returnQty ?? qtyVal
                outboundQty = 0
                if let q = qtyVal { netQty = -abs(q) }
            } else if recType == "出库" || (recType.isEmpty && genericDate != nil) {
                isOutbound = isOutbound ?? true
                outboundDate = outboundDate ?? genericDate
                if netQty == nil, let o = outboundQty { netQty = o - (returnQty ?? 0) }
            }

            let serials = cell(cells, col["serial"])

            records.append(ERPFileRecord(
                soNumber: so,
                vendorOrderNumber: cell(cells, col["vendor"]),
                outboundNumber: cell(cells, col["outboundNo"]),
                storeID: sid,
                mpn: mpn,
                isInbound: isInbound,
                inboundDate: inboundDate,
                isOutboundReported: isOutbound,
                outboundDate: outboundDate,
                outboundCustomer: customer,
                inboundQuantity: inboundQty,
                outboundQuantity: outboundQty,
                returnQuantity: returnQty,
                netOutboundQuantity: netQty,
                stockBalance: parseIntString(cell(cells, col["stockBalance"])),
                isFakeOutbound: parseBoolString(cell(cells, col["isFake"])),
                recordType: recType.isEmpty ? nil : recType,
                serialNumbers: serials.isEmpty ? nil : serials,
                note: note.isEmpty ? nil : note,
                modelSpec: cell(cells, col["model"])
            ))
        }

        return ERPDataset(
            fileName: fileName,
            importedAt: Date(),
            exportedAt: nil,
            sourceLabel: "助理只读拉取（文件）",
            records: records
        )
    }

    // MARK: - Helpers

    private static func stringValue(_ dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let val = dict[key], !(val is NSNull) {
                if let s = val as? String {
                    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { return t }
                } else if let n = val as? NSNumber {
                    return n.stringValue
                }
            }
        }
        return nil
    }

    private static func intValue(_ dict: [String: Any], keys: [String]) -> Int? {
        for key in keys {
            if let val = dict[key], !(val is NSNull) {
                if let i = val as? Int { return i }
                if let d = val as? Double { return Int(d.rounded()) }
                if let s = val as? String, let parsed = parseIntString(s) { return parsed }
            }
        }
        return nil
    }

    private static func boolValue(_ dict: [String: Any], keys: [String]) -> Bool? {
        for key in keys {
            if let val = dict[key], !(val is NSNull) {
                if let b = val as? Bool { return b }
                if let n = val as? NSNumber { return n.intValue != 0 }
                if let s = val as? String, let parsed = parseBoolString(s) { return parsed }
            }
        }
        return nil
    }

    private static func parseBoolString(_ raw: String) -> Bool? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty else { return nil }
        if ["true", "1", "yes", "y", "是", "已入库", "已报出", "已出库"].contains(s) { return true }
        if ["false", "0", "no", "n", "否", "未入库", "未报出", "未出库"].contains(s) { return false }
        return nil
    }

    private static func parseIntString(_ raw: String) -> Int? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if let i = Int(t) { return i }
        if let d = Double(t) { return Int(d.rounded()) }
        return nil
    }

    private static func cell(_ cells: [String], _ idx: Int?) -> String {
        guard let i = idx, i >= 0, i < cells.count else { return "" }
        return cells[i].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Reference JSON schema shown in-app so the assistant can drop files directly into 合规助手.
    static let referenceJSONExample: String = """
{
  "exportedAt": "2026-12-03T12:02:00+08:00",
  "source": "助理只读拉取（muse_ro）",
  "records": [
    {
      "soNumber": "SO-20261106-08",
      "vendorOrderNumber": "VND-20261106-8841",
      "outboundNumber": "CK-20261130-0092",
      "storeId": "4034802",
      "mpn": "MG044CH/A",
      "isInbound": true,
      "inboundDate": "2026-11-28",
      "isOutboundReported": true,
      "outboundDate": "2026-11-30",
      "outboundCustomer": "自己子公司A",
      "outboundQuantity": 12,
      "returnQuantity": 0,
      "netOutboundQuantity": 12,
      "modelSpec": "MacBook Air 13 M4"
    }
  ]
}
"""
}

// MARK: - 4. Assistant PPL Read-Only File Importer (JSON / XLSX / CSV)

enum PPLImportError: LocalizedError {
    case unreadable(String)
    case invalidFormat(String)

    var errorDescription: String? {
        switch self {
        case .unreadable(let m): return "无法读取助理 PPL 文件：\(m)"
        case .invalidFormat(let m): return "PPL 文件格式无法解析：\(m)"
        }
    }
}

enum PPLFileImporter {

    static func importFile(at url: URL) throws -> PPLDataset {
        let ext = url.pathExtension.lowercased()
        let fileName = url.lastPathComponent

        if ext == "json" {
            let data: Data
            do {
                data = try Data(contentsOf: url, options: [.mappedIfSafe])
            } catch {
                throw PPLImportError.unreadable(error.localizedDescription)
            }
            return try parseJSON(data: data, fileName: fileName)
        }

        let sheets = try SpreadsheetReader.readFile(at: url)
        guard let sheet = sheets.first, let headerRow = sheet.rows.first else {
            throw PPLImportError.invalidFormat("表格为空")
        }
        return parseSpreadsheet(sheet: sheet, headers: headerRow.cells, fileName: fileName)
    }

    static func parseJSON(data: Data, fileName: String) throws -> PPLDataset {
        let jsonObj: Any
        do {
            jsonObj = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            throw PPLImportError.invalidFormat("JSON 语法错误：\(error.localizedDescription)")
        }

        var rawArray: [[String: Any]] = []
        var exportedAt: Date?
        var sourceLabel = "助理只读导出（Partner Gateway）"

        if let arr = jsonObj as? [[String: Any]] {
            rawArray = arr
        } else if let dict = jsonObj as? [String: Any] {
            if let ts = str(dict, keys: ["exportedAt", "exported_at", "fetchedAt", "generatedAt", "拉取时间", "导出时间"]) {
                exportedAt = DateParsing.parseTimestamp(ts)
            }
            if let src = str(dict, keys: ["source", "来源", "口径"]), !src.isEmpty {
                sourceLabel = src
            }
            for k in ["records", "rows", "data", "items", "opportunities"] {
                if let arr = dict[k] as? [[String: Any]] {
                    rawArray = arr
                    break
                }
            }
        } else {
            throw PPLImportError.invalidFormat("JSON 顶层需为数组或包含 records 数组的对象")
        }

        let records = rawArray.compactMap { parseJSONRecord($0) }
        return PPLDataset(
            fileName: fileName,
            importedAt: Date(),
            exportedAt: exportedAt,
            sourceLabel: sourceLabel,
            records: records
        )
    }

    private static func parseJSONRecord(_ dict: [String: Any]) -> PPLFileRecord? {
        let opty = str(dict, keys: ["opty", "optyNumber", "opty_number", "pplOpty", "OPTY", "OPTY编号", "业务机会编号"]) ?? ""
        let customer = str(dict, keys: ["customer", "customerName", "accountName", "客户", "建单客户", "PPL客户"]) ?? ""
        let mpn = str(dict, keys: ["mpn", "MPN", "productCode", "产品代码", "型号"]) ?? ""
        let stage = str(dict, keys: ["stage", "stageName", "阶段", "机会阶段"]) ?? ""
        let explicitUnavail = str(dict, keys: ["unavailableReason", "unavailable_reason", "error", "不可见原因"])
        let readStatusRaw = str(dict, keys: ["readStatus", "read_status", "status", "读取状态"]) ?? ""

        let isUnavailFlag = (explicitUnavail != nil)
            || isUnavailableMarker(readStatusRaw)
            || isUnavailableMarker(stage)
            || isUnavailableMarker(customer)

        guard !opty.isEmpty || !customer.isEmpty || !mpn.isEmpty || isUnavailFlag else { return nil }

        let reason: String?
        if let explicit = explicitUnavail, !explicit.isEmpty {
            reason = explicit
        } else if isUnavailFlag {
            reason = !readStatusRaw.isEmpty ? readStatusRaw : "PPL 记录权限受限或系统读不到"
        } else {
            reason = nil
        }

        return PPLFileRecord(
            opty: opty,
            opportunityName: str(dict, keys: ["opportunityName", "opportunity_name", "name", "title", "机会名称", "业务机会名称", "项目名称"]),
            customer: isUnavailableMarker(customer) ? "" : customer,
            mpn: isUnavailableMarker(mpn) ? "" : mpn,
            quantity: intVal(dict, keys: ["quantity", "qty", "数量"]),
            deliveryDate: DateParsing.parse(str(dict, keys: ["deliveryDate", "delivery_date", "customerDeliveryDate", "交付日期", "客户交付日期", "产品行客户交付日期"])),
            isFulfilled: boolVal(dict, keys: ["isFulfilled", "is_fulfilled", "fulfilled", "是否已履单", "已履单", "履单状态"]),
            stage: isUnavailableMarker(stage) ? "" : stage,
            isForecast: boolVal(dict, keys: ["isForecast", "is_forecast", "forecast", "是否预测", "预测型"]),
            unavailableReason: reason
        )
    }

    private static func parseSpreadsheet(sheet: ParsedSheet, headers: [String], fileName: String) -> PPLDataset {
        var col: [String: Int] = [:]
        for (idx, raw) in headers.enumerated() {
            let h = raw.replacingOccurrences(of: " ", with: "").lowercased()
            if h.contains("opty") || h.contains("业务机会编号") { col["opty"] = idx }
            else if h.contains("机会名称") || h.contains("项目名称") || h == "opportunityname" || h == "name" { col["optyName"] = idx }
            else if h.contains("销售订单") || h == "salesorder" || h == "salesordernumber" { col["salesOrder"] = idx }
            else if h.contains("采购订单") || h == "purchaseorder" || h == "purchaseordernumber" { col["purchaseOrder"] = idx }
            else if h.contains("交付") || h.contains("delivery") { col["delivery"] = idx }
            else if h.contains("客户") || h.contains("customer") || h.contains("account") { col["customer"] = idx }
            else if h.contains("mpn") || h.contains("产品代码") || h.contains("型号") { col["mpn"] = idx }
            else if h.contains("数量") || h == "qty" || h == "quantity" { col["qty"] = idx }
            else if h.contains("履单") || h.contains("fulfill") { col["fulfilled"] = idx }
            else if h.contains("阶段") || h.contains("stage") { col["stage"] = idx }
            else if h.contains("预测") || h == "isforecast" || h == "forecast" { col["forecast"] = idx }
            else if h.contains("不可见") || h.contains("看不到") || h.contains("原因") || h.contains("unavail") { col["unavail"] = idx }
        }

        var records: [PPLFileRecord] = []
        for row in sheet.rows.dropFirst() {
            let cells = row.cells
            let opty = cell(cells, col["opty"])
            let customer = cell(cells, col["customer"])
            let mpn = cell(cells, col["mpn"])
            let stage = cell(cells, col["stage"])
            let unavail = cell(cells, col["unavail"])
            let fulfillRaw = cell(cells, col["fulfilled"])
            let salesOrder = cell(cells, col["salesOrder"])
            let purchaseOrder = cell(cells, col["purchaseOrder"])

            if opty.contains("必填") || customer.contains("示例") { continue }
            let isUnavail = !unavail.isEmpty || isUnavailableMarker(stage) || isUnavailableMarker(customer)
            guard !opty.isEmpty || !customer.isEmpty || !mpn.isEmpty || isUnavail else { continue }

            let effectiveStage = stage.isEmpty && fulfillRaw.contains("取消") ? "交易失败" : stage

            records.append(PPLFileRecord(
                opty: opty,
                opportunityName: {
                    let n = cell(cells, col["optyName"])
                    return n.isEmpty ? nil : n
                }(),
                customer: isUnavailableMarker(customer) ? "" : customer,
                mpn: isUnavailableMarker(mpn) ? "" : mpn,
                quantity: parseInt(cell(cells, col["qty"])),
                deliveryDate: DateParsing.parse(cell(cells, col["delivery"])),
                isFulfilled: parseBool(fulfillRaw),
                fulfillmentStatusText: fulfillRaw.isEmpty ? nil : fulfillRaw,
                stage: isUnavailableMarker(effectiveStage) ? "" : effectiveStage,
                salesOrderNumber: salesOrder.isEmpty ? nil : salesOrder,
                purchaseOrderNumber: purchaseOrder.isEmpty ? nil : purchaseOrder,
                isForecast: parseBool(cell(cells, col["forecast"])),
                unavailableReason: isUnavail ? (unavail.isEmpty ? "看不到（权限或登录限制）" : unavail) : nil
            ))
        }

        return PPLDataset(
            fileName: fileName,
            importedAt: Date(),
            exportedAt: nil,
            sourceLabel: "助理只读导出（PPL 表格）",
            records: records
        )
    }

    private static func isUnavailableMarker(_ raw: String) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty else { return false }
        return s.contains("看不到") || s.contains("无权限") || s.contains("unavailable") || s.contains("需登录") || s.contains("需扫码")
    }

    private static func str(_ dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let val = dict[key], !(val is NSNull) {
                if let s = val as? String {
                    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { return t }
                } else if let n = val as? NSNumber {
                    return n.stringValue
                }
            }
        }
        return nil
    }

    private static func intVal(_ dict: [String: Any], keys: [String]) -> Int? {
        for key in keys {
            if let val = dict[key], !(val is NSNull) {
                if let i = val as? Int { return i }
                if let d = val as? Double { return Int(d.rounded()) }
                if let s = val as? String, let parsed = parseInt(s) { return parsed }
            }
        }
        return nil
    }

    private static func boolVal(_ dict: [String: Any], keys: [String]) -> Bool? {
        for key in keys {
            if let val = dict[key], !(val is NSNull) {
                if let b = val as? Bool { return b }
                if let n = val as? NSNumber { return n.intValue != 0 }
                if let s = val as? String, let parsed = parseBool(s) { return parsed }
            }
        }
        return nil
    }

    private static func parseBool(_ raw: String) -> Bool? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty else { return nil }
        if ["true", "1", "yes", "y", "是", "已履单", "fulfilled"].contains(s) { return true }
        if ["false", "0", "no", "n", "否", "未履单", "等待履单", "已取消", "unfulfilled"].contains(s) { return false }
        return nil
    }

    private static func parseInt(_ raw: String) -> Int? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if let i = Int(t) { return i }
        if let d = Double(t) { return Int(d.rounded()) }
        return nil
    }

    private static func cell(_ cells: [String], _ idx: Int?) -> String {
        guard let i = idx, i >= 0, i < cells.count else { return "" }
        return cells[i].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let referenceJSONExample: String = """
{
  "exportedAt": "2026-12-03T14:00:00+08:00",
  "source": "助理只读导出（Partner Gateway）",
  "records": [
    {
      "opty": "OPTY-0084921",
      "customer": "明远电子(假)",
      "mpn": "MG044CH/A",
      "quantity": 12,
      "deliveryDate": "2026-11-30",
      "isFulfilled": false,
      "stage": "Commit"
    },
    {
      "opty": "OPTY-0085220",
      "unavailableReason": "伙伴门户权限受限，该机会产品行看不到"
    }
  ]
}
"""
}

// MARK: - 5. Assistant VAT (System name: ETI / verifyee.com) Read-Only File Importer

enum VATImportError: LocalizedError {
    case unreadable(String)
    case invalidFormat(String)

    var errorDescription: String? {
        switch self {
        case .unreadable(let m): return "无法读取助理 VAT(ETI) 文件：\(m)"
        case .invalidFormat(let m): return "VAT(ETI) 文件格式无法解析：\(m)"
        }
    }
}

enum VATFileImporter {

    static func importFile(at url: URL) throws -> VATDataset {
        let ext = url.pathExtension.lowercased()
        let fileName = url.lastPathComponent

        if ext == "json" {
            let data: Data
            do {
                data = try Data(contentsOf: url, options: [.mappedIfSafe])
            } catch {
                throw VATImportError.unreadable(error.localizedDescription)
            }
            return try parseJSON(data: data, fileName: fileName)
        }

        let sheets = try SpreadsheetReader.readFile(at: url)
        guard let sheet = sheets.first, let headerRow = sheet.rows.first else {
            throw VATImportError.invalidFormat("表格为空")
        }
        return parseSpreadsheet(sheet: sheet, headers: headerRow.cells, fileName: fileName)
    }

    static func parseJSON(data: Data, fileName: String) throws -> VATDataset {
        let jsonObj: Any
        do {
            jsonObj = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            throw VATImportError.invalidFormat("JSON 语法错误：\(error.localizedDescription)")
        }

        var rawArray: [[String: Any]] = []
        var exportedAt: Date?
        var sourceLabel = "助理只读导出（VAT / verifyee.com）"

        if let arr = jsonObj as? [[String: Any]] {
            rawArray = arr
        } else if let dict = jsonObj as? [String: Any] {
            if let ts = str(dict, keys: ["exportedAt", "exported_at", "fetchedAt", "generatedAt", "拉取时间", "导出时间"]) {
                exportedAt = DateParsing.parseTimestamp(ts)
            }
            if let src = str(dict, keys: ["source", "来源", "口径"]), !src.isEmpty {
                sourceLabel = src
            }
            for k in ["records", "rows", "data", "items", "invoices"] {
                if let arr = dict[k] as? [[String: Any]] {
                    rawArray = arr
                    break
                }
            }
        } else {
            throw VATImportError.invalidFormat("JSON 顶层需为数组或包含 records 数组的对象")
        }

        let records = rawArray.compactMap { parseJSONRecord($0) }
        return VATDataset(
            fileName: fileName,
            importedAt: Date(),
            exportedAt: exportedAt,
            sourceLabel: sourceLabel,
            records: records
        )
    }

    private static func parseJSONRecord(_ dict: [String: Any]) -> VATFileRecord? {
        let invoiceNumber = str(dict, keys: ["invoiceNumber", "invoice_number", "invoiceNo", "全电发票号码", "全电号", "发票号", "发票号码"]) ?? ""
        guard !invoiceNumber.isEmpty else { return nil }

        let checkStatus = str(dict, keys: ["checkStatus", "check_status", "verifyStatus", "status", "查验状态", "发票状态"]) ?? ""
        let checkResult = str(dict, keys: ["checkResult", "check_result", "result", "查验结果", "结果说明"]) ?? ""
        let checkTime = str(dict, keys: ["checkTime", "check_time", "verifyTime", "查验时间", "上传时间"]) ?? ""
        let explicitUnavail = str(dict, keys: ["unavailableReason", "unavailable_reason", "不可见原因"])
        let permRestricted = (dict["permissionRestricted"] as? Bool == true) || (dict["permission_restricted"] as? Bool == true)

        let unavailReason: String?
        if let explicit = explicitUnavail, !explicit.isEmpty {
            unavailReason = explicit
        } else if permRestricted || classifyStatus(checkStatus) == .unavailable {
            unavailReason = !checkResult.isEmpty ? checkResult : (!checkStatus.isEmpty ? checkStatus : "超级管理员权限受限，当前账号看不到")
        } else {
            unavailReason = nil
        }

        return VATFileRecord(
            invoiceNumber: invoiceNumber,
            checkStatus: checkStatus,
            checkResult: checkResult,
            checkTime: checkTime,
            unavailableReason: unavailReason
        )
    }

    private static func parseSpreadsheet(sheet: ParsedSheet, headers: [String], fileName: String) -> VATDataset {
        var col: [String: Int] = [:]
        for (idx, raw) in headers.enumerated() {
            let h = raw.replacingOccurrences(of: " ", with: "").lowercased()
            if h.contains("全电") || h.contains("发票号") || h.contains("invoiceno") || h.contains("invoicenumber") { col["inv"] = idx }
            else if h.contains("开票日") || h == "invoicedate" { col["invDate"] = idx }
            else if h.contains("抬头") || h == "invoicetitle" { col["invTitle"] = idx }
            else if h.contains("价税合计") || h.contains("金额") || h == "amount" || h == "totalamount" { col["amount"] = idx }
            else if h.contains("查验状态") || h.contains("checkstatus") || h == "状态" { col["status"] = idx }
            else if h.contains("查验结果") || h.contains("checkresult") || h.contains("结果") { col["result"] = idx }
            else if h.contains("上传日") || h == "uploaddate" { col["uploadDate"] = idx }
            else if h.contains("查验时间") || h.contains("checktime") || h.contains("时间") { col["time"] = idx }
            else if h.contains("不可见") || h.contains("看不到") || h.contains("权限") || h.contains("unavail") { col["unavail"] = idx }
        }

        var records: [VATFileRecord] = []
        for row in sheet.rows.dropFirst() {
            let cells = row.cells
            let inv = cell(cells, col["inv"])
            let status = cell(cells, col["status"])
            let result = cell(cells, col["result"])
            let time = cell(cells, col["time"])
            let invDate = cell(cells, col["invDate"])
            let invTitle = cell(cells, col["invTitle"])
            let amount = cell(cells, col["amount"])
            let uploadDate = cell(cells, col["uploadDate"])
            let unavail = cell(cells, col["unavail"])
            if inv.contains("必填") || inv.contains("示例") || invTitle.contains("示例") || result.contains("示例行") { continue }
            guard !inv.isEmpty else { continue }

            let unavailReason: String?
            if !unavail.isEmpty {
                unavailReason = unavail
            } else if classifyStatus(status) == .unavailable {
                unavailReason = !result.isEmpty ? result : status
            } else {
                unavailReason = nil
            }

            records.append(VATFileRecord(
                invoiceNumber: inv,
                invoiceDateText: invDate.isEmpty ? nil : invDate,
                invoiceTitle: invTitle.isEmpty ? nil : invTitle,
                totalAmount: amount.isEmpty ? nil : amount,
                checkStatus: status,
                checkResult: result,
                checkTime: time,
                uploadDateText: uploadDate.isEmpty ? nil : uploadDate,
                unavailableReason: unavailReason
            ))
        }

        return VATDataset(
            fileName: fileName,
            importedAt: Date(),
            exportedAt: nil,
            sourceLabel: "助理只读导出（VAT 表格）",
            records: records
        )
    }

    /// Classifies raw VAT checkStatus faithfully without altering underlying status.
    static func classifyStatus(_ raw: String) -> VATCheckKind {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.isEmpty { return .unknown }
        if s.contains("看不到") || s.contains("超管") || s.contains("无权限") || s.contains("权限受限") || s.contains("unavailable") || s.contains("需登录") || s.contains("需扫码") {
            return .unavailable
        }
        if s.contains("查验失败") || s.contains("失败") || s.contains("不通过") || s.contains("作废") || s.contains("红冲") || s.contains("failed") {
            return .verifyFailed
        }
        if s.contains("未查验") || s.contains("未上传") || s.contains("未查到") || s.contains("查无此票") || s.contains("unchecked") {
            return .unchecked
        }
        if s.contains("查验成功") || s.contains("成功") || s.contains("已查验") || s.contains("已通过") || s.contains("verified") || s.contains("success") {
            return .verifiedSuccess
        }
        return .unknown
    }

    private static func str(_ dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let val = dict[key], !(val is NSNull) {
                if let s = val as? String {
                    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { return t }
                } else if let n = val as? NSNumber {
                    return n.stringValue
                }
            }
        }
        return nil
    }

    private static func cell(_ cells: [String], _ idx: Int?) -> String {
        guard let i = idx, i >= 0, i < cells.count else { return "" }
        return cells[i].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let referenceJSONExample: String = """
{
  "exportedAt": "2026-12-03T14:05:00+08:00",
  "source": "助理只读导出（VAT / verifyee.com）",
  "records": [
    {
      "invoiceNumber": "26312000000184920312",
      "checkStatus": "未查验",
      "checkResult": "系统内尚未查验（超期原样保留）",
      "checkTime": ""
    },
    {
      "invoiceNumber": "26312000000184920399",
      "checkStatus": "看不到",
      "checkResult": "超级管理员权限范围，当前账号看不到",
      "checkTime": ""
    }
  ]
}
"""
}
