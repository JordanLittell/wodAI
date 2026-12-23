//
//  HIITPrescriptionCard.swift
//  wodAI
//
//  The WOD card drawn from the piece's movement lines instead of its
//  whiteboard text: format header, then one row per line (amount, movement,
//  load). A compound piece lists each part under its own header with the rest
//  between. A header of several rows (a timed interval's "For 5 rounds," then
//  "In 5 minutes complete:") shows the first as the title and the rest as rows
//  over the lines; a footer ("Rest for 1 minute", "Rest for remaining time")
//  follows the lines like one more, so the piece reads top to bottom. When `swapping` is set, tapping a movement's name opens a searchable
//  list of what it can be swapped for (MovementSwapSheet), and tapping its count
//  or load opens LineAdjustSheet; a movement that takes a load but has none
//  written offers "+ Load". Without swapping, `onMovementTap` (the metcon
//  feed) makes each name open the movement page instead. Loads read in the
//  athlete's weight unit (lb/kg), converted and rounded down when the line is
//  written in another.
//

import SwiftUI

struct HIITPrescriptionCard<Accessory: View>: View {
    let format: String?
    let lines: [HIITLine]
    let parts: [HIITPartHeader]
    /// The row after the lines (the server's `formatFooter`).
    var footer: String? = nil
    var borderColor: Color = Color("Border")
    var borderWidth: CGFloat = 1
    /// Makes each movement name a swap menu; nil shows plain names.
    var swapping: HIITLineSwapping? = nil
    /// Makes each movement name open its movement page; ignored when `swapping` is set.
    var onMovementTap: ((HIITLine) -> Void)? = nil
    @ViewBuilder var accessory: () -> Accessory

    /// Loads are shown in the athlete's unit (HIITLine.shownLoad).
    @AppStorage(WeightUnit.storageKey) private var weightUnit: WeightUnit = .lb

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            let header = HIITPrescriptionHeader.rows(format)
            HStack(alignment: .top) {
                if let title = header.first {
                    Text(title)
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundColor(Color("PrimaryText"))
                }
                Spacer()
                accessory()
            }

            if parts.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(header.dropFirst().enumerated()), id: \.offset) { _, row in
                        instruction(row)
                    }
                    rows(lines)
                    if let footer {
                        instruction(footer)
                    }
                }
            } else {
                ForEach(Array(parts.sorted { $0.order < $1.order }.enumerated()), id: \.element.id) { index, part in
                    VStack(alignment: .leading, spacing: 8) {
                        if let header = part.format {
                            Text(header)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(Color("PrimaryText"))
                        }
                        rows(lines.filter { $0.partId == part.id })
                        if index < parts.count - 1, let rest = part.restAfterSeconds, rest > 0 {
                            Text("Rest \(rest / 60):\(String(format: "%02d", rest % 60))")
                                .font(.footnote)
                                .foregroundColor(Color("SecondaryText"))
                        }
                    }
                }
            }
        }
        .padding()
        .background(Color("Surface"))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(borderColor, lineWidth: borderWidth)
        )
    }

    /// A header or footer row, written like a movement line.
    private func instruction(_ text: String) -> some View {
        Text(text)
            .font(.body.weight(.semibold))
            .foregroundColor(Color("PrimaryText"))
    }

    private func rows(_ lines: [HIITLine]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(lines.sorted(by: HIITLine.readingOrder)) { line in
                row(line)
            }
        }
    }

    private func row(_ line: HIITLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            amount(line)
            name(line)
                .frame(maxWidth: .infinity, alignment: .leading)
            load(line)
        }
    }

    /// The count; tappable to adjust, except on a max line (no count to change).
    @ViewBuilder
    private func amount(_ line: HIITLine) -> some View {
        if let text = line.amountText {
            let label = Text(text)
                .font(.system(.body, design: .monospaced).weight(.semibold))
                .foregroundColor(Color("PrimaryText"))
            if let swapping, !line.max {
                Button { swapping.adjust(line, .amount) } label: { label.underline(pattern: .dot, color: Color("BrandPrimary")) }
                    .accessibilityLabel(text)
                    .accessibilityHint("Change the amount")
            } else {
                label
            }
        }
    }

    /// The load, tappable to adjust; "+ Load" when the movement takes one and none is written.
    @ViewBuilder
    private func load(_ line: HIITLine) -> some View {
        if let text = line.loadText(in: weightUnit) {
            let label = Text(text)
                .font(.subheadline)
                .foregroundColor(Color("SecondaryText"))
            if let swapping {
                Button { swapping.adjust(line, .load) } label: { label.underline(pattern: .dot, color: Color("BrandPrimary")) }
                    .accessibilityLabel(text)
                    .accessibilityHint("Change the load")
            } else {
                label
            }
        } else if let swapping, line.takesLoad {
            Button { swapping.adjust(line, .load) } label: {
                Text("+ Load")
                    .font(.subheadline)
                    .foregroundColor(Color("BrandPrimary"))
            }
            .accessibilityHint("Add a load")
        }
    }

    @ViewBuilder
    private func name(_ line: HIITLine) -> some View {
        if let swapping {
            Button {
                swapping.open(line)
            } label: {
                HStack(spacing: 4) {
                    Text(line.name)
                        .font(.body)
                        .foregroundColor(Color("PrimaryText"))
                        .multilineTextAlignment(.leading)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(Color("BrandPrimary"))
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel(line.name)
            .accessibilityHint("Swap this movement")
        } else if let onMovementTap {
            Button {
                onMovementTap(line)
            } label: {
                HStack(spacing: 4) {
                    Text(line.name)
                        .font(.body)
                        .foregroundColor(Color("PrimaryText"))
                        .multilineTextAlignment(.leading)
                    Image(systemName: "info.circle")
                        .font(.caption)
                        .foregroundColor(Color("BrandPrimary"))
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel(line.name)
            .accessibilityHint("Show how to do this movement")
        } else {
            Text(line.name)
                .font(.body)
                .foregroundColor(Color("PrimaryText"))
        }
    }
}

enum HIITPrescriptionHeader {
    /// The header's rows: the server splits a timed interval's into two with a
    /// newline ("For 5 rounds,\nIn 5 minutes complete:"); others are one row.
    static func rows(_ format: String?) -> [String] {
        (format ?? "").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

/// What a card needs to make its lines editable: swap the movement, adjust the numbers.
struct HIITLineSwapping {
    /// Opens the searchable swap list for this line (MovementSwapSheet).
    let open: (HIITLine) -> Void
    /// Opens the adjustment sheet for this line's amount or load (LineAdjustSheet).
    let adjust: (HIITLine, HIITLineField) -> Void
}

/// Which number on a line is being adjusted.
enum HIITLineField: Hashable {
    case amount
    case load
}
