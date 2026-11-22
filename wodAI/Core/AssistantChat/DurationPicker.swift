//
//  DurationPicker.swift
//  wodAI
//

import SwiftUI
import UIKit

/// How much time the athlete has (Write Workout for Today): a slider in the
/// server's range and steps, read out in words. The button sends the time as
/// the athlete's reply ("I have 1 hour 15 minutes.").
struct DurationPicker: View {
    let range: ChatDurationRange
    let enabled: Bool
    let onDone: (Int) -> Void

    @State private var minutes: Double

    init(range: ChatDurationRange, enabled: Bool, onDone: @escaping (Int) -> Void) {
        self.range = range
        self.enabled = enabled
        self.onDone = onDone
        _minutes = State(initialValue: Double(range.defaultMinutes))
    }

    private var picked: Int { range.snapped(minutes) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ChatTranscript.durationText(minutes: picked))
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundColor(Color("PrimaryText"))
                .contentTransition(.numericText())
                .animation(.snappy, value: picked)
                .frame(maxWidth: .infinity)
            Slider(
                value: $minutes,
                in: Double(range.minMinutes)...Double(range.maxMinutes),
                step: Double(range.stepMinutes)
            ) {
                Text("Time available")
            } minimumValueLabel: {
                Text(Self.endLabel(range.minMinutes)).font(.caption).foregroundColor(Color("SecondaryText"))
            } maximumValueLabel: {
                Text(Self.endLabel(range.maxMinutes)).font(.caption).foregroundColor(Color("SecondaryText"))
            }
            .tint(Color.brandPrimary)
            .accessibilityValue(ChatTranscript.durationText(minutes: picked))
            .onChange(of: picked) { _, _ in UISelectionFeedbackGenerator().selectionChanged() }
            Button {
                onDone(picked)
            } label: {
                Text("Use \(ChatTranscript.durationText(minutes: picked))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.brandPrimary))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color("Surface")))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color("Border"), lineWidth: 1))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.6)
    }

    /// "20 min" / "2 hr" at the slider's ends.
    static func endLabel(_ minutes: Int) -> String {
        minutes % 60 == 0 ? "\(minutes / 60) hr" : "\(minutes) min"
    }
}
