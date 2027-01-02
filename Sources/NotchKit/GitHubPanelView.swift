import SwiftUI

/// GitHub's colours on the island (2026-10-22): the system's own.
enum GitHubColors {
    static var passed: Color { Color(nsColor: .systemGreen) }
    static var failed: Color { Color(nsColor: .systemRed) }
    static var running: Color { Color(nsColor: .systemYellow) }
    static var review: Color { Color(nsColor: .systemBlue) }

    static func segment(_ segment: IslandCheck) -> Color {
        switch segment {
        case .passed: passed
        case .failed: failed
        case .running: running
        }
    }
}

/// The GitHub panel of the open island (2026-10-22, the user's pick of
/// three): what is most worth watching as a card (checks running with a
/// bar of them, checks failed, a review waiting), then the rest as rows,
/// each with its status symbol, its title, and its repo dim at the end. A
/// click opens it on GitHub; the last line says how many more there are.
/// The reveal follows `CalendarPanelView`.
struct GitHubPanelView: View {
    let data: GitHubPanelData
    let contentColor: Color
    let reduceMotion: Bool
    let emit: (NotchIntent) -> Void

    /// Spelled-out `State`, as elsewhere here.
    private var _revealed: State<Bool> = State(initialValue: false)
    private var revealed: Bool {
        get { _revealed.wrappedValue }
        nonmutating set { _revealed.wrappedValue = newValue }
    }

    private func reveal<V: View>(_ view: V, order: Int) -> some View {
        view
            .opacity(revealed ? 1 : 0)
            .offset(y: revealed ? 0 : 3)
            .animation(
                reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 1.0).delay(Double(order) * 0.022),
                value: revealed
            )
    }

    /// Rows are a touch shorter under a card, so two and the "more" line fit.
    private var rowHeight: CGFloat { data.hero == nil ? 20 : 19 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let hero = data.hero {
                reveal(heroCard(hero), order: 0)
                if !data.rows.isEmpty || data.more > 0 {
                    reveal(HandStroke(turn: 2, swing: 0.5)
                        .stroke(contentColor.opacity(0.18), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
                        .frame(height: 0.5)
                        .padding(.top, 6)
                        .padding(.bottom, 3), order: 1)
                }
            } else {
                reveal(Text("GITHUB")
                    .font(.system(size: 9.5, weight: .medium))
                    .tracking(0.6)
                    .foregroundStyle(contentColor.opacity(0.5))
                    .frame(height: 14), order: 0)
            }
            ForEach(Array(data.rows.enumerated()), id: \.element.id) { index, row in
                reveal(button(row.url) { label(row) }, order: 2 + index)
            }
            if data.more > 0 {
                reveal(button(data.moreURL) {
                    Text("\(data.more) more on GitHub")
                        .font(.system(size: 10.5))
                        .foregroundStyle(contentColor.opacity(0.5))
                        .padding(.leading, 19)
                }, order: 2 + data.rows.count)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .padding(.top, 6)
        .foregroundStyle(contentColor)
        .onAppear { revealed = true }
    }

    private func heroCard(_ hero: GitHubPanelData.Hero) -> some View {
        Button {
            emit(.open(hero.url))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    if let avatar = hero.avatar.flatMap(NSImage.init(data:)) {
                        Image(nsImage: avatar)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFill()
                            .frame(width: 14, height: 14)
                            .clipShape(Circle())
                    }
                    Text(hero.tag.uppercased())
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(accent(hero.kind))
                    Spacer(minLength: 4)
                    if hero.kind == .running, let since = hero.since {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(Self.clock(context.date.timeIntervalSince(since)))
                                .font(.system(size: 9.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(accent(hero.kind))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(contentColor.opacity(0.1)))
                        }
                    }
                }
                .frame(height: 16)
                Text(hero.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(contentColor)
                    .lineLimit(1)
                    .padding(.top, 2)
                Text(hero.detail)
                    .font(.system(size: 10))
                    .foregroundStyle(contentColor.opacity(0.55))
                    .lineLimit(1)
                    .padding(.top, 1)
                if !hero.segments.isEmpty {
                    SegmentBar(segments: hero.segments, reduceMotion: reduceMotion)
                        .padding(.top, 7)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(ListRowButtonStyle(reduceMotion: reduceMotion))
        // Where a running one has its clock (2027-01-02): no taller for it.
        .overlay(alignment: .topTrailing) {
            if let action = hero.action {
                Button {
                    emit(.githubAction(hero: hero.id))
                } label: {
                    Text(action.title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(contentColor.opacity(action.isEnabled ? 1 : 0.5))
                        .padding(.horizontal, 10)
                        .frame(height: 20)
                        .background(Capsule().fill(contentColor.opacity(0.15)))
                        .contentShape(Capsule())
                }
                .buttonStyle(ListRowButtonStyle(reduceMotion: reduceMotion))
                .disabled(!action.isEnabled)
            }
        }
    }

    private func accent(_ kind: GitHubPanelData.Hero.Kind) -> Color {
        switch kind {
        case .running: GitHubColors.running
        case .failed: GitHubColors.failed
        case .review: GitHubColors.review
        case .ready: GitHubColors.passed
        }
    }

    /// "2:14" under an hour, "1:02" (hours:minutes) from an hour up, as the
    /// island's own clock reads.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        if total < 3600 { return String(format: "%d:%02d", total / 60, total % 60) }
        return String(format: "%d:%02d", total / 3600, (total % 3600) / 60)
    }

    private func button<Label: View>(_ url: URL, @ViewBuilder label: () -> Label) -> some View {
        Button {
            emit(.open(url))
        } label: {
            label()
                .frame(height: rowHeight)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(ListRowButtonStyle(reduceMotion: reduceMotion))
    }

    private func label(_ row: GitHubPanelData.Row) -> some View {
        HStack(spacing: 6) {
            mark(row.mark)
            Text(row.title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(contentColor.opacity(0.92))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(row.repo)
                .font(.system(size: 10.5))
                .foregroundStyle(contentColor.opacity(0.5))
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// The row's status as a symbol in GitHub's colours, in a 13 pt column
    /// so the titles line up.
    private func mark(_ mark: GitHubPanelData.Row.Mark) -> some View {
        Group {
            switch mark {
            case .review:
                IslandIcon("eye.fill", size: 9, weight: .semibold)
                    .foregroundStyle(GitHubColors.review)
            case .running:
                IslandIcon("circle.dotted", size: 11, weight: .semibold)
                    .foregroundStyle(GitHubColors.running)
            case .passed:
                IslandIcon("checkmark.circle.fill", size: 11)
                    .foregroundStyle(GitHubColors.passed)
            case .failed:
                IslandIcon("xmark.circle.fill", size: 11)
                    .foregroundStyle(GitHubColors.failed)
            case .none:
                IslandIcon("circle", size: 11)
                    .foregroundStyle(contentColor.opacity(0.35))
            }
        }
        .frame(width: 13)
    }
}

/// The hero's checks (2026-10-22): a segment each, finished first, the ones
/// still going faint and breathing; past twelve, one bar filling.
struct SegmentBar: View {
    let segments: [IslandCheck]
    let reduceMotion: Bool

    private var _breathing: State<Bool> = State(initialValue: false)
    private var breathing: Bool {
        get { _breathing.wrappedValue }
        nonmutating set { _breathing.wrappedValue = newValue }
    }

    var body: some View {
        Group {
            if segments.count <= CheckRing.maxSegments {
                HStack(spacing: 3) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                        HandStroke(turn: index * 3)
                            .stroke(GitHubColors.segment(segment), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                            .opacity(segment == .running ? (breathing ? 0.7 : 0.35) : 1)
                    }
                }
            } else {
                ZStack {
                    HandStroke()
                        .stroke(GitHubColors.running.opacity(0.25), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                    HandStroke(end: CheckRing.doneFraction(segments))
                        .stroke(segments.contains(.failed) ? GitHubColors.failed : GitHubColors.running,
                                style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                }
            }
        }
        .frame(height: 4)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { breathing = true }
        }
    }
}

/// The running item's ring (2026-10-22, the user's pick): the hero's bar bent
/// into a circle, a segment per check from the top clockwise, finished first.
/// Past twelve the segments would be specks, so it fills smoothly instead,
/// red once one has failed.
struct CheckRing: View {
    static let maxSegments = 12

    let segments: [IslandCheck]
    let reduceMotion: Bool

    private var _breathing: State<Bool> = State(initialValue: false)
    private var breathing: Bool {
        get { _breathing.wrappedValue }
        nonmutating set { _breathing.wrappedValue = newValue }
    }

    static func doneFraction(_ segments: [IslandCheck]) -> Double {
        segments.isEmpty ? 0 : Double(segments.filter { $0 != .running }.count) / Double(segments.count)
    }

    var body: some View {
        ZStack {
            if segments.count <= Self.maxSegments {
                let slice = 1 / Double(max(segments.count, 1))
                // The marker's round ends reach into the gap: room for both.
                let gap = segments.count > 1 ? min(0.11, slice * 0.5) : 0
                ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                    HandArc(start: Double(index) * slice + gap / 2, length: slice - gap)
                        .stroke(GitHubColors.segment(segment),
                                style: StrokeStyle(lineWidth: segments.count > 6 ? 1.8 : 2.2, lineCap: segments.count > 6 ? .butt : .round))
                        .opacity(segment == .running ? (breathing ? 0.75 : 0.35) : 1)
                }
            } else {
                HandArc()
                    .stroke(GitHubColors.running.opacity(0.25), lineWidth: 2.2)
                HandArc(length: Self.doneFraction(segments))
                    .stroke(segments.contains(.failed) ? GitHubColors.failed : GitHubColors.running,
                            style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
        }
        .frame(width: 14, height: 14)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { breathing = true }
        }
    }
}

/// A GitHub blip's leading glyph (2026-10-22, the user's pick): the person's
/// avatar with a small badge for what they did, or, for checks and runs,
/// the glyph on a disc in the event's colour.
struct GitHubBlipGlyph: View {
    let avatar: NSImage?
    let symbol: String
    let color: Color

    var body: some View {
        if let avatar {
            Image(nsImage: avatar)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 20, height: 20)
                .clipShape(Circle())
                .overlay(alignment: .bottomTrailing) {
                    IslandIcon(symbol, size: 5.5, weight: .black)
                        .foregroundStyle(.white)
                        .frame(width: 11, height: 11)
                        .background(HandArc().fill(color))
                        .overlay(HandArc().stroke(Color.black, lineWidth: 1.5))
                        .offset(x: 3, y: 2)
                }
        } else {
            IslandIcon(symbol, size: 9, weight: .bold)
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                // Line and wash in the event's colour, like the icons (2027-01-02).
                .background(HandArc().fill(color.opacity(0.35)))
                .overlay(HandArc().stroke(color, lineWidth: 1.5))
        }
    }
}

/// The running item's glyph for a run outside a PR, which has no per-check
/// detail (2026-10-22): an arc turning once every 1.2 s, and the count of
/// what runs when more than one does. Still under Reduce Motion.
struct GitHubRunRing: View {
    let color: Color
    let count: Int?
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            HandArc()
                .stroke(color.opacity(0.25), lineWidth: 2)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
                let turn = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: 1.2) / 1.2
                // Along the drawn line, not a turning copy of it.
                HandArc(start: turn, length: 0.3)
                    .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            if let count, count > 1 {
                Text("\(count)")
                    .font(.system(size: 8, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(color)
            }
        }
        .frame(width: 14, height: 14)
    }
}
