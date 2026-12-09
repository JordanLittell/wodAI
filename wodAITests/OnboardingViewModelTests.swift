//
//  OnboardingViewModelTests.swift
//  wodAITests
//
//  Navigation never waits on the network, taps from a screen that's already
//  gone are ignored, and Finish waits for (and retries) every save.
//

import Foundation
import Testing
import WodAiAPI
@testable import wodAI

/// Records calls; each can be slowed down or made to fail.
private actor FakeOnboardingAPI: OnboardingAPI {
    var calls: [String] = []
    /// The rest days each profile save sent (raw values), when it sent any.
    var restDaysSent: [[String]] = []
    /// Whether any profile save sent a days-per-week.
    var sentDaysPerWeek = false
    /// The fitness level each profile save sent (raw values), when it sent one.
    var levelsSent: [String] = []
    /// The weight unit each profile save sent (raw values), when it sent one.
    var unitsSent: [String] = []
    /// The sex each profile save sent (raw values), when it sent one.
    var gendersSent: [String] = []
    var gymIdsSeen: [Int?] = []
    var profileDelay: Duration = .zero
    var gymDelays: [Duration] = []
    var skillFailuresLeft = 0
    var provisioned = false
    /// Answers to planStatus in turn; the last one repeats.
    var planStatuses: [PlanStatus?] = [PlanStatus(state: .done)]
    var loadedContent = false

    func setProvisioned(_ value: Bool) { provisioned = value }
    func setPlanStatuses(_ statuses: [PlanStatus?]) { planStatuses = statuses }

    func setProfileDelay(_ d: Duration) { profileDelay = d }
    func setGymDelays(_ d: [Duration]) { gymDelays = d }
    func setSkillFailures(_ n: Int) { skillFailuresLeft = n }

    func loadContent() async throws -> OnboardingContent {
        loadedContent = true
        let rungs = [OnboardingRung(key: "hard", question: "Hard?"), OnboardingRung(key: "easy", question: "Easy?")]
        return OnboardingContent(
            ladders: [OnboardingLadder(id: "pulling", domain: "Gymnastics", name: "Pull-ups", rungs: rungs)],
            gymPresets: [OnboardingGymPreset(id: "home_gym", name: "Home", equipment: [OnboardingEquipment(id: 1, name: "Barbell")])],
            lifts: [OnboardingLift(id: 12, name: "Back Squat")]
        )
    }

    func updateProfile(_ input: UpdateUserInput) async throws {
        try await Task.sleep(for: profileDelay)
        calls.append("profile")
        if case let .some(days) = input.restDays { restDaysSent.append(days.map(\.rawValue)) }
        if case .some = input.activeDaysPerWeek { sentDaysPerWeek = true }
        if case let .some(level) = input.fitnessLevel { levelsSent.append(level.rawValue) }
        if case let .some(unit) = input.weightUnit { unitsSent.append(unit.rawValue) }
        if case let .some(gender) = input.gender { gendersSent.append(gender.rawValue) }
    }

    func saveGym(id: Int?, name: String, equipmentIds: [Int]) async throws -> Int {
        if !gymDelays.isEmpty { try await Task.sleep(for: gymDelays.removeFirst()) }
        gymIdsSeen.append(id)
        calls.append("gym")
        return 10
    }

    func setSkillLevel(ladder: String, level: String?) async throws {
        calls.append("skill:\(level ?? "none")")
        if skillFailuresLeft > 0 {
            skillFailuresLeft -= 1
            throw OnboardingError.server("offline")
        }
    }

    func setBenchmark(exerciseId: Int, weight: Double, reps: Int) async throws -> Int {
        calls.append("benchmark:\(exerciseId):\(Int(weight))x\(reps)")
        return 1
    }

    func deleteBenchmark(id: Int) async throws { calls.append("deleteBenchmark") }
    func complete(timezone: String) async throws { calls.append("complete:\(timezone)") }

    func planStatus() async throws -> PlanStatus? {
        planStatuses.count > 1 ? planStatuses.removeFirst() : planStatuses.first ?? nil
    }

    func startPlan(timezone: String) async throws -> PlanStatus {
        calls.append("startPlan")
        return PlanStatus(state: .running)
    }

    func isProvisioned() async throws -> Bool { provisioned }
}

/// Apple Health as onboarding sees it: a snapshot to read, and a suggestion
/// that can be slowed down.
@MainActor
private final class FakeHealth: HealthConnecting {
    var isAvailable = true
    var snapshot = HealthSnapshot()
    var connectFails = false
    var suggestion: HealthSuggestion? = HealthSuggestion(level: .intermediate, reasons: ["About 3 cardio sessions a week."])
    var uploadDelay: Duration = .zero
    private(set) var connects = 0
    private(set) var uploads = 0

    func connect() async throws -> HealthSnapshot {
        connects += 1
        if connectFails { throw HealthAPIError.server("denied") }
        return snapshot
    }

    func upload(_ snapshot: HealthSnapshot) async throws -> HealthSuggestion? {
        uploads += 1
        try await Task.sleep(for: uploadDelay)
        return suggestion
    }
}

@MainActor
struct OnboardingViewModelTests {
    private static let today = "2026-10-05"

    /// Without `health`, onboarding has no Apple Health step.
    private func ready(
        _ api: FakeOnboardingAPI,
        health: FakeHealth? = nil,
        healthBudget: Duration = .seconds(3),
        onFinished: @escaping () -> Void = {}
    ) async -> OnboardingViewModel {
        let vm = OnboardingViewModel(
            api: api,
            fullFlow: true,
            health: health,
            offersAppleHealth: health != nil,
            healthBudget: healthBudget,
            onFinished: onFinished,
            today: Self.today,
            timezone: "America/Denver",
            pollInterval: .milliseconds(5)
        )
        await vm.load()
        return vm
    }

    /// Walks a fresh athlete to the last step.
    private func walkToAboutYou(_ vm: OnboardingViewModel) {
        vm.choose(.buildStrength)
        vm.choose(.twoToFive)
        vm.saveSchedule()
        vm.choose(vm.content.gymPresets[0])
        vm.saveEquipment()
        vm.skipLadder(at: .skill(ladder: 0, rung: 0))
        vm.saveLifts()
    }

    private func waitUntil(_ condition: () async -> Bool) async throws {
        for _ in 0..<300 where !(await condition()) {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func choosingMovesOnWithoutWaitingForTheSave() async {
        let api = FakeOnboardingAPI()
        await api.setProfileDelay(.seconds(5))
        let vm = await ready(api)

        vm.choose(.buildStrength)
        #expect(vm.flow.current == .experience)
    }

    @Test func aSecondTapOnAScreenThatIsSlidingAwayIsIgnored() async {
        let vm = await ready(FakeOnboardingAPI())
        vm.choose(.buildStrength)

        // The double tap from the bug report: the second lands on the
        // experience screen after it has already moved on.
        vm.choose(.twoToFive)
        vm.choose(.fivePlus)
        #expect(vm.flow.current == .schedule)
        #expect(vm.experience == .twoToFive)

        vm.choose(.loseFat) // a stale goal tap
        #expect(vm.flow.current == .schedule)
        #expect(vm.goal == .buildStrength)
    }

    @Test func scheduleOnlyMovesOnFromContinue() async {
        let vm = await ready(FakeOnboardingAPI())
        vm.choose(.buildStrength)
        vm.choose(.twoToFive)

        vm.toggleRestDay(.wednesday)
        vm.sessionLength = 45
        #expect(vm.flow.current == .schedule)

        vm.saveSchedule()
        #expect(vm.flow.current == .gym)
    }

    @Test func scheduleSendsTheRestDaysInWeekOrder() async throws {
        let api = FakeOnboardingAPI()
        let vm = await ready(api)
        vm.choose(.buildStrength)
        vm.choose(.twoToFive)

        vm.toggleRestDay(.sunday)
        vm.toggleRestDay(.wednesday)
        vm.toggleRestDay(.friday)
        vm.toggleRestDay(.friday) // changed their mind
        vm.saveSchedule()

        try await waitUntil { await api.restDaysSent.count == 1 }
        #expect(await api.restDaysSent == [["WEDNESDAY", "SUNDAY"]])
        // How often they train follows from the rest days on the server.
        #expect(await api.sentDaysPerWeek == false)
    }

    @Test func atLeastOneDayStaysATrainingDay() async {
        let vm = await ready(FakeOnboardingAPI())
        vm.choose(.buildStrength)
        vm.choose(.twoToFive)

        for day in wodAI.RestDay.allCases { vm.toggleRestDay(day) }

        #expect(vm.restDays.count == wodAI.RestDay.allCases.count - 1)
        #expect(!vm.restDays.contains(.sunday))
    }

    @Test func anAnswerToAnEarlierQuestionIsIgnored() async {
        let vm = await ready(FakeOnboardingAPI())
        vm.choose(.buildStrength)
        vm.choose(.twoToFive)
        vm.saveSchedule()
        vm.choose(vm.content.gymPresets[0])
        vm.saveEquipment()

        let first = OnboardingStep.skill(ladder: 0, rung: 0)
        vm.answer(false, to: first)
        #expect(vm.flow.current == .skill(ladder: 0, rung: 1))
        vm.answer(true, to: first)
        #expect(vm.flow.current == .skill(ladder: 0, rung: 1))
    }

    @Test func savesRunInTheOrderTheyWereMade() async throws {
        let api = FakeOnboardingAPI()
        // The first gym save (a create) is slow; the second must still wait
        // for it and update the gym it created.
        await api.setGymDelays([.milliseconds(200), .zero])
        let vm = await ready(api)
        vm.choose(.buildStrength)
        vm.choose(.twoToFive)
        vm.saveSchedule()
        vm.choose(vm.content.gymPresets[0])
        vm.saveEquipment()
        vm.back()
        vm.toggleEquipment(1)
        vm.saveEquipment()

        try await waitUntil { await api.gymIdsSeen.count == 2 }
        #expect(await api.gymIdsSeen == [nil, 10])
    }

    @Test func finishRetriesFailedSavesThenCompletes() async throws {
        let api = FakeOnboardingAPI()
        await api.setSkillFailures(1)
        var finished = false
        let vm = await ready(api) { finished = true }
        vm.choose(.buildStrength)
        vm.choose(.twoToFive)
        vm.saveSchedule()
        vm.choose(vm.content.gymPresets[0])
        vm.saveEquipment()
        vm.answer(true, to: .skill(ladder: 0, rung: 0))
        vm.oneRepMaxes[12] = "225"
        vm.saveLifts()
        vm.finish()

        try await waitUntil { finished }
        #expect(finished)
        let calls = await api.calls
        #expect(calls.filter { $0 == "skill:hard" }.count == 2) // failed once, retried at Finish
        #expect(calls.contains("benchmark:12:225x1")) // lifts are always 1-rep maxes
        #expect(calls.last == "complete:America/Denver") // starts planning on the server
    }

    // MARK: - Planning their week

    @Test func waitsForTodaysSessionBeforeHandingOff() async throws {
        let api = FakeOnboardingAPI()
        await api.setPlanStatuses([
            PlanStatus(state: .running),
            PlanStatus(state: .running, plannedDates: ["2026-10-06"]),
            PlanStatus(state: .running, plannedDates: ["2026-10-06", Self.today]),
        ])
        var finished = false
        let vm = await ready(api) { finished = true }
        walkToAboutYou(vm)
        vm.finish()

        try await waitUntil { vm.phase == .planning }
        #expect(!finished)
        try await waitUntil { finished }
        #expect(finished)
        #expect(vm.planWait == .ready)
    }

    @Test func aFinishedRunWithoutTodayStillHandsOff() async throws {
        let api = FakeOnboardingAPI()
        await api.setPlanStatuses([PlanStatus(state: .done, plannedDates: ["2026-10-06"])])
        var finished = false
        let vm = await ready(api) { finished = true }
        walkToAboutYou(vm)
        vm.finish()

        try await waitUntil { finished }
        #expect(finished)
    }

    @Test func aFailedRunCanBeRetried() async throws {
        let api = FakeOnboardingAPI()
        await api.setPlanStatuses([PlanStatus(state: .failed, message: "No luck.")])
        var finished = false
        let vm = await ready(api) { finished = true }
        walkToAboutYou(vm)
        vm.finish()

        try await waitUntil { vm.planWait == .failed("No luck.") }
        #expect(vm.planWait == .failed("No luck."))
        #expect(!finished)

        await api.setPlanStatuses([PlanStatus(state: .running, plannedDates: [Self.today])])
        vm.retryPlan()
        try await waitUntil { finished }
        #expect(finished)
        #expect(await api.calls.contains("startPlan"))
    }

    @Test func anAthleteWhoLeftDuringPlanningResumesWaiting() async throws {
        let api = FakeOnboardingAPI()
        await api.setProvisioned(true)
        await api.setPlanStatuses([PlanStatus(state: .running), PlanStatus(state: .running, plannedDates: [Self.today])])
        var finished = false
        let vm = await ready(api) { finished = true }

        #expect(vm.phase == .planning)
        #expect(await api.loadedContent == false) // straight back to the wait, not step one
        try await waitUntil { finished }
        #expect(finished)
    }

    @Test func theWaitTurnsSlowAfterAWhile() {
        let running = PlanStatus(state: .running)
        #expect(PlanWait.from(running, today: Self.today, waited: 10) == .waiting(slow: false))
        #expect(PlanWait.from(running, today: Self.today, waited: PlanWait.slowAfter + 1) == .waiting(slow: true))
        #expect(PlanWait.from(nil, today: Self.today, waited: 10) == .waiting(slow: false))
        // Today being planned wins even if the run later failed.
        #expect(PlanWait.from(PlanStatus(state: .failed, plannedDates: [Self.today]), today: Self.today, waited: 0) == .ready)
    }

    // MARK: - Apple Health

    /// A snapshot with body stats and enough training to upload.
    private func healthWithData() -> FakeHealth {
        let health = FakeHealth()
        var snapshot = HealthSnapshot()
        snapshot.dateOfBirth = DateComponents(year: 1990, month: 1, day: 1)
        snapshot.biologicalSex = .female
        snapshot.heightInches = 66.2
        snapshot.weightPounds = 139.6
        snapshot.workouts.workoutCount = 40
        snapshot.workouts.workoutsPerWeek = 3
        health.snapshot = snapshot
        return health
    }

    @Test func appleHealthComesRightAfterTheGoal() async {
        let vm = await ready(FakeOnboardingAPI(), health: FakeHealth())
        vm.choose(.buildEngine)
        #expect(vm.flow.current == .appleHealth)
    }

    @Test func connectingFillsInAboutYouAndOffersTheSuggestedLevel() async throws {
        let health = healthWithData()
        let vm = await ready(FakeOnboardingAPI(), health: health)
        // In pounds whatever the simulator's region or an earlier test's pick.
        vm.weightUnit = .lb
        vm.choose(.buildEngine)

        vm.connectHealth()
        try await waitUntil { vm.health != .reading }

        #expect(vm.health == .found(HealthSuggestion(level: .intermediate, reasons: ["About 3 cardio sessions a week."])))
        #expect(vm.healthLevel == .intermediate)
        #expect(vm.flow.current == .appleHealth)
        #expect(vm.age == String(health.snapshot.age(on: Date()) ?? 0))
        #expect(vm.sex == .female)
        #expect(vm.heightFeet == "5")
        #expect(vm.heightInches == "6")
        #expect(vm.bodyWeight == "140")
    }

    @Test func aConfirmedLevelIsSavedAndExperienceKeepsIt() async throws {
        let api = FakeOnboardingAPI()
        let vm = await ready(api, health: healthWithData())
        vm.choose(.buildEngine)
        vm.connectHealth()
        try await waitUntil { vm.health != .reading }

        vm.healthLevel = .advanced // picked over the suggestion
        vm.confirmHealthLevel()
        #expect(vm.flow.current == .experience)
        vm.choose(.new)
        try await waitUntil { await api.calls.count == 3 }

        // Goal, the confirmed level, then experience with years only.
        #expect(await api.levelsSent == ["ADVANCED"])
    }

    @Test func withoutHealthExperienceStillSetsTheLevel() async throws {
        let api = FakeOnboardingAPI()
        let vm = await ready(api, health: FakeHealth())
        vm.choose(.buildEngine)
        vm.skipHealth()
        vm.choose(.twoToFive)
        try await waitUntil { await api.calls.count == 2 }
        #expect(await api.levelsSent == ["INTERMEDIATE"])
    }

    @Test func aSlowSuggestionDoesNotHoldUpOnboarding() async throws {
        let health = healthWithData()
        health.uploadDelay = .seconds(2)
        let vm = await ready(FakeOnboardingAPI(), health: health, healthBudget: .milliseconds(50))
        vm.weightUnit = .lb // in pounds whatever the region
        vm.choose(.buildEngine)

        vm.connectHealth()
        try await waitUntil { vm.flow.current == .experience }

        #expect(vm.flow.current == .experience)
        #expect(vm.bodyWeight == "140") // the prefill didn't wait
        #expect(health.uploads == 1) // and the upload still went
    }

    @Test func nothingInHealthMovesStraightOn() async throws {
        let health = FakeHealth()
        let vm = await ready(FakeOnboardingAPI(), health: health)
        vm.choose(.buildEngine)

        vm.connectHealth()
        try await waitUntil { vm.flow.current == .experience }
        #expect(vm.flow.current == .experience)
        #expect(health.uploads == 0)
    }

    @Test func aFailedConnectStaysOnTheStepWithAMessage() async throws {
        let health = FakeHealth()
        health.connectFails = true
        let vm = await ready(FakeOnboardingAPI(), health: health)
        vm.choose(.buildEngine)

        vm.connectHealth()
        try await waitUntil { vm.errorMessage != nil }
        #expect(vm.flow.current == .appleHealth)
        #expect(vm.health == .pitch)
    }

    @Test func notNowSkipsWithoutAskingHealth() async {
        let health = FakeHealth()
        let vm = await ready(FakeOnboardingAPI(), health: health)
        vm.choose(.buildEngine)
        vm.skipHealth()
        #expect(vm.flow.current == .experience)
        #expect(health.connects == 0)
    }

    @Test func theHealthPrefillLeavesWhatWasTypedAlone() async throws {
        let vm = await ready(FakeOnboardingAPI(), health: healthWithData())
        vm.choose(.buildEngine)
        vm.age = "41"
        vm.bodyWeight = "180"

        vm.connectHealth()
        try await waitUntil { vm.health != .reading }
        #expect(vm.age == "41")
        #expect(vm.bodyWeight == "180")
        #expect(vm.heightFeet == "5") // still filled where it was empty
    }
}

@MainActor
struct AssistantPlanningNoticeTests {
    @Test func showsWhilePlanningAndClearsWhenDone() async throws {
        // Running until the test says otherwise, so a slow runner can't miss
        // the planning notice between two polls.
        var finished = false
        let vm = AssistantViewModel(week: AssistantWeek())
        vm.planPollInterval = .milliseconds(5)
        vm.planStatus = { PlanStatus(state: finished ? .done : .running) }
        vm.refetchWeek = { $0() }

        vm.watchPlanning()
        for _ in 0..<200 where vm.planningNotice != .planning { try await Task.sleep(for: .milliseconds(5)) }
        #expect(vm.planningNotice == .planning)
        finished = true
        for _ in 0..<200 where vm.planningNotice != nil { try await Task.sleep(for: .milliseconds(5)) }
        #expect(vm.planningNotice == nil)
    }

    @Test func saysNothingAboutAnOldFailedRun() async throws {
        let vm = AssistantViewModel(week: AssistantWeek())
        vm.planStatus = { PlanStatus(state: .failed, message: "Old news.") }
        vm.refetchWeek = { $0() }
        vm.watchPlanning()
        try await Task.sleep(for: .milliseconds(50))
        #expect(vm.planningNotice == nil)
    }
}

/// While the week is still being planned, the empty days to come read as
/// generating rather than "No workout scheduled".
@MainActor
struct AssistantGeneratingDayTests {
    /// Midweek, so today has days on both sides whichever day the locale's
    /// week starts on.
    static let week = AssistantWeek(containing: ISO8601DateFormatter().date(from: "2026-10-07T12:00:00Z")!)
    static var yesterday: Date { week.day(before: week.today)! }
    static var today: Date { week.today }
    static var tomorrow: Date { week.day(after: week.today)! }
    static var lastDay: Date { week.last }

    static func session(on day: Date) -> AssistantSession {
        AssistantSession(name: "Squat day", description: "", stimulus: nil, coaching: nil, scheduledDate: day, blocks: [])
    }

    /// A view model watching a run whose status is `status()` on each poll,
    /// with tomorrow already planned. Returns how many refetches it asked for.
    private func watching(_ status: @escaping () -> PlanStatus?) -> (AssistantViewModel, () -> Int) {
        let vm = AssistantViewModel(week: Self.week, sessions: [Self.tomorrow: [Self.session(on: Self.tomorrow)]])
        vm.planPollInterval = .milliseconds(5)
        vm.planStatus = status
        var refetches = 0
        vm.refetchWeek = { refetches += 1; $0() }
        vm.watchPlanning()
        return (vm, { refetches })
    }

    @Test func emptyDaysFromTodayOnAreGeneratingWhilePlanning() async throws {
        let (vm, _) = watching { PlanStatus(state: .running) }
        for _ in 0..<100 where vm.planningNotice != .planning { try await Task.sleep(for: .milliseconds(5)) }

        #expect(vm.isGenerating(Self.today))
        #expect(vm.isGenerating(Self.lastDay))
        // Past days aren't being planned, and a planned day shows its session.
        #expect(!vm.isGenerating(Self.yesterday))
        #expect(!vm.isGenerating(Self.tomorrow))
    }

    @Test func onlyThisWeekIsGenerating() async throws {
        let (vm, _) = watching { PlanStatus(state: .running) }
        vm.weekSessions = { _ in [] }
        for _ in 0..<100 where vm.planningNotice != .planning { try await Task.sleep(for: .milliseconds(5)) }

        vm.showWeek(offset: 1)
        #expect(!vm.isGenerating(vm.selectedDay))
        #expect(!vm.isGenerating(Self.week.shifted(by: 1).last))
        #expect(vm.isGenerating(Self.lastDay))
    }

    @Test func skippedDaysAreEmptyOnceDone() async throws {
        var status = PlanStatus(state: .running)
        let (vm, refetches) = watching { status }
        for _ in 0..<100 where vm.planningNotice != .planning { try await Task.sleep(for: .milliseconds(5)) }
        #expect(vm.isGenerating(Self.lastDay))

        status = PlanStatus(state: .done)
        for _ in 0..<100 where vm.planningNotice != nil { try await Task.sleep(for: .milliseconds(5)) }

        #expect(!vm.isGenerating(Self.lastDay))
        #expect(!vm.isGenerating(Self.today))
        // The last days were fetched before the cards cleared.
        #expect(refetches() == 1)
    }

    @Test func nothingIsGeneratingAfterAFailure() async throws {
        var status = PlanStatus(state: .running)
        let (vm, _) = watching { status }
        for _ in 0..<100 where vm.planningNotice != .planning { try await Task.sleep(for: .milliseconds(5)) }

        status = PlanStatus(state: .failed, message: "Couldn't finish.")
        for _ in 0..<100 where vm.planningNotice == .planning { try await Task.sleep(for: .milliseconds(5)) }

        #expect(vm.planningNotice == .failed("Couldn't finish."))
        #expect(!vm.isGenerating(Self.lastDay))
    }

    @Test func nothingIsGeneratingWithoutARun() async throws {
        let (vm, _) = watching { nil }
        try await Task.sleep(for: .milliseconds(50))
        #expect(!vm.isGenerating(Self.today))
    }

    @Test func aRestDaysLightActivityStartsClosed() {
        var recovery = Self.session(on: Self.today)
        recovery.isOptional = true
        let vm = AssistantViewModel(week: Self.week, sessions: [Self.today: [recovery]])
        #expect(!vm.isExpanded(recovery))
        vm.toggleExpanded(recovery)
        #expect(vm.isExpanded(recovery))
    }

    @Test func readsTheServersJobStatus() {
        let state = { (status: JobStatus) in PlanStatus(status: .case(status), plannedDates: [], message: nil).state }
        #expect(state(.running) == .running)
        #expect(state(.complete) == .done)
        #expect(state(.failed) == .failed)
        #expect(state(.canceled) == .failed)
    }
}

/// v1's slim onboarding: weight unit, gym, equipment, About you, then the app.
@MainActor
struct SlimOnboardingTests {
    private func ready(_ api: FakeOnboardingAPI, onFinished: @escaping () -> Void = {}) async -> OnboardingViewModel {
        let vm = OnboardingViewModel(api: api, fullFlow: false, onFinished: onFinished, timezone: "America/Denver", pollInterval: .milliseconds(5))
        await vm.load()
        return vm
    }

    private func waitUntil(_ condition: () async -> Bool) async throws {
        for _ in 0..<300 where !(await condition()) {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func asksUnitsGymEquipmentThenAboutYou() async {
        let vm = await ready(FakeOnboardingAPI())
        #expect(vm.flow.current == .units)
        #expect(!vm.flow.canGoBack)
        vm.choose(WeightUnit.kg)
        #expect(vm.flow.current == .gym)
        vm.choose(vm.content.gymPresets[0])
        #expect(vm.flow.current == .equipment)
        vm.saveEquipment()
        #expect(vm.flow.current == .aboutYou)
        #expect(vm.flow.progress == 1)
    }

    @Test func theUnitIsSavedOnTheAccount() async throws {
        let api = FakeOnboardingAPI()
        let vm = await ready(api)
        vm.choose(WeightUnit.kg)
        try await waitUntil { await api.unitsSent == ["kg"] }
        #expect(await api.unitsSent == ["kg"])
        #expect(vm.weightUnit == .kg)
    }

    @Test func aHugeWeightIsRefusedRatherThanCrashing() async {
        let vm = await ready(FakeOnboardingAPI())
        vm.weightUnit = .lb
        vm.bodyWeight = "99999999999999999999"
        vm.weightUnit = .kg // converting it must not trap
        #expect(vm.bodyWeight == "99999999999999999999")
        vm.bodyWeight = "5000000000000000000" // fits an Int, but not in pounds
        vm.sex = .female
        #expect(!vm.aboutYouIsValid)
        vm.bodyWeight = "64"
        #expect(vm.aboutYouIsValid)
    }

    @Test func aboutYouNeedsMaleOrFemale() async {
        let vm = await ready(FakeOnboardingAPI())
        vm.choose(WeightUnit.lb)
        vm.choose(vm.content.gymPresets[0])
        vm.saveEquipment()
        #expect(!vm.aboutYouIsValid)
        vm.sex = .female
        #expect(vm.aboutYouIsValid)
        #expect(OnboardingSex.onboardingOptions == [.male, .female])
    }

    @Test func finishingOpensTheAppWithoutWaitingForAPlan() async throws {
        let api = FakeOnboardingAPI()
        var finished = false
        let vm = await ready(api, onFinished: { finished = true })
        vm.choose(WeightUnit.lb)
        vm.choose(vm.content.gymPresets[0])
        vm.saveEquipment()
        vm.sex = .male
        vm.age = "34"
        vm.finish()
        try await waitUntil { finished }
        #expect(finished)
        #expect(vm.phase == .ready)
        let calls = await api.calls
        #expect(calls.contains("complete:America/Denver"))
        #expect(!calls.contains("startPlan"))
        #expect(await api.gendersSent == ["male"])
    }

    @Test func anAthleteAlreadyOnboardedGoesStraightIn() async {
        let api = FakeOnboardingAPI()
        await api.setProvisioned(true)
        var finished = false
        _ = await ready(api, onFinished: { finished = true })
        #expect(finished)
        #expect(!(await api.calls).contains("startPlan"))
    }
}
