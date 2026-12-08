//
//  WeightUnitDisplayTests.swift
//  wodAITests
//
//  Metcon loads in the athlete's weight unit: a weight written in another
//  unit is converted and rounded down to a whole number, a box height never
//  converts, and a load adjusted in the athlete's unit goes back to the
//  server in the line's unit and reads back as the number typed.
//

import Foundation
import Testing
@testable import wodAI

struct WeightUnitDisplayTests {
    private func line(load: Double?, unit: String?, loads: [String] = ["weight"]) -> HIITLine {
        HIITLine(line: 1, partId: nil, exerciseId: 1, name: "Thruster", patterns: "", amount: 9,
                 amountUnit: "reps", max: false, load: load, loadUnit: unit, loads: loads)
    }

    /// What the server does with a load: keeps two decimal places.
    private func twoPlaces(_ n: Double) -> Double { (n * 100).rounded() / 100 }

    @Test func aLoadInTheAthletesUnitIsShownAsWritten() {
        #expect(line(load: 95, unit: "lb").loadText(in: .lb) == "95 lb")
        #expect(line(load: 32.5, unit: "kg").loadText(in: .kg) == "32.5 kg")
        #expect(line(load: 95, unit: "lb").shownLoad(in: .lb)?.isConverted == false)
    }

    @Test func aConvertedLoadIsRoundedDown() {
        #expect(line(load: 95, unit: "lb").loadText(in: .kg) == "43 kg")   // 43.09
        #expect(line(load: 135, unit: "lb").loadText(in: .kg) == "61 kg")  // 61.23
        #expect(line(load: 225, unit: "lb").loadText(in: .kg) == "102 kg") // 102.06
        #expect(line(load: 24, unit: "kg").loadText(in: .lb) == "52 lb")   // 52.91
        #expect(line(load: 32.5, unit: "kg").loadText(in: .lb) == "71 lb") // 71.65
        #expect(line(load: 95, unit: "lb").shownLoad(in: .kg)?.isConverted == true)
    }

    @Test func poodConvertsToEitherUnit() {
        #expect(line(load: 1.5, unit: "pood").loadText(in: .kg) == "24 kg")
        #expect(line(load: 1, unit: "pood").loadText(in: .lb) == "35 lb") // 35.27
    }

    @Test func aBoxHeightIsNeverConverted() {
        let box = line(load: 24, unit: "in", loads: ["height"])
        #expect(box.loadText(in: .kg) == "24 in")
        #expect(!box.convertsLoad(to: .kg))
        #expect(box.storedLoad(fromShown: 30, in: .kg) == 30)
    }

    @Test func aTinyLoadNeverReadsZero() {
        #expect(line(load: 1, unit: "lb").loadText(in: .kg) == "0.4 kg")
    }

    @Test func swapLabelsUseTheAthletesUnit() {
        let option = SwapOption(preview: line(load: 95, unit: "lb"))
        #expect(option.label(in: .kg) == "Thruster · 9 reps · 43 kg")
    }

    @Test func anAddedLoadIsTypedInTheAthletesUnit() {
        let bare = line(load: nil, unit: nil)
        #expect(bare.shownLoadUnit(.kg) == "kg")
        let stored = bare.storedLoad(fromShown: 20, in: .kg)
        let saved = bare.adjusted(load: twoPlaces(stored))
        #expect(saved.loadUnit == "lb")
        #expect(saved.loadText(in: .kg) == "20 kg")
    }

    @Test func everyWholeNumberTypedReadsBackTheSame() {
        for (unit, preferred) in [("lb", WeightUnit.kg), ("kg", .lb), ("pood", .kg), ("pood", .lb)] {
            let written = line(load: 10, unit: unit)
            for typed in 1...400 {
                let stored = twoPlaces(written.storedLoad(fromShown: Double(typed), in: preferred))
                let shown = written.adjusted(load: stored).shownLoad(in: preferred)?.value
                #expect(shown == Double(typed), "\(typed) \(preferred) on a \(unit) line read back as \(shown ?? -1)")
            }
        }
    }

    @Test func convertedLoadsStepInWholeNumbers() {
        #expect(line(load: 95, unit: "lb").loadStep(in: .kg) == 2)
        #expect(line(load: 32.5, unit: "kg").loadStep(in: .kg) == 2.5)
        #expect(line(load: 43, unit: "kg").loadStep(in: .lb) == 5)
        #expect(line(load: 24, unit: "in", loads: ["height"]).loadStep(in: .kg) == 2)
    }

    @Test func theRegionPicksTheDefault() {
        #expect([WeightUnit.lb, .kg].contains(WeightUnit.localeDefault))
        #expect(WeightUnit.kg.kilograms == 1)
        #expect(abs(WeightUnit.lb.kilograms * WeightUnit.poundsPerKilogram - 1) < 1e-9)
    }
}
