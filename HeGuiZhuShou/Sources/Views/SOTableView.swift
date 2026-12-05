import SwiftUI

struct SOTableView: View {
    let records: [SORecord]
    let assessments: [UUID: SOReconciliationAssessment]
    @Binding var selectedID: UUID?
    var sortColumn: SOSortColumn? = nil
    var sortDirection: SortDirection = .ascending
    var onToggleSort: (SOSortColumn) -> Void = { _ in }
    var onResetSort: () -> Void = {}
    var activeDateQuery: DateRangeQuery = DateRangeQuery()
    var missingDateFieldCount: Int = 0
    var onClearDateQuery: () -> Void = {}
    let onImportSO: () -> Void
    let onImportERP: () -> Void
    let onImportGDV: () -> Void
    let onAddSO: () -> Void
    let onLoadDemo: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let colSO: CGFloat = 152
    private let colMPN: CGFloat = 114
    private let colRoute: CGFloat = 82
    private let colStatus: CGFloat = 190
    private let colPPLInit: CGFloat = 172
    private let colERP: CGFloat = 152
    private let colBuyer: CGFloat = 112
    private let colGDV: CGFloat = 150
    private let colInvoice: CGFloat = 136
    private let colCountdown: CGFloat = 178
    private let colAction: CGFloat = 236
    private let colPPLTarget: CGFloat = 130
    private let colInvoiceNo: CGFloat = 154
    private let colERPInbound: CGFloat = 104
    private let colNote: CGFloat = 156

    var body: some View {
        let p = Palette(colorScheme: colorScheme)

        if records.isEmpty {
            if activeDateQuery.isActive {
                emptyDateRangeState(p: p)
            } else {
                emptyState(p: p)
            }
        } else {
            VStack(spacing: 0) {
                if let activeCol = sortColumn {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up.arrow.down.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(p.accent)
                        Text("当前按「\(soColumnTitle(activeCol))」\(sortDirection == .ascending ? "升序 ▲" : "降序 ▼") 显示（仅改显示顺序，绝不改数据）")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(p.inkSecondary)
                        Spacer()
                        Button("恢复默认排序", action: onResetSort)
                            .buttonStyle(.appleUtility)
                            .controlSize(.mini)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(p.accentBg)
                    .overlay(alignment: .bottom) { Rectangle().fill(p.border).frame(height: 1) }
                }

                ScrollView([.horizontal, .vertical]) {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ForEach(records) { rec in
                                let assessment = assessments[rec.id]
                                Button {
                                    if selectedID == rec.id {
                                        selectedID = nil
                                    } else {
                                        selectedID = rec.id
                                    }
                                } label: {
                                    soRowView(record: rec, assessment: assessment, p: p)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .id(rec.id)
                            }
                        } header: {
                            tableHeader(p: p)
                        }
                    }
                    .frame(minWidth: totalWidth, alignment: .leading)
                }
                .background(p.windowBg)
            }
        }
    }

    private var totalWidth: CGFloat {
        colSO + colMPN + colRoute + colStatus + colPPLInit + colERP + colBuyer + colGDV
            + colInvoice + colCountdown + colAction + colPPLTarget + colInvoiceNo + colERPInbound + colNote + 40
    }

    private func tableHeader(p: Palette) -> some View {
        HStack(spacing: 0) {
            sortableHeaderCell("SO号 / 下单日", column: .orderDate, width: colSO, p: p)
            sortableHeaderCell("型号 MPN", column: .mpn, width: colMPN, p: p)
            sortableHeaderCell("当前路线", column: .route, width: colRoute, p: p)
            sortableHeaderCell("状态分档与提醒", column: .statusTier, width: colStatus, p: p)
            sortableHeaderCell("PPL核对 / OPTY", column: .pplCustomer, width: colPPLInit, p: p)
            sortableHeaderCell("ERP报出（二值·3天参考）", column: .erpOutbound, width: colERP, p: p)
            sortableHeaderCell("真实买家", column: .realBuyer, width: colBuyer, p: p)
            sortableHeaderCell("GDV（按文件周）", column: .gdvStatus, width: colGDV, p: p)
            sortableHeaderCell("开票日 / 发票抬头", column: .invoiceDate, width: colInvoice, p: p)
            sortableHeaderCell("VAT剩几天与查验", column: .vatDaysRemaining, width: colCountdown, p: p)
            sortableHeaderCell("下一步建议与发问（只催不改）", column: .nextAction, width: colAction, p: p)
            sortableHeaderCell("PPL建议新建", column: .pplTarget, width: colPPLTarget, p: p)
            sortableHeaderCell("全电发票号 / VAT上传日", column: .invoiceNumber, width: colInvoiceNo, p: p)
            sortableHeaderCell("ERP入库日", column: .erpInboundDate, width: colERPInbound, p: p)
            sortableHeaderCell("状态 / 备注", column: .note, width: colNote, p: p)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(p.tableHeaderBg)
        .overlay(alignment: .bottom) { Rectangle().fill(p.borderStrong).frame(height: 1) }
    }

    private func sortableHeaderCell(_ title: String, column: SOSortColumn, width: CGFloat, p: Palette) -> some View {
        let isActive = (sortColumn == column)
        return Button {
            onToggleSort(column)
        } label: {
            HStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 11.2, weight: .semibold))
                    .foregroundStyle(isActive ? p.accent : p.inkMuted)
                    .lineLimit(1)
                if isActive {
                    Text(sortDirection.arrowSymbol)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(p.accent)
                } else {
                    Text("⇅")
                        .font(.system(size: 9))
                        .foregroundStyle(p.inkMuted.opacity(0.45))
                }
            }
            .frame(width: width, alignment: .leading)
            .padding(.trailing, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("点击按「\(title)」升序 / 降序排列（仅改显示顺序）")
    }

    private func soColumnTitle(_ col: SOSortColumn) -> String {
        switch col {
        case .orderDate: return "下单日"
        case .mpn: return "型号 MPN"
        case .route: return "当前路线"
        case .statusTier: return "状态"
        case .pplCustomer: return "PPL客户"
        case .erpOutbound: return "ERP报出"
        case .realBuyer: return "真实买家"
        case .gdvStatus: return "GDV状态"
        case .invoiceDate: return "开票日"
        case .vatDaysRemaining: return "VAT剩几天"
        case .nextAction: return "下一步建议"
        case .pplTarget: return "PPL建议新建"
        case .invoiceNumber: return "全电发票号"
        case .erpInboundDate: return "ERP入库日"
        case .note: return "状态/备注"
        }
    }

    @ViewBuilder
    private func soRowView(record: SORecord, assessment: SOReconciliationAssessment?, p: Palette) -> some View {
        let isSelected = (selectedID == record.id)
        let isTaohuo = (assessment?.statusTier == .taohuoInProgress)
        let isCompleted = (assessment?.statusTier == .completed)
        let hasInquiry = !(assessment?.invoiceAnchorQuestions.isEmpty ?? true)
        let isOverdue: Bool = {
            guard let c = assessment?.etiCountdown else { return false }
            if case .overdue = c { return true }
            return false
        }()
        let isUrgentSoon: Bool = {
            guard let c = assessment?.etiCountdown else { return false }
            if case .urgentSoon = c { return true }
            return false
        }()

        let rowBg: Color = {
            if isSelected { return p.selectedRowBg }
            if isTaohuo { return p.taohuoRowWash }
            if isCompleted { return p.greenBg.opacity(0.32) }
            if hasInquiry || isOverdue || assessment?.hasVATFailure == true { return p.redRowWash }
            if isUrgentSoon { return p.orangeRowWash }
            return p.windowBg
        }()

        let leftStripColor: Color = {
            if isSelected { return p.accent }
            if isTaohuo { return p.taohuoSolid }
            if isCompleted { return p.greenSolid }
            if hasInquiry || isOverdue || assessment?.hasVATFailure == true { return p.redSolid }
            if isUrgentSoon { return p.orangeSolid }
            return .clear
        }()

        HStack(alignment: .top, spacing: 0) {
            // 1. SO号 / 下单日
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(record.displayIdentifier)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(isSelected ? p.accent : p.ink)
                        .lineLimit(1)
                    if record.isDemoRow {
                        StatusPill(text: "演示", tone: .blue, compact: true)
                    } else if record.isTemplateRow {
                        StatusPill(text: "示例", tone: .gray, compact: true)
                    }
                }
                Text("下单 \(DateParsing.formatDate(record.orderDate))")
                    .font(.system(size: 10.6))
                    .foregroundStyle(p.inkMuted)
            }
            .frame(width: colSO, alignment: .leading)
            .padding(.trailing, 8)

            // 1b. 型号 MPN (Stage 4 C sortable MPN column)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.effectiveMPN.isEmpty ? "—" : record.effectiveMPN)
                    .font(.system(size: 11.4, weight: record.effectiveMPN.isEmpty ? .regular : .semibold, design: .monospaced))
                    .foregroundStyle(record.effectiveMPN.isEmpty ? p.inkMuted : p.ink)
                    .lineLimit(1)
                if let qty = record.effectiveNetOutboundQty {
                    Text("数量 \(qty) 台")
                        .font(.system(size: 10.1))
                        .foregroundStyle(p.inkMuted)
                        .lineLimit(1)
                } else if let prod = record.productDetails, !prod.isEmpty {
                    Text(prod)
                        .font(.system(size: 10))
                        .foregroundStyle(p.inkMuted)
                        .lineLimit(1)
                }
            }
            .frame(width: colMPN, alignment: .leading)
            .padding(.trailing, 8)

            // 2. 当前路线
            VStack(alignment: .leading) {
                if let route = assessment?.route {
                    switch route {
                    case .taohuo:
                        StatusPill(text: "套货", tone: .taohuo, compact: true)
                    case .normalDirect:
                        StatusPill(text: "一条龙", tone: .teal, compact: true)
                    case .undetermined:
                        StatusPill(text: "待确认", tone: .gray, compact: true)
                    }
                }
            }
            .frame(width: colRoute, alignment: .leading)
            .padding(.trailing, 8)

            // 3. 五档状态与提醒（完成 / 对齐 / 套货中 / 快超期 / 待处理）
            VStack(alignment: .leading, spacing: 4) {
                statusTierAndBadges(record: record, assessment: assessment)
            }
            .frame(width: colStatus, alignment: .leading)
            .padding(.trailing, 8)

            // 4. PPL核对 / OPTY
            VStack(alignment: .leading, spacing: 2.5) {
                pplTableCell(record: record, assessment: assessment, p: p)
            }
            .frame(width: colPPLInit, alignment: .leading)
            .padding(.trailing, 8)

            // 5. ERP报出（Item 9: 仅看报了/没报二值，3天作参考提示，绝不标红）
            VStack(alignment: .leading, spacing: 2.5) {
                erpTableCell(record: record, assessment: assessment, p: p)
            }
            .frame(width: colERP, alignment: .leading)
            .padding(.trailing, 8)

            // 6. 真实买家
            VStack(alignment: .leading, spacing: 2) {
                let buyerDisplay = !record.realBuyer.isEmpty ? record.realBuyer : (!record.invoiceTitle.isEmpty ? record.invoiceTitle : "")
                Text(buyerDisplay.isEmpty ? "—" : buyerDisplay)
                    .font(.system(size: 12, weight: buyerDisplay.isEmpty ? .regular : .semibold))
                    .foregroundStyle(buyerDisplay.isEmpty ? p.inkMuted : p.ink)
                    .lineLimit(1)
                if record.realBuyer.isEmpty && !record.invoiceTitle.isEmpty {
                    Text("取自发票抬头")
                        .font(.system(size: 10.2))
                        .foregroundStyle(p.accent)
                } else if assessment?.isTripleAligned == true {
                    Text("ERP+PPL一致")
                        .font(.system(size: 10.3))
                        .foregroundStyle(p.greenText)
                }
            }
            .frame(width: colBuyer, alignment: .leading)
            .padding(.trailing, 8)

            // 7. GDV（按周汇总 — Item 14: 永不标单行异常，店面ID默认4034802）
            VStack(alignment: .leading, spacing: 3) {
                gdvCell(record: record, gdv: assessment?.gdvSnapshot, p: p)
            }
            .frame(width: colGDV, alignment: .leading)
            .padding(.trailing, 8)

            // 8. 开票日 / 发票抬头
            VStack(alignment: .leading, spacing: 2) {
                Text(record.invoiceDate == nil ? "未开票" : DateParsing.formatDate(record.invoiceDate))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(record.invoiceDate == nil ? p.inkMuted : p.ink)
                Text(record.invoiceTitle.isEmpty ? "—" : "抬头：\(record.invoiceTitle)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
            }
            .frame(width: colInvoice, alignment: .leading)
            .padding(.trailing, 8)

            // 9. VAT 双30天倒计时（ERP报出+30d / 开票+30d 取早，每日提醒一次）
            VStack(alignment: .leading, spacing: 3) {
                etiCell(eti: assessment?.etiCountdown ?? .notStarted, vat: record.etiLiveSnapshot, p: p)
            }
            .frame(width: colCountdown, alignment: .leading)
            .padding(.trailing, 8)

            // 10. 下一步建议核对与发问
            Text(assessment?.nextActionText ?? "—")
                .font(.system(size: 11.4))
                .foregroundStyle(hasInquiry || isOverdue ? p.redText : (isTaohuo ? p.taohuoText : p.inkSecondary))
                .lineLimit(3)
                .frame(width: colAction, alignment: .leading)
                .padding(.trailing, 8)

            // 11. PPL建议新建（Item 7 & 8: 按发票抬头建议，取消旧单+新建）
            VStack(alignment: .leading, spacing: 2) {
                if let suggested = assessment?.suggestedPPLTarget, !suggested.isEmpty {
                    let isFromInvoice = !record.invoiceTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    Text(suggested)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(assessment?.isTripleAligned == true ? p.greenText : p.orangeText)
                        .lineLimit(1)
                    Text(isFromInvoice ? "按发票抬头 · 取消+新建" : "取消旧单+新建")
                        .font(.system(size: 10))
                        .foregroundStyle(p.inkMuted)
                        .lineLimit(1)
                } else {
                    Text("—")
                        .font(.system(size: 11.5))
                        .foregroundStyle(p.inkMuted)
                }
            }
            .frame(width: colPPLTarget, alignment: .leading)
            .padding(.trailing, 8)

            // 12. 全电发票号 / VAT上传日
            VStack(alignment: .leading, spacing: 2) {
                Text(record.invoiceNumber.isEmpty ? "—" : record.invoiceNumber)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(p.inkSecondary)
                    .lineLimit(1)
                Text(record.etiUploadDate == nil ? "未传VAT(本人传)" : "传 \(DateParsing.formatDate(record.etiUploadDate))")
                    .font(.system(size: 10.5))
                    .foregroundStyle(record.etiUploadDate == nil ? p.inkMuted : p.greenText)
            }
            .frame(width: colInvoiceNo, alignment: .leading)
            .padding(.trailing, 8)

            // 13. ERP入库日
            Text(DateParsing.formatDate(record.effectiveInboundDate))
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(p.inkMuted)
                .frame(width: colERPInbound, alignment: .leading)
                .padding(.trailing, 8)

            // 14. 状态 / 备注
            Text(record.manualStatusNote.isEmpty ? "—" : record.manualStatusNote)
                .font(.system(size: 11.2))
                .foregroundStyle(p.inkMuted)
                .lineLimit(2)
                .frame(width: colNote, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(rowBg)
        .overlay(alignment: .leading) {
            Rectangle().fill(leftStripColor).frame(width: isTaohuo ? 4.5 : 3.5)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(p.border).frame(height: 1)
        }
    }

    @ViewBuilder
    private func statusTierAndBadges(record: SORecord, assessment: SOReconciliationAssessment?) -> some View {
        if let assessment {
            if record.isTemplateRow {
                StatusPill(text: "模板示例行", tone: .grayDashed, showDot: true, compact: true)
            } else {
                VStack(alignment: .leading, spacing: 3.5) {
                    // Primary 5-tier status badge (Items 1-4)
                    switch assessment.statusTier {
                    case .completed:
                        StatusPill(text: "完成 · 一条龙", tone: .greenSolid, icon: "checkmark.circle.fill", compact: true)
                    case .aligned:
                        StatusPill(text: "对齐 · 待传VAT", tone: .teal, showDot: true, compact: true)
                    case .taohuoInProgress:
                        StatusPill(text: "套货中 · 等真买家", tone: .taohuoSolid, icon: "arrow.triangle.2.circlepath", compact: true)
                    case .urgentVAT:
                        StatusPill(text: "快超期 · 每日催", tone: .redSolid, icon: "bell.fill", compact: true)
                    case .pendingIssues:
                        StatusPill(text: "待处理", tone: .orange, showDot: true, compact: true)
                    }

                    // Item 5: Invoice anchor questions
                    if assessment.issues.contains(where: { $0.kind == .invoiceAnchorMissingERP }) {
                        StatusPill(text: "问：有票无ERP", tone: .redSolid, icon: "questionmark.circle.fill", compact: true)
                    }
                    if assessment.issues.contains(where: { $0.kind == .invoiceAnchorMissingPPL }) {
                        StatusPill(text: "问：有票无PPL", tone: .redSolid, icon: "questionmark.circle.fill", compact: true)
                    }
                    // Item 6: Invoice title != ERP customer -> ERP return + reissue
                    if assessment.issues.contains(where: { $0.kind == .erpReturnReissueNeeded }) {
                        StatusPill(text: "需ERP退货重出", tone: .red, icon: "arrow.uturn.backward.circle.fill", compact: true)
                    }
                    // Item 8: Cancelled PPL
                    if record.pplLiveSnapshot.isCancelledPPL {
                        StatusPill(text: "PPL已取消(无效)", tone: .red, showDot: true, compact: true)
                    } else if assessment.issues.contains(where: { $0.kind == .pplMismatch }) && assessment.statusTier != .taohuoInProgress {
                        StatusPill(text: "PPL对不上", tone: .red, showDot: true, compact: true)
                    }
                    // VAT honest status alerts
                    if record.etiLiveSnapshot.readState == .readOK {
                        if record.etiLiveSnapshot.checkKind == .verifyFailed {
                            StatusPill(text: "VAT查验失败", tone: .redSolid, showDot: true, compact: true)
                        } else if record.etiLiveSnapshot.checkKind == .unchecked {
                            let txt = (record.etiLiveSnapshot.verifyStatusText ?? "未查验").contains("查无此票") ? "VAT查无此票" : "VAT未查验"
                            StatusPill(text: txt, tone: .red, showDot: true, compact: true)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func erpTableCell(record: SORecord, assessment: SOReconciliationAssessment?, p: Palette) -> some View {
        // Item 9: Binary reported/not-reported only; 3 days shown as neutral reference hint, NEVER hard red!
        HStack(spacing: 4) {
            StatusPill(
                text: record.isERPOutbound ? "已报出" : "未报出",
                tone: record.isERPOutbound ? .green : .gray,
                compact: true
            )
            if let outDate = record.effectiveOutboundDate {
                Text(DateParsing.formatShortDate(outDate))
                    .font(.system(size: 10.2, design: .monospaced))
                    .foregroundStyle(p.inkMuted)
            }
        }
        if !record.effectiveERPReportedCustomer.isEmpty {
            Text(record.effectiveERPReportedCustomer)
                .font(.system(size: 11.4))
                .foregroundStyle(p.ink)
                .lineLimit(1)
        }
        if !record.isERPOutbound {
            Text("参考3天·等催报出即可")
                .font(.system(size: 10.1))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)
        } else if !record.effectiveMPN.isEmpty {
            let qtyPart = record.effectiveNetOutboundQty.map { " · 净出\($0)" } ?? ""
            Text(record.effectiveMPN + qtyPart)
                .font(.system(size: 10.3, design: .monospaced))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func gdvCell(record: SORecord, gdv: GDVSnapshot?, p: Palette) -> some View {
        // Stage 4 A1: Same file-week logic as GDV tab — NEVER red and NEVER green "已对齐" when week's GDV hasn't arrived!
        switch gdv?.matchKind {
        case .matchedByMPN:
            StatusPill(text: "当周GDV已对齐", tone: .green, showDot: true, compact: true)
            Text("周报 \(gdv?.weekLabel ?? "—")")
                .font(.system(size: 10.1, design: .monospaced))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)
        case .mismatchByMPN:
            StatusPill(text: "当周GDV对不上", tone: .red, showDot: true, compact: true)
            Text("见 GDV 页核对补报")
                .font(.system(size: 10.1))
                .foregroundStyle(p.redText)
                .lineLimit(1)
        case .templateError:
            StatusPill(text: "GDV M列报错", tone: .redSolid, showDot: true, compact: true)
        case .weekGDVNotArrived:
            let isFutureWeek = gdv?.note.contains("本周（") == true
            StatusPill(text: isFutureWeek ? "本周GDV未到" : "该周GDV未载入", tone: .grayDashed, compact: true)
            Text("看不到 · 见 GDV 页")
                .font(.system(size: 10.1))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)
        case .noGDVFileLoaded:
            StatusPill(text: "未导GDV周报", tone: .red, compact: true)
        case .notOutboundYet:
            Text("未出库 · 暂无需报")
                .font(.system(size: 10.8))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)
        case .manualDateOnly:
            if let manual = record.gdvReportedDate {
                Text("表内日 \(DateParsing.formatDate(manual))")
                    .font(.system(size: 10.8, design: .monospaced))
                    .foregroundStyle(p.inkSecondary)
                    .lineLimit(1)
            }
            Text("按周汇总 · 见 GDV 页")
                .font(.system(size: 10.1))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)
        case .missingStoreOrMPN, .none:
            Text("按周汇总核对，见 GDV 页")
                .font(.system(size: 10.8))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)
            Text("店面 \(record.effectiveStoreID)")
                .font(.system(size: 10.1, design: .monospaced))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func pplTableCell(record: SORecord, assessment: SOReconciliationAssessment?, p: Palette) -> some View {
        let ppl = record.pplLiveSnapshot
        let mismatch = !(assessment?.pplMismatchReasons.isEmpty ?? true)
        let displayOpty = (ppl.opty?.isEmpty == false ? ppl.opty : nil) ?? (record.pplOpty.isEmpty ? "无 OPTY" : record.pplOpty)
        let displayCust = record.effectivePPLCustomer.isEmpty ? "—" : record.effectivePPLCustomer

        switch ppl.readState {
        case .readOK:
            HStack(spacing: 4) {
                Text(displayCust)
                    .font(.system(size: 11.6, weight: mismatch ? .bold : .semibold))
                    .foregroundStyle(ppl.isCancelledPPL ? p.redText : (mismatch ? p.redText : p.ink))
                    .strikethrough(ppl.isCancelledPPL)
                    .lineLimit(1)
                if ppl.isCancelledPPL {
                    StatusPill(text: "交易失败", tone: .red, compact: true)
                } else if ppl.isForecast == true {
                    StatusPill(text: "预测型", tone: .blue, compact: true)
                } else if let fulfilled = ppl.isFulfilled {
                    StatusPill(text: fulfilled ? "已履单" : "未履单", tone: fulfilled ? .green : .gray, compact: true)
                }
            }
            let mpnQty = [ppl.liveMPN, ppl.liveQuantity.map { "\($0)台" }].compactMap { $0 }.joined(separator: "·")
            let deliveryStr = ppl.liveDeliveryDate.map { "交\(DateParsing.formatShortDate($0))" } ?? ""
            Text([displayOpty, mpnQty, deliveryStr].filter { !$0.isEmpty }.joined(separator: " "))
                .font(.system(size: 10.1, design: .monospaced))
                .foregroundStyle(mismatch ? p.orangeText : p.inkMuted)
                .lineLimit(1)
            if let stage = ppl.stage, !stage.isEmpty {
                Text(ppl.isCancelledPPL ? "已取消·不计入有效PPL" : "阶段：\(stage)")
                    .font(.system(size: 10))
                    .foregroundStyle(ppl.isCancelledPPL ? p.redText : p.inkMuted)
                    .lineLimit(1)
            }
        case .notFoundInSource:
            Text(displayCust)
                .font(.system(size: 11.6, weight: mismatch ? .semibold : .regular))
                .foregroundStyle(mismatch ? p.orangeText : p.ink)
                .lineLimit(1)
            StatusPill(text: "PPL文件未查到", tone: .grayDashed, compact: true)
        case .unavailable(let reason), .loginRequired(let reason):
            Text(displayCust)
                .font(.system(size: 11.6, weight: mismatch ? .semibold : .regular))
                .foregroundStyle(mismatch ? p.orangeText : p.ink)
                .lineLimit(1)
            if ppl.sourceFileName != nil {
                StatusPill(text: "PPL看不到", tone: .grayDashed, compact: true)
                    .help(reason)
            } else {
                Text(displayOpty)
                    .font(.system(size: 10.4, design: .monospaced))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private func etiCell(eti: ETICountdownState, vat: ETILiveSnapshot, p: Palette) -> some View {
        // Items 15 & 16: Dual 30-day deadlines (ERP outbound +30d & Invoice +30d; earlier governs) + daily reminder!
        switch eti {
        case .overdue(let days, let info):
            StatusPill(text: "已超期 \(days) 天 · 每日催", tone: .redSolid, compact: true)
            Text("\(info.effectiveSource.shortLabel) \(DateParsing.formatDate(info.effectiveDeadline))")
                .font(.system(size: 10.1, weight: .semibold, design: .monospaced))
                .foregroundStyle(p.redText)
                .lineLimit(1)
            if let invD = info.invoiceDeadline, info.effectiveSource == .erpOutbound {
                Text("二道(开票+30天) \(DateParsing.formatDate(invD))")
                    .font(.system(size: 9.8, design: .monospaced))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
            }
        case .urgentSoon(let days, let info):
            StatusPill(text: days == 0 ? "今天截止 · 每日催" : "剩 \(days) 天 · 每日催", tone: .red, compact: true)
            Text("\(info.effectiveSource.shortLabel) \(DateParsing.formatDate(info.effectiveDeadline))")
                .font(.system(size: 10.1, weight: .semibold, design: .monospaced))
                .foregroundStyle(p.redText)
                .lineLimit(1)
            if let invD = info.invoiceDeadline, info.effectiveSource == .erpOutbound {
                Text("二道(开票+30天) \(DateParsing.formatDate(invD))")
                    .font(.system(size: 9.8, design: .monospaced))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
            }
        case .activeCountdown(let days, let info):
            StatusPill(text: "剩 \(days) 天 · 每日提醒", tone: .orange, compact: true)
            Text("\(info.effectiveSource.shortLabel) \(DateParsing.formatDate(info.effectiveDeadline))")
                .font(.system(size: 10.1, design: .monospaced))
                .foregroundStyle(p.inkMuted)
                .lineLimit(1)
            if let invD = info.invoiceDeadline, info.effectiveSource == .erpOutbound {
                Text("二道(开票+30天) \(DateParsing.formatDate(invD))")
                    .font(.system(size: 9.8, design: .monospaced))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
            }
        case .uploaded(let uploadDate, _, let late):
            StatusPill(text: late ? "已传(超期)" : "已传 VAT", tone: late ? .orange : .green, compact: true)
            Text("\(DateParsing.formatDate(uploadDate)) 本人上传")
                .font(.system(size: 10.1, design: .monospaced))
                .foregroundStyle(p.inkMuted)
        case .invoicedWithoutDate:
            StatusPill(text: "缺报出/开票日", tone: .orange, compact: true)
            Text("无法算30天")
                .font(.system(size: 10.1))
                .foregroundStyle(p.inkMuted)
        case .notStarted:
            StatusPill(text: "未起算", tone: .gray, compact: true)
        }

        if vat.sourceFileName != nil {
            switch vat.readState {
            case .readOK:
                switch vat.checkKind {
                case .verifiedSuccess:
                    StatusPill(text: "VAT:\(vat.verifyStatusText ?? "查验成功")", tone: .green, showDot: true, compact: true)
                case .unchecked:
                    StatusPill(text: "VAT:\(vat.verifyStatusText ?? "未查验")", tone: .red, showDot: true, compact: true)
                case .verifyFailed:
                    StatusPill(text: "VAT:\(vat.verifyStatusText ?? "查验失败")", tone: .redSolid, showDot: true, compact: true)
                case .unavailable:
                    StatusPill(text: "VAT:看不到", tone: .grayDashed, showDot: true, compact: true)
                case .unknown:
                    StatusPill(text: "VAT:\(vat.verifyStatusText ?? "未知")", tone: .gray, compact: true)
                }
            case .notFoundInSource:
                StatusPill(text: "VAT文件未查到", tone: .grayDashed, compact: true)
            case .unavailable, .loginRequired:
                StatusPill(text: "VAT:看不到", tone: .grayDashed, showDot: true, compact: true)
            }
        }
    }

    @ViewBuilder
    private func emptyDateRangeState(p: Palette) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 38))
                .foregroundStyle(p.accent)
            Text("在「\(activeDateQuery.fullDisplayBadge)」内暂无匹配的 SO 记录")
                .font(.system(size: 15.5, weight: .semibold))
                .tracking(-0.374)
                .foregroundStyle(p.ink)
            if missingDateFieldCount > 0 {
                StatusPill(
                    text: "另有 \(missingDateFieldCount) 条因无\(activeDateQuery.field.missingLabel)未列入",
                    tone: .grayDashed,
                    compact: false
                )
            }
            Text("以上记录并非丢失，而是未填写「\(activeDateQuery.field.missingLabel)」或不在当前所选区间内；点击下方按钮即可恢复全量列表。")
                .font(.system(size: 12))
                .foregroundStyle(p.inkMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
            Button("清除日期筛选，恢复全量列表", action: onClearDateQuery)
                .buttonStyle(.applePrimary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(p.windowBg)
    }

    @ViewBuilder
    private func emptyState(p: Palette) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "tablecells")
                .font(.system(size: 40))
                .foregroundStyle(p.accent.opacity(0.8))
            Text("合规助手已就绪（当前筛选下无记录，绝不编造假数据）")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(p.ink)
            Text("请只读导入您的对账表、助理拉取的 ERP / PPL / VAT 文件与当周苹果 GDV 周报；所有数据仅在本地核对与提醒，绝不改动原文件或任何外部系统。")
                .font(.system(size: 12.5))
                .foregroundStyle(p.inkMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 560)

            HStack(spacing: 10) {
                Button(action: onImportSO) {
                    Label("导入对账表 (.xlsx/.csv)", systemImage: "doc.text")
                }
                .buttonStyle(.applePrimary)

                Button(action: onImportERP) {
                    Label("导入助理 ERP 文件", systemImage: "tray.and.arrow.down")
                }
                .buttonStyle(.appleUtility)

                Button(action: onImportGDV) {
                    Label("导入 GDV 周报 (选周次)", systemImage: "calendar.badge.plus")
                }
                .buttonStyle(.appleUtility)

                Button(action: onAddSO) {
                    Label("手动新增一条 SO", systemImage: "plus")
                }
                .buttonStyle(.appleUtility)
            }

            Divider().frame(maxWidth: 420).overlay(p.border)

            Button(action: onLoadDemo) {
                Label("加载 4 条界面演练行（标记为「演示」，非真实数据，可一键清空）", systemImage: "sparkles")
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)
            .foregroundStyle(p.accent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(p.windowBg)
    }
}

// MARK: - Stage 3 Items 10-13: Weekly GDV Reconciliation View (Selected Week Mon..Thu Real Outbound + E-Col Stock Check)

struct GDVMPNSummaryView: View {
    let gdvDataset: GDVDataset?
    let buckets: [GDVMPNBucket]
    @Binding var selectedWeekDate: Date
    let weekWindow: DateParsing.GDVWeekWindow
    var fileWeekWindow: DateParsing.GDVWeekWindow? = nil
    var isViewingFileWeek: Bool = true
    var onResetToFileWeek: () -> Void = {}
    var activeDateQuery: DateRangeQuery = DateRangeQuery()
    var rangeSummary: GDVRangeSummary? = nil
    var onClearDateQuery: () -> Void = {}
    var sortColumn: GDVSortColumn? = nil
    var sortDirection: SortDirection = .ascending
    var onToggleSort: (GDVSortColumn) -> Void = { _ in }
    var onResetSort: () -> Void = {}
    let onImportGDV: () -> Void
    let onSelectSO: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let p = Palette(colorScheme: colorScheme)

        VStack(spacing: 0) {
            // Top Weekly / Range Control Bar (Stage 4 A1 + Stage 5 custom date range)
            HStack(spacing: 8) {
                if activeDateQuery.isActive {
                    StatusPill(text: "自定义日期段汇总：\(activeDateQuery.rangeLabel)", tone: .blue, icon: "calendar", compact: true)
                    if let rs = rangeSummary {
                        if !rs.coveredWeeks.isEmpty {
                            let cov = rs.coveredWeeks.prefix(2).map(\.shortLabel).joined(separator: "、")
                            StatusPill(text: "已含周报：\(cov)", tone: .green, compact: true)
                        }
                        if !rs.missingGDVWeeks.isEmpty {
                            let miss = rs.missingGDVWeeks.prefix(2).map(\.shortLabel).joined(separator: "、")
                            StatusPill(text: "缺周报：\(miss)（本周GDV未到·不标红）", tone: .grayDashed, compact: true)
                        }
                    }
                    Button("恢复默认文件周", action: onClearDateQuery)
                        .buttonStyle(.appleUtility)
                        .controlSize(.mini)
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                            .foregroundStyle(p.accent)
                        Text("查看周次：")
                            .font(.system(size: 11.6, weight: .semibold))
                            .foregroundStyle(p.ink)
                        DatePicker("", selection: $selectedWeekDate, displayedComponents: [.date])
                            .labelsHidden()
                            .datePickerStyle(.field)
                            .environment(\.locale, Locale(identifier: "zh_CN"))
                            .frame(width: 110)
                    }

                    StatusPill(text: weekWindow.label, tone: .blue, compact: true)

                    if let gdv = gdvDataset {
                        if let fw = fileWeekWindow {
                            StatusPill(text: "文件所属周：\(fw.shortLabel)（\(gdv.rows.count)行）", tone: isViewingFileWeek ? .green : .gray, compact: true)
                        } else {
                            StatusPill(text: "\(gdv.sheetName)（\(gdv.rows.count)行）", tone: .gray, compact: true)
                        }
                        if !isViewingFileWeek {
                            StatusPill(text: "本周GDV未到（不标红）", tone: .grayDashed, compact: true)
                            Button("回到文件所属周", action: onResetToFileWeek)
                                .buttonStyle(.applePrimary)
                                .controlSize(.mini)
                        }
                    } else {
                        StatusPill(text: "尚未导入 GDV 周报", tone: .orange, compact: true)
                    }
                }

                if let activeCol = sortColumn {
                    StatusPill(text: "排序：\(gdvColumnTitle(activeCol)) \(sortDirection.arrowSymbol)", tone: .blue, compact: true)
                    Button("默认排序", action: onResetSort)
                        .buttonStyle(.appleUtility)
                        .controlSize(.mini)
                }

                Spacer()

                Button(action: onImportGDV) {
                    Label("导入GDV / 模板 / 手工", systemImage: "calendar.badge.plus")
                }
                .buttonStyle(.appleUtility)
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(p.stripBg)
            .overlay(alignment: .bottom) { Rectangle().fill(p.border).frame(height: 1) }

            if buckets.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "chart.bar.doc.horizontal")
                        .font(.system(size: 38))
                        .foregroundStyle(p.accent.opacity(0.8))
                    Text("所选周（\(weekWindow.label)）暂无 ERP 出库或 GDV 记录")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text("已载入的 GDV 周报归属 \(fileWeekWindow?.shortLabel ?? "未导入")；可点「回到文件所属周」查看该周报，或点「导入GDV」为本周导入/手工录入。")
                        .font(.system(size: 12.2))
                        .foregroundStyle(p.inkMuted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 560)
                    HStack(spacing: 10) {
                        if gdvDataset != nil && !isViewingFileWeek {
                            Button("回到文件所属周", action: onResetToFileWeek)
                                .buttonStyle(.appleUtility)
                        }
                        Button(action: onImportGDV) {
                            Label("导入苹果 GDV 周报 / 模板 / 手工", systemImage: "calendar.badge.plus")
                        }
                        .buttonStyle(.applePrimary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(p.windowBg)
            } else {
                ScrollView([.horizontal, .vertical]) {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ForEach(buckets) { b in
                                gdvBucketRow(b, p: p)
                                    .id(b.id)
                            }
                        } header: {
                            HStack(spacing: 0) {
                                gdvHeader("店面ID (A)", .storeID, 92, p)
                                gdvHeader("Apple MPN (B)", .mpn, 146, p)
                                gdvHeader("GDV已售(C)", .sold, 88, p)
                                gdvHeader("GDV退货(D)", .returns, 88, p)
                                gdvHeader("GDV净售(C−D)", .netSold, 108, p)
                                gdvHeader(activeDateQuery.isActive ? "区间ERP真出库" : "当周ERP真出库", .erpRealOutbound, 122, p)
                                gdvHeader(activeDateQuery.isActive ? "区间售出比对" : "当周售出比对", .soldStatus, 136, p)
                                gdvHeader("GDV库存(E)", .gdvStock, 96, p)
                                gdvHeader("ERP累计结余", .erpStockBalance, 104, p)
                                gdvHeader("库存比对状态", .stockStatus, 142, p)
                                gdvHeader("类型(L)", .customerType, 76, p)
                                gdvHeader("错误(M)", .errorMessage, 114, p)
                                gdvHeader("出库日 / 周次", .latestDate, 116, p)
                                gdvHeader("关联 SO", .relatedSO, 152, p)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(p.tableHeaderBg)
                            .overlay(alignment: .bottom) { Rectangle().fill(p.borderStrong).frame(height: 1) }
                        }
                    }
                    .frame(minWidth: 1700, alignment: .leading)
                }
                .background(p.windowBg)
            }
        }
    }

    private func gdvHeader(_ text: String, _ column: GDVSortColumn, _ width: CGFloat, _ p: Palette) -> some View {
        let isActive = (sortColumn == column)
        return Button {
            onToggleSort(column)
        } label: {
            HStack(spacing: 3) {
                Text(text)
                    .font(.system(size: 11.2, weight: .semibold))
                    .foregroundStyle(isActive ? p.accent : p.inkMuted)
                    .lineLimit(1)
                if isActive {
                    Text(sortDirection.arrowSymbol)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(p.accent)
                } else {
                    Text("⇅")
                        .font(.system(size: 9))
                        .foregroundStyle(p.inkMuted.opacity(0.45))
                }
            }
            .frame(width: width, alignment: .leading)
            .padding(.trailing, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("点击按「\(text)」升序 / 降序排列（仅改显示顺序）")
    }

    private func gdvColumnTitle(_ col: GDVSortColumn) -> String {
        switch col {
        case .storeID: return "店面ID"
        case .mpn: return "Apple MPN"
        case .sold: return "GDV已售"
        case .returns: return "GDV退货"
        case .netSold: return "GDV净售(C−D)"
        case .erpRealOutbound: return "当周ERP真出库"
        case .soldStatus: return "售出比对"
        case .gdvStock: return "GDV库存(E)"
        case .erpStockBalance: return "ERP累计结余"
        case .stockStatus: return "库存比对"
        case .customerType: return "类型(L)"
        case .errorMessage: return "错误(M)"
        case .latestDate: return "出库日/周次"
        case .relatedSO: return "关联SO"
        }
    }

    @ViewBuilder
    private func gdvBucketRow(_ b: GDVMPNBucket, p: Palette) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text(b.storeID)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(p.ink)
                .frame(width: 92, alignment: .leading).padding(.trailing, 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(b.mpn)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(p.ink)
                if b.status == .gdvFileNotArrived {
                    Text("所选周尚无GDV文件")
                        .font(.system(size: 10))
                        .foregroundStyle(p.inkMuted)
                } else if b.gdvRowNumbers.count > 1 {
                    Text("Simple \(b.gdvRowNumbers.count)行合并 (第\(b.gdvRowNumbers.map(String.init).joined(separator: "/"))行)")
                        .font(.system(size: 10))
                        .foregroundStyle(p.inkMuted)
                } else if let first = b.gdvRowNumbers.first {
                    Text("Simple 第\(first)行")
                        .font(.system(size: 10))
                        .foregroundStyle(p.inkMuted)
                } else {
                    Text("GDV表无该MPN行")
                        .font(.system(size: 10))
                        .foregroundStyle(p.redText)
                }
            }
            .frame(width: 146, alignment: .leading).padding(.trailing, 8)

            Text(b.status == .gdvFileNotArrived ? "—" : "\(b.gdvSoldTotal)")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(p.inkSecondary)
                .frame(width: 88, alignment: .leading).padding(.trailing, 8)

            Text(b.status == .gdvFileNotArrived ? "—" : "\(b.gdvReturnTotal)")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(p.inkSecondary)
                .frame(width: 88, alignment: .leading).padding(.trailing, 8)

            Text(b.status == .gdvFileNotArrived ? "—" : "\(b.gdvNetSold)")
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(b.status == .gdvFileNotArrived ? p.inkMuted : (b.isSoldRedAlert ? p.redText : p.greenText))
                .frame(width: 108, alignment: .leading).padding(.trailing, 8)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(b.erpNetOutbound)")
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(p.ink)
                if b.excludedFakeOutboundQty > 0 {
                    Text("已排除假出库 \(b.excludedFakeOutboundQty)")
                        .font(.system(size: 9.8))
                        .foregroundStyle(p.taohuoText)
                }
            }
            .frame(width: 122, alignment: .leading).padding(.trailing, 8)

            Group {
                switch b.status {
                case .matched:
                    StatusPill(text: "当周净售一致", tone: .green, showDot: true, compact: true)
                case .unreportedOrShort:
                    StatusPill(text: "当周少报 \(abs(b.delta)) 台", tone: .red, showDot: true, compact: true)
                case .overReportedOrDiff:
                    StatusPill(text: "当周多报 +\(b.delta) 台", tone: .red, showDot: true, compact: true)
                case .templateError:
                    StatusPill(text: "M列校验报错", tone: .redSolid, showDot: true, compact: true)
                case .noERPOutbound:
                    StatusPill(text: "当周无真出库", tone: .gray, compact: true)
                case .gdvFileNotArrived:
                    StatusPill(text: "本周GDV未到", tone: .grayDashed, compact: true)
                }
            }
            .frame(width: 136, alignment: .leading).padding(.trailing, 8)

            // Item 11: Col E Stock Check
            Text(b.gdvStockTotal.map(String.init) ?? "—")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(b.isStockRedAlert ? p.redText : p.ink)
                .frame(width: 96, alignment: .leading).padding(.trailing, 8)

            Text(b.erpCumulativeStockBalance.map(String.init) ?? "看不到")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(b.erpCumulativeStockBalance == nil ? p.inkMuted : p.ink)
                .frame(width: 104, alignment: .leading).padding(.trailing, 8)

            Group {
                switch b.stockStatus {
                case .matched:
                    StatusPill(text: "E列库存一致", tone: .green, showDot: true, compact: true)
                case .mismatch:
                    let diff = b.stockDelta ?? 0
                    let sign = diff > 0 ? "+\(diff)" : "\(diff)"
                    StatusPill(text: "库存差 \(sign) 台", tone: .red, showDot: true, compact: true)
                case .erpStockUnavailable:
                    StatusPill(text: "ERP结余看不到", tone: .grayDashed, compact: true)
                case .gdvStockMissing:
                    StatusPill(text: "GDV缺E列库存", tone: .orange, compact: true)
                case .gdvFileNotArrived:
                    StatusPill(text: "本周GDV未到", tone: .grayDashed, compact: true)
                }
            }
            .frame(width: 142, alignment: .leading).padding(.trailing, 8)

            Text(b.customerTypes.isEmpty ? "—" : b.customerTypes.joined(separator: ", "))
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(p.inkSecondary)
                .frame(width: 76, alignment: .leading).padding(.trailing, 8)

            Text(b.errorMessages.isEmpty ? "无误" : b.errorMessages.joined(separator: "; "))
                .font(.system(size: 11.5))
                .foregroundStyle(b.errorMessages.isEmpty ? p.inkMuted : p.redText)
                .frame(width: 114, alignment: .leading).padding(.trailing, 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(b.latestERPOutboundDate.map { DateParsing.formatDate($0) } ?? "当周无出库")
                    .font(.system(size: 11.2, design: .monospaced))
                    .foregroundStyle(b.latestERPOutboundDate == nil ? p.inkMuted : p.ink)
                Text(b.weekMondayDate.map { DateParsing.gdvWeekWindow(containing: $0).shortLabel } ?? weekWindow.shortLabel)
                    .font(.system(size: 9.8, design: .monospaced))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
            }
            .frame(width: 116, alignment: .leading).padding(.trailing, 8)

            HStack(spacing: 4) {
                if b.relatedSONumbers.isEmpty {
                    Text("—").font(.system(size: 11.5)).foregroundStyle(p.inkMuted)
                } else {
                    ForEach(b.relatedSONumbers.prefix(2), id: \.self) { so in
                        Button(so) { onSelectSO(so) }
                            .buttonStyle(.appleUtility)
                            .controlSize(.mini)
                    }
                    if b.relatedSONumbers.count > 2 {
                        Text("+\(b.relatedSONumbers.count - 2)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(p.inkMuted)
                    }
                }
            }
            .frame(width: 152, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(b.isRedAlert ? p.redRowWash : p.windowBg)
        .overlay(alignment: .leading) {
            Rectangle().fill(b.isRedAlert ? p.redSolid : .clear).frame(width: 3.5)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(p.border).frame(height: 1)
        }
    }
}

// MARK: - Stage 3 Items 8, 18, 19: PPL Active & Forecast View (Shows Forecast PPLs, Hides Unclaimed Historical PPLs)

struct PPLOverviewView: View {
    let pplDataset: PPLDataset?
    let overview: PPLOverviewResult
    let searchText: String
    let onImportPPL: () -> Void
    let onSelectSO: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let p = Palette(colorScheme: colorScheme)
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let forecast = overview.forecastRecords.filter { rec in
            q.isEmpty || [rec.opty, rec.opportunityName ?? "", rec.customer, rec.stage].joined(separator: " ").lowercased().contains(q)
        }
        let active = overview.claimedActive.filter { item in
            q.isEmpty || [item.record.opty, item.record.customer, item.record.mpn, item.record.stage, item.matchedSONumbers.joined(separator: " ")].joined(separator: " ").lowercased().contains(q)
        }
        let cancelled = overview.claimedCancelled.filter { item in
            q.isEmpty || [item.record.opty, item.record.customer, item.record.mpn, item.matchedSONumbers.joined(separator: " ")].joined(separator: " ").lowercased().contains(q)
        }

        VStack(spacing: 0) {
            // Header summary bar
            HStack(spacing: 10) {
                if let ds = pplDataset {
                    Text("PPL 文件：\(ds.fileName)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.ink)
                } else {
                    Text("尚未导入 PPL 文件")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.inkMuted)
                }
                StatusPill(text: "预测型 PPL：\(overview.forecastRecords.count) 条（取消正常）", tone: .blue, compact: true)
                StatusPill(text: "已认领有效：\(overview.claimedActive.count) 条", tone: .green, compact: true)
                StatusPill(text: "已取消/交易失败：\(overview.claimedCancelled.count) 条（不计有效）", tone: .red, compact: true)
                Spacer()
                StatusPill(text: "已自动隐藏 \(overview.hiddenHistoricalUnclaimedCount) 条历史未认领 PPL", tone: .grayDashed, compact: true)
                Button(action: onImportPPL) {
                    Label("重新导入PPL", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.appleUtility)
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(p.stripBg)
            .overlay(alignment: .bottom) { Rectangle().fill(p.border).frame(height: 1) }

            if pplDataset == nil {
                VStack(spacing: 14) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 38))
                        .foregroundStyle(p.accent.opacity(0.8))
                    Text("尚未载入助理导出的 PPL 文件")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Button(action: onImportPPL) {
                        Label("导入 PPL 文件 (.json/.xlsx/.csv)", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.applePrimary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(p.windowBg)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // 1. Forecast PPLs (Item 18: e.g. 办公用品 / no product lines -> shown, cancellation is normal)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("一、预测型 PPL（共 \(forecast.count) 条 · 无产品行 / 办公用品预测单，后期取消属正常）")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(p.accent)
                                Spacer()
                            }
                            if forecast.isEmpty {
                                Text("当前 PPL 文件中无预测型记录。")
                                    .font(.system(size: 12))
                                    .foregroundStyle(p.inkMuted)
                            } else {
                                ForEach(forecast) { rec in
                                    HStack(spacing: 12) {
                                        Text(rec.opty)
                                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(p.ink)
                                            .frame(width: 130, alignment: .leading)
                                        Text(rec.opportunityName ?? (rec.customer.isEmpty ? "—" : rec.customer))
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(p.ink)
                                            .frame(width: 240, alignment: .leading)
                                            .lineLimit(1)
                                        if let name = rec.opportunityName, !name.isEmpty, !rec.customer.isEmpty {
                                            Text(rec.customer)
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(p.inkSecondary)
                                                .frame(width: 220, alignment: .leading)
                                                .lineLimit(1)
                                        }
                                        StatusPill(text: "预测型 · 无产品行", tone: .blue, compact: true)
                                        StatusPill(
                                            text: rec.isCancelledOrFailed ? "已取消（正常）" : (rec.stage.isEmpty ? "预测中" : rec.stage),
                                            tone: rec.isCancelledOrFailed ? .gray : .teal,
                                            compact: true
                                        )
                                        Spacer()
                                        Text("厂家报预测用，后期取消不视为异常")
                                            .font(.system(size: 11))
                                            .foregroundStyle(p.inkMuted)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(p.cardBg))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.accentBorder.opacity(0.6), lineWidth: 1))
                                }
                            }
                        }

                        // 2. Claimed Active PPLs (linked to local SOs)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("二、已认领有效 PPL（共 \(active.count) 条 · 已关联本地 SO）")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(p.greenText)
                            if active.isEmpty {
                                Text("暂无匹配到本地 SO 的有效 PPL。")
                                    .font(.system(size: 12))
                                    .foregroundStyle(p.inkMuted)
                            } else {
                                ForEach(active.prefix(80)) { item in
                                    HStack(spacing: 10) {
                                        Text(item.record.opty)
                                            .font(.system(size: 11.8, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(p.ink)
                                            .frame(width: 126, alignment: .leading)
                                        Text(item.record.customer.isEmpty ? "—" : item.record.customer)
                                            .font(.system(size: 11.8))
                                            .foregroundStyle(p.ink)
                                            .frame(width: 240, alignment: .leading)
                                            .lineLimit(1)
                                        Text("\(item.record.mpn.isEmpty ? "—" : item.record.mpn) · \(item.record.quantity.map { "\($0)台" } ?? "—")")
                                            .font(.system(size: 11.2, design: .monospaced))
                                            .foregroundStyle(p.inkSecondary)
                                            .frame(width: 150, alignment: .leading)
                                        Text("交 \(DateParsing.formatDate(item.record.deliveryDate))")
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(p.inkMuted)
                                            .frame(width: 100, alignment: .leading)
                                        StatusPill(text: item.record.stage.isEmpty ? "有效" : item.record.stage, tone: item.record.isFulfilled == true ? .green : .teal, compact: true)
                                        Spacer()
                                        HStack(spacing: 4) {
                                            ForEach(item.matchedSONumbers.prefix(2), id: \.self) { so in
                                                Button(so) { onSelectSO(so) }
                                                    .buttonStyle(.appleUtility)
                                                    .controlSize(.mini)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(p.cardBg))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.border, lineWidth: 1))
                                }
                                if active.count > 80 {
                                    Text("仅展示前 80 条，可通过右上角搜索框按 OPTY / 客户 / SO 号精准筛选（共 \(active.count) 条）。")
                                        .font(.system(size: 11))
                                        .foregroundStyle(p.inkMuted)
                                }
                            }
                        }

                        // 3. Cancelled / Closed Lost PPLs (Item 8: NEVER counted as valid PPL)
                        if !cancelled.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("三、已取消 / 交易失败 PPL（共 \(cancelled.count) 条 · 永不计入有效 PPL，换买家须新建 PPL）")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(p.redText)
                                ForEach(cancelled.prefix(40)) { item in
                                    HStack(spacing: 10) {
                                        Text(item.record.opty)
                                            .font(.system(size: 11.8, design: .monospaced))
                                            .foregroundStyle(p.inkMuted)
                                            .strikethrough()
                                            .frame(width: 126, alignment: .leading)
                                        Text(item.record.customer.isEmpty ? "—" : item.record.customer)
                                            .font(.system(size: 11.8))
                                            .foregroundStyle(p.inkMuted)
                                            .strikethrough()
                                            .frame(width: 240, alignment: .leading)
                                            .lineLimit(1)
                                        StatusPill(text: "交易失败 · 永不计入有效PPL", tone: .red, compact: true)
                                        Spacer()
                                        ForEach(item.matchedSONumbers.prefix(2), id: \.self) { so in
                                            Button(so) { onSelectSO(so) }
                                                .buttonStyle(.appleUtility)
                                                .controlSize(.mini)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(p.stripBg))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.redBorder.opacity(0.5), lineWidth: 1))
                                }
                            }
                        }

                        // Explicit transparent footer noting Item 19
                        Text("注：根据规则，历史未认领 PPL（共 \(overview.hiddenHistoricalUnclaimedCount) 条，未关联本地 SO 且非预测型）已自动隐藏不显示。")
                            .font(.system(size: 11.2))
                            .foregroundStyle(p.inkMuted)
                            .padding(.top, 4)
                    }
                    .padding(14)
                }
                .background(p.windowBg)
            }
        }
    }
}
