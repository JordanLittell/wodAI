//
//  AppleReauthorization.swift
//  wodAI
//
//  Asks Apple for a fresh authorization code for the signed-in Apple ID, so
//  Delete Account can have the server revoke the app's Sign in with Apple
//  authorization (App Store guideline 5.1.1(v); the server exchanges the code
//  and revokes it, `appleRevoke.ts`). Apple shows its own sheet; we keep no
//  Apple tokens ourselves.
//

import AuthenticationServices
import UIKit

enum AppleReauthorization: Equatable {
    case code(String)
    /// The athlete closed Apple's sheet: they backed out of deleting.
    case canceled
    /// Apple gave no code (no network, not signed in to an Apple ID…).
    case unavailable
}

@MainActor
final class AppleReauthorizer: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<AppleReauthorization, Never>?
    // ASAuthorizationController doesn't retain its delegate.
    private static var inFlight: AppleReauthorizer?

    static func requestCode() async -> AppleReauthorization {
        let reauthorizer = AppleReauthorizer()
        inFlight = reauthorizer
        defer { inFlight = nil }
        return await withCheckedContinuation { continuation in
            reauthorizer.continuation = continuation
            let controller = ASAuthorizationController(
                authorizationRequests: [ASAuthorizationAppleIDProvider().createRequest()]
            )
            controller.delegate = reauthorizer
            controller.presentationContextProvider = reauthorizer
            controller.performRequests()
        }
    }

    private func finish(_ result: AppleReauthorization) {
        continuation?.resume(returning: result)
        continuation = nil
    }

    nonisolated func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        let code = (authorization.credential as? ASAuthorizationAppleIDCredential)?
            .authorizationCode
            .flatMap { String(data: $0, encoding: .utf8) }
        Task { @MainActor in self.finish(code.map(AppleReauthorization.code) ?? .unavailable) }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let canceled = (error as? ASAuthorizationError)?.code == .canceled
        if !canceled { TelemetryService.captureError(error, tags: ["operation": "AppleReauthorization"]) }
        Task { @MainActor in self.finish(canceled ? .canceled : .unavailable) }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}
