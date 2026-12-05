import SwiftUI
import AppKit

struct SODetailInspectorView: View {
    let record: SORecord
    let assessment: SOReconciliationAssessment
    var erpDatasetCount: Int = 0
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var copiedToast = false

    var body: some View {
        let p = Palette(colorScheme: colorScheme)

        VStack(spacing: 0) {
            // Inspector Header
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(record.displayIdentifier)
                            .font(.system(size: 15.5, weight: .semibold, design: .monospaced))
                            .tracking(-0.374)
                            .foregroundStyle(p.ink)
                            .textSelection(.enabled)
                        statusTierPill(assessment.statusTier)
                        routePill(assessment.route)
                        if record.isDemoRow {
                            StatusPill(text: "演示行", tone: .blue, compact: true)
                        } else if record.isTemplateRow {
                            StatusPill(text: "模板示例", tone: .gray, compact: true)
                        }
                    }
                    let extraMeta: String = {
                        var parts = ["下单日：\(DateParsing.formatDate(record.orderDate))"]
                        if let ord = record.orderNumber, !ord.isEmpty, ord != record.displayIdentifier {
                            parts.append("订单编号：\(ord)")
                        }
                        if let prod = record.productDetails, !prod.isEmpty {
                            parts.append("商品：\(prod)")
                        }
                        parts.append("四条线原始字段全部摊开，方便您亲自核对")
                        return parts.joined(separator: " · ")
                    }()
                    Text(extraMeta)
                        .font(.system(size: 11.2))
                        .foregroundStyle(p.inkMuted)
                        .lineLimit(2)
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(p.inkSecondary)
                        .frame(width: 24, height: 24)
                        .background(RoundedRectangle(cornerRadius: 8).fill(p.elevatedBg))
                }
                .buttonStyle(.plain)
                .help("关闭详情面板")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(p.cardBg)
            .overlay(alignment: .bottom) { Rectangle().fill(p.border).frame(height: 1) }

            // Scrollable Body
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    // 0. Item 5: Invoice Anchor Questions (Ask the user what's going on!)
                    if !assessment.invoiceAnchorQuestions.isEmpty {
                        invoiceInquiryCard(p: p)
                    }

                    // 1. Action Checklist
                    actionChecklistCard(p: p)

                    // 2. Per-SO 4-Node Reminder Progress
                    reminderProgressCard(p: p)

                    // 3. Four-Party Customer Comparison
                    fourPartyComparisonCard(p: p)

                    // 4. Four-Line Raw Value Cards (2x2 Grid)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        erpRawCard(p: p)
                        gdvRawCard(p: p)
                        pplRawCard(p: p)
                        etiRawCard(p: p)
                    }

                    // 5. Manual Notes if present
                    if !record.manualStatusNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("表内备注 / 状态")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(p.inkSecondary)
                            Text(record.manualStatusNote)
                                .font(.system(size: 12))
                                .foregroundStyle(p.ink)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 8).fill(p.cardBg))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.border, lineWidth: 1))
                    }
                }
                .padding(14)
            }
            .background(p.stripBg)

            // Footer Bar
            HStack {
                Text("注：GDV表无SO号与日期，按「店面ID+MPN」当周比对 · 本地修改绝不改原表")
                    .font(.system(size: 11))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
                Spacer()
                if copiedToast {
                    Text("已复制核对摘要")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(p.greenText)
                }
                Button("复制核对摘要") {
                    copySummary()
                }
                .buttonStyle(.appleUtility)
                .controlSize(.small)

                Button("编辑本地字段") {
                    onEdit()
                }
                .buttonStyle(.applePrimary)
                .controlSize(.small)

                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.appleUtility)
                .controlSize(.small)
                .help("从合规助手本地列表中删除（不影响原 Excel）")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(p.cardBg)
            .overlay(alignment: .top) { Rectangle().fill(p.border).frame(height: 1) }
        }
    }

    // MARK: - Subsections

    @ViewBuilder
    private func invoiceInquiryCard(p: Palette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("发票锚点核对 · 请您确认怎么回事", systemImage: "questionmark.circle.fill")
                    .font(.system(size: 12.2, weight: .semibold))
                    .foregroundStyle(p.redText)
                Spacer()
                Text("发票已开，ERP/PPL 须有体现")
                    .font(.system(size: 10.5))
                    .foregroundStyle(p.redText.opacity(0.85))
            }
            ForEach(Array(assessment.invoiceAnchorQuestions.enumerated()), id: \.offset) { idx, question in
                HStack(alignment: .top, spacing: 6) {
                    Text("问\(idx + 1)：")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(p.redText)
                    Text(question)
                        .font(.system(size: 11.8, weight: .medium))
                        .foregroundStyle(p.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(p.redBg))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.redSolid, lineWidth: 1.5))
    }

    @ViewBuilder
    private func actionChecklistCard(p: Palette) -> some View {
        let hasProblems = !assessment.issues.isEmpty
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(hasProblems ? "下一步建议核对（\(assessment.issues.count) 项待处理）" : "核对结论")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(hasProblems ? p.redText : p.greenText)
                Spacer()
                Text("仅提醒，软件不替您做决定、不自动改单")
                    .font(.system(size: 10.5))
                    .foregroundStyle(p.inkMuted)
            }
            if assessment.issues.isEmpty {
                Text(assessment.nextActionText)
                    .font(.system(size: 12))
                    .foregroundStyle(p.inkSecondary)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(assessment.issues.enumerated()), id: \.element.id) { idx, issue in
                        HStack(alignment: .top, spacing: 6) {
                            Text("\(idx + 1).")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(issue.severity == .critical ? p.redText : p.orangeText)
                            Text("【\(issue.title)】\(issue.detail)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(p.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(hasProblems ? p.redBg : p.greenBg))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(hasProblems ? p.redBorder : p.greenBorder, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func reminderProgressCard(p: Palette) -> some View {
        let prog = assessment.reminderProgress
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Label("本单提醒触发进度（打开置顶标红 + Mac 系统通知）", systemImage: "bell.badge.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(p.ink)
                Spacer()
                Text("只催不自动改")
                    .font(.system(size: 10.5))
                    .foregroundStyle(p.inkMuted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                reminderNodeCell(title: "VAT 每日提醒", status: prog.vatDaily, p: p)
                reminderNodeCell(title: "ERP报出+30天", status: prog.erpThirtyDay, p: p)
                reminderNodeCell(title: "开票+30天(二道)", status: prog.invoiceThirtyDay, p: p)
                reminderNodeCell(title: "GDV 周四截止", status: prog.gdvThursday, p: p)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(p.cardBg))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.border, lineWidth: 1))
    }

    @ViewBuilder
    private func reminderNodeCell(title: String, status: ReminderNodeStatus, p: Palette) -> some View {
        let (prefix, detail, fg, bg, border): (String, String, Color, Color, Color) = {
            switch status {
            case .notApplicable:
                return ("", "暂未触发", p.inkMuted, p.stripBg, p.border)
            case .upcoming(let d):
                return ("", d, p.inkSecondary, p.stripBg, p.border)
            case .passed(let d):
                return ("✓ ", d, p.greenText, p.greenBg, p.greenBorder)
            case .firingNow(let d):
                return ("🔔 ", d, p.redText, p.redBg, p.redBorder)
            }
        }()

        VStack(alignment: .leading, spacing: 2) {
            Text(prefix + title)
                .font(.system(size: 10.8, weight: .semibold))
                .foregroundStyle(fg)
                .lineLimit(1)
            Text(detail)
                .font(.system(size: 10))
                .foregroundStyle(status == .notApplicable ? p.inkMuted : fg.opacity(0.9))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 8).fill(bg))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(border, lineWidth: 1))
    }

    @ViewBuilder
    private func fourPartyComparisonCard(p: Palette) -> some View {
        let hasMismatch = !assessment.pplMismatchReasons.isEmpty
        VStack(alignment: .leading, spacing: 6) {
            Text("四方客户名横向核对（套货差异一眼看清）")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(hasMismatch ? p.orangeText : p.inkSecondary)

            HStack(spacing: 6) {
                customerBox(label: "PPL 客户（与表格一致）", value: record.effectivePPLCustomer, highlight: hasMismatch ? p.orangeText : p.ink, p: p)
                customerBox(label: "ERP 报出客户", value: record.effectiveERPReportedCustomer, highlight: p.ink, p: p)
                customerBox(label: "真实买家", value: record.realBuyer, highlight: p.accent, p: p)
                customerBox(label: "发票抬头", value: record.invoiceTitle, highlight: hasMismatch ? p.orangeText : p.ink, p: p)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(hasMismatch ? p.orangeBg : p.cardBg))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(hasMismatch ? p.orangeBorder : p.border, lineWidth: 1))
    }

    private func customerBox(label: String, value: String, highlight: Color, p: Palette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(p.inkMuted)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(value.isEmpty ? p.inkMuted : highlight)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 8).fill(p.windowBg))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.border, lineWidth: 1))
    }

    // MARK: - Four-Line Raw Value Cards

    @ViewBuilder
    private func erpRawCard(p: Palette) -> some View {
        let snap = record.erpSnapshot
        let badge: (String, PillTone) = {
            switch snap.readState {
            case .readOK:
                return (snap.matchedBy.map { "已对上·\($0)" } ?? "已对上", .green)
            case .notFoundInSource:
                return ("本行未对上", .grayDashed)
            case .unavailable, .loginRequired:
                return ("看不到", .grayDashed)
            }
        }()

        let sourceDesc: String = {
            guard let file = snap.sourceFileName else { return "未载入助理 ERP 文件（看不到）" }
            let totalPart = erpDatasetCount > 0 ? "（文件共\(erpDatasetCount)条）" : ""
            if snap.readState == .notFoundInSource {
                return "\(file)\(totalPart) · 本行在ERP文件中未对上"
            }
            return "\(file)\(totalPart)"
        }()

        rawCardShell(title: "① ERP（管家婆 · 助理拉取文件）", badgeText: badge.0, badgeTone: badge.1, dashed: snap.readState.isUnavailable, danger: false, p: p) {
            KeyValueRow(key: "数据来源", value: sourceDesc, valueColor: snap.sourceFileName == nil ? p.inkMuted : p.inkSecondary, italic: snap.sourceFileName == nil)
            KeyValueRow(key: "出库单号", value: displayOrPlaceholder(record.effectiveOutboundNumber, state: snap.readState), monospaced: !record.effectiveOutboundNumber.isEmpty)
            KeyValueRow(key: "店面ID / MPN", value: storeMPNDisplay(), monospaced: true)
            KeyValueRow(key: "入库状态 / 日期", value: record.isERPInbound ? "已入库 · \(DateParsing.formatDate(record.effectiveInboundDate))" : (snap.readState == .readOK ? "未入库" : "未入库 / 未填"))
            KeyValueRow(key: "报出状态（二值）", value: assessment.erpOutboundReferenceNote, valueColor: record.isERPOutbound ? p.greenText : p.inkSecondary)
            KeyValueRow(key: "ERP 净出库 / 客户", value: erpQtyCustomerDisplay())
            if let by = snap.matchedBy, snap.readState == .readOK {
                KeyValueRow(key: "ERP 匹配口径", value: "按 \(by) 匹配（ERP无SO号）", valueColor: p.greenText)
            }
        }
    }

    @ViewBuilder
    private func gdvRawCard(p: Palette) -> some View {
        let g = assessment.gdvSnapshot
        let badge: (String, PillTone) = {
            switch g.matchKind {
            case .matchedByMPN: return ("净售已对上", .green)
            case .mismatchByMPN: return ("净售对不上", .red)
            case .templateError: return ("M列报错", .red)
            case .noGDVFileLoaded: return ("未导周报", .red)
            case .weekGDVNotArrived:
                return (g.note.contains("本周（") ? "本周GDV未到" : "该周无GDV", .grayDashed)
            case .missingStoreOrMPN: return ("按周汇总", .gray)
            case .manualDateOnly: return ("仅手工日", .green)
            case .notOutboundYet: return ("未出库", .gray)
            }
        }()

        rawCardShell(title: "② GDV（苹果周报 · Simple表）", badgeText: badge.0, badgeTone: badge.1, dashed: g.matchKind == .weekGDVNotArrived, danger: g.isRedAlert, p: p) {
            let shortGDVName = g.sourceFileName.map { name -> String in
                if name.count > 34 {
                    return "\(name.prefix(18))…\(name.suffix(13))"
                }
                return name
            }
            KeyValueRow(key: "周报与周次", value: shortGDVName.map { "\($0)（\(g.weekLabel ?? "—")）" } ?? "尚未导入苹果 GDV 周报")
            KeyValueRow(key: "匹配键 (A+B列)", value: storeMPNDisplay(), monospaced: true)
            if let net = g.gdvNetSold, let sold = g.gdvSoldTotal, let ret = g.gdvReturnTotal {
                KeyValueRow(key: "GDV 净售 (C−D)", value: "已售 \(sold) − 退货 \(ret) = 净售 \(net) 台", valueColor: g.isRedAlert ? p.redText : p.greenText)
            } else if g.matchKind == .weekGDVNotArrived {
                KeyValueRow(key: "周次核对说明", value: g.note, valueColor: p.inkMuted)
            } else if g.matchKind == .missingStoreOrMPN {
                KeyValueRow(key: "核对说明", value: "按周汇总核对（无SO号/日期），请见顶部 GDV 页", valueColor: p.inkMuted)
            } else {
                KeyValueRow(key: "GDV 净售 (C−D)", value: "无周报匹配记录", valueColor: g.isRedAlert ? p.redText : p.inkMuted)
            }
            if let erpNet = g.erpBucketNetOutbound {
                let diff = (g.gdvNetSold ?? 0) - erpNet
                KeyValueRow(key: "对比当周 ERP", value: "ERP 净出库 \(erpNet) 台（差额 \(diff >= 0 ? "+\(diff)" : "\(diff)")）", valueColor: diff == 0 ? p.greenText : p.redText)
            }
            KeyValueRow(key: "库存(E) / 类型(L)", value: gdvStockTypeDisplay(g))
            KeyValueRow(key: "M列错误 / 截止", value: g.templateErrors.isEmpty ? "M列无误 · 出库当周周四截止" : "M列报错：\(g.templateErrors.joined(separator: "; "))", valueColor: g.isRedAlert ? p.redText : p.inkSecondary)
        }
    }

    @ViewBuilder
    private func pplRawCard(p: Palette) -> some View {
        let ppl = record.pplLiveSnapshot
        let hasMismatch = !assessment.pplMismatchReasons.isEmpty
        let badge: (String, PillTone) = {
            switch ppl.readState {
            case .readOK:
                if ppl.isCancelledPPL { return ("已取消·交易失败", .red) }
                if ppl.isForecast == true { return ("预测型PPL", .blue) }
                return hasMismatch ? ("对不上 · 标红", .red) : ("文件已读", .green)
            case .notFoundInSource: return ("文件未查到", .grayDashed)
            case .unavailable, .loginRequired: return ("看不到", .grayDashed)
            }
        }()

        rawCardShell(
            title: "③ PPL（伙伴门户 · 助理文件）",
            badgeText: badge.0,
            badgeTone: badge.1,
            dashed: ppl.readState.isUnavailable,
            danger: hasMismatch,
            p: p
        ) {
            let sourceText: String = {
                if let file = ppl.sourceFileName {
                    if let by = ppl.matchedBy { return "\(file)（按 \(by)）" }
                    return file
                }
                return "未载入助理 PPL 文件（看不到）"
            }()
            KeyValueRow(key: "数据来源", value: sourceText, valueColor: ppl.sourceFileName == nil ? p.inkMuted : p.inkSecondary, italic: ppl.sourceFileName == nil)

            let optyText = (ppl.opty?.isEmpty == false ? ppl.opty : nil) ?? (record.pplOpty.isEmpty ? "—" : record.pplOpty)
            KeyValueRow(key: "OPTY 编号", value: optyText, monospaced: optyText != "—")

            switch ppl.readState {
            case .readOK:
                KeyValueRow(key: "PPL 建单客户", value: ppl.liveCustomer ?? "—", valueColor: hasMismatch ? p.redText : p.ink)
                let mpnQty = "\(ppl.liveMPN ?? "—") · \(ppl.liveQuantity.map { "\($0) 台" } ?? "数量未填")"
                KeyValueRow(key: "MPN / 数量", value: mpnQty, valueColor: hasMismatch ? p.orangeText : p.ink, monospaced: true)
                KeyValueRow(key: "客户交付日期", value: DateParsing.formatDate(ppl.liveDeliveryDate), monospaced: ppl.liveDeliveryDate != nil)
                let fulfilledStr = ppl.isCancelledPPL ? "交易失败（永不计入有效PPL）" : (ppl.isFulfilled.map { $0 ? "已履单" : "未履单" } ?? "履单未知")
                let stageStr = (ppl.isCancelledPPL ? "" : (ppl.stage.map { " · \($0)" } ?? ""))
                KeyValueRow(key: "履单 / 阶段", value: fulfilledStr + stageStr, valueColor: ppl.isCancelledPPL ? p.redText : (ppl.isFulfilled == true ? p.greenText : p.inkSecondary))
                if let suggested = assessment.suggestedPPLTarget, !suggested.isEmpty {
                    let hint = record.invoiceTitle.isEmpty ? "取消旧单+新建" : "按发票抬头 · 取消旧单+新建"
                    KeyValueRow(key: "建议新建PPL", value: "\(suggested)（\(hint)）", valueColor: p.orangeText)
                }
            case .notFoundInSource:
                KeyValueRow(key: "建单客户(本地表)", value: record.pplInitialCustomer.isEmpty ? "—" : record.pplInitialCustomer, valueColor: hasMismatch ? p.orangeText : p.ink)
                KeyValueRow(key: "PPL 核对结果", value: "助理 PPL 文件中未查到此 OPTY/客户+MPN+数量（绝不编造）", valueColor: p.inkMuted, italic: true)
                KeyValueRow(key: "建议新建PPL", value: assessment.suggestedPPLTarget.map { "\($0)（取消旧单+新建）" } ?? "—", valueColor: p.orangeText)
            case .unavailable(let reason), .loginRequired(let reason):
                KeyValueRow(key: "建单客户(本地表)", value: record.pplInitialCustomer.isEmpty ? "—" : record.pplInitialCustomer, valueColor: hasMismatch ? p.orangeText : p.ink)
                KeyValueRow(key: "建议新建PPL", value: assessment.suggestedPPLTarget.map { "\($0)（取消旧单+新建）" } ?? "—", valueColor: p.orangeText)
                KeyValueRow(key: "PPL 数据状态", value: "看不到：\(reason)", valueColor: p.inkMuted, italic: true)
                KeyValueRow(key: "操作规则", value: "换买家不是改客户名：取消旧PPL（成交易失败）+ 给新买家新建PPL")
            }
        }
    }

    @ViewBuilder
    private func etiRawCard(p: Palette) -> some View {
        let eti = assessment.etiCountdown
        let vat = record.etiLiveSnapshot
        let isVatRed = (vat.readState == .readOK) && (vat.checkKind == .unchecked || vat.checkKind == .verifyFailed)
        let badge: (String, PillTone) = {
            if vat.readState == .readOK {
                switch vat.checkKind {
                case .verifyFailed: return ("VAT查验失败", .redSolid)
                case .unchecked: return ("VAT未查验", .red)
                case .verifiedSuccess: return ("VAT查验成功", .green)
                case .unavailable: return ("看不到", .grayDashed)
                case .unknown: break
                }
            }
            if vat.readState.isUnavailable && vat.sourceFileName != nil {
                return ("看不到", .grayDashed)
            }
            switch eti {
            case .overdue: return ("已超期·每日催", .redSolid)
            case .urgentSoon: return ("快超期·每日催", .red)
            case .activeCountdown: return ("倒计时·每日催", .orange)
            case .invoicedWithoutDate: return ("缺日期", .orange)
            case .uploaded: return ("已传VAT", .green)
            case .notStarted: return ("未起算", .gray)
            }
        }()

        rawCardShell(
            title: "④ 发票 & VAT（系统原名 ETI · 本人上传）",
            badgeText: badge.0,
            badgeTone: badge.1,
            dashed: vat.readState.isUnavailable && !eti.isRedAlert,
            danger: eti.isRedAlert || isVatRed,
            p: p
        ) {
            KeyValueRow(key: "VAT 文件来源", value: vat.sourceFileName ?? "未载入助理 VAT 文件（看不到）", valueColor: vat.sourceFileName == nil ? p.inkMuted : p.inkSecondary, italic: vat.sourceFileName == nil)
            KeyValueRow(key: "有效截止日(取早)", value: etiDeadlineDisplay(eti), valueColor: eti.isRedAlert ? p.redText : p.ink)
            if let info = eti.deadlineInfo {
                if let erpD = info.erpDeadline {
                    KeyValueRow(key: "ERP报出+30天", value: DateParsing.formatDate(erpD) + (info.effectiveSource == .erpOutbound ? "（主截止）" : ""), monospaced: true)
                }
                if let invD = info.invoiceDeadline {
                    KeyValueRow(key: "开票+30天(第二道)", value: DateParsing.formatDate(invD) + (info.effectiveSource == .invoiceDate ? "（更早·主截止）" : "（第二道）"), monospaced: true)
                }
            }
            KeyValueRow(key: "发票开票日", value: DateParsing.formatDate(record.invoiceDate))
            KeyValueRow(key: "全电发票号码", value: record.invoiceNumber.isEmpty ? "—" : record.invoiceNumber, monospaced: !record.invoiceNumber.isEmpty)
            KeyValueRow(key: "发票抬头", value: record.invoiceTitle.isEmpty ? "—" : record.invoiceTitle, valueColor: assessment.pplMismatchReasons.isEmpty ? p.ink : p.orangeText)
            KeyValueRow(key: "VAT 上传日(本人)", value: record.etiUploadDate == nil ? "未上传（需您本人上传）" : DateParsing.formatDate(record.etiUploadDate), valueColor: (eti.isRedAlert && record.etiUploadDate == nil) ? p.redText : p.greenText)

            switch vat.readState {
            case .readOK:
                let statusColor: Color = {
                    switch vat.checkKind {
                    case .verifiedSuccess: return p.greenText
                    case .unchecked, .verifyFailed: return p.redText
                    case .unavailable, .unknown: return p.inkMuted
                    }
                }()
                KeyValueRow(key: "VAT 查验状态", value: vat.verifyStatusText ?? "—", valueColor: statusColor)
                KeyValueRow(key: "VAT 查验结果", value: vat.checkResult ?? "—", valueColor: isVatRed ? p.redText : p.inkSecondary)
                KeyValueRow(key: "VAT 查验时间", value: vat.checkTimeText ?? "—", monospaced: vat.checkTimeText != nil)
            case .notFoundInSource:
                KeyValueRow(key: "VAT 查验状态", value: "VAT 文件未查到该20位全电号（绝不编造）", valueColor: p.inkMuted, italic: true)
            case .unavailable(let reason), .loginRequired(let reason):
                KeyValueRow(key: "VAT 查验状态", value: "看不到：\(reason)", valueColor: p.inkMuted, italic: true)
            }
        }
    }

    @ViewBuilder
    private func rawCardShell<Content: View>(
        title: String,
        badgeText: String,
        badgeTone: PillTone,
        dashed: Bool,
        danger: Bool,
        p: Palette,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 11.8, weight: .semibold))
                    .foregroundStyle(p.ink)
                Spacer(minLength: 4)
                StatusPill(text: badgeText, tone: badgeTone, compact: true)
            }
            Divider().overlay(p.border)
            VStack(alignment: .leading, spacing: 4) {
                content()
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18).fill(danger ? p.redBg.opacity(0.65) : p.cardBg))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(
                    danger ? p.redBorder : (dashed ? p.grayPillBorder : p.border),
                    style: StrokeStyle(lineWidth: 1, dash: dashed ? [4, 3] : [])
                )
        )
    }

    // MARK: - Display Helpers

    private func statusTierPill(_ tier: SOStatusTier) -> some View {
        switch tier {
        case .completed: return StatusPill(text: "完成 · 一条龙", tone: .greenSolid, icon: "checkmark.circle.fill", compact: true)
        case .aligned: return StatusPill(text: "对齐 · 待传VAT", tone: .teal, showDot: true, compact: true)
        case .taohuoInProgress: return StatusPill(text: "套货中 · 等真买家", tone: .taohuoSolid, icon: "arrow.triangle.2.circlepath", compact: true)
        case .urgentVAT: return StatusPill(text: "快超期", tone: .redSolid, icon: "bell.fill", compact: true)
        case .pendingIssues: return StatusPill(text: "待处理", tone: .orange, showDot: true, compact: true)
        }
    }

    private func routePill(_ route: BusinessRoute) -> some View {
        switch route {
        case .taohuo: return StatusPill(text: route.fullLabel, tone: .taohuo, compact: true)
        case .normalDirect: return StatusPill(text: route.fullLabel, tone: .teal, compact: true)
        case .undetermined: return StatusPill(text: route.shortLabel, tone: .gray, compact: true)
        }
    }

    private func displayOrPlaceholder(_ value: String, state: DataSourceReadState) -> String {
        if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return value }
        switch state {
        case .readOK: return "ERP无值"
        case .notFoundInSource: return "本行在ERP文件中未对上"
        case .unavailable, .loginRequired: return "看不到（未载入ERP文件）"
        }
    }

    private func storeMPNDisplay() -> String {
        let s = record.effectiveStoreID
        let m = record.effectiveMPN.trimmingCharacters(in: .whitespacesAndNewlines)
        return m.isEmpty ? "\(s) · 按周汇总（见 GDV 页）" : "\(s) · \(m)"
    }

    private func erpQtyCustomerDisplay() -> String {
        let qtyStr = record.effectiveNetOutboundQty.map { "净出库 \($0) 台" } ?? "数量未填"
        let custStr = record.effectiveERPReportedCustomer.isEmpty ? "客户未填" : record.effectiveERPReportedCustomer
        return "\(qtyStr) · \(custStr)"
    }

    private func gdvStockTypeDisplay(_ g: GDVSnapshot) -> String {
        let stockPart = g.gdvStockTotal.map { "库存 \($0)（\(g.gdvRowNumbers.count)行）" } ?? "无库存记录"
        let typePart = g.customerTypes.isEmpty ? "类型空" : "类型 \(g.customerTypes.joined(separator: "/"))"
        return "\(stockPart) · \(typePart)"
    }

    private func etiDeadlineDisplay(_ eti: ETICountdownState) -> String {
        guard let d = eti.deadlineDate else { return eti.shortBadgeText }
        return "\(DateParsing.formatDate(d))（\(eti.shortBadgeText)）"
    }

    private func copySummary() {
        let summary = """
【合规助手核对摘要】\(record.soNumber)
路线：\(assessment.route.fullLabel)
下一步建议核对：\(assessment.nextActionText)
① ERP：厂家订单号=\(record.effectiveVendorOrderNumber.isEmpty ? "无" : record.effectiveVendorOrderNumber)，出库号=\(record.effectiveOutboundNumber.isEmpty ? "无" : record.effectiveOutboundNumber)，店面ID+MPN=\(storeMPNDisplay())，报出客户=\(record.effectiveERPReportedCustomer.isEmpty ? "无" : record.effectiveERPReportedCustomer)
② GDV：\(assessment.gdvSnapshot.note)
③ PPL：OPTY=\(record.pplLiveSnapshot.opty ?? (record.pplOpty.isEmpty ? "无" : record.pplOpty))，客户=\(record.pplLiveSnapshot.liveCustomer ?? (record.pplInitialCustomer.isEmpty ? "无" : record.pplInitialCustomer))，MPN=\(record.pplLiveSnapshot.liveMPN ?? "—")，数量=\(record.pplLiveSnapshot.liveQuantity.map(String.init) ?? "—")，状态=\(record.pplLiveSnapshot.readState.shortLabel)
④ 发票/VAT(ETI)：开票日=\(DateParsing.formatDate(record.invoiceDate))，全电发票号=\(record.invoiceNumber.isEmpty ? "无" : record.invoiceNumber)，抬头=\(record.invoiceTitle.isEmpty ? "无" : record.invoiceTitle)，倒计时=\(assessment.etiCountdown.shortBadgeText)，VAT查验=\(record.etiLiveSnapshot.verifyStatusText ?? record.etiLiveSnapshot.readState.shortLabel)
"""
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(summary, forType: .string)
        copiedToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            copiedToast = false
        }
    }
}
