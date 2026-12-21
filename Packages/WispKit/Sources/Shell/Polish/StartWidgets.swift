import BrowserCore
import DesignSystem
import SwiftUI

/// The widget area scrolls independently of the search field so suggestions stay anchored.
struct StartWidgets: View {
    let model: BrowserWindowModel
    @State private var dragged: WindowPolish.Widget?
    @State private var date = Date.now

    var body: some View {
        let count = model.settings.settings.polish.widgets.count
        let width: CGFloat = count == 1 ? 342 : count == 3 ? 816 : 660
        let minimum: CGFloat = count == 3 ? 248 : 266
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 14)], alignment: .leading, spacing: 14) {
            ForEach(model.settings.settings.polish.widgets, id: \.self) { widget in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(widget.rawValue).font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Image(systemName: "line.3.horizontal").font(.caption).foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                    .draggable("wisp-widget-" + widget.rawValue) {
                        Text(widget.rawValue).padding(10).wispSurface()
                    }
                    .wispHelp("Drag to move this widget")
                    content(widget)
                }
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: 212, alignment: .topLeading)
                .wispSurface(cornerRadius: 18)
                .wispShadow(radius: 10, y: 4, opacity: 0.06)
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.accentColor.opacity(dragged == widget ? 0.5 : 0)))
                .dropDestination(for: String.self) { values, _ in
                    guard let source = WindowPolish.Widget.allCases.first(where: { values.first == "wisp-widget-" + $0.rawValue })
                    else { return false }
                    withMotion(model.motion) { model.settings.update { $0.polish.moveWidget(source, to: widget) } }
                    return true
                } isTargeted: { dragged = $0 ? widget : nil }
            }
        }.frame(maxWidth: width).padding(.horizontal, 2)
    }

    @ViewBuilder
    private func content(_ widget: WindowPolish.Widget) -> some View {
        switch widget {
        case .calendar:
            DatePicker("Calendar", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical).labelsHidden().frame(maxWidth: .infinity)
        case .recent:
            let pages = model.library.recentPages.prefix(5)
            if pages.isEmpty { Text("No recent pages").foregroundStyle(.secondary) }
            ForEach(pages) { page in
                Button { model.openStartLink(page.url) } label: {
                    Label(page.title.isEmpty ? page.url.host() ?? "Page" : page.title, systemImage: "clock.arrow.circlepath")
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(.plain).wispHelp(page.url.absoluteString)
            }
        case .tasks:
            DailyTasks(file: SpaceBoards.file(SpaceBoards.directory(model.spaceID).appendingPathComponent("tasks.json"),
                                              initial: [DailyCheck]()))
                .id(model.spaceID)
        case .weather:
            WeatherWidget(model: model, city: model.settings.settings.polish.city).id(model.spaceID)
        }
    }
}

private struct DailyTasks: View {
    let file: SpaceFile<[DailyCheck]>
    @State private var title = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Add a daily task", text: $title).onSubmit(add)
                Button(action: add) { Image(systemName: "plus.circle") }.buttonStyle(.plain)
                    .accessibilityLabel("Add task")
            }
            TimelineView(.everyMinute) { time in
                VStack(spacing: 7) {
                    ForEach(file.value) { task in
                        let done = task.isDone(on: time.date)
                        HStack {
                            Button {
                                guard let index = file.value.firstIndex(where: { $0.id == task.id }) else { return }
                                file.value[index].completed = done ? nil : .now
                                file.save()
                            } label: {
                                Label(task.title, systemImage: done ? "checkmark.circle.fill" : "circle")
                                    .strikethrough(done).lineLimit(2)
                            }
                            Spacer()
                            Button {
                                file.value.removeAll { $0.id == task.id }
                                file.save()
                            } label: { Image(systemName: "xmark").foregroundStyle(.secondary) }
                                .accessibilityLabel("Remove \(task.title)")
                        }.buttonStyle(.plain)
                    }
                }
            }
            Text(file.error ?? "Checks reset each day.").font(.caption).foregroundStyle(.secondary)
        }.disabled(!file.valid)
    }

    private func add() {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        file.value.append(DailyCheck(text))
        title = ""
        file.save()
    }
}
