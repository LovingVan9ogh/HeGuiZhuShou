import Foundation

enum ComplianceDefaults {
    /// Sole store ID in Apple Reseller Template — always defaulted, never asked from the user.
    static let defaultStoreID = "4034802"
}

/// Read-only status for any external line (ERP / GDV / PPL / ETI).
/// Strictly distinguishes "not found in loaded source" from "cannot read / file not loaded / Stage 2".
enum DataSourceReadState: Codable, Equatable, Hashable, Sendable {
    case readOK
    case notFoundInSource
    case unavailable(reason: String)
    case loginRequired(reason: String)

    var shortLabel: String {
        switch self {
        case .readOK: return "已读到"
        case .notFoundInSource: return "源数据未查到"
        case .unavailable: return "看不到"
        case .loginRequired: return "需登录/扫码"
        }
    }

    var detailText: String {
        switch self {
        case .readOK:
            return "已从只读数据源核对"
        case .notFoundInSource:
            return "已在载入的源数据中查找，但没有此记录（绝不编造）"
        case .unavailable(let reason):
            return "看不到：\(reason)"
        case .loginRequired(let reason):
            return "需用户登录 / 扫码：\(reason)"
        }
    }

    var isUnavailable: Bool {
        switch self {
        case .unavailable, .loginRequired: return true
        case .readOK, .notFoundInSource: return false
        }
    }
}

/// Optional user-selected route override (stored only locally; never written to any external system).
enum RouteOverride: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto
    case normalDirect
    case taohuo

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "按字段自动识别"
        case .normalDirect: return "正常一条龙（写真PPL）"
        case .taohuo: return "套货（假PPL→先报子公司→退货重报）"
        }
    }
}

// MARK: - ERP Assistant Read-Only Export File Models (App NEVER connects to SQL or holds passwords)

/// One read-only ERP record exported by the assistant (via verified Tailscale + muse_ro).
struct ERPFileRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var soNumber: String                     // SO号
    var vendorOrderNumber: String = ""       // 厂家订单号
    var outboundNumber: String = ""          // 出库号
    var storeID: String = ComplianceDefaults.defaultStoreID  // 默认店面 ID 4034802（用于对接 GDV A列）
    var mpn: String = ""                     // Apple 产品代码 MPN（如 MG044CH/A，用于对接 GDV B列）
    var isInbound: Bool?                     // 入没入库
    var inboundDate: Date?                   // ERP入库日
    var isOutboundReported: Bool?            // 报没报出
    var outboundDate: Date?                  // ERP报出日
    var outboundCustomer: String = ""        // ERP报出客户
    var inboundQuantity: Int? = nil          // ERP入库数量（用于核对 GDV E列累计进出库存结余）
    var outboundQuantity: Int?               // ERP出库数量
    var returnQuantity: Int?                 // ERP退货数量
    var netOutboundQuantity: Int?            // ERP净出库数（若未填则按 outbound - return 计算）
    var stockBalance: Int? = nil             // 可选：ERP直接导出的该MPN累计结余库存
    var isFakeOutbound: Bool? = nil          // 是否为假出库（报给子公司占位）；假出库绝不进 GDV
    var recordType: String? = nil            // Stage 4 B1: 出库 / 入库 / 退货
    var serialNumbers: String? = nil         // Stage 4 B1: 序列号（入库时填，多台逗号分隔）
    var note: String? = nil                  // Stage 4 B1: 备注
    var isManualEntry: Bool? = nil           // Stage 4 B1: 是否手工录入（仅本地）
    var modelSpec: String = ""               // 商品/型号说明

    var computedNetOutbound: Int? {
        if let explicit = netOutboundQuantity {
            return explicit
        }
        if let out = outboundQuantity {
            return out - (returnQuantity ?? 0)
        }
        return nil
    }

    /// True if this ERP outbound is explicitly flagged as fake/subsidiary outbound, or customer name indicates subsidiary placeholder.
    /// Stage 3 Item 12: GDV 只报真出货，假出库绝不进 GDV.
    var isDetectedFakeOutbound: Bool {
        if let explicit = isFakeOutbound { return explicit }
        let c = outboundCustomer.trimmingCharacters(in: .whitespacesAndNewlines)
        return c.contains("子公司") || c.contains("自己") || c.contains("假出库") || c.contains("假报") || c.contains("套货") || c.contains("占位")
    }
}

struct ERPDataset: Codable, Equatable, Sendable {
    var fileName: String
    var importedAt: Date
    var exportedAt: Date?
    var sourceLabel: String                  // e.g. "助理只读拉取（muse_ro）"
    var records: [ERPFileRecord]
}

/// Per-SO read-only ERP match snapshot (never overwrites user's manual table columns).
struct ERPSnapshot: Codable, Equatable, Sendable {
    var readState: DataSourceReadState = .unavailable(reason: "尚未载入助理拉取的 ERP 只读文件")
    var sourceFileName: String?
    var matchedBy: String? = nil             // Stage 4 A2: "型号+数量+日期" / "型号+日期" / "客户+日期" / "SO号"
    var vendorOrderNumber: String?
    var outboundNumber: String?
    var storeID: String?
    var mpn: String?
    var isInbound: Bool?
    var inboundDate: Date?
    var isOutboundReported: Bool?
    var outboundDate: Date?
    var outboundCustomer: String?
    var outboundQuantity: Int?
    var returnQuantity: Int?
    var netOutboundQuantity: Int?
    var modelSpec: String?
    var fetchedAt: Date?

    static let notLoaded = ERPSnapshot()
}

// MARK: - GDV Apple Reseller Template (Simple sheet) Models

/// One data row from Apple Reseller Template `Simple` sheet (Row 3+).
/// Columns: A storeID, B MPN, C soldQty, D returnQty, E stockQty, L customerType, M error.
/// No SO number, no date; week is extracted from filename.
struct GDVTemplateRow: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var rowNumber: Int
    var storeID: String          // Col A: 公司或店面 ID (e.g. 4034802)
    var mpn: String              // Col B: Apple 产品代码 MPN (e.g. MG044CH/A)
    var soldQty: Int             // Col C: 渠道售出 - 已售数量
    var returnQty: Int           // Col D: 渠道售出 - 退货数量 (optional, default 0)
    var stockQty: Int?           // Col E: 可售产品库存量
    var customerType: String     // Col L: 最终客户类型 (EN / BB / CQ / 2L / 21 ...)
    var errorMessage: String     // Col M: 错误

    var netSold: Int { soldQty - returnQty }
}

struct GDVDataset: Codable, Equatable, Sendable {
    var fileName: String
    var weekLabel: String        // GDV file's own week label
    var weekAnchorDate: Date?    // Legacy optional field
    var selectedWeekDate: Date? = nil // Legacy Stage 3 field
    var fileWeekDate: Date? = nil     // Stage 4 A1: Anchored week date of THIS GDV file (never overwritten by viewing another week)
    var sheetName: String        // "Simple"
    var importedAt: Date
    var rows: [GDVTemplateRow]

    /// Stage 4 A1: Anchored week date of this GDV file.
    /// If `fileWeekDate` was explicitly saved on import, always use it.
    /// For legacy files loaded before Stage 4 (no `fileWeekDate`), default to the previous completed GDV reporting week
    /// (e.g., on 2026-12-03 -> 2026-11-23, covering 11-23..11-26 submitted Monday 11-30).
    func anchoredFileWeekDate(fallbackReferenceDate: Date = Date(), calendar: Calendar = .current) -> Date {
        if let explicit = fileWeekDate {
            return calendar.startOfDay(for: explicit)
        }
        return DateParsing.previousGDVWeekMonday(before: fallbackReferenceDate, calendar: calendar)
    }

    func anchoredFileWeekWindow(fallbackReferenceDate: Date = Date(), calendar: Calendar = .current) -> DateParsing.GDVWeekWindow {
        DateParsing.gdvWeekWindow(containing: anchoredFileWeekDate(fallbackReferenceDate: fallbackReferenceDate, calendar: calendar), calendar: calendar)
    }
}

/// Aggregated weekly GDV vs ERP comparison bucket keyed by (Store ID + MPN).
/// Stage 3 & 4 Items 10-12 & A1: Anchored to the GDV file's own week; if viewing a week with no GDV file,
/// marks `.gdvFileNotArrived` ("本周GDV未到") — NEVER red!
struct GDVMPNBucket: Identifiable, Codable, Equatable, Sendable {
    enum Status: String, Codable, Equatable, Sendable {
        case matched               // 当周 GDV 净售 == 当周 ERP 真出库 且无 M 列错误
        case unreportedOrShort     // 当周 ERP 真出库 > GDV 净售（漏报/少报）-> 标红
        case overReportedOrDiff    // GDV 净售 != 当周 ERP 真出库（多报）-> 标红
        case templateError         // M 列存在验证错误 -> 标红
        case noERPOutbound         // 当周 ERP 真出库为 0，GDV 净售也为 0（仅库存行）
        case gdvFileNotArrived     // Stage 4 A1: 所选周尚无对应 GDV 文件 -> 标“本周GDV未到”，不标红！
    }

    enum StockStatus: String, Codable, Equatable, Sendable {
        case matched               // GDV E列可售库存 == ERP累计进出结余
        case mismatch              // GDV E列可售库存 != ERP累计进出结余 -> 标红
        case erpStockUnavailable   // ERP 导出文件未含入库数/结余库存（看不到，绝不编造）
        case gdvStockMissing       // GDV 表无该 MPN 的 E 列库存行
        case gdvFileNotArrived     // 本周 GDV 未到，暂不比对库存
    }

    var id: String { "\(storeID)|\(mpn)" }
    var storeID: String
    var mpn: String
    var gdvSoldTotal: Int
    var gdvReturnTotal: Int
    var gdvNetSold: Int           // Σ(C - D)
    var gdvStockTotal: Int?       // Σ(E) 可售产品库存量
    var gdvRowNumbers: [Int]
    var customerTypes: [String]   // Distinct non-empty Col L codes
    var errorMessages: [String]   // Distinct non-empty Col M messages
    var erpNetOutbound: Int       // Sum of THIS WEEK'S REAL ERP net outbound (Mon..Thu, fake outbounds excluded!)
    var excludedFakeOutboundQty: Int = 0 // Fake/subsidiary outbounds excluded from GDV
    var erpCumulativeStockBalance: Int? = nil // Cumulative ERP inbound - real outbound (nil if ERP file has no inbound/balance)
    var stockStatus: StockStatus = .erpStockUnavailable
    var weekRangeLabel: String = ""
    var weekMondayDate: Date? = nil
    var relatedSONumbers: [String]
    var latestERPOutboundDate: Date?
    var status: Status

    var delta: Int { gdvNetSold - erpNetOutbound }

    var stockDelta: Int? {
        guard let g = gdvStockTotal, let e = erpCumulativeStockBalance else { return nil }
        return g - e
    }

    var isSoldRedAlert: Bool {
        switch status {
        case .unreportedOrShort, .overReportedOrDiff, .templateError:
            return true
        case .matched, .noERPOutbound, .gdvFileNotArrived:
            return false
        }
    }

    var isStockRedAlert: Bool {
        stockStatus == .mismatch
    }

    var isRedAlert: Bool {
        isSoldRedAlert || isStockRedAlert
    }
}

/// Per-SO GDV reconciliation summary (anchored to GDV file's own week).
struct GDVSnapshot: Codable, Equatable, Sendable {
    enum MatchKind: String, Codable, Equatable, Sendable {
        case matchedByMPN           // 同周 + 同(店面ID+MPN) GDV净售 == ERP真出库 且无 M 列错误
        case mismatchByMPN          // 同周 + 同(店面ID+MPN) GDV净售 != ERP真出库 -> 标红
        case templateError          // 同周 GDV M列存在错误 -> 标红
        case missingStoreOrMPN      // 无按单MPN时仅按周汇总核对（见 GDV 页），不视为异常
        case weekGDVNotArrived      // Stage 4 A1: 本行所在周尚无对应 GDV 文件 -> “本周GDV未到 / 看不到”，不标红
        case manualDateOnly         // 对账表手工填了GDV报送日
        case notOutboundYet         // ERP尚未报出，暂无需报GDV
        case noGDVFileLoaded        // 尚未导入任何GDV周报
    }

    var matchKind: MatchKind = .notOutboundYet
    var weekLabel: String?
    var storeID: String?
    var mpn: String?
    var gdvSoldTotal: Int?
    var gdvReturnTotal: Int?
    var gdvNetSold: Int?
    var erpBucketNetOutbound: Int?
    var gdvStockTotal: Int?
    var customerTypes: [String] = []
    var gdvRowNumbers: [Int] = []
    var templateErrors: [String] = []
    var sourceFileName: String?
    var note: String = ""

    var isRedAlert: Bool {
        switch matchKind {
        case .mismatchByMPN, .templateError, .noGDVFileLoaded:
            return true
        case .matchedByMPN, .missingStoreOrMPN, .weekGDVNotArrived, .manualDateOnly, .notOutboundYet:
            return false
        }
    }
}

// MARK: - Stage 2: Assistant Read-Only PPL & VAT (ETI) Export File Models

/// One read-only PPL record exported by the assistant from Partner Gateway.
struct PPLFileRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var opty: String = ""                 // OPTY 编号
    var opportunityName: String? = nil    // 可选：机会名称（如“办公用品”等预测型机会）
    var customer: String = ""             // 建单客户
    var mpn: String = ""                  // Apple 产品代码 MPN
    var quantity: Int?                    // 数量
    var deliveryDate: Date?               // 产品行客户交付日期
    var isFulfilled: Bool?                // 是否已履单
    var fulfillmentStatusText: String? = nil // Stage 4 B3: 已履单 / 等待履单 / 已取消
    var stage: String = ""                // 机会阶段
    var salesOrderNumber: String? = nil   // Stage 4 B3: 销售订单编号（可空）
    var purchaseOrderNumber: String? = nil // Stage 4 B3: 采购订单编号（可空）
    var isForecast: Bool? = nil           // 可选：显式标记预测型 PPL
    var isManualEntry: Bool? = nil        // Stage 6: 是否手工录入（仅本地，绝不被归入历史隐藏）
    var unavailableReason: String?        // 非空表示权限/系统原因「看不到」，绝不编造

    /// Stage 3 Item 8: Cancelled PPL becomes 交易失败 and MUST NEVER count as a valid PPL.
    var isCancelledOrFailed: Bool {
        let s = stage.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return s.contains("交易失败") || s.contains("取消") || s.contains("作废") || s.contains("closed lost") || s.contains("cancel")
    }

    /// Stage 3 Item 18: Forecast PPL (e.g. 办公用品 or no product lines: empty MPN & qty 0) is shown in-app; cancellation is normal.
    var isForecastPPL: Bool {
        if let explicit = isForecast { return explicit }
        let name = (opportunityName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cust = customer.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMPN = mpn.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.contains("办公用品") || name.contains("预测") || cust.contains("办公用品") {
            return true
        }
        return cleanMPN.isEmpty && (quantity ?? 0) == 0 && !opty.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct PPLDataset: Codable, Equatable, Sendable {
    var fileName: String
    var importedAt: Date
    var exportedAt: Date?
    var sourceLabel: String               // e.g. "助理只读导出（Partner Gateway）"
    var records: [PPLFileRecord]
}

/// Per-SO read-only PPL snapshot matched from assistant's PPL export file.
struct PPLLiveSnapshot: Codable, Equatable, Sendable {
    var readState: DataSourceReadState = .unavailable(reason: "尚未载入助理导出的 PPL 文件（看不到）")
    var sourceFileName: String?
    var matchedBy: String?                // "OPTY" 或 "客户+MPN+数量"
    var opty: String?
    var opportunityName: String? = nil
    var liveCustomer: String?
    var liveMPN: String?
    var liveModel: String?
    var liveQuantity: Int?
    var liveDeliveryDate: Date?
    var isFulfilled: Bool?
    var stage: String?
    var isCancelled: Bool? = nil          // Stage 3 Item 8: true if stage == 交易失败/取消 (never counts as valid PPL)
    var isForecast: Bool? = nil           // Stage 3 Item 18: true if forecast PPL
    var fetchedAt: Date?

    static let stage2Pending = PPLLiveSnapshot()

    var isCancelledPPL: Bool {
        if let isCancelled { return isCancelled }
        let s = (stage ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return s.contains("交易失败") || s.contains("取消") || s.contains("作废") || s.contains("closed lost") || s.contains("cancel")
    }
}

/// Stage 3 Items 1-4: Five distinct SO status tiers.
enum SOStatusTier: String, CaseIterable, Identifiable, Codable, Sendable {
    case completed        // 完成（一条龙走完 = 对齐 + VAT 查验成功）
    case aligned          // 对齐（ERP + PPL + GDV 三个都对上，待传 VAT）
    case taohuoInProgress // 套货中（假报出去·等真买家 — 醒目独立配色）
    case urgentVAT        // 快超期（VAT 30天倒计时临近/超期）
    case pendingIssues    // 待处理（有异常 / 发票锚点待确认）

    var id: String { rawValue }

    var label: String {
        switch self {
        case .completed: return "完成"
        case .aligned: return "对齐"
        case .taohuoInProgress: return "套货中"
        case .urgentVAT: return "快超期"
        case .pendingIssues: return "待处理"
        }
    }
}

enum VATDeadlineSource: String, Codable, Equatable, Sendable {
    case erpOutbound   // ERP 报出日 + 30天（更早，以此为准）
    case invoiceDate   // 发票开票日 + 30天（更早，以此为准）
    case bothEqual     // 两者同一天

    var shortLabel: String {
        switch self {
        case .erpOutbound: return "按ERP报出+30天"
        case .invoiceDate: return "按开票日+30天"
        case .bothEqual: return "ERP/开票同日+30天"
        }
    }
}

/// Stage 3 Item 16: Dual 30-day VAT deadlines (ERP outbound + 30d & invoice date + 30d; earlier one governs).
struct VATDeadlineInfo: Equatable, Sendable {
    let erpDeadline: Date?
    let invoiceDeadline: Date?
    let effectiveDeadline: Date
    let effectiveSource: VATDeadlineSource
}

/// Honest VAT (system name: ETI / verifyee.com) verification status — never altered by app.
enum VATCheckKind: String, Codable, Equatable, Sendable {
    case verifiedSuccess     // 查验成功
    case unchecked           // 未查验
    case verifyFailed        // 查验失败
    case unavailable         // 看不到（超管权限受限等）
    case unknown             // 原始其它状态文本，如实保留
}

/// One read-only VAT (ETI) record exported by the assistant from verifyee.com.
struct VATFileRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var invoiceNumber: String             // 20 位全电发票号码
    var invoiceDateText: String? = nil    // Stage 4 B4: 开票日期（YYYY-MM-DD）
    var invoiceTitle: String? = nil       // Stage 4 B4: 发票抬头
    var totalAmount: String? = nil        // Stage 4 B4: 价税合计（可空）
    var checkStatus: String = ""          // 查验状态：查验成功 / 未查验 / 未查到 / 查验失败 / 看不到
    var checkResult: String = ""          // 查验结果
    var checkTime: String = ""            // 查验时间（原始文本如实保留）
    var uploadDateText: String? = nil     // Stage 4 B4: 上传日期（YYYY-MM-DD，可空）
    var isManualEntry: Bool? = nil        // Stage 6: 是否手工录入（仅本地）
    var unavailableReason: String?        // 超管权限看不到等说明
}

struct VATDataset: Codable, Equatable, Sendable {
    var fileName: String
    var importedAt: Date
    var exportedAt: Date?
    var sourceLabel: String               // e.g. "助理只读导出（VAT / ETI）"
    var records: [VATFileRecord]
}

/// Per-SO read-only VAT (ETI) snapshot matched by 20-digit 全电发票号码.
struct ETILiveSnapshot: Codable, Equatable, Sendable {
    var readState: DataSourceReadState = .unavailable(reason: "尚未载入助理导出的 VAT(ETI) 文件（看不到）")
    var sourceFileName: String?
    var invoiceNumber: String?
    var checkKind: VATCheckKind = .unavailable
    var verifyStatusText: String?         // 原样查验状态：查验成功 / 未查验 / 查验失败 / 看不到
    var checkResult: String?              // 查验结果
    var checkTimeText: String?            // 查验时间
    var isVerifiedSuccess: Bool?
    var fetchedAt: Date?

    static let stage2Pending = ETILiveSnapshot()
}

// MARK: - Stage 6: Deal-Centric Metadata (Incomplete Chains & Fragment Sources)

enum DealSourceKind: String, Codable, Equatable, Hashable, Sendable {
    case soRow = "SO行"
    case ppl = "PPL"
    case erp = "ERP"
    case vat = "发票/VAT"
    case gdv = "GDV"
}

enum DealMissingLink: String, Codable, Equatable, Hashable, Sendable {
    case soRow = "缺 SO 行"
    case ppl = "缺 PPL"
    case erp = "缺 ERP"
    case invoice = "缺发票"
    case gdv = "缺 GDV"
    case vat = "缺 VAT"
}

/// Stage 6: Autocomplete suggestion categories across all 6 manual entry forms.
enum SuggestionCategory: String, CaseIterable, Sendable {
    case company
    case opty
    case soNumber
    case orderNumber
    case mpn
    case invoiceNumber
}

/// Pure local frequency-ranked autocomplete index built from all in-app datasets (NO network, NO external DB).
struct AutocompleteIndex: Equatable, Sendable {
    let companies: [String]
    let optys: [String]
    let soNumbers: [String]
    let orderNumbers: [String]
    let mpns: [String]
    let invoiceNumbers: [String]

    static let empty = AutocompleteIndex(companies: [], optys: [], soNumbers: [], orderNumbers: [], mpns: [], invoiceNumbers: [])

    func suggestions(for category: SuggestionCategory, query: String, limit: Int = 8) -> [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let pool: [String]
        switch category {
        case .company: pool = companies
        case .opty: pool = optys
        case .soNumber: pool = soNumbers
        case .orderNumber: pool = orderNumbers
        case .mpn: pool = mpns
        case .invoiceNumber: pool = invoiceNumbers
        }
        let matches = pool.filter { $0.localizedCaseInsensitiveContains(q) }
        if matches.count == 1 && matches[0].caseInsensitiveCompare(q) == .orderedSame {
            return []
        }
        return Array(matches.prefix(limit))
    }
}

// MARK: - Core Deal / SO Record (Supports Both Complete SO Rows & Stage 6 Incomplete Fragment Deals)

struct SORecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()

    // 19 columns aligned with `SO对账表` in taohuo-duizhang.xlsx (Stage 4 B5/B6):
    var soNumber: String                     // A: SO号（出仓单号 SO...，没有可空）
    var orderNumber: String? = nil           // B: 订单编号（LL...）
    var orderDate: Date?                     // C: 下单日
    var productDetails: String? = nil        // D: 商品明细（型号×数量）
    var pplOpty: String = ""                 // E: PPL OPTY
    var pplInitialCustomer: String = ""      // D: PPL客户(建单时)
    var erpInboundDate: Date?                // E: 到货/ERP入库日
    var erpOutboundDate: Date?               // F: ERP报出日
    var erpReportedCustomer: String = ""     // G: ERP报出客户(先报子公司)
    var realBuyer: String = ""               // H: 真实买家
    var gdvReportedDate: Date?               // I: GDV报送日
    var invoiceDate: Date?                   // J: 发票开票日
    var invoiceNumber: String = ""           // K: 发票号
    var invoiceTitle: String = ""            // L: 发票抬头
    var etiUploadDate: Date?                 // M: ETI上传日
    // N: 30天截止日 (auto-calculated)
    // O: 剩几天 (auto-calculated)
    var pplTargetCustomer: String = ""       // P: PPL要改成
    var manualStatusNote: String = ""        // Q: 状态 / 备注

    // Optional local/ERP-enriched fields for GDV (StoreID + MPN) matching and raw detail view
    var localStoreID: String = ComplianceDefaults.defaultStoreID
    var localMPN: String = ""
    var localNetOutboundQty: Int?
    var localVendorOrderNumber: String = ""
    var localOutboundNumber: String = ""
    var localModelSpec: String = ""

    // Metadata
    var routeOverride: RouteOverride = .auto
    var isTemplateRow: Bool = false          // e.g. 示例-SO from taohuo-duizhang.xlsx
    var isDemoRow: Bool = false              // Opt-in UI walkthrough row ONLY (never loaded by default)
    var sourceFileName: String?
    var updatedAt: Date = Date()

    // Stage 6: Deal-centric synthesis metadata (nil/false for standard persisted SO rows)
    var isIncompleteDeal: Bool? = nil
    var dealSources: [DealSourceKind]? = nil
    var missingLinks: [DealMissingLink]? = nil
    var suspectedMatchNote: String? = nil
    var sourcePPLRecordIDs: [UUID]? = nil
    var sourceERPRecordIDs: [UUID]? = nil
    var sourceVATRecordIDs: [UUID]? = nil

    var isFragmentDeal: Bool { isIncompleteDeal == true }

    /// Concise human-readable incomplete chain description, e.g. "仅有 PPL，缺 SO 行、缺 ERP、缺发票".
    var incompleteSummaryText: String? {
        guard isFragmentDeal else { return nil }
        let sources = dealSources ?? []
        let missing = missingLinks ?? []
        let srcText: String
        if sources.count == 1, let only = sources.first {
            srcText = "仅有 \(only.rawValue)"
        } else if !sources.isEmpty {
            srcText = "已有 \(sources.map(\.rawValue).joined(separator: " + "))"
        } else {
            srcText = "不完整单子"
        }
        if missing.isEmpty { return srcText }
        return "\(srcText)，\(missing.map(\.rawValue).joined(separator: "、"))"
    }

    // Four-line read-only snapshots
    var erpSnapshot: ERPSnapshot = .notLoaded
    var gdvSnapshot: GDVSnapshot = GDVSnapshot()
    var pplLiveSnapshot: PPLLiveSnapshot = .stage2Pending
    var etiLiveSnapshot: ETILiveSnapshot = .stage2Pending

    // MARK: - Effective read helpers (prefer ERP file when readOK; never fabricate)

    private var isExactSOERPMatch: Bool {
        erpSnapshot.matchedBy == nil || erpSnapshot.matchedBy == "SO号"
    }

    var effectiveInboundDate: Date? {
        if isExactSOERPMatch { return erpSnapshot.inboundDate ?? erpInboundDate }
        return erpInboundDate ?? erpSnapshot.inboundDate
    }

    var effectiveOutboundDate: Date? {
        if isExactSOERPMatch { return erpSnapshot.outboundDate ?? erpOutboundDate }
        return erpOutboundDate ?? erpSnapshot.outboundDate
    }

    var effectiveERPReportedCustomer: String {
        if isExactSOERPMatch,
           let c = erpSnapshot.outboundCustomer, !c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return c
        }
        if !erpReportedCustomer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return erpReportedCustomer
        }
        return erpSnapshot.outboundCustomer ?? ""
    }

    /// Unified PPL customer display used identically across SO table, detail inspector, and reconciliation engine (Stage 4 A2).
    var effectivePPLCustomer: String {
        if let live = pplLiveSnapshot.liveCustomer?.trimmingCharacters(in: .whitespacesAndNewlines),
           !live.isEmpty {
            return live
        }
        return pplInitialCustomer.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var effectiveVendorOrderNumber: String {
        if let v = erpSnapshot.vendorOrderNumber, !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return v
        }
        return localVendorOrderNumber
    }

    var effectiveOutboundNumber: String {
        if let v = erpSnapshot.outboundNumber, !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return v
        }
        return localOutboundNumber
    }

    var effectiveStoreID: String {
        if let v = erpSnapshot.storeID?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty {
            return v
        }
        let local = localStoreID.trimmingCharacters(in: .whitespacesAndNewlines)
        return local.isEmpty ? ComplianceDefaults.defaultStoreID : local
    }

    var effectiveMPN: String {
        if let v = erpSnapshot.mpn, !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return v
        }
        if !localMPN.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return localMPN
        }
        if let live = pplLiveSnapshot.liveMPN, !live.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return live
        }
        if let first = parsedProductItems.first?.mpn, !first.isEmpty {
            return first
        }
        return ""
    }

    /// Parses Apple MPN & quantity tokens from `productDetails` (e.g. "iPhone Duo(IPHORR-MK2P4CH/A)×15；...(MJYC4CH/A)×10").
    var parsedProductItems: [(mpn: String, qty: Int?)] {
        guard let raw = productDetails?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return []
        }
        let segments = raw.components(separatedBy: CharacterSet(charactersIn: "；;\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var results: [(String, Int?)] = []
        for seg in segments {
            var qty: Int?
            if let qMatch = seg.range(of: #"[×xX\*]\s*(\d+)"#, options: .regularExpression) {
                let digits = seg[qMatch].filter(\.isNumber)
                qty = Int(digits)
            }
            // Extract Apple MPN inside parentheses or token like MK2P4CH/A or Z1UC-9
            var mpn = ""
            if let paren = seg.range(of: #"\(([^)]+)\)"#, options: .regularExpression) {
                var inner = String(seg[paren]).trimmingCharacters(in: CharacterSet(charactersIn: "() "))
                if let dashIdx = inner.firstIndex(of: "-"), inner.prefix(upTo: dashIdx).hasSuffix("RR") {
                    inner = String(inner[inner.index(after: dashIdx)...])
                }
                mpn = inner
            } else if let mpnMatch = seg.range(of: #"[A-Z0-9]{4,10}CH/[A-Z]"#, options: .regularExpression) {
                mpn = String(seg[mpnMatch])
            } else if let ctoMatch = seg.range(of: #"Z[0-9A-Z]{3}(?:-\d+)?"#, options: .regularExpression) {
                mpn = String(seg[ctoMatch])
            }
            if !mpn.isEmpty {
                results.append((mpn, qty))
            }
        }
        return results
    }

    var effectiveNetOutboundQty: Int? {
        if let live = erpSnapshot.netOutboundQuantity {
            return live
        }
        if let out = erpSnapshot.outboundQuantity {
            return out - (erpSnapshot.returnQuantity ?? 0)
        }
        if let local = localNetOutboundQty {
            return local
        }
        if let pplQty = pplLiveSnapshot.liveQuantity, pplQty > 0 {
            return pplQty
        }
        let parsedQtys = parsedProductItems.compactMap(\.qty)
        if !parsedQtys.isEmpty {
            return parsedQtys.reduce(0, +)
        }
        return nil
    }

    var displayIdentifier: String {
        let so = soNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        if !so.isEmpty { return so }
        let ord = (orderNumber ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !ord.isEmpty { return ord }
        let opty = pplOpty.trimmingCharacters(in: .whitespacesAndNewlines)
        if !opty.isEmpty { return opty }
        let outNo = effectiveOutboundNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        if !outNo.isEmpty { return outNo }
        let inv = invoiceNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        if !inv.isEmpty { return "票 \(inv.suffix(8))" }
        let mpn = effectiveMPN.trimmingCharacters(in: .whitespacesAndNewlines)
        if !mpn.isEmpty { return "单子 · \(mpn)" }
        return "（待补单号）"
    }

    var isERPOutbound: Bool {
        if effectiveOutboundDate != nil { return true }
        if !effectiveOutboundNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if let live = erpSnapshot.isOutboundReported, live == true { return true }
        if !effectiveERPReportedCustomer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && effectiveInboundDate != nil && erpOutboundDate != nil { return true }
        if let localQty = localNetOutboundQty, localQty > 0 { return true }
        return false
    }

    var isERPInbound: Bool {
        if let live = erpSnapshot.isInbound { return live }
        return effectiveInboundDate != nil || isERPOutbound
    }
}
