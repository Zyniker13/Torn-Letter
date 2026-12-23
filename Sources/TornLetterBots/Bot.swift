import ColorBook
import TornLetterCore

/// How well a computer player reasons.
public enum BotLevel: String, CaseIterable, Hashable, Sendable, Codable {
    /// Goes by the seals and its own scraps, and never wonders what a rival is holding.
    case apprentice
    /// Weighs which scraps each rival could hold, one rival at a time.
    case clerk
    /// Weighs all the rivals' scraps together, as the dealer dealt them.
    case scholar
}

/// A computer player. It is given an `SeatView`, so it knows only what a person in its seat
/// would know. The random generator is the caller's, which keeps whole games repeatable.
public struct Bot: Hashable, Sendable, Codable {
    public let level: BotLevel

    public init(level: BotLevel) { self.level = level }

    /// Chooses a move for the seat whose move it is.
    public func move(_ view: SeatView, rng: inout SeededRNG) -> Move? {
        switch view.phase {
        case .turn: takeTurn(view, rng: &rng)
        case .owing: question(view, targets: [view.turnSeat], rng: &rng)
        case .question(_, _, let guess, _), .call(let guess, _, _): .answer(answer(view, to: guess, rng: &rng))
        case .solved: nil
        }
    }

    // MARK: - Turns

    /// How sure the bot must be of the whole answer before it calls.
    private var nerve: Double {
        switch level {
        case .apprentice: 0.45
        case .clerk: 0.55
        case .scholar: 0.55
        }
    }

    private func takeTurn(_ view: SeatView, rng: inout SeededRNG) -> Move? {
        let color = deduceColors(view)
        let name = deduceNames(view)
        if let best = bestCall(view, color: color, name: name), best.chance >= nerve { return .call(best.guess) }
        return question(view, targets: view.rivals, color: color, name: name, rng: &rng)
            ?? bestCall(view, color: color, name: name).map { .call($0.guess) }
    }

    private func bestCall(
        _ view: SeatView, color: HalfDeduction, name: HalfDeduction
    ) -> (guess: Guess, chance: Double)? {
        guard let bestColor = view.openColors.max(by: { color.answer[$0] < color.answer[$1] }),
            let bestName = view.openNames.max(by: { name.answer[$0] < name.answer[$1] })
        else { return nil }
        return (Guess(color: bestColor, name: bestName), color.answer[bestColor] * name.answer[bestName])
    }

    private func question(_ view: SeatView, targets: [Int], rng: inout SeededRNG) -> Move? {
        question(view, targets: targets, color: deduceColors(view), name: deduceNames(view), rng: &rng)
    }

    private func question(
        _ view: SeatView, targets: [Int], color: HalfDeduction, name: HalfDeduction, rng: inout SeededRNG
    ) -> Move? {
        var best: (move: Move, value: Double)?
        for target in targets {
            let record = view.records[target]
            guard let colorGain = color.gain[target], let nameGain = name.gain[target],
                let colorYes = color.allows[target], let nameYes = name.allows[target]
            else { continue }
            for shownColor in view.board.colors.indices {
                for shownName in view.board.names.indices {
                    let guess = Guess(color: shownColor, name: shownName)
                    guard record.canBeAsked(guess) else { continue }
                    // When both halves fail only one of them is admitted, so each is worth less.
                    let bothFail = (1 - colorYes[shownColor]) * (1 - nameYes[shownName])
                    let luck = Double(rng.below(1_000)) / 1_000 * wobble
                    let value = (colorGain[shownColor] + nameGain[shownName]) * (1 - bothFail / 2) + luck
                    if value > best?.value ?? -1 { best = (.ask(seat: target, guess), value) }
                }
            }
        }
        return best?.move
    }

    /// Chance variation between questions, in bits. It keeps bots from asking in lockstep.
    private var wobble: Double {
        switch level {
        case .apprentice: 0.5
        case .clerk: 0.05
        case .scholar: 0.02
        }
    }

    // MARK: - Answers

    private func answer(_ view: SeatView, to guess: Guess, rng: inout SeededRNG) -> Answer {
        let colorFits = view.ownColorScrap.allows.contains(guess.color)
        let nameFits = view.ownNameScrap.allows.contains(guess.name)
        switch (colorFits, nameFits) {
        case (true, true): return .possible
        case (false, true): return .notThatColor
        case (true, false): return .notThatName
        case (false, false):
            if level == .apprentice { return rng.below(2) == 0 ? .notThatColor : .notThatName }
            // Admit the half that leaves rivals the most scraps to choose between.
            let record = view.records[view.seat]
            let colorLeft = share(view.catalogue.colors, fits: record.fitsColor) { !$0.contains(guess.color) }
            let nameLeft = share(view.catalogue.names, fits: record.fitsName) { !$0.contains(guess.name) }
            return colorLeft >= nameLeft ? .notThatColor : .notThatName
        }
    }

    /// Of the scraps this seat might seem to hold, the share that would survive an answer.
    private func share<Fact>(
        _ scraps: [Scrap<Fact>], fits: (CellSet) -> Bool, survives: (CellSet) -> Bool
    ) -> Double {
        let open = scraps.filter { fits($0.allows) }
        let total = open.reduce(0) { $0 + $1.weight }
        let left = open.filter { survives($0.allows) }.reduce(0) { $0 + $1.weight }
        return total > 0 ? Double(left) / Double(total) : 0
    }

    // MARK: - Reasoning

    private func deduceColors(_ view: SeatView) -> HalfDeduction {
        deduce(
            view, view.catalogue.colors, own: view.ownColorScrap.allows, open: view.openColors,
            cells: view.board.colors.count, fits: { $0.fitsColor($1) })
    }

    private func deduceNames(_ view: SeatView) -> HalfDeduction {
        deduce(
            view, view.catalogue.names, own: view.ownNameScrap.allows, open: view.openNames,
            cells: view.board.names.count, fits: { $0.fitsName($1) })
    }

    private func deduce<Fact>(
        _ view: SeatView, _ scraps: [Scrap<Fact>], own: CellSet, open: CellSet, cells: Int,
        fits: (Record, CellSet) -> Bool
    ) -> HalfDeduction {
        if level == .apprentice { return bySeals(view, open: open, cells: cells) }
        let suspects = view.rivals.map { rival in
            let possible = scraps.filter { fits(view.records[rival], $0.allows) }
            return Suspects(rival: rival, sets: possible.map(\.allows), weights: possible.map { Double($0.weight) })
        }
        return level == .scholar
            ? Deduction.exact(own: own, suspects: suspects, cells: cells)
            : Deduction.separate(own: own, suspects: suspects, cells: cells)
    }

    /// The apprentice's view: every cell not crossed out is as good as any other.
    private func bySeals(_ view: SeatView, open: CellSet, cells: Int) -> HalfDeduction {
        let even = 1 / Double(max(open.count, 1))
        let answer = (0..<cells).map { open.contains($0) ? even : 0 }
        let half = [Double](repeating: 0.5, count: cells)
        let gain = (0..<cells).map { open.contains($0) ? 0.5 : 0 }
        return HalfDeduction(
            answer: answer,
            allows: Dictionary(uniqueKeysWithValues: view.rivals.map { ($0, half) }),
            gain: Dictionary(uniqueKeysWithValues: view.rivals.map { ($0, gain) }))
    }
}
