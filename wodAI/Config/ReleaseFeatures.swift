//
//  ReleaseFeatures.swift
//  wodAI
//
//  What this release shows. The first App Store release is the metcon feed,
//  Saved, Equipment and Skills; the rest stays in the build, behind these
//  switches, until it comes back. Compile-time constants, not remote flags.
//

enum ReleaseFeatures {
    /// The weekly plan (and the coach chat on it), under "Training".
    static let training = false
    static let activity = false
    /// Heart-rate devices.
    static let devices = false
    /// Integrations (Apple Health).
    static let connect = false
}
