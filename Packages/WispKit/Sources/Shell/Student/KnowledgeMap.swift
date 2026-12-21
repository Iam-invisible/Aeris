import BrowserCore
import DesignSystem
import Study
import SwiftUI

/// Follow an idea to its pages, or move to another idea learned from one of the same readings.
struct KnowledgeMap: View {
    let model: BrowserWindowModel
    @State private var ideas: [KnownIdea] = []
    @State private var selected: String?
    @State private var query = ""
    @State private var loaded = false

    private var matches: [KnownIdea] {
        query.isEmpty ? ideas : ideas.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        Group {
            if !model.helpers.knownIdeas {
                ContentUnavailableView("Ideas you know is off", systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("Turn it on in Settings › Tools to see your knowledge map."))
            } else if !loaded {
                ProgressView()
            } else if ideas.isEmpty {
                ContentUnavailableView("No concepts yet", systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("Save a flashcard, highlight a term or use Explain Simply on a page."))
            } else {
                VStack(spacing: 12) {
                    HStack {
                        TextField("Find a concept", text: $query).textFieldStyle(.roundedBorder)
                        Menu("Concepts (\(matches.count))") {
                            ForEach(matches) { idea in Button(idea.name) { selected = idea.id } }
                        }.fixedSize()
                    }
                    if let center = matches.first(where: { $0.id == selected }) ?? matches.first {
                        ScrollView {
                            connections(center)
                                .frame(maxWidth: 800).frame(maxWidth: .infinity)
                        }
                    } else { ContentUnavailableView.search(text: query) }
                }.padding(18)
            }
        }
        .task(id: model.helpers.knownIdeas) {
            guard model.helpers.knownIdeas, model.canUseBoards else { return }
            let library = await KnownIdeas.shared.library(for: model)
            guard !Task.isCancelled else { return }
            ideas = library.ideas.values.sorted {
                if $0.sources.count != $1.sources.count { return $0.sources.count > $1.sources.count }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            loaded = true
        }
    }

    private func connections(_ center: KnownIdea) -> some View {
        let links = StudyConnections(center: center, ideas: ideas)
        let nodes = Array(links.related.prefix(6))
        return VStack(alignment: .leading, spacing: 14) {
            Text("Lines connect concepts you encountered on the same page. Select one to explore it.")
                .font(.callout).foregroundStyle(.secondary)
            GeometryReader { proxy in
                let size = proxy.size
                let middle = CGPoint(x: size.width / 2, y: size.height / 2)
                let width = min(170, size.width * 0.28)
                let points = nodes.indices.map { i -> CGPoint in
                    let angle = Double(i) * .pi * 2 / Double(nodes.count)
                    return CGPoint(x: middle.x + cos(angle) * (middle.x - width / 2 - 6),
                                   y: middle.y + sin(angle) * (middle.y - 33))
                }
                ZStack {
                    Canvas { context, _ in
                        for point in points {
                            var path = Path()
                            path.move(to: middle)
                            path.addLine(to: point)
                            context.stroke(path, with: .color(.accentColor.opacity(0.55)), lineWidth: 1.5)
                        }
                    }
                    Text(center.name).font(.headline).foregroundStyle(.white)
                        .multilineTextAlignment(.center).lineLimit(3)
                        .padding(8).frame(width: width).background(Color(red: 0.12, green: 0.37, blue: 0.32),
                                                                  in: RoundedRectangle(cornerRadius: 13))
                        .position(middle)
                    ForEach(nodes.indices, id: \.self) { i in
                        Button {
                            withMotion(model.motion) { query = ""; selected = nodes[i].id }
                        } label: {
                            Text(nodes[i].name).font(.callout.weight(.medium)).lineLimit(2)
                                .multilineTextAlignment(.center).padding(8).frame(width: width)
                                .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                        }.buttonStyle(.plain).position(points[i])
                    }
                }
            }.frame(height: nodes.isEmpty ? 82 : 245)
            if nodes.isEmpty {
                Text("No other saved concepts share this page yet.").foregroundStyle(.secondary)
            } else if links.related.count > nodes.count {
                Menu("All \(links.related.count) connections") {
                    ForEach(links.related) { idea in Button(idea.name) { query = ""; selected = idea.id } }
                }.fixedSize()
            }
            Divider()
            Text("Where you met it · \(links.pages.count) pages").wispTitleFont(16)
            InlineReview(model: model, idea: center).id(center.id)
            ForEach(Array(center.sources.enumerated()), id: \.offset) { _, source in
                VStack(alignment: .leading, spacing: 5) {
                    if let url = source.url {
                        Button(source.title.isEmpty ? url.absoluteString : source.title) {
                            model.closeAppPage()
                            model.open(url)
                        }.buttonStyle(.wispLink).disabled(!model.boardAllows(url))
                    }
                    Text(source.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                Divider()
            }
        }.padding(4)
    }
}

/// Only a due card in this Space can be graded here. Reveal it before showing the source text.
struct InlineReview: View {
    let model: BrowserWindowModel
    let idea: KnownIdea
    @State private var revealed = false

    var body: some View {
        if model.isEnabled(.quiz), !model.isPrivate, model.helpers.knownIdeas,
           let decks = model.studyTools?.decks,
           let card = StudyConnections.matchingCard(idea, due: decks.due(in: model.spaceID)) {
            VStack(alignment: .leading, spacing: 8) {
                Text(card.front).font(.headline).fixedSize(horizontal: false, vertical: true)
                if revealed {
                    Text(card.back).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 4) {
                        ForEach(ReviewGrade.allCases) { grade in
                            Button(grade.title) {
                                decks.review(card.id, grade: grade, in: model.spaceID)
                                revealed = false
                                model.closeIdeaCard()
                                model.ideasChanged()
                            }.controlSize(.small)
                        }
                    }
                } else { Button("Reveal answer") { revealed = true }.controlSize(.small) }
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
        }
    }
}
