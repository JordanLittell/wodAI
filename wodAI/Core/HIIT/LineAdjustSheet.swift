//
//  LineAdjustSheet.swift
//  wodAI
//
//  What a tap on a line's count or load opens: one number in the line's own
//  unit, typed or stepped (+/-), saved with adjustHiitLine. Units never change
//  here (a swap converts them); a load added where none was written takes lb
//  for a weight or in for a box, as the server saves it. A load can be removed.
//  A weight is typed in the athlete's unit (lb/kg): when the line is written
//  in another, it's typed in whole numbers and sent back converted
//  (HIITLine.storedLoad(fromShown:in:)), so onSave always gets the line's unit.
//

import SwiftUI

/// The line and which of its numbers is being adjusted; drives the sheet.
struct LineAdjustTarget: Identifiable {
    let line: HIITLine
    let field: HIITLineField

    var id: String { "\(line.id)-\(field)" }
}

struct LineAdjustSheet: View {
    let line: HIITLine
    let field: HIITLineField
    /// The athlete's weight unit, that a load is shown and typed in.
    let preferred: WeightUnit
    /// Called with the new value in the line's own unit, or nil to remove the load.
    let onSave: (Double?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var value: Double
    @FocusState private var focused: Bool

    init(line: HIITLine, field: HIITLineField, preferred: WeightUnit = .preferred, onSave: @escaping (Double?) -> Void) {
        self.line = line
        self.field = field
        self.preferred = preferred
        self.onSave = onSave
        let current = field == .amount ? line.amount : line.shownLoad(in: preferred)?.value
        self._value = State(initialValue: current ?? Self.startingLoad(for: line, in: preferred))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                HStack(spacing: 16) {
                    stepButton("minus", by: -step)
                        .disabled(value - step <= 0)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        TextField("0", value: $value, format: .number)
                            .keyboardType(wholeNumbers ? .numberPad : .decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                            .foregroundColor(Color("PrimaryText"))
                            .focused($focused)
                            .fixedSize()
                        Text(unitLabel)
                            .font(.title3)
                            .foregroundColor(Color("SecondaryText"))
                    }
                    .frame(maxWidth: .infinity)
                    stepButton("plus", by: step)
                }
                .padding(.horizontal)

                if field == .load, line.load != nil {
                    Button("Remove load", role: .destructive) {
                        onSave(nil)
                        dismiss()
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 12)
            .navigationTitle(line.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(field == .load ? line.storedLoad(fromShown: saved, in: preferred) : saved)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private func stepButton(_ symbol: String, by delta: Double) -> some View {
        Button {
            focused = false
            value = max(step, ((value + delta) / step).rounded() * step)
        } label: {
            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
                .frame(width: 52, height: 52)
                .background(Color("Surface"))
                .clipShape(Circle())
        }
        .foregroundColor(Color("BrandPrimary"))
        .accessibilityLabel(delta < 0 ? "Less" : "More")
    }

    private var step: Double { field == .load ? line.loadStep(in: preferred) : line.step(for: field) }

    /// Reps and calories are whole; the server rounds them too. A converted
    /// load is whole too, since that's how it reads back (rounded down).
    private var wholeNumbers: Bool {
        switch field {
        case .amount: return ["reps", "cal"].contains(line.amountUnit)
        case .load: return line.convertsLoad(to: preferred)
        }
    }

    private var saved: Double { wholeNumbers ? value.rounded() : (value * 100).rounded() / 100 }

    private var canSave: Bool {
        guard value.isFinite, saved > 0 else { return false }
        let current = field == .amount ? line.amount : line.shownLoad(in: preferred)?.value
        return saved != current
    }

    private var unitLabel: String {
        switch field {
        case .amount:
            switch line.amountUnit {
            case "reps": return "reps"
            case "cal": return "Cal"
            default: return line.amountUnit
            }
        case .load:
            return line.shownLoadUnit(preferred)
        }
    }

    /// Where a load starts when none is written: a light barbell (45 lb, 20 kg), or a 20 in box.
    private static func startingLoad(for line: HIITLine, in preferred: WeightUnit) -> Double {
        guard line.loads.contains("weight") else { return 20 }
        return preferred == .kg ? 20 : 45
    }
}

#Preview("Amount") {
    LineAdjustSheet(
        line: HIITLine(line: 1, partId: nil, exerciseId: 1, name: "Thruster", patterns: "", amount: 21,
                       amountUnit: "reps", max: false, load: 95, loadUnit: "lb", loads: ["weight"]),
        field: .amount
    ) { _ in }
}

#Preview("Add a load") {
    LineAdjustSheet(
        line: HIITLine(line: 1, partId: nil, exerciseId: 1, name: "Box Jump", patterns: "", amount: 10,
                       amountUnit: "reps", max: false, load: nil, loadUnit: nil, loads: ["height"]),
        field: .load
    ) { _ in }
}
