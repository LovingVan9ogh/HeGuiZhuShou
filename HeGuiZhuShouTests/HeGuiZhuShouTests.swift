import XCTest
import SwiftUI
import AppKit
@testable import HeGuiZhuShou

final class HeGuiZhuShouTests: XCTestCase {

    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone.current
        return c
    }

    private func makeDate(_ y: Int, _ m: Int, _ d: Int) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d))!
    }

    // MARK: - 1. Real Reference Excel (/tmp/taohuo-duizhang.xlsx) Read-Only Test

    func testReadReferenceSOTableWithoutModifyingFile() throws {
        let url = URL(fileURLWithPath: "/tmp/taohuo-duizhang.xlsx")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("/tmp/taohuo-duizhang.xlsx not present")
        }

        let beforeBytes = try Data(contentsOf: url)
        let result = try SOExcelImporter.importFile(at: url)

        XCTAssertEqual(result.sheetName, "SO对账表")
        XCTAssertEqual(result.records.count, 1)
        let sample = try XCTUnwrap(result.records.first)
        XCTAssertEqual(sample.soNumber, "示例-SO")
        XCTAssertEqual(sample.pplOpty, "OPTY-示例")
        XCTAssertEqual(sample.pplInitialCustomer, "假PPL客户")
        XCTAssertEqual(sample.erpReportedCustomer, "自己子公司")
        XCTAssertEqual(sample.realBuyer, "张三(真实买家)")
        XCTAssertEqual(sample.invoiceTitle, "王二麻子(发票抬头)")
        XCTAssertTrue(sample.isTemplateRow)
        XCTAssertGreaterThanOrEqual(result.workflowNotes.count, 5)

        let afterBytes = try Data(contentsOf: url)
        XCTAssertEqual(beforeBytes, afterBytes)
    }

    // MARK: - 2. Real GDV Reseller Template (/tmp/gdv-template.xlsx) & User-Picked Week (Item 13)

    func testReadRealGDVResellerTemplateSimpleSheetWithUserPickedWeek() throws {
        let url = URL(fileURLWithPath: "/tmp/gdv-template.xlsx")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("/tmp/gdv-template.xlsx not present")
        }

        let pickedDate = makeDate(2026, 12, 2) // Wednesday of W49 (Mon Nov 30 .. Thu Dec 3)
        let gdv = try GDVTemplateImporter.importFile(at: url, selectedWeekDate: pickedDate, calendar: cal)
        XCTAssertEqual(gdv.sheetName, "Simple")
        XCTAssertEqual(gdv.rows.count, 16)
        XCTAssertEqual(gdv.selectedWeekDate, pickedDate)
        XCTAssertTrue(gdv.weekLabel.contains("11-30~12-03"))

        let buckets = ReconciliationEngine.aggregateGDVBuckets(
            records: [],
            erpDataset: nil,
            gdvDataset: gdv,
            selectedWeekDate: pickedDate,
            referenceDate: makeDate(2026, 12, 3),
            calendar: cal
        )
        let mg044 = try XCTUnwrap(buckets.first { $0.storeID == "4034802" && $0.mpn == "MG044CH/A" })
        XCTAssertEqual(mg044.gdvRowNumbers, [4, 5, 8])
        XCTAssertEqual(mg044.gdvSoldTotal, 0)
        XCTAssertEqual(mg044.gdvReturnTotal, 0)
        XCTAssertEqual(mg044.gdvNetSold, 0)
        XCTAssertEqual(mg044.gdvStockTotal, 150)
        XCTAssertEqual(mg044.status, .noERPOutbound)
        XCTAssertEqual(mg044.stockStatus, .erpStockUnavailable)

        let mg034 = try XCTUnwrap(buckets.first { $0.storeID == "4034802" && $0.mpn == "MG034CH/A" })
        XCTAssertEqual(mg034.gdvRowNumbers, [9, 10, 11, 12])
        XCTAssertEqual(mg034.gdvStockTotal, 173)
    }

    // MARK: - 3. GDV Weekly Comparison (Mon..Thu), Stock E-Col Check & Fake Outbound Exclusion (Items 10, 11, 12, 13)

    func testGDVWeeklyRealOutboundStockCheckAndExcludeFakeOutbound() throws {
        let weekDate = makeDate(2026, 12, 3) // Thu of W49: Mon 2026-11-30 .. Thu 2026-12-03
        let window = DateParsing.gdvWeekWindow(containing: weekDate, calendar: cal)
        XCTAssertEqual(window.monday, makeDate(2026, 11, 30))
        XCTAssertEqual(window.thursday, makeDate(2026, 12, 3))

        let gdv = GDVDataset(
            fileName: "Reseller_Template_IgnoredFilenameDate_20260803.xlsx",
            weekLabel: window.shortLabel,
            weekAnchorDate: window.monday,
            selectedWeekDate: weekDate,
            fileWeekDate: weekDate,
            sheetName: "Simple",
            importedAt: weekDate,
            rows: [
                // MG044CH/A: GDV sold 0, stock 50
                GDVTemplateRow(rowNumber: 4, storeID: "4034802", mpn: "MG044CH/A", soldQty: 0, returnQty: 0, stockQty: 50, customerType: "", errorMessage: ""),
                // MG0A4CH/A: GDV netSold 8, stock 20 (matches weekly real outbound 8 AND stock balance 20!)
                GDVTemplateRow(rowNumber: 3, storeID: "4034802", mpn: "MG0A4CH/A", soldQty: 10, returnQty: 2, stockQty: 20, customerType: "EN", errorMessage: ""),
                // MK2Q4CH/A: GDV netSold 3, stock 10 (sold matches 3, but stock 10 != ERP cumulative balance 15 -> stock RED!)
                GDVTemplateRow(rowNumber: 13, storeID: "4034802", mpn: "MK2Q4CH/A", soldQty: 3, returnQty: 0, stockQty: 10, customerType: "BB", errorMessage: "")
            ]
        )

        let erp = ERPDataset(
            fileName: "erp-20261203.json",
            importedAt: weekDate,
            exportedAt: weekDate,
            sourceLabel: "助理只读拉取（muse_ro）",
            records: [
                // 1. Earlier-month outbound (Sept 15) MUST NOT be counted in W49 weekly GDV sold!
                ERPFileRecord(soNumber: "SO-OLD", storeID: "4034802", mpn: "MG044CH/A", isInbound: true, inboundDate: makeDate(2026, 9, 10), isOutboundReported: true, outboundDate: makeDate(2026, 9, 15), outboundCustomer: "顺安医疗", inboundQuantity: 60, outboundQuantity: 10, returnQuantity: 0),
                // 2. Same-week (Dec 1) FAKE outbound to subsidiary MUST BE EXCLUDED from GDV sold (Item 12)!
                ERPFileRecord(soNumber: "SO-FAKE", storeID: "4034802", mpn: "MG044CH/A", isInbound: true, inboundDate: makeDate(2026, 11, 29), isOutboundReported: true, outboundDate: makeDate(2026, 12, 1), outboundCustomer: "自己子公司A", outboundQuantity: 12, returnQuantity: 0, isFakeOutbound: true),
                // 3. Same-week (Nov 30) real outbound 8 + inbound 28 -> netSold 8 matches GDV 8, cumulative balance 28 - 8 = 20 matches GDV E-col 20!
                ERPFileRecord(soNumber: "SO-REAL-MATCH", storeID: "4034802", mpn: "MG0A4CH/A", isInbound: true, inboundDate: makeDate(2026, 11, 28), isOutboundReported: true, outboundDate: makeDate(2026, 11, 30), outboundCustomer: "顺安医疗", inboundQuantity: 28, outboundQuantity: 10, returnQuantity: 2),
                // 4. Same-week (Dec 2) real outbound 3 + inbound 18 -> netSold 3 matches, but balance 18 - 3 = 15 != GDV E-col 10 -> stock RED!
                ERPFileRecord(soNumber: "SO-STOCK-DIFF", storeID: "4034802", mpn: "MK2Q4CH/A", isInbound: true, inboundDate: makeDate(2026, 11, 28), isOutboundReported: true, outboundDate: makeDate(2026, 12, 2), outboundCustomer: "顺安医疗", inboundQuantity: 18, outboundQuantity: 3, returnQuantity: 0)
            ]
        )

        let buckets = ReconciliationEngine.aggregateGDVBuckets(
            records: [],
            erpDataset: erp,
            gdvDataset: gdv,
            selectedWeekDate: weekDate,
            referenceDate: weekDate,
            calendar: cal
        )

        // MG044CH/A: Sept outbound ignored + Dec 1 fake outbound excluded -> weekly real outbound = 0 == GDV 0, balance 60 - 10 = 50 == GDV E-col 50 -> NOT RED!
        let bMG044 = try XCTUnwrap(buckets.first { $0.mpn == "MG044CH/A" })
        XCTAssertEqual(bMG044.erpNetOutbound, 0)
        XCTAssertEqual(bMG044.excludedFakeOutboundQty, 12)
        XCTAssertEqual(bMG044.erpCumulativeStockBalance, 50)
        XCTAssertEqual(bMG044.stockStatus, .matched)
        XCTAssertFalse(bMG044.isRedAlert)

        // MG0A4CH/A: sold 8 == 8 AND stock 20 == 20 -> GREEN!
        let bMG0A4 = try XCTUnwrap(buckets.first { $0.mpn == "MG0A4CH/A" })
        XCTAssertEqual(bMG0A4.status, .matched)
        XCTAssertEqual(bMG0A4.stockStatus, .matched)
        XCTAssertFalse(bMG0A4.isRedAlert)

        // MK2Q4CH/A: sold 3 == 3, stock 10 != 15 -> stock mismatch RED!
        let bMK2Q = try XCTUnwrap(buckets.first { $0.mpn == "MK2Q4CH/A" })
        XCTAssertEqual(bMK2Q.status, .matched)
        XCTAssertEqual(bMK2Q.stockStatus, .mismatch)
        XCTAssertEqual(bMK2Q.stockDelta, -5)
        XCTAssertTrue(bMK2Q.isRedAlert)
    }

    // MARK: - 4. Assistant ERP JSON File Parsing (No SQL, No Passwords)

    func testERPAssistantJSONParsing() throws {
        let data = Data(ERPFileImporter.referenceJSONExample.utf8)
        let dataset = try ERPFileImporter.parseJSON(data: data, fileName: "erp-export-20261203.json")
        XCTAssertEqual(dataset.records.count, 1)
        let first = try XCTUnwrap(dataset.records.first)
        XCTAssertEqual(first.soNumber, "SO-20261106-08")
        XCTAssertEqual(first.vendorOrderNumber, "VND-20261106-8841")
        XCTAssertEqual(first.outboundNumber, "CK-20261130-0092")
        XCTAssertEqual(first.storeID, "4034802")
        XCTAssertEqual(first.mpn, "MG044CH/A")
        XCTAssertEqual(first.computedNetOutbound, 12)
        XCTAssertEqual(first.isInbound, true)
        XCTAssertEqual(first.isOutboundReported, true)
    }

    // MARK: - 5. VAT Daily Reminder & Dual 30-Day Deadlines (Items 15, 16, 17)

    func testVATDailyReminderAndDual30DayDeadlines() throws {
        // ERP outbound 2026-11-01 (+30d = 2026-12-01), Invoice 2026-11-10 (+30d = 2026-12-10)
        // Earlier deadline = 2026-12-01 (ERP outbound), with 2026-12-10 preserved as second deadline!
        let rec = SORecord(
            soNumber: "SO-VAT-DUAL",
            erpOutboundDate: makeDate(2026, 11, 1),
            erpReportedCustomer: "张三商贸",
            realBuyer: "张三商贸",
            invoiceDate: makeDate(2026, 11, 10),
            invoiceNumber: "26310000999900000001",
            invoiceTitle: "张三商贸"
        )
        var delivered: Set<String> = []

        // Day 1 (Nov 20, 11 days left before Dec 1): fires ONCE on Nov 20
        let aNov20 = ReconciliationEngine.assess(record: rec, gdvDataset: nil, bucketIndex: [:], referenceDate: makeDate(2026, 11, 20), calendar: cal)
        let info = try XCTUnwrap(aNov20.etiCountdown.deadlineInfo)
        XCTAssertEqual(info.erpDeadline, makeDate(2026, 12, 1))
        XCTAssertEqual(info.invoiceDeadline, makeDate(2026, 12, 10))
        XCTAssertEqual(info.effectiveDeadline, makeDate(2026, 12, 1))
        XCTAssertEqual(info.effectiveSource, .erpOutbound)

        let pendingDay1 = ReminderEngine.pendingNotifications(from: aNov20.activeReminders.filter { $0.kind == .vatDaily }, alreadyDelivered: delivered)
        XCTAssertEqual(pendingDay1.count, 1)
        delivered.formUnion(pendingDay1.map(\.dedupKey))

        // Same day re-check: deduped (0 new notifications on Nov 20!)
        XCTAssertTrue(ReminderEngine.pendingNotifications(from: aNov20.activeReminders.filter { $0.kind == .vatDaily }, alreadyDelivered: delivered).isEmpty)

        // Day 2 (Nov 21): fires ONCE AGAIN on Nov 21 (daily reminder!)
        let aNov21 = ReconciliationEngine.assess(record: rec, gdvDataset: nil, bucketIndex: [:], referenceDate: makeDate(2026, 11, 21), calendar: cal)
        let pendingDay2 = ReminderEngine.pendingNotifications(from: aNov21.activeReminders.filter { $0.kind == .vatDaily }, alreadyDelivered: delivered)
        XCTAssertEqual(pendingDay2.count, 1)
        delivered.formUnion(pendingDay2.map(\.dedupKey))

        // Reverse case: Invoice earlier (Nov 1) than ERP outbound (Nov 8) -> effective deadline = Invoice+30d (Dec 1)!
        let invEarlier = SORecord(
            soNumber: "SO-INV-EARLIER",
            erpOutboundDate: makeDate(2026, 11, 8),
            invoiceDate: makeDate(2026, 11, 1)
        )
        let aInvEarlier = ReconciliationEngine.assess(record: invEarlier, gdvDataset: nil, bucketIndex: [:], referenceDate: makeDate(2026, 11, 26), calendar: cal)
        XCTAssertEqual(aInvEarlier.etiCountdown.deadlineInfo?.effectiveDeadline, makeDate(2026, 12, 1))
        XCTAssertEqual(aInvEarlier.etiCountdown.deadlineInfo?.effectiveSource, .invoiceDate)
        XCTAssertTrue(aInvEarlier.etiCountdown.isRedAlert) // 5 days left <= 7 -> 快超期!

        // Overdue (Dec 3 -> 2 days overdue)
        let aDec3 = ReconciliationEngine.assess(record: rec, gdvDataset: nil, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertEqual(aDec3.etiCountdown.shortBadgeText, "已超期 2 天")
        XCTAssertTrue(aDec3.etiCountdown.isRedAlert)

        // Once uploaded, daily VAT reminder stops cleanly!
        var uploadedRec = rec
        uploadedRec.etiUploadDate = makeDate(2026, 11, 25)
        let aUploaded = ReconciliationEngine.assess(record: uploadedRec, gdvDataset: nil, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertTrue(aUploaded.activeReminders.filter { $0.kind == .vatDaily }.isEmpty)
    }

    // MARK: - 6. Status Tiers (完成 / 对齐 / 套货中 / 快超期 / 待处理) — Items 1, 2, 3, 4

    func testStatusTiersAlignmentCompletionAndTaohuoInProgress() {
        let gdv = GDVDataset(
            fileName: "gdv.xlsx",
            weekLabel: "2026-W49（11-30~12-03）",
            weekAnchorDate: makeDate(2026, 11, 30),
            selectedWeekDate: makeDate(2026, 12, 3),
            fileWeekDate: makeDate(2026, 12, 3),
            sheetName: "Simple",
            importedAt: makeDate(2026, 12, 3),
            rows: []
        )

        // 1. 完成 = 对齐 + VAT 查验成功
        var completedSO = SORecord(
            soNumber: "SO-DONE",
            pplOpty: "OPTY-DONE",
            pplInitialCustomer: "智悦互动",
            erpOutboundDate: makeDate(2026, 11, 20),
            erpReportedCustomer: "智悦互动",
            realBuyer: "智悦互动",
            invoiceDate: makeDate(2026, 11, 22),
            invoiceNumber: "26222000000807386506",
            invoiceTitle: "智悦互动",
            etiUploadDate: makeDate(2026, 11, 23)
        )
        completedSO.etiLiveSnapshot = ETILiveSnapshot(
            readState: .readOK,
            sourceFileName: "vat.json",
            invoiceNumber: "26222000000807386506",
            checkKind: .verifiedSuccess,
            verifyStatusText: "查验成功",
            isVerifiedSuccess: true
        )
        let aDone = ReconciliationEngine.assess(record: completedSO, gdvDataset: gdv, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertEqual(aDone.statusTier, .completed)
        XCTAssertTrue(aDone.isCompleted)
        XCTAssertTrue(aDone.isTripleAligned)

        // 2. 对齐 = ERP + PPL + GDV 对上，但 VAT 未传（不算完成！）
        let alignedOnlySO = SORecord(
            soNumber: "SO-ALIGNED",
            pplOpty: "OPTY-ALIGNED",
            pplInitialCustomer: "川悦传媒",
            erpOutboundDate: makeDate(2026, 11, 30),
            erpReportedCustomer: "川悦传媒",
            realBuyer: "川悦传媒"
        )
        let aAligned = ReconciliationEngine.assess(record: alignedOnlySO, gdvDataset: gdv, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertEqual(aAligned.statusTier, .aligned)
        XCTAssertTrue(aAligned.isTripleAligned)
        XCTAssertFalse(aAligned.isCompleted)

        // 3. 套货中 = 假报给子公司 / ERP报出与PPL不一致
        let taohuoSO = SORecord(
            soNumber: "SO-TAOHUO",
            pplOpty: "OPTY-FAKE",
            pplInitialCustomer: "明远电子(假)",
            erpOutboundDate: makeDate(2026, 11, 30),
            erpReportedCustomer: "自己子公司A",
            realBuyer: "张三商贸"
        )
        let aTaohuo = ReconciliationEngine.assess(record: taohuoSO, gdvDataset: gdv, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertEqual(aTaohuo.statusTier, .taohuoInProgress)
        XCTAssertTrue(aTaohuo.isTaohuoInProgress)
        XCTAssertFalse(aTaohuo.isCompleted)
    }

    // MARK: - 7. Invoice Anchor Questions, ERP Return+Reissue, PPL Cancel+Recreate, ERP 3-Day Reference (Items 5-9)

    func testInvoiceAnchorQuestionsERPReturnReissuePPLCancelAndERP3DayReference() throws {
        let gdv = GDVDataset(
            fileName: "gdv.xlsx",
            weekLabel: "2026-W49（11-30~12-03）",
            weekAnchorDate: makeDate(2026, 11, 30),
            selectedWeekDate: makeDate(2026, 12, 3),
            fileWeekDate: makeDate(2026, 12, 3),
            sheetName: "Simple",
            importedAt: makeDate(2026, 12, 3),
            rows: []
        )

        // Item 5: Invoice present, but ERP NOT outbound and PPL missing -> app ASKS user what's going on!
        let invMissingBoth = SORecord(
            soNumber: "SO-INV-ASK",
            invoiceDate: makeDate(2026, 12, 1),
            invoiceNumber: "26222000000999999999",
            invoiceTitle: "新买家李四公司"
        )
        let aAsk = ReconciliationEngine.assess(record: invMissingBoth, gdvDataset: gdv, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertTrue(aAsk.issues.contains { $0.kind == .invoiceAnchorMissingERP })
        XCTAssertTrue(aAsk.issues.contains { $0.kind == .invoiceAnchorMissingPPL })
        XCTAssertEqual(aAsk.invoiceAnchorQuestions.count, 2)
        XCTAssertTrue(aAsk.nextActionText.contains("请问怎么回事"))
        XCTAssertEqual(aAsk.suggestedPPLTarget, "新买家李四公司")

        // Item 6, 7, 8: Invoice title != ERP customer + cancelled PPL ("交易失败") never valid
        let pplJSON = """
        {
          "records": [
            { "opty": "OPTY-OLD-CANCEL", "customer": "张三公司", "mpn": "MG044CH/A", "quantity": 5, "stage": "交易失败", "isFulfilled": false }
          ]
        }
        """
        let pplDS = try PPLFileImporter.parseJSON(data: Data(pplJSON.utf8), fileName: "ppl.json")
        let soMismatch = SORecord(
            soNumber: "SO-RETURN-REISSUE",
            pplOpty: "OPTY-OLD-CANCEL",
            pplInitialCustomer: "张三公司",
            erpOutboundDate: makeDate(2026, 11, 25),
            erpReportedCustomer: "自己子公司A",
            invoiceDate: makeDate(2026, 12, 1),
            invoiceNumber: "26222000000888888888",
            invoiceTitle: "李四真实公司"
        )
        let applied = ReconciliationEngine.applyPPLDataset(pplDS, to: [soMismatch])
        XCTAssertTrue(applied[0].pplLiveSnapshot.isCancelledPPL)
        let aReturn = ReconciliationEngine.assess(record: applied[0], gdvDataset: gdv, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertTrue(aReturn.issues.contains { $0.kind == .erpReturnReissueNeeded })
        XCTAssertTrue(aReturn.issues.contains { $0.kind == .invoiceAnchorMissingPPL }) // Cancelled PPL does NOT count as valid!
        XCTAssertEqual(aReturn.suggestedPPLTarget, "李四真实公司")
        XCTAssertTrue(aReturn.nextActionText.contains("退货"))
        XCTAssertTrue(aReturn.nextActionText.contains("取消旧PPL"))
        XCTAssertTrue(aReturn.nextActionText.contains("李四真实公司"))

        // Item 9: ERP outbound 3-day rule -> reference only, NO hard red at day 2 or day 5!
        let soNotOutboundYet = SORecord(
            soNumber: "SO-ERP-3DAY-REF",
            erpInboundDate: makeDate(2026, 11, 28) // 5 days ago on Dec 3
        )
        let aRef = ReconciliationEngine.assess(record: soNotOutboundYet, gdvDataset: gdv, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertTrue(aRef.erpOutboundReferenceNote.contains("未报出"))
        XCTAssertTrue(aRef.erpOutboundReferenceNote.contains("参考3天"))
        XCTAssertFalse(aRef.hasCriticalIssue) // NEVER hard red for 3-day ERP outbound!
    }

    // MARK: - 8. PPL Display Scope: Forecast PPLs Shown, Historical Unclaimed Hidden (Items 18 & 19)

    func testPPLForecastShownAndHistoricalUnclaimedHidden() throws {
        let pplJSON = """
        {
          "records": [
            { "opty": "OPTY-FC-1", "opportunityName": "办公用品预测", "customer": "某客户", "mpn": "", "quantity": 0, "stage": "交易失败" },
            { "opty": "OPTY-FC-2", "customer": "吉林省元康医药有限公司", "mpn": "", "quantity": 0, "stage": "资格审查" },
            { "opty": "OPTY-CLAIMED", "customer": "顺安医疗", "mpn": "MHQK4CH/A", "quantity": 6, "stage": "已履单", "isFulfilled": true },
            { "opty": "OPTY-HIST-2025-1", "customer": "历史非云易购客户A", "mpn": "MX123CH/A", "quantity": 50, "stage": "已履单", "isFulfilled": true },
            { "opty": "OPTY-HIST-2025-2", "customer": "历史非云易购客户B", "mpn": "MX456CH/A", "quantity": 30, "stage": "交易失败", "isFulfilled": false }
          ]
        }
        """
        let ds = try PPLFileImporter.parseJSON(data: Data(pplJSON.utf8), fileName: "ppl.json")
        let localSO = SORecord(soNumber: "SO-1", pplOpty: "OPTY-CLAIMED", pplInitialCustomer: "顺安医疗")
        let overview = ReconciliationEngine.classifyPPLOverview(dataset: ds, records: [localSO])

        // Forecast PPLs (办公用品 + no product lines) ARE shown!
        XCTAssertEqual(overview.forecastRecords.map(\.opty), ["OPTY-FC-1", "OPTY-FC-2"])
        // Claimed SO-linked PPL IS shown!
        XCTAssertEqual(overview.claimedActive.map(\.record.opty), ["OPTY-CLAIMED"])
        // Historical unclaimed PPLs (2 records) are HIDDEN (not in forecast or claimed lists)!
        XCTAssertEqual(overview.hiddenHistoricalUnclaimedCount, 2)
    }

    @MainActor
    func testThemeDefaultsToDark() {
        UserDefaults.standard.removeObject(forKey: ThemeStore.appearanceDefaultsKey)
        let theme = ThemeStore()
        XCTAssertEqual(theme.appearanceMode, .dark)
    }

    // MARK: - 9. Stage 2 PPL & VAT Regression Tests

    func testPPLImportMatchingMismatchAndUnavailable() throws {
        let pplJSON = """
        {
          "exportedAt": "2026-12-03T14:00:00+08:00",
          "source": "助理只读导出（Partner Gateway）",
          "records": [
            {
              "opty": "OPTY-1001",
              "customer": "假客户A",
              "mpn": "MG044CH/A",
              "quantity": 10,
              "deliveryDate": "2026-11-28",
              "isFulfilled": false,
              "stage": "Commit"
            },
            {
              "opty": "OPTY-2002",
              "customer": "顺安医疗",
              "mpn": "MHQK4CH/A",
              "quantity": 6,
              "deliveryDate": "2026-11-30",
              "isFulfilled": true,
              "stage": "已履单"
            },
            {
              "opty": "OPTY-3003",
              "mpn": "MXXX",
              "quantity": 1,
              "unavailableReason": "伙伴门户权限受限，该机会产品行看不到"
            }
          ]
        }
        """
        let pplDataset = try PPLFileImporter.parseJSON(data: Data(pplJSON.utf8), fileName: "ppl-20261203.json")
        XCTAssertEqual(pplDataset.records.count, 3)

        let so1 = SORecord(
            soNumber: "SO-PPL-1",
            pplOpty: "OPTY-1001",
            pplInitialCustomer: "假客户A",
            erpOutboundDate: makeDate(2026, 11, 30),
            erpReportedCustomer: "自己子公司A",
            realBuyer: "真实买家A",
            localStoreID: "4034802",
            localMPN: "MG044CH/A",
            localNetOutboundQty: 12
        )
        let so2 = SORecord(
            soNumber: "SO-PPL-2",
            pplOpty: "",
            pplInitialCustomer: "顺安医疗",
            erpOutboundDate: makeDate(2026, 11, 30),
            erpReportedCustomer: "顺安医疗",
            realBuyer: "顺安医疗",
            localStoreID: "4034802",
            localMPN: "MHQK4CH/A",
            localNetOutboundQty: 6
        )
        let so3 = SORecord(soNumber: "SO-PPL-3", pplOpty: "OPTY-3003", pplInitialCustomer: "客户C")
        let so4 = SORecord(soNumber: "SO-PPL-4", pplOpty: "OPTY-9999")

        let applied = ReconciliationEngine.applyPPLDataset(pplDataset, to: [so1, so2, so3, so4])

        XCTAssertEqual(applied[0].pplLiveSnapshot.readState, .readOK)
        let a1 = ReconciliationEngine.assess(record: applied[0], gdvDataset: nil, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertTrue(a1.issues.contains { $0.kind == .pplMismatch })
        XCTAssertTrue(a1.pplMismatchReasons.contains { $0.contains("PPL数量(10) ≠ ERP净出库(12)") })

        XCTAssertEqual(applied[1].pplLiveSnapshot.readState, .readOK)
        XCTAssertEqual(applied[1].pplLiveSnapshot.matchedBy, "客户+MPN+数量")
        let a2 = ReconciliationEngine.assess(record: applied[1], gdvDataset: nil, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertTrue(a2.pplMismatchReasons.isEmpty)

        XCTAssertTrue(applied[2].pplLiveSnapshot.readState.isUnavailable)
        XCTAssertEqual(applied[3].pplLiveSnapshot.readState, .notFoundInSource)
    }

    func testVATImportMatchingHonestStatusAndUnavailable() throws {
        let vatJSON = """
        {
          "exportedAt": "2026-12-03T14:05:00+08:00",
          "source": "助理只读导出（VAT / verifyee.com）",
          "records": [
            { "invoiceNumber": "26312000000184920001", "checkStatus": "查验成功", "checkResult": "发票真实有效", "checkTime": "2026-11-16 10:22:00" },
            { "invoiceNumber": "26312000000184920002", "checkStatus": "未查验", "checkResult": "超期票，系统内仍为未查验", "checkTime": "" },
            { "invoiceNumber": "26312000000184920003", "checkStatus": "查验失败", "checkResult": "抬头税号不符", "checkTime": "2026-11-20 15:00:00" },
            { "invoiceNumber": "26312000000184920004", "checkStatus": "看不到", "checkResult": "超级管理员权限范围，当前账号看不到", "checkTime": "" }
          ]
        }
        """
        let vatDataset = try VATFileImporter.parseJSON(data: Data(vatJSON.utf8), fileName: "vat-20261203.json")

        let soSuccess = SORecord(soNumber: "SO-VAT-1", invoiceDate: makeDate(2026, 11, 15), invoiceNumber: "26312000000184920001", etiUploadDate: makeDate(2026, 11, 16))
        let soOverdueUnchecked = SORecord(soNumber: "SO-VAT-2", invoiceDate: makeDate(2026, 11, 1), invoiceNumber: "26312000000184920002", etiUploadDate: nil)
        let soFailed = SORecord(soNumber: "SO-VAT-3", invoiceDate: makeDate(2026, 11, 18), invoiceNumber: "26312000000184920003", etiUploadDate: makeDate(2026, 11, 19))
        let soSuperAdmin = SORecord(soNumber: "SO-VAT-4", invoiceDate: makeDate(2026, 11, 20), invoiceNumber: "26312000000184920004", etiUploadDate: makeDate(2026, 11, 21))

        let applied = ReconciliationEngine.applyVATDataset(vatDataset, to: [soSuccess, soOverdueUnchecked, soFailed, soSuperAdmin])

        XCTAssertEqual(applied[0].etiLiveSnapshot.checkKind, .verifiedSuccess)
        XCTAssertEqual(applied[1].etiLiveSnapshot.checkKind, .unchecked)
        XCTAssertEqual(applied[1].etiLiveSnapshot.verifyStatusText, "未查验")
        let a2 = ReconciliationEngine.assess(record: applied[1], gdvDataset: nil, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertTrue(a2.issues.contains { $0.detail.contains("未查验") })

        let a3 = ReconciliationEngine.assess(record: applied[2], gdvDataset: nil, bucketIndex: [:], referenceDate: makeDate(2026, 12, 3), calendar: cal)
        XCTAssertTrue(a3.issues.contains { $0.title == "VAT查验失败" })

        XCTAssertTrue(applied[3].etiLiveSnapshot.readState.isUnavailable)
        XCTAssertEqual(applied[3].etiLiveSnapshot.checkKind, .unavailable)
    }

    // MARK: - 10. Item 14 Verification + Real Weekly GDV (No 3-Month 39-Red Bug) + Visual Verification Renders

    @MainActor
    func testPerSOGDVNeverFlagsMissingStoreOrMPNAndWeeklyGDVVerification() throws {
        // Item 14: default storeID = 4034802, no per-SO GDV anomaly
        let blankStoreSO = SORecord(
            soNumber: "SO-NO-MPN-01",
            erpOutboundDate: makeDate(2026, 12, 1),
            erpReportedCustomer: "顺安医疗",
            realBuyer: "顺安医疗",
            localStoreID: "",
            localMPN: ""
        )
        XCTAssertEqual(blankStoreSO.effectiveStoreID, "4034802")

        // Real ERP + GDV weekly check on W49 (2026-11-30 .. 2026-12-03):
        // ONLY 1 red group (MK2P4CH/A), NOT the obsolete 3-month cumulative 39 red groups!
        let erpURL = URL(fileURLWithPath: "/tmp/hegui-erp-export.json")
        let gdvURL = URL(fileURLWithPath: "/tmp/gdv-template.xlsx")
        if FileManager.default.fileExists(atPath: erpURL.path),
           FileManager.default.fileExists(atPath: gdvURL.path) {
            let realERP = try ERPFileImporter.importFile(at: erpURL)
            let realGDV = try GDVTemplateImporter.importFile(at: gdvURL, selectedWeekDate: makeDate(2026, 12, 3), calendar: cal)
            let weeklyBuckets = ReconciliationEngine.aggregateGDVBuckets(
                records: [],
                erpDataset: realERP,
                gdvDataset: realGDV,
                selectedWeekDate: makeDate(2026, 12, 3),
                referenceDate: makeDate(2026, 12, 3),
                calendar: cal
            )
            XCTAssertEqual(weeklyBuckets.filter(\.isRedAlert).count, 1) // MK2P4CH/A (1 sold on 2026-11-30) — NOT 39!
            XCTAssertTrue(weeklyBuckets.allSatisfy { $0.storeID == "4034802" })
        }

        // Optional visual verification renders against isolated read-only snapshot copy (if provided in /tmp)
        let roCopySource = URL(fileURLWithPath: "/tmp/hegui-stage4-ro-verify.json")
        if FileManager.default.fileExists(atPath: roCopySource.path) {
            let tmpDir = FileManager.default.temporaryDirectory
            let isolatedStoreURL = tmpDir.appendingPathComponent("hegui-stage4-isolated.json")
            try? FileManager.default.removeItem(at: isolatedStoreURL)
            try FileManager.default.copyItem(at: roCopySource, to: isolatedStoreURL)
            defer { try? FileManager.default.removeItem(at: isolatedStoreURL) }

            let liveStore = ComplianceStore(storeURL: isolatedStoreURL, referenceDateProvider: { [self] in makeDate(2026, 12, 3) })
            XCTAssertNotNil(liveStore.erpDataset)
            XCTAssertNotNil(liveStore.gdvDataset)
            XCTAssertNotNil(liveStore.pplDataset)
            XCTAssertNotNil(liveStore.vatDataset)
            XCTAssertEqual(liveStore.records.count, 130)
            XCTAssertFalse(liveStore.hasDemoRows)

            // Stage 3 non-regression assertions (exact counts preserved!)
            XCTAssertEqual(liveStore.count(for: .taohuoInProgress), 37)
            XCTAssertEqual(liveStore.count(for: .completed), 1)
            XCTAssertEqual(liveStore.count(for: .aligned), 1)
            XCTAssertEqual(liveStore.pplOverview.forecastRecords.count, 8)
            XCTAssertGreaterThanOrEqual(liveStore.pplOverview.hiddenHistoricalUnclaimedCount, 271)

            // Stage 4 A1 assertions on live data:
            // Default GDV week MUST be file's own week 11-23~11-26 -> 0 red, MK2P4CH/A == noERPOutbound!
            XCTAssertTrue(liveStore.currentGDVWeekWindow.shortLabel.contains("11-23~11-26"))
            XCTAssertTrue(liveStore.isViewingGDVFileWeek)
            XCTAssertEqual(liveStore.redGDVBucketCount, 0)
            let mkDefault = try XCTUnwrap(liveStore.gdvBuckets.first { $0.mpn == "MK2P4CH/A" })
            XCTAssertEqual(mkDefault.erpNetOutbound, 0)
            XCTAssertEqual(mkDefault.status, .noERPOutbound)
            XCTAssertFalse(mkDefault.isRedAlert)

            let chuanyue = try XCTUnwrap(liveStore.records.first { $0.soNumber == "SO1005297003" })
            let chuanyueAssess = try XCTUnwrap(liveStore.assessmentsByID[chuanyue.id])
            XCTAssertEqual(chuanyueAssess.statusTier, .aligned)
            XCTAssertEqual(chuanyueAssess.gdvSnapshot.matchKind, .weekGDVNotArrived)
            XCTAssertFalse(chuanyueAssess.gdvSnapshot.isRedAlert)

            // Stage 4 A2 assertions on live data:
            // ERP matches SOs by MPN+Qty+Date (NOT 0/130!)
            XCTAssertGreaterThanOrEqual(liveStore.erpMatchedSOCount, 25)
            let so64 = try XCTUnwrap(liveStore.records.first { $0.soNumber == "SO1004667364" })
            XCTAssertTrue(so64.isERPOutbound)
            XCTAssertEqual(DateParsing.formatDate(so64.effectiveOutboundDate), "2026-02-13")
            XCTAssertEqual(so64.effectivePPLCustomer, "吉林省川奇科技有限公司")

            let theme = ThemeStore()
            theme.appearanceMode = .dark

            // Render 1: GDV Default File Week (11-23~11-26, 0 Red, MK2P4CH/A 当周无真出库, clickable sortable headers)
            liveStore.viewMode = .gdvByMPN
            try renderSwiftUIView(
                MainWindowView(store: liveStore, theme: theme).preferredColorScheme(.dark),
                size: NSSize(width: 1680, height: 860),
                outputURL: tmpDir.appendingPathComponent("stage4-verified-gdv-default-week.png")
            )

            // Render 2: GDV Switched to Next Week (11-30~12-03 -> MK2P4CH/A = 本周GDV未到, NOT red!) + Sorted by 当周ERP真出库 desc
            liveStore.updateGDVWeekDate(makeDate(2026, 12, 2))
            XCTAssertFalse(liveStore.isViewingGDVFileWeek)
            XCTAssertEqual(liveStore.redGDVBucketCount, 0)
            let mkNext = try XCTUnwrap(liveStore.gdvBuckets.first { $0.mpn == "MK2P4CH/A" })
            XCTAssertEqual(mkNext.erpNetOutbound, 1)
            XCTAssertEqual(mkNext.status, .gdvFileNotArrived)
            XCTAssertFalse(mkNext.isRedAlert)
            liveStore.toggleGDVSort(.erpRealOutbound) // asc
            liveStore.toggleGDVSort(.erpRealOutbound) // desc -> MK2P4CH/A (1) at top!
            XCTAssertEqual(liveStore.filteredGDVBuckets.first?.mpn, "MK2P4CH/A")
            try renderSwiftUIView(
                MainWindowView(store: liveStore, theme: theme).preferredColorScheme(.dark),
                size: NSSize(width: 1680, height: 860),
                outputURL: tmpDir.appendingPathComponent("stage4-verified-gdv-next-week-sorted.png")
            )

            // Reset GDV back to file week, switch to SO table, sort by 下单日 desc, select SO1004667364
            liveStore.resetGDVWeekToFileWeek()
            liveStore.resetGDVSort()
            liveStore.viewMode = .soTable
            liveStore.selectedFilter = .all
            liveStore.toggleSOSort(.orderDate) // asc
            liveStore.toggleSOSort(.orderDate) // desc
            liveStore.selectedRecordID = so64.id

            // Render 3: SO Table (sorted by 下单日 ▼, ERP strip showing matched SOs) + SO1004667364 Detail side-by-side
            try renderSwiftUIView(
                MainWindowView(store: liveStore, theme: theme).preferredColorScheme(.dark),
                size: NSSize(width: 1680, height: 860),
                outputURL: tmpDir.appendingPathComponent("stage4-verified-so-table-and-detail.png")
            )

            // Render 4: B1 ERP Hub + B5 SO Import Hub + B6 19-Field SO Editor composite
            let hubsView = HStack(alignment: .top, spacing: 14) {
                ERPImportHubSheet(store: liveStore)
                    .frame(width: 640, height: 640)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x121A2B)))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: 0x2B3952), lineWidth: 1))
                SOEditorSheet(existing: nil, onSave: { _ in })
                    .frame(width: 660, height: 700)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x121A2B)))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: 0x2B3952), lineWidth: 1))
            }
            .padding(14)
            .background(Color(hex: 0x060911))
            .preferredColorScheme(.dark)

            try renderSwiftUIView(
                hubsView,
                size: NSSize(width: 1342, height: 728),
                outputURL: tmpDir.appendingPathComponent("stage4-verified-import-hubs.png")
            )

            // Apple redesign renders: remaining sheets + light mode
            func card<V: View>(_ v: V, _ w: CGFloat, _ h: CGFloat) -> some View {
                v.frame(width: w, height: h)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.14), lineWidth: 1))
            }
            let moreSheets = VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    card(GDVImportWeekSheet(initialDate: makeDate(2026, 11, 23), onImport: { _, _ in }), 650, 660)
                    card(PPLImportHubSheet(store: liveStore), 650, 630)
                }
                HStack(alignment: .top, spacing: 14) {
                    card(VATImportHubSheet(store: liveStore), 650, 610)
                    card(SOImportHubSheet(store: liveStore), 740, 680)
                }
            }
            .padding(14)
            .background(Color(hex: 0x000000))
            .preferredColorScheme(.dark)
            try renderSwiftUIView(moreSheets, size: NSSize(width: 1430, height: 1330), outputURL: tmpDir.appendingPathComponent("redesign-sheets.png"))

            liveStore.selectedRecordID = so64.id
            try renderSwiftUIView(
                MainWindowView(store: liveStore, theme: theme).preferredColorScheme(.light),
                size: NSSize(width: 1680, height: 860),
                outputURL: tmpDir.appendingPathComponent("redesign-light.png")
            )

            // Stage 5 Live Verification (130 SOs):
            // 1. 2026-10-01 ~ 2026-11-30 by 下单日 -> 10 rows, VAT red banner unchanged (full 78 / 7 / 87)
            let fullOverdueVAT = liveStore.overdueVATCount
            let fullUrgentVAT = liveStore.urgentSoonVATCount
            let fullDailyVAT = liveStore.vatDailyReminderCount
            liveStore.selectedRecordID = nil
            liveStore.selectedFilter = .all
            liveStore.resetSOSort()
            liveStore.viewMode = .soTable
            liveStore.applyDateRangeQuery(start: makeDate(2026, 10, 1), end: makeDate(2026, 11, 30), field: .orderDate)
            XCTAssertEqual(liveStore.count(for: .all), 10)
            XCTAssertEqual(liveStore.filteredRecords.count, 10)
            XCTAssertEqual(liveStore.overdueVATCount, fullOverdueVAT)
            XCTAssertEqual(liveStore.urgentSoonVATCount, fullUrgentVAT)
            XCTAssertEqual(liveStore.vatDailyReminderCount, fullDailyVAT)
            // Stack Stage 4 header sorting (下单日 asc) on top of date range!
            liveStore.toggleSOSort(.orderDate)
            XCTAssertEqual(liveStore.soSortDirection, .ascending)
            try renderSwiftUIView(
                MainWindowView(store: liveStore, theme: theme).preferredColorScheme(.dark),
                size: NSSize(width: 1680, height: 860),
                outputURL: tmpDir.appendingPathComponent("stage5-verified-so-range-sorted.png")
            )

            // 2. Same range switched to 按开票日 -> 0 rows + 129 missing invoiceDate!
            liveStore.applyDateRangeQuery(start: makeDate(2026, 10, 1), end: makeDate(2026, 11, 30), field: .invoiceDate)
            XCTAssertEqual(liveStore.count(for: .all), 0)
            XCTAssertEqual(liveStore.missingDateFieldCount, 129)
            try renderSwiftUIView(
                MainWindowView(store: liveStore, theme: theme).preferredColorScheme(.dark),
                size: NSSize(width: 1680, height: 860),
                outputURL: tmpDir.appendingPathComponent("stage5-verified-so-invoice-missing.png")
            )

            // 3. One-sided >= 2026-10-01 by 下单日 -> 11 rows; clear restores 130 rows & default order!
            liveStore.applyDateRangeQuery(start: makeDate(2026, 10, 1), end: nil, field: .orderDate)
            XCTAssertEqual(liveStore.count(for: .all), 11)
            liveStore.clearDateRangeQuery()
            XCTAssertEqual(liveStore.count(for: .all), 130)
            XCTAssertNil(liveStore.soSortColumn)
            XCTAssertFalse(liveStore.activeDateQuery.isActive)

            // 4. GDV two-week span 2026-11-23 ~ 2026-12-06 -> 2 weeks (1 covered, 1 missing), MK2P4CH/A = 1 本周GDV未到 (0 red)!
            liveStore.viewMode = .gdvByMPN
            liveStore.applyDateRangeQuery(start: makeDate(2026, 11, 23), end: makeDate(2026, 12, 6), field: .orderDate)
            XCTAssertEqual(liveStore.gdvRangeSummary?.coveredWeeks.count, 1)
            XCTAssertEqual(liveStore.gdvRangeSummary?.missingGDVWeeks.count, 1)
            XCTAssertEqual(liveStore.redGDVBucketCount, 0)
            let mkSpan = try XCTUnwrap(liveStore.gdvBuckets.first { $0.mpn == "MK2P4CH/A" })
            XCTAssertEqual(mkSpan.erpNetOutbound, 1)
            XCTAssertEqual(mkSpan.status, .gdvFileNotArrived)
            XCTAssertFalse(mkSpan.isRedAlert)
            try renderSwiftUIView(
                MainWindowView(store: liveStore, theme: theme).preferredColorScheme(.dark),
                size: NSSize(width: 1680, height: 860),
                outputURL: tmpDir.appendingPathComponent("stage5-verified-gdv-two-week-range.png")
            )

            // Clear restores default Stage 4 file week (11-23~11-26, 0 red)
            liveStore.clearDateRangeQuery()
            XCTAssertNil(liveStore.gdvRangeSummary)
            XCTAssertEqual(liveStore.redGDVBucketCount, 0)
            XCTAssertTrue(liveStore.currentGDVWeekWindow.shortLabel.contains("11-23~11-26"))
        }
    }

    // MARK: - 11. Stage 4 A1: GDV File-Week Anchor (Zero False Red + 本周GDV未到 Neutral)

    @MainActor
    func testStage4A1GDVFileWeekAnchorZeroRedAndNotArrivedWeek() throws {
        let nov23 = makeDate(2026, 11, 23)
        let nov30 = makeDate(2026, 11, 30)
        let dec3 = makeDate(2026, 12, 3)

        let gdv = GDVDataset(
            fileName: "Reseller_Template_1123.xlsx",
            weekLabel: DateParsing.gdvWeekWindow(containing: nov23, calendar: cal).shortLabel,
            weekAnchorDate: nov23,
            selectedWeekDate: nov23,
            fileWeekDate: nov23,
            sheetName: "Simple",
            importedAt: dec3,
            rows: [
                GDVTemplateRow(rowNumber: 3, storeID: "4034802", mpn: "MK2P4CH/A", soldQty: 0, returnQty: 0, stockQty: 2, customerType: "", errorMessage: "")
            ]
        )
        let erp = ERPDataset(
            fileName: "hegui-erp-export-2026-09-01至2026-12-03.json",
            importedAt: dec3,
            exportedAt: dec3,
            sourceLabel: "助理只读拉取（muse_ro）",
            records: [
                // Outbound on Nov 30 (W49) belongs to NEXT week's GDV, NOT Nov 23 (W48)!
                ERPFileRecord(soNumber: "", storeID: "4034802", mpn: "MK2P4CH/A", isInbound: true, inboundDate: makeDate(2026, 11, 25), isOutboundReported: true, outboundDate: nov30, outboundCustomer: "长春川悦文化传媒有限公司", outboundQuantity: 1, returnQuantity: 0, netOutboundQuantity: 1)
            ]
        )
        let soChuanyue = SORecord(
            soNumber: "SO1005297003",
            orderDate: makeDate(2026, 11, 23),
            pplOpty: "OPTY-01525932",
            pplInitialCustomer: "长春川悦文化传媒有限公司",
            erpInboundDate: makeDate(2026, 11, 25),
            erpOutboundDate: nov30,
            erpReportedCustomer: "长春川悦文化传媒有限公司",
            localMPN: "MK2P4CH/A",
            localNetOutboundQty: 1
        )

        // 1. Default anchored week (11-23..11-26): 0 red, MK2P4CH/A == noERPOutbound
        let (assessments, defaultBuckets) = ReconciliationEngine.assessAll(
            records: [soChuanyue],
            erpDataset: erp,
            gdvDataset: gdv,
            selectedGDVWeekDate: nov23,
            referenceDate: dec3,
            calendar: cal
        )
        XCTAssertEqual(defaultBuckets.filter(\.isRedAlert).count, 0)
        let mkW48 = try XCTUnwrap(defaultBuckets.first { $0.mpn == "MK2P4CH/A" })
        XCTAssertEqual(mkW48.erpNetOutbound, 0)
        XCTAssertEqual(mkW48.status, .noERPOutbound)

        // SO1005297003 (outbound Nov 30) -> GDV column is 本周GDV未到 (NOT red), SO statusTier stays 对齐!
        let aChuanyue = try XCTUnwrap(assessments[soChuanyue.id])
        XCTAssertEqual(aChuanyue.gdvSnapshot.matchKind, .weekGDVNotArrived)
        XCTAssertFalse(aChuanyue.gdvSnapshot.isRedAlert)
        XCTAssertEqual(aChuanyue.statusTier, .aligned)

        // 2. Switching viewed week to W49 (11-30..12-03): MK2P4CH/A shows ERP 1 & 本周GDV未到 (NOT red!)
        let (_, w49Buckets) = ReconciliationEngine.assessAll(
            records: [soChuanyue],
            erpDataset: erp,
            gdvDataset: gdv,
            selectedGDVWeekDate: nov30,
            referenceDate: dec3,
            calendar: cal
        )
        XCTAssertEqual(w49Buckets.filter(\.isRedAlert).count, 0)
        let mkW49 = try XCTUnwrap(w49Buckets.first { $0.mpn == "MK2P4CH/A" })
        XCTAssertEqual(mkW49.erpNetOutbound, 1)
        XCTAssertEqual(mkW49.status, .gdvFileNotArrived)
        XCTAssertEqual(mkW49.stockStatus, .gdvFileNotArrived)
        XCTAssertFalse(mkW49.isRedAlert)
    }

    // MARK: - 12. Stage 4 A2: ERP Matching by MPN+Qty+Date + Reload Failure Preserves Data

    @MainActor
    func testStage4A2ERPMatchingWithoutSONumberAndReloadFailurePreservesData() async throws {
        let dec3 = makeDate(2026, 12, 3)
        let erp = ERPDataset(
            fileName: "hegui-erp-export-2026-09-01至2026-12-03.json",
            importedAt: dec3,
            exportedAt: dec3,
            sourceLabel: "助理只读拉取（muse_ro）",
            records: [
                ERPFileRecord(soNumber: "", outboundNumber: "XK-T-2026-11-30-0001", storeID: "4034802", mpn: "MK2P4CH/A", isInbound: true, inboundDate: makeDate(2026, 11, 25), isOutboundReported: true, outboundDate: makeDate(2026, 11, 30), outboundCustomer: "长春川悦文化传媒有限公司", outboundQuantity: 1, returnQuantity: 0, netOutboundQuantity: 1)
            ]
        )

        let soMatched = SORecord(
            soNumber: "SO1005297003",
            erpInboundDate: makeDate(2026, 11, 25),
            erpOutboundDate: makeDate(2026, 11, 30),
            erpReportedCustomer: "长春川悦文化传媒有限公司",
            localMPN: "MK2P4CH/A",
            localNetOutboundQty: 1
        )
        let soHistorical = SORecord(
            soNumber: "SO1004667364",
            pplOpty: "OPTY-00815462",
            pplInitialCustomer: "吉林省川奇科技有限公司",
            erpInboundDate: makeDate(2026, 1, 20),
            erpOutboundDate: makeDate(2026, 2, 13),
            erpReportedCustomer: "吉林省川奇科技有限公司、长春市忠奕咨询有限公司"
        )
        let soNotOut = SORecord(
            soNumber: "SO1004667354",
            productDetails: "iPhone(MK2P4CH/A)×1",
            pplInitialCustomer: "长春市智悦互动科技有限公司",
            erpInboundDate: makeDate(2026, 11, 25),
            erpOutboundDate: nil,
            erpReportedCustomer: "长春市智悦互动科技有限公司",
            localMPN: "MK2P4CH/A"
        )

        let applied = ReconciliationEngine.applyERPDataset(erp, to: [soMatched, soHistorical, soNotOut], calendar: cal)
        // Matched by 型号+数量+日期 even with empty soNumber!
        XCTAssertEqual(applied[0].erpSnapshot.readState, .readOK)
        XCTAssertEqual(applied[0].erpSnapshot.matchedBy, "型号+数量+日期")
        XCTAssertEqual(applied[0].effectiveOutboundNumber, "XK-T-2026-11-30-0001")

        // Historical SO stays outbound 02-13 & PPL customer intact; notFoundInSource does NOT wipe SO data!
        XCTAssertEqual(applied[1].erpSnapshot.readState, .notFoundInSource)
        XCTAssertTrue(applied[1].isERPOutbound)
        XCTAssertEqual(DateParsing.formatDate(applied[1].effectiveOutboundDate), "2026-02-13")
        XCTAssertEqual(applied[1].effectivePPLCustomer, "吉林省川奇科技有限公司")

        // Un-outbound SO is NEVER falsely flipped to outbound even though inboundDate matched!
        XCTAssertFalse(applied[2].isERPOutbound)

        // Bookmark reload failure preserves existing dataset & sets honest warning!
        let tmpStoreURL = FileManager.default.temporaryDirectory.appendingPathComponent("stage4-reload-fail-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmpStoreURL) }
        let brokenState = PersistedComplianceState(
            records: [soMatched, soHistorical],
            erpDataset: erp,
            erpBookmarkData: Data("corrupted-bookmark".utf8)
        )
        try JSONEncoder().encode(brokenState).write(to: tmpStoreURL)

        let store = ComplianceStore(storeURL: tmpStoreURL, referenceDateProvider: { dec3 })
        await store.manualRefresh(reReadBookmarkedFiles: true)
        XCTAssertNotNil(store.erpDataset)
        XCTAssertEqual(store.erpDataset?.records.count, 1)
        XCTAssertEqual(store.erpMatchedSOCount, 1)
        XCTAssertTrue(store.erpReloadWarning?.contains("重读失败，显示上次数据") == true)
        let after64 = try XCTUnwrap(store.records.first { $0.soNumber == "SO1004667364" })
        XCTAssertTrue(after64.isERPOutbound)
        XCTAssertEqual(after64.effectivePPLCustomer, "吉林省川奇科技有限公司")
    }

    // MARK: - 13. Stage 4 B1–B6: All 5 XLSX Templates Generation, Round-Trip Import, Manual Entry & B5 Diff Preview

    @MainActor
    func testStage4BAllFiveTemplatesRoundTripManualAddAndDiffPreview() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("stage4-templates-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // 1. Export & validate structure of all 5 blank xlsx templates
        for kind in ImportTemplateKind.allCases {
            let url = try XLSXTemplateGenerator.exportTemplate(kind, toDirectory: tmpDir)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
            let sheets = try SpreadsheetReader.readFile(at: url)
            XCTAssertEqual(sheets.count, 2, "Template \(kind) should have data sheet + 填写说明")
            XCTAssertEqual(sheets[1].name, "填写说明")
        }

        // Verify B1 ERP template has exact 8 columns and NO SO号 / 厂家订单号
        let erpTemplateURL = tmpDir.appendingPathComponent(ImportTemplateKind.erp.fileName)
        let erpHeaders = try SpreadsheetReader.readFile(at: erpTemplateURL)[0].rows[0].cells
        XCTAssertEqual(erpHeaders, ["类型", "客户", "型号MPN", "数量", "日期", "出库单号", "序列号", "备注"])
        XCTAssertFalse(erpHeaders.joined().contains("SO号"))
        XCTAssertFalse(erpHeaders.joined().contains("厂家订单"))

        // Verify B5/B6 SO template has exact 19 columns
        let soTemplateURL = tmpDir.appendingPathComponent(ImportTemplateKind.soTable.fileName)
        let soHeaders = try SpreadsheetReader.readFile(at: soTemplateURL)[0].rows[0].cells
        XCTAssertEqual(soHeaders.count, 19)
        XCTAssertEqual(soHeaders[0], "SO号")
        XCTAssertEqual(soHeaders[1], "订单编号")
        XCTAssertEqual(soHeaders[3], "商品明细")
        XCTAssertEqual(soHeaders[15], "30天截止日")
        XCTAssertEqual(soHeaders[16], "剩几天")

        // 2. Round-trip filled workbooks back through all 5 importers without format modification!
        let filledERPURL = tmpDir.appendingPathComponent("filled-erp.xlsx")
        try XLSXTemplateGenerator.buildXLSX(sheets: [
            TemplateSheetSpec(name: "ERP导入表", rows: [
                ["类型", "客户", "型号MPN", "数量", "日期", "出库单号", "序列号", "备注"],
                ["出库", "测试客户公司", "MK2P4CH/A", "3", "2026-12-02", "XK-T-2026-12-02-0001", "", "正常出库"],
                ["入库", "佳杰科技", "MK2P4CH/A", "5", "2026-12-01", "", "SN001,SN002", "入库测试"]
            ])
        ]).write(to: filledERPURL)
        let parsedERP = try ERPFileImporter.importFile(at: filledERPURL)
        XCTAssertEqual(parsedERP.records.count, 2)
        XCTAssertEqual(parsedERP.records[0].recordType, "出库")
        XCTAssertEqual(parsedERP.records[0].outboundCustomer, "测试客户公司")
        XCTAssertEqual(parsedERP.records[0].computedNetOutbound, 3)
        XCTAssertEqual(parsedERP.records[1].recordType, "入库")
        XCTAssertEqual(parsedERP.records[1].inboundQuantity, 5)
        XCTAssertEqual(parsedERP.records[1].serialNumbers, "SN001,SN002")

        let filledGDVURL = tmpDir.appendingPathComponent("filled-gdv.xlsx")
        try XLSXTemplateGenerator.buildXLSX(sheets: [
            TemplateSheetSpec(name: "Simple", rows: [
                ["公司或店面 ID", "Apple 产品代码 MPN", "渠道售出 - 已售数量", "渠道售出 - 退货数量", "可售产品库存量", "", "", "", "", "", "", "最终客户类型", "错误"],
                ["选填", "必填", "必填", "必填", "必填", "", "", "", "", "", "", "选填", "选填"],
                ["", "MK2P4CH/A", "4", "1", "9", "", "", "", "", "", "", "EN", ""]
            ])
        ]).write(to: filledGDVURL)
        let parsedGDV = try GDVTemplateImporter.importFile(at: filledGDVURL, selectedWeekDate: makeDate(2026, 12, 1), calendar: cal)
        XCTAssertEqual(parsedGDV.rows.count, 1)
        XCTAssertEqual(parsedGDV.rows[0].storeID, "4034802")
        XCTAssertEqual(parsedGDV.rows[0].netSold, 3)
        XCTAssertEqual(parsedGDV.rows[0].stockQty, 9)

        let filledPPLURL = tmpDir.appendingPathComponent("filled-ppl.xlsx")
        try XLSXTemplateGenerator.buildXLSX(sheets: [
            TemplateSheetSpec(name: "PPL导入表", rows: [
                ["OPTY编号", "客户", "型号MPN", "数量", "客户交付日期", "履单状态", "阶段", "销售订单编号", "采购订单编号"],
                ["OPTY-TEST-1", "测试客户公司", "MK2P4CH/A", "3", "2026-12-03", "等待履单", "客户已下单", "SO-9", "PO-9"],
                ["OPTY-TEST-FC", "办公用品客户", "", "", "2026-12-03", "等待履单", "资格审查", "", ""]
            ])
        ]).write(to: filledPPLURL)
        let parsedPPL = try PPLFileImporter.importFile(at: filledPPLURL)
        XCTAssertEqual(parsedPPL.records.count, 2)
        XCTAssertEqual(parsedPPL.records[0].salesOrderNumber, "SO-9")
        XCTAssertTrue(parsedPPL.records[1].isForecastPPL)

        let filledVATURL = tmpDir.appendingPathComponent("filled-vat.xlsx")
        try XLSXTemplateGenerator.buildXLSX(sheets: [
            TemplateSheetSpec(name: "VAT导入表", rows: [
                ["发票号", "开票日期", "发票抬头", "价税合计", "查验状态", "查验结果", "查验时间", "上传日期"],
                ["26222000000123456789", "2026-12-01", "测试客户公司", "12999.00", "查验成功", "真票", "2026-12-02 09:30", "2026-12-02"]
            ])
        ]).write(to: filledVATURL)
        let parsedVAT = try VATFileImporter.importFile(at: filledVATURL)
        XCTAssertEqual(parsedVAT.records.count, 1)
        XCTAssertEqual(parsedVAT.records[0].invoiceTitle, "测试客户公司")
        XCTAssertEqual(parsedVAT.records[0].totalAmount, "12999.00")

        // 3. Test B5 SO batch diff preview + confirm write (never silent overwrite!) + B1 manual add & delete
        let storeURL = tmpDir.appendingPathComponent("store-b-test.json")
        let store = ComplianceStore(storeURL: storeURL, referenceDateProvider: { [self] in makeDate(2026, 12, 3) })
        store.upsertRecord(SORecord(soNumber: "SO-EXIST-1", orderNumber: "LL-001", orderDate: makeDate(2026, 12, 1), productDetails: "iPhone(MK2P4CH/A)×1"))

        let filledSOURL = tmpDir.appendingPathComponent("filled-so.xlsx")
        try XLSXTemplateGenerator.buildXLSX(sheets: [
            TemplateSheetSpec(name: "SO对账表", rows: [
                soHeaders,
                ["SO-EXIST-1", "LL-001", "2026-12-01", "iPhone(MK2P4CH/A)×1", "OPTY-NEW", "测试客户公司", "", "2026-12-02", "测试客户公司", "测试客户公司", "", "", "", "", "", "", "", "", "已更新"],
                ["", "LL-NEW-002", "2026-12-03", "iPad(MDWN4CH/A)×2", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "仅订单编号新增"]
            ])
        ]).write(to: filledSOURL)

        let (soRes, preview) = try store.previewSOImport(from: filledSOURL)
        XCTAssertEqual(preview.addedRows.count, 1)
        XCTAssertEqual(preview.modifiedRows.count, 1)
        XCTAssertEqual(store.records.count, 1, "Preview MUST NOT silently mutate store!")

        store.commitSOImport(from: nil, result: soRes, preview: preview)
        XCTAssertEqual(store.records.count, 2)
        XCTAssertTrue(store.records.contains { $0.orderNumber == "LL-NEW-002" && $0.effectiveMPN == "MDWN4CH/A" })

        // Manual ERP add + clean delete
        let testERP = ERPFileRecord(soNumber: "", storeID: "4034802", mpn: "MK2P4CH/A", isOutboundReported: true, outboundDate: makeDate(2026, 12, 2), outboundCustomer: "测试客户", outboundQuantity: 1, returnQuantity: 0, netOutboundQuantity: 1, recordType: "出库", isManualEntry: true)
        store.manualAddERPRecord(testERP)
        XCTAssertEqual(store.manualERPRecords.count, 1)
        store.deleteERPRecord(id: testERP.id)
        XCTAssertEqual(store.manualERPRecords.count, 0)
    }

    // MARK: - 14. Stage 4 C: Clickable Header Sorting on Both GDV & SO Tables (Display-Only)

    @MainActor
    func testStage4CSortingOnGDVAndSOTablesDisplayOnly() throws {
        let dec3 = makeDate(2026, 12, 3)
        let tmpStoreURL = FileManager.default.temporaryDirectory.appendingPathComponent("stage4-sort-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmpStoreURL) }

        let store = ComplianceStore(storeURL: tmpStoreURL, referenceDateProvider: { dec3 })
        let r1 = SORecord(soNumber: "SO-1", orderDate: makeDate(2026, 10, 1), erpOutboundDate: makeDate(2026, 11, 20), localMPN: "ZZZ14CH/A")
        let r2 = SORecord(soNumber: "SO-2", orderDate: makeDate(2026, 12, 2), erpOutboundDate: makeDate(2026, 11, 25), localMPN: "AAA14CH/A")
        let r3 = SORecord(soNumber: "SO-3", orderDate: makeDate(2026, 11, 15), erpOutboundDate: makeDate(2026, 11, 1), localMPN: "MMM14CH/A")
        store.upsertRecord(r1)
        store.upsertRecord(r2)
        store.upsertRecord(r3)
        let originalRecordOrder = store.records.map(\.soNumber)

        // SO Sort by 下单日 asc -> desc
        store.toggleSOSort(.orderDate)
        XCTAssertEqual(store.soSortDirection, .ascending)
        XCTAssertEqual(store.filteredRecords.map(\.soNumber), ["SO-1", "SO-3", "SO-2"])
        store.toggleSOSort(.orderDate)
        XCTAssertEqual(store.soSortDirection, .descending)
        XCTAssertEqual(store.filteredRecords.map(\.soNumber), ["SO-2", "SO-3", "SO-1"])

        // SO Sort by MPN asc -> desc
        store.toggleSOSort(.mpn)
        XCTAssertEqual(store.filteredRecords.map(\.effectiveMPN), ["AAA14CH/A", "MMM14CH/A", "ZZZ14CH/A"])
        store.toggleSOSort(.mpn)
        XCTAssertEqual(store.filteredRecords.map(\.effectiveMPN), ["ZZZ14CH/A", "MMM14CH/A", "AAA14CH/A"])

        // SO Sort by VAT剩几天 asc (r3=overdue, r1=17d, r2=22d)
        store.toggleSOSort(.vatDaysRemaining)
        XCTAssertEqual(store.filteredRecords.map(\.soNumber), ["SO-3", "SO-1", "SO-2"])

        // Underlying data NEVER mutated!
        XCTAssertEqual(store.records.map(\.soNumber), originalRecordOrder)

        // GDV Table sorting by 当周ERP真出库 / GDV库存 / Apple MPN
        store.manualAddGDVRow(GDVTemplateRow(rowNumber: 3, storeID: "4034802", mpn: "BBB4CH/A", soldQty: 2, returnQty: 0, stockQty: 30, customerType: "EN", errorMessage: ""), weekDate: dec3)
        store.manualAddGDVRow(GDVTemplateRow(rowNumber: 4, storeID: "4034802", mpn: "AAA4CH/A", soldQty: 5, returnQty: 0, stockQty: 10, customerType: "BB", errorMessage: ""), weekDate: dec3)
        store.manualAddERPRecord(ERPFileRecord(soNumber: "", storeID: "4034802", mpn: "BBB4CH/A", isOutboundReported: true, outboundDate: makeDate(2026, 12, 1), outboundCustomer: "顺安医疗", outboundQuantity: 9, returnQuantity: 0, netOutboundQuantity: 9))
        store.manualAddERPRecord(ERPFileRecord(soNumber: "", storeID: "4034802", mpn: "AAA4CH/A", isOutboundReported: true, outboundDate: makeDate(2026, 12, 2), outboundCustomer: "顺安医疗", outboundQuantity: 1, returnQuantity: 0, netOutboundQuantity: 1))

        store.toggleGDVSort(.erpRealOutbound) // asc: 1 then 9
        XCTAssertEqual(store.filteredGDVBuckets.map(\.mpn), ["AAA4CH/A", "BBB4CH/A"])
        store.toggleGDVSort(.erpRealOutbound) // desc: 9 then 1
        XCTAssertEqual(store.filteredGDVBuckets.map(\.mpn), ["BBB4CH/A", "AAA4CH/A"])

        store.toggleGDVSort(.gdvStock) // asc: 10 then 30
        XCTAssertEqual(store.filteredGDVBuckets.map(\.mpn), ["AAA4CH/A", "BBB4CH/A"])

        store.toggleGDVSort(.latestDate) // asc: Dec 1 then Dec 2
        XCTAssertEqual(store.filteredGDVBuckets.map(\.mpn), ["BBB4CH/A", "AAA4CH/A"])
        store.toggleGDVSort(.latestDate) // desc: Dec 2 then Dec 1
        XCTAssertEqual(store.filteredGDVBuckets.map(\.mpn), ["AAA4CH/A", "BBB4CH/A"])
    }

    // MARK: - 15. Stage 5: Custom Date Range SO Query (Closed Interval, 4 Fields, Missing Hint, One-Sided, Sorting Stack, VAT Unchanged)

    @MainActor
    func testStage5CustomDateRangeSOQueryMissingHintOneSidedAndSorting() throws {
        let dec4 = makeDate(2026, 12, 4)
        let tmpStoreURL = FileManager.default.temporaryDirectory.appendingPathComponent("stage5-so-range-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmpStoreURL) }

        let store = ComplianceStore(storeURL: tmpStoreURL, referenceDateProvider: { dec4 })
        // 4 SOs spanning Sept..Dec with different field coverage
        let s1 = SORecord(soNumber: "SO-SEP", orderDate: makeDate(2026, 9, 15), erpOutboundDate: makeDate(2026, 9, 20), invoiceDate: makeDate(2026, 9, 25), etiUploadDate: makeDate(2026, 9, 28))
        let s2 = SORecord(soNumber: "SO-OCT-START", orderDate: makeDate(2026, 10, 1), erpOutboundDate: makeDate(2026, 10, 5), invoiceDate: makeDate(2026, 10, 10), etiUploadDate: nil)
        let s3 = SORecord(soNumber: "SO-NOV-END", orderDate: makeDate(2026, 11, 30), erpOutboundDate: makeDate(2026, 12, 1), invoiceDate: nil, etiUploadDate: nil)
        let s4 = SORecord(soNumber: "SO-NO-DATES", orderDate: nil, erpOutboundDate: nil, invoiceDate: nil, etiUploadDate: nil)
        store.upsertRecord(s1)
        store.upsertRecord(s2)
        store.upsertRecord(s3)
        store.upsertRecord(s4)

        let baselineOverdue = store.overdueVATCount
        let baselineDaily = store.vatDailyReminderCount

        // 1. Closed interval [2026-10-01, 2026-11-30] by 下单日 -> includes BOTH boundary days (s2, s3), excludes s4 (missing orderDate = 1)
        store.applyDateRangeQuery(start: makeDate(2026, 10, 1), end: makeDate(2026, 11, 30), field: .orderDate)
        XCTAssertEqual(store.count(for: .all), 2)
        XCTAssertEqual(Set(store.filteredRecords.map(\.soNumber)), ["SO-OCT-START", "SO-NOV-END"])
        XCTAssertEqual(store.missingDateFieldCount, 1)
        // VAT daily reminder red banner stays full dataset!
        XCTAssertEqual(store.overdueVATCount, baselineOverdue)
        XCTAssertEqual(store.vatDailyReminderCount, baselineDaily)

        // 2. Stack sorting (下单日 asc -> desc) on filtered results
        store.toggleSOSort(.orderDate)
        XCTAssertEqual(store.filteredRecords.map(\.soNumber), ["SO-OCT-START", "SO-NOV-END"])
        store.toggleSOSort(.orderDate)
        XCTAssertEqual(store.filteredRecords.map(\.soNumber), ["SO-NOV-END", "SO-OCT-START"])

        // 3. Switch to 开票日 on same range -> only s2 (Oct 10), missing invoiceDate = 2 (s3, s4)
        store.applyDateRangeQuery(start: makeDate(2026, 10, 1), end: makeDate(2026, 11, 30), field: .invoiceDate)
        XCTAssertEqual(store.filteredRecords.map(\.soNumber), ["SO-OCT-START"])
        XCTAssertEqual(store.missingDateFieldCount, 2)

        // 4. Switch to ERP报出日 & ETI上传日
        store.applyDateRangeQuery(start: makeDate(2026, 12, 1), end: makeDate(2026, 12, 5), field: .erpOutboundDate)
        XCTAssertEqual(store.filteredRecords.map(\.soNumber), ["SO-NOV-END"])
        XCTAssertEqual(store.missingDateFieldCount, 1)

        store.applyDateRangeQuery(start: makeDate(2026, 9, 1), end: makeDate(2026, 9, 30), field: .etiUploadDate)
        XCTAssertEqual(store.filteredRecords.map(\.soNumber), ["SO-SEP"])
        XCTAssertEqual(store.missingDateFieldCount, 3)

        // 5. One-sided queries: >= 2026-10-01 and <= 2026-10-01
        store.applyDateRangeQuery(start: makeDate(2026, 10, 1), end: nil, field: .orderDate)
        XCTAssertEqual(Set(store.filteredRecords.map(\.soNumber)), ["SO-OCT-START", "SO-NOV-END"])
        store.applyDateRangeQuery(start: nil, end: makeDate(2026, 10, 1), field: .orderDate)
        XCTAssertEqual(Set(store.filteredRecords.map(\.soNumber)), ["SO-SEP", "SO-OCT-START"])

        // 6. Both nil = inactive (full 4 records); Clear resets query + sort + underlying data untouched
        store.clearDateRangeQuery()
        XCTAssertFalse(store.activeDateQuery.isActive)
        XCTAssertNil(store.soSortColumn)
        XCTAssertEqual(store.count(for: .all), 4)
        XCTAssertEqual(store.records.count, 4)
    }

    // MARK: - 16. Stage 5: GDV Multi-Week Date Range Summation & Missing-Week Neutral Marking

    func testStage5GDVMultiWeekRangeSummationAndMissingWeekNeutral() throws {
        let nov23 = makeDate(2026, 11, 23)
        let nov30 = makeDate(2026, 11, 30)
        let dec4 = makeDate(2026, 12, 4)

        let gdvW48 = GDVDataset(
            fileName: "gdv-w48.xlsx",
            weekLabel: DateParsing.gdvWeekWindow(containing: nov23, calendar: cal).shortLabel,
            weekAnchorDate: nov23,
            selectedWeekDate: nov23,
            fileWeekDate: nov23,
            sheetName: "Simple",
            importedAt: dec4,
            rows: [
                GDVTemplateRow(rowNumber: 3, storeID: "4034802", mpn: "MK2P4CH/A", soldQty: 2, returnQty: 0, stockQty: 15, customerType: "EN", errorMessage: "")
            ]
        )
        let gdvW49 = GDVDataset(
            fileName: "gdv-w49.xlsx",
            weekLabel: DateParsing.gdvWeekWindow(containing: nov30, calendar: cal).shortLabel,
            weekAnchorDate: nov30,
            selectedWeekDate: nov30,
            fileWeekDate: nov30,
            sheetName: "Simple",
            importedAt: dec4,
            rows: [
                GDVTemplateRow(rowNumber: 3, storeID: "4034802", mpn: "MK2P4CH/A", soldQty: 3, returnQty: 1, stockQty: 13, customerType: "EN", errorMessage: "")
            ]
        )

        let erp = ERPDataset(
            fileName: "erp.json",
            importedAt: dec4,
            exportedAt: dec4,
            sourceLabel: "test",
            records: [
                // W48 real outbound 2
                ERPFileRecord(soNumber: "", storeID: "4034802", mpn: "MK2P4CH/A", isOutboundReported: true, outboundDate: makeDate(2026, 11, 24), outboundCustomer: "顺安医疗", outboundQuantity: 2, returnQuantity: 0, netOutboundQuantity: 2),
                // W49 real outbound 2 + fake outbound 5 (fake MUST be excluded!)
                ERPFileRecord(soNumber: "", storeID: "4034802", mpn: "MK2P4CH/A", isOutboundReported: true, outboundDate: makeDate(2026, 12, 1), outboundCustomer: "顺安医疗", outboundQuantity: 2, returnQuantity: 0, netOutboundQuantity: 2),
                ERPFileRecord(soNumber: "", storeID: "4034802", mpn: "MK2P4CH/A", isOutboundReported: true, outboundDate: makeDate(2026, 12, 2), outboundCustomer: "自己子公司A", outboundQuantity: 5, returnQuantity: 0, netOutboundQuantity: 5, isFakeOutbound: true)
            ]
        )

        let twoWeekQuery = DateRangeQuery(startDate: nov23, endDate: makeDate(2026, 12, 6), field: .orderDate)

        // Case A: Both W48 and W49 GDV loaded -> sums GDV (2 + (3-1) = 4) vs ERP real outbound (2 + 2 = 4), fake 5 excluded -> MATCHED (0 red)!
        let (bothBuckets, bothSummary) = ReconciliationEngine.aggregateGDVBucketsForRange(
            records: [],
            erpDataset: erp,
            gdvDatasets: [gdvW48, gdvW49],
            query: twoWeekQuery,
            referenceDate: dec4,
            calendar: cal
        )
        XCTAssertEqual(bothSummary.coveredWeeks.count, 2)
        XCTAssertEqual(bothSummary.missingGDVWeeks.count, 0)
        let mkBoth = try XCTUnwrap(bothBuckets.first { $0.mpn == "MK2P4CH/A" })
        XCTAssertEqual(mkBoth.gdvNetSold, 4)
        XCTAssertEqual(mkBoth.erpNetOutbound, 4)
        XCTAssertEqual(mkBoth.excludedFakeOutboundQty, 5)
        XCTAssertEqual(mkBoth.gdvStockTotal, 13) // Latest week's E-col stock balance
        XCTAssertEqual(mkBoth.status, .matched)
        XCTAssertFalse(mkBoth.isRedAlert)

        // Case B: Only W48 GDV loaded (W49 missing!) -> W49 outbound causes neutral .gdvFileNotArrived ("本周GDV未到"), NOT red and NOT matched!
        let (partialBuckets, partialSummary) = ReconciliationEngine.aggregateGDVBucketsForRange(
            records: [],
            erpDataset: erp,
            gdvDatasets: [gdvW48],
            query: twoWeekQuery,
            referenceDate: dec4,
            calendar: cal
        )
        XCTAssertEqual(partialSummary.coveredWeeks.count, 1)
        XCTAssertEqual(partialSummary.missingGDVWeeks.count, 1)
        let mkPartial = try XCTUnwrap(partialBuckets.first { $0.mpn == "MK2P4CH/A" })
        XCTAssertEqual(mkPartial.erpNetOutbound, 4)
        XCTAssertEqual(mkPartial.status, .gdvFileNotArrived)
        XCTAssertFalse(mkPartial.isRedAlert)
    }

    @MainActor
    private func renderSwiftUIView<V: View>(_ view: V, size: NSSize, outputURL: URL) throws {
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.appearance = NSAppearance(named: .darkAqua)
        hosting.frame = NSRect(origin: .zero, size: size)

        let window = NSWindow(
            contentRect: hosting.frame,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.title = "合规助手"
        window.contentView = hosting
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))

        if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                try png.write(to: outputURL, options: .atomic)
                print("STAGE4_SCREENSHOT_PATH=\(outputURL.path)")
                XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
            }
        }
        window.orderOut(nil)
        window.close()
    }
}
