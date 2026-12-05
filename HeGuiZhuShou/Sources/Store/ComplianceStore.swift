import Foundation
import Observation

struct PersistedComplianceState: Codable {
    var records: [SORecord] = []
    var erpDataset: ERPDataset?
    var gdvDataset: GDVDataset?
    var gdvHistoryDatasets: [GDVDataset]? = nil
    var pplDataset: PPLDataset?
    var vatDataset: VATDataset?
    var lastRefreshedAt: Date?
    var deliveredReminderKeys: [String] = []
    var erpBookmarkData: Data?
    var gdvBookmarkData: Data?
    var pplBookmarkData: Data?
    var vatBookmarkData: Data?
    var soFileBookmarkData: Data?
    var lastSOFileName: String?
}

@MainActor
@Observable
final class ComplianceStore {
    private(set) var records: [SORecord] = []
    private(set) var erpDataset: ERPDataset?
    private(set) var gdvDataset: GDVDataset?
    private(set) var gdvHistoryDatasets: [GDVDataset] = []
    private(set) var pplDataset: PPLDataset?
    private(set) var vatDataset: VATDataset?
    private(set) var lastRefreshedAt: Date?
    private(set) var deliveredReminderKeys: Set<String> = []

    // Derived reconciliation state (recomputed on open, manual refresh, and local edits — NO silent background sync)
    private(set) var incompleteDeals: [SORecord] = []
    private(set) var claimedERPRecordIDs: Set<UUID> = []
    private(set) var autocompleteIndex: AutocompleteIndex = .empty
    private(set) var assessmentsByID: [UUID: SOReconciliationAssessment] = [:]
    private(set) var gdvBuckets: [GDVMPNBucket] = []
    private(set) var pplOverview: PPLOverviewResult = .empty
    private(set) var activeReminders: [ReminderEvent] = []
    private(set) var lastNotificationNote: String = ""
    private(set) var lastBannerError: String?
    private(set) var lastStatusMessage: String?

    // Stage 4 A2: Honest per-line reload failure warnings (never wipe existing data on reload failure!)
    private(set) var erpReloadWarning: String?
    private(set) var gdvReloadWarning: String?
    private(set) var pplReloadWarning: String?
    private(set) var vatReloadWarning: String?

    // UI State
    var selectedFilter: SOFilterTab = .all
    var viewMode: MainViewMode = .soTable
    var searchText: String = ""
    var showTemplateRows: Bool = true
    var selectedRecordID: UUID?
    /// Stage 4 A1: Viewed week on GDV tab — defaults to the GDV file's own anchored week (NOT today).
    var selectedGDVWeekDate: Date = Date()

    // Stage 4 C: Display-only table sorting state (nil = default order unchanged)
    var soSortColumn: SOSortColumn? = nil
    var soSortDirection: SortDirection = .ascending
    var gdvSortColumn: GDVSortColumn? = nil
    var gdvSortDirection: SortDirection = .ascending

    // Stage 5: Shared custom date-range query (shared across SO Table & GDV View; display-only, never mutates data)
    var queryHasStartDate: Bool = false
    var queryStartDate: Date = Date()
    var queryHasEndDate: Bool = false
    var queryEndDate: Date = Date()
    var queryDateField: DateQueryField = .orderDate
    private(set) var activeDateQuery: DateRangeQuery = DateRangeQuery()
    private(set) var gdvRangeSummary: GDVRangeSummary? = nil

    // Read-only security-scoped bookmarks for 1-click manual refresh without re-picking files
    private var erpBookmarkData: Data?
    private var gdvBookmarkData: Data?
    private var pplBookmarkData: Data?
    private var vatBookmarkData: Data?
    private var soFileBookmarkData: Data?
    private(set) var lastSOFileName: String?

    private let storeURL: URL
    private let referenceDateProvider: () -> Date

    init(storeURL: URL? = nil, referenceDateProvider: @escaping () -> Date = { Date() }) {
        self.referenceDateProvider = referenceDateProvider
        if let storeURL {
            self.storeURL = storeURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            let folder = appSupport.appendingPathComponent("HeGuiZhuShou", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.storeURL = folder.appendingPathComponent("store-v1.json")
        }
        let today = Calendar.current.startOfDay(for: referenceDateProvider())
        self.selectedGDVWeekDate = today
        self.queryEndDate = today
        self.queryStartDate = Calendar.current.date(byAdding: .day, value: -30, to: today) ?? today
        loadFromDisk()
        applyAllExternalDatasets()
        recomputeAll(triggerNotifications: false)
    }

    // MARK: - Refresh (On Open & Manual Button Only — NO silent periodic sync)

    func refreshOnAppOpen() async {
        await MacNotificationService.shared.requestAuthorizationIfNeeded()
        await manualRefresh(reReadBookmarkedFiles: true)
    }

    func manualRefresh(reReadBookmarkedFiles: Bool = true) async {
        lastBannerError = nil
        var messages: [String] = []

        if reReadBookmarkedFiles {
            if let bm = erpBookmarkData {
                if let err = reloadERPFromBookmark(bm) {
                    erpReloadWarning = "重读失败，显示上次数据（\(err)）"
                    messages.append("ERP重读失败，保持上次数据")
                } else if let name = erpDataset?.fileName {
                    erpReloadWarning = nil
                    messages.append("ERP已重读(\(name))")
                }
            }
            if let bm = gdvBookmarkData {
                if let err = reloadGDVFromBookmark(bm) {
                    gdvReloadWarning = "重读失败，显示上次数据（\(err)）"
                    messages.append("GDV重读失败，保持上次数据")
                } else if let name = gdvDataset?.fileName {
                    gdvReloadWarning = nil
                    messages.append("GDV已重读(\(name))")
                }
            }
            if let bm = pplBookmarkData {
                if let err = reloadPPLFromBookmark(bm) {
                    pplReloadWarning = "重读失败，显示上次数据（\(err)）"
                    messages.append("PPL重读失败，保持上次数据")
                } else if let name = pplDataset?.fileName {
                    pplReloadWarning = nil
                    messages.append("PPL已重读(\(name))")
                }
            }
            if let bm = vatBookmarkData {
                if let err = reloadVATFromBookmark(bm) {
                    vatReloadWarning = "重读失败，显示上次数据（\(err)）"
                    messages.append("VAT重读失败，保持上次数据")
                } else if let name = vatDataset?.fileName {
                    vatReloadWarning = nil
                    messages.append("VAT已重读(\(name))")
                }
            }
        }

        applyAllExternalDatasets()
        lastRefreshedAt = referenceDateProvider()
        recomputeAll(triggerNotifications: false)

        // Deliver deduped macOS system notifications for newly active reminders
        let pending = ReminderEngine.pendingNotifications(from: activeReminders, alreadyDelivered: deliveredReminderKeys)
        if !pending.isEmpty {
            let sent = await MacNotificationService.shared.deliver(events: pending)
            if !sent.isEmpty {
                deliveredReminderKeys.formUnion(sent)
                lastNotificationNote = "已弹出 \(sent.count) 项 Mac 系统通知（只催不自动改）"
            }
        }

        saveToDisk()
        if !messages.isEmpty {
            lastStatusMessage = messages.joined(separator: " · ")
        }
    }

    // MARK: - Read-Only File Imports (NEVER modifies source Excel/JSON files)

    /// Stage 4 B5: Read SO workbook and compute diff preview WITHOUT writing anything yet.
    func previewSOImport(from url: URL) throws -> (result: SOImportResult, preview: SOImportDiffPreview) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let result = try SOExcelImporter.importFile(at: url)
        let preview = ReconciliationEngine.previewSOImport(existing: records, result: result)
        return (result, preview)
    }

    /// Stage 4 B5: Commit confirmed SO diff preview (only after user explicitly clicks Confirm).
    func commitSOImport(from url: URL?, result: SOImportResult, preview: SOImportDiffPreview) {
        if let url {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            soFileBookmarkData = try? url.bookmarkData(
                options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        }
        lastSOFileName = result.fileName

        var existingBySO: [String: Int] = [:]
        var existingByOrder: [String: Int] = [:]
        for (idx, r) in records.enumerated() {
            let soK = ReconciliationEngine.normalizeKey(r.soNumber)
            if !soK.isEmpty { existingBySO[soK] = idx }
            let ordK = ReconciliationEngine.normalizeKey(r.orderNumber ?? "")
            if !ordK.isEmpty { existingByOrder[ordK] = idx }
        }

        var added = 0
        var updated = 0
        for row in preview.rows where row.kind == .added || row.kind == .modified {
            let incoming = row.incoming
            let soK = ReconciliationEngine.normalizeKey(incoming.soNumber)
            let ordK = ReconciliationEngine.normalizeKey(incoming.orderNumber ?? "")
            let existingIdx = (!soK.isEmpty ? existingBySO[soK] : nil) ?? (!ordK.isEmpty ? existingByOrder[ordK] : nil)

            if let idx = existingIdx {
                var merged = incoming
                merged.id = records[idx].id
                merged.routeOverride = records[idx].routeOverride
                if (merged.orderNumber ?? "").isEmpty { merged.orderNumber = records[idx].orderNumber }
                if (merged.productDetails ?? "").isEmpty { merged.productDetails = records[idx].productDetails }
                if merged.localStoreID.isEmpty {
                    let prev = records[idx].localStoreID
                    merged.localStoreID = prev.isEmpty ? ComplianceDefaults.defaultStoreID : prev
                }
                if merged.localMPN.isEmpty { merged.localMPN = records[idx].localMPN }
                if merged.localNetOutboundQty == nil { merged.localNetOutboundQty = records[idx].localNetOutboundQty }
                records[idx] = merged
                updated += 1
            } else {
                records.append(incoming)
                let newIdx = records.count - 1
                if !soK.isEmpty { existingBySO[soK] = newIdx }
                if !ordK.isEmpty { existingByOrder[ordK] = newIdx }
                added += 1
            }
        }

        applyAllExternalDatasets()
        lastRefreshedAt = referenceDateProvider()
        recomputeAll(triggerNotifications: true)
        saveToDisk()
        lastBannerError = nil
        lastStatusMessage = "已确认导入对账表「\(result.fileName)」（新增 \(added) 条，更新 \(updated) 条，跳过未变 \(preview.unchangedCount) 条，绝未改动原表）"
    }

    func importSOTable(from url: URL) {
        do {
            let (result, preview) = try previewSOImport(from: url)
            commitSOImport(from: url, result: result, preview: preview)
        } catch {
            lastBannerError = error.localizedDescription
        }
    }

    func importERPFile(from url: URL, addMissingSOsToTable: Bool = true) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        do {
            let dataset = try ERPFileImporter.importFile(at: url)
            erpDataset = dataset
            erpReloadWarning = nil
            erpBookmarkData = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                                    includingResourceValuesForKeys: nil,
                                                    relativeTo: nil)

            var autoAdded = 0
            if addMissingSOsToTable {
                var existingKeys = Set(records.map { ReconciliationEngine.normalizeKey($0.soNumber) })
                for item in dataset.records {
                    let key = ReconciliationEngine.normalizeKey(item.soNumber)
                    guard !key.isEmpty, !existingKeys.contains(key) else { continue }
                    let newSO = SORecord(
                        soNumber: item.soNumber,
                        erpInboundDate: item.inboundDate,
                        erpOutboundDate: item.outboundDate,
                        erpReportedCustomer: item.outboundCustomer,
                        localStoreID: item.storeID.isEmpty ? ComplianceDefaults.defaultStoreID : item.storeID,
                        localMPN: item.mpn,
                        localNetOutboundQty: item.computedNetOutbound,
                        localVendorOrderNumber: item.vendorOrderNumber,
                        localOutboundNumber: item.outboundNumber,
                        localModelSpec: item.modelSpec,
                        sourceFileName: dataset.fileName
                    )
                    records.append(newSO)
                    existingKeys.insert(key)
                    autoAdded += 1
                }
            }

            applyAllExternalDatasets()
            lastRefreshedAt = referenceDateProvider()
            recomputeAll(triggerNotifications: true)
            saveToDisk()
            lastBannerError = nil
            let extra = autoAdded > 0 ? "，自动补入 \(autoAdded) 条新SO" : ""
            lastStatusMessage = "已只读载入助理 ERP 文件「\(dataset.fileName)」（共 \(dataset.records.count) 条ERP记录\(extra)）"
        } catch {
            lastBannerError = error.localizedDescription
        }
    }

    func importGDVFile(from url: URL, selectedWeekDate: Date? = nil) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        do {
            let chosenDate = Calendar.current.startOfDay(for: selectedWeekDate ?? selectedGDVWeekDate)
            let dataset = try GDVTemplateImporter.importFile(at: url, selectedWeekDate: chosenDate)
            self.selectedGDVWeekDate = chosenDate
            gdvDataset = dataset
            upsertGDVHistory(dataset)
            gdvReloadWarning = nil
            gdvBookmarkData = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                                    includingResourceValuesForKeys: nil,
                                                    relativeTo: nil)

            lastRefreshedAt = referenceDateProvider()
            recomputeAll(triggerNotifications: true)
            saveToDisk()
            lastBannerError = nil
            let redCount = gdvBuckets.filter(\.isRedAlert).count
            let window = DateParsing.gdvWeekWindow(containing: chosenDate)
            lastStatusMessage = "已只读载入 GDV 周报「\(dataset.fileName)」（锚定周 \(window.shortLabel)，\(dataset.rows.count) 行 Simple 数据，\(redCount) 组对不上）"
        } catch {
            lastBannerError = error.localizedDescription
        }
    }

    /// Stage 4 A1: Switch the VIEWED week on the GDV tab WITHOUT mutating the GDV file's own anchored week!
    func updateGDVWeekDate(_ date: Date) {
        let chosen = Calendar.current.startOfDay(for: date)
        selectedGDVWeekDate = chosen
        let window = DateParsing.gdvWeekWindow(containing: chosen)
        recomputeAll(triggerNotifications: false)
        let redCount = gdvBuckets.filter(\.isRedAlert).count
        if isViewingGDVFileWeek {
            lastStatusMessage = "GDV 已切回文件所属周 \(window.label)（当前 \(redCount) 组对不上）"
        } else {
            lastStatusMessage = "正在查看 \(window.label)（本周GDV未到，不标红；已载入周报属于 \(gdvFileWeekWindow?.shortLabel ?? "无")）"
        }
    }

    func resetGDVWeekToFileWeek() {
        guard let gdv = gdvDataset else { return }
        updateGDVWeekDate(gdv.anchoredFileWeekDate(fallbackReferenceDate: referenceDateProvider()))
    }

    func importPPLFile(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        do {
            let dataset = try PPLFileImporter.importFile(at: url)
            pplDataset = dataset
            pplReloadWarning = nil
            pplBookmarkData = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                                    includingResourceValuesForKeys: nil,
                                                    relativeTo: nil)

            applyAllExternalDatasets()
            lastRefreshedAt = referenceDateProvider()
            recomputeAll(triggerNotifications: true)
            saveToDisk()
            lastBannerError = nil
            let matched = records.filter { $0.pplLiveSnapshot.readState == .readOK }.count
            let unavail = records.filter { $0.pplLiveSnapshot.readState.isUnavailable }.count
            lastStatusMessage = "已只读载入助理 PPL 文件「\(dataset.fileName)」（共 \(dataset.records.count) 条，匹配 \(matched) 条，看不到 \(unavail) 条）"
        } catch {
            lastBannerError = error.localizedDescription
        }
    }

    func importVATFile(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        do {
            let dataset = try VATFileImporter.importFile(at: url)
            vatDataset = dataset
            vatReloadWarning = nil
            vatBookmarkData = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                                    includingResourceValuesForKeys: nil,
                                                    relativeTo: nil)

            applyAllExternalDatasets()
            lastRefreshedAt = referenceDateProvider()
            recomputeAll(triggerNotifications: true)
            saveToDisk()
            lastBannerError = nil
            let matched = records.filter { $0.etiLiveSnapshot.readState == .readOK }.count
            let unavail = records.filter { $0.etiLiveSnapshot.readState.isUnavailable }.count
            lastStatusMessage = "已只读载入助理 VAT(ETI) 文件「\(dataset.fileName)」（共 \(dataset.records.count) 条，匹配 \(matched) 条，看不到 \(unavail) 条）"
        } catch {
            lastBannerError = error.localizedDescription
        }
    }

    // MARK: - Stage 4 B1–B4: Local Manual Entry (Writes ONLY to local app store, NEVER external systems)

    func manualAddERPRecord(_ record: ERPFileRecord) {
        var entry = record
        entry.isManualEntry = true
        if var existing = erpDataset {
            existing.records.insert(entry, at: 0)
            erpDataset = existing
        } else {
            erpDataset = ERPDataset(
                fileName: "本地手工录入 ERP",
                importedAt: Date(),
                exportedAt: Date(),
                sourceLabel: "本地手工录入（仅合规助手本地）",
                records: [entry]
            )
        }
        applyAllExternalDatasets()
        lastRefreshedAt = referenceDateProvider()
        recomputeAll(triggerNotifications: false)
        saveToDisk()
        lastStatusMessage = "已本地录入 1 条 ERP \(entry.recordType ?? "出库")（\(entry.mpn) · \(entry.outboundCustomer)，仅存本地）"
    }

    func deleteERPRecord(id: UUID) {
        guard var existing = erpDataset else { return }
        existing.records.removeAll { $0.id == id }
        erpDataset = existing
        applyAllExternalDatasets()
        recomputeAll(triggerNotifications: false)
        saveToDisk()
        lastStatusMessage = "已删除 1 条本地录入的 ERP 记录"
    }

    var manualERPRecords: [ERPFileRecord] {
        (erpDataset?.records ?? []).filter { $0.isManualEntry == true }
    }

    func manualAddGDVRow(_ row: GDVTemplateRow, weekDate: Date) {
        let chosen = Calendar.current.startOfDay(for: weekDate)
        let window = DateParsing.gdvWeekWindow(containing: chosen)
        if var existing = gdvDataset,
           existing.anchoredFileWeekWindow(fallbackReferenceDate: referenceDateProvider()).isSameWeek(as: window) {
            var copy = row
            copy.rowNumber = (existing.rows.map(\.rowNumber).max() ?? 2) + 1
            existing.rows.append(copy)
            gdvDataset = existing
        } else {
            var copy = row
            copy.rowNumber = 3
            gdvDataset = GDVDataset(
                fileName: "本地手工录入 GDV（\(window.shortLabel)）",
                weekLabel: window.shortLabel,
                weekAnchorDate: window.monday,
                selectedWeekDate: chosen,
                fileWeekDate: chosen,
                sheetName: "Simple",
                importedAt: Date(),
                rows: [copy]
            )
        }
        selectedGDVWeekDate = chosen
        if let gdv = gdvDataset { upsertGDVHistory(gdv) }
        gdvReloadWarning = nil
        lastRefreshedAt = referenceDateProvider()
        recomputeAll(triggerNotifications: false)
        saveToDisk()
        lastStatusMessage = "已本地录入 1 条 GDV（\(row.mpn)，归属周 \(window.shortLabel)，仅存本地）"
    }

    func manualAddPPLRecord(_ record: PPLFileRecord) {
        var entry = record
        entry.isManualEntry = true
        if var existing = pplDataset {
            existing.records.insert(entry, at: 0)
            pplDataset = existing
        } else {
            pplDataset = PPLDataset(
                fileName: "本地手工录入 PPL",
                importedAt: Date(),
                exportedAt: Date(),
                sourceLabel: "本地手工录入（仅合规助手本地）",
                records: [entry]
            )
        }
        applyAllExternalDatasets()
        lastRefreshedAt = referenceDateProvider()
        recomputeAll(triggerNotifications: false)
        saveToDisk()
        lastStatusMessage = "已本地录入 1 条 PPL（\(entry.opty) · \(entry.customer)，仅存本地）"
    }

    func deletePPLRecord(id: UUID) {
        guard var existing = pplDataset else { return }
        existing.records.removeAll { $0.id == id }
        pplDataset = existing
        applyAllExternalDatasets()
        recomputeAll(triggerNotifications: false)
        saveToDisk()
        lastStatusMessage = "已删除 1 条本地录入的 PPL 记录"
    }

    var manualPPLRecords: [PPLFileRecord] {
        (pplDataset?.records ?? []).filter { $0.isManualEntry == true }
    }

    func manualAddVATRecord(_ record: VATFileRecord) {
        var entry = record
        entry.isManualEntry = true
        let normInv = ReconciliationEngine.normalizeKey(entry.invoiceNumber)
        if var existing = vatDataset {
            if let idx = existing.records.firstIndex(where: { ReconciliationEngine.normalizeKey($0.invoiceNumber) == normInv }) {
                existing.records[idx] = entry
            } else {
                existing.records.insert(entry, at: 0)
            }
            vatDataset = existing
        } else {
            vatDataset = VATDataset(
                fileName: "本地手工录入 VAT",
                importedAt: Date(),
                exportedAt: Date(),
                sourceLabel: "本地手工录入（仅合规助手本地）",
                records: [entry]
            )
        }
        applyAllExternalDatasets()
        lastRefreshedAt = referenceDateProvider()
        recomputeAll(triggerNotifications: false)
        saveToDisk()
        lastStatusMessage = "已本地录入 1 条 VAT 查验记录（\(entry.invoiceNumber) · \(entry.checkStatus)，仅存本地）"
    }

    func deleteVATRecord(id: UUID) {
        guard var existing = vatDataset else { return }
        existing.records.removeAll { $0.id == id }
        vatDataset = existing
        applyAllExternalDatasets()
        recomputeAll(triggerNotifications: false)
        saveToDisk()
        lastStatusMessage = "已删除 1 条本地录入的 VAT 记录"
    }

    // MARK: - Stage 4 C: Display-Only Column Sorting Controls

    func toggleSOSort(_ column: SOSortColumn) {
        if soSortColumn == column {
            soSortDirection.toggle()
        } else {
            soSortColumn = column
            soSortDirection = .ascending
        }
    }

    func resetSOSort() {
        soSortColumn = nil
        soSortDirection = .ascending
    }

    func toggleGDVSort(_ column: GDVSortColumn) {
        if gdvSortColumn == column {
            gdvSortDirection.toggle()
        } else {
            gdvSortColumn = column
            gdvSortDirection = .ascending
        }
    }

    func resetGDVSort() {
        gdvSortColumn = nil
        gdvSortDirection = .ascending
    }

    // MARK: - Stage 5: Shared Custom Date Range Query Controls (Display-Only)

    var allGDVDatasets: [GDVDataset] {
        var list = gdvHistoryDatasets
        if let current = gdvDataset {
            let curWin = current.anchoredFileWeekWindow(fallbackReferenceDate: referenceDateProvider())
            if let idx = list.firstIndex(where: {
                $0.anchoredFileWeekWindow(fallbackReferenceDate: referenceDateProvider()).isSameWeek(as: curWin)
            }) {
                list[idx] = current
            } else {
                list.append(current)
            }
        }
        return list
    }

    private func upsertGDVHistory(_ dataset: GDVDataset) {
        let win = dataset.anchoredFileWeekWindow(fallbackReferenceDate: referenceDateProvider())
        if let idx = gdvHistoryDatasets.firstIndex(where: {
            $0.anchoredFileWeekWindow(fallbackReferenceDate: referenceDateProvider()).isSameWeek(as: win)
        }) {
            gdvHistoryDatasets[idx] = dataset
        } else {
            gdvHistoryDatasets.append(dataset)
        }
    }

    func applyDateRangeQuery() {
        let start = queryHasStartDate ? Calendar.current.startOfDay(for: queryStartDate) : nil
        let end = queryHasEndDate ? Calendar.current.startOfDay(for: queryEndDate) : nil
        activeDateQuery = DateRangeQuery(startDate: start, endDate: end, field: queryDateField)
        recomputeAll(triggerNotifications: false)
        if activeDateQuery.isActive {
            lastStatusMessage = "已按自定义日期查询：\(activeDateQuery.fullDisplayBadge)（命中 \(dateFilteredBaseRecords.count) / \(visibleBaseRecords.count) 条 SO）"
        } else {
            lastStatusMessage = "起止日期均为空，显示全量 \(visibleBaseRecords.count) 条 SO"
        }
    }

    func applyDateRangeQuery(start: Date?, end: Date?, field: DateQueryField) {
        queryDateField = field
        if let s = start {
            queryHasStartDate = true
            queryStartDate = Calendar.current.startOfDay(for: s)
        } else {
            queryHasStartDate = false
        }
        if let e = end {
            queryHasEndDate = true
            queryEndDate = Calendar.current.startOfDay(for: e)
        } else {
            queryHasEndDate = false
        }
        applyDateRangeQuery()
    }

    func clearDateRangeQuery() {
        queryHasStartDate = false
        queryHasEndDate = false
        queryDateField = .orderDate
        activeDateQuery = DateRangeQuery()
        soSortColumn = nil
        soSortDirection = .ascending
        gdvSortColumn = nil
        gdvSortDirection = .ascending
        if let gdv = gdvDataset {
            selectedGDVWeekDate = gdv.anchoredFileWeekDate(fallbackReferenceDate: referenceDateProvider())
        }
        recomputeAll(triggerNotifications: false)
        lastStatusMessage = "已清除日期筛选，恢复全量 \(visibleBaseRecords.count) 条 SO 与默认顺序"
    }

    // MARK: - Local CRUD (Only modifies local app store, NEVER external files)

    func upsertRecord(_ record: SORecord) {
        var copy = record
        copy.updatedAt = Date()
        if let idx = records.firstIndex(where: { $0.id == copy.id }) {
            records[idx] = copy
        } else {
            records.insert(copy, at: 0)
        }
        applyAllExternalDatasets()
        selectedRecordID = copy.id
        recomputeAll(triggerNotifications: true)
        saveToDisk()
    }

    func deleteRecord(id: UUID) {
        if let inc = incompleteDeals.first(where: { $0.id == id }) {
            // Only delete manual fragment records (never silently delete imported source rows!)
            let pplIDs = Set(inc.sourcePPLRecordIDs ?? [])
            let erpIDs = Set(inc.sourceERPRecordIDs ?? [])
            let vatIDs = Set(inc.sourceVATRecordIDs ?? [])
            if var ppl = pplDataset {
                ppl.records.removeAll { pplIDs.contains($0.id) && $0.isManualEntry == true }
                pplDataset = ppl
            }
            if var erp = erpDataset {
                erp.records.removeAll { erpIDs.contains($0.id) && $0.isManualEntry == true }
                erpDataset = erp
            }
            if var vat = vatDataset {
                vat.records.removeAll { vatIDs.contains($0.id) && $0.isManualEntry == true }
                vatDataset = vat
            }
            if selectedRecordID == id { selectedRecordID = nil }
            applyAllExternalDatasets()
            recomputeAll(triggerNotifications: false)
            saveToDisk()
            return
        }
        records.removeAll { $0.id == id }
        if selectedRecordID == id {
            selectedRecordID = nil
        }
        recomputeAll(triggerNotifications: false)
        saveToDisk()
    }

    func resetReminderDedupHistory() {
        deliveredReminderKeys.removeAll()
        lastNotificationNote = "已重置提醒去重记录，下次刷新将重新提醒"
        saveToDisk()
    }

    // MARK: - Opt-in Walkthrough Demo Rows (Clearly Marked [演示], Zero Fake Rows By Default)

    var hasDemoRows: Bool {
        records.contains(where: \.isDemoRow)
    }

    func loadWalkthroughDemoRows() {
        clearWalkthroughDemoRows()
        let cal = Calendar.current
        let today = cal.startOfDay(for: referenceDateProvider())
        func daysAgo(_ d: Int) -> Date { cal.date(byAdding: .day, value: -d, to: today) ?? today }

        let demoRecords: [SORecord] = [
            // 1. ETI Overdue (invoiced 32 days ago -> overdue 2 days) + PPL mismatch
            SORecord(
                soNumber: "演示-SO-01",
                orderDate: daysAgo(33),
                pplOpty: "OPTY-DEMO-01",
                pplInitialCustomer: "星辰科技(假)",
                erpInboundDate: daysAgo(30),
                erpOutboundDate: daysAgo(29),
                erpReportedCustomer: "自己子公司A",
                realBuyer: "华南商贸",
                gdvReportedDate: daysAgo(28),
                invoiceDate: daysAgo(32),
                invoiceNumber: "263100000001",
                invoiceTitle: "华南商贸",
                etiUploadDate: nil,
                pplTargetCustomer: "华南商贸",
                manualStatusNote: "演示：ETI超期 + 套货改PPL",
                localStoreID: "4034802",
                localMPN: "MG0A4CH/A",
                localNetOutboundQty: 8,
                localVendorOrderNumber: "VND-DEMO-001",
                localOutboundNumber: "CK-DEMO-001",
                isDemoRow: true
            ),
            // 2. ETI 3 days left (invoiced 27 days ago) + GDV unreported (MG044CH/A) + PPL mismatch
            SORecord(
                soNumber: "演示-SO-02",
                orderDate: daysAgo(28),
                pplOpty: "OPTY-DEMO-02",
                pplInitialCustomer: "明远电子(假)",
                erpInboundDate: daysAgo(4),
                erpOutboundDate: daysAgo(2),
                erpReportedCustomer: "自己子公司A",
                realBuyer: "张三商贸",
                gdvReportedDate: nil,
                invoiceDate: daysAgo(27),
                invoiceNumber: "263100000002",
                invoiceTitle: "王二麻子",
                etiUploadDate: nil,
                pplTargetCustomer: "张三商贸",
                manualStatusNote: "演示：ETI剩3天二次催 + GDV周四未报",
                localStoreID: "4034802",
                localMPN: "MG044CH/A",
                localNetOutboundQty: 12,
                localVendorOrderNumber: "VND-DEMO-002",
                localOutboundNumber: "CK-DEMO-002",
                isDemoRow: true
            ),
            // 3. ETI 7 days left (invoiced 23 days ago) + GDV unreported (MG034CH/A)
            SORecord(
                soNumber: "演示-SO-03",
                orderDate: daysAgo(24),
                pplOpty: "OPTY-DEMO-03",
                pplInitialCustomer: "宏达信息(假)",
                erpInboundDate: daysAgo(3),
                erpOutboundDate: daysAgo(1),
                erpReportedCustomer: "自己子公司B",
                realBuyer: "李四科技",
                gdvReportedDate: nil,
                invoiceDate: daysAgo(23),
                invoiceNumber: "263100000003",
                invoiceTitle: "李四科技",
                etiUploadDate: nil,
                pplTargetCustomer: "李四科技",
                manualStatusNote: "演示：ETI剩7天首次提醒 + GDV周四未报",
                localStoreID: "4034802",
                localMPN: "MG034CH/A",
                localNetOutboundQty: 5,
                localVendorOrderNumber: "VND-DEMO-003",
                localOutboundNumber: "CK-DEMO-003",
                isDemoRow: true
            ),
            // 4. Normal direct, aligned
            SORecord(
                soNumber: "演示-SO-04",
                orderDate: daysAgo(20),
                pplOpty: "OPTY-DEMO-04",
                pplInitialCustomer: "顺安医疗",
                erpInboundDate: daysAgo(19),
                erpOutboundDate: daysAgo(18),
                erpReportedCustomer: "顺安医疗",
                realBuyer: "顺安医疗",
                gdvReportedDate: daysAgo(17),
                invoiceDate: daysAgo(16),
                invoiceNumber: "263100000004",
                invoiceTitle: "顺安医疗",
                etiUploadDate: daysAgo(15),
                pplTargetCustomer: "",
                manualStatusNote: "演示：正常一条龙已对齐",
                localStoreID: "4034802",
                localMPN: "MHQK4CH/A",
                localNetOutboundQty: 6,
                localVendorOrderNumber: "VND-DEMO-004",
                localOutboundNumber: "CK-DEMO-004",
                isDemoRow: true
            )
        ]

        records.append(contentsOf: demoRecords)
        applyAllExternalDatasets()
        lastRefreshedAt = referenceDateProvider()
        recomputeAll(triggerNotifications: true)
        saveToDisk()
        lastStatusMessage = "已加载 4 条界面演练行（标记为「演示」，非真实业务数据，随时可一键清空）"
    }

    func clearWalkthroughDemoRows() {
        records.removeAll { $0.isDemoRow }
        if let sel = selectedRecordID, !records.contains(where: { $0.id == sel }) {
            selectedRecordID = nil
        }
        recomputeAll(triggerNotifications: false)
        saveToDisk()
    }

    // MARK: - Filtered & Priority-Sorted Records (Pinned Reminders Always On Top!)

    var visibleBaseRecords: [SORecord] {
        showTemplateRows ? records : records.filter { !$0.isTemplateRow }
    }

    /// Stage 6: All visible deals = persisted SO rows + synthesized incomplete fragment deals.
    var visibleAllDeals: [SORecord] {
        visibleBaseRecords + incompleteDeals
    }

    /// Stage 5 & 6: Deals matching the active custom date range (or all visible deals when inactive).
    var dateFilteredBaseRecords: [SORecord] {
        guard activeDateQuery.isActive else { return visibleAllDeals }
        return visibleAllDeals.filter { rec in
            activeDateQuery.matches(activeDateQuery.field.date(for: rec))
        }
    }

    /// Stage 5 & 6: Number of deals excluded solely because the chosen date field is empty (nil).
    var missingDateFieldCount: Int {
        guard activeDateQuery.isActive else { return 0 }
        return visibleAllDeals.filter { rec in
            activeDateQuery.field.date(for: rec) == nil
        }.count
    }

    var filteredRecords: [SORecord] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filtered = dateFilteredBaseRecords.filter { rec in
            guard let assessment = assessmentsByID[rec.id] else { return true }
            guard assessment.matches(filter: selectedFilter, isIncompleteDeal: rec.isFragmentDeal) else { return false }
            if q.isEmpty { return true }
            let haystack = [
                rec.soNumber,
                rec.orderNumber ?? "",
                rec.productDetails ?? "",
                rec.pplOpty,
                rec.effectivePPLCustomer,
                rec.pplInitialCustomer,
                rec.effectiveERPReportedCustomer,
                rec.realBuyer,
                rec.invoiceNumber,
                rec.invoiceTitle,
                rec.pplTargetCustomer,
                rec.effectiveStoreID,
                rec.effectiveMPN,
                rec.effectiveVendorOrderNumber,
                rec.effectiveOutboundNumber,
                rec.manualStatusNote,
                rec.incompleteSummaryText ?? ""
            ].joined(separator: " ").lowercased()
            return haystack.contains(q)
        }

        // Stage 4 C: When user clicks a column header, sort by that column (display-only, never mutates data).
        if let col = soSortColumn {
            let asc = (soSortDirection == .ascending)
            return filtered.sorted { lhs, rhs in
                let cmp = compareSO(lhs, rhs, by: col)
                if cmp != .orderedSame {
                    return asc ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
                return lhs.displayIdentifier < rhs.displayIdentifier
            }
        }

        // Default order preserved untouched until user clicks a header:
        return filtered.sorted { lhs, rhs in
            let a = assessmentsByID[lhs.id]
            let b = assessmentsByID[rhs.id]
            if lhs.isTemplateRow != rhs.isTemplateRow { return !lhs.isTemplateRow }
            let pinA = a?.isPinnedReminder ?? false
            let pinB = b?.isPinnedReminder ?? false
            if pinA != pinB { return pinA }
            let rankA = a?.highestUrgencyRank ?? 99
            let rankB = b?.highestUrgencyRank ?? 99
            if rankA != rankB { return rankA < rankB }
            let daysA = a?.etiCountdown.daysRemaining ?? 9999
            let daysB = b?.etiCountdown.daysRemaining ?? 9999
            if daysA != daysB { return daysA < daysB }
            return lhs.soNumber < rhs.soNumber
        }
    }

    private func compareSO(_ lhs: SORecord, _ rhs: SORecord, by col: SOSortColumn) -> ComparisonResult {
        func cmpOptDate(_ a: Date?, _ b: Date?) -> ComparisonResult {
            switch (a, b) {
            case (let da?, let db?):
                if da < db { return .orderedAscending }
                if da > db { return .orderedDescending }
                return .orderedSame
            case (nil, nil): return .orderedSame
            case (nil, _?): return .orderedDescending
            case (_?, nil): return .orderedAscending
            }
        }
        func cmpOptInt(_ a: Int?, _ b: Int?) -> ComparisonResult {
            switch (a, b) {
            case (let ia?, let ib?):
                if ia < ib { return .orderedAscending }
                if ia > ib { return .orderedDescending }
                return .orderedSame
            case (nil, nil): return .orderedSame
            case (nil, _?): return .orderedDescending
            case (_?, nil): return .orderedAscending
            }
        }
        func cmpStr(_ a: String, _ b: String) -> ComparisonResult {
            let na = a.trimmingCharacters(in: .whitespacesAndNewlines)
            let nb = b.trimmingCharacters(in: .whitespacesAndNewlines)
            if na.isEmpty && nb.isEmpty { return .orderedSame }
            if na.isEmpty { return .orderedDescending }
            if nb.isEmpty { return .orderedAscending }
            return na.localizedStandardCompare(nb)
        }

        let a = assessmentsByID[lhs.id]
        let b = assessmentsByID[rhs.id]
        switch col {
        case .orderDate:
            return cmpOptDate(lhs.orderDate, rhs.orderDate)
        case .mpn:
            return cmpStr(lhs.effectiveMPN, rhs.effectiveMPN)
        case .route:
            return cmpStr(a?.route.shortLabel ?? "", b?.route.shortLabel ?? "")
        case .statusTier:
            let ra = statusOrderRank(a?.statusTier)
            let rb = statusOrderRank(b?.statusTier)
            return ra == rb ? .orderedSame : (ra < rb ? .orderedAscending : .orderedDescending)
        case .pplCustomer:
            return cmpStr(lhs.effectivePPLCustomer, rhs.effectivePPLCustomer)
        case .erpOutbound:
            let d = cmpOptDate(lhs.effectiveOutboundDate, rhs.effectiveOutboundDate)
            return d != .orderedSame ? d : cmpStr(lhs.effectiveERPReportedCustomer, rhs.effectiveERPReportedCustomer)
        case .realBuyer:
            let ba = !lhs.realBuyer.isEmpty ? lhs.realBuyer : lhs.invoiceTitle
            let bb = !rhs.realBuyer.isEmpty ? rhs.realBuyer : rhs.invoiceTitle
            return cmpStr(ba, bb)
        case .gdvStatus:
            return cmpStr(gdvSortLabel(a?.gdvSnapshot.matchKind), gdvSortLabel(b?.gdvSnapshot.matchKind))
        case .invoiceDate:
            return cmpOptDate(lhs.invoiceDate, rhs.invoiceDate)
        case .vatDaysRemaining:
            return cmpOptInt(a?.etiCountdown.daysRemaining, b?.etiCountdown.daysRemaining)
        case .nextAction:
            return cmpStr(a?.nextActionText ?? "", b?.nextActionText ?? "")
        case .pplTarget:
            return cmpStr(a?.suggestedPPLTarget ?? "", b?.suggestedPPLTarget ?? "")
        case .invoiceNumber:
            return cmpStr(lhs.invoiceNumber, rhs.invoiceNumber)
        case .erpInboundDate:
            return cmpOptDate(lhs.effectiveInboundDate, rhs.effectiveInboundDate)
        case .note:
            return cmpStr(lhs.manualStatusNote, rhs.manualStatusNote)
        }
    }

    private func statusOrderRank(_ tier: SOStatusTier?) -> Int {
        switch tier {
        case .urgentVAT: return 0
        case .taohuoInProgress: return 1
        case .pendingIssues: return 2
        case .aligned: return 3
        case .completed: return 4
        case nil: return 5
        }
    }

    private func gdvSortLabel(_ kind: GDVSnapshot.MatchKind?) -> String {
        switch kind {
        case .mismatchByMPN: return "0-对不上"
        case .templateError: return "1-M列报错"
        case .noGDVFileLoaded: return "2-未导周报"
        case .weekGDVNotArrived: return "3-本周GDV未到"
        case .missingStoreOrMPN: return "4-按周汇总"
        case .matchedByMPN: return "5-已对齐"
        case .manualDateOnly: return "6-手工日"
        case .notOutboundYet: return "7-未出库"
        case nil: return "8-"
        }
    }

    var filteredGDVBuckets: [GDVMPNBucket] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = gdvBuckets.filter { bucket in
            if selectedFilter == .pendingIssues { return bucket.isRedAlert }
            if selectedFilter == .aligned { return bucket.status == .matched }
            return true
        }
        let searched: [GDVMPNBucket]
        if q.isEmpty {
            searched = base
        } else {
            searched = base.filter { b in
                b.storeID.lowercased().contains(q)
                    || b.mpn.lowercased().contains(q)
                    || b.relatedSONumbers.joined(separator: " ").lowercased().contains(q)
                    || b.customerTypes.joined(separator: " ").lowercased().contains(q)
            }
        }
        guard let col = gdvSortColumn else { return searched }
        let asc = (gdvSortDirection == .ascending)
        return searched.sorted { lhs, rhs in
            let cmp = compareGDV(lhs, rhs, by: col)
            if cmp != .orderedSame {
                return asc ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
            }
            return lhs.mpn.localizedStandardCompare(rhs.mpn) == .orderedAscending
        }
    }

    private func compareGDV(_ lhs: GDVMPNBucket, _ rhs: GDVMPNBucket, by col: GDVSortColumn) -> ComparisonResult {
        func cmpInt(_ a: Int, _ b: Int) -> ComparisonResult {
            a == b ? .orderedSame : (a < b ? .orderedAscending : .orderedDescending)
        }
        func cmpOptInt(_ a: Int?, _ b: Int?) -> ComparisonResult {
            switch (a, b) {
            case (let ia?, let ib?): return cmpInt(ia, ib)
            case (nil, nil): return .orderedSame
            case (nil, _?): return .orderedDescending
            case (_?, nil): return .orderedAscending
            }
        }
        func cmpOptDate(_ a: Date?, _ b: Date?) -> ComparisonResult {
            switch (a, b) {
            case (let da?, let db?):
                return da == db ? .orderedSame : (da < db ? .orderedAscending : .orderedDescending)
            case (nil, nil): return .orderedSame
            case (nil, _?): return .orderedDescending
            case (_?, nil): return .orderedAscending
            }
        }
        func cmpStr(_ a: String, _ b: String) -> ComparisonResult {
            a.localizedStandardCompare(b)
        }
        switch col {
        case .storeID: return cmpStr(lhs.storeID, rhs.storeID)
        case .mpn: return cmpStr(lhs.mpn, rhs.mpn)
        case .sold: return cmpInt(lhs.gdvSoldTotal, rhs.gdvSoldTotal)
        case .returns: return cmpInt(lhs.gdvReturnTotal, rhs.gdvReturnTotal)
        case .netSold: return cmpInt(lhs.gdvNetSold, rhs.gdvNetSold)
        case .erpRealOutbound: return cmpInt(lhs.erpNetOutbound, rhs.erpNetOutbound)
        case .soldStatus: return cmpStr(lhs.status.rawValue, rhs.status.rawValue)
        case .gdvStock: return cmpOptInt(lhs.gdvStockTotal, rhs.gdvStockTotal)
        case .erpStockBalance: return cmpOptInt(lhs.erpCumulativeStockBalance, rhs.erpCumulativeStockBalance)
        case .stockStatus: return cmpStr(lhs.stockStatus.rawValue, rhs.stockStatus.rawValue)
        case .customerType: return cmpStr(lhs.customerTypes.joined(separator: "/"), rhs.customerTypes.joined(separator: "/"))
        case .errorMessage: return cmpStr(lhs.errorMessages.joined(separator: ";"), rhs.errorMessages.joined(separator: ";"))
        case .latestDate:
            let d = cmpOptDate(lhs.latestERPOutboundDate, rhs.latestERPOutboundDate)
            return d != .orderedSame ? d : cmpOptDate(lhs.weekMondayDate, rhs.weekMondayDate)
        case .relatedSO: return cmpStr(lhs.relatedSONumbers.joined(separator: ","), rhs.relatedSONumbers.joined(separator: ","))
        }
    }

    func count(for filter: SOFilterTab) -> Int {
        dateFilteredBaseRecords.filter { rec in
            assessmentsByID[rec.id]?.matches(filter: filter, isIncompleteDeal: rec.isFragmentDeal) ?? false
        }.count
    }

    var redGDVBucketCount: Int { gdvBuckets.filter(\.isRedAlert).count }
    var overdueVATCount: Int {
        visibleBaseRecords.filter { rec in
            guard let a = assessmentsByID[rec.id], !a.isCompleted else { return false }
            if case .overdue = a.etiCountdown { return true }
            return false
        }.count
    }
    var urgentSoonVATCount: Int {
        visibleBaseRecords.filter { rec in
            guard let a = assessmentsByID[rec.id], !a.isCompleted else { return false }
            if case .urgentSoon = a.etiCountdown { return true }
            return false
        }.count
    }
    var vatDailyReminderCount: Int { activeReminders.filter { $0.kind == .vatDaily }.count }
    var gdvThursdayReminderCount: Int { activeReminders.filter { $0.kind == .gdvThursdayCutoff }.count }
    var invoiceInquiryCount: Int {
        visibleBaseRecords.filter { rec in
            !(assessmentsByID[rec.id]?.invoiceAnchorQuestions.isEmpty ?? true)
        }.count
    }
    var currentGDVWeekWindow: DateParsing.GDVWeekWindow {
        DateParsing.gdvWeekWindow(containing: selectedGDVWeekDate)
    }

    var gdvFileWeekWindow: DateParsing.GDVWeekWindow? {
        gdvDataset?.anchoredFileWeekWindow(fallbackReferenceDate: referenceDateProvider())
    }

    var isViewingGDVFileWeek: Bool {
        guard let fileWin = gdvFileWeekWindow else { return false }
        return fileWin.isSameWeek(as: currentGDVWeekWindow)
    }

    var erpMatchedSOCount: Int {
        visibleBaseRecords.filter { $0.erpSnapshot.readState == .readOK }.count
    }

    var selectedRecord: SORecord? {
        guard let id = selectedRecordID else { return nil }
        return visibleAllDeals.first { $0.id == id }
    }

    var unavailableSourceNames: [String] {
        var names: [String] = []
        if erpDataset == nil { names.append("ERP(未载入助理文件)") }
        if gdvDataset == nil { names.append("GDV(未导入周报)") }
        if pplDataset == nil { names.append("PPL(未载入助理文件)") }
        if vatDataset == nil { names.append("VAT/ETI(未载入助理文件)") }
        return names
    }

    var pplMismatchCount: Int {
        visibleBaseRecords.filter { rec in
            assessmentsByID[rec.id]?.issues.contains(where: { $0.kind == .pplMismatch }) == true
        }.count
    }

    var vatIssueCount: Int {
        visibleBaseRecords.filter { rec in
            if rec.etiLiveSnapshot.readState == .readOK {
                return rec.etiLiveSnapshot.checkKind == .unchecked || rec.etiLiveSnapshot.checkKind == .verifyFailed
            }
            return false
        }.count
    }

    // MARK: - Internal Recomputation & Persistence

    private func applyAllExternalDatasets() {
        // Stage 4 A2 + Stage 6: Run PPL first so liveMPN/liveQuantity help ERP match by (MPN + Qty + Date),
        // then run ERP (tracking claimed ERP IDs), then re-run PPL, then VAT.
        records = ReconciliationEngine.applyPPLDataset(pplDataset, to: records)
        let (erpApplied, claimedERP) = ReconciliationEngine.applyERPDatasetTracking(erpDataset, to: records)
        records = erpApplied
        claimedERPRecordIDs = claimedERP
        records = ReconciliationEngine.applyPPLDataset(pplDataset, to: records)
        records = ReconciliationEngine.applyVATDataset(vatDataset, to: records)
    }

    private func recomputeAll(triggerNotifications: Bool) {
        let now = referenceDateProvider()
        // Stage 4 A1: NEVER overwrite `gdvDataset.fileWeekDate` or `gdvDataset.weekLabel` with the browsed week!
        if var gdv = gdvDataset {
            let fileAnchor = gdv.anchoredFileWeekDate(fallbackReferenceDate: now)
            let fileWin = DateParsing.gdvWeekWindow(containing: fileAnchor)
            if gdv.fileWeekDate == nil {
                gdv.fileWeekDate = fileAnchor
            }
            gdv.weekAnchorDate = fileWin.monday
            gdv.weekLabel = fileWin.shortLabel
            gdvDataset = gdv
        }

        // Stage 6: Synthesize incomplete deals from unmatched PPL/ERP/VAT fragments & rebuild autocomplete index
        incompleteDeals = ReconciliationEngine.synthesizeIncompleteDeals(
            soRecords: records,
            erpDataset: erpDataset,
            claimedERPIds: claimedERPRecordIDs,
            pplDataset: pplDataset,
            vatDataset: vatDataset
        )
        let combinedRecords = records + incompleteDeals
        autocompleteIndex = ReconciliationEngine.buildAutocompleteIndex(
            soRecords: records,
            erpDataset: erpDataset,
            pplDataset: pplDataset,
            vatDataset: vatDataset,
            gdvDatasets: allGDVDatasets
        )

        let (assessments, defaultBuckets) = ReconciliationEngine.assessAll(
            records: combinedRecords,
            erpDataset: erpDataset,
            gdvDataset: gdvDataset,
            selectedGDVWeekDate: selectedGDVWeekDate,
            referenceDate: now
        )
        assessmentsByID = assessments
        if activeDateQuery.isActive {
            let (rangeBuckets, rangeSummary) = ReconciliationEngine.aggregateGDVBucketsForRange(
                records: combinedRecords,
                erpDataset: erpDataset,
                gdvDatasets: allGDVDatasets,
                query: activeDateQuery,
                referenceDate: now
            )
            gdvBuckets = rangeBuckets
            gdvRangeSummary = rangeSummary
        } else {
            gdvBuckets = defaultBuckets
            gdvRangeSummary = nil
        }
        pplOverview = ReconciliationEngine.classifyPPLOverview(dataset: pplDataset, records: records)
        // Keep VAT daily reminders scoped to real SO records so unmatched verified VATs don't distort daily reminders
        let soAssessments = records.compactMap { assessments[$0.id] }
        activeReminders = ReminderEngine.collectUniqueReminders(from: soAssessments)

        // Sync computed gdvSnapshot onto records for serialization/display consistency
        for idx in records.indices {
            if let snap = assessments[records[idx].id]?.gdvSnapshot {
                records[idx].gdvSnapshot = snap
            }
        }

        if triggerNotifications {
            let pending = ReminderEngine.pendingNotifications(from: activeReminders, alreadyDelivered: deliveredReminderKeys)
            if !pending.isEmpty {
                Task { @MainActor in
                    let sent = await MacNotificationService.shared.deliver(events: pending)
                    if !sent.isEmpty {
                        self.deliveredReminderKeys.formUnion(sent)
                        self.lastNotificationNote = "已弹出 \(sent.count) 项 Mac 系统通知（只催不自动改）"
                        self.saveToDisk()
                    }
                }
            }
        }
    }

    private func reloadERPFromBookmark(_ data: Data) -> String? {
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &isStale) else {
            return "文件书签失效，请重新选择"
        }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            erpDataset = try ERPFileImporter.importFile(at: url)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func reloadGDVFromBookmark(_ data: Data) -> String? {
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &isStale) else {
            return "文件书签失效，请重新选择"
        }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            // Stage 4 A1: Always preserve the GDV file's own anchored week when reloading!
            let anchoredWeek = gdvDataset?.anchoredFileWeekDate(fallbackReferenceDate: referenceDateProvider())
                ?? DateParsing.previousGDVWeekMonday(before: referenceDateProvider())
            gdvDataset = try GDVTemplateImporter.importFile(at: url, selectedWeekDate: anchoredWeek)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func reloadPPLFromBookmark(_ data: Data) -> String? {
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &isStale) else {
            return "文件书签失效，请重新选择"
        }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            pplDataset = try PPLFileImporter.importFile(at: url)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func reloadVATFromBookmark(_ data: Data) -> String? {
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &isStale) else {
            return "文件书签失效，请重新选择"
        }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            vatDataset = try VATFileImporter.importFile(at: url)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: storeURL.path),
              let data = try? Data(contentsOf: storeURL),
              let state = try? JSONDecoder().decode(PersistedComplianceState.self, from: data) else {
            return
        }
        records = state.records
        erpDataset = state.erpDataset
        gdvDataset = state.gdvDataset
        gdvHistoryDatasets = state.gdvHistoryDatasets ?? (state.gdvDataset.map { [$0] } ?? [])
        if let gdv = state.gdvDataset {
            // Stage 4 A1: Always open GDV tab defaulting to the GDV file's OWN anchored week (NOT today!)
            selectedGDVWeekDate = gdv.anchoredFileWeekDate(fallbackReferenceDate: referenceDateProvider())
        } else {
            selectedGDVWeekDate = DateParsing.previousGDVWeekMonday(before: referenceDateProvider())
        }
        pplDataset = state.pplDataset
        vatDataset = state.vatDataset
        lastRefreshedAt = state.lastRefreshedAt
        deliveredReminderKeys = Set(state.deliveredReminderKeys)
        erpBookmarkData = state.erpBookmarkData
        gdvBookmarkData = state.gdvBookmarkData
        pplBookmarkData = state.pplBookmarkData
        vatBookmarkData = state.vatBookmarkData
        soFileBookmarkData = state.soFileBookmarkData
        lastSOFileName = state.lastSOFileName
    }

    private func saveToDisk() {
        let state = PersistedComplianceState(
            records: records,
            erpDataset: erpDataset,
            gdvDataset: gdvDataset,
            gdvHistoryDatasets: gdvHistoryDatasets,
            pplDataset: pplDataset,
            vatDataset: vatDataset,
            lastRefreshedAt: lastRefreshedAt,
            deliveredReminderKeys: Array(deliveredReminderKeys).sorted(),
            erpBookmarkData: erpBookmarkData,
            gdvBookmarkData: gdvBookmarkData,
            pplBookmarkData: pplBookmarkData,
            vatBookmarkData: vatBookmarkData,
            soFileBookmarkData: soFileBookmarkData,
            lastSOFileName: lastSOFileName
        )
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: storeURL, options: [.atomic])
        }
    }
}
