import SwiftUI
import AppKit

// MARK: - B5 & B6: Complete 19-Field Local SO Editor Sheet (Auto-Calculated 30-Day Deadline & Days Left + Batch Template)

struct SOEditorSheet: View {
    let existing: SORecord?
    var embedded: Bool = false
    let onSave: (SORecord) -> Void
    @Environment(\.dismiss) private var dismiss

    // All 19 columns of taohuo-duizhang.xlsx (B5 / B6)
    @State private var soNumber: String = ""                 // 1. SO号（出仓单号 SO…，无则空）
    @State private var orderNumber: String = ""              // 2. 订单编号（LL…）
    @State private var hasOrderDate = true                   // 3. 下单日（必填）
    @State private var orderDate = Date()
    @State private var productDetails: String = ""           // 4. 商品明细（型号×数量，必填）
    @State private var pplOpty: String = ""                  // 5. PPL OPTY
    @State private var pplInitialCustomer: String = ""       // 6. PPL客户(建单时)
    @State private var hasERPInboundDate = false             // 7. 到货/ERP入库日
    @State private var erpInboundDate = Date()
    @State private var hasERPOutboundDate = false            // 8. ERP报出日
    @State private var erpOutboundDate = Date()
    @State private var erpReportedCustomer: String = ""      // 9. ERP报出客户(先报子公司)
    @State private var realBuyer: String = ""                // 10. 真实买家
    @State private var hasGDVDate = false                    // 11. GDV报送日
    @State private var gdvReportedDate = Date()
    @State private var hasInvoiceDate = false                // 12. 发票开票日
    @State private var invoiceDate = Date()
    @State private var invoiceNumber: String = ""            // 13. 发票号
    @State private var invoiceTitle: String = ""             // 14. 发票抬头
    @State private var hasETIUploadDate = false              // 15. ETI上传日
    // 16. 30天截止日 (auto-calculated read-only)
    // 17. 剩几天 (auto-calculated read-only)
    @State private var etiUploadDate = Date()
    @State private var pplTargetCustomer: String = ""        // 18. PPL要改成
    @State private var manualStatusNote: String = ""         // 19. 状态

    // Optional local helper fields
    @State private var localStoreID: String = ComplianceDefaults.defaultStoreID
    @State private var localMPN: String = ""
    @State private var localNetOutboundQtyText: String = ""
    @State private var localOutboundNumber: String = ""
    @State private var routeOverride: RouteOverride = .auto
    @State private var validationError: String?

    private var liveVATPreview: ETICountdownState {
        let draft = SORecord(
            soNumber: soNumber,
            erpOutboundDate: hasERPOutboundDate ? Calendar.current.startOfDay(for: erpOutboundDate) : nil,
            invoiceDate: hasInvoiceDate ? Calendar.current.startOfDay(for: invoiceDate) : nil,
            invoiceNumber: invoiceNumber,
            etiUploadDate: hasETIUploadDate ? Calendar.current.startOfDay(for: etiUploadDate) : nil
        )
        return ReconciliationEngine.evaluateETICountdown(record: draft)
    }

    var body: some View {
        VStack(spacing: 0) {
            if !embedded {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(existing == nil ? "新增 SO 记录（19字段完整表单 / 支持下载批量模板）" : "编辑本地 SO 记录（\(existing?.displayIdentifier ?? "")）")
                            .font(.system(size: 15, weight: .semibold))
                        Text("必填：SO号或订单编号至少一项、下单日、商品明细；30天截止日与剩几天自动算；仅写本地，绝不改原表")
                            .font(.system(size: 11))
                            .foregroundStyle(AppColor.muted)
                    }
                    Spacer()
                }
                .padding(14)

                Divider()
            }

            Form {
                if existing == nil && !embedded {
                    Section("批量新增多条 SO？下载 19 列空白模板（与「对账表」共用）") {
                        TemplateDownloadCard(
                            kind: .soTable,
                            note: "一次填多行后，点顶部「对账表」→ 选择文件预览差异并确认批量导入。"
                        )
                    }
                }

                Section("一、基本与商品信息（1–4列 · 必填项）") {
                    TextField("1. SO号（出仓单号 SO…，与订单编号至少填一项，无则留空）", text: $soNumber)
                    TextField("2. 订单编号（如 LL…，与SO号至少填一项）", text: $orderNumber)
                    optionalDateRow("3. 下单日（必填，YYYY-MM-DD）", isEnabled: $hasOrderDate, date: $orderDate)
                    TextField("4. 商品明细（必填，型号×数量，如 iPhone(MK2P4CH/A)×2）", text: $productDetails)
                }

                Section("二、PPL 与四方客户核对（5–6、9–10、18列 · 选填）") {
                    TextField("5. PPL OPTY 编号（选填）", text: $pplOpty)
                    TextField("6. PPL客户(建单时)（选填）", text: $pplInitialCustomer)
                    TextField("9. ERP报出客户(先报子公司)（选填）", text: $erpReportedCustomer)
                    TextField("10. 真实买家（选填）", text: $realBuyer)
                    TextField("18. PPL要改成（选填，仅本地备注）", text: $pplTargetCustomer)
                    Picker("本地路线标记（选填）", selection: $routeOverride) {
                        ForEach(RouteOverride.allCases) { opt in
                            Text(opt.label).tag(opt)
                        }
                    }
                }

                Section("三、ERP 与 GDV（7–8、11列 · 选填；ERP无SO号与厂家订单号）") {
                    optionalDateRow("7. 到货 / ERP入库日（选填）", isEnabled: $hasERPInboundDate, date: $erpInboundDate)
                    optionalDateRow("8. ERP报出日（选填，填后参与30天倒计时）", isEnabled: $hasERPOutboundDate, date: $erpOutboundDate)
                    optionalDateRow("11. GDV报送日（选填，按周汇总见GDV页）", isEnabled: $hasGDVDate, date: $gdvReportedDate)
                    TextField("Apple MPN（选填，如 MK2P4CH/A，留空时自动从商品明细提取）", text: $localMPN)
                    TextField("净出库数量（选填整数，留空时自动从商品明细提取）", text: $localNetOutboundQtyText)
                    TextField("出库单号（选填，如 XK-T-…）", text: $localOutboundNumber)
                }

                Section("四、发票、ETI 与自动计算的 30 天红线（12–17、19列）") {
                    optionalDateRow("12. 发票开票日（选填，参与双30天倒计时）", isEnabled: $hasInvoiceDate, date: $invoiceDate)
                    TextField("13. 发票号（选填，20位全电号）", text: $invoiceNumber)
                    TextField("14. 发票抬头（选填）", text: $invoiceTitle)
                    optionalDateRow("15. ETI(VAT) 上传日（选填）", isEnabled: $hasETIUploadDate, date: $etiUploadDate)

                    HStack {
                        Text("16. 30天截止日（自动计算 · 只读）")
                            .foregroundStyle(AppColor.muted)
                        Spacer()
                        Text(liveVATPreview.deadlineDate.map { DateParsing.formatDate($0) } ?? "—（填ERP报出日或开票日后自动算）")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(liveVATPreview.isRedAlert ? .red : .primary)
                    }
                    HStack {
                        Text("17. 剩几天（自动计算 · 只读）")
                            .foregroundStyle(AppColor.muted)
                        Spacer()
                        Text(liveVATPreview.shortBadgeText)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(liveVATPreview.isRedAlert ? .red : .secondary)
                    }

                    TextField("19. 状态 / 备注（选填）", text: $manualStatusNote)
                }
            }
            .appleForm()

            if let err = validationError {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(AppColor.red)
                    Text(err).font(.system(size: 11.5)).foregroundStyle(AppColor.red)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            Divider()

            HStack {
                Text("仅保存于合规助手本地，绝不改动原 Excel / ERP / PPL / VAT")
                    .font(.system(size: 11))
                    .foregroundStyle(AppColor.muted)
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("校验并保存本地记录") {
                    save()
                }
                .buttonStyle(.applePrimary)
                .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: embedded ? nil : 680, height: embedded ? nil : 720)
        .appleSheetSurface()
        .onAppear { loadExisting() }
    }

    private func optionalDateRow(_ title: String, isEnabled: Binding<Bool>, date: Binding<Date>) -> some View {
        HStack {
            Toggle(title, isOn: isEnabled)
            Spacer()
            if isEnabled.wrappedValue {
                DatePicker("", selection: date, displayedComponents: .date)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "zh_CN"))
            }
        }
    }

    private func loadExisting() {
        guard let r = existing else { return }
        soNumber = r.soNumber
        orderNumber = r.orderNumber ?? ""
        if let d = r.orderDate { hasOrderDate = true; orderDate = d } else { hasOrderDate = false }
        productDetails = r.productDetails ?? ""
        pplOpty = r.pplOpty
        pplInitialCustomer = r.pplInitialCustomer
        if let d = r.erpInboundDate { hasERPInboundDate = true; erpInboundDate = d }
        if let d = r.erpOutboundDate { hasERPOutboundDate = true; erpOutboundDate = d }
        erpReportedCustomer = r.erpReportedCustomer
        realBuyer = r.realBuyer
        if let d = r.gdvReportedDate { hasGDVDate = true; gdvReportedDate = d }
        if let d = r.invoiceDate { hasInvoiceDate = true; invoiceDate = d }
        invoiceNumber = r.invoiceNumber
        invoiceTitle = r.invoiceTitle
        if let d = r.etiUploadDate { hasETIUploadDate = true; etiUploadDate = d }
        pplTargetCustomer = r.pplTargetCustomer
        manualStatusNote = r.manualStatusNote
        let trimmedStore = r.localStoreID.trimmingCharacters(in: .whitespacesAndNewlines)
        localStoreID = trimmedStore.isEmpty ? ComplianceDefaults.defaultStoreID : trimmedStore
        localMPN = r.localMPN
        localNetOutboundQtyText = r.localNetOutboundQty.map(String.init) ?? ""
        localOutboundNumber = r.localOutboundNumber
        routeOverride = r.routeOverride
    }

    private func save() {
        let cleanSO = soNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanOrd = orderNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanProd = productDetails.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanSO.isEmpty || !cleanOrd.isEmpty else {
            validationError = "SO号与订单编号至少填写一项"
            return
        }
        if existing == nil {
            guard hasOrderDate else {
                validationError = "请勾选并选择必填项：下单日"
                return
            }
            guard !cleanProd.isEmpty else {
                validationError = "请填写必填项：商品明细（型号×数量）"
                return
            }
        }
        let cleanQtyStr = localNetOutboundQtyText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanQtyStr.isEmpty, Int(cleanQtyStr) == nil {
            validationError = "净出库数量必须为整数"
            return
        }

        var rec = existing ?? SORecord(soNumber: cleanSO)
        rec.soNumber = cleanSO
        rec.orderNumber = cleanOrd.isEmpty ? nil : cleanOrd
        rec.orderDate = hasOrderDate ? Calendar.current.startOfDay(for: orderDate) : nil
        rec.productDetails = cleanProd.isEmpty ? nil : cleanProd
        rec.pplOpty = pplOpty.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.pplInitialCustomer = pplInitialCustomer.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.erpInboundDate = hasERPInboundDate ? Calendar.current.startOfDay(for: erpInboundDate) : nil
        rec.erpOutboundDate = hasERPOutboundDate ? Calendar.current.startOfDay(for: erpOutboundDate) : nil
        rec.erpReportedCustomer = erpReportedCustomer.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.realBuyer = realBuyer.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.gdvReportedDate = hasGDVDate ? Calendar.current.startOfDay(for: gdvReportedDate) : nil
        rec.invoiceDate = hasInvoiceDate ? Calendar.current.startOfDay(for: invoiceDate) : nil
        rec.invoiceNumber = invoiceNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.invoiceTitle = invoiceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.etiUploadDate = hasETIUploadDate ? Calendar.current.startOfDay(for: etiUploadDate) : nil
        rec.pplTargetCustomer = pplTargetCustomer.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.manualStatusNote = manualStatusNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedStore = localStoreID.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.localStoreID = trimmedStore.isEmpty ? ComplianceDefaults.defaultStoreID : trimmedStore
        rec.localMPN = localMPN.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.localNetOutboundQty = Int(cleanQtyStr)
        rec.localOutboundNumber = localOutboundNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.routeOverride = routeOverride
        rec.isTemplateRow = false

        validationError = nil
        onSave(rec)
        if !embedded { dismiss() }
    }
}

// MARK: - B2. GDV Import Sheet (Week DatePicker + Template Download + File Import + Manual 7-Field Entry)

struct GDVImportWeekSheet: View {
    let initialDate: Date
    let onImport: (URL, Date) -> Void
    var onManualAdd: ((GDVTemplateRow, Date) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var mode: Int = 0 // 0 = 文件导入 + 模板下载, 1 = 手工录入
    @State private var chosenDate: Date
    @State private var pickedURL: URL?

    // B2 7 fields (Net Sold C−D auto-calculated)
    @State private var storeID: String = ComplianceDefaults.defaultStoreID
    @State private var mpn: String = ""
    @State private var soldQtyText: String = "0"
    @State private var returnQtyText: String = "0"
    @State private var stockQtyText: String = "0"
    @State private var customerType: String = ""
    @State private var errorMessage: String = ""
    @State private var validationError: String?

    init(initialDate: Date, onImport: @escaping (URL, Date) -> Void, onManualAdd: ((GDVTemplateRow, Date) -> Void)? = nil) {
        self.initialDate = initialDate
        self.onImport = onImport
        self.onManualAdd = onManualAdd
        _chosenDate = State(initialValue: initialDate)
    }

    private var computedNetSold: Int? {
        guard let s = Int(soldQtyText.trimmingCharacters(in: .whitespacesAndNewlines)),
              let r = Int(returnQtyText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return nil
        }
        return s - r
    }

    var body: some View {
        let window = DateParsing.gdvWeekWindow(containing: chosenDate)

        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("导入苹果 GDV 周报（选周次 / 模板下载 / 手工录入）")
                        .font(.system(size: 15, weight: .semibold))
                    Text("周次由您选日期锚定（不从文件名读）；只对比该周截至周四的 ERP 真出库，假出库绝不进 GDV")
                        .font(.system(size: 11.2))
                        .foregroundStyle(AppColor.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(14)

            Picker("", selection: $mode) {
                Text("从文件导入 + 下载模板 (.xlsx)").tag(0)
                Text("手工录入 GDV 记录（7字段+周次）").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            Divider()

            if mode == 0 {
                fileAndTemplateTab(window: window)
            } else {
                manualGDVTab(window: window)
            }
        }
        .frame(width: 650, height: 660)
        .appleSheetSurface()
    }

    private func fileAndTemplateTab(window: DateParsing.GDVWeekWindow) -> some View {
        VStack(spacing: 0) {
            Form {
                Section("下载空白 GDV 导入模板（Apple Reseller Simple 格式）") {
                    TemplateDownloadCard(
                        kind: .gdv,
                        note: "店面ID 默认 4034802；GDV净售（C−D）由应用自动算，不用填；填好后选好下方周次直接导回。"
                    )
                }

                Section("1. 选择这份 GDV 周报所属周次（必填 · 任选该周任意一天，导入后永久锚定该周）") {
                    DatePicker(
                        "周次日期（必填）",
                        selection: $chosenDate,
                        displayedComponents: [.date]
                    )
                    .datePickerStyle(.field)
                    .environment(\.locale, Locale(identifier: "zh_CN"))

                    HStack {
                        Text("锚定比对窗口")
                            .foregroundStyle(AppColor.muted)
                        Spacer()
                        Text(window.label)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    }
                    HStack {
                        Text("周次标识 / 店面 ID")
                            .foregroundStyle(AppColor.muted)
                        Spacer()
                        Text("\(window.shortLabel) · 默认店面 \(ComplianceDefaults.defaultStoreID)")
                            .font(.system(size: 11.5, design: .monospaced))
                    }
                }

                Section("2. 选择苹果 Reseller Template 文件（Simple 表，只读不改原表）") {
                    HStack {
                        if let url = pickedURL {
                            Label(url.lastPathComponent, systemImage: "doc.text.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(1)
                        } else {
                            Text("尚未选择 GDV 文件（.xlsx / .csv）")
                                .foregroundStyle(AppColor.muted)
                        }
                        Spacer()
                        Button(pickedURL == nil ? "选择 GDV 文件…" : "重新选择…") {
                            if let url = FilePickerHelper.pickFile(
                                title: "只读导入苹果 GDV 周报模板",
                                message: "请选择 Reseller Template Excel（含 Simple 工作表；周次以您刚才选的日期为准）",
                                extensions: ["xlsx", "csv"]
                            ) {
                                pickedURL = url
                            }
                        }
                        .buttonStyle(.appleUtility)
                    }
                }
            }
            .appleForm()

            Divider()

            HStack {
                Text("核对口径：已售(C−D) 对当周 ERP 真出库 · E列可售库存对累计进出结余")
                    .font(.system(size: 11))
                    .foregroundStyle(AppColor.muted)
                Spacer()
                Button("取消") { dismiss() }
                Button("确认按此周导入") {
                    if let url = pickedURL {
                        onImport(url, chosenDate)
                        dismiss()
                    } else if let url = FilePickerHelper.pickFile(
                        title: "只读导入苹果 GDV 周报模板",
                        message: "请选择 Reseller Template Excel（含 Simple 工作表；周次以您选定的日期为准）",
                        extensions: ["xlsx", "csv"]
                    ) {
                        onImport(url, chosenDate)
                        dismiss()
                    }
                }
                .buttonStyle(.applePrimary)
                .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
    }

    private func manualGDVTab(window: DateParsing.GDVWeekWindow) -> some View {
        VStack(spacing: 0) {
            Form {
                Section("所属周次（必填）") {
                    DatePicker("周次日期（必填）", selection: $chosenDate, displayedComponents: [.date])
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                    HStack {
                        Text("归属窗口")
                            .foregroundStyle(AppColor.muted)
                        Spacer()
                        Text(window.label)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    }
                }

                Section("GDV 数据字段（Simple 表 A/B/C/D/E/L/M 列）") {
                    TextField("店面 ID (A列 · 选填，默认 4034802)", text: $storeID)
                    TextField("Apple MPN (B列 · 必填，如 MK2P4CH/A)", text: $mpn)
                    TextField("GDV已售 (C列 · 必填整数)", text: $soldQtyText)
                    TextField("GDV退货 (D列 · 必填整数)", text: $returnQtyText)
                    HStack {
                        Text("GDV净售 (C−D · 自动计算)")
                            .foregroundStyle(AppColor.muted)
                        Spacer()
                        Text(computedNetSold.map { "\($0) 台" } ?? "请输入整数")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    }
                    TextField("GDV库存 (E列 · 必填整数)", text: $stockQtyText)
                    TextField("类型 (L列 · 选填，如 EN / BB / CQ)", text: $customerType)
                    TextField("错误 (M列 · 选填，可空)", text: $errorMessage)
                }
            }
            .appleForm()

            if let err = validationError {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(AppColor.red)
                    Text(err).font(.system(size: 11.5)).foregroundStyle(AppColor.red)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            Divider()

            HStack {
                Text("只写合规助手本地数据，绝不改原苹果模板")
                    .font(.system(size: 11))
                    .foregroundStyle(AppColor.muted)
                Spacer()
                Button("取消") { dismiss() }
                Button("校验并保存到本地") {
                    saveManualGDV()
                }
                .buttonStyle(.applePrimary)
                .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
    }

    private func saveManualGDV() {
        let cleanMPN = mpn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanMPN.isEmpty else { validationError = "请填写必填项：Apple MPN (B列)"; return }
        guard let sold = Int(soldQtyText.trimmingCharacters(in: .whitespacesAndNewlines)), sold >= 0 else {
            validationError = "GDV已售 (C列) 必须为非负整数"
            return
        }
        guard let ret = Int(returnQtyText.trimmingCharacters(in: .whitespacesAndNewlines)), ret >= 0 else {
            validationError = "GDV退货 (D列) 必须为非负整数"
            return
        }
        guard let stock = Int(stockQtyText.trimmingCharacters(in: .whitespacesAndNewlines)), stock >= 0 else {
            validationError = "GDV库存 (E列) 必须为非负整数"
            return
        }
        let cleanStore = storeID.trimmingCharacters(in: .whitespacesAndNewlines)
        let row = GDVTemplateRow(
            rowNumber: 3,
            storeID: cleanStore.isEmpty ? ComplianceDefaults.defaultStoreID : cleanStore,
            mpn: cleanMPN,
            soldQty: sold,
            returnQty: ret,
            stockQty: stock,
            customerType: customerType.trimmingCharacters(in: .whitespacesAndNewlines),
            errorMessage: errorMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        validationError = nil
        onManualAdd?(row, chosenDate)
        dismiss()
    }
}

// MARK: - Guide, ERP File Schema & Boundaries Sheet

struct GuideAndSchemaSheet: View {
    @Bindable var store: ComplianceStore
    @Environment(\.dismiss) private var dismiss
    @State private var tab: Int = 0
    @State private var copiedSchema = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("合规助手 · 流程速查 / 助理文件格式 / 安全边界")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("完成") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(14)

            Picker("", selection: $tab) {
                Text("流程对照速查").tag(0)
                Text("助理文件格式(ERP/PPL/VAT)").tag(1)
                Text("提醒与安全边界").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if tab == 0 {
                        workflowGuideTab
                    } else if tab == 1 {
                        erpSchemaTab
                    } else {
                        remindersAndBoundariesTab
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 680, height: 560)
        .appleSheetSurface()
    }

    private var workflowGuideTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            guideItem("完整业务流程顺序（2026-12-03 定稿）",
                      "① 先建 PPL（产品+日期）→ ② 客户下单，PPL 推到已下单 → ③ PPL ID + 企业名 + 订单号交佳杰 → ④ 打款，佳杰向苹果下单并系统发货（出仓单号+序列号）→ ⑤ 到长春用户自己入库（型号+序列号进 ERP）→ ⑥ 佳杰发货后 3 天内 ERP 报出给子公司（假出库，不写 PPL；3 天为厂家参考，实际等催，报了就行）→ ⑦ 发票开出/真买家出现时 ERP 做退货（不是冲掉），再出给真实公司，取消旧 PPL 并按发票抬头新建 PPL + 开票 → ⑧ GDV 周一集中报（按当周截至周四真出库 + E列库存）→ ⑨ 用户本人上传 VAT → ⑩ VAT 查验成功即完成！")
            guideItem("五档状态定义",
                      "• 完成（一条龙走完）= 对齐 + VAT 已传且查验成功（不传 VAT 不算完）\n• 对齐 = ERP、PPL、GDV 三个都对上\n• 套货中 = 假报出去、等真买家的单子（醒目独立紫红配色）\n• 快超期 = VAT 有效 30 天截止日已超期或剩 ≤7 天\n• 待处理 = 其余异常或发票锚点待确认")
            guideItem("发票驱动核对 & PPL 取消新建",
                      "• 发票是锚：已开发票但 ERP 或 PPL 哪边没有，应用直接向您发问确认怎么回事。\n• 发票抬头 ≠ ERP 报出客户：提醒 ERP 先做退货（不是冲掉），再重出给真实公司。\n• PPL 要改成谁 = 发票抬头是谁；不是改客户名，而是取消旧 PPL（成为交易失败，永不计入有效 PPL）+ 给新买家新建 PPL。")
            guideItem("GDV（按周核对 + E列库存 + 排除假出库）",
                      "导入时用日期选择器指定哪一周（不从文件名读），店面 ID 默认 4034802（永不索要）。已售(C−D) 只对比所选周（周一~周四截止）的 ERP 真出库，假出库绝不进 GDV；E 列可售库存对比累计进出结余。")
            guideItem("VAT（系统原名 ETI · 每日提醒 · 双 30 天红线）",
                      "倒计时从 ERP 报出后起算 30 天，开票日 + 30 天作为第二道 deadline，取更早的那个为准；未传/未查验成功期间每天提醒一次（原 7天/3天 两档作废）。VAT 由用户本人登录系统上传，软件只看和催。")
            guideItem("PPL 显示范围",
                      "预测型 PPL（如“办公用品”或无产品行机会）正常显示且后期取消属正常；历史未认领 PPL（如旧年度/非云易购记录）自动隐藏不打扰。")
        }
    }

    private var erpSchemaTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("只读文件导入说明（应用不联网、不登录、不连 SQL、不持有密码）")
                .font(.system(size: 13.5, weight: .semibold))
            Text("ERP、PPL 与 VAT(系统原名 ETI) 均由助理只读导出为 .json / .xlsx / .csv 文件后，在合规助手内只读导入；读不到或权限受限一律按原样标「看不到」，绝不编造。")
                .font(.system(size: 12))
                .foregroundStyle(AppColor.muted)

            schemaBlock(title: "1. ERP 助理导出文件（.json / .xlsx / .csv）", json: ERPFileImporter.referenceJSONExample)
            schemaBlock(title: "2. PPL 助理导出文件（Partner Gateway，按 OPTY 或 客户+MPN+数量 比对）", json: PPLFileImporter.referenceJSONExample)
            schemaBlock(title: "3. VAT(ETI) 助理导出文件（verifyee.com，按 20位全电号 比对，原样保留查验状态）", json: VATFileImporter.referenceJSONExample)
        }
    }

    private func schemaBlock(title: String, json: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: 12, weight: .semibold))
                Spacer()
                Button("复制样例") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(json, forType: .string)
                    copiedSchema = true
                }
                .controlSize(.small)
            }
            Text(json)
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(AppColor.fillSoft))
        }
    }

    private var remindersAndBoundariesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            GroupBox("提醒与 Mac 系统通知") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(MacNotificationService.shared.permissionState.label)
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("• VAT(ETI) 每天提醒一次（原 7天/3天 两档作废）；有效截止日取「ERP 报出 + 30天」与「开票 + 30天（第二道）」中更早的那个，由您本人登录上传\n• GDV 当周周四截止前提醒（仅对所选周真出库 + E列库存，假出库绝不进 GDV）\n• ERP 报出 3 天仅作参考提示，不标红强催\n• 已记录去重键数：\(store.deliveredReminderKeys.count) 条")
                        .font(.system(size: 12))
                        .foregroundStyle(AppColor.muted)
                    HStack {
                        Button("立即重新检查并触发提醒") {
                            Task { await store.manualRefresh(reReadBookmarkedFiles: false) }
                        }
                        .buttonStyle(.applePrimary)
                        .controlSize(.small)

                        Button("重置提醒去重记录（便于复测）") {
                            store.resetReminderDedupHistory()
                        }
                        .buttonStyle(.appleUtility)
                        .controlSize(.small)
                    }
                    if !store.lastNotificationNote.isEmpty {
                        Text(store.lastNotificationNote)
                            .font(.caption)
                            .foregroundStyle(AppColor.muted)
                    }
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            GroupBox("六条不可触碰的安全边界") {
                VStack(alignment: .leading, spacing: 5) {
                    Text("1. 只读 ERP 文件，应用不直连 SQL、不写库、不改单、不删记录。")
                    Text("2. 不自动建、改、推 PPL，不自动上传发票，所有改单由您本人在原系统完成。")
                    Text("3. 应用内不保存、不接触任何明文账号密码或 Token。")
                    Text("4. 软件只给「建议核对」，绝不替您决定路线、PPL 客户或发票抬头。")
                    Text("5. 读不到、未导入文件、二阶段未接入、超管权限受限一律标「看不到 / 未查到」，绝不编数据。")
                    Text("6. 绝不改动您的原始 taohuo-duizhang.xlsx、GDV 周报或 ERP 导出文件（系统级只读权限）。")
                }
                .font(.system(size: 12))
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func guideItem(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(AppColor.muted)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(AppColor.fillSoft))
    }
}
