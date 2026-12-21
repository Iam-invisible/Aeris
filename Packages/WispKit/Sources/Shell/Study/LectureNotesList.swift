import AppKit
import BrowserCore
import DesignSystem
import Notes
import SwiftUI

/// Notes ▸ Videos: every video with lecture notes, newest first. Click a time to open the video at that moment.
struct LectureNotesList: View {
    let model: BrowserWindowModel
    let notes: NotesStore

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(notes.lectures) { lecture in
                    VStack(alignment: .leading, spacing: 4) {
                        Button { model.openLecture(lecture) } label: {
                            Text(lecture.title.isEmpty ? lecture.url.absoluteString : lecture.title)
                                .font(.system(size: 12.5, weight: .semibold))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                        .wispHelp(lecture.url.absoluteString)
                        ForEach(lecture.notes) { note in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Button(note.stamp) { model.openLecture(lecture, at: note.seconds) }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.tint)
                                    .wispHelp("Open the video at \(note.stamp)")
                                Text(note.text).font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .wispContextMenu {
                        Button("Copy as Markdown") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(lecture.markdown, forType: .string)
                        }
                        Button("Delete All Notes for This Video", role: .destructive) {
                            notes.changeLecture(lecture.page, title: lecture.title, url: lecture.url) { $0.notes.removeAll() }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
