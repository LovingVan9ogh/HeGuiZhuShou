import Foundation

/// Stage 3 reminder triggers (read-only: ONLY reminds, NEVER modifies data).
/// Item 15: VAT reminds ONCE PER DAY (old 7-day / 3-day two-tier system retired).
/// Item 16: Countdown starts from ERP outbound (+30d) with invoice date (+30d) as second deadline; earlier one governs.
/// Item 17: VAT upload is done by the user themselves.
enum ReminderKind: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case vatDaily           // VAT 每日提醒一次（未上传/未查验成功期间每天提醒一次）
    case gdvThursdayCutoff  // GDV 每周四截止前提醒（当周真出库对不上时）

    var shortLabel: String {
        switch self {
        case .vatDaily: return "VAT 每日提醒"
        case .gdvThursdayCutoff: return "GDV 周四截止前提醒"
        }
    }

    var pillText: String {
        switch self {
        case .vatDaily: return "VAT每日催"
        case .gdvThursdayCutoff: return "GDV周四截止"
        }
    }

    var priority: Int {
        switch self {
        case .vatDaily: return 0
        case .gdvThursdayCutoff: return 1
        }
    }
}

struct ReminderEvent: Identifiable, Codable, Equatable, Sendable {
    var id: String { dedupKey }
    let dedupKey: String         // Daily key for VAT (once per calendar day per SO); weekly key for GDV
    let kind: ReminderKind
    let recordID: UUID
    let soNumber: String
    let title: String
    let body: String
    let dueDate: Date?
    let isPastDue: Bool
}

enum ReminderNodeStatus: Equatable, Sendable {
    case notApplicable
    case upcoming(detail: String)
    case passed(detail: String)
    case firingNow(detail: String)
}

/// Per-SO reminder progress displayed in Row Detail Inspector (Stage 3: VAT daily + dual deadlines + GDV Thursday).
struct SOReminderProgress: Equatable, Sendable {
    let vatDaily: ReminderNodeStatus
    let erpThirtyDay: ReminderNodeStatus
    let invoiceThirtyDay: ReminderNodeStatus
    let gdvThursday: ReminderNodeStatus
}

enum ReminderEngine {

    /// Evaluates active reminder events and progress for one SO record (pure & deterministic).
    static func evaluateReminders(
        record: SORecord,
        etiCountdown: ETICountdownState,
        gdvSnapshot: GDVSnapshot,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> ([ReminderEvent], SOReminderProgress) {
        guard !record.isTemplateRow else {
            return ([], SOReminderProgress(
                vatDaily: .notApplicable,
                erpThirtyDay: .notApplicable,
                invoiceThirtyDay: .notApplicable,
                gdvThursday: .notApplicable
            ))
        }

        let today = calendar.startOfDay(for: referenceDate)
        let todayKey = DateParsing.formatDate(today)
        let soKey = ReconciliationEngine.normalizeKey(record.soNumber)
        let buyerHint: String = {
            let candidate = !record.invoiceTitle.isEmpty ? record.invoiceTitle : (!record.realBuyer.isEmpty ? record.realBuyer : record.effectiveERPReportedCustomer)
            return candidate.isEmpty ? "" : "（\(candidate)）"
        }()

        var events: [ReminderEvent] = []

        // 1. VAT Daily Reminder (Item 15: once per calendar day; Item 16: dual 30-day deadlines, earlier governs)
        let vatDailyStatus: ReminderNodeStatus
        let erpDeadlineStatus: ReminderNodeStatus
        let invDeadlineStatus: ReminderNodeStatus

        let info = etiCountdown.deadlineInfo
        if let erpD = info?.erpDeadline {
            let rem = calendar.dateComponents([.day], from: today, to: erpD).day ?? 0
            let isEffective = (info?.effectiveSource == .erpOutbound || info?.effectiveSource == .bothEqual)
            let tag = isEffective ? "（主截止）" : ""
            if case .uploaded = etiCountdown {
                erpDeadlineStatus = .passed(detail: "\(DateParsing.formatDate(erpD))\(tag)")
            } else if rem < 0 {
                erpDeadlineStatus = .firingNow(detail: "\(DateParsing.formatDate(erpD)) 已超\(abs(rem))天\(tag)")
            } else if rem <= 7 {
                erpDeadlineStatus = .firingNow(detail: "\(DateParsing.formatDate(erpD)) 剩\(rem)天\(tag)")
            } else {
                erpDeadlineStatus = .upcoming(detail: "\(DateParsing.formatDate(erpD)) 剩\(rem)天\(tag)")
            }
        } else {
            erpDeadlineStatus = .notApplicable
        }

        if let invD = info?.invoiceDeadline {
            let rem = calendar.dateComponents([.day], from: today, to: invD).day ?? 0
            let isEffective = (info?.effectiveSource == .invoiceDate || info?.effectiveSource == .bothEqual)
            let tag = isEffective ? "（更早·主截止）" : "（第二道）"
            if case .uploaded = etiCountdown {
                invDeadlineStatus = .passed(detail: "\(DateParsing.formatDate(invD))\(tag)")
            } else if rem < 0 {
                invDeadlineStatus = .firingNow(detail: "\(DateParsing.formatDate(invD)) 已超\(abs(rem))天\(tag)")
            } else if rem <= 7 {
                invDeadlineStatus = .firingNow(detail: "\(DateParsing.formatDate(invD)) 剩\(rem)天\(tag)")
            } else {
                invDeadlineStatus = .upcoming(detail: "\(DateParsing.formatDate(invD)) 剩\(rem)天\(tag)")
            }
        } else {
            invDeadlineStatus = .notApplicable
        }

        switch etiCountdown {
        case .notStarted, .invoicedWithoutDate:
            vatDailyStatus = .notApplicable

        case .uploaded(let uploadDate, _, let wasLate):
            if record.etiLiveSnapshot.readState == .readOK,
               record.etiLiveSnapshot.checkKind == .unchecked || record.etiLiveSnapshot.checkKind == .verifyFailed {
                let rawStatus = record.etiLiveSnapshot.verifyStatusText ?? "未查验"
                vatDailyStatus = .firingNow(detail: "每日提醒：系统状态「\(rawStatus)」")
                events.append(ReminderEvent(
                    dedupKey: "vat-daily|\(soKey)|\(todayKey)",
                    kind: .vatDaily,
                    recordID: record.id,
                    soNumber: record.soNumber,
                    title: "合规助手：VAT 每日提醒（\(rawStatus)）",
                    body: "\(record.soNumber)\(buyerHint) VAT 查验状态仍为「\(rawStatus)」，请您本人登录 VAT 核对处理（每日提醒一次，软件不自动上传）。",
                    dueDate: info?.effectiveDeadline,
                    isPastDue: true
                ))
            } else {
                let text = wasLate ? "\(DateParsing.formatShortDate(uploadDate)) 已传(超期)" : "\(DateParsing.formatShortDate(uploadDate)) 已传"
                vatDailyStatus = .passed(detail: text)
            }

        case .overdue(let daysOverdue, let dInfo):
            let invSecond = dInfo.invoiceDeadline.map { "，开票30天第二道截止 \(DateParsing.formatDate($0))" } ?? ""
            vatDailyStatus = .firingNow(detail: "每日提醒：已超期 \(daysOverdue) 天")
            events.append(ReminderEvent(
                dedupKey: "vat-daily|\(soKey)|\(todayKey)",
                kind: .vatDaily,
                recordID: record.id,
                soNumber: record.soNumber,
                title: "合规助手：VAT 每日提醒（已超期 \(daysOverdue) 天）",
                body: "\(record.soNumber)\(buyerHint) 已超有效30天截止日 \(DateParsing.formatDate(dInfo.effectiveDeadline))（\(dInfo.effectiveSource.shortLabel)\(invSecond)），请您本人登录 VAT 处理（仅提醒，不自动操作）。",
                dueDate: dInfo.effectiveDeadline,
                isPastDue: true
            ))

        case .urgentSoon(let days, let dInfo):
            let dayText = days == 0 ? "今天截止(剩0天)" : "仅剩 \(days) 天"
            let invSecond = dInfo.invoiceDeadline.map { "，开票30天第二道截止 \(DateParsing.formatDate($0))" } ?? ""
            vatDailyStatus = .firingNow(detail: "每日提醒：\(dayText)")
            events.append(ReminderEvent(
                dedupKey: "vat-daily|\(soKey)|\(todayKey)",
                kind: .vatDaily,
                recordID: record.id,
                soNumber: record.soNumber,
                title: "合规助手：VAT 每日提醒（\(dayText)）",
                body: "\(record.soNumber)\(buyerHint) 有效截止日 \(DateParsing.formatDate(dInfo.effectiveDeadline))（\(dInfo.effectiveSource.shortLabel)\(invSecond)），请您本人尽早登录 VAT 上传发票（每日提醒一次，不自动操作）。",
                dueDate: dInfo.effectiveDeadline,
                isPastDue: false
            ))

        case .activeCountdown(let days, let dInfo):
            let invSecond = dInfo.invoiceDeadline.map { "，开票30天第二道截止 \(DateParsing.formatDate($0))" } ?? ""
            vatDailyStatus = .firingNow(detail: "每日提醒：剩 \(days) 天（\(dInfo.effectiveSource.shortLabel)）")
            events.append(ReminderEvent(
                dedupKey: "vat-daily|\(soKey)|\(todayKey)",
                kind: .vatDaily,
                recordID: record.id,
                soNumber: record.soNumber,
                title: "合规助手：VAT 每日提醒（剩 \(days) 天）",
                body: "\(record.soNumber)\(buyerHint) 有效30天截止日 \(DateParsing.formatDate(dInfo.effectiveDeadline))（\(dInfo.effectiveSource.shortLabel)\(invSecond)），请您本人按期登录 VAT 上传（每日提醒一次，不自动操作）。",
                dueDate: dInfo.effectiveDeadline,
                isPastDue: false
            ))
        }

        // 2. GDV Thursday cutoff reminder (ERP 真出库当周周四截止)
        let gdvStatus: ReminderNodeStatus
        if gdvSnapshot.isRedAlert {
            let anchorOutbound = record.effectiveOutboundDate ?? today
            let thursday = DateParsing.thursdayOfSameWeek(as: anchorOutbound, calendar: calendar)
            let daysToThu = calendar.dateComponents([.day], from: today, to: thursday).day ?? 0
            let thursdayStr = DateParsing.formatShortDate(thursday)
            let weekKey = DateParsing.formatDate(thursday)
            let bucketTag: String
            if let sid = gdvSnapshot.storeID, let mpn = gdvSnapshot.mpn, !sid.isEmpty, !mpn.isEmpty {
                bucketTag = "\(sid)|\(mpn)"
            } else {
                bucketTag = soKey
            }

            let detailText: String
            let titleText: String
            let isPastThu = daysToThu < 0
            if daysToThu == 0 {
                detailText = "今天周四截止（\(thursdayStr)）"
                titleText = "合规助手：GDV 今天周四截止提醒"
            } else if daysToThu > 0 {
                detailText = "本周四截止（\(thursdayStr)，剩\(daysToThu)天）"
                titleText = "合规助手：GDV 周四截止前提醒（剩\(daysToThu)天）"
            } else {
                detailText = "已过当周周四（\(thursdayStr)）仍未报"
                titleText = "合规助手：GDV 已过当周周四未报提醒"
            }
            gdvStatus = .firingNow(detail: detailText)

            let mpnLabel = gdvSnapshot.mpn.map { "MPN \($0)" } ?? record.soNumber
            events.append(ReminderEvent(
                dedupKey: "gdv|\(weekKey)|\(bucketTag)",
                kind: .gdvThursdayCutoff,
                recordID: record.id,
                soNumber: record.soNumber,
                title: titleText,
                body: "\(mpnLabel)（关联 \(record.soNumber)）当周真出库与GDV净售/库存对不上，当周周四（\(DateParsing.formatDate(thursday))）截止，请尽快核对补报（仅提醒，不自动操作）。",
                dueDate: thursday,
                isPastDue: isPastThu
            ))
        } else if gdvSnapshot.matchKind == .matchedByMPN || gdvSnapshot.matchKind == .manualDateOnly {
            gdvStatus = .passed(detail: "当周GDV已对上")
        } else {
            gdvStatus = .notApplicable
        }

        let sorted = events.sorted { $0.kind.priority < $1.kind.priority }
        return (sorted, SOReminderProgress(
            vatDaily: vatDailyStatus,
            erpThirtyDay: erpDeadlineStatus,
            invoiceThirtyDay: invDeadlineStatus,
            gdvThursday: gdvStatus
        ))
    }

    /// Deduplicates reminder events across all SO rows.
    static func collectUniqueReminders(from assessments: [SOReconciliationAssessment]) -> [ReminderEvent] {
        var seen: Set<String> = []
        var unique: [ReminderEvent] = []
        let allEvents = assessments.flatMap(\.activeReminders).sorted {
            if $0.kind.priority != $1.kind.priority { return $0.kind.priority < $1.kind.priority }
            if $0.isPastDue != $1.isPastDue { return $0.isPastDue }
            return $0.soNumber < $1.soNumber
        }
        for event in allEvents {
            if seen.insert(event.dedupKey).inserted {
                unique.append(event)
            }
        }
        return unique
    }

    /// Returns only reminders that have not yet been sent in `deliveredKeys`.
    static func pendingNotifications(from events: [ReminderEvent], alreadyDelivered deliveredKeys: Set<String>) -> [ReminderEvent] {
        events.filter { !deliveredKeys.contains($0.dedupKey) }
    }
}
