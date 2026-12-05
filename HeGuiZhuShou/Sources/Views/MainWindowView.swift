import SwiftUI

struct MainWindowView: View {
    @Bindable var store: ComplianceStore
    @Bindable var theme: ThemeStore

    @Environment(\.colorScheme) private var colorScheme
    @State private var showingNewSOSheet = false
    @State private var editingRecord: SORecord?
    @State private var showingGuideSheet = false
    @State private var showingERPHub = false
    @State private var showingGDVImportSheet = false
    @State private var showingPPLHub = false
    @State private var showingVATHub = false
    @State private var showingSOImportHub = false

    var body: some View {
        let p = Palette(colorScheme: colorScheme)

        VStack(spacing: 0) {
            // 1. Top Toolbar
            topToolbar(p: p)

            // 2. Four-Line Data Source Strip
            fourLineSourceStrip(p: p)

            // 3. Today's Pinned Reminder Banner (if any active reminders)
            if !store.activeReminders.isEmpty {
                reminderBanner(p: p)
            }

            // 4. Optional Demo Banner or Error/Status Toast
            if store.hasDemoRows {
                demoBanner(p: p)
            }
            if let err = store.lastBannerError {
                errorBanner(err, p: p)
            }

            // 5. Filter Strip + SO/GDV Mode Switch + Search
            filterStrip(p: p)

            // 5b. Stage 5: Shared Custom Date Range Query Bar (SO Table & GDV View)
            if store.viewMode == .soTable || store.viewMode == .gdvByMPN {
                dateRangeQueryBar(p: p)
            }

            // 6. Main Table + Right-Side Detail Inspector Split
            HStack(spacing: 0) {
                Group {
                    if store.viewMode == .soTable {
                        SOTableView(
                            records: store.filteredRecords,
                            assessments: store.assessmentsByID,
                            selectedID: $store.selectedRecordID,
                            sortColumn: store.soSortColumn,
                            sortDirection: store.soSortDirection,
                            onToggleSort: { store.toggleSOSort($0) },
                            onResetSort: { store.resetSOSort() },
                            activeDateQuery: store.activeDateQuery,
                            missingDateFieldCount: store.missingDateFieldCount,
                            onClearDateQuery: { store.clearDateRangeQuery() },
                            onImportSO: { showingSOImportHub = true },
                            onImportERP: { showingERPHub = true },
                            onImportGDV: { showingGDVImportSheet = true },
                            onAddSO: { showingNewSOSheet = true },
                            onLoadDemo: { store.loadWalkthroughDemoRows() }
                        )
                    } else if store.viewMode == .gdvByMPN {
                        GDVMPNSummaryView(
                            gdvDataset: store.gdvDataset,
                            buckets: store.filteredGDVBuckets,
                            selectedWeekDate: Binding(
                                get: { store.selectedGDVWeekDate },
                                set: { store.updateGDVWeekDate($0) }
                            ),
                            weekWindow: store.currentGDVWeekWindow,
                            fileWeekWindow: store.gdvFileWeekWindow,
                            isViewingFileWeek: store.isViewingGDVFileWeek,
                            onResetToFileWeek: { store.resetGDVWeekToFileWeek() },
                            activeDateQuery: store.activeDateQuery,
                            rangeSummary: store.gdvRangeSummary,
                            onClearDateQuery: { store.clearDateRangeQuery() },
                            sortColumn: store.gdvSortColumn,
                            sortDirection: store.gdvSortDirection,
                            onToggleSort: { store.toggleGDVSort($0) },
                            onResetSort: { store.resetGDVSort() },
                            onImportGDV: { showingGDVImportSheet = true },
                            onSelectSO: { soNum in
                                if let match = store.records.first(where: { ReconciliationEngine.normalizeKey($0.soNumber) == ReconciliationEngine.normalizeKey(soNum) }) {
                                    store.viewMode = .soTable
                                    store.selectedFilter = .all
                                    store.selectedRecordID = match.id
                                }
                            }
                        )
                    } else {
                        PPLOverviewView(
                            pplDataset: store.pplDataset,
                            overview: store.pplOverview,
                            searchText: store.searchText,
                            onImportPPL: { showingPPLHub = true },
                            onSelectSO: { soNum in
                                if let match = store.records.first(where: { ReconciliationEngine.normalizeKey($0.soNumber) == ReconciliationEngine.normalizeKey(soNum) }) {
                                    store.viewMode = .soTable
                                    store.selectedFilter = .all
                                    store.selectedRecordID = match.id
                                }
                            }
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if store.viewMode == .soTable,
                   let selected = store.selectedRecord,
                   let assessment = store.assessmentsByID[selected.id] {
                    Rectangle().fill(p.borderStrong).frame(width: 1)
                    SODetailInspectorView(
                        record: selected,
                        assessment: assessment,
                        erpDatasetCount: store.erpDataset?.records.count ?? 0,
                        onEdit: { editingRecord = selected },
                        onDelete: { store.deleteRecord(id: selected.id) },
                        onClose: { store.selectedRecordID = nil }
                    )
                    .id(selected.id)
                    .frame(width: 590)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // 7. Bottom Status Bar
            bottomStatusBar(p: p)
        }
        .background(p.windowBg)
        .task {
            await store.refreshOnAppOpen()
        }
        .sheet(isPresented: $showingNewSOSheet) {
            SOEditorSheet(existing: nil) { newRec in
                store.upsertRecord(newRec)
            }
        }
        .sheet(item: $editingRecord) { rec in
            SOEditorSheet(existing: rec) { updated in
                store.upsertRecord(updated)
            }
        }
        .sheet(isPresented: $showingGuideSheet) {
            GuideAndSchemaSheet(store: store)
        }
        .sheet(isPresented: $showingERPHub) {
            ERPImportHubSheet(store: store)
        }
        .sheet(isPresented: $showingGDVImportSheet) {
            GDVImportWeekSheet(
                initialDate: store.selectedGDVWeekDate,
                onImport: { url, chosenDate in
                    store.importGDVFile(from: url, selectedWeekDate: chosenDate)
                },
                onManualAdd: { row, chosenDate in
                    store.manualAddGDVRow(row, weekDate: chosenDate)
                }
            )
        }
        .sheet(isPresented: $showingPPLHub) {
            PPLImportHubSheet(store: store)
        }
        .sheet(isPresented: $showingVATHub) {
            VATImportHubSheet(store: store)
        }
        .sheet(isPresented: $showingSOImportHub) {
            SOImportHubSheet(store: store)
        }
    }

    // MARK: - 1. Top Toolbar

    private func topToolbar(p: Palette) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: AppRadius.sm, style: .continuous)
                    .fill(p.accentSolid)
                    .frame(width: 24, height: 24)
                    .overlay(
                        Text("合")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.white)
                    )
                Text("合规助手")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(-0.374)
                    .foregroundStyle(p.ink)
                StatusPill(text: "只看和催 · 不连SQL · 不持密码 · 绝不自动改单", tone: .blue, compact: true)
            }

            Spacer(minLength: 8)

            Text("上次刷新：\(DateParsing.formatTimestampWithWeekday(store.lastRefreshedAt))")
                .font(.system(size: 11.2, design: .monospaced))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)

            Button {
                Task { await store.manualRefresh(reReadBookmarkedFiles: true) }
            } label: {
                Label("刷新核对", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.applePrimary)
            .controlSize(.small)

            Button("导入ERP", action: pickAndImportERP)
                .buttonStyle(.appleUtility)
                .controlSize(.small)

            Button("导入GDV", action: pickAndImportGDV)
                .buttonStyle(.appleUtility)
                .controlSize(.small)

            Button("导入PPL", action: pickAndImportPPL)
                .buttonStyle(.appleUtility)
                .controlSize(.small)

            Button("导入VAT", action: pickAndImportVAT)
                .buttonStyle(.appleUtility)
                .controlSize(.small)

            Button("对账表", action: pickAndImportSO)
                .buttonStyle(.appleUtility)
                .controlSize(.small)

            Button {
                showingNewSOSheet = true
            } label: {
                Label("新增SO", systemImage: "plus")
            }
            .buttonStyle(.appleUtility)
            .controlSize(.small)

            Menu {
                ForEach(AppearanceMode.allCases) { mode in
                    Button {
                        theme.appearanceMode = mode
                    } label: {
                        HStack {
                            Label(mode.label, systemImage: mode.iconName)
                            if theme.appearanceMode == mode {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Label(theme.appearanceMode.shortLabel, systemImage: theme.appearanceMode.iconName)
            }
            .menuStyle(.borderedButton)
            .controlSize(.small)
            .fixedSize()
            .help("外观设置：默认深色护眼，可切换浅色或跟随系统")

            Button {
                showingGuideSheet = true
            } label: {
                Image(systemName: "questionmark.circle")
            }
            .buttonStyle(.appleUtility)
            .controlSize(.small)
            .help("流程对照速查 / 助理 ERP 文件格式 / 提醒与安全边界")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(p.toolbarBg)
        .overlay(alignment: .bottom) { Rectangle().fill(p.border).frame(height: 1) }
    }

    // MARK: - 2. Four-Line Data Source Status Strip

    private func fourLineSourceStrip(p: Palette) -> some View {
        HStack(spacing: 9) {
            // Line 1: ERP (Assistant Read-Only File)
            Button(action: pickAndImportERP) {
                let erpHasWarn = (store.erpReloadWarning != nil)
                let matchedSO = store.erpMatchedSOCount
                sourceCard(
                    title: "ERP（管家婆 · 助理拉取文件）",
                    subtitle: erpSubtitle(),
                    badgeText: store.erpDataset == nil ? "看不到·未载入" : (erpHasWarn ? "重读失败·用上次" : "已对上\(matchedSO)条SO"),
                    badgeTone: store.erpDataset == nil ? .grayDashed : (erpHasWarn ? .orange : .green),
                    dotColor: store.erpDataset == nil ? nil : (erpHasWarn ? p.orangeSolid : p.greenText),
                    dashed: store.erpDataset == nil,
                    p: p
                )
            }
            .buttonStyle(.plain)

            // Line 2: GDV (Apple Reseller Template Simple sheet)
            Button(action: pickAndImportGDV) {
                let redCount = store.redGDVBucketCount
                let gdvBadge: String = {
                    if store.gdvDataset == nil { return "未导入周报" }
                    if store.gdvReloadWarning != nil { return "重读失败·用上次" }
                    if store.activeDateQuery.isActive {
                        if redCount > 0 { return "区间\(redCount)组对不上" }
                        if store.gdvRangeSummary?.hasMissingGDVWeeks == true { return "区间含未到周·0红" }
                        return "区间0红·对齐"
                    }
                    if !store.isViewingGDVFileWeek { return "本周GDV未到" }
                    return redCount > 0 ? "\(redCount)组对不上" : "当周0红·对齐"
                }()
                let gdvTone: PillTone = {
                    if store.gdvDataset == nil { return .grayDashed }
                    if store.gdvReloadWarning != nil { return .orange }
                    if store.activeDateQuery.isActive {
                        if redCount > 0 { return .red }
                        return (store.gdvRangeSummary?.hasMissingGDVWeeks == true) ? .grayDashed : .green
                    }
                    if !store.isViewingGDVFileWeek { return .grayDashed }
                    return redCount > 0 ? .red : .green
                }()
                let gdvDot: Color? = {
                    if store.gdvDataset == nil || !store.isViewingGDVFileWeek { return nil }
                    if store.gdvReloadWarning != nil { return p.orangeSolid }
                    return redCount > 0 ? p.redSolid : p.greenText
                }()
                sourceCard(
                    title: "GDV（苹果周报 · Simple表）",
                    subtitle: gdvSubtitle(),
                    badgeText: gdvBadge,
                    badgeTone: gdvTone,
                    dotColor: gdvDot,
                    dashed: store.gdvDataset == nil,
                    p: p
                )
            }
            .buttonStyle(.plain)

            // Line 3: PPL (Partner Gateway Assistant File)
            Button(action: pickAndImportPPL) {
                let pplRed = store.pplMismatchCount
                let pplHasFile = (store.pplDataset != nil)
                let pplHasWarn = (store.pplReloadWarning != nil)
                sourceCard(
                    title: "PPL（伙伴门户 · 助理文件）",
                    subtitle: pplSubtitle(),
                    badgeText: !pplHasFile ? "看不到·未载入" : (pplHasWarn ? "重读失败·用上次" : (pplRed > 0 ? "\(pplRed)条对不上" : "文件已载入")),
                    badgeTone: !pplHasFile ? .grayDashed : (pplHasWarn ? .orange : (pplRed > 0 ? .red : .green)),
                    dotColor: !pplHasFile ? nil : (pplHasWarn ? p.orangeSolid : (pplRed > 0 ? p.redSolid : p.greenText)),
                    dashed: !pplHasFile,
                    p: p
                )
            }
            .buttonStyle(.plain)

            // Line 4: VAT (System name: ETI / verifyee.com Assistant File)
            Button(action: pickAndImportVAT) {
                let vatRed = store.vatIssueCount
                let vatHasFile = (store.vatDataset != nil)
                let vatHasWarn = (store.vatReloadWarning != nil)
                sourceCard(
                    title: "VAT（税务查验 · 原名ETI）",
                    subtitle: vatSubtitle(),
                    badgeText: !vatHasFile ? "看不到·未载入" : (vatHasWarn ? "重读失败·用上次" : (vatRed > 0 ? "\(vatRed)条未查/失败" : "文件已载入")),
                    badgeTone: !vatHasFile ? .grayDashed : (vatHasWarn ? .orange : (vatRed > 0 ? .red : .green)),
                    dotColor: !vatHasFile ? nil : (vatHasWarn ? p.orangeSolid : (vatRed > 0 ? p.redSolid : p.greenText)),
                    dashed: !vatHasFile,
                    p: p
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(p.stripBg)
        .overlay(alignment: .bottom) { Rectangle().fill(p.border).frame(height: 1) }
    }

    private func sourceCard(
        title: String,
        subtitle: String,
        badgeText: String,
        badgeTone: PillTone,
        dotColor: Color?,
        dashed: Bool,
        p: Palette
    ) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if let dotColor {
                        Circle().fill(dotColor).frame(width: 7.5, height: 7.5)
                    } else {
                        Circle().stroke(p.inkMuted, lineWidth: 1.5).frame(width: 7.5, height: 7.5)
                    }
                    Text(title)
                        .font(.system(size: 11.8, weight: .semibold))
                        .foregroundStyle(p.ink)
                        .lineLimit(1)
                }
                Text(subtitle)
                    .font(.system(size: 10.6))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            StatusPill(text: badgeText, tone: badgeTone, compact: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(dashed ? p.stripBg : p.cardBg))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(
                    dashed ? p.grayPillBorder : p.border,
                    style: StrokeStyle(lineWidth: 1, dash: dashed ? [4, 3] : [])
                )
        )
    }

    private func erpSubtitle() -> String {
        guard let erp = store.erpDataset else {
            return "未载入助理拉取的只读文件（点击导入 / 下载模板 / 手工录入）"
        }
        let matched = store.erpMatchedSOCount
        if store.erpReloadWarning != nil {
            return "重读失败，显示上次数据 · \(erp.fileName)（共\(erp.records.count)条，已对上\(matched)条SO）"
        }
        return "\(erp.fileName) · 共\(erp.records.count)条ERP · 已对上\(matched)条SO（按型号+数量+日期）"
    }

    private func gdvSubtitle() -> String {
        guard let gdv = store.gdvDataset else {
            return "点击导入苹果周报并选周次（或下载模板 / 手工录入）"
        }
        let fileWeek = store.gdvFileWeekWindow?.shortLabel ?? gdv.weekLabel
        if store.gdvReloadWarning != nil {
            return "重读失败，显示上次数据 · \(gdv.fileName)（文件周 \(fileWeek)）"
        }
        if !store.isViewingGDVFileWeek {
            return "查看 \(store.currentGDVWeekWindow.shortLabel)（本周GDV未到）· 已载入 \(fileWeek)"
        }
        return "\(gdv.fileName) · 文件所属周 \(fileWeek)"
    }

    private func pplSubtitle() -> String {
        guard let ppl = store.pplDataset else {
            return "点击导入助理导出的 PPL 文件（或下载模板 / 手工录入）"
        }
        if store.pplReloadWarning != nil {
            return "重读失败，显示上次数据 · \(ppl.fileName)（共\(ppl.records.count)条）"
        }
        let ok = store.records.filter { $0.pplLiveSnapshot.readState == .readOK && !$0.pplLiveSnapshot.isCancelledPPL }.count
        let forecastCount = store.pplOverview.forecastRecords.count
        let hiddenCount = store.pplOverview.hiddenHistoricalUnclaimedCount
        return "\(ppl.fileName) · \(ok)条有效 / 预测\(forecastCount)（隐\(hiddenCount)条历史未认领）"
    }

    private func vatSubtitle() -> String {
        guard let vat = store.vatDataset else {
            return "点击导入助理导出的 VAT(ETI) 文件（或下载模板 / 手工录入）"
        }
        if store.vatReloadWarning != nil {
            return "重读失败，显示上次数据 · \(vat.fileName)（共\(vat.records.count)条）"
        }
        let ok = store.records.filter { $0.etiLiveSnapshot.readState == .readOK }.count
        let unavail = store.records.filter { $0.etiLiveSnapshot.readState.isUnavailable }.count
        return "\(vat.fileName) · \(ok)条查验记录 / \(unavail)条看不到（本人上传·每日催）"
    }

    // MARK: - 3. Reminder Summary Banner

    private func reminderBanner(p: Palette) -> some View {
        HStack(spacing: 8) {
            Label("每日提醒（只催不自动改）：", systemImage: "bell.badge.fill")
                .font(.system(size: 11.8, weight: .semibold))
                .foregroundStyle(p.redText)

            if store.invoiceInquiryCount > 0 {
                Button {
                    store.viewMode = .soTable
                    store.selectedFilter = .pendingIssues
                } label: {
                    StatusPill(text: "问：有票缺ERP/PPL · \(store.invoiceInquiryCount)条", tone: .redSolid, icon: "questionmark.circle.fill", compact: true)
                }
                .buttonStyle(.plain)
            }
            if store.overdueVATCount > 0 {
                Button {
                    store.viewMode = .soTable
                    store.selectedFilter = .urgentVAT
                } label: {
                    StatusPill(text: "VAT 已超期 · \(store.overdueVATCount)条", tone: .redSolid, compact: true)
                }
                .buttonStyle(.plain)
            }
            if store.urgentSoonVATCount > 0 {
                Button {
                    store.viewMode = .soTable
                    store.selectedFilter = .urgentVAT
                } label: {
                    StatusPill(text: "VAT 快超期(≤7天) · \(store.urgentSoonVATCount)条", tone: .red, compact: true)
                }
                .buttonStyle(.plain)
            }
            if store.vatDailyReminderCount > 0 {
                Button {
                    store.viewMode = .soTable
                    store.selectedFilter = .urgentVAT
                } label: {
                    StatusPill(text: "VAT 每日提醒 · \(store.vatDailyReminderCount)条（ERP报出/开票30天取早）", tone: .orange, compact: true)
                }
                .buttonStyle(.plain)
            }
            if store.gdvThursdayReminderCount > 0 {
                Button {
                    store.viewMode = .gdvByMPN
                } label: {
                    StatusPill(text: "GDV 当周周四截止 · \(store.gdvThursdayReminderCount)项", tone: .red, compact: true)
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Text(MacNotificationService.shared.permissionState.label + "（VAT 每日一次 · 本人上传）")
                .font(.system(size: 11))
                .foregroundStyle(p.redText.opacity(0.9))
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(p.redBg)
        .overlay(alignment: .bottom) { Rectangle().fill(p.redBorder).frame(height: 1) }
    }

    private func demoBanner(p: Palette) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill").foregroundStyle(p.accent)
            Text("当前列表包含「演示」演练行（非真实业务数据，仅用于体验界面与提醒效果）。")
                .font(.system(size: 11.5))
                .foregroundStyle(p.inkSecondary)
            Spacer()
            Button("一键清空演示行") {
                store.clearWalkthroughDemoRows()
            }
            .buttonStyle(.appleUtility)
            .controlSize(.mini)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(p.accentBg)
        .overlay(alignment: .bottom) { Rectangle().fill(p.accentBorder).frame(height: 1) }
    }

    private func errorBanner(_ message: String, p: Palette) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.redText)
            Text(message)
                .font(.system(size: 11.5))
                .foregroundStyle(p.redText)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(p.redBg)
        .overlay(alignment: .bottom) { Rectangle().fill(p.redBorder).frame(height: 1) }
    }

    // MARK: - 5. Filter Strip

    private func filterStrip(p: Palette) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                ForEach(SOFilterTab.allCases) { tab in
                    filterPill(tab: tab, count: store.count(for: tab), p: p)
                }
                if store.activeDateQuery.isActive {
                    StatusPill(
                        text: store.activeDateQuery.fullDisplayBadge,
                        tone: .blue,
                        icon: "calendar",
                        compact: true
                    )
                }
            }

            Spacer(minLength: 8)

            // View Mode Switch: SO Table / GDV Weekly Summary / PPL Active & Forecast
            HStack(spacing: 2) {
                modeButton("SO 总表", isActive: store.viewMode == .soTable, p: p) {
                    store.viewMode = .soTable
                }
                let gdvLabel = store.redGDVBucketCount > 0 ? "GDV 按周汇总 (\(store.redGDVBucketCount)红)" : "GDV 按周汇总"
                modeButton(gdvLabel, isActive: store.viewMode == .gdvByMPN, p: p) {
                    store.viewMode = .gdvByMPN
                }
                let pplLabel = store.pplOverview.forecastRecords.isEmpty ? "PPL 有效与预测" : "PPL 有效与预测 (\(store.pplOverview.forecastRecords.count)预测)"
                modeButton(pplLabel, isActive: store.viewMode == .pplOverview, p: p) {
                    store.viewMode = .pplOverview
                }
            }
            .padding(2)
            .background(Capsule().fill(p.stripBg))
            .overlay(Capsule().stroke(p.border, lineWidth: 1))

            // Search Box
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(p.inkMuted)
                TextField("搜 SO号 / MPN / 客户 / 发票号...", text: $store.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !store.searchText.isEmpty {
                    Button {
                        store.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(p.inkMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .frame(width: 240, height: 30)
            .background(Capsule().fill(p.isDark ? p.stripBg : p.windowBg))
            .overlay(Capsule().stroke(p.border, lineWidth: 1))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(p.cardBg)
        .overlay(alignment: .bottom) { Rectangle().fill(p.border).frame(height: 1) }
    }

    private func filterPill(tab: SOFilterTab, count: Int, p: Palette) -> some View {
        let isSelected = (store.selectedFilter == tab)

        let bg: Color = {
            if isSelected {
                switch tab {
                case .urgentVAT: return p.redSolid
                case .taohuoInProgress: return p.taohuoSolid
                case .completed: return p.greenSolid
                case .aligned: return p.tealSolid
                case .all, .pendingIssues: return p.accentSolid
                }
            }
            if count > 0 {
                switch tab {
                case .urgentVAT: return p.redBg
                case .taohuoInProgress: return p.taohuoBg
                case .completed: return p.greenBg
                case .aligned: return p.tealBg
                case .all, .pendingIssues: return p.elevatedBg
                }
            }
            return p.elevatedBg
        }()
        let fg: Color = {
            if isSelected { return .white }
            if count > 0 {
                switch tab {
                case .urgentVAT: return p.redText
                case .taohuoInProgress: return p.taohuoText
                case .completed: return p.greenText
                case .aligned: return p.tealText
                case .all, .pendingIssues: return p.inkSecondary
                }
            }
            return p.inkSecondary
        }()
        let border: Color = {
            if isSelected {
                switch tab {
                case .urgentVAT: return p.redBorder
                case .taohuoInProgress: return p.taohuoBorder
                case .completed: return p.greenBorder
                case .aligned: return p.tealBorder
                case .all, .pendingIssues: return p.accentBorder
                }
            }
            if count > 0 {
                switch tab {
                case .urgentVAT: return p.redBorder
                case .taohuoInProgress: return p.taohuoBorder
                case .completed: return p.greenBorder
                case .aligned: return p.tealBorder
                case .all, .pendingIssues: return p.border
                }
            }
            return p.border
        }()
        let badgeFill: Color = {
            if isSelected { return Color.white.opacity(0.22) }
            if count > 0 {
                switch tab {
                case .urgentVAT: return p.redSolid
                case .taohuoInProgress: return p.taohuoSolid
                case .completed: return p.greenSolid
                case .aligned: return p.tealSolid
                case .all, .pendingIssues: return p.ink.opacity(0.1)
                }
            }
            return p.ink.opacity(0.1)
        }()
        let badgeFg: Color = {
            if isSelected { return .white }
            if count > 0 && (tab == .urgentVAT || tab == .taohuoInProgress || tab == .completed || tab == .aligned) {
                return .white
            }
            return p.inkSecondary
        }()

        return Button {
            store.selectedFilter = tab
            store.viewMode = .soTable
        } label: {
            HStack(spacing: 5) {
                if tab == .taohuoInProgress {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 10, weight: .semibold))
                } else if tab == .completed {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10, weight: .semibold))
                }
                Text(tab.title)
                    .font(.system(size: 11.6, weight: .semibold))
                Text("\(count)")
                    .font(.system(size: 10.4, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(badgeFill))
                    .foregroundStyle(badgeFg)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 9)
            .frame(height: 29)
            .background(Capsule().fill(bg))
            .overlay(Capsule().stroke(border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func modeButton(_ title: String, isActive: Bool, p: Palette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.4, weight: .semibold))
                .foregroundStyle(isActive ? p.ink : p.inkMuted)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(Capsule().fill(isActive ? p.elevatedBg : Color.clear))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 5b. Stage 5: Shared Custom Date Range Query Bar (SO Table & GDV View)

    private func dateRangeQueryBar(p: Palette) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                    .font(.system(size: 11.5))
                    .foregroundStyle(store.activeDateQuery.isActive ? p.accent : p.inkMuted)
                Text("自定义日期查询")
                    .font(.system(size: 11.6, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(p.ink)
            }

            // Start Date (optional — supports one-sided query)
            HStack(spacing: 5) {
                Toggle("开始日", isOn: $store.queryHasStartDate)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.2))
                    .foregroundStyle(p.inkSecondary)
                if store.queryHasStartDate {
                    DatePicker("", selection: $store.queryStartDate, displayedComponents: [.date])
                        .labelsHidden()
                        .datePickerStyle(.field)
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                        .frame(width: 104)
                } else {
                    Button("不限") {
                        store.queryHasStartDate = true
                    }
                    .buttonStyle(.appleUtility)
                    .controlSize(.mini)
                }
            }

            Text("~")
                .font(.system(size: 11.5))
                .foregroundStyle(p.inkMuted)

            // End Date (optional — supports one-sided query)
            HStack(spacing: 5) {
                Toggle("结束日", isOn: $store.queryHasEndDate)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.2))
                    .foregroundStyle(p.inkSecondary)
                if store.queryHasEndDate {
                    DatePicker("", selection: $store.queryEndDate, displayedComponents: [.date])
                        .labelsHidden()
                        .datePickerStyle(.field)
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                        .frame(width: 104)
                } else {
                    Button("不限") {
                        store.queryHasEndDate = true
                    }
                    .buttonStyle(.appleUtility)
                    .controlSize(.mini)
                }
            }

            // Date Field Selector (4 options on SO Table; shared state retained across tabs)
            if store.viewMode == .soTable {
                HStack(spacing: 5) {
                    Text("按")
                        .font(.system(size: 11.2))
                        .foregroundStyle(p.inkMuted)
                    Picker("", selection: $store.queryDateField) {
                        ForEach(DateQueryField.allCases) { f in
                            Text(f.label).tag(f)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 102)
                }
            } else {
                StatusPill(text: "按ERP出库日 / GDV周报汇总", tone: .gray, compact: true)
            }

            Button("查询") {
                store.applyDateRangeQuery()
            }
            .buttonStyle(.applePrimary)
            .controlSize(.small)

            Button("清除") {
                store.clearDateRangeQuery()
            }
            .buttonStyle(.appleUtility)
            .controlSize(.small)
            .disabled(!store.activeDateQuery.isActive && !store.queryHasStartDate && !store.queryHasEndDate)

            Spacer(minLength: 6)

            // Active query summary & missing-date transparent hint
            if store.activeDateQuery.isActive {
                if store.viewMode == .soTable {
                    HStack(spacing: 6) {
                        Text("范围内 \(store.dateFilteredBaseRecords.count) / 全量 \(store.visibleBaseRecords.count) 条")
                            .font(.system(size: 11.2, weight: .semibold))
                            .foregroundStyle(p.accent)
                        if store.missingDateFieldCount > 0 {
                            StatusPill(
                                text: "另有 \(store.missingDateFieldCount) 条因无\(store.activeDateQuery.field.missingLabel)未列入",
                                tone: .grayDashed,
                                compact: true
                            )
                        }
                    }
                } else if let rangeSum = store.gdvRangeSummary {
                    HStack(spacing: 6) {
                        StatusPill(
                            text: "已汇总 \(rangeSum.totalWeeksCount) 周（含周报 \(rangeSum.coveredWeeks.count) 周）",
                            tone: .blue,
                            compact: true
                        )
                        if !rangeSum.missingGDVWeeks.isEmpty {
                            let missingLabels = rangeSum.missingGDVWeeks.prefix(2).map(\.shortLabel).joined(separator: "、")
                            let more = rangeSum.missingGDVWeeks.count > 2 ? "等\(rangeSum.missingGDVWeeks.count)周" : ""
                            StatusPill(
                                text: "缺 \(missingLabels)\(more) · 本周GDV未到（不标红）",
                                tone: .grayDashed,
                                compact: true
                            )
                        }
                    }
                }
            } else {
                Text("闭区间 [开始日, 结束日]，可单边查询；只改显示，绝不改数据")
                    .font(.system(size: 10.8))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(p.stripBg)
        .overlay(alignment: .bottom) { Rectangle().fill(p.border).frame(height: 1) }
    }

    // MARK: - 7. Bottom Status Bar

    private func bottomStatusBar(p: Palette) -> some View {
        HStack(spacing: 12) {
            let scopePrefix = store.activeDateQuery.isActive
                ? "范围 \(store.activeDateQuery.fullDisplayBadge) · 显示 \(store.dateFilteredBaseRecords.count)/\(store.visibleBaseRecords.count) 条 SO"
                : "合规助手 · 共 \(store.visibleBaseRecords.count) 条 SO"
            Text("\(scopePrefix)（完成 \(store.count(for: .completed)) · 对齐 \(store.count(for: .aligned)) · 套货中 \(store.count(for: .taohuoInProgress)) · 快超期 \(store.count(for: .urgentVAT)) · 待处理 \(store.count(for: .pendingIssues))）")
                .font(.system(size: 11.2))
                .foregroundStyle(p.inkMuted)

            if let msg = store.lastStatusMessage {
                Text("· \(msg)")
                    .font(.system(size: 11.2))
                    .foregroundStyle(p.accent)
                    .lineLimit(1)
            }

            Spacer()

            Text(store.unavailableSourceNames.isEmpty ? "四条线文件均已载入（受限记录仍按原样标「看不到」）" : "未载入的线：\(store.unavailableSourceNames.joined(separator: " / "))")
                .font(.system(size: 11))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(p.toolbarBg)
        .overlay(alignment: .top) { Rectangle().fill(p.border).frame(height: 1) }
    }

    // MARK: - Stage 4 B1–B5 Hub Triggers (Every top button offers Template Download + File Import + Manual Form)

    private func pickAndImportSO() {
        showingSOImportHub = true
    }

    private func pickAndImportERP() {
        showingERPHub = true
    }

    private func pickAndImportGDV() {
        showingGDVImportSheet = true
    }

    private func pickAndImportPPL() {
        showingPPLHub = true
    }

    private func pickAndImportVAT() {
        showingVATHub = true
    }
}
