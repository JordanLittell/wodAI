//
//  ReleaseFeatures.swift
//  wodAI
//
//  What this release shows. The first App Store release is the metcon feed,
//  Saved, Equipment and Skills; the rest stays in the build, behind these
//  switches, until it comes back. Compile-time constants, not remote flags.
//  Training is per athlete instead: the server turns it on (`FeatureFlags`).
//

enum ReleaseFeatures {
    static let activity = false
    /// Heart-rate devices.
    static let devices = false
    /// Integrations (Apple Health).
    static let connect = false
    /// The full onboarding (goal, Apple Health, experience, schedule, skill
    /// questions, lifts, then a wait while the first week is planned). Off:
    /// v1 asks for the weight unit, the gym's equipment and About you, then
    /// opens the app (`OnboardingFlow.slim`).
    static let fullOnboarding = false
}
