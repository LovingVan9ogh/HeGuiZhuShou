import Foundation
import UserNotifications

enum NotificationPermissionState: String, Sendable {
    case unknown
    case authorized
    case denied
    case unavailableInTestHost

    var label: String {
        switch self {
        case .unknown: return "待授权"
        case .authorized: return "Mac 系统通知：已开启"
        case .denied: return "Mac 系统通知：未授权（请在系统设置中开启）"
        case .unavailableInTestHost: return "当前运行环境不支持系统通知（仅表内标红置顶）"
        }
    }
}

/// Delivers read-only macOS system notifications for 合规助手 reminders.
/// Never modifies any business data. Safely no-ops under unit-test hosts where UNUserNotificationCenter is unavailable.
@MainActor
final class MacNotificationService {
    static let shared = MacNotificationService()

    private(set) var permissionState: NotificationPermissionState = .unknown

    private var canUseUserNotifications: Bool {
        // Avoid crashing in xctest / headless CLI runs without a valid .app bundle
        guard Bundle.main.bundleURL.pathExtension == "app",
              Bundle.main.bundleIdentifier != nil,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return false
        }
        return true
    }

    func requestAuthorizationIfNeeded() async {
        guard canUseUserNotifications else {
            permissionState = .unavailableInTestHost
            return
        }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            permissionState = .authorized
        case .denied:
            permissionState = .denied
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                permissionState = granted ? .authorized : .denied
            } catch {
                permissionState = .denied
            }
        @unknown default:
            permissionState = .unknown
        }
    }

    /// Sends a single concise summary notification (or per-item when count <= 3) for newly triggered reminder events.
    /// Returns the dedupKeys that were successfully queued.
    func deliver(events: [ReminderEvent]) async -> Set<String> {
        guard !events.isEmpty else { return [] }
        guard canUseUserNotifications else {
            permissionState = .unavailableInTestHost
            return []
        }

        if permissionState == .unknown {
            await requestAuthorizationIfNeeded()
        }
        guard permissionState == .authorized else { return [] }

        let center = UNUserNotificationCenter.current()
        var sentKeys: Set<String> = []

        if events.count <= 3 {
            for event in events {
                let content = UNMutableNotificationContent()
                content.title = event.title
                content.body = event.body
                content.sound = .default

                let request = UNNotificationRequest(
                    identifier: "hegui-\(event.dedupKey)",
                    content: content,
                    trigger: nil
                )
                do {
                    try await center.add(request)
                    sentKeys.insert(event.dedupKey)
                } catch {
                    // Do not mark as sent if scheduling failed
                }
            }
        } else {
            // Consolidated summary notification so opening the app pops once cleanly
            let vatEvents = events.filter { $0.kind == .vatDaily }
            let overdueCount = vatEvents.filter(\.isPastDue).count
            let activeCount = vatEvents.count - overdueCount
            let gdvCount = events.filter { $0.kind == .gdvThursdayCutoff }.count

            var lines: [String] = []
            var vatParts: [String] = []
            if overdueCount > 0 { vatParts.append("\(overdueCount)条已超期") }
            if activeCount > 0 { vatParts.append("\(activeCount)条倒计时中") }
            if !vatParts.isEmpty { lines.append("• VAT 每日提醒：" + vatParts.joined(separator: " · ") + "（请本人上传）") }
            if gdvCount > 0 { lines.append("• GDV：\(gdvCount)组当周真出库/库存对不上（周四截止）") }

            let content = UNMutableNotificationContent()
            content.title = "合规助手：今日 \(events.count) 项每日提醒（只催不自动改）"
            content.body = lines.joined(separator: "\n")
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: "hegui-batch-\(Int(Date().timeIntervalSince1970))",
                content: content,
                trigger: nil
            )
            do {
                try await center.add(request)
                sentKeys.formUnion(events.map(\.dedupKey))
            } catch {
                // ignore
            }
        }
        return sentKeys
    }
}
