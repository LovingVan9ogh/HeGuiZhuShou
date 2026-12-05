import SwiftUI
import AppKit

@main
struct HeGuiZhuShouApp: App {
    @State private var store = ComplianceStore()
    @State private var theme = ThemeStore()

    var body: some Scene {
        WindowGroup("合规助手") {
            MainWindowView(store: store, theme: theme)
                .frame(minWidth: 1120, minHeight: 680)
                .tint(AppColor.primary)
                .onAppear {
                    theme.applyMacAppearance()
                }
                .onChange(of: theme.appearanceMode) { _, _ in
                    theme.applyMacAppearance()
                }
                .onOpenURL { url in
                    handleOpenedFile(url)
                }
        }
        .defaultSize(width: 1420, height: 840)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("核对操作") {
                Button("立即刷新核对") {
                    Task { await store.manualRefresh(reReadBookmarkedFiles: true) }
                }
                .keyboardShortcut("r", modifiers: [.command])

                Divider()

                Picker("外观模式", selection: $theme.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
            }
        }
    }

    private func handleOpenedFile(_ url: URL) {
        let lower = url.lastPathComponent.lowercased()
        if lower.contains("erp") {
            store.importERPFile(from: url)
        } else if lower.contains("ppl") {
            store.importPPLFile(from: url)
        } else if lower.contains("vat") || lower.contains("eti") {
            store.importVATFile(from: url)
        } else if lower.contains("reseller") || lower.contains("gdv") {
            let anchor = store.gdvDataset?.anchoredFileWeekDate() ?? DateParsing.previousGDVWeekMonday(before: Date())
            store.importGDVFile(from: url, selectedWeekDate: anchor)
        }
    }
}
