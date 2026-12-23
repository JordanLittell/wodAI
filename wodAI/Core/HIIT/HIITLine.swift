//
//  HIITLine.swift
//  wodAI
//
//  One movement line of a metcon as prescribed for the athlete ("12 Cal Row",
//  "9 Thrusters · 95 lb"), from the server's HIITPrescription. MetconView
//  lists these instead of the whiteboard text when a piece has them; a swap
//  replaces a line's movement and an adjustment its numbers. A 21-15-9 is
//  stored round by round, so every line carries its own count. A SwapOption is the server's suggestion
//  for a line: the line as it reads after that swap (converted for the new
//  movement, e.g. "21 Cal Air Bike" → "300m Run").
//

import Foundation
import WodAiAPI

struct HIITLine: Identifiable, Hashable {
    /// The prescription's line number in the workout's text. Not unique: a ladder
    /// written out round by round, or several movements on one line, share one.
    let line: Int
    /// The part this line belongs to on a compound piece; nil otherwise.
    let partId: Int?
    let exerciseId: Int
    let name: String
    /// Comma-separated movement patterns ("squat,push").
    let patterns: String
    let amount: Double?
    /// The server's AmountUnit: reps, cal, m, km, mi, ft, s, min.
    let amountUnit: String
    let max: Bool
    let load: Double?
    /// The server's LoadUnit: lb, kg, pood, in (a box height).
    let loadUnit: String?
    /// What load the movement can carry (the server's LoadKind: weight, height); empty when none.
    var loads: [String] = []
    /// The prescription's row id on the server; nil for lines made on the device.
    var prescriptionId: Int? = nil

    /// Whether the line can be given a load: the movement takes one, or one is already written.
    var takesLoad: Bool { load != nil || !loads.isEmpty }

    /// The row's identity in lists: the prescription id, since line numbers repeat.
    var id: String { prescriptionId.map { "p\($0)" } ?? "\(partId ?? 0)-\(line)" }

    /// The order lines read in: by line, then as the server stored them.
    static func readingOrder(_ a: HIITLine, _ b: HIITLine) -> Bool {
        a.line != b.line ? a.line < b.line : (a.prescriptionId ?? 0) < (b.prescriptionId ?? 0)
    }

    /// "12 Cal", "400m", "Max Reps"; nil when there's no number to show.
    var amountText: String? {
        if max {
            switch amountUnit {
            case "cal": return "Max Cal"
            case "reps": return "Max Reps"
            case "s", "min": return "Max" // a max hold ("Max Plank")
            default: return "Max \(amountUnit)"
            }
        }
        guard let amount else { return nil }
        let n = Self.trim(amount)
        switch amountUnit {
        case "reps": return n
        case "cal": return "\(n) Cal"
        case "m": return "\(n)m"
        case "s": return "\(n)s"
        default: return "\(n) \(amountUnit)"
        }
    }

    /// "95 lb", "24 in" in the line's own unit, as the server stores it; nil when
    /// unloaded. What the athlete sees is `loadText(in:)`.
    var loadText: String? {
        guard let load, let loadUnit else { return nil }
        return "\(Self.trim(load)) \(loadUnit)"
    }

    /// "43 kg" for a 95 lb line when the athlete uses kg; nil when unloaded.
    func loadText(in preferred: WeightUnit) -> String? {
        shownLoad(in: preferred)?.text
    }

    static func trim(_ n: Double) -> String {
        n.rounded() == n ? String(Int(n)) : String(format: "%g", (n * 100).rounded() / 100)
    }
}

extension HIITLine {
    init(fragment f: HiitLineFields) {
        self.init(
            line: f.line,
            partId: f.partId,
            exerciseId: f.exercise.id,
            name: f.exercise.name,
            patterns: f.exercise.patterns,
            amount: f.amount,
            amountUnit: f.amountUnit.rawValue,
            max: f.max,
            load: f.load,
            loadUnit: f.loadUnit?.rawValue,
            loads: f.exercise.loads.map(\.rawValue),
            prescriptionId: f.id
        )
    }
}

/// A movement a line can be swapped for, from `hiitSwapOptions`: `preview` is
/// the line as the server will save it, so a pick can show it right away.
struct SwapOption: Identifiable, Hashable {
    let preview: HIITLine

    var id: Int { preview.exerciseId }

    /// "Row · 21 Cal", "Front Squat · 9 reps · 43 kg", "Run · 300m"; just the name when
    /// there's nothing to show. The load is in the athlete's unit.
    func label(in preferred: WeightUnit) -> String {
        // A bare count reads as reps in a row ("9 Thrusters"), not after a name.
        let amount = preview.amountText.map { preview.amountUnit == "reps" && !preview.max ? "\($0) reps" : $0 }
        let details = [amount, preview.loadText(in: preferred)].compactMap { $0 }
        return ([preview.name] + details).joined(separator: " · ")
    }
}

extension SwapOption {
    init(option o: HiitSwapOptionsQuery.Data.HiitSwapOption.Option, for line: HIITLine) {
        self.init(preview: HIITLine(
            line: line.line,
            partId: line.partId,
            exerciseId: o.exercise.id,
            name: o.exercise.name,
            patterns: o.exercise.patterns,
            amount: o.amount,
            amountUnit: o.amountUnit.rawValue,
            max: o.max,
            load: o.load,
            loadUnit: o.loadUnit?.rawValue,
            prescriptionId: line.prescriptionId
        ))
    }
}

extension HIITLine {
    /// The line with new numbers, as the server will save it: units as written,
    /// a load added where none was takes lb (a weight) or in (a box height).
    func adjusted(amount: Double? = nil, load: Double? = nil, clearLoad: Bool = false) -> HIITLine {
        let newLoad: Double? = clearLoad ? nil : (load ?? self.load)
        let newUnit: String? = clearLoad ? nil : load == nil ? loadUnit : (loadUnit ?? (loads.contains("weight") ? "lb" : "in"))
        return HIITLine(
            line: line, partId: partId, exerciseId: exerciseId, name: name, patterns: patterns,
            amount: amount ?? self.amount, amountUnit: amountUnit, max: max,
            load: newLoad, loadUnit: newUnit, loads: loads, prescriptionId: prescriptionId
        )
    }

    /// The step a stepper moves this line's amount or load by.
    func step(for field: HIITLineField) -> Double {
        switch field {
        case .amount:
            switch amountUnit {
            case "m": return 10
            case "ft": return 5
            case "km", "mi": return 0.1
            case "s": return 5
            default: return 1 // reps, cal, min
            }
        case .load:
            switch loadUnit ?? (loads.contains("weight") ? "lb" : "in") {
            case "kg": return 2.5
            case "in": return 2
            case "pood": return 0.5
            default: return 5 // lb
            }
        }
    }
}

// MARK: - Loads in the athlete's unit
//
// The server keeps every load in the unit it was written in (lb, kg, pood, or
// in for a box). The athlete sees weights in their own unit (WeightUnit,
// asked in onboarding and on the profile): a weight in another unit is
// converted and rounded down to a whole number ("95 lb" reads "43 kg", "24 kg"
// reads "52 lb", "1.5 pood" reads "24 kg"). A weight already in their unit is
// shown as written ("32.5 kg"), and a box height is never converted.
//
// Adjusting a converted load is done in the athlete's unit, in whole numbers,
// and sent back in the line's unit (`storedLoad(fromShown:in:)`), rounded so
// it reads back as the number typed.

/// A line's load as the athlete sees it.
struct ShownLoad: Equatable {
    let value: Double
    /// lb, kg, pood or in.
    let unit: String
    /// Whether it was converted from the line's own unit (and so rounded down).
    let isConverted: Bool

    var text: String { "\(HIITLine.trim(value)) \(unit)" }
}

extension HIITLine {
    /// Kilograms in one of the server's weight LoadUnits; nil for a box height.
    static func kilograms(perLoadUnit unit: String) -> Double? {
        switch unit {
        case "lb": return WeightUnit.lb.kilograms
        case "kg": return 1
        case "pood": return 16 // as kettlebells are sold: 1 pood = 16 kg
        default: return nil
        }
    }

    /// The unit the server keeps this line's load in, or would give a new one:
    /// lb for a weight, in for a box.
    var storedLoadUnit: String { loadUnit ?? (loads.contains("weight") ? "lb" : "in") }

    /// Whether a load on this line is shown in another unit than it's kept in.
    func convertsLoad(to preferred: WeightUnit) -> Bool {
        storedLoadUnit != preferred.rawValue && Self.kilograms(perLoadUnit: storedLoadUnit) != nil
    }

    /// The unit a load on this line is shown and typed in.
    func shownLoadUnit(_ preferred: WeightUnit) -> String {
        convertsLoad(to: preferred) ? preferred.rawValue : storedLoadUnit
    }

    /// The load as the athlete sees it; nil when unloaded.
    func shownLoad(in preferred: WeightUnit) -> ShownLoad? {
        guard let load, let loadUnit else { return nil }
        guard loadUnit != preferred.rawValue, let perUnit = Self.kilograms(perLoadUnit: loadUnit) else {
            return ShownLoad(value: load, unit: loadUnit, isConverted: false)
        }
        let value = Self.roundDown(load * perUnit / preferred.kilograms)
        return ShownLoad(value: value, unit: preferred.rawValue, isConverted: true)
    }

    /// A load typed in the athlete's unit (`shownLoadUnit`), in the line's own
    /// unit for the server. The server keeps two decimal places, so this rounds
    /// up to the next hundredth: 45 kg on a pood line is 2.82 pood (45.12 kg),
    /// which reads back as 45, where 2.81 (44.96 kg) would read 44.
    func storedLoad(fromShown value: Double, in preferred: WeightUnit) -> Double {
        guard convertsLoad(to: preferred), let perUnit = Self.kilograms(perLoadUnit: storedLoadUnit) else { return value }
        let exact = value * preferred.kilograms / perUnit
        return (exact * 100 - 1e-6).rounded(.up) / 100
    }

    /// A converted weight, rounded down to a whole number (43.09 → 43). The
    /// tiny allowance keeps float error from turning 45.0 into 44.99… → 44.
    /// Under 1 it keeps a tenth, so a load never reads 0.
    static func roundDown(_ value: Double) -> Double {
        let whole = (value + 1e-6).rounded(.down)
        return whole >= 1 ? whole : ((value + 1e-6) * 10).rounded(.down) / 10
    }

    /// The step a load stepper moves by, in the shown unit. A converted load is
    /// typed in whole numbers, so kg steps by 2 there rather than 2.5.
    func loadStep(in preferred: WeightUnit) -> Double {
        switch shownLoadUnit(preferred) {
        case "kg": return convertsLoad(to: preferred) ? 2 : 2.5
        case "in": return 2
        case "pood": return 0.5
        default: return 5 // lb
        }
    }
}

/// One block of a compound piece ("AMRAP 5", then rest), for grouping lines.
struct HIITPartHeader: Identifiable, Hashable {
    let id: Int
    let order: Int
    let format: String?
    let restAfterSeconds: Int?
}
