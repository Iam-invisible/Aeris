import AppKit
import BrowserCore
import DesignSystem
import Notes
import Study
import SwiftUI

/// Lecture mode beside a video: notes stamped with the video's time (click a stamp to go back there), the
/// site's playback speed, and the transcript when the site has one. Notes are saved per video and show in Notes.
struct LecturePanel: View {
    let model: BrowserWindowModel
    let tools: PowerTools
    @State private var draft = ""
    @State private var showsTranscript = false
    @State private var copied = false
    @FocusState private var noteFocused: Bool

    var body: some View {
        let state = model.study
        let lecture = state.lecture
        let notes = lecture.page.flatMap { tools.notes.lecture($0) }
        VStack(alignment: .leading, spacing: 10) {
            if lecture.page == nil {
                empty("Open a video, like a lecture on YouTube, to take notes stamped with its time.")
            } else if let video = lecture.video {
                header(video)
                speeds(video)
                noteField(video, state: state)
                WispDivider()
                if showsTranscript {
                    TranscriptList(model: model, lecture: lecture)
                } else {
                    notesList(notes)
                }
                footer(notes)
            } else {
                empty("No video on this page yet. Once one loads, notes you write here are stamped with its time.")
            }
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
        // Twice a second while the panel is open: the time, for stamping and the transcript's current line.
        .task(id: model.selectedTab?.url) {
            while !Task.isCancelled {
                await model.refreshLecture()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        .onChange(of: lecture.page) { _, _ in
            draft = ""
            showsTranscript = false
        }
    }

    private func empty(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "play.rectangle").font(.system(size: 22)).foregroundStyle(.tint).padding(.top, 4)
            Text(text).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func header(_ video: LectureVideoState) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(video.title.isEmpty ? "This video" : video.title)
                .font(.system(size: 12.5, weight: .semibold))
                .lineLimit(2)
            Text(video.isAd ? "Ad playing. Notes are stamped with the video's time."
                 : video.duration > 0 ? "\(VideoTimestamp.text(video.time)) of \(VideoTimestamp.text(video.duration))"
                 : VideoTimestamp.text(video.time))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    /// The speeds as small chips; the one playing is lit. Picking one is remembered for the site.
    private func speeds(_ video: LectureVideoState) -> some View {
        HStack(spacing: 4) {
            ForEach(PlaybackSpeed.choices, id: \.self) { rate in
                let on = abs(video.rate - rate) < 0.01
                Button(PlaybackSpeed.label(rate)) { model.setLectureSpeed(rate) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: on ? .semibold : .regular))
                    .monospacedDigit()
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .background(Capsule().fill(on ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(Color.primary.opacity(0.05))))
                    .wispHelp(on ? "Playing at \(PlaybackSpeed.label(rate))" : "Play at \(PlaybackSpeed.label(rate)) on this site from now on")
            }
        }
    }

    /// The note being written; its stamp is the moment you started typing.
    private func noteField(_ video: LectureVideoState, state: StudyWindowState) -> some View {
        let stamp = state.lecture.draftStamp ?? video.time
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(VideoTimestamp.text(stamp))
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(state.lecture.draftStamp == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
            TextField("Write a note", text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .lineLimit(1...4)
                .focused($noteFocused)
                .onChange(of: draft) { old, new in
                    if old.isEmpty, !new.isEmpty { model.beginLectureNote() }
                    if new.isEmpty { state.lecture.draftStamp = nil }
                }
                .onSubmit(add)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(shape.fill(Color.primary.opacity(0.05)))
        .overlay(shape.strokeBorder(noteFocused ? AnyShapeStyle(.tint.opacity(0.55)) : AnyShapeStyle(Color.primary.opacity(0.08))))
        .wispHelp("Press Return to add the note. Its time is when you started typing.")
    }

    private func add() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        model.addLectureNote(text)
        draft = ""
        noteFocused = true
    }

    @ViewBuilder
    private func notesList(_ notes: LectureNotes?) -> some View {
        if let notes, !notes.notes.isEmpty {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(notes.notes) { note in
                        LectureNoteRow(note: note, isNow: isNow(note, in: notes)) { model.seekLecture(to: note.seconds) }
                            .wispContextMenu {
                                Button("Go to \(note.stamp)") { model.seekLecture(to: note.seconds) }
                                Button("Delete Note", role: .destructive) {
                                    if let page = model.studyIfMade?.lecture.page {
                                        tools.notes.changeLecture(page, title: notes.title, url: notes.url) { $0.remove(note.id, on: .now) }
                                    }
                                }
                            }
                    }
                }
            }
        } else {
            Text("Notes you add show here in time order. Click a time to jump back to it.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    /// The note for the part of the video playing now.
    private func isNow(_ note: LectureNote, in notes: LectureNotes) -> Bool {
        guard let time = model.studyIfMade?.lecture.video?.time,
              let index = notes.notes.lastIndex(where: { $0.seconds <= time }) else { return false }
        return notes.notes[index].id == note.id
    }

    private func footer(_ notes: LectureNotes?) -> some View {
        HStack(spacing: 14) {
            Button(showsTranscript ? "Notes" : "Transcript") {
                withMotion(model.motion) { showsTranscript.toggle() }
                if showsTranscript, model.studyIfMade?.lecture.transcript == nil { model.loadTranscript() }
            }
            if let notes, !notes.notes.isEmpty {
                Button(copied ? "Copied" : "Copy notes") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(notes.markdown, forType: .string)
                    copied = true
                }
                .wispHelp("Copies the notes as Markdown, each time a link back to that moment")
            }
        }
        .buttonStyle(.wispText)
        .font(.system(size: 12))
    }
}

/// One note: its time (a link back to that moment) and text.
private struct LectureNoteRow: View {
    let note: LectureNote
    let isNow: Bool
    let seek: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button(note.stamp, action: seek)
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.tint)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(.tint.opacity(hovering ? 0.2 : 0.1)))
                .onHover { hovering = $0 }
                .wispHelp("Go to \(note.stamp)")
            Text(note.text)
                .font(.system(size: 12.5))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(isNow ? 0.06 : 0)))
    }
}

/// The video's transcript, following along with the line playing; click a line to go there.
private struct TranscriptList: View {
    let model: BrowserWindowModel
    let lecture: LectureState
    @State private var query = ""

    var body: some View {
        if lecture.isLoadingTranscript {
            WispThinking("Finding the transcript")
            Spacer(minLength: 0)
        } else if let problem = lecture.transcriptProblem {
            Text(problem).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        } else if let lines = lecture.transcript {
            WispSearchField("Search the transcript", text: $query)
                .controlSize(.small)
            let shown = Transcript.search(query, in: lines)
            let current = Transcript.index(at: lecture.video?.time ?? 0, in: lines).map { lines[$0].start }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(shown) { line in
                            Button { model.seekLecture(to: line.start) } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(VideoTimestamp.text(line.start))
                                        .font(.system(size: 10.5, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 42, alignment: .leading)
                                    Text(line.text).font(.system(size: 12.5))
                                        .foregroundStyle(line.start == current ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.vertical, 3)
                                .padding(.horizontal, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(line.start == current ? 0.06 : 0)))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .id(line.start)
                        }
                    }
                }
                .onChange(of: current) { _, line in
                    guard query.isEmpty, let line else { return }
                    withMotion(model.motion) { proxy.scrollTo(line, anchor: .center) }
                }
            }
            if let source = lecture.transcriptSource {
                Text(source == .captions ? "From the video's captions." : "From YouTube's captions.")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
    }
}
