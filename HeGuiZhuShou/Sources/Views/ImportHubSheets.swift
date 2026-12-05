import SwiftUI
import AppKit

// MARK: - Shared Reusable Template Download Card (Sandbox-Safe: writes to App Documents/导入模板 & reveals in Finder)

struct TemplateDownloadCard: View {
    let kind: ImportTemplateKind
    let note: String

    @State private var exportedURL: URL?
    @State private var exportError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(kind.displayTitle)
                        .font(.system(size: 12.2, weight: .semibold))
                    Text(note)
                        .font(.system(size: 11))
                        .foregroundStyle(AppColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button {
                    do {
                        let url = try XLSXTemplateGenerator.exportTemplate(kind)
                        exportedURL = url
                        exportError = nil
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } catch {
                        exportError = error.localizedDescription
                    }
                } label: {
                    Label("下载导入模板 (.xlsx)", systemImage: "arrow.down.doc.fill")
                }
                .buttonStyle(.applePrimary)
                .controlSize(.small)
            }

            if let url = exportedURL {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AppColor.green)
                    Text("已生成「\(url.lastPathComponent)」并在访达中选中（填好后直接导回，无需改格式）")
                        .font(.system(size: 11))
                        .foregroundStyle(AppColor.muted)
                        .lineLimit(2)
                    Spacer()
                    Button("在访达显示") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .buttonStyle(.appleUtility)
                    .controlSize(.mini)
                    ShareLink(item: url) {
                        Label("分享/另存", systemImage: "square.and.arrow.up")
                    }
                    .controlSize(.mini)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(AppColor.green.opacity(0.12)))
            }

            if let err = exportError {
                Text("生成模板失败：\(err)")
                    .font(.system(size: 11))
                    .foregroundStyle(AppColor.red)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18).fill(AppColor.fillSoft))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - B1. 导入 ERP Hub Sheet (File Import + Template Download + Manual 8-Field Entry)

struct ERPImportHubSheet: View {
    @Bindable var store: ComplianceStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Int = 0 // 0 = 文件导入与模板, 1 = 手工录入

    // B1 8 fields (NO SO号, NO 厂家订单号)
    @State private var recordType: String = "出库"
    @State private var customer: String = ""
    @State private var mpn: String = ""
    @State private var quantityText: String = ""
    @State private var date: Date = Date()
    @State private var outboundNumber: String = ""
    @State private var serialNumbers: String = ""
    @State private var note: String = ""
    @State private var validationError: String?

    private let erpTypes = ["出库", "入库", "退货"]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("导入 ERP（模板下载 / 文件导入 / 手工录入）")
                        .font(.system(size: 15, weight: .semibold))
                    Text("只读导入或写入合规助手本地数据，绝不连 SQL、绝不改动管家婆真实系统")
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
                Text("手工录入 ERP 记录（8字段）").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            Divider()

            if mode == 0 {
                fileAndTemplateTab
            } else {
                manualEntryTab
            }
        }
        .frame(width: 650, height: 620)
        .appleSheetSurface()
    }

    private var fileAndTemplateTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TemplateDownloadCard(
                    kind: .erp,
                    note: "8列完整模板：类型（出库/入库/退货）、客户、型号MPN、数量（整数）、日期（YYYY-MM-DD）、出库单号、序列号、备注。ERP 里没有 SO 号与厂家订单号，模板不含这两列。"
                )

                GroupBox("从文件只读导入（支持助理导出 .json 或填好的 .xlsx / .csv 模板）") {
                    VStack(alignment: .leading, spacing: 10) {
                        if let erp = store.erpDataset {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("当前已载入：\(erp.fileName)")
                                        .font(.system(size: 12, weight: .semibold))
                                    Text("共 \(erp.records.count) 条 ERP 记录 · 已按「型号+数量+日期」对上 \(store.erpMatchedSOCount) 条 SO")
                                        .font(.system(size: 11))
                                        .foregroundStyle(AppColor.muted)
                                }
                                Spacer()
                            }
                            if let warn = store.erpReloadWarning {
                                Text("⚠ \(warn)（建议重新选择真实 ERP 文件以更新书签）")
                                    .font(.system(size: 11))
                                    .foregroundStyle(AppColor.orange)
                            }
                        } else {
                            Text("尚未载入 ERP 文件。")
                                .font(.system(size: 12))
                                .foregroundStyle(AppColor.muted)
                        }

                        Button {
                            if let url = FilePickerHelper.pickFile(
                                title: "只读导入 ERP 文件",
                                message: "请选择助理导出的 hegui-erp-export-*.json 或填好的 ERP 导入模板 .xlsx/.csv",
                                extensions: ["json", "xlsx", "csv", "tsv"]
                            ) {
                                store.importERPFile(from: url)
                                dismiss()
                            }
                        } label: {
                            Label("选择 ERP 文件并只读导入…", systemImage: "doc.badge.plus")
                        }
                        .buttonStyle(.applePrimary)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !store.manualERPRecords.isEmpty {
                    manualERPRecordsList
                }
            }
            .padding(16)
        }
    }

    private var manualEntryTab: some View {
        VStack(spacing: 0) {
            Form {
                Section("必填字段（5项 · ERP无SO号与厂家订单号）") {
                    Picker("类型（必填）", selection: $recordType) {
                        ForEach(erpTypes, id: \.self) { t in
                            Text(t).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)

                    TextField("客户（必填，全称）", text: $customer)
                    TextField("型号 MPN（必填，如 MK2P4CH/A）", text: $mpn)
                    TextField("数量（必填，正整数）", text: $quantityText)
                    DatePicker("日期（必填，YYYY-MM-DD）", selection: $date, displayedComponents: [.date])
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                }

                Section("选填字段（3项）") {
                    TextField("出库单号（选填，如 XK-T-…，出库时填；入库/退货可空）", text: $outboundNumber)
                    TextField("序列号（选填，入库时填，多台逗号分隔）", text: $serialNumbers)
                    TextField("备注（选填）", text: $note)
                }

                if !store.manualERPRecords.isEmpty {
                    Section("已手工录入的本地 ERP 记录（可单独删除，绝不动真实导入行）") {
                        ForEach(store.manualERPRecords) { item in
                            HStack {
                                Text("[\(item.recordType ?? "出库")] \(item.mpn) × \(item.outboundQuantity ?? item.inboundQuantity ?? item.returnQuantity ?? 0) · \(item.outboundCustomer)")
                                    .font(.system(size: 11.5))
                                Spacer()
                                Button(role: .destructive) {
                                    store.deleteERPRecord(id: item.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .help("删除这条本地手工记录")
                            }
                        }
                    }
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
                Text("只写合规助手本地数据，绝不碰真实 ERP")
                    .font(.system(size: 11))
                    .foregroundStyle(AppColor.muted)
                Spacer()
                Button("取消") { dismiss() }
                Button("校验并保存到本地") {
                    saveManualERP()
                }
                .buttonStyle(.applePrimary)
                .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
    }

    private var manualERPRecordsList: some View {
        GroupBox("本地手工录入的 ERP 记录（\(store.manualERPRecords.count) 条 · 仅存本地）") {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(store.manualERPRecords) { item in
                    HStack {
                        Text("\(DateParsing.formatDate(item.outboundDate ?? item.inboundDate)) · [\(item.recordType ?? "出库")] \(item.mpn) × \(item.outboundQuantity ?? item.inboundQuantity ?? item.returnQuantity ?? 0) · \(item.outboundCustomer)")
                            .font(.system(size: 11.5, design: .monospaced))
                        Spacer()
                        Button(role: .destructive) {
                            store.deleteERPRecord(id: item.id)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                        .buttonStyle(.appleUtility)
                        .controlSize(.mini)
                    }
                }
            }
            .padding(4)
        }
    }

    private func saveManualERP() {
        let cleanCust = customer.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMPN = mpn.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanQty = quantityText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanCust.isEmpty else { validationError = "请填写必填项：客户"; return }
        guard !cleanMPN.isEmpty else { validationError = "请填写必填项：型号 MPN"; return }
        guard let qty = Int(cleanQty), qty > 0 else { validationError = "数量必须为正整数"; return }

        let day = Calendar.current.startOfDay(for: date)
        let cleanOutNo = outboundNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSerials = serialNumbers.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        let record: ERPFileRecord
        switch recordType {
        case "入库":
            record = ERPFileRecord(
                soNumber: "",
                outboundNumber: cleanOutNo,
                storeID: ComplianceDefaults.defaultStoreID,
                mpn: cleanMPN,
                isInbound: true,
                inboundDate: day,
                isOutboundReported: false,
                outboundDate: nil,
                outboundCustomer: cleanCust,
                inboundQuantity: qty,
                outboundQuantity: nil,
                returnQuantity: nil,
                netOutboundQuantity: nil,
                recordType: "入库",
                serialNumbers: cleanSerials.isEmpty ? nil : cleanSerials,
                note: cleanNote.isEmpty ? nil : cleanNote,
                isManualEntry: true
            )
        case "退货":
            record = ERPFileRecord(
                soNumber: "",
                outboundNumber: cleanOutNo,
                storeID: ComplianceDefaults.defaultStoreID,
                mpn: cleanMPN,
                isInbound: nil,
                inboundDate: nil,
                isOutboundReported: true,
                outboundDate: day,
                outboundCustomer: cleanCust,
                inboundQuantity: nil,
                outboundQuantity: 0,
                returnQuantity: qty,
                netOutboundQuantity: -qty,
                recordType: "退货",
                serialNumbers: cleanSerials.isEmpty ? nil : cleanSerials,
                note: cleanNote.isEmpty ? nil : cleanNote,
                isManualEntry: true
            )
        default: // 出库
            record = ERPFileRecord(
                soNumber: "",
                outboundNumber: cleanOutNo,
                storeID: ComplianceDefaults.defaultStoreID,
                mpn: cleanMPN,
                isInbound: nil,
                inboundDate: nil,
                isOutboundReported: true,
                outboundDate: day,
                outboundCustomer: cleanCust,
                inboundQuantity: nil,
                outboundQuantity: qty,
                returnQuantity: 0,
                netOutboundQuantity: qty,
                recordType: "出库",
                serialNumbers: cleanSerials.isEmpty ? nil : cleanSerials,
                note: cleanNote.isEmpty ? nil : cleanNote,
                isManualEntry: true
            )
        }

        validationError = nil
        store.manualAddERPRecord(record)
        dismiss()
    }
}

// MARK: - B3. 导入 PPL Hub Sheet (File Import + Template Download + Manual 9-Field Entry)

struct PPLImportHubSheet: View {
    @Bindable var store: ComplianceStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Int = 0

    // B3 9 fields
    @State private var opty: String = ""
    @State private var customer: String = ""
    @State private var mpn: String = ""
    @State private var quantityText: String = ""
    @State private var deliveryDate: Date = Date()
    @State private var fulfillmentStatus: String = "等待履单"
    @State private var stage: String = "客户已下单"
    @State private var salesOrderNumber: String = ""
    @State private var purchaseOrderNumber: String = ""
    @State private var isForecastMode: Bool = false
    @State private var validationError: String?

    private let fulfillmentOptions = ["等待履单", "已履单", "已取消"]
    private let stageOptions = ["资格审查", "客户已下单", "最终确定并批准", "部分履单", "已履单", "交易失败"]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("导入 PPL（模板下载 / 文件导入 / 手工录入）")
                        .font(.system(size: 15, weight: .semibold))
                    Text("交易失败的 PPL 永不计入有效；无产品行的预测单 MPN 与数量留空即可")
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
                Text("手工录入 PPL 记录（9字段）").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            Divider()

            if mode == 0 {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        TemplateDownloadCard(
                            kind: .ppl,
                            note: "9列完整模板：OPTY编号、客户、型号MPN、数量、客户交付日期、履单状态、阶段、销售订单编号、采购订单编号。"
                        )

                        GroupBox("从文件只读导入（.json / .xlsx / .csv）") {
                            VStack(alignment: .leading, spacing: 10) {
                                if let ppl = store.pplDataset {
                                    Text("当前已载入：\(ppl.fileName)（共 \(ppl.records.count) 条 · 预测 \(store.pplOverview.forecastRecords.count) 条 · 自动隐藏 \(store.pplOverview.hiddenHistoricalUnclaimedCount) 条历史未认领）")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(AppColor.muted)
                                }
                                Button {
                                    if let url = FilePickerHelper.pickFile(
                                        title: "只读导入 PPL 文件",
                                        message: "请选择助理导出的 PPL 文件或填好的 PPL 导入模板 (.json / .xlsx / .csv)",
                                        extensions: ["json", "xlsx", "csv", "tsv"]
                                    ) {
                                        store.importPPLFile(from: url)
                                        dismiss()
                                    }
                                } label: {
                                    Label("选择 PPL 文件并只读导入…", systemImage: "doc.badge.plus")
                                }
                                .buttonStyle(.applePrimary)
                            }
                            .padding(6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(16)
                }
            } else {
                VStack(spacing: 0) {
                    Form {
                        Section("必填字段（OPTY、客户、交付日期、阶段；预测单可空MPN与数量）") {
                            TextField("OPTY编号（必填，如 OPTY-01525932）", text: $opty)
                            TextField("客户（必填，全称与ERP/PPL一致）", text: $customer)
                            Toggle("无产品行预测单（如办公用品，MPN 与数量可留空）", isOn: $isForecastMode)
                            TextField(isForecastMode ? "型号 MPN（预测单可空）" : "型号 MPN（必填）", text: $mpn)
                            TextField(isForecastMode ? "数量（预测单可空）" : "数量（必填，整数）", text: $quantityText)
                            DatePicker("客户交付日期（必填，YYYY-MM-DD）", selection: $deliveryDate, displayedComponents: [.date])
                                .environment(\.locale, Locale(identifier: "zh_CN"))
                            Picker("阶段（必填）", selection: $stage) {
                                ForEach(stageOptions, id: \.self) { s in
                                    Text(s).tag(s)
                                }
                            }
                        }

                        Section("履单与订单编号（选填）") {
                            Picker("履单状态", selection: $fulfillmentStatus) {
                                ForEach(fulfillmentOptions, id: \.self) { f in
                                    Text(f).tag(f)
                                }
                            }
                            TextField("销售订单编号（选填，可空）", text: $salesOrderNumber)
                            TextField("采购订单编号（选填，可空）", text: $purchaseOrderNumber)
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
                        Text("只写合规助手本地数据，绝不自动建/改 Partner Gateway")
                            .font(.system(size: 11))
                            .foregroundStyle(AppColor.muted)
                        Spacer()
                        Button("取消") { dismiss() }
                        Button("校验并保存到本地") {
                            saveManualPPL()
                        }
                        .buttonStyle(.applePrimary)
                        .keyboardShortcut(.defaultAction)
                    }
                    .padding(12)
                }
            }
        }
        .frame(width: 650, height: 630)
        .appleSheetSurface()
    }

    private func saveManualPPL() {
        let cleanOpty = opty.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCust = customer.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMPN = mpn.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanQty = quantityText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanOpty.isEmpty else { validationError = "请填写必填项：OPTY编号"; return }
        guard !cleanCust.isEmpty else { validationError = "请填写必填项：客户全称"; return }

        var parsedQty: Int? = nil
        if !isForecastMode {
            guard !cleanMPN.isEmpty else { validationError = "非预测单请填写型号 MPN（若是预测单请勾选上方预测单开关）"; return }
            guard let q = Int(cleanQty), q > 0 else { validationError = "非预测单数量必须为正整数"; return }
            parsedQty = q
        } else if !cleanQty.isEmpty {
            guard let q = Int(cleanQty), q >= 0 else { validationError = "数量必须为整数"; return }
            parsedQty = q
        }

        let fulfilledBool: Bool? = {
            if fulfillmentStatus == "已履单" { return true }
            if fulfillmentStatus == "等待履单" || fulfillmentStatus == "已取消" { return false }
            return nil
        }()
        let cleanSO = salesOrderNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPO = purchaseOrderNumber.trimmingCharacters(in: .whitespacesAndNewlines)

        let rec = PPLFileRecord(
            opty: cleanOpty,
            opportunityName: isForecastMode ? "预测单(\(cleanCust))" : nil,
            customer: cleanCust,
            mpn: cleanMPN,
            quantity: parsedQty,
            deliveryDate: Calendar.current.startOfDay(for: deliveryDate),
            isFulfilled: fulfilledBool,
            fulfillmentStatusText: fulfillmentStatus,
            stage: stage,
            salesOrderNumber: cleanSO.isEmpty ? nil : cleanSO,
            purchaseOrderNumber: cleanPO.isEmpty ? nil : cleanPO,
            isForecast: isForecastMode ? true : nil
        )
        validationError = nil
        store.manualAddPPLRecord(rec)
        dismiss()
    }
}

// MARK: - B4. 导入 VAT(ETI) Hub Sheet (File Import + Template Download + Manual 8-Field Entry)

struct VATImportHubSheet: View {
    @Bindable var store: ComplianceStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Int = 0

    // B4 8 fields
    @State private var invoiceNumber: String = ""
    @State private var hasInvoiceDate: Bool = false
    @State private var invoiceDate: Date = Date()
    @State private var invoiceTitle: String = ""
    @State private var totalAmount: String = ""
    @State private var checkStatus: String = "查验成功"
    @State private var checkResult: String = ""
    @State private var checkTime: String = ""
    @State private var hasUploadDate: Bool = false
    @State private var uploadDate: Date = Date()
    @State private var validationError: String?

    private let vatStatusOptions = ["查验成功", "未查验", "未查到", "看不到", "查验失败"]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("导入 VAT / ETI（模板下载 / 文件导入 / 手工录入）")
                        .font(.system(size: 15, weight: .semibold))
                    Text("按 20 位全电发票号码核对，原样保留查验状态；绝不自动上传或改动 VAT 系统")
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
                Text("手工录入 VAT 记录（8字段）").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            Divider()

            if mode == 0 {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        TemplateDownloadCard(
                            kind: .vat,
                            note: "8列完整模板：发票号（20位全电号）、开票日期、发票抬头、价税合计、查验状态、查验结果、查验时间、上传日期。"
                        )

                        GroupBox("从文件只读导入（.json / .xlsx / .csv）") {
                            VStack(alignment: .leading, spacing: 10) {
                                if let vat = store.vatDataset {
                                    Text("当前已载入：\(vat.fileName)（共 \(vat.records.count) 条查验记录）")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(AppColor.muted)
                                }
                                Button {
                                    if let url = FilePickerHelper.pickFile(
                                        title: "只读导入 VAT(ETI) 文件",
                                        message: "请选择助理导出的 VAT 文件或填好的 VAT 导入模板 (.json / .xlsx / .csv)",
                                        extensions: ["json", "xlsx", "csv", "tsv"]
                                    ) {
                                        store.importVATFile(from: url)
                                        dismiss()
                                    }
                                } label: {
                                    Label("选择 VAT 文件并只读导入…", systemImage: "doc.badge.plus")
                                }
                                .buttonStyle(.applePrimary)
                            }
                            .padding(6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(16)
                }
            } else {
                VStack(spacing: 0) {
                    Form {
                        Section("必填字段（2项）") {
                            TextField("发票号（必填，20位全电发票号码）", text: $invoiceNumber)
                            Picker("查验状态（必填，按 ETI 收票管理列填）", selection: $checkStatus) {
                                ForEach(vatStatusOptions, id: \.self) { s in
                                    Text(s).tag(s)
                                }
                            }
                        }

                        Section("选填字段（6项）") {
                            HStack {
                                Toggle("开票日期（选填）", isOn: $hasInvoiceDate)
                                Spacer()
                                if hasInvoiceDate {
                                    DatePicker("", selection: $invoiceDate, displayedComponents: .date)
                                        .labelsHidden()
                                        .environment(\.locale, Locale(identifier: "zh_CN"))
                                }
                            }
                            TextField("发票抬头（选填）", text: $invoiceTitle)
                            TextField("价税合计（选填，可空）", text: $totalAmount)
                            TextField("查验结果（选填，如 真票 / …）", text: $checkResult)
                            TextField("查验时间（选填，YYYY-MM-DD HH:MM）", text: $checkTime)
                            HStack {
                                Toggle("上传日期（选填，可空）", isOn: $hasUploadDate)
                                Spacer()
                                if hasUploadDate {
                                    DatePicker("", selection: $uploadDate, displayedComponents: .date)
                                        .labelsHidden()
                                        .environment(\.locale, Locale(identifier: "zh_CN"))
                                }
                            }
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
                        Text("只写合规助手本地数据，绝不碰 verifyee.com")
                            .font(.system(size: 11))
                            .foregroundStyle(AppColor.muted)
                        Spacer()
                        Button("取消") { dismiss() }
                        Button("校验并保存到本地") {
                            saveManualVAT()
                        }
                        .buttonStyle(.applePrimary)
                        .keyboardShortcut(.defaultAction)
                    }
                    .padding(12)
                }
            }
        }
        .frame(width: 650, height: 610)
        .appleSheetSurface()
    }

    private func saveManualVAT() {
        let cleanInv = invoiceNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanInv.count == 20, cleanInv.allSatisfy(\.isNumber) else {
            validationError = "发票号必须是 20 位数字全电发票号码（当前 \(cleanInv.count) 位）"
            return
        }
        let cleanTitle = invoiceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAmount = totalAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanRes = checkResult.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTime = checkTime.trimmingCharacters(in: .whitespacesAndNewlines)
        let unavailReason: String? = (checkStatus == "看不到") ? (cleanRes.isEmpty ? "当前账号看不到" : cleanRes) : nil

        let rec = VATFileRecord(
            invoiceNumber: cleanInv,
            invoiceDateText: hasInvoiceDate ? DateParsing.formatDate(invoiceDate) : nil,
            invoiceTitle: cleanTitle.isEmpty ? nil : cleanTitle,
            totalAmount: cleanAmount.isEmpty ? nil : cleanAmount,
            checkStatus: checkStatus,
            checkResult: cleanRes,
            checkTime: cleanTime,
            uploadDateText: hasUploadDate ? DateParsing.formatDate(uploadDate) : nil,
            unavailableReason: unavailReason
        )
        validationError = nil
        store.manualAddVATRecord(rec)
        dismiss()
    }
}

// MARK: - B5. 对账表 Hub Sheet (19-Col Template + Diff Preview Before Batch Import + 19-Field Manual Entry)

struct SOImportHubSheet: View {
    @Bindable var store: ComplianceStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Int = 0 // 0 = 批量文件导入(含差异预览) + 模板下载, 1 = 手工逐行录入(19字段)
    @State private var pendingURL: URL?
    @State private var pendingResult: SOImportResult?
    @State private var pendingPreview: SOImportDiffPreview?
    @State private var loadError: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("对账表导入（19列空白模板 / 差异预览导入 / 手工逐行录入）")
                        .font(.system(size: 15, weight: .semibold))
                    Text("批量导回文件时先预览新增与修改差异，经您点击确认才写入本地，绝不静默覆盖、绝不改原表")
                        .font(.system(size: 11.2))
                        .foregroundStyle(AppColor.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(14)

            Picker("", selection: $mode) {
                Text("批量导入（带差异预览）+ 19列模板").tag(0)
                Text("手工逐行录入（19字段完整表单）").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            Divider()

            if mode == 0 {
                batchImportAndDiffTab
            } else {
                SOEditorSheet(existing: nil, embedded: true) { newRec in
                    store.upsertRecord(newRec)
                    dismiss()
                }
            }
        }
        .frame(width: 740, height: 680)
        .appleSheetSurface()
    }

    private var batchImportAndDiffTab: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TemplateDownloadCard(
                        kind: .soTable,
                        note: "19列完整对账表模板（SO号、订单编号、下单日、商品明细…30天截止日与剩几天由应用自动算不用填）。与「+ 新增SO」批量新增共用同一份模板。"
                    )

                    GroupBox("第一步：选择对账表文件进行只读解析与差异预览（不会立刻写入）") {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                if let url = pendingURL {
                                    Label(url.lastPathComponent, systemImage: "doc.text.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                } else {
                                    Text("尚未选择文件（支持 taohuo-duizhang.xlsx 或填好的 19 列模板 .xlsx / .csv）")
                                        .font(.system(size: 11.8))
                                        .foregroundStyle(AppColor.muted)
                                }
                                Spacer()
                                Button(pendingURL == nil ? "选择文件并预览差异…" : "换一个文件…") {
                                    pickAndPreview()
                                }
                                .buttonStyle(.applePrimary)
                            }
                            if let err = loadError {
                                Text("解析失败：\(err)")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(AppColor.red)
                            }
                        }
                        .padding(6)
                    }

                    if let preview = pendingPreview {
                        diffPreviewBox(preview)
                    }
                }
                .padding(16)
            }

            Divider()

            HStack {
                if let preview = pendingPreview {
                    Text("差异预览就绪：新增 \(preview.addedRows.count) 条 · 修改 \(preview.modifiedRows.count) 条 · 未变 \(preview.unchangedCount) 条")
                        .font(.system(size: 11.5, weight: .semibold))
                } else {
                    Text("请先选择文件查看差异预览，再确认写入")
                        .font(.system(size: 11.2))
                        .foregroundStyle(AppColor.muted)
                }
                Spacer()
                Button("取消") { dismiss() }
                Button("确认写入本地") {
                    if let res = pendingResult, let prev = pendingPreview {
                        store.commitSOImport(from: pendingURL, result: res, preview: prev)
                        dismiss()
                    }
                }
                .buttonStyle(.applePrimary)
                .disabled(pendingPreview == nil)
                .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
    }

    @ViewBuilder
    private func diffPreviewBox(_ preview: SOImportDiffPreview) -> some View {
        GroupBox("第二步：差异预览（确认无误再点右下角「确认写入本地」）") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    StatusPill(text: "新增 \(preview.addedRows.count) 条", tone: .green, compact: true)
                    StatusPill(text: "修改 \(preview.modifiedRows.count) 条", tone: .orange, compact: true)
                    StatusPill(text: "未变动 \(preview.unchangedCount) 条", tone: .gray, compact: true)
                    if preview.skippedTemplateCount > 0 {
                        StatusPill(text: "跳过示例行 \(preview.skippedTemplateCount) 条", tone: .grayDashed, compact: true)
                    }
                    Spacer()
                    Text("工作表：\(preview.sheetName)")
                        .font(.system(size: 11))
                        .foregroundStyle(AppColor.muted)
                }

                if !preview.hasChanges {
                    Text("文件内容与本地已有记录完全一致，无新增或修改行。")
                        .font(.system(size: 12))
                        .foregroundStyle(AppColor.muted)
                } else {
                    if !preview.addedRows.isEmpty {
                        Text("将新增（\(preview.addedRows.count) 条）：")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(AppColor.green)
                        ForEach(preview.addedRows.prefix(25)) { row in
                            HStack(spacing: 8) {
                                Text("+ \(row.displayIdentifier)")
                                    .font(.system(size: 11.2, weight: .semibold, design: .monospaced))
                                Text("下单 \(DateParsing.formatDate(row.incoming.orderDate))")
                                    .font(.system(size: 10.8, design: .monospaced))
                                    .foregroundStyle(AppColor.muted)
                                if let prod = row.incoming.productDetails, !prod.isEmpty {
                                    Text(prod).font(.system(size: 10.8)).lineLimit(1)
                                }
                                Spacer()
                            }
                        }
                        if preview.addedRows.count > 25 {
                            Text("… 以及其余 \(preview.addedRows.count - 25) 条新增行")
                                .font(.system(size: 10.5))
                                .foregroundStyle(AppColor.muted)
                        }
                    }

                    if !preview.modifiedRows.isEmpty {
                        Text("将修改（\(preview.modifiedRows.count) 条）：")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(AppColor.orange)
                        ForEach(preview.modifiedRows.prefix(25)) { row in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("✎ \(row.displayIdentifier)")
                                    .font(.system(size: 11.2, weight: .semibold, design: .monospaced))
                                Text(row.changedFields.joined(separator: "；"))
                                    .font(.system(size: 10.6))
                                    .foregroundStyle(AppColor.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.vertical, 2)
                        }
                        if preview.modifiedRows.count > 25 {
                            Text("… 以及其余 \(preview.modifiedRows.count - 25) 条修改行")
                                .font(.system(size: 10.5))
                                .foregroundStyle(AppColor.muted)
                        }
                    }
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func pickAndPreview() {
        guard let url = FilePickerHelper.pickFile(
            title: "选择对账表预览差异",
            message: "请选择 taohuo-duizhang.xlsx 或填好的 19 列对账表模板（先预览差异，确认才写入）",
            extensions: ["xlsx", "csv", "tsv"]
        ) else { return }
        do {
            let (res, prev) = try store.previewSOImport(from: url)
            pendingURL = url
            pendingResult = res
            pendingPreview = prev
            loadError = nil
        } catch {
            loadError = error.localizedDescription
            pendingPreview = nil
            pendingResult = nil
        }
    }
}
