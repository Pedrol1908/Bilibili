import SwiftUI

final class DanmakuEngine {
    struct Entry: Identifiable {
        let id: Int64
        let text: String
        let color: Color
        let start: Double
        let lane: Int
        let duration: Double
        let width: CGFloat
        let kind: Int
    }

    private(set) var entries: [Entry] = []
    let laneCount: Int
    private let fixedRows = 3

    init(laneCount: Int = 8) {
        self.laneCount = laneCount
    }

    func reset() {
        entries = []
    }

    func feed(_ list: [Danmaku], width: CGFloat) {
        var occupied = [Double](repeating: 0, count: laneCount)
        var topRows = [Double](repeating: 0, count: fixedRows)
        var bottomRows = [Double](repeating: 0, count: fixedRows)
        var result: [Entry] = []

        for item in list.sorted(by: { $0.progress < $1.progress }) {
            let start = Double(item.progress) / 1000.0
            let color = item.color == 0xffffff ? Color.white : Color(hex: item.color)

            if item.mode == 4 || item.mode == 5 {
                let isTop = item.mode == 5
                var rows = isTop ? topRows : bottomRows
                var row = -1
                for index in 0..<rows.count where rows[index] <= start {
                    row = index
                    break
                }
                if row < 0 { continue }
                rows[row] = start + 4.0
                if isTop { topRows = rows } else { bottomRows = rows }
                result.append(Entry(
                    id: item.id,
                    text: item.content,
                    color: color,
                    start: start,
                    lane: row,
                    duration: 4.0,
                    width: 0,
                    kind: isTop ? 1 : 2
                ))
                continue
            }

            let textWidth = CGFloat(item.content.count) * 15 + 28
            let travel = Double((width + textWidth) / 150.0)
            var lane = -1
            var best = Double.greatestFiniteMagnitude
            for index in 0..<laneCount where occupied[index] <= start {
                if occupied[index] < best {
                    best = occupied[index]
                    lane = index
                }
            }
            if lane < 0 { continue }
            occupied[lane] = start + travel
            result.append(Entry(
                id: item.id,
                text: item.content,
                color: color,
                start: start,
                lane: lane,
                duration: travel,
                width: textWidth,
                kind: 0
            ))
        }
        entries = result
    }
}

struct DanmakuCanvas: View {
    let engine: DanmakuEngine
    let time: Double
    let opacity: Double

    var body: some View {
        GeometryReader { _ in
            Canvas { context, size in
                let laneHeight = min(30.0, size.height / CGFloat(max(engine.laneCount, 1)))
                for entry in engine.entries {
                    let elapsed = time - entry.start
                    if elapsed < 0 { continue }
                    var text = Text(entry.text)
                        .font(.system(size: 15, weight: .semibold))
                    text = text.foregroundColor(entry.color)
                    if entry.kind == 0 {
                        if elapsed > entry.duration { continue }
                        let progress = CGFloat(elapsed / entry.duration)
                        let x = size.width - (size.width + entry.width) * progress
                        let y = laneHeight * CGFloat(entry.lane) + laneHeight / 2 + 6
                        context.draw(text, at: CGPoint(x: x, y: y), anchor: .leading)
                    } else if elapsed <= 4.0 {
                        let y = entry.kind == 1
                            ? 24 + CGFloat(entry.lane) * 26
                            : size.height - 44 - CGFloat(entry.lane) * 26
                        context.draw(text, at: CGPoint(x: size.width / 2, y: y), anchor: .center)
                    }
                }
            }
        }
        .opacity(opacity)
        .allowsHitTesting(false)
    }
}
