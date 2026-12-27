import SwiftUI
import TornLetterBots
import TornLetterPlay

extension FarDesk.State {
    var text: String {
        switch self {
        case .yours: "Your move"
        case .waiting(let name?): "Waiting for \(name)"
        case .waiting(nil): "Waiting for someone to join"
        case .arriving: "Waiting for Game Center"
        case .unsent: "Your move will be sent when you’re connected"
        case .solved(_, true): "You solved it"
        case .solved(let name, false): "\(name) solved it"
        case .abandoned: "Ended without an answer"
        case .tooNew: "Update Torn Letter to play this one"
        case .unreadable: "This letter can’t be read"
        }
    }
}

/// The player's letters with people elsewhere, and the way to begin one.
struct FarLettersView: View {
    let model: GameModel
    @Environment(\.dismiss) private var dismiss
    @State private var leaving: FarDesk.Row?

    private var online: Online { model.online }
    private var desk: FarDesk { online.desk }

    var body: some View {
        NavigationStack {
            Form {
                if desk.isOpen { letters } else { signIn }
            }
            .formStyle(.grouped)
            .navigationTitle("Play Online")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .task { await desk.refresh() }
            .refreshable { await desk.refresh() }
            .confirmationDialog(
                "Give up this letter?",
                isPresented: Binding {
                    leaving != nil
                } set: {
                    if !$0 { leaving = nil }
                },
                titleVisibility: .visible, presenting: leaving
            ) { row in
                Button("Give Up", role: .destructive) { Task { await model.leaveFar(row.id) } }
            } message: { _ in
                Text("A computer player takes your seat, and the others play on.")
            }
        }
    }

    @ViewBuilder private var signIn: some View {
        Section {
            if online.canSignIn {
                Button("Sign In to Game Center") { online.signIn() }.accessibilityIdentifier("sign-in")
            } else if online.isRestricted {
                Text("Online play is turned off for this Game Center account.")
            } else {
                Text("Sign in to Game Center in your device’s settings, then come back.")
            }
        } footer: {
            Text("Torn Letter uses Game Center to find other players and to carry letters between you.")
        }
    }

    @ViewBuilder private var letters: some View {
        Section {
            NavigationLink("New Letter") {
                NewFarLetterView(model: model) { id in
                    dismiss()
                    model.openFar(id)
                }
            }
            .accessibilityIdentifier("new-far-letter")
        } footer: {
            Text("Everyone plays on their own device, whenever they like, with a week for each move.")
        }
        if desk.isInTrouble {
            Section {
                Label("Game Center can’t be reached. Your moves are kept until it can.", systemImage: "wifi.slash")
            }
        }
        if !desk.rows.isEmpty {
            Section("Your Letters") { ForEach(desk.rows) { row($0) } }
        }
    }

    private func row(_ row: FarDesk.Row) -> some View {
        HStack {
            Button {
                dismiss()
                model.openFar(row.id)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.others.isEmpty ? "New letter" : row.others.formatted(.list(type: .and))).font(.headline)
                    Text(row.state.text).font(.subheadline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .disabled(!row.canOpen)
            .accessibilityIdentifier("far-letter")
            Button {
                if row.isOver { Task { await model.leaveFar(row.id) } } else { leaving = row }
            } label: {
                Image(systemName: row.isOver ? "xmark.circle" : "flag").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel(row.isOver ? "Remove" : "Give up")
        }
        .buttonStyle(.plain)
    }
}

/// Who plays the next far letter.
struct NewFarLetterView: View {
    let model: GameModel
    let didBegin: (String) -> Void
    @State private var people = 2
    @State private var bots = 1
    @State private var level = BotLevel.clerk
    @State private var invited: Set<Friend> = []
    @State private var hasAsked = false
    @State private var hasFailed = false

    private var desk: FarDesk { model.online.desk }

    var body: some View {
        Form {
            Section {
                Stepper("People: \(people)", value: $people, in: 2...5)
                Stepper("Computer players: \(bots)", value: $bots, in: 0...3)
            } footer: {
                Text(
                    (3...5).contains(people + bots)
                        ? "You are one of the people." : "A letter needs three to five players.")
            }
            Section {
                Picker("Computer players", selection: $level) {
                    ForEach(BotLevel.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            } footer: {
                Text("\(level.about) One also takes over for anybody who leaves.")
            }
            Section {
                if hasAsked {
                    if desk.friends.isEmpty { Text("Game Center shows no friends to invite.") }
                    ForEach(desk.friends) { friend in
                        Toggle(friend.name, isOn: isInvited(friend))
                            .disabled(!invited.contains(friend) && invited.count >= people - 1)
                    }
                } else {
                    Button("Invite Friends") {
                        Task {
                            await desk.loadFriends()
                            hasAsked = true
                        }
                    }
                    .accessibilityIdentifier("invite-friends")
                }
            } footer: {
                Text(
                    "Game Center finds players for the other seats. If somebody has already begun a letter with a "
                        + "seat free, you may join theirs instead, with the computer players they chose.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("New Letter")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if desk.isBeginning {
                    ProgressView()
                } else {
                    Button("Deal") { deal() }
                        .disabled(!setup.isPlayable)
                        .accessibilityIdentifier("deal-far")
                }
            }
        }
        .onChange(of: people) { while invited.count > people - 1 { invited.removeFirst() } }
        .alert("The letter couldn’t be started", isPresented: $hasFailed) {
        } message: {
            Text("Game Center didn’t answer. Try again in a little while.")
        }
    }

    private var setup: FarLetter.Setup {
        FarLetter.Setup(seed: model.newSeed(), people: people, bots: bots, level: level)
    }

    private func isInvited(_ friend: Friend) -> Binding<Bool> {
        Binding {
            invited.contains(friend)
        } set: {
            if $0 { invited.insert(friend) } else { invited.remove(friend) }
        }
    }

    private func deal() {
        Task {
            if let id = await desk.begin(setup, inviting: Array(invited)) { didBegin(id) } else { hasFailed = true }
        }
    }
}
