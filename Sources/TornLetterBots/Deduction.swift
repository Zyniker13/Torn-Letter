import Foundation
import TornLetterCore

/// What one seat can work out about one half of the letter (the color or the name) by weighing
/// every set of scraps its rivals could still hold.
struct HalfDeduction {
    /// How likely each cell is to be the answer.
    var answer: [Double]
    /// For each rival, how likely that rival's scrap is to allow each cell.
    var allows: [Int: [Double]]
    /// For each rival, how much a yes or no about each cell would tell this seat, in bits.
    var gain: [Int: [Double]]
}

/// One rival's possible scraps in one half.
struct Suspects {
    let rival: Int
    let sets: [CellSet]
    let weights: [Double]
}

enum Deduction {
    /// Weighs all combinations exactly, using the dealer's own promise that the scraps together
    /// leave one answer and that none of them is idle.
    static func exact(own: CellSet, suspects: [Suspects], cells: Int) -> HalfDeduction {
        let width = cells
        // joint[rival][scrap * width + cell]: weight of the worlds where that rival holds that
        // scrap and the answer is that cell.
        var joint = suspects.map { [Double](repeating: 0, count: $0.sets.count * width) }
        var chosen = [Int](repeating: 0, count: suspects.count)
        var hand = [CellSet](repeating: own, count: suspects.count + 1)

        func walk(_ depth: Int, _ shared: CellSet, _ weight: Double) {
            if depth == suspects.count {
                guard let cell = shared.single, noneIdle(hand) else { return }
                for rival in suspects.indices { joint[rival][chosen[rival] * width + cell] += weight }
                return
            }
            let options = suspects[depth]
            for index in options.sets.indices {
                let next = shared.intersection(options.sets[index])
                if next.isEmpty { continue }
                chosen[depth] = index
                hand[depth + 1] = options.sets[index]
                walk(depth + 1, next, weight * options.weights[index])
            }
        }
        walk(0, own, 1)
        return summarize(joint: joint, suspects: suspects, cells: cells)
    }

    /// Treats every rival on its own, without the promise that one answer is left. Weaker than
    /// `exact`, and closer to how a careful person reasons.
    static func separate(own: CellSet, suspects: [Suspects], cells: Int) -> HalfDeduction {
        var answer = (0..<cells).map { own.contains($0) ? 1.0 : 0 }
        var allows: [Int: [Double]] = [:]
        var gain: [Int: [Double]] = [:]
        for group in suspects {
            let total = group.weights.reduce(0, +)
            let share = (0..<cells).map { cell in
                let allowing = zip(group.sets, group.weights).reduce(0.0) { sum, scrap in
                    scrap.0.contains(cell) ? sum + scrap.1 : sum
                }
                return allowing / max(total, .ulpOfOne)
            }
            allows[group.rival] = share
            for cell in 0..<cells { answer[cell] *= share[cell] }
        }
        normalize(&answer)
        for group in suspects {
            let share = allows[group.rival] ?? []
            gain[group.rival] = (0..<cells).map { cell in
                // The spread of the answer, felt most on cells that might be the answer.
                share[cell] * (1 - share[cell]) * (0.25 + answer[cell] * Double(cells))
            }
        }
        return HalfDeduction(answer: answer, allows: allows, gain: gain)
    }

    private static func noneIdle(_ hand: [CellSet]) -> Bool {
        for idle in hand.indices {
            var others = UInt32.max
            for index in hand.indices where index != idle { others &= hand[index].bits }
            if others.nonzeroBitCount < 2 { return false }
        }
        return true
    }

    private static func summarize(joint: [[Double]], suspects: [Suspects], cells: Int) -> HalfDeduction {
        var answer = [Double](repeating: 0, count: cells)
        if let first = joint.first {
            for index in first.indices { answer[index % cells] += first[index] }
        }
        let total = answer.reduce(0, +)
        let before = entropy(answer, total: total)
        var allows: [Int: [Double]] = [:]
        var gain: [Int: [Double]] = [:]
        for (position, group) in suspects.enumerated() {
            var allowShare = [Double](repeating: 0, count: cells)
            var gains = [Double](repeating: 0, count: cells)
            for asked in 0..<cells {
                var yes = [Double](repeating: 0, count: cells)
                for index in group.sets.indices where group.sets[index].contains(asked) {
                    for cell in 0..<cells { yes[cell] += joint[position][index * cells + cell] }
                }
                let yesTotal = yes.reduce(0, +)
                var no = answer
                for cell in 0..<cells { no[cell] = max(0, no[cell] - yes[cell]) }
                let share = total > 0 ? yesTotal / total : 0
                allowShare[asked] = share
                let after = share * entropy(yes, total: yesTotal) + (1 - share) * entropy(no, total: total - yesTotal)
                gains[asked] = max(0, before - after)
            }
            allows[group.rival] = allowShare
            gain[group.rival] = gains
        }
        normalize(&answer)
        return HalfDeduction(answer: answer, allows: allows, gain: gain)
    }

    private static func entropy(_ weights: [Double], total: Double) -> Double {
        guard total > 0 else { return 0 }
        var sum = 0.0
        for weight in weights where weight > 0 {
            let share = weight / total
            sum -= share * log2(share)
        }
        return sum
    }

    private static func normalize(_ weights: inout [Double]) {
        let total = weights.reduce(0, +)
        guard total > 0 else { return }
        for index in weights.indices { weights[index] /= total }
    }
}
