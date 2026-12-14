import AccountContext
import Display
import Foundation
import Postbox
import SGSwiftUI
import SwiftSignalKit
import SwiftUI
import TelegramCore
import UIKit

public func makeExteraExportController(context: AccountContext, peerId: PeerId, chatTitle: String) -> ViewController {
    return SGSwiftUIController(
        title: "Экспорт чата",
        presentationData: context.sharedContext.currentPresentationData.with { $0 },
        presentationDataSignal: context.sharedContext.presentationData
    ) {
        ExteraExportView(context: context, peerId: peerId, chatTitle: chatTitle)
    }
}

private struct ExteraExportView: View {
    let context: AccountContext
    let peerId: PeerId
    let chatTitle: String
    @State private var format = ExteraRealChatExporter.ExportFormat.html
    @State private var limit = 300
    @State private var customDates = false
    @State private var first = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
    @State private var last = Date()
    @State private var busy = false
    @State private var didFail = false
    @State private var file: URL?

    var body: some View {
        Form {
            Section(header: Text(chatTitle), footer: Text("Проверяются последние сообщения из кэша. Вложения заменяются подписью. Защищённые сообщения пропускаются.")) {
                Picker("Формат", selection: $format) {
                    ForEach(ExteraRealChatExporter.ExportFormat.allCases) { mode in
                        Text(mode.rawValue.uppercased()).tag(mode)
                    }
                }
                Picker("Последние сообщения", selection: $limit) {
                    ForEach([100, 300, 1000, 3000], id: \.self) { count in Text("\(count)").tag(count) }
                }
                Toggle("Выбрать период", isOn: $customDates)
                if customDates {
                    DatePicker("С", selection: $first, in: ...last, displayedComponents: .date)
                    DatePicker("По", selection: $last, in: first...Date(), displayedComponents: .date)
                }
            }.disabled(busy)
            Section {
                Button(action: export) {
                    if busy { ProgressView("Подготовка…") } else { Label("Сохранить или поделиться", systemImage: "square.and.arrow.up") }
                }.disabled(busy)
                if didFail {
                    Text("Не удалось создать файл. Проверьте период и наличие сообщений в кэше.")
                        .foregroundColor(.secondary)
                }
            }
        }
        .sheet(isPresented: Binding(get: { file != nil }, set: { showing in
            if !showing { removeFile() }
        })) {
            if let file { ExteraShareSheet(url: file) }
        }
    }

    private func removeFile() {
        if let file { try? FileManager.default.removeItem(at: file) }
        file = nil
    }

    private func export() {
        let calendar = Calendar.current
        guard let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: last)) else { return }
        let period = customDates ? calendar.startOfDay(for: first)..<end : nil
        didFail = false
        busy = true
        let _ = (ExteraRealChatExporter.exportChat(context: context, peerId: peerId, chatTitle: chatTitle,
            format: format, limit: limit, period: period) |> deliverOnMainQueue).start(next: { url in
                busy = false
                didFail = url == nil
                file = url
            })
    }
}

private struct ExteraShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
