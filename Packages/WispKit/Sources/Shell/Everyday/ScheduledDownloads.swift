import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine
import WebKit

/// One alarm for the whole queue. Use the original profile even if another Space is in front.
@MainActor @Observable
final class ScheduledDownloads {
    private static var file: URL { Brand.applicationSupportURL.appendingPathComponent("scheduled-downloads.json") }
    static var hasPlans: Bool { FileManager.default.fileExists(atPath: file.path) }
    static let shared = ScheduledDownloads()
    private(set) var plans: [DownloadPlan] = []
    private(set) var error: String?
    @ObservationIgnored var profile: ((DownloadPlan) -> WebProfile?)?
    @ObservationIgnored private var alarm: Task<Void, Never>?
    private var readable = true

    private init() {
        guard Self.hasPlans else { return }
        do { plans = try JSONDecoder().decode([DownloadPlan].self, from: Data(contentsOf: Self.file)) }
        catch { readable = false; self.error = "Couldn’t read the download schedule." }
    }

    @discardableResult
    func replace(_ next: [DownloadPlan]) -> Bool {
        guard readable else { return false }
        do {
            let sorted = next.sorted { $0.when < $1.when }
            if sorted.isEmpty {
                if Self.hasPlans { try FileManager.default.removeItem(at: Self.file) }
            } else {
                try FileManager.default.createDirectory(at: Brand.applicationSupportURL, withIntermediateDirectories: true)
                try JSONEncoder().encode(sorted).write(to: Self.file, options: .atomic)
            }
            plans = sorted
            error = nil
            schedule()
            return true
        } catch {
            self.error = "Couldn’t save the download schedule."
            return false
        }
    }

    func schedule() {
        alarm?.cancel()
        guard let first = plans.first else { alarm = nil; return }
        let delay = max(0, first.when.timeIntervalSinceNow)
        alarm = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            self?.startDue()
        }
    }

    private func startDue() {
        for plan in plans where plan.when <= .now {
            guard let profile = profile?(plan) else { continue }
            // Commit removal before dispatch so a restart cannot repeat the download.
            guard replace(plans.filter { $0.id != plan.id }) else { break }
            let web = profile.makeWebView()
            web.startDownload(using: URLRequest(url: plan.url)) { download in
                DownloadManager.shared.adopt(download, from: web)
            }
        }
        if plans.first.map({ $0.when <= .now }) == true {
            alarm?.cancel()
            let next = plans.first { $0.when > .now }?.when.timeIntervalSinceNow ?? 60
            alarm = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(min(60, max(1, next)))) } catch { return }
                self?.startDue()
            }
        }
    }
}

struct DownloadScheduleView: View {
    let model: BrowserWindowModel
    let url: URL?
    @State private var address = ""
    @State private var when = Date.now.addingTimeInterval(3600)
    @State private var notice = ""
    private let queue = ScheduledDownloads.shared

    var body: some View {
        Label("Scheduled downloads", systemImage: "calendar.badge.clock").wispTitleFont(17)
        if model.canUseBoards, let space = model.currentSpace {
            TextField("Direct file URL", text: $address).textFieldStyle(.roundedBorder)
                .onAppear {
                    (NSApp.delegate as? AppController)?.configureSchedule()
                    address = url?.absoluteString ?? ""
                }
            DatePicker("Start", selection: $when, in: Date.now...)
            Text("\(Brand.name) saves the link on this Mac. If \(Brand.name) is closed or this Space is locked, the download waits until it’s available.")
                .foregroundStyle(.secondary)
            Button("Schedule in \(space.name)") {
                guard let link = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
                      let item = DownloadPlan(url: link, when: when, space: space) else {
                    notice = "Use a direct web link and a future time."
                    return
                }
                if queue.replace(queue.plans + [item]) { address = ""; notice = "Scheduled" }
            }.buttonStyle(.wispPrimary).disabled(address.isEmpty)
            if let error = queue.error { Text(error).foregroundStyle(.orange) }
            else if !notice.isEmpty { Text(notice).foregroundStyle(.secondary) }
            let items = queue.plans.filter { $0.spaceID == space.id }
            if !items.isEmpty {
                ScrollView {
                    ForEach(items) { item in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(item.url.lastPathComponent.isEmpty ? item.url.host ?? "" : item.url.lastPathComponent)
                                    .lineLimit(1).help(item.url.absoluteString)
                                Text(item.isolated == space.isolatesData ? item.when.formatted() : "Profile changed · reschedule")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Cancel") { queue.replace(queue.plans.filter { $0.id != item.id }) }
                        }
                    }
                }.frame(maxHeight: 156)
            }
        }
    }
}
