import SwiftUI

/// Sette cerchi in fila, come la riga dei giorni del calendario: si sceglie con un tocco, senza
/// scorrere (issue #10). Sotto compare il nome per esteso, così i due «M» non si confondono.
/// Lo usano l'onboarding (2d) e le impostazioni.
struct WeekdayPicker: View {
    @Binding var selection: Weekday?
    /// La riga sotto il nome, quando un giorno è scelto.
    var note: String = "Quel giorno non conta come saltato."

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 30) {
            HStack(spacing: 0) {
                ForEach(Weekday.allCases, id: \.self) { day in
                    dayButton(day)
                        .frame(maxWidth: .infinity)
                }
            }

            VStack(spacing: 6) {
                Text(selection?.title ?? "Tocca un giorno")
                    .font(.app(28, weight: .medium, relativeTo: .title2))
                    .fixedSize(horizontal: false, vertical: true)
                    .tracking(-0.8)
                    .foregroundStyle(AppColors.ink.opacity(selection == nil ? 0.3 : 1))
                    .contentTransition(.opacity)
                Text(note)
                    .font(.app(15, relativeTo: .subheadline))
                    .foregroundStyle(AppColors.smallText(0.5))
                    .multilineTextAlignment(.center)
                    .opacity(selection == nil ? 0 : 1)
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.25), value: selection)
        }
    }

    private func dayButton(_ day: Weekday) -> some View {
        let selected = selection == day
        return Button {
            Haptics.soft()
            withAnimation(.easeInOut(duration: 0.25)) { selection = day }
        } label: {
            Text(day.initial)
                .font(.app(17, weight: .medium))
                .foregroundStyle(selected ? AppColors.primaryButtonText : AppColors.ink.opacity(0.75))
                .frame(width: 44, height: 44)
                .background(
                    Circle().fill(selected
                                  ? AppColors.primaryButtonBackground
                                  : AppColors.surface(0.62))
                )
                .overlay(
                    Circle().strokeBorder(AppColors.ink.opacity(selected ? 0 : 0.12), lineWidth: 1)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension Weekday {
    /// Dalla convenzione di `Calendar` (domenica = 1 … sabato = 7), quella di `User.pauseWeekday`.
    init?(calendarWeekday: Int) {
        guard let day = Weekday.allCases.first(where: { $0.calendarWeekday == calendarWeekday }) else { return nil }
        self = day
    }
}
