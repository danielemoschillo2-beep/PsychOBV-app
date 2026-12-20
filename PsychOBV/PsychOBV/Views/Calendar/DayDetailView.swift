import SwiftUI
import SwiftData

/// 5b — il singolo giorno. «La mattina» con l'obiettivo, i pensieri del momento se ce ne sono
/// («Durante il giorno», issue #14), «La sera» con l'alone del colore, la parola dell'umore e
/// quello che è stato scritto.
///
/// Niente punteggi e niente giudizi: si rilegge una giornata, non la si valuta.
struct DayDetailView: View {
    let user: User
    let day: CalendarDay

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var goal: DailyGoal?
    @State private var morningStory: String?
    @State private var eveningText: String?
    @State private var moments: [Moment] = []

    /// Un pensiero del momento, già letto dal database.
    private struct Moment: Identifiable {
        let id: UUID
        let time: Date
        let mood: MoodColor
        let text: String?
    }

    private var dark: Bool { colorScheme == .dark }

    var body: some View {
        ZStack {
            AppColors.backgroundAlt.ignoresSafeArea()

            if let mood = day.mood {
                CheckInBackground(mood: mood, dark: dark, screen: .evening, variant: "giorno")
                    .opacity(0.7)
            }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .textCase(.uppercase)
                        .font(.app(11.5, weight: .medium))
                        .tracking(1.05)
                        .foregroundStyle(AppColors.smallText(0.42))
                        .padding(.top, 26)

                    // Solo i pezzi che hanno qualcosa da dire, con una riga fra l'uno e l'altro:
                    // su un giorno appena cominciato non ci sono frasi che parlano di quello
                    // che non è ancora arrivato (#24).
                    ForEach(Array(blocks.enumerated()), id: \.element) { position, block in
                        if position > 0 { divider }
                        view(for: block)
                            .padding(.top, position == 0 ? 22 : 0)
                    }
                }
                .padding(.horizontal, AppSpacing.screenHorizontal)
                .padding(.bottom, 44)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onAppear(perform: load)
    }

    // MARK: - Quali pezzi

    private enum Block: Hashable { case morning, moments, evening }

    /// I pezzi da mostrare, in ordine. Il giorno in corso (o uno che non è ancora arrivato) non
    /// mostra «Nessun obiettivo» né «Niente, quella sera»: quelle frasi valgono per un giorno
    /// finito, non per uno che sta ancora andando (#24).
    private var blocks: [Block] {
        var blocks: [Block] = []
        if hasMorning || isOver { blocks.append(.morning) }
        if !moments.isEmpty { blocks.append(.moments) }
        if hasEvening || isOver { blocks.append(.evening) }
        return blocks
    }

    @ViewBuilder
    private func view(for block: Block) -> some View {
        switch block {
        case .morning: morningBlock
        case .moments: momentsBlock
        case .evening: eveningBlock
        }
    }

    /// C'è qualcosa da dire sulla mattina: un obiettivo, una giornata di pausa o già piena,
    /// oppure l'onboarding fatto la sera.
    private var hasMorning: Bool {
        goal?.goalText != nil || day.isRest || morningStory != nil
            || FirstDay.isLateStart(user: user, today: day.date)
    }

    /// Un giorno senza obiettivo. La pausa presa, il fatto grave e il supporto (Fase 9) si salvano
    /// come pausa, ma non sono il giorno libero: stesse parole della Home (deciso da Daniele,
    /// 30 settembre 2026).
    private var restTitle: String {
        switch goal?.outcome {
        case .pauseProposed: "Giorno di pausa."
        case .grave, .support: "Niente obiettivo."
        default: goal?.generationMode == .pause ? "Giorno libero." : "Giornata già piena."
        }
    }

    private var hasEvening: Bool {
        day.moodFromEvening && day.mood != nil
    }

    /// Il giorno è passato: quello che non c'è, non ci sarà più.
    private var isOver: Bool {
        day.date < Calendar.current.startOfDay(for: AppClock.shared.today)
    }

    // MARK: - Pezzi

    private var divider: some View {
        Rectangle()
            .fill(AppColors.ink.opacity(0.10))
            .frame(height: 1)
            .padding(.vertical, 26)
    }

    /// I pensieri del momento, in ordine di ora. Non cambiano il colore del giorno.
    private var momentsBlock: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("DURANTE IL GIORNO")
                .font(.app(11, weight: .medium))
                .tracking(1.05)
                .foregroundStyle(AppColors.smallText(0.36))

            ForEach(moments) { moment in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(MoodPalette.color(for: moment.mood, dark: dark))
                            .frame(width: 18, height: 18)
                            .blur(radius: 2)
                            .opacity(dark ? 0.7 : 0.9)

                        Text(moment.mood.eveningTitle)
                            .font(.app(19, weight: .medium, relativeTo: .title3))
                            .foregroundStyle(AppColors.ink)

                        Text(moment.time.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))
                            .font(.app(14))
                            .monospacedDigit()
                            .foregroundStyle(AppColors.smallText(0.4))
                    }

                    if let text = moment.text {
                        Text(text)
                            .font(.app(17, relativeTo: .body))
                            .foregroundStyle(AppColors.secondaryText(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var morningBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("LA MATTINA")
                .font(.app(11, weight: .medium))
                .tracking(1.05)
                .foregroundStyle(AppColors.smallText(0.36))

            if let text = goal?.goalText {
                Text(TextFitter.display(text))
                    .font(.app(31, weight: .medium, relativeTo: .title))
                    .tracking(-1.1)
                    .foregroundStyle(AppColors.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if goal?.isCompleted == true {
                    Text("Fatto.")
                        .font(.app(17, weight: .medium))
                        .foregroundStyle(AppColors.smallText(0.55))
                }
            } else if day.isRest {
                Text(restTitle)
                    .font(.app(24, weight: .medium, relativeTo: .title2))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(AppColors.secondaryText(0.75))
            } else if FirstDay.isLateStart(user: user, today: day.date) {
                // Il giorno dell'onboarding fatto tardi: non è un obiettivo mancato (#21).
                Text("Hai cominciato la sera.")
                    .font(.app(24, weight: .medium, relativeTo: .title2))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(AppColors.secondaryText(0.75))
            } else {
                Text("Nessun obiettivo.")
                    .font(.app(24, weight: .medium, relativeTo: .title2))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(AppColors.softText(0.45))
            }

            if let morningStory {
                Text(morningStory)
                    .font(.app(17, relativeTo: .callout))
                    .foregroundStyle(AppColors.smallText(0.56))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
    }

    private var eveningBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("LA SERA")
                .font(.app(11, weight: .medium))
                .tracking(1.05)
                .foregroundStyle(AppColors.smallText(0.36))

            if day.moodFromEvening, let mood = day.mood {
                HStack(spacing: 12) {
                    Circle()
                        .fill(MoodPalette.color(for: mood, dark: dark))
                        .frame(width: 26, height: 26)
                        .blur(radius: 3)
                        .opacity(dark ? 0.7 : 0.9)

                    Text(mood.eveningTitle)
                        .font(.app(24, weight: .medium, relativeTo: .title2))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(AppColors.ink)
                }

                if let eveningText {
                    Text(eveningText)
                        .font(.app(19, relativeTo: .body))
                        .foregroundStyle(AppColors.secondaryText(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Niente, quella sera.")
                    .font(.app(19, relativeTo: .body))
                    .foregroundStyle(AppColors.softText(0.4))
            }
        }
    }

    /// «Oggi», «Ieri», altrimenti la data per esteso.
    private var title: String {
        let calendar = Calendar.current
        let today = AppClock.shared.today
        if calendar.isDate(day.date, inSameDayAs: today) { return "Oggi" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
           calendar.isDate(day.date, inSameDayAs: yesterday) { return "Ieri" }
        return day.date.formatted(
            .dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "it_IT"))
        )
    }

    private func load() {
        let userID = user.id
        let start = Calendar.current.startOfDay(for: day.date)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return }

        goal = try? modelContext.fetch(FetchDescriptor<DailyGoal>(
            predicate: #Predicate { $0.userID == userID && $0.date >= start && $0.date < end }
        )).first

        // Il giorno dell'app va dalle 4 alle 4: la sera scritta all'una è di questo giorno.
        let from = AppClock.start(of: day.date)
        let to = AppClock.end(of: day.date)
        let entries = (try? modelContext.fetch(FetchDescriptor<MoodEntry>(
            predicate: #Predicate { $0.userID == userID && $0.timestamp >= from && $0.timestamp < to }
        ))) ?? []
        morningStory = entries.first { $0.type == .morningStory }?.freeText
        eveningText = entries.first { $0.type == .eveningReflection }?.freeText
        moments = entries
            .filter { $0.type == .moment }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap { entry in
                entry.color.map { Moment(id: entry.id, time: entry.timestamp, mood: $0, text: entry.freeText) }
            }
    }
}
