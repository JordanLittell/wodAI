//
//  DayPicker.swift
//  wodAI
//

import SwiftUI

/// The days the coach can program, to pick any of (Program My Week). Done
/// sends them as the athlete's reply.
struct DayPicker: View {
    let dates: [String]
    let enabled: Bool
    let onDone: ([String]) -> Void

    @State private var picked: Set<String> = []

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(dates, id: \.self) { date in
                    let isPicked = picked.contains(date)
                    Button {
                        if isPicked { picked.remove(date) } else { picked.insert(date) }
                    } label: {
                        VStack(spacing: 2) {
                            Text(ChatTranscript.weekdayLabel(date))
                                .font(.caption.weight(.semibold))
                            Text(ChatTranscript.dayOfMonth(date))
                                .font(.body.weight(.semibold).monospacedDigit())
                        }
                        .foregroundColor(isPicked ? .white : Color("PrimaryText"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(isPicked ? Color.brandPrimary : Color("Surface"))
                        )
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color("Border"), lineWidth: isPicked ? 0 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ChatTranscript.dayLabel(date))
                    .accessibilityAddTraits(isPicked ? .isSelected : [])
                }
            }
            Button {
                onDone(dates.filter(picked.contains))
            } label: {
                Text(picked.isEmpty ? "Pick days to plan" : "Plan \(picked.count) day\(picked.count == 1 ? "" : "s")")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(picked.isEmpty ? Color("SecondaryText") : .white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(picked.isEmpty ? Color("Surface") : Color.brandPrimary))
                    .overlay(Capsule().stroke(Color("Border"), lineWidth: picked.isEmpty ? 1 : 0))
            }
            .buttonStyle(.plain)
            .disabled(picked.isEmpty)
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.6)
    }
}
