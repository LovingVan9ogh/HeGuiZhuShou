import Foundation

enum IssueKind: String, Codable, Equatable, Hashable, Sendable {
    case gdvUnreported
    case pplMismatch
    case invoiceNotUploaded
    case invoiceAnchorMissingERP   // Stage 3 Item 5: 发票已开但 ERP 未见体现 → 问用户怎么回事
    case invoiceAnchorMissingPPL   // Stage 3 Item 5: 发票已开但 PPL 未见有效记录 → 问用户怎么回事
    case erpReturnReissueNeeded    // Stage 3 Item 6: 发票抬头 ≠ ERP 报出客户 → 提醒 ERP 退货重出

    var label: String {
        switch self {
        case .gdvUnreported: return "GDV对不上"
        case .pplMismatch: return "PPL对不上"
        case .invoiceNotUploaded: return "VAT未传/未查验"
        case .invoiceAnchorMissingERP: return "问：有票无ERP"
        case .invoiceAnchorMissingPPL: return "问：有票无PPL"
        case .erpReturnReissueNeeded: return "需ERP退货重出"
        }
    }
}

enum IssueSeverity: Int, Comparable, Codable, Equatable, Sendable {
    case warning = 1
    case critical = 2

    static func < (lhs: IssueSeverity, rhs: IssueSeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

struct ReconciliationIssue: Identifiable, Equatable, Sendable {
    var id: String { "\(kind.rawValue)-\(title)" }
    let kind: IssueKind
    let severity: IssueSeverity
    let title: String
    let detail: String
}

enum BusinessRoute: Equatable, Sendable {
    case normalDirect(reason: String)
    case taohuo(reason: String)
    case undetermined(reason: String)

    var shortLabel: String {
        switch self {
        case .normalDirect: return "正常一条龙"
        case .taohuo: return "套货"
        case .undetermined: return "待确认路线"
        }
    }

    var fullLabel: String {
        switch self {
        case .normalDirect: return "正常一条龙（写真PPL）"
        case .taohuo: return "套货（先假报子公司→退货重出→取消旧PPL新建）"
        case .undetermined: return "待确认路线（关键字段未填齐）"
        }
    }

    var reason: String {
        switch self {
        case .normalDirect(let r), .taohuo(let r), .undetermined(let r):
            return r
        }
    }
}

/// Stage 3 Item 15 & 16: VAT countdown from ERP outbound (+30d) with invoice date (+30d) as second deadline; earlier one governs.
enum ETICountdownState: Equatable, Sendable {
    case notStarted
    case invoicedWithoutDate
    case uploaded(uploadDate: Date, info: VATDeadlineInfo?, wasLate: Bool)
    case overdue(daysOverdue: Int, info: VATDeadlineInfo)
    case urgentSoon(daysRemaining: Int, info: VATDeadlineInfo)       // 0...7 days left -> 快超期
    case activeCountdown(daysRemaining: Int, info: VATDeadlineInfo)  // > 7 days left -> 每日提醒

    var isRedAlert: Bool {
        switch self {
        case .overdue, .urgentSoon:
            return true
        case .notStarted, .invoicedWithoutDate, .uploaded, .activeCountdown:
            return false
        }
    }

    var isUrgentOrOverdue: Bool { isRedAlert }

    var deadlineInfo: VATDeadlineInfo? {
        switch self {
        case .notStarted, .invoicedWithoutDate:
            return nil
        case .uploaded(_, let info, _):
            return info
        case .overdue(_, let info),
             .urgentSoon(_, let info),
             .activeCountdown(_, let info):
            return info
        }
    }

    var deadlineDate: Date? {
        deadlineInfo?.effectiveDeadline
    }

    var daysRemaining: Int? {
        switch self {
        case .overdue(let d, _): return -d
        case .urgentSoon(let d, _), .activeCountdown(let d, _): return d
        case .notStarted, .invoicedWithoutDate, .uploaded: return nil
        }
    }

    var shortBadgeText: String {
        switch self {
        case .notStarted: return "未起算"
        case .invoicedWithoutDate: return "缺日期"
        case .uploaded(_, _, let late): return late ? "已传VAT（超期）" : "已传VAT"
        case .overdue(let d, _): return "已超期 \(d) 天"
        case .urgentSoon(let d, _): return d == 0 ? "今天截止（剩0天）" : "剩 \(d) 天 · 快超期"
        case .activeCountdown(let d, _): return "剩 \(d) 天"
        }
    }
}

/// Stage 3 Item 3: Five status tiers + All.
enum SOFilterTab: String, CaseIterable, Identifiable, Sendable {
    case all
    case incomplete
    case taohuoInProgress
    case pendingIssues
    case urgentVAT
    case aligned
    case completed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .incomplete: return "不完整"
        case .taohuoInProgress: return "套货中"
        case .pendingIssues: return "待处理"
        case .urgentVAT: return "快超期"
        case .aligned: return "对齐"
        case .completed: return "完成"
        }
    }
}

enum MainViewMode: String, CaseIterable, Identifiable, Sendable {
    case soTable
    case gdvByMPN
    case pplOverview

    var id: String { rawValue }
}

// MARK: - Stage 4 C: Table Sorting Models (Display-Only, Never Mutates Data)

enum SortDirection: String, Equatable, Sendable {
    case ascending
    case descending

    mutating func toggle() {
        self = (self == .ascending) ? .descending : .ascending
    }

    var arrowSymbol: String {
        self == .ascending ? "▲" : "▼"
    }
}

enum GDVSortColumn: String, CaseIterable, Equatable, Sendable {
    case storeID
    case mpn
    case sold
    case returns
    case netSold
    case erpRealOutbound
    case soldStatus
    case gdvStock
    case erpStockBalance
    case stockStatus
    case customerType
    case errorMessage
    case latestDate
    case relatedSO
}

enum SOSortColumn: String, CaseIterable, Equatable, Sendable {
    case orderDate
    case mpn
    case route
    case statusTier
    case pplCustomer
    case erpOutbound
    case realBuyer
    case gdvStatus
    case invoiceDate
    case vatDaysRemaining
    case nextAction
    case pplTarget
    case invoiceNumber
    case erpInboundDate
    case note
}

// MARK: - Stage 5: Custom Date Range Query (Display-Only Filter, Closed Interval [start, end])

enum DateQueryField: String, CaseIterable, Identifiable, Codable, Sendable {
    case orderDate
    case erpOutboundDate
    case invoiceDate
    case etiUploadDate

    var id: String { rawValue }

    var label: String {
        switch self {
        case .orderDate: return "下单日"
        case .erpOutboundDate: return "ERP报出日"
        case .invoiceDate: return "开票日"
        case .etiUploadDate: return "ETI上传日"
        }
    }

    var missingLabel: String {
        switch self {
        case .orderDate: return "下单日期"
        case .erpOutboundDate: return "ERP报出日期"
        case .invoiceDate: return "开票日期"
        case .etiUploadDate: return "ETI上传日期"
        }
    }

    func date(for record: SORecord) -> Date? {
        switch self {
        case .orderDate: return record.orderDate
        case .erpOutboundDate: return record.effectiveOutboundDate
        case .invoiceDate: return record.invoiceDate
        case .etiUploadDate: return record.etiUploadDate
        }
    }
}

struct DateRangeQuery: Equatable, Sendable {
    var startDate: Date? = nil
    var endDate: Date? = nil
    var field: DateQueryField = .orderDate

    var isActive: Bool { startDate != nil || endDate != nil }

    func normalizedBounds(calendar: Calendar = .current) -> (start: Date?, end: Date?) {
        let s = startDate.map { calendar.startOfDay(for: $0) }
        let e = endDate.map { calendar.startOfDay(for: $0) }
        if let s, let e, s > e { return (e, s) }
        return (s, e)
    }

    func matches(_ date: Date?, calendar: Calendar = .current) -> Bool {
        guard isActive else { return true }
        guard let date else { return false }
        let day = calendar.startOfDay(for: date)
        let (s, e) = normalizedBounds(calendar: calendar)
        if let s, day < s { return false }
        if let e, day > e { return false }
        return true
    }

    var rangeLabel: String {
        let (s, e) = normalizedBounds()
        switch (s, e) {
        case (let s?, let e?): return "\(DateParsing.formatDate(s)) ~ \(DateParsing.formatDate(e))"
        case (let s?, nil): return "\(DateParsing.formatDate(s)) 起"
        case (nil, let e?): return "截至 \(DateParsing.formatDate(e))"
        case (nil, nil): return "全量"
        }
    }

    var fullDisplayBadge: String {
        "\(rangeLabel) · 按\(field.label)"
    }
}

struct GDVRangeSummary: Equatable, Sendable {
    let rangeLabel: String
    let coveredWeeks: [DateParsing.GDVWeekWindow]
    let missingGDVWeeks: [DateParsing.GDVWeekWindow]

    var totalWeeksCount: Int { coveredWeeks.count + missingGDVWeeks.count }
    var hasMissingGDVWeeks: Bool { !missingGDVWeeks.isEmpty }
}

// MARK: - Stage 4 B5: SO Batch Import Diff Preview (Confirm Before Write, Never Silent Overwrite)

struct SOImportDiffRow: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case added
        case modified
        case unchanged
    }

    var id: String { key }
    let key: String
    let displayIdentifier: String
    let kind: Kind
    let incoming: SORecord
    let changedFields: [String]
}

struct SOImportDiffPreview: Equatable, Sendable {
    let fileName: String
    let sheetName: String
    let rows: [SOImportDiffRow]
    let skippedTemplateCount: Int

    var addedRows: [SOImportDiffRow] { rows.filter { $0.kind == .added } }
    var modifiedRows: [SOImportDiffRow] { rows.filter { $0.kind == .modified } }
    var unchangedCount: Int { rows.filter { $0.kind == .unchanged }.count }
    var hasChanges: Bool { !addedRows.isEmpty || !modifiedRows.isEmpty }
}

/// Stage 3 Items 8, 18, 19: PPL display scope — shows claimed PPLs & forecast PPLs (e.g. 办公用品), hides unclaimed historical PPLs.
struct ClaimedPPLItem: Identifiable, Equatable, Sendable {
    var id: UUID { record.id }
    let record: PPLFileRecord
    let matchedSONumbers: [String]
}

struct PPLOverviewResult: Equatable, Sendable {
    let forecastRecords: [PPLFileRecord]          // Item 18: 预测型 PPL（显示，取消正常）
    let claimedActive: [ClaimedPPLItem]           // 有效已认领 PPL（显示）
    let claimedCancelled: [ClaimedPPLItem]        // 已取消/交易失败（标为无效，永不计入有效 PPL）
    let hiddenHistoricalUnclaimedCount: Int       // Item 19: 历史未认领 PPL（不显示）

    static let empty = PPLOverviewResult(forecastRecords: [], claimedActive: [], claimedCancelled: [], hiddenHistoricalUnclaimedCount: 0)
}

struct SOReconciliationAssessment: Equatable, Sendable {
    let recordID: UUID
    let statusTier: SOStatusTier
    let gdvSnapshot: GDVSnapshot
    let etiCountdown: ETICountdownState
    let route: BusinessRoute
    let issues: [ReconciliationIssue]
    let pplMismatchReasons: [String]
    let invoiceAnchorQuestions: [String]          // Item 5: 发票在但 ERP/PPL 缺时向用户发问
    let suggestedPPLTarget: String?               // Item 7: 按发票抬头建议的 PPL 新建目标客户
    let erpOutboundReferenceNote: String          // Item 9: ERP 二值状态 + 3天仅作参考提示
    let activeReminders: [ReminderEvent]
    let reminderProgress: SOReminderProgress
    let nextActionText: String
    let isTripleAligned: Bool                     // Item 1: ERP + PPL + GDV 三个都对上
    let isCompleted: Bool                         // Item 2: 对齐 + VAT 已传且查验成功
    let hasVATFailure: Bool

    var isAligned: Bool { isTripleAligned }
    var hasIssues: Bool { !issues.isEmpty }
    var isUrgentETI: Bool { !isCompleted && (etiCountdown.isUrgentOrOverdue || hasVATFailure) }
    var isTaohuoInProgress: Bool { statusTier == .taohuoInProgress }
    var isPinnedReminder: Bool { !isCompleted && (etiCountdown.isRedAlert || gdvSnapshot.isRedAlert || hasVATFailure || !invoiceAnchorQuestions.isEmpty) }
    var hasCriticalIssue: Bool { issues.contains { $0.severity == .critical } }

    /// Priority sort rank: invoice inquiry / overdue (0) -> urgent VAT (1) -> 套货中 (2) -> GDV red (3) -> PPL / pending (4) -> 对齐 (5) -> 完成 (6)
    var highestUrgencyRank: Int {
        if isCompleted { return 6 }
        if !invoiceAnchorQuestions.isEmpty { return 0 }
        if case .overdue = etiCountdown { return 0 }
        if hasVATFailure { return 0 }
        if case .urgentSoon = etiCountdown { return 1 }
        if statusTier == .taohuoInProgress { return 2 }
        if gdvSnapshot.isRedAlert { return 3 }
        if issues.contains(where: { $0.kind == .erpReturnReissueNeeded || $0.kind == .pplMismatch }) { return 4 }
        if statusTier == .aligned { return 5 }
        return 4
    }

    func matches(filter: SOFilterTab, isIncompleteDeal: Bool = false) -> Bool {
        switch filter {
        case .all: return true
        case .incomplete: return isIncompleteDeal
        case .taohuoInProgress: return !isIncompleteDeal && statusTier == .taohuoInProgress
        case .pendingIssues: return statusTier == .pendingIssues
        case .urgentVAT: return !isIncompleteDeal && isUrgentETI
        case .aligned: return !isIncompleteDeal && statusTier == .aligned
        case .completed: return !isIncompleteDeal && statusTier == .completed
        }
    }
}

enum ReconciliationEngine {
    static let vatDeadlineDays = 30
    static let vatUrgentWindowDays = 7
    static let erpReferenceDays = 3

    static func normalizeKey(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    static func normalizeName(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "（", with: "(")
            .replacingOccurrences(of: "）", with: ")")
            .replacingOccurrences(of: " ", with: "")
    }

    static func splitOptyTokens(_ raw: String) -> [String] {
        let separators = CharacterSet(charactersIn: "；;,，、\n\r\t ")
        return raw.components(separatedBy: separators)
            .map { normalizeKey($0) }
            .filter { !$0.isEmpty }
    }

    static func splitCustomerTokens(_ raw: String) -> [String] {
        let separators = CharacterSet(charactersIn: "、；;,，/\n\r")
        return raw.components(separatedBy: separators)
            .map { normalizeName($0) }
            .filter { !$0.isEmpty }
    }

    static func soMatchKey(for record: SORecord) -> String {
        let so = normalizeKey(record.soNumber)
        if !so.isEmpty { return "SO:\(so)" }
        let ord = normalizeKey(record.orderNumber ?? "")
        if !ord.isEmpty { return "ORD:\(ord)" }
        return "ID:\(record.id.uuidString)"
    }

    // MARK: - Stage 4 B5: Preview SO Batch Import Diff (Confirm Before Write)

    static func previewSOImport(existing: [SORecord], result: SOImportResult) -> SOImportDiffPreview {
        var existingBySO: [String: SORecord] = [:]
        var existingByOrder: [String: SORecord] = [:]
        for r in existing {
            let soK = normalizeKey(r.soNumber)
            if !soK.isEmpty { existingBySO[soK] = r }
            let ordK = normalizeKey(r.orderNumber ?? "")
            if !ordK.isEmpty { existingByOrder[ordK] = r }
        }

        let hasRealExisting = existing.contains { !$0.isTemplateRow && !$0.isDemoRow }
        var diffRows: [SOImportDiffRow] = []
        var skippedTemplates = 0
        var seenKeys: Set<String> = []

        for incoming in result.records {
            if incoming.isTemplateRow && hasRealExisting {
                skippedTemplates += 1
                continue
            }
            let soK = normalizeKey(incoming.soNumber)
            let ordK = normalizeKey(incoming.orderNumber ?? "")
            let key = soMatchKey(for: incoming)
            guard seenKeys.insert(key).inserted else { continue }

            let match = (!soK.isEmpty ? existingBySO[soK] : nil) ?? (!ordK.isEmpty ? existingByOrder[ordK] : nil)
            if let old = match {
                var changes: [String] = []
                func checkStr(_ label: String, _ a: String?, _ b: String?) {
                    let na = (a ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let nb = (b ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if na != nb && !(nb.isEmpty && !na.isEmpty && label == "订单编号") {
                        if na != nb {
                            changes.append("\(label)：\(na.isEmpty ? "空" : na) → \(nb.isEmpty ? "空" : nb)")
                        }
                    }
                }
                func checkDate(_ label: String, _ a: Date?, _ b: Date?) {
                    let da = DateParsing.formatDate(a)
                    let db = DateParsing.formatDate(b)
                    if da != db {
                        changes.append("\(label)：\(da) → \(db)")
                    }
                }
                checkStr("订单编号", old.orderNumber, incoming.orderNumber)
                checkDate("下单日", old.orderDate, incoming.orderDate)
                checkStr("商品明细", old.productDetails, incoming.productDetails)
                checkStr("PPL OPTY", old.pplOpty, incoming.pplOpty)
                checkStr("PPL客户", old.pplInitialCustomer, incoming.pplInitialCustomer)
                checkDate("ERP入库日", old.erpInboundDate, incoming.erpInboundDate)
                checkDate("ERP报出日", old.erpOutboundDate, incoming.erpOutboundDate)
                checkStr("ERP报出客户", old.erpReportedCustomer, incoming.erpReportedCustomer)
                checkStr("真实买家", old.realBuyer, incoming.realBuyer)
                checkDate("GDV报送日", old.gdvReportedDate, incoming.gdvReportedDate)
                checkDate("开票日", old.invoiceDate, incoming.invoiceDate)
                checkStr("发票号", old.invoiceNumber, incoming.invoiceNumber)
                checkStr("发票抬头", old.invoiceTitle, incoming.invoiceTitle)
                checkDate("ETI上传日", old.etiUploadDate, incoming.etiUploadDate)
                checkStr("PPL要改成", old.pplTargetCustomer, incoming.pplTargetCustomer)
                checkStr("状态/备注", old.manualStatusNote, incoming.manualStatusNote)

                diffRows.append(SOImportDiffRow(
                    key: key,
                    displayIdentifier: incoming.displayIdentifier,
                    kind: changes.isEmpty ? .unchanged : .modified,
                    incoming: incoming,
                    changedFields: changes
                ))
            } else {
                diffRows.append(SOImportDiffRow(
                    key: key,
                    displayIdentifier: incoming.displayIdentifier,
                    kind: .added,
                    incoming: incoming,
                    changedFields: ["新增记录"]
                ))
            }
        }

        return SOImportDiffPreview(
            fileName: result.fileName,
            sheetName: result.sheetName,
            rows: diffRows,
            skippedTemplateCount: skippedTemplates
        )
    }

    // MARK: - Stage 4 A2 + Stage 6: Apply ERP Read-Only File Snapshot (Track Claimed ERP Record IDs)

    static func applyERPDataset(_ dataset: ERPDataset?, to records: [SORecord], calendar: Calendar = .current) -> [SORecord] {
        applyERPDatasetTracking(dataset, to: records, calendar: calendar).records
    }

    static func applyERPDatasetTracking(_ dataset: ERPDataset?, to records: [SORecord], calendar: Calendar = .current) -> (records: [SORecord], claimedERPRecordIDs: Set<UUID>) {
        guard let dataset else {
            return (records.map { rec in
                var copy = rec
                copy.erpSnapshot = .notLoaded
                return copy
            }, [])
        }

        var claimedERPIds: Set<UUID> = []

        var bySO: [String: [ERPFileRecord]] = [:]
        var byMPN: [String: [ERPFileRecord]] = [:]
        var byOutDay: [Date: [ERPFileRecord]] = [:]

        for item in dataset.records {
            let soKey = normalizeKey(item.soNumber)
            if !soKey.isEmpty {
                bySO[soKey, default: []].append(item)
            }
            let mpnKey = normalizeKey(item.mpn)
            if !mpnKey.isEmpty {
                byMPN[mpnKey, default: []].append(item)
            }
            if let outD = item.outboundDate {
                byOutDay[calendar.startOfDay(for: outD), default: []].append(item)
            }
        }

        func sameDay(_ a: Date?, _ b: Date?) -> Bool {
            guard let a, let b else { return false }
            return calendar.isDate(a, inSameDayAs: b)
        }

        func customerMatches(_ item: ERPFileRecord, tokens: [String]) -> Bool {
            guard !tokens.isEmpty else { return false }
            let c = normalizeName(item.outboundCustomer)
            guard !c.isEmpty else { return false }
            return tokens.contains { tok in c == tok || c.contains(tok) || tok.contains(c) }
        }

        let mappedRecords: [SORecord] = records.map { rec in
            var copy = rec
            if copy.isTemplateRow {
                copy.erpSnapshot = ERPSnapshot(
                    readState: .unavailable(reason: "模板示例行不参与真实 ERP 核对"),
                    sourceFileName: dataset.fileName
                )
                return copy
            }

            var matches: [ERPFileRecord] = []
            var matchedBy: String?

            // Priority 1: Explicit SO number match (only when ERP export contains SO numbers)
            let soKey = normalizeKey(copy.soNumber)
            if !soKey.isEmpty, let exactSO = bySO[soKey], !exactSO.isEmpty {
                matches = exactSO
                matchedBy = "SO号"
            }

            // Priority 2 (Stage 4 A2): ERP has NO SO number -> match by MPN + Qty + Date, fallback MPN + Date, then Customer + Date
            if matches.isEmpty {
                let recMPNs: [String] = {
                    var list: [String] = []
                    for candidate in [copy.localMPN, copy.pplLiveSnapshot.liveMPN ?? ""] + copy.parsedProductItems.map(\.mpn) {
                        let k = normalizeKey(candidate)
                        if !k.isEmpty && !list.contains(k) { list.append(k) }
                    }
                    return list
                }()
                let recQty = copy.localNetOutboundQty ?? copy.pplLiveSnapshot.liveQuantity ?? {
                    let qs = copy.parsedProductItems.compactMap(\.qty)
                    return qs.isEmpty ? nil : qs.reduce(0, +)
                }()
                let recOutDate = copy.erpOutboundDate
                let recInDate = copy.erpInboundDate
                let custTokens = splitCustomerTokens(
                    [copy.erpReportedCustomer, copy.realBuyer, copy.invoiceTitle, copy.effectivePPLCustomer].joined(separator: "、")
                )

                // Guard: if SO has NO erpOutboundDate, ONLY match pure ERP inbound records (no outboundDate & not outboundReported)
                // so an un-outbound SO is NEVER falsely matched to an outbound line or flipped to outbound!
                func dateMatchPool(for item: ERPFileRecord) -> Bool {
                    if let od = recOutDate, sameDay(item.outboundDate, od) {
                        return true
                    }
                    if recOutDate == nil,
                       let id = recInDate,
                       sameDay(item.inboundDate, id),
                       item.isInbound == true,
                       item.outboundDate == nil,
                       item.isOutboundReported != true {
                        return true
                    }
                    return false
                }

                // 2a. MPN + Qty + Date
                var poolByMPNDate: [ERPFileRecord] = []
                for mpn in recMPNs {
                    if let cands = byMPN[mpn] {
                        poolByMPNDate.append(contentsOf: cands.filter(dateMatchPool))
                    }
                }

                if !poolByMPNDate.isEmpty {
                    let custFiltered = poolByMPNDate.filter { customerMatches($0, tokens: custTokens) }
                    let workingPool = custFiltered.isEmpty ? poolByMPNDate : custFiltered

                    if let q = recQty {
                        let qtyMatched = workingPool.filter { item in
                            item.outboundQuantity == q || item.computedNetOutbound == q || item.inboundQuantity == q
                        }
                        if !qtyMatched.isEmpty {
                            matches = qtyMatched
                            matchedBy = "型号+数量+日期"
                        }
                    }
                    if matches.isEmpty {
                        matches = workingPool
                        matchedBy = "型号+日期"
                    }
                }

                // 2c. Customer + Outbound Date fallback (when SO lacks MPN or MPN differs)
                if matches.isEmpty, let od = recOutDate, !custTokens.isEmpty {
                    let dayKey = calendar.startOfDay(for: od)
                    if let dayItems = byOutDay[dayKey] {
                        let custMatches = dayItems.filter { customerMatches($0, tokens: custTokens) }
                        if !custMatches.isEmpty {
                            matches = custMatches
                            matchedBy = "客户+日期"
                        }
                    }
                }
            }

            guard !matches.isEmpty else {
                copy.erpSnapshot = ERPSnapshot(
                    readState: .notFoundInSource,
                    sourceFileName: dataset.fileName,
                    fetchedAt: dataset.exportedAt ?? dataset.importedAt
                )
                return copy
            }

            let isExactSO = (matchedBy == "SO号")
            for m in matches { claimedERPIds.insert(m.id) }
            let vendorOrders = Array(Set(matches.map(\.vendorOrderNumber).filter { !$0.isEmpty })).sorted()
            let outboundNos = Array(Set(matches.map(\.outboundNumber).filter { !$0.isEmpty })).sorted()
            let storeID = matches.first(where: { !$0.storeID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })?.storeID ?? ComplianceDefaults.defaultStoreID
            let mpn = matches.first(where: { !$0.mpn.isEmpty })?.mpn
            let inboundDates = matches.compactMap(\.inboundDate)
            let outboundDates = matches.compactMap(\.outboundDate)
            let anyInboundTrue = matches.contains { $0.isInbound == true }
            let anyInboundKnown = matches.contains { $0.isInbound != nil } || !inboundDates.isEmpty
            let anyOutboundTrue = matches.contains { $0.isOutboundReported == true } || !outboundDates.isEmpty || !outboundNos.isEmpty
            let anyOutboundKnown = matches.contains { $0.isOutboundReported != nil } || !outboundDates.isEmpty || !outboundNos.isEmpty

            let outQtys = matches.compactMap(\.outboundQuantity)
            let retQtys = matches.compactMap(\.returnQuantity)
            let netQtys = matches.compactMap(\.computedNetOutbound)

            // Safety guard (Stage 4 A2): When matched heuristically for an SO that has NO erpOutboundDate yet,
            // do NOT report isOutboundReported = true or leak another row's outboundDate!
            let safeOutboundBool: Bool? = {
                if !isExactSO && copy.erpOutboundDate == nil {
                    return nil
                }
                return anyOutboundKnown ? anyOutboundTrue : nil
            }()
            let safeOutboundDate: Date? = (!isExactSO && copy.erpOutboundDate == nil) ? nil : outboundDates.max()
            let safeOutboundNos: String? = (!isExactSO && copy.erpOutboundDate == nil) ? nil : (outboundNos.isEmpty ? nil : outboundNos.joined(separator: " / "))

            copy.erpSnapshot = ERPSnapshot(
                readState: .readOK,
                sourceFileName: dataset.fileName,
                matchedBy: matchedBy,
                vendorOrderNumber: vendorOrders.isEmpty ? nil : vendorOrders.joined(separator: " / "),
                outboundNumber: safeOutboundNos,
                storeID: storeID,
                mpn: mpn,
                isInbound: anyInboundKnown ? (anyInboundTrue || !inboundDates.isEmpty) : nil,
                inboundDate: inboundDates.min(),
                isOutboundReported: safeOutboundBool,
                outboundDate: safeOutboundDate,
                outboundCustomer: matches.first(where: { !$0.outboundCustomer.isEmpty })?.outboundCustomer,
                outboundQuantity: outQtys.isEmpty ? nil : outQtys.reduce(0, +),
                returnQuantity: retQtys.isEmpty ? nil : retQtys.reduce(0, +),
                netOutboundQuantity: netQtys.isEmpty ? nil : netQtys.reduce(0, +),
                modelSpec: matches.first(where: { !$0.modelSpec.isEmpty })?.modelSpec,
                fetchedAt: dataset.exportedAt ?? dataset.importedAt
            )
            return copy
        }
        return (mappedRecords, claimedERPIds)
    }

    // MARK: - Stage 6 A & B: Deal-Centric Synthesis (Incomplete Deals & Fragment Merging Rules)

    static func synthesizeIncompleteDeals(
        soRecords: [SORecord],
        erpDataset: ERPDataset?,
        claimedERPIds: Set<UUID>,
        pplDataset: PPLDataset?,
        vatDataset: VATDataset?,
        calendar: Calendar = .current
    ) -> [SORecord] {
        func sameDay(_ a: Date?, _ b: Date?) -> Bool {
            guard let a, let b else { return false }
            return calendar.isDate(a, inSameDayAs: b)
        }

        // 1. Identify keys already claimed by persisted SO rows
        var claimedOptys: Set<String> = []
        var claimedInvoices: Set<String> = []
        for rec in soRecords where !rec.isTemplateRow {
            for tok in splitOptyTokens(rec.pplOpty) { claimedOptys.insert(tok) }
            if let liveO = rec.pplLiveSnapshot.opty {
                let k = normalizeKey(liveO)
                if !k.isEmpty { claimedOptys.insert(k) }
            }
            let inv = normalizeKey(rec.invoiceNumber)
            if !inv.isEmpty { claimedInvoices.insert(inv) }
        }

        var deals: [SORecord] = []

        // Helper: recompute missing links honestly on an incomplete deal
        func refreshMissingLinks(_ deal: inout SORecord) {
            let sources = deal.dealSources ?? []
            var missing: [DealMissingLink] = []
            if !sources.contains(.soRow) { missing.append(.soRow) }
            let hasValidPPL = sources.contains(.ppl) && !deal.pplLiveSnapshot.isCancelledPPL
            if !hasValidPPL { missing.append(.ppl) }
            if !sources.contains(.erp) { missing.append(.erp) }
            let hasInvoice = sources.contains(.vat) || !deal.invoiceNumber.isEmpty || deal.invoiceDate != nil
            if !hasInvoice { missing.append(.invoice) }
            else if deal.etiLiveSnapshot.checkKind != .verifiedSuccess && deal.etiUploadDate == nil {
                missing.append(.vat)
            }
            deal.missingLinks = missing
        }

        // 2. Pass 1: Unmatched manual PPL records -> immediately stand up an incomplete deal!
        // (The 271 historical unclaimed PPLs from ppl-import-2026.json remain hidden per Stage 3/6 rules.)
        if let pplDataset {
            for item in pplDataset.records where item.isManualEntry == true {
                let optyKey = normalizeKey(item.opty)
                if !optyKey.isEmpty && claimedOptys.contains(optyKey) { continue }

                let snap = PPLLiveSnapshot(
                    readState: .readOK,
                    sourceFileName: pplDataset.fileName,
                    matchedBy: "OPTY",
                    opty: item.opty.isEmpty ? nil : item.opty,
                    opportunityName: item.opportunityName,
                    liveCustomer: item.customer.isEmpty ? nil : item.customer,
                    liveMPN: item.mpn.isEmpty ? nil : item.mpn,
                    liveQuantity: item.quantity,
                    liveDeliveryDate: item.deliveryDate,
                    isFulfilled: item.isFulfilled,
                    stage: item.stage.isEmpty ? nil : item.stage,
                    isCancelled: item.isCancelledOrFailed,
                    isForecast: item.isForecastPPL,
                    fetchedAt: pplDataset.exportedAt ?? pplDataset.importedAt
                )
                let prodText: String? = {
                    guard !item.mpn.isEmpty else { return nil }
                    if let q = item.quantity { return "\(item.mpn)×\(q)" }
                    return item.mpn
                }()
                var deal = SORecord(
                    id: item.id,
                    soNumber: item.salesOrderNumber ?? "",
                    orderNumber: item.purchaseOrderNumber,
                    orderDate: nil,
                    productDetails: prodText,
                    pplOpty: item.opty,
                    pplInitialCustomer: item.customer,
                    localStoreID: ComplianceDefaults.defaultStoreID,
                    localMPN: item.mpn,
                    localNetOutboundQty: nil,
                    sourceFileName: pplDataset.fileName,
                    isIncompleteDeal: true,
                    dealSources: [.ppl],
                    missingLinks: [],
                    sourcePPLRecordIDs: [item.id],
                    sourceERPRecordIDs: [],
                    sourceVATRecordIDs: [],
                    pplLiveSnapshot: snap
                )
                refreshMissingLinks(&deal)
                deals.append(deal)
            }
        }

        // 3. Pass 2: Unmatched ERP records -> merge by Rule B (Exact Key -> Unique Exact Customer+MPN+Qty+Date), else new incomplete deal!
        if let erpDataset {
            let unmatchedERPs = erpDataset.records.filter { !claimedERPIds.contains($0.id) }
            for item in unmatchedERPs {
                let itemSO = normalizeKey(item.soNumber)
                let itemOutNo = normalizeKey(item.outboundNumber)
                let itemCust = normalizeName(item.outboundCustomer)
                let itemMPN = normalizeKey(item.mpn)
                let itemQty = item.outboundQuantity ?? item.computedNetOutbound ?? item.inboundQuantity
                let itemDate = item.outboundDate ?? item.inboundDate
                let isOut = (item.isOutboundReported == true) || item.outboundDate != nil

                // Rule B1: Exact key match (SO号 or OutboundNumber)
                var mergedIndex: Int? = nil
                if !itemSO.isEmpty {
                    mergedIndex = deals.firstIndex { normalizeKey($0.soNumber) == itemSO }
                }
                if mergedIndex == nil && !itemOutNo.isEmpty {
                    // Only merge same outboundNumber if same MPN & same customer (same delivery line)
                    mergedIndex = deals.firstIndex {
                        normalizeKey($0.localOutboundNumber) == itemOutNo
                            && normalizeKey($0.effectiveMPN) == itemMPN
                            && normalizeName($0.effectiveERPReportedCustomer) == itemCust
                    }
                }

                // Rule B2: v2 Unique Exact Candidate (Customer + MPN + Qty + Date, excluding 交易失败 PPL & empty rows!)
                if mergedIndex == nil && !itemCust.isEmpty && !itemMPN.isEmpty, let qty = itemQty, let dt = itemDate {
                    let exactCandidates = deals.indices.filter { idx in
                        let d = deals[idx]
                        guard !d.pplLiveSnapshot.isCancelledPPL else { return false }
                        guard !(d.dealSources?.contains(.erp) ?? false) else { return false }
                        let dCust = normalizeName(d.effectivePPLCustomer.isEmpty ? d.invoiceTitle : d.effectivePPLCustomer)
                        let dMPN = normalizeKey(d.effectiveMPN)
                        let dQty = d.pplLiveSnapshot.liveQuantity ?? d.effectiveNetOutboundQty
                        let dDate = d.pplLiveSnapshot.liveDeliveryDate ?? d.orderDate ?? d.invoiceDate
                        return dCust == itemCust && dMPN == itemMPN && dQty == qty && sameDay(dDate, dt)
                    }
                    if exactCandidates.count == 1 {
                        mergedIndex = exactCandidates[0]
                    }
                }

                let erpSnap = ERPSnapshot(
                    readState: .readOK,
                    sourceFileName: erpDataset.fileName,
                    matchedBy: mergedIndex != nil ? "客户+型号+数量+日期(自动合龙)" : "ERP单据立单",
                    vendorOrderNumber: item.vendorOrderNumber.isEmpty ? nil : item.vendorOrderNumber,
                    outboundNumber: item.outboundNumber.isEmpty ? nil : item.outboundNumber,
                    storeID: item.storeID.isEmpty ? ComplianceDefaults.defaultStoreID : item.storeID,
                    mpn: item.mpn.isEmpty ? nil : item.mpn,
                    isInbound: item.isInbound,
                    inboundDate: item.inboundDate,
                    isOutboundReported: isOut ? true : item.isOutboundReported,
                    outboundDate: item.outboundDate,
                    outboundCustomer: item.outboundCustomer.isEmpty ? nil : item.outboundCustomer,
                    outboundQuantity: item.outboundQuantity,
                    returnQuantity: item.returnQuantity,
                    netOutboundQuantity: item.computedNetOutbound,
                    modelSpec: item.modelSpec.isEmpty ? nil : item.modelSpec,
                    fetchedAt: erpDataset.exportedAt ?? erpDataset.importedAt
                )

                if let idx = mergedIndex {
                    var target = deals[idx]
                    if !(target.dealSources?.contains(.erp) ?? false) {
                        target.dealSources = (target.dealSources ?? []) + [.erp]
                    }
                    target.erpInboundDate = target.erpInboundDate ?? item.inboundDate
                    target.erpOutboundDate = target.erpOutboundDate ?? item.outboundDate
                    if target.erpReportedCustomer.isEmpty { target.erpReportedCustomer = item.outboundCustomer }
                    if target.localOutboundNumber.isEmpty { target.localOutboundNumber = item.outboundNumber }
                    if target.localMPN.isEmpty { target.localMPN = item.mpn }
                    target.localNetOutboundQty = item.computedNetOutbound ?? target.localNetOutboundQty
                    target.erpSnapshot = erpSnap
                    target.sourceERPRecordIDs = (target.sourceERPRecordIDs ?? []) + [item.id]
                    refreshMissingLinks(&target)
                    deals[idx] = target
                } else {
                    // Rule B3: Check suspected match (same Customer + MPN, qty/date differs slightly) -> DO NOT auto-merge, only warn!
                    var suspectedNote: String? = nil
                    if !itemCust.isEmpty && !itemMPN.isEmpty {
                        if let suspect = deals.first(where: { d in
                            !d.pplLiveSnapshot.isCancelledPPL
                                && !(d.dealSources?.contains(.erp) ?? false)
                                && normalizeName(d.effectivePPLCustomer) == itemCust
                                && normalizeKey(d.effectiveMPN) == itemMPN
                        }) {
                            suspectedNote = "疑似与 \(suspect.displayIdentifier) 为同一单（客户与型号相同但数量/日期有差），请确认"
                        }
                    }

                    let prodText: String? = {
                        guard !item.mpn.isEmpty else { return nil }
                        if let q = itemQty { return "\(item.mpn)×\(q)" }
                        return item.mpn
                    }()
                    var deal = SORecord(
                        id: item.id,
                        soNumber: item.soNumber,
                        orderDate: nil,
                        productDetails: prodText,
                        erpInboundDate: item.inboundDate,
                        erpOutboundDate: item.outboundDate,
                        erpReportedCustomer: item.outboundCustomer,
                        localStoreID: item.storeID.isEmpty ? ComplianceDefaults.defaultStoreID : item.storeID,
                        localMPN: item.mpn,
                        localNetOutboundQty: isOut ? item.computedNetOutbound : nil,
                        localVendorOrderNumber: item.vendorOrderNumber,
                        localOutboundNumber: item.outboundNumber,
                        localModelSpec: item.modelSpec,
                        sourceFileName: erpDataset.fileName,
                        isIncompleteDeal: true,
                        dealSources: [.erp],
                        missingLinks: [],
                        suspectedMatchNote: suspectedNote,
                        sourcePPLRecordIDs: [],
                        sourceERPRecordIDs: [item.id],
                        sourceVATRecordIDs: [],
                        erpSnapshot: erpSnap
                    )
                    refreshMissingLinks(&deal)
                    deals.append(deal)
                }
            }
        }

        // 4. Pass 3: Unmatched VAT / Invoice records -> merge by exact invoiceNumber or unique Customer+Date, else new incomplete deal!
        if let vatDataset {
            for item in vatDataset.records {
                let invKey = normalizeKey(item.invoiceNumber)
                guard !invKey.isEmpty, !claimedInvoices.contains(invKey) else { continue }

                let kind = VATFileImporter.classifyStatus(item.checkStatus)
                let verifiedBool: Bool? = {
                    switch kind {
                    case .verifiedSuccess: return true
                    case .unchecked, .verifyFailed: return false
                    case .unavailable, .unknown: return nil
                    }
                }()
                let etiSnap = ETILiveSnapshot(
                    readState: item.unavailableReason != nil ? .unavailable(reason: item.unavailableReason!) : .readOK,
                    sourceFileName: vatDataset.fileName,
                    invoiceNumber: item.invoiceNumber,
                    checkKind: kind,
                    verifyStatusText: item.checkStatus.isEmpty ? "原样为空" : item.checkStatus,
                    checkResult: item.checkResult.isEmpty ? nil : item.checkResult,
                    checkTimeText: item.checkTime.isEmpty ? nil : item.checkTime,
                    isVerifiedSuccess: verifiedBool,
                    fetchedAt: vatDataset.exportedAt ?? vatDataset.importedAt
                )

                // Extract invoiceDate from explicit field or checkResult if present
                let invDate = DateParsing.parse(item.invoiceDateText, calendar: calendar)
                let uploadDate = DateParsing.parse(item.uploadDateText, calendar: calendar)
                    ?? (kind == .verifiedSuccess ? DateParsing.parse(item.checkTime, calendar: calendar) : nil)
                let invTitle = (item.invoiceTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

                // Rule B1: Exact invoiceNumber match in existing incomplete deals
                var mergedIndex = deals.firstIndex { normalizeKey($0.invoiceNumber) == invKey }

                // Rule B2: Unique exact (Customer + Date) match
                if mergedIndex == nil && !invTitle.isEmpty, let dt = invDate {
                    let normTitle = normalizeName(invTitle)
                    let cands = deals.indices.filter { idx in
                        let d = deals[idx]
                        guard !(d.dealSources?.contains(.vat) ?? false) else { return false }
                        let dCust = normalizeName(!d.effectiveERPReportedCustomer.isEmpty ? d.effectiveERPReportedCustomer : d.effectivePPLCustomer)
                        let dDate = d.effectiveOutboundDate ?? d.pplLiveSnapshot.liveDeliveryDate
                        return dCust == normTitle && sameDay(dDate, dt)
                    }
                    if cands.count == 1 { mergedIndex = cands[0] }
                }

                if let idx = mergedIndex {
                    var target = deals[idx]
                    if !(target.dealSources?.contains(.vat) ?? false) {
                        target.dealSources = (target.dealSources ?? []) + [.vat]
                    }
                    target.invoiceNumber = item.invoiceNumber
                    if target.invoiceTitle.isEmpty { target.invoiceTitle = invTitle }
                    target.invoiceDate = target.invoiceDate ?? invDate
                    target.etiUploadDate = target.etiUploadDate ?? uploadDate
                    target.etiLiveSnapshot = etiSnap
                    target.sourceVATRecordIDs = (target.sourceVATRecordIDs ?? []) + [item.id]
                    refreshMissingLinks(&target)
                    deals[idx] = target
                } else {
                    var deal = SORecord(
                        id: item.id,
                        soNumber: "",
                        orderDate: nil,
                        invoiceDate: invDate,
                        invoiceNumber: item.invoiceNumber,
                        invoiceTitle: invTitle,
                        etiUploadDate: uploadDate,
                        sourceFileName: vatDataset.fileName,
                        isIncompleteDeal: true,
                        dealSources: [.vat],
                        missingLinks: [],
                        sourcePPLRecordIDs: [],
                        sourceERPRecordIDs: [],
                        sourceVATRecordIDs: [item.id],
                        etiLiveSnapshot: etiSnap
                    )
                    refreshMissingLinks(&deal)
                    deals.append(deal)
                }
            }
        }

        return deals
    }

    // MARK: - Stage 6 C: Pure-Local Autocomplete Index (Frequency-Ranked Substring Matching)

    static func buildAutocompleteIndex(
        soRecords: [SORecord],
        erpDataset: ERPDataset?,
        pplDataset: PPLDataset?,
        vatDataset: VATDataset?,
        gdvDatasets: [GDVDataset]
    ) -> AutocompleteIndex {
        var companyFreq: [String: Int] = [:]
        var optyFreq: [String: Int] = [:]
        var soFreq: [String: Int] = [:]
        var orderFreq: [String: Int] = [:]
        var mpnFreq: [String: Int] = [:]
        var invFreq: [String: Int] = [:]

        func bump(_ dict: inout [String: Int], _ raw: String?) {
            guard let raw else { return }
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, !t.contains("示例") else { return }
            dict[t, default: 0] += 1
        }
        func bumpCompanies(_ raw: String?) {
            guard let raw else { return }
            let parts = raw.components(separatedBy: CharacterSet(charactersIn: "、；;,，\n\r"))
            for p in parts {
                let t = p.trimmingCharacters(in: .whitespacesAndNewlines)
                guard t.count >= 2, !t.contains("示例"), t != "—" else { continue }
                companyFreq[t, default: 0] += 1
            }
        }
        func bumpOptys(_ raw: String?) {
            guard let raw else { return }
            let parts = raw.components(separatedBy: CharacterSet(charactersIn: "；;,，、\n\r\t "))
            for p in parts {
                let t = p.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty, !t.contains("示例") else { continue }
                optyFreq[t, default: 0] += 1
            }
        }

        for r in soRecords where !r.isTemplateRow {
            bump(&soFreq, r.soNumber)
            bump(&orderFreq, r.orderNumber)
            bumpOptys(r.pplOpty)
            bumpCompanies(r.pplInitialCustomer)
            bumpCompanies(r.erpReportedCustomer)
            bumpCompanies(r.realBuyer)
            bumpCompanies(r.invoiceTitle)
            bumpCompanies(r.pplTargetCustomer)
            bump(&mpnFreq, r.localMPN)
            bump(&mpnFreq, r.effectiveMPN)
            for item in r.parsedProductItems { bump(&mpnFreq, item.mpn) }
            bump(&invFreq, r.invoiceNumber)
        }
        if let erpDataset {
            for e in erpDataset.records {
                bump(&soFreq, e.soNumber)
                bumpCompanies(e.outboundCustomer)
                bump(&mpnFreq, e.mpn)
            }
        }
        if let pplDataset {
            for p in pplDataset.records {
                bumpOptys(p.opty)
                bumpCompanies(p.customer)
                bump(&mpnFreq, p.mpn)
                bump(&soFreq, p.salesOrderNumber)
                bump(&orderFreq, p.purchaseOrderNumber)
            }
        }
        if let vatDataset {
            for v in vatDataset.records {
                bump(&invFreq, v.invoiceNumber)
                bumpCompanies(v.invoiceTitle)
            }
        }
        for gdv in gdvDatasets {
            for row in gdv.rows {
                bump(&mpnFreq, row.mpn)
            }
        }

        func rank(_ dict: [String: Int]) -> [String] {
            dict.sorted { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return lhs.key.localizedStandardCompare(rhs.key) == .orderedAscending
            }.map(\.key)
        }

        return AutocompleteIndex(
            companies: rank(companyFreq),
            optys: rank(optyFreq),
            soNumbers: rank(soFreq),
            orderNumbers: rank(orderFreq),
            mpns: rank(mpnFreq),
            invoiceNumbers: rank(invFreq)
        )
    }

    // MARK: - Stage 2 & 3: Apply PPL Read-Only File Snapshot (Cancelled/交易失败 NEVER counts as valid PPL!)

    static func applyPPLDataset(_ dataset: PPLDataset?, to records: [SORecord]) -> [SORecord] {
        guard let dataset else {
            return records.map { rec in
                var copy = rec
                copy.pplLiveSnapshot = .stage2Pending
                return copy
            }
        }

        var byOpty: [String: [PPLFileRecord]] = [:]
        for item in dataset.records {
            let k = normalizeKey(item.opty)
            guard !k.isEmpty else { continue }
            byOpty[k, default: []].append(item)
        }

        return records.map { rec in
            var copy = rec
            if copy.isTemplateRow {
                copy.pplLiveSnapshot = PPLLiveSnapshot(
                    readState: .unavailable(reason: "模板示例行不参与真实 PPL 核对"),
                    sourceFileName: dataset.fileName
                )
                return copy
            }

            var matchedItem: PPLFileRecord?
            var matchedBy: String?

            // 1. Primary match: by OPTY (supports multiple OPTYs separated by ；/;/,).
            // Stage 3 Item 8: ALWAYS prefer an active (non-cancelled) PPL over a cancelled/交易失败 PPL!
            let optyTokens = splitOptyTokens(copy.pplOpty)
            var cancelledFallback: PPLFileRecord?
            for token in optyTokens {
                if let candidates = byOpty[token] {
                    if let active = candidates.first(where: { !$0.isCancelledOrFailed }) {
                        matchedItem = active
                        matchedBy = "OPTY"
                        break
                    } else if cancelledFallback == nil, let cancelled = candidates.first {
                        cancelledFallback = cancelled
                    }
                }
            }

            // 2. Fallback match: by (Customer + MPN + Quantity) — STRICTLY ignore cancelled (交易失败) PPLs!
            if matchedItem == nil {
                let candidateCustomers = Set(
                    [copy.invoiceTitle, copy.realBuyer, copy.pplInitialCustomer, copy.effectiveERPReportedCustomer]
                        .map { normalizeName($0) }
                        .filter { !$0.isEmpty }
                )
                let recMPN = normalizeKey(copy.effectiveMPN)
                let recQty = copy.effectiveNetOutboundQty

                if !candidateCustomers.isEmpty && !recMPN.isEmpty, let recQty {
                    if let found = dataset.records.first(where: { item in
                        item.unavailableReason == nil
                            && !item.isCancelledOrFailed
                            && candidateCustomers.contains(normalizeName(item.customer))
                            && normalizeKey(item.mpn) == recMPN
                            && item.quantity == recQty
                    }) {
                        matchedItem = found
                        matchedBy = "客户+MPN+数量"
                    }
                }
            }

            // If no active PPL found, surface cancelled fallback honestly (marked isCancelled = true so it NEVER counts as valid!)
            if matchedItem == nil, let cancelled = cancelledFallback {
                matchedItem = cancelled
                matchedBy = "OPTY(已取消)"
            }

            guard let item = matchedItem else {
                copy.pplLiveSnapshot = PPLLiveSnapshot(
                    readState: .notFoundInSource,
                    sourceFileName: dataset.fileName,
                    fetchedAt: dataset.exportedAt ?? dataset.importedAt
                )
                return copy
            }

            if let reason = item.unavailableReason, !reason.isEmpty, !item.isForecastPPL, !item.isCancelledOrFailed {
                copy.pplLiveSnapshot = PPLLiveSnapshot(
                    readState: .unavailable(reason: reason),
                    sourceFileName: dataset.fileName,
                    matchedBy: matchedBy,
                    opty: item.opty.isEmpty ? nil : item.opty,
                    opportunityName: item.opportunityName,
                    liveCustomer: item.customer.isEmpty ? nil : item.customer,
                    liveMPN: item.mpn.isEmpty ? nil : item.mpn,
                    liveQuantity: item.quantity,
                    liveDeliveryDate: item.deliveryDate,
                    isFulfilled: item.isFulfilled,
                    stage: item.stage.isEmpty ? nil : item.stage,
                    isCancelled: item.isCancelledOrFailed,
                    isForecast: item.isForecastPPL,
                    fetchedAt: dataset.exportedAt ?? dataset.importedAt
                )
                return copy
            }

            copy.pplLiveSnapshot = PPLLiveSnapshot(
                readState: .readOK,
                sourceFileName: dataset.fileName,
                matchedBy: matchedBy,
                opty: item.opty.isEmpty ? nil : item.opty,
                opportunityName: item.opportunityName,
                liveCustomer: item.customer.isEmpty ? nil : item.customer,
                liveMPN: item.mpn.isEmpty ? nil : item.mpn,
                liveQuantity: item.quantity,
                liveDeliveryDate: item.deliveryDate,
                isFulfilled: item.isFulfilled,
                stage: item.stage.isEmpty ? nil : item.stage,
                isCancelled: item.isCancelledOrFailed,
                isForecast: item.isForecastPPL,
                fetchedAt: dataset.exportedAt ?? dataset.importedAt
            )
            return copy
        }
    }

    /// Stage 3 Items 8, 18, 19: Classifies PPL dataset into Forecast PPLs (shown), Claimed SO-linked PPLs (shown),
    /// and Historical Unclaimed PPLs (hidden — count returned only for transparency).
    static func classifyPPLOverview(dataset: PPLDataset?, records: [SORecord]) -> PPLOverviewResult {
        guard let dataset else { return .empty }

        var optyToSOs: [String: [String]] = [:]
        for rec in records where !rec.isTemplateRow && !rec.isFragmentDeal {
            for tok in splitOptyTokens(rec.pplOpty) {
                optyToSOs[tok, default: []].append(rec.soNumber)
            }
            if let liveOpty = rec.pplLiveSnapshot.opty {
                let tok = normalizeKey(liveOpty)
                if !tok.isEmpty && !(optyToSOs[tok]?.contains(rec.soNumber) ?? false) {
                    optyToSOs[tok, default: []].append(rec.soNumber)
                }
            }
        }

        var forecast: [PPLFileRecord] = []
        var claimedActive: [ClaimedPPLItem] = []
        var claimedCancelled: [ClaimedPPLItem] = []
        var hiddenUnclaimed = 0

        for item in dataset.records {
            let optyKey = normalizeKey(item.opty)
            let matchedSOs = optyKey.isEmpty ? [] : Array(Set(optyToSOs[optyKey] ?? [])).sorted()

            if item.isForecastPPL {
                forecast.append(item)
            } else if !matchedSOs.isEmpty {
                let claimed = ClaimedPPLItem(record: item, matchedSONumbers: matchedSOs)
                if item.isCancelledOrFailed {
                    claimedCancelled.append(claimed)
                } else {
                    claimedActive.append(claimed)
                }
            } else {
                // Stage 3 Item 19: Historical unclaimed PPL lines are NOT shown in the app.
                hiddenUnclaimed += 1
            }
        }

        return PPLOverviewResult(
            forecastRecords: forecast.sorted { $0.opty < $1.opty },
            claimedActive: claimedActive.sorted { $0.record.opty < $1.record.opty },
            claimedCancelled: claimedCancelled.sorted { $0.record.opty < $1.record.opty },
            hiddenHistoricalUnclaimedCount: hiddenUnclaimed
        )
    }

    // MARK: - Stage 2: Apply VAT (ETI / verifyee.com) Read-Only File Snapshot

    static func applyVATDataset(_ dataset: VATDataset?, to records: [SORecord]) -> [SORecord] {
        guard let dataset else {
            return records.map { rec in
                var copy = rec
                copy.etiLiveSnapshot = .stage2Pending
                return copy
            }
        }

        let byInvoice: [String: VATFileRecord] = Dictionary(
            dataset.records.compactMap { item -> (String, VATFileRecord)? in
                let k = normalizeKey(item.invoiceNumber)
                return k.isEmpty ? nil : (k, item)
            },
            uniquingKeysWith: { first, _ in first }
        )

        return records.map { rec in
            var copy = rec
            if copy.isTemplateRow {
                copy.etiLiveSnapshot = ETILiveSnapshot(
                    readState: .unavailable(reason: "模板示例行不参与真实 VAT 核对"),
                    sourceFileName: dataset.fileName,
                    checkKind: .unavailable
                )
                return copy
            }

            let invKey = normalizeKey(copy.invoiceNumber)
            guard !invKey.isEmpty else {
                copy.etiLiveSnapshot = ETILiveSnapshot(
                    readState: .unavailable(reason: "本地尚未填 20 位全电发票号码，无法按票号匹配 VAT"),
                    sourceFileName: dataset.fileName,
                    checkKind: .unavailable,
                    fetchedAt: dataset.exportedAt ?? dataset.importedAt
                )
                return copy
            }

            guard let item = byInvoice[invKey] else {
                copy.etiLiveSnapshot = ETILiveSnapshot(
                    readState: .notFoundInSource,
                    sourceFileName: dataset.fileName,
                    invoiceNumber: copy.invoiceNumber,
                    checkKind: .unavailable,
                    fetchedAt: dataset.exportedAt ?? dataset.importedAt
                )
                return copy
            }

            if let reason = item.unavailableReason, !reason.isEmpty {
                let rawStatus = item.checkStatus.isEmpty ? "看不到" : item.checkStatus
                let classified = VATFileImporter.classifyStatus(rawStatus)
                // Preserve "查无此票" faithfully as unchecked/missing when explicitly marked 查无此票
                if rawStatus.contains("查无此票") {
                    copy.etiLiveSnapshot = ETILiveSnapshot(
                        readState: .readOK,
                        sourceFileName: dataset.fileName,
                        invoiceNumber: item.invoiceNumber,
                        checkKind: .unchecked,
                        verifyStatusText: rawStatus,
                        checkResult: reason,
                        checkTimeText: item.checkTime.isEmpty ? nil : item.checkTime,
                        isVerifiedSuccess: false,
                        fetchedAt: dataset.exportedAt ?? dataset.importedAt
                    )
                    return copy
                }
                copy.etiLiveSnapshot = ETILiveSnapshot(
                    readState: .unavailable(reason: reason),
                    sourceFileName: dataset.fileName,
                    invoiceNumber: item.invoiceNumber,
                    checkKind: classified == .unavailable ? .unavailable : classified,
                    verifyStatusText: rawStatus,
                    checkResult: item.checkResult.isEmpty ? nil : item.checkResult,
                    checkTimeText: item.checkTime.isEmpty ? nil : item.checkTime,
                    isVerifiedSuccess: nil,
                    fetchedAt: dataset.exportedAt ?? dataset.importedAt
                )
                return copy
            }

            let kind = VATFileImporter.classifyStatus(item.checkStatus)
            let verifiedBool: Bool? = {
                switch kind {
                case .verifiedSuccess: return true
                case .unchecked, .verifyFailed: return false
                case .unavailable, .unknown: return nil
                }
            }()

            copy.etiLiveSnapshot = ETILiveSnapshot(
                readState: .readOK,
                sourceFileName: dataset.fileName,
                invoiceNumber: item.invoiceNumber,
                checkKind: kind,
                verifyStatusText: item.checkStatus.isEmpty ? "原样为空" : item.checkStatus,
                checkResult: item.checkResult.isEmpty ? nil : item.checkResult,
                checkTimeText: item.checkTime.isEmpty ? nil : item.checkTime,
                isVerifiedSuccess: verifiedBool,
                fetchedAt: dataset.exportedAt ?? dataset.importedAt
            )
            return copy
        }
    }

    // MARK: - Stage 3 & Stage 4 A1: Weekly GDV Aggregation (Anchored to GDV File's Own Week!)

    static func aggregateGDVBuckets(
        records: [SORecord],
        erpDataset: ERPDataset?,
        gdvDataset: GDVDataset?,
        selectedWeekDate: Date? = nil,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [GDVMPNBucket] {
        let fileWeekWindow = gdvDataset?.anchoredFileWeekWindow(fallbackReferenceDate: referenceDate, calendar: calendar)
        let anchorDate = selectedWeekDate
            ?? gdvDataset?.anchoredFileWeekDate(fallbackReferenceDate: referenceDate, calendar: calendar)
            ?? referenceDate
        let weekWindow = DateParsing.gdvWeekWindow(containing: anchorDate, calendar: calendar)
        let hasMatchingGDVFileForWeek = (gdvDataset != nil) && (fileWeekWindow?.isSameWeek(as: weekWindow, calendar: calendar) == true)

        struct GDVAcc {
            var storeID: String
            var mpn: String
            var sold: Int = 0
            var returns: Int = 0
            var stockSum: Int = 0
            var hasStock: Bool = false
            var rows: [Int] = []
            var types: Set<String> = []
            var errors: Set<String> = []
        }

        struct ERPWeeklyAcc {
            var storeID: String
            var mpn: String
            var realWeeklyNetOutbound: Int = 0
            var excludedFakeOutbound: Int = 0
            var soNumbers: Set<String> = []
            var latestOutboundDate: Date?
        }

        struct ERPStockAcc {
            var storeID: String
            var mpn: String
            var explicitStockBalance: Int? = nil
            var latestBalanceDate: Date? = nil
            var cumulativeInbound: Int = 0
            var hasInboundQty: Bool = false
            var cumulativeRealOutbound: Int = 0
        }

        // Stage 4 A1: ONLY load GDV rows when the GDV file actually belongs to `weekWindow`!
        // Never compare next week's ERP against last week's GDV file!
        var gdvMap: [String: GDVAcc] = [:]
        if hasMatchingGDVFileForWeek, let gdvDataset {
            for row in gdvDataset.rows {
                let rawSid = row.storeID.trimmingCharacters(in: .whitespacesAndNewlines)
                let resolvedSid = rawSid.isEmpty ? ComplianceDefaults.defaultStoreID : rawSid
                let sid = normalizeKey(resolvedSid)
                let mpn = normalizeKey(row.mpn)
                guard !sid.isEmpty, !mpn.isEmpty else { continue }
                let key = "\(sid)|\(mpn)"
                var acc = gdvMap[key] ?? GDVAcc(storeID: resolvedSid,
                                                mpn: row.mpn.trimmingCharacters(in: .whitespaces))
                acc.sold += row.soldQty
                acc.returns += row.returnQty
                if let st = row.stockQty {
                    acc.stockSum += st
                    acc.hasStock = true
                }
                acc.rows.append(row.rowNumber)
                let ct = row.customerType.trimmingCharacters(in: .whitespacesAndNewlines)
                if !ct.isEmpty { acc.types.insert(ct) }
                let err = row.errorMessage.trimmingCharacters(in: .whitespacesAndNewlines)
                if !err.isEmpty { acc.errors.insert(err) }
                gdvMap[key] = acc
            }
        }

        var erpWeeklyMap: [String: ERPWeeklyAcc] = [:]
        var erpStockMap: [String: ERPStockAcc] = [:]
        var countedSONumbers: Set<String> = []
        var erpDatasetKeysWithActivity: Set<String> = []

        // 1. Primary source: assistant's ERP read-only dataset
        if let erpDataset {
            for item in erpDataset.records {
                let rawSid = item.storeID.trimmingCharacters(in: .whitespacesAndNewlines)
                let resolvedSid = rawSid.isEmpty ? ComplianceDefaults.defaultStoreID : rawSid
                let sid = normalizeKey(resolvedSid)
                let mpn = normalizeKey(item.mpn)
                guard !sid.isEmpty, !mpn.isEmpty else { continue }
                let key = "\(sid)|\(mpn)"
                let netQty = item.computedNetOutbound ?? 0
                let isFake = item.isDetectedFakeOutbound
                let isOut = (item.isOutboundReported == true) || item.outboundDate != nil || netQty > 0

                // 1a. Cumulative stock balance up through selected week's Thursday cutoff (Item 11)
                let recordDate = item.outboundDate ?? item.inboundDate
                let isUpThroughCutoff = recordDate.map { calendar.startOfDay(for: $0) <= weekWindow.thursday } ?? true
                if isUpThroughCutoff {
                    var stockAcc = erpStockMap[key] ?? ERPStockAcc(storeID: resolvedSid, mpn: item.mpn.trimmingCharacters(in: .whitespaces))
                    if let explicitBal = item.stockBalance {
                        if let curD = stockAcc.latestBalanceDate, let rd = recordDate {
                            if rd >= curD {
                                stockAcc.explicitStockBalance = explicitBal
                                stockAcc.latestBalanceDate = rd
                            }
                        } else {
                            stockAcc.explicitStockBalance = explicitBal
                            stockAcc.latestBalanceDate = recordDate
                        }
                    }
                    if let inQty = item.inboundQuantity {
                        stockAcc.cumulativeInbound += inQty
                        stockAcc.hasInboundQty = true
                    }
                    if isOut && !isFake {
                        stockAcc.cumulativeRealOutbound += netQty
                    }
                    erpStockMap[key] = stockAcc
                }

                // 1b. Weekly real outbound ONLY for selected week Mon..Thu (Item 10 & Item 12: NO 3-month sum, NO fake outbound!)
                guard isOut else { continue }
                guard let outDate = item.outboundDate,
                      weekWindow.containsForGDVCutoff(outDate, calendar: calendar) else {
                    continue
                }

                var acc = erpWeeklyMap[key] ?? ERPWeeklyAcc(storeID: resolvedSid,
                                                            mpn: item.mpn.trimmingCharacters(in: .whitespaces))
                if isFake {
                    // Item 12: GDV 只报真出货，假出库绝不进 GDV
                    acc.excludedFakeOutbound += netQty
                } else {
                    acc.realWeeklyNetOutbound += netQty
                }
                let soKey = normalizeKey(item.soNumber)
                if !soKey.isEmpty {
                    acc.soNumbers.insert(item.soNumber)
                    countedSONumbers.insert(soKey)
                }
                if let cur = acc.latestOutboundDate {
                    acc.latestOutboundDate = max(cur, outDate)
                } else {
                    acc.latestOutboundDate = outDate
                }
                erpWeeklyMap[key] = acc
                erpDatasetKeysWithActivity.insert(key)
            }
        }

        // 2. Supplement from SO records (same weekly Mon..Thu window, excluding fake/taohuo outbounds)
        // Guard: NEVER double-count SOs whose outbound is already counted in `erpDataset`; just attach `soNumber`!
        for rec in records where !rec.isTemplateRow && !rec.isFragmentDeal {
            let soKey = normalizeKey(rec.soNumber)
            if !soKey.isEmpty && countedSONumbers.contains(soKey) { continue }
            guard rec.isERPOutbound else { continue }
            let sid = normalizeKey(rec.effectiveStoreID)
            let mpn = normalizeKey(rec.effectiveMPN)
            guard !sid.isEmpty, !mpn.isEmpty else { continue }
            guard let outDate = rec.effectiveOutboundDate,
                  weekWindow.containsForGDVCutoff(outDate, calendar: calendar) else {
                continue
            }
            let key = "\(sid)|\(mpn)"
            if erpDatasetKeysWithActivity.contains(key) {
                if !rec.soNumber.isEmpty {
                    erpWeeklyMap[key]?.soNumbers.insert(rec.soNumber)
                }
                continue
            }
            let netQty = rec.effectiveNetOutboundQty ?? 0
            let cust = rec.effectiveERPReportedCustomer
            let isFake = cust.contains("子公司") || cust.contains("自己") || cust.contains("假出库") || cust.contains("假报")
            var acc = erpWeeklyMap[key] ?? ERPWeeklyAcc(storeID: rec.effectiveStoreID.trimmingCharacters(in: .whitespaces),
                                                        mpn: rec.effectiveMPN.trimmingCharacters(in: .whitespaces))
            if isFake {
                acc.excludedFakeOutbound += netQty
            } else {
                acc.realWeeklyNetOutbound += netQty
            }
            if !rec.soNumber.isEmpty { acc.soNumbers.insert(rec.soNumber) }
            if let cur = acc.latestOutboundDate {
                acc.latestOutboundDate = max(cur, outDate)
            } else {
                acc.latestOutboundDate = outDate
            }
            erpWeeklyMap[key] = acc
        }

        let allKeys = Set(gdvMap.keys).union(erpWeeklyMap.keys)
        var buckets: [GDVMPNBucket] = []

        for key in allKeys {
            let g = gdvMap[key]
            let e = erpWeeklyMap[key]
            let s = erpStockMap[key]
            let storeID = g?.storeID ?? e?.storeID ?? s?.storeID ?? ComplianceDefaults.defaultStoreID
            let mpn = g?.mpn ?? e?.mpn ?? s?.mpn ?? ""
            let sold = g?.sold ?? 0
            let returns = g?.returns ?? 0
            let netSold = sold - returns
            let erpNet = e?.realWeeklyNetOutbound ?? 0
            let excludedFake = e?.excludedFakeOutbound ?? 0
            let errors = Array(g?.errors ?? []).sorted()

            let gdvStock: Int? = (g?.hasStock == true) ? g?.stockSum : nil
            let erpBalance: Int? = {
                if let explicit = s?.explicitStockBalance { return explicit }
                if let s, s.hasInboundQty { return s.cumulativeInbound - s.cumulativeRealOutbound }
                return nil
            }()

            let status: GDVMPNBucket.Status
            let stockStatus: GDVMPNBucket.StockStatus

            if !hasMatchingGDVFileForWeek {
                // Stage 4 A1: No GDV file for this viewed week -> NEVER red! Clearly mark 本周GDV未到.
                status = .gdvFileNotArrived
                stockStatus = .gdvFileNotArrived
            } else {
                if !errors.isEmpty {
                    status = .templateError
                } else if erpNet > netSold {
                    status = .unreportedOrShort
                } else if erpNet != netSold {
                    status = .overReportedOrDiff
                } else if erpNet == 0 && netSold == 0 {
                    status = .noERPOutbound
                } else {
                    status = .matched
                }

                if let bal = erpBalance {
                    if let gSt = gdvStock {
                        stockStatus = (gSt == bal) ? .matched : .mismatch
                    } else {
                        stockStatus = .gdvStockMissing
                    }
                } else {
                    stockStatus = .erpStockUnavailable
                }
            }

            buckets.append(GDVMPNBucket(
                storeID: storeID,
                mpn: mpn,
                gdvSoldTotal: sold,
                gdvReturnTotal: returns,
                gdvNetSold: netSold,
                gdvStockTotal: gdvStock,
                gdvRowNumbers: (g?.rows ?? []).sorted(),
                customerTypes: Array(g?.types ?? []).sorted(),
                errorMessages: errors,
                erpNetOutbound: erpNet,
                excludedFakeOutboundQty: excludedFake,
                erpCumulativeStockBalance: erpBalance,
                stockStatus: stockStatus,
                weekRangeLabel: weekWindow.label,
                weekMondayDate: weekWindow.monday,
                relatedSONumbers: Array(e?.soNumbers ?? []).sorted(),
                latestERPOutboundDate: e?.latestOutboundDate,
                status: status
            ))
        }

        // Default sort: red alerts first (sold or stock mismatch), then higher ERP outbound, then storeID, then MPN
        return buckets.sorted { lhs, rhs in
            if lhs.isRedAlert != rhs.isRedAlert { return lhs.isRedAlert }
            if lhs.delta != rhs.delta { return lhs.delta < rhs.delta }
            if lhs.erpNetOutbound != rhs.erpNetOutbound { return lhs.erpNetOutbound > rhs.erpNetOutbound }
            if lhs.storeID != rhs.storeID { return lhs.storeID < rhs.storeID }
            return lhs.mpn < rhs.mpn
        }
    }

    // MARK: - Stage 5: Custom Date Range GDV Aggregation (Multi-Week Summation + Missing-Week Neutral Marking)

    static func aggregateGDVBucketsForRange(
        records: [SORecord],
        erpDataset: ERPDataset?,
        gdvDatasets: [GDVDataset],
        query: DateRangeQuery,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> (buckets: [GDVMPNBucket], summary: GDVRangeSummary) {
        let (rawStart, rawEnd) = query.normalizedBounds(calendar: calendar)

        // Determine effective week span for enumerating covered GDV weeks (handles both two-sided and one-sided ranges)
        let allKnownDates: [Date] = {
            var ds: [Date] = []
            if let erpDataset {
                ds.append(contentsOf: erpDataset.records.compactMap(\.outboundDate))
            }
            for gdv in gdvDatasets {
                ds.append(gdv.anchoredFileWeekDate(fallbackReferenceDate: referenceDate, calendar: calendar))
            }
            return ds.map { calendar.startOfDay(for: $0) }
        }()

        let effectiveStart = rawStart ?? allKnownDates.min() ?? calendar.startOfDay(for: referenceDate)
        let effectiveEnd = rawEnd ?? max(allKnownDates.max() ?? calendar.startOfDay(for: referenceDate), effectiveStart)

        // Enumerate all distinct GDV week windows (Mon..Thu) overlapping [effectiveStart, effectiveEnd]
        var allRangeWeeks: [DateParsing.GDVWeekWindow] = []
        var cursorMonday = DateParsing.gdvWeekWindow(containing: effectiveStart, calendar: calendar).monday
        let endMonday = DateParsing.gdvWeekWindow(containing: effectiveEnd, calendar: calendar).monday
        var safety = 0
        while cursorMonday <= endMonday && safety < 260 {
            allRangeWeeks.append(DateParsing.gdvWeekWindow(containing: cursorMonday, calendar: calendar))
            guard let next = calendar.date(byAdding: .day, value: 7, to: cursorMonday) else { break }
            cursorMonday = next
            safety += 1
        }
        if allRangeWeeks.isEmpty {
            allRangeWeeks.append(DateParsing.gdvWeekWindow(containing: effectiveStart, calendar: calendar))
        }

        // Map each week to matching loaded GDV dataset(s)
        var coveredWeeks: [DateParsing.GDVWeekWindow] = []
        var missingGDVWeeks: [DateParsing.GDVWeekWindow] = []
        var matchedDatasetsByWeek: [(window: DateParsing.GDVWeekWindow, dataset: GDVDataset)] = []

        for w in allRangeWeeks {
            if let matching = gdvDatasets.first(where: {
                $0.anchoredFileWeekWindow(fallbackReferenceDate: referenceDate, calendar: calendar)
                    .isSameWeek(as: w, calendar: calendar)
            }) {
                coveredWeeks.append(w)
                matchedDatasetsByWeek.append((w, matching))
            } else {
                missingGDVWeeks.append(w)
            }
        }

        struct GDVAcc {
            var storeID: String
            var mpn: String
            var sold: Int = 0
            var returns: Int = 0
            var latestStockWeek: Date? = nil
            var latestStockSum: Int = 0
            var hasStock: Bool = false
            var rows: [Int] = []
            var types: Set<String> = []
            var errors: Set<String> = []
        }

        struct ERPAcc {
            var storeID: String
            var mpn: String
            var realRangeNetOutbound: Int = 0
            var excludedFakeOutbound: Int = 0
            var soNumbers: Set<String> = []
            var latestOutboundDate: Date?
            var hasOutboundInMissingGDVWeek: Bool = false
        }

        struct ERPStockAcc {
            var storeID: String
            var mpn: String
            var explicitStockBalance: Int? = nil
            var latestBalanceDate: Date? = nil
            var cumulativeInbound: Int = 0
            var hasInboundQty: Bool = false
            var cumulativeRealOutbound: Int = 0
        }

        // 1. Sum GDV sold/returns across all covered weeks in range; keep latest week's E-col stock balance
        var gdvMap: [String: GDVAcc] = [:]
        for pair in matchedDatasetsByWeek.sorted(by: { $0.window.monday < $1.window.monday }) {
            var weekStockByKey: [String: Int] = [:]
            for row in pair.dataset.rows {
                let rawSid = row.storeID.trimmingCharacters(in: .whitespacesAndNewlines)
                let resolvedSid = rawSid.isEmpty ? ComplianceDefaults.defaultStoreID : rawSid
                let sid = normalizeKey(resolvedSid)
                let mpn = normalizeKey(row.mpn)
                guard !sid.isEmpty, !mpn.isEmpty else { continue }
                let key = "\(sid)|\(mpn)"
                var acc = gdvMap[key] ?? GDVAcc(storeID: resolvedSid, mpn: row.mpn.trimmingCharacters(in: .whitespaces))
                acc.sold += row.soldQty
                acc.returns += row.returnQty
                acc.rows.append(row.rowNumber)
                let ct = row.customerType.trimmingCharacters(in: .whitespacesAndNewlines)
                if !ct.isEmpty { acc.types.insert(ct) }
                let err = row.errorMessage.trimmingCharacters(in: .whitespacesAndNewlines)
                if !err.isEmpty { acc.errors.insert(err) }
                if let st = row.stockQty {
                    weekStockByKey[key, default: 0] += st
                }
                gdvMap[key] = acc
            }
            for (key, stSum) in weekStockByKey {
                if var acc = gdvMap[key] {
                    if acc.latestStockWeek == nil || pair.window.monday >= acc.latestStockWeek! {
                        acc.latestStockWeek = pair.window.monday
                        acc.latestStockSum = stSum
                        acc.hasStock = true
                    }
                    gdvMap[key] = acc
                }
            }
        }

        // Helper: check if an outbound date falls in a week that has NO GDV file
        func isInMissingGDVWeek(_ date: Date) -> Bool {
            let w = DateParsing.gdvWeekWindow(containing: date, calendar: calendar)
            return missingGDVWeeks.contains { $0.isSameWeek(as: w, calendar: calendar) }
        }

        // 2. Sum ERP real outbounds in [rawStart, rawEnd] inclusive (fake outbounds strictly excluded!)
        var erpMap: [String: ERPAcc] = [:]
        var erpStockMap: [String: ERPStockAcc] = [:]
        var countedSONumbers: Set<String> = []
        var erpDatasetKeysWithActivity: Set<String> = []

        if let erpDataset {
            for item in erpDataset.records {
                let rawSid = item.storeID.trimmingCharacters(in: .whitespacesAndNewlines)
                let resolvedSid = rawSid.isEmpty ? ComplianceDefaults.defaultStoreID : rawSid
                let sid = normalizeKey(resolvedSid)
                let mpn = normalizeKey(item.mpn)
                guard !sid.isEmpty, !mpn.isEmpty else { continue }
                let key = "\(sid)|\(mpn)"
                let netQty = item.computedNetOutbound ?? 0
                let isFake = item.isDetectedFakeOutbound
                let isOut = (item.isOutboundReported == true) || item.outboundDate != nil || netQty > 0

                // Cumulative stock up through range end
                let recordDate = item.outboundDate ?? item.inboundDate
                let isUpThroughEnd = recordDate.map { calendar.startOfDay(for: $0) <= effectiveEnd } ?? true
                if isUpThroughEnd {
                    var stockAcc = erpStockMap[key] ?? ERPStockAcc(storeID: resolvedSid, mpn: item.mpn.trimmingCharacters(in: .whitespaces))
                    if let explicitBal = item.stockBalance {
                        if let curD = stockAcc.latestBalanceDate, let rd = recordDate {
                            if rd >= curD {
                                stockAcc.explicitStockBalance = explicitBal
                                stockAcc.latestBalanceDate = rd
                            }
                        } else {
                            stockAcc.explicitStockBalance = explicitBal
                            stockAcc.latestBalanceDate = recordDate
                        }
                    }
                    if let inQty = item.inboundQuantity {
                        stockAcc.cumulativeInbound += inQty
                        stockAcc.hasInboundQty = true
                    }
                    if isOut && !isFake {
                        stockAcc.cumulativeRealOutbound += netQty
                    }
                    erpStockMap[key] = stockAcc
                }

                guard isOut, let outDate = item.outboundDate, query.matches(outDate, calendar: calendar) else { continue }

                var acc = erpMap[key] ?? ERPAcc(storeID: resolvedSid, mpn: item.mpn.trimmingCharacters(in: .whitespaces))
                if isFake {
                    acc.excludedFakeOutbound += netQty
                } else {
                    acc.realRangeNetOutbound += netQty
                    if isInMissingGDVWeek(outDate) && netQty != 0 {
                        acc.hasOutboundInMissingGDVWeek = true
                    }
                }
                let soKey = normalizeKey(item.soNumber)
                if !soKey.isEmpty {
                    acc.soNumbers.insert(item.soNumber)
                    countedSONumbers.insert(soKey)
                }
                if let cur = acc.latestOutboundDate {
                    acc.latestOutboundDate = max(cur, outDate)
                } else {
                    acc.latestOutboundDate = outDate
                }
                erpMap[key] = acc
                erpDatasetKeysWithActivity.insert(key)
            }
        }

        // Supplement SO numbers (and quantities only if ERP dataset had no activity for this key)
        for rec in records where !rec.isTemplateRow && !rec.isFragmentDeal {
            let soKey = normalizeKey(rec.soNumber)
            if !soKey.isEmpty && countedSONumbers.contains(soKey) { continue }
            guard rec.isERPOutbound else { continue }
            let sid = normalizeKey(rec.effectiveStoreID)
            let mpn = normalizeKey(rec.effectiveMPN)
            guard !sid.isEmpty, !mpn.isEmpty else { continue }
            guard let outDate = rec.effectiveOutboundDate, query.matches(outDate, calendar: calendar) else { continue }

            let key = "\(sid)|\(mpn)"
            if erpDatasetKeysWithActivity.contains(key) {
                if !rec.soNumber.isEmpty {
                    erpMap[key]?.soNumbers.insert(rec.soNumber)
                }
                continue
            }
            let netQty = rec.effectiveNetOutboundQty ?? 0
            let cust = rec.effectiveERPReportedCustomer
            let isFake = cust.contains("子公司") || cust.contains("自己") || cust.contains("假出库") || cust.contains("假报")
            var acc = erpMap[key] ?? ERPAcc(storeID: rec.effectiveStoreID.trimmingCharacters(in: .whitespaces),
                                            mpn: rec.effectiveMPN.trimmingCharacters(in: .whitespaces))
            if isFake {
                acc.excludedFakeOutbound += netQty
            } else {
                acc.realRangeNetOutbound += netQty
                if isInMissingGDVWeek(outDate) && netQty != 0 {
                    acc.hasOutboundInMissingGDVWeek = true
                }
            }
            if !rec.soNumber.isEmpty { acc.soNumbers.insert(rec.soNumber) }
            if let cur = acc.latestOutboundDate {
                acc.latestOutboundDate = max(cur, outDate)
            } else {
                acc.latestOutboundDate = outDate
            }
            erpMap[key] = acc
        }

        let allKeys = Set(gdvMap.keys).union(erpMap.keys)
        var buckets: [GDVMPNBucket] = []

        for key in allKeys {
            let g = gdvMap[key]
            let e = erpMap[key]
            let s = erpStockMap[key]
            let storeID = g?.storeID ?? e?.storeID ?? s?.storeID ?? ComplianceDefaults.defaultStoreID
            let mpn = g?.mpn ?? e?.mpn ?? s?.mpn ?? ""
            let sold = g?.sold ?? 0
            let returns = g?.returns ?? 0
            let netSold = sold - returns
            let erpNet = e?.realRangeNetOutbound ?? 0
            let excludedFake = e?.excludedFakeOutbound ?? 0
            let errors = Array(g?.errors ?? []).sorted()

            let gdvStock: Int? = (g?.hasStock == true) ? g?.latestStockSum : nil
            let erpBalance: Int? = {
                if let explicit = s?.explicitStockBalance { return explicit }
                if let s, s.hasInboundQty { return s.cumulativeInbound - s.cumulativeRealOutbound }
                return nil
            }()

            let status: GDVMPNBucket.Status
            let stockStatus: GDVMPNBucket.StockStatus

            if coveredWeeks.isEmpty {
                // No GDV file at all in the queried range -> 本周GDV未到 (neutral, NOT red!)
                status = .gdvFileNotArrived
                stockStatus = .gdvFileNotArrived
            } else if !missingGDVWeeks.isEmpty && (e?.hasOutboundInMissingGDVWeek == true || g == nil) {
                // Range includes a week without GDV file that has outbound activity -> mark 本周GDV未到, NEVER red or aligned!
                status = .gdvFileNotArrived
                stockStatus = gdvStock == nil ? .gdvFileNotArrived : (erpBalance == nil ? .erpStockUnavailable : (gdvStock == erpBalance ? .matched : .mismatch))
            } else {
                if !errors.isEmpty {
                    status = .templateError
                } else if erpNet > netSold {
                    status = .unreportedOrShort
                } else if erpNet != netSold {
                    status = .overReportedOrDiff
                } else if erpNet == 0 && netSold == 0 {
                    status = .noERPOutbound
                } else {
                    status = .matched
                }

                if let bal = erpBalance {
                    if let gSt = gdvStock {
                        stockStatus = (gSt == bal) ? .matched : .mismatch
                    } else {
                        stockStatus = .gdvStockMissing
                    }
                } else {
                    stockStatus = .erpStockUnavailable
                }
            }

            buckets.append(GDVMPNBucket(
                storeID: storeID,
                mpn: mpn,
                gdvSoldTotal: sold,
                gdvReturnTotal: returns,
                gdvNetSold: netSold,
                gdvStockTotal: gdvStock,
                gdvRowNumbers: (g?.rows ?? []).sorted(),
                customerTypes: Array(g?.types ?? []).sorted(),
                errorMessages: errors,
                erpNetOutbound: erpNet,
                excludedFakeOutboundQty: excludedFake,
                erpCumulativeStockBalance: erpBalance,
                stockStatus: stockStatus,
                weekRangeLabel: query.rangeLabel,
                weekMondayDate: e?.latestOutboundDate.map { DateParsing.gdvWeekWindow(containing: $0, calendar: calendar).monday } ?? allRangeWeeks.first?.monday,
                relatedSONumbers: Array(e?.soNumbers ?? []).sorted(),
                latestERPOutboundDate: e?.latestOutboundDate,
                status: status
            ))
        }

        let sorted = buckets.sorted { lhs, rhs in
            if lhs.isRedAlert != rhs.isRedAlert { return lhs.isRedAlert }
            if lhs.erpNetOutbound != rhs.erpNetOutbound { return lhs.erpNetOutbound > rhs.erpNetOutbound }
            if lhs.storeID != rhs.storeID { return lhs.storeID < rhs.storeID }
            return lhs.mpn < rhs.mpn
        }
        let summary = GDVRangeSummary(
            rangeLabel: query.rangeLabel,
            coveredWeeks: coveredWeeks,
            missingGDVWeeks: missingGDVWeeks
        )
        return (sorted, summary)
    }

    // MARK: - Assess All SO Records Together

    static func assessAll(
        records: [SORecord],
        erpDataset: ERPDataset?,
        gdvDataset: GDVDataset?,
        selectedGDVWeekDate: Date? = nil,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> (assessments: [UUID: SOReconciliationAssessment], buckets: [GDVMPNBucket]) {
        // Viewed buckets for the GDV tab (respects user's DatePicker week)
        let viewedBuckets = aggregateGDVBuckets(
            records: records,
            erpDataset: erpDataset,
            gdvDataset: gdvDataset,
            selectedWeekDate: selectedGDVWeekDate,
            referenceDate: referenceDate,
            calendar: calendar
        )

        // Stage 4 A1: SO table's GDV judgment ALWAYS anchors to the GDV file's own week so both tabs never contradict!
        let fileAnchoredBuckets: [GDVMPNBucket]
        if let gdvDataset {
            let fileWeek = gdvDataset.anchoredFileWeekDate(fallbackReferenceDate: referenceDate, calendar: calendar)
            let viewedWeek = selectedGDVWeekDate ?? fileWeek
            if DateParsing.gdvWeekWindow(containing: fileWeek, calendar: calendar)
                .isSameWeek(as: DateParsing.gdvWeekWindow(containing: viewedWeek, calendar: calendar), calendar: calendar) {
                fileAnchoredBuckets = viewedBuckets
            } else {
                fileAnchoredBuckets = aggregateGDVBuckets(
                    records: records,
                    erpDataset: erpDataset,
                    gdvDataset: gdvDataset,
                    selectedWeekDate: fileWeek,
                    referenceDate: referenceDate,
                    calendar: calendar
                )
            }
        } else {
            fileAnchoredBuckets = []
        }

        let bucketIndex = Dictionary(uniqueKeysWithValues: fileAnchoredBuckets.map { ("\(normalizeKey($0.storeID))|\(normalizeKey($0.mpn))", $0) })

        var result: [UUID: SOReconciliationAssessment] = [:]
        for record in records {
            let assessment = assess(
                record: record,
                gdvDataset: gdvDataset,
                bucketIndex: bucketIndex,
                referenceDate: referenceDate,
                calendar: calendar
            )
            result[record.id] = assessment
        }
        return (result, viewedBuckets)
    }

    static func assess(
        record: SORecord,
        gdvDataset: GDVDataset?,
        bucketIndex: [String: GDVMPNBucket],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> SOReconciliationAssessment {
        let gdvSnap = evaluateGDV(record: record, gdvDataset: gdvDataset, bucketIndex: bucketIndex, referenceDate: referenceDate, calendar: calendar)
        let etiState = evaluateETICountdown(record: record, referenceDate: referenceDate, calendar: calendar)
        let pplReasons = evaluatePPLMismatches(record: record)
        let route = classifyRoute(record: record)
        let erpRefNote = buildERPReferenceNote(record: record, referenceDate: referenceDate, calendar: calendar)
        let suggestedTarget = computeSuggestedPPLTarget(record: record)

        var issues: [ReconciliationIssue] = []
        var invoiceQuestions: [String] = []

        // 1. GDV exception (Item 14 preserved: missing per-SO MPN is NEVER flagged as an anomaly)
        switch gdvSnap.matchKind {
        case .mismatchByMPN:
            issues.append(ReconciliationIssue(
                kind: .gdvUnreported,
                severity: .critical,
                title: "GDV对不上",
                detail: gdvSnap.note
            ))
        case .templateError:
            issues.append(ReconciliationIssue(
                kind: .gdvUnreported,
                severity: .critical,
                title: "GDV表M列报错",
                detail: gdvSnap.note
            ))
        case .noGDVFileLoaded:
            issues.append(ReconciliationIssue(
                kind: .gdvUnreported,
                severity: .critical,
                title: "GDV未导周报",
                detail: gdvSnap.note
            ))
        case .missingStoreOrMPN, .weekGDVNotArrived, .matchedByMPN, .manualDateOnly, .notOutboundYet:
            break
        }

        // 2. Stage 3 Item 5: Invoice-driven anchor checks (发票是锚，哪边没有就问用户怎么回事)
        let hasInvoice = record.invoiceDate != nil
            || !record.invoiceNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !record.invoiceTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasInvoice && !record.isTemplateRow {
            let invDesc = [
                record.invoiceTitle.isEmpty ? nil : "抬头「\(record.invoiceTitle)」",
                record.invoiceNumber.isEmpty ? nil : "票号 \(record.invoiceNumber)"
            ].compactMap { $0 }.joined(separator: "、")
            let invLabel = invDesc.isEmpty ? "已开票" : invDesc

            // 2a. Invoice exists, but ERP has no outbound record
            if !record.isERPOutbound {
                let q = "发票已开（\(invLabel)），但 ERP 里未见对应报出记录——请问这笔怎么回事？（是否漏报出、ERP 单号未关联，或跨单开票？）"
                invoiceQuestions.append(q)
                issues.append(ReconciliationIssue(
                    kind: .invoiceAnchorMissingERP,
                    severity: .critical,
                    title: "问：有发票但ERP未见体现",
                    detail: q
                ))
            }

            // 2b. Invoice exists, but PPL has no valid (non-cancelled) record
            let pplValid: Bool = {
                if record.pplLiveSnapshot.sourceFileName != nil {
                    return record.pplLiveSnapshot.readState == .readOK && !record.pplLiveSnapshot.isCancelledPPL
                }
                return !record.pplOpty.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || !record.pplInitialCustomer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }()
            if !pplValid {
                let targetHint = record.invoiceTitle.isEmpty ? "真买家" : "「\(record.invoiceTitle)」"
                let extra = record.pplLiveSnapshot.isCancelledPPL ? "（原 PPL 已成交易失败，不计入有效 PPL）" : ""
                let q = "发票已开（\(invLabel)），但 PPL 里未见有效对应记录\(extra)——请问这笔怎么回事？（是否尚未给\(targetHint)新建 PPL？）"
                invoiceQuestions.append(q)
                issues.append(ReconciliationIssue(
                    kind: .invoiceAnchorMissingPPL,
                    severity: .critical,
                    title: "问：有发票但PPL未见有效记录",
                    detail: q
                ))
            }
        }

        // 3. Stage 3 Item 6: Invoice title != ERP reported customer -> remind ERP return & reissue (做退货，不是冲掉)
        let invTitleNorm = normalizeName(record.invoiceTitle)
        let erpCustNorm = normalizeName(record.effectiveERPReportedCustomer)
        let needsERPReturnReissue = !record.isTemplateRow && !invTitleNorm.isEmpty && !erpCustNorm.isEmpty && invTitleNorm != erpCustNorm
        if needsERPReturnReissue {
            issues.append(ReconciliationIssue(
                kind: .erpReturnReissueNeeded,
                severity: .critical,
                title: "提醒ERP退货重出",
                detail: "发票抬头「\(record.invoiceTitle)」≠ ERP报出客户「\(record.effectiveERPReportedCustomer)」，请先在 ERP 做退货（不是冲掉），再重新报出给「\(record.invoiceTitle)」。"
            ))
        }

        // 4. PPL mismatch exception (Items 7 & 8: cancel old + create new per invoice title; cancelled PPL never valid)
        if !pplReasons.isEmpty && !record.isTemplateRow {
            issues.append(ReconciliationIssue(
                kind: .pplMismatch,
                severity: .critical,
                title: "PPL对不上",
                detail: pplReasons.joined(separator: "；")
            ))
        }

        // 5. VAT (system name: ETI) dual-deadline & verification check (Items 15-17)
        var hasVATFailure = false
        switch etiState {
        case .overdue(let daysOverdue, let info):
            let vatSuffix = vatRawStatusSuffix(record.etiLiveSnapshot)
            let invSecond = info.invoiceDeadline.map { "；开票30天第二道截止 \(DateParsing.formatDate($0))" } ?? ""
            issues.append(ReconciliationIssue(
                kind: .invoiceNotUploaded,
                severity: .critical,
                title: "VAT已超期",
                detail: "有效30天截止日 \(DateParsing.formatDate(info.effectiveDeadline))（\(info.effectiveSource.shortLabel)），已超 \(daysOverdue) 天\(invSecond)\(vatSuffix)，请您本人登录 VAT 处理"
            ))
        case .urgentSoon(let days, let info):
            let dayText = days == 0 ? "今天截止（剩0天）" : "仅剩 \(days) 天"
            let vatSuffix = vatRawStatusSuffix(record.etiLiveSnapshot)
            let invSecond = info.invoiceDeadline.map { "；开票30天第二道截止 \(DateParsing.formatDate($0))" } ?? ""
            issues.append(ReconciliationIssue(
                kind: .invoiceNotUploaded,
                severity: .critical,
                title: "VAT快超期（每日催）",
                detail: "有效30天截止日 \(DateParsing.formatDate(info.effectiveDeadline))（\(info.effectiveSource.shortLabel)），\(dayText)\(invSecond)\(vatSuffix)，请您本人尽早登录 VAT 上传"
            ))
        case .activeCountdown(let days, let info):
            let vatSuffix = vatRawStatusSuffix(record.etiLiveSnapshot)
            let invSecond = info.invoiceDeadline.map { "；开票30天第二道截止 \(DateParsing.formatDate($0))" } ?? ""
            issues.append(ReconciliationIssue(
                kind: .invoiceNotUploaded,
                severity: .warning,
                title: "待传VAT（每日提醒）",
                detail: "有效30天截止日 \(DateParsing.formatDate(info.effectiveDeadline))（\(info.effectiveSource.shortLabel)，剩 \(days) 天）\(invSecond)\(vatSuffix)，请您本人按期上传"
            ))
        case .invoicedWithoutDate:
            let vatSuffix = vatRawStatusSuffix(record.etiLiveSnapshot)
            issues.append(ReconciliationIssue(
                kind: .invoiceNotUploaded,
                severity: .warning,
                title: "缺开票/报出日",
                detail: "已填发票号但无 ERP 报出日与开票日，无法起算30天截止日\(vatSuffix)"
            ))
        case .uploaded:
            if record.etiLiveSnapshot.readState == .readOK {
                switch record.etiLiveSnapshot.checkKind {
                case .verifyFailed:
                    hasVATFailure = true
                    let res = record.etiLiveSnapshot.checkResult.map { "（\($0)）" } ?? ""
                    issues.append(ReconciliationIssue(
                        kind: .invoiceNotUploaded,
                        severity: .critical,
                        title: "VAT查验失败",
                        detail: "VAT(ETI) 查验状态为「\(record.etiLiveSnapshot.verifyStatusText ?? "查验失败")」\(res)，请登录 VAT 核对"
                    ))
                case .unchecked:
                    hasVATFailure = true
                    let res = record.etiLiveSnapshot.checkResult.map { "（\($0)）" } ?? ""
                    let raw = record.etiLiveSnapshot.verifyStatusText ?? "未查验"
                    issues.append(ReconciliationIssue(
                        kind: .invoiceNotUploaded,
                        severity: .critical,
                        title: raw.contains("查无此票") ? "VAT查无此票" : "VAT未查验",
                        detail: "VAT(ETI) 系统原样状态为「\(raw)」\(res)，请您本人核实"
                    ))
                case .verifiedSuccess, .unavailable, .unknown:
                    break
                }
            }
        case .notStarted:
            if record.etiLiveSnapshot.readState == .readOK && record.etiLiveSnapshot.checkKind == .verifyFailed {
                hasVATFailure = true
                issues.append(ReconciliationIssue(
                    kind: .invoiceNotUploaded,
                    severity: .critical,
                    title: "VAT查验失败",
                    detail: "VAT(ETI) 查验状态为「\(record.etiLiveSnapshot.verifyStatusText ?? "查验失败")」，请登录 VAT 核对"
                ))
            }
        }

        // 6. Reminder engine (Stage 3 Item 15: VAT daily reminder + GDV Thursday cutoff)
        let (reminders, progress) = ReminderEngine.evaluateReminders(
            record: record,
            etiCountdown: etiState,
            gdvSnapshot: gdvSnap,
            referenceDate: referenceDate,
            calendar: calendar
        )

        // 7. Stage 3 Items 1-4: Alignment (ERP+PPL+GDV), Completion (对齐 + VAT查验成功), 套货中, 快超期, 待处理
        let erpAligned = record.isERPOutbound && !needsERPReturnReissue && !issues.contains { $0.kind == .invoiceAnchorMissingERP }
        let pplHasRecord = (record.pplLiveSnapshot.readState == .readOK && !record.pplLiveSnapshot.isCancelledPPL)
            || (record.pplLiveSnapshot.sourceFileName == nil && (!record.pplInitialCustomer.isEmpty || !record.pplOpty.isEmpty))
        let pplAligned = pplHasRecord && pplReasons.isEmpty && !record.pplLiveSnapshot.isCancelledPPL && !issues.contains { $0.kind == .invoiceAnchorMissingPPL }
        let gdvAligned = !gdvSnap.isRedAlert

        let isTaohuoRoute: Bool = {
            if case .taohuo = route { return true }
            return needsERPReturnReissue
        }()

        let isTripleAligned = !record.isTemplateRow && erpAligned && pplAligned && gdvAligned && !isTaohuoRoute

        let isVATUploadedAndVerified: Bool = {
            if record.etiLiveSnapshot.readState == .readOK {
                return record.etiLiveSnapshot.checkKind == .verifiedSuccess
            }
            if record.etiLiveSnapshot.sourceFileName != nil {
                // VAT file is loaded, but this invoice wasn't verified success (e.g. 未查到/看不到): cannot claim 完成!
                return false
            }
            return record.etiUploadDate != nil && !hasVATFailure
        }()

        let isCompleted = isTripleAligned && isVATUploadedAndVerified

        let statusTier: SOStatusTier
        if record.isFragmentDeal {
            statusTier = .pendingIssues
        } else if isCompleted {
            statusTier = .completed
        } else if isTaohuoRoute && !record.isTemplateRow {
            statusTier = .taohuoInProgress
        } else if isTripleAligned && !etiState.isRedAlert && !hasVATFailure {
            statusTier = .aligned
        } else if !record.isTemplateRow && (etiState.isRedAlert || hasVATFailure) {
            statusTier = .urgentVAT
        } else if isTripleAligned {
            statusTier = .aligned
        } else {
            statusTier = .pendingIssues
        }

        let nextAction = buildNextActionText(
            record: record,
            statusTier: statusTier,
            gdv: gdvSnap,
            eti: etiState,
            pplMismatches: pplReasons,
            invoiceQuestions: invoiceQuestions,
            needsERPReturnReissue: needsERPReturnReissue,
            suggestedPPLTarget: suggestedTarget,
            erpRefNote: erpRefNote,
            isTripleAligned: isTripleAligned,
            isCompleted: isCompleted
        )

        return SOReconciliationAssessment(
            recordID: record.id,
            statusTier: statusTier,
            gdvSnapshot: gdvSnap,
            etiCountdown: etiState,
            route: route,
            issues: issues,
            pplMismatchReasons: pplReasons,
            invoiceAnchorQuestions: invoiceQuestions,
            suggestedPPLTarget: suggestedTarget,
            erpOutboundReferenceNote: erpRefNote,
            activeReminders: reminders,
            reminderProgress: progress,
            nextActionText: nextAction,
            isTripleAligned: isTripleAligned,
            isCompleted: isCompleted,
            hasVATFailure: hasVATFailure
        )
    }

    // MARK: - Stage 3 Item 16: Dual 30-Day VAT Countdown (ERP Outbound +30d & Invoice +30d; Earlier Governs)

    static func evaluateETICountdown(
        record: SORecord,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> ETICountdownState {
        let today = calendar.startOfDay(for: referenceDate)

        let erpDeadline: Date? = record.effectiveOutboundDate.flatMap {
            calendar.date(byAdding: .day, value: vatDeadlineDays, to: calendar.startOfDay(for: $0))
        }
        let invoiceDeadline: Date? = record.invoiceDate.flatMap {
            calendar.date(byAdding: .day, value: vatDeadlineDays, to: calendar.startOfDay(for: $0))
        }

        let deadlineInfo: VATDeadlineInfo? = {
            switch (erpDeadline, invoiceDeadline) {
            case (let e?, let i?):
                if e < i {
                    return VATDeadlineInfo(erpDeadline: e, invoiceDeadline: i, effectiveDeadline: e, effectiveSource: .erpOutbound)
                } else if i < e {
                    return VATDeadlineInfo(erpDeadline: e, invoiceDeadline: i, effectiveDeadline: i, effectiveSource: .invoiceDate)
                } else {
                    return VATDeadlineInfo(erpDeadline: e, invoiceDeadline: i, effectiveDeadline: e, effectiveSource: .bothEqual)
                }
            case (let e?, nil):
                return VATDeadlineInfo(erpDeadline: e, invoiceDeadline: nil, effectiveDeadline: e, effectiveSource: .erpOutbound)
            case (nil, let i?):
                return VATDeadlineInfo(erpDeadline: nil, invoiceDeadline: i, effectiveDeadline: i, effectiveSource: .invoiceDate)
            case (nil, nil):
                return nil
            }
        }()

        // If VAT is already verified success in VAT file or local upload date is set
        if let uploadDate = record.etiUploadDate {
            let uploadStart = calendar.startOfDay(for: uploadDate)
            let wasLate = deadlineInfo.map { uploadStart > $0.effectiveDeadline } ?? false
            return .uploaded(uploadDate: uploadStart, info: deadlineInfo, wasLate: wasLate)
        }
        if record.etiLiveSnapshot.readState == .readOK && record.etiLiveSnapshot.checkKind == .verifiedSuccess {
            let parsedCheck = DateParsing.parse(record.etiLiveSnapshot.checkTimeText, calendar: calendar) ?? today
            let wasLate = deadlineInfo.map { parsedCheck > $0.effectiveDeadline } ?? false
            return .uploaded(uploadDate: parsedCheck, info: deadlineInfo, wasLate: wasLate)
        }

        guard let info = deadlineInfo else {
            let hasInvNo = !record.invoiceNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return hasInvNo ? .invoicedWithoutDate : .notStarted
        }

        let remaining = calendar.dateComponents([.day], from: today, to: info.effectiveDeadline).day ?? 0
        if remaining < 0 {
            return .overdue(daysOverdue: abs(remaining), info: info)
        } else if remaining <= vatUrgentWindowDays {
            return .urgentSoon(daysRemaining: remaining, info: info)
        } else {
            return .activeCountdown(daysRemaining: remaining, info: info)
        }
    }

    // MARK: - Stage 3 Item 9: ERP Outbound Binary Status + 3-Day Reference Hint Only (Never Hard Red)

    static func buildERPReferenceNote(
        record: SORecord,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        if record.isERPOutbound {
            if let outDate = record.effectiveOutboundDate {
                return "已报出（\(DateParsing.formatDate(outDate))）"
            }
            return "已报出"
        }
        let today = calendar.startOfDay(for: referenceDate)
        if let anchor = record.effectiveInboundDate ?? record.orderDate {
            let days = max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: anchor), to: today).day ?? 0)
            return "未报出 · 已 \(days) 天（厂家参考3天，实际等催，报了就行）"
        }
        return "未报出（厂家参考3天，实际等催，报了就行）"
    }

    // MARK: - Stage 3 Item 7: Suggested PPL Target = Invoice Title

    static func computeSuggestedPPLTarget(record: SORecord) -> String? {
        let invTitle = record.invoiceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !invTitle.isEmpty { return invTitle }
        let manual = record.pplTargetCustomer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !manual.isEmpty { return manual }
        let realBuyer = record.realBuyer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !realBuyer.isEmpty { return realBuyer }
        return nil
    }

    // MARK: - Per-SO GDV Snapshot (Stage 4 A1: Anchored to GDV File's Own Week!)

    static func evaluateGDV(
        record: SORecord,
        gdvDataset: GDVDataset?,
        bucketIndex: [String: GDVMPNBucket],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> GDVSnapshot {
        if !record.isERPOutbound {
            return GDVSnapshot(
                matchKind: .notOutboundYet,
                weekLabel: gdvDataset?.anchoredFileWeekWindow(fallbackReferenceDate: referenceDate, calendar: calendar).shortLabel,
                storeID: record.effectiveStoreID,
                mpn: record.effectiveMPN.isEmpty ? nil : record.effectiveMPN,
                sourceFileName: gdvDataset?.fileName,
                note: "ERP尚未报出，暂无需报GDV"
            )
        }

        if let gdvDataset {
            let fileWindow = gdvDataset.anchoredFileWeekWindow(fallbackReferenceDate: referenceDate, calendar: calendar)
            let fileWeekLabel = fileWindow.shortLabel

            // Stage 4 A1: Check whether this SO's outbound week matches the loaded GDV file's own week!
            if let outDate = record.effectiveOutboundDate {
                let soWindow = DateParsing.gdvWeekWindow(containing: outDate, calendar: calendar)
                if !soWindow.isSameWeek(as: fileWindow, calendar: calendar) {
                    if let manual = record.gdvReportedDate, outDate < fileWindow.monday {
                        return GDVSnapshot(
                            matchKind: .manualDateOnly,
                            weekLabel: soWindow.shortLabel,
                            storeID: record.effectiveStoreID,
                            mpn: record.effectiveMPN.isEmpty ? nil : record.effectiveMPN,
                            sourceFileName: gdvDataset.fileName,
                            note: "表内已填GDV报送日（\(DateParsing.formatDate(manual))）；当前载入周报为 \(fileWeekLabel)"
                        )
                    }
                    let noteText: String
                    if calendar.startOfDay(for: outDate) > fileWindow.thursday {
                        noteText = "本周（\(soWindow.shortLabel)）GDV未到 / 看不到（当前载入的是 \(fileWeekLabel) 周报），不算红也不算GDV已对齐"
                    } else {
                        noteText = "该周（\(soWindow.shortLabel)）未载入GDV周报 / 看不到（当前载入的是 \(fileWeekLabel) 周报），不算红也不算GDV已对齐"
                    }
                    return GDVSnapshot(
                        matchKind: .weekGDVNotArrived,
                        weekLabel: soWindow.shortLabel,
                        storeID: record.effectiveStoreID,
                        mpn: record.effectiveMPN.isEmpty ? nil : record.effectiveMPN,
                        sourceFileName: gdvDataset.fileName,
                        note: noteText
                    )
                }
            }

            let sid = normalizeKey(record.effectiveStoreID)
            let mpn = normalizeKey(record.effectiveMPN)

            if sid.isEmpty || mpn.isEmpty {
                if let manual = record.gdvReportedDate {
                    return GDVSnapshot(
                        matchKind: .manualDateOnly,
                        weekLabel: fileWeekLabel,
                        storeID: record.effectiveStoreID,
                        sourceFileName: gdvDataset.fileName,
                        note: "表内已填GDV报送日（\(DateParsing.formatDate(manual))）；GDV 按周汇总核对（店面 \(record.effectiveStoreID)），见「GDV 按周汇总」页"
                    )
                }
                return GDVSnapshot(
                    matchKind: .missingStoreOrMPN,
                    weekLabel: fileWeekLabel,
                    storeID: record.effectiveStoreID,
                    mpn: nil,
                    sourceFileName: gdvDataset.fileName,
                    note: "按周汇总核对，见 GDV 页（Apple Reseller 周报无 SO 号与日期，店面 ID 默认 \(record.effectiveStoreID)）"
                )
            }

            let key = "\(sid)|\(mpn)"
            if let bucket = bucketIndex[key] {
                let rowDesc = bucket.gdvRowNumbers.isEmpty ? "GDV表无该MPN行" : "Simple表第\(bucket.gdvRowNumbers.map(String.init).joined(separator: "/"))行"
                switch bucket.status {
                case .gdvFileNotArrived:
                    return GDVSnapshot(
                        matchKind: .weekGDVNotArrived,
                        weekLabel: fileWeekLabel,
                        storeID: bucket.storeID,
                        mpn: bucket.mpn,
                        sourceFileName: gdvDataset.fileName,
                        note: "本周GDV未到 / 看不到，不算红也不算GDV已对齐"
                    )
                case .matched, .noERPOutbound:
                    if bucket.isStockRedAlert {
                        return GDVSnapshot(
                            matchKind: .mismatchByMPN,
                            weekLabel: fileWeekLabel,
                            storeID: bucket.storeID,
                            mpn: bucket.mpn,
                            gdvSoldTotal: bucket.gdvSoldTotal,
                            gdvReturnTotal: bucket.gdvReturnTotal,
                            gdvNetSold: bucket.gdvNetSold,
                            erpBucketNetOutbound: bucket.erpNetOutbound,
                            gdvStockTotal: bucket.gdvStockTotal,
                            customerTypes: bucket.customerTypes,
                            gdvRowNumbers: bucket.gdvRowNumbers,
                            sourceFileName: gdvDataset.fileName,
                            note: "GDV E列库存 \(bucket.gdvStockTotal ?? 0) ≠ ERP累计结余 \(bucket.erpCumulativeStockBalance ?? 0)（\(bucket.storeID) + \(bucket.mpn)）"
                        )
                    }
                    return GDVSnapshot(
                        matchKind: .matchedByMPN,
                        weekLabel: fileWeekLabel,
                        storeID: bucket.storeID,
                        mpn: bucket.mpn,
                        gdvSoldTotal: bucket.gdvSoldTotal,
                        gdvReturnTotal: bucket.gdvReturnTotal,
                        gdvNetSold: bucket.gdvNetSold,
                        erpBucketNetOutbound: bucket.erpNetOutbound,
                        gdvStockTotal: bucket.gdvStockTotal,
                        customerTypes: bucket.customerTypes,
                        gdvRowNumbers: bucket.gdvRowNumbers,
                        sourceFileName: gdvDataset.fileName,
                        note: "文件所属周 \(fileWeekLabel)：\(bucket.storeID) + \(bucket.mpn) GDV净售 \(bucket.gdvNetSold) 与当周ERP真出库 \(bucket.erpNetOutbound) 一致（\(rowDesc)）"
                    )
                case .templateError:
                    return GDVSnapshot(
                        matchKind: .templateError,
                        weekLabel: fileWeekLabel,
                        storeID: bucket.storeID,
                        mpn: bucket.mpn,
                        gdvSoldTotal: bucket.gdvSoldTotal,
                        gdvReturnTotal: bucket.gdvReturnTotal,
                        gdvNetSold: bucket.gdvNetSold,
                        erpBucketNetOutbound: bucket.erpNetOutbound,
                        gdvStockTotal: bucket.gdvStockTotal,
                        customerTypes: bucket.customerTypes,
                        gdvRowNumbers: bucket.gdvRowNumbers,
                        templateErrors: bucket.errorMessages,
                        sourceFileName: gdvDataset.fileName,
                        note: "GDV周报 M列报错：\(bucket.errorMessages.joined(separator: "；"))（\(bucket.storeID) + \(bucket.mpn)）"
                    )
                case .unreportedOrShort, .overReportedOrDiff:
                    let diff = bucket.delta
                    let diffText = diff < 0 ? "少报 \(abs(diff)) 台" : "多报 \(diff) 台"
                    return GDVSnapshot(
                        matchKind: .mismatchByMPN,
                        weekLabel: fileWeekLabel,
                        storeID: bucket.storeID,
                        mpn: bucket.mpn,
                        gdvSoldTotal: bucket.gdvSoldTotal,
                        gdvReturnTotal: bucket.gdvReturnTotal,
                        gdvNetSold: bucket.gdvNetSold,
                        erpBucketNetOutbound: bucket.erpNetOutbound,
                        gdvStockTotal: bucket.gdvStockTotal,
                        customerTypes: bucket.customerTypes,
                        gdvRowNumbers: bucket.gdvRowNumbers,
                        sourceFileName: gdvDataset.fileName,
                        note: "文件所属周 \(fileWeekLabel)：\(bucket.storeID) + \(bucket.mpn) GDV净售 \(bucket.gdvNetSold)，当周ERP真出库 \(bucket.erpNetOutbound)，\(diffText)（\(rowDesc)），请于周四截止前核对补报"
                    )
                }
            }

            return GDVSnapshot(
                matchKind: .weekGDVNotArrived,
                weekLabel: fileWeekLabel,
                storeID: record.effectiveStoreID,
                mpn: record.effectiveMPN,
                sourceFileName: gdvDataset.fileName,
                note: "非当前GDV周报（\(fileWeekLabel)）所属周或该周未报，按周汇总核对见 GDV 页"
            )
        }

        if let manualDate = record.gdvReportedDate {
            return GDVSnapshot(
                matchKind: .manualDateOnly,
                storeID: record.effectiveStoreID,
                mpn: record.effectiveMPN.isEmpty ? nil : record.effectiveMPN,
                note: "对账表内已填GDV报送日（\(DateParsing.formatDate(manualDate))），按周汇总核对见 GDV 页"
            )
        }

        return GDVSnapshot(
            matchKind: .noGDVFileLoaded,
            storeID: record.effectiveStoreID,
            mpn: record.effectiveMPN.isEmpty ? nil : record.effectiveMPN,
            note: "ERP已出库，尚未导入当周GDV周报，请导入并选择对应周次核对"
        )
    }

    // MARK: - PPL Consistency Check (Items 7 & 8: Cancel Old + Create New, Cancelled PPL Never Valid)

    static func evaluatePPLMismatches(record: SORecord) -> [String] {
        var reasons: [String] = []

        if record.pplLiveSnapshot.isCancelledPPL {
            let opty = record.pplLiveSnapshot.opty ?? record.pplOpty
            let target = computeSuggestedPPLTarget(record: record)
            let suffix = target.map { "，建议按发票抬头给「\($0)」新建 PPL" } ?? "，需给真买家新建 PPL"
            reasons.append("旧 PPL（\(opty.isEmpty ? "已取消" : opty)）已成交易失败，永不计入有效 PPL\(suffix)")
        }

        let pplCustRaw = (record.pplLiveSnapshot.liveCustomer?.isEmpty == false)
            ? (record.pplLiveSnapshot.liveCustomer ?? "")
            : record.pplInitialCustomer
        let erpCustRaw = record.effectiveERPReportedCustomer
        let realBuyerRaw = record.realBuyer
        let invTitleRaw = record.invoiceTitle
        let suggestedRaw = computeSuggestedPPLTarget(record: record) ?? ""

        let pplCust = normalizeName(pplCustRaw)
        let erpCust = normalizeName(erpCustRaw)
        let realBuyer = normalizeName(realBuyerRaw)
        let invTitle = normalizeName(invTitleRaw)
        let suggested = normalizeName(suggestedRaw)

        if !pplCust.isEmpty && !invTitle.isEmpty && pplCust != invTitle {
            reasons.append("PPL客户「\(pplCustRaw)」≠ 发票抬头「\(invTitleRaw)」（需取消旧PPL，给「\(invTitleRaw)」新建PPL）")
        }
        if !pplCust.isEmpty && !realBuyer.isEmpty && pplCust != realBuyer {
            reasons.append("PPL客户「\(pplCustRaw)」≠ 真实买家「\(realBuyerRaw)」")
        }
        if !pplCust.isEmpty && !erpCust.isEmpty && pplCust != erpCust {
            reasons.append("PPL客户「\(pplCustRaw)」≠ ERP报出客户「\(erpCustRaw)」")
        }
        if !erpCust.isEmpty && !realBuyer.isEmpty && erpCust != realBuyer {
            reasons.append("ERP报出客户「\(erpCustRaw)」≠ 真实买家「\(realBuyerRaw)」")
        }
        if !realBuyer.isEmpty && !invTitle.isEmpty && realBuyer != invTitle {
            reasons.append("真实买家「\(realBuyerRaw)」≠ 发票抬头「\(invTitleRaw)」")
        }
        if !suggested.isEmpty && !pplCust.isEmpty && suggested != pplCust && suggested != invTitle {
            reasons.append("建议取消旧PPL，给「\(suggestedRaw)」新建PPL")
        }

        // Stage 2/3: MPN / quantity / deliveryDate comparison when readOK & NOT cancelled
        if record.pplLiveSnapshot.readState == .readOK && !record.pplLiveSnapshot.isCancelledPPL {
            if let liveMPN = record.pplLiveSnapshot.liveMPN?.trimmingCharacters(in: .whitespacesAndNewlines),
               !liveMPN.isEmpty {
                let erpMPN = record.effectiveMPN.trimmingCharacters(in: .whitespacesAndNewlines)
                if !erpMPN.isEmpty && normalizeKey(liveMPN) != normalizeKey(erpMPN) {
                    reasons.append("PPL MPN「\(liveMPN)」≠ ERP MPN「\(erpMPN)」")
                }
            }
            if let liveQty = record.pplLiveSnapshot.liveQuantity,
               let erpQty = record.effectiveNetOutboundQty,
               liveQty != erpQty {
                reasons.append("PPL数量(\(liveQty)) ≠ ERP净出库(\(erpQty))")
            }
            // Only flag deliveryDate diff for unfulfilled PPLs; fulfilled PPLs (e.g. Z1ML-2 已履单) already completed delivery!
            if record.pplLiveSnapshot.isFulfilled == false,
               let liveDelivery = record.pplLiveSnapshot.liveDeliveryDate,
               let erpOutDate = record.effectiveOutboundDate {
                let cal = Calendar.current
                if cal.startOfDay(for: liveDelivery) != cal.startOfDay(for: erpOutDate) {
                    reasons.append("未履单PPL交付日(\(DateParsing.formatDate(liveDelivery))) ≠ ERP报出日(\(DateParsing.formatDate(erpOutDate)))")
                }
            }
        }
        if let liveModel = record.pplLiveSnapshot.liveModel?.trimmingCharacters(in: .whitespacesAndNewlines),
           !liveModel.isEmpty {
            let erpModel = (record.erpSnapshot.modelSpec ?? record.localModelSpec).trimmingCharacters(in: .whitespacesAndNewlines)
            if !erpModel.isEmpty && normalizeName(liveModel) != normalizeName(erpModel) {
                reasons.append("PPL型号「\(liveModel)」≠ ERP型号「\(erpModel)」")
            }
        }
        return reasons
    }

    private static func vatRawStatusSuffix(_ vat: ETILiveSnapshot) -> String {
        switch vat.readState {
        case .readOK:
            if let text = vat.verifyStatusText, !text.isEmpty {
                return "（VAT系统状态：\(text)）"
            }
            return ""
        case .notFoundInSource:
            return "（VAT文件未查到该全电号）"
        case .unavailable, .loginRequired:
            return ""
        }
    }

    // MARK: - Route Classification (Item 4: 套货中 detection)

    static func classifyRoute(record: SORecord) -> BusinessRoute {
        switch record.routeOverride {
        case .normalDirect:
            return .normalDirect(reason: "您已手动标为「正常一条龙」（仅本地标记）")
        case .taohuo:
            return .taohuo(reason: "您已手动标为「套货中」（仅本地标记）")
        case .auto:
            break
        }

        let pplCustRaw = (record.pplLiveSnapshot.liveCustomer?.isEmpty == false && !record.pplLiveSnapshot.isCancelledPPL)
            ? (record.pplLiveSnapshot.liveCustomer ?? "")
            : record.pplInitialCustomer
        let pplCust = normalizeName(pplCustRaw)
        let erpCust = normalizeName(record.effectiveERPReportedCustomer)
        let realBuyer = normalizeName(record.realBuyer)
        let invTitle = normalizeName(record.invoiceTitle)
        let pplTarget = normalizeName(record.pplTargetCustomer)

        if record.effectiveERPReportedCustomer.contains("子公司")
            || record.effectiveERPReportedCustomer.contains("自己")
            || record.effectiveERPReportedCustomer.contains("假出库")
            || record.pplInitialCustomer.contains("假") {
            return .taohuo(reason: "假报出给子公司，等真买家走退货重出+取消旧PPL新建")
        }
        if !invTitle.isEmpty && !erpCust.isEmpty && invTitle != erpCust {
            return .taohuo(reason: "发票抬头与ERP报出客户不一致，需ERP退货重出并取消旧PPL新建")
        }
        if !pplCust.isEmpty && !erpCust.isEmpty && pplCust != erpCust {
            return .taohuo(reason: "ERP先报出客户与建单PPL客户不一致（套货中，等真买家/退货重出）")
        }
        if !pplTarget.isEmpty && !pplCust.isEmpty && pplTarget != pplCust {
            return .taohuo(reason: "待取消旧PPL并给「\(record.pplTargetCustomer)」新建PPL")
        }
        if !pplCust.isEmpty && !realBuyer.isEmpty && pplCust != realBuyer {
            return .taohuo(reason: "建单PPL客户与真实买家不一致，按套货流程核对")
        }
        if !erpCust.isEmpty && !realBuyer.isEmpty && erpCust != realBuyer {
            return .taohuo(reason: "ERP先报客户与真实买家不一致，需ERP退货重出")
        }

        let present = [pplCust, erpCust, realBuyer, invTitle].filter { !$0.isEmpty }
        if present.count >= 2 && Set(present).count == 1 {
            return .normalDirect(reason: "ERP、PPL 与真实买家/发票抬头一致，按正常一条龙核对")
        }
        return .undetermined(reason: "客户/买家字段尚未填全，暂不猜测路线")
    }

    // MARK: - Plain-Chinese Next Action Summary (Items 1-9, 15-17)

    private static func buildNextActionText(
        record: SORecord,
        statusTier: SOStatusTier,
        gdv: GDVSnapshot,
        eti: ETICountdownState,
        pplMismatches: [String],
        invoiceQuestions: [String],
        needsERPReturnReissue: Bool,
        suggestedPPLTarget: String?,
        erpRefNote: String,
        isTripleAligned: Bool,
        isCompleted: Bool
    ) -> String {
        if record.isTemplateRow {
            return "对账表自带示例行，导入真实数据后可隐藏或删除"
        }

        if record.isFragmentDeal {
            var parts: [String] = []
            if let summary = record.incompleteSummaryText {
                parts.append("不完整单子（\(summary)）")
            }
            if let suspect = record.suspectedMatchNote, !suspect.isEmpty {
                parts.append(suspect)
            }
            if !invoiceQuestions.isEmpty {
                parts.append("问：有票无ERP/PPL，请确认怎么回事")
            }
            if record.pplLiveSnapshot.isCancelledPPL {
                parts.append("交易失败（不计入有效链）")
            }
            return parts.joined(separator: "；")
        }

        if isCompleted {
            return "已完成一条龙（ERP + PPL + GDV 对齐，且 VAT 查验成功）"
        }

        var actions: [String] = []

        // Item 5: Invoice anchor questions come FIRST!
        if !invoiceQuestions.isEmpty {
            for q in invoiceQuestions {
                if q.contains("ERP") {
                    actions.append("问：已开发票但ERP未见体现，请问怎么回事？")
                } else if q.contains("PPL") {
                    actions.append("问：已开发票但PPL未见有效记录，请问怎么回事？")
                }
            }
        }

        // Item 6: Invoice title != ERP reported customer -> ERP return + reissue
        if needsERPReturnReissue {
            actions.append("ERP先做退货（非冲掉），再重出给「\(record.invoiceTitle)」")
        }

        // Item 7 & 8: PPL cancel old + create new per invoice title
        if !pplMismatches.isEmpty {
            if let target = suggestedPPLTarget, !target.isEmpty {
                let basis = record.invoiceTitle.isEmpty ? "" : "（按发票抬头）"
                actions.append("取消旧PPL，给「\(target)」新建PPL\(basis)")
            } else if statusTier == .taohuoInProgress {
                actions.append("套货中：等真买家后，ERP退货重出 + 取消旧PPL并给真买家新建PPL")
            } else {
                actions.append("核对取消旧PPL并按发票抬头新建有效PPL")
            }
        }

        // Item 15 & 16: VAT daily countdown from earlier of ERP+30d / Invoice+30d
        switch eti {
        case .overdue(let days, let info):
            actions.append("VAT已超期\(days)天（\(info.effectiveSource.shortLabel)，请本人核查）")
        case .urgentSoon(let days, let info):
            let dStr = days == 0 ? "今天截止" : "剩\(days)天"
            actions.append("VAT快超期（\(dStr)，\(info.effectiveSource.shortLabel)，请本人上传）")
        case .activeCountdown(let days, _):
            if isTripleAligned {
                actions.append("ERP+PPL+GDV已对齐，请本人上传VAT（剩\(days)天，每日提醒）")
            } else {
                actions.append("待本人上传VAT（剩\(days)天）")
            }
        case .invoicedWithoutDate:
            actions.append("补填开票日/报出日以起算VAT 30天")
        case .uploaded:
            if record.etiLiveSnapshot.readState == .readOK {
                if record.etiLiveSnapshot.checkKind == .verifyFailed {
                    actions.append("VAT查验失败，请本人登录VAT核对")
                } else if record.etiLiveSnapshot.checkKind == .unchecked {
                    let raw = record.etiLiveSnapshot.verifyStatusText ?? "未查验"
                    actions.append("VAT系统仍为「\(raw)」，请本人核实")
                }
            }
        case .notStarted:
            break
        }

        // GDV red alert (weekly aggregate when per-SO MPN is present)
        switch gdv.matchKind {
        case .mismatchByMPN:
            let mpnPart = gdv.mpn.map { "(\($0))" } ?? ""
            actions.append("周四截止前核对当周GDV\(mpnPart)")
        case .templateError:
            actions.append("处理GDV周报M列错误")
        case .noGDVFileLoaded:
            actions.append("导入当周GDV周报并选定周次")
        case .missingStoreOrMPN, .weekGDVNotArrived, .matchedByMPN, .manualDateOnly, .notOutboundYet:
            break
        }

        if actions.isEmpty {
            if !record.isERPOutbound {
                return erpRefNote
            }
            if isTripleAligned {
                return "ERP + PPL + GDV 已对齐，待本人上传 VAT 后即完成"
            }
            return "暂无异常，待到货/报出/开票后继续核对"
        }
        return actions.joined(separator: "；")
    }
}
