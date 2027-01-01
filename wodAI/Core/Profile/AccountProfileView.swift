//
//  AccountProfileView.swift
//  wodAI
//
//  The profile sheet (the top of the menu opens it): first and last name,
//  username, the weight unit loads read in (lb/kg, kept on the phone), and
//  Delete Account (App Store guideline 5.1.1(v)). The server
//  normalizes and checks the username (lowercase, 3-20 of a-z 0-9 _ .,
//  unique); the app checks the same rule first so most mistakes never leave
//  the phone. Deleting signs out once the server confirms. A Sign in with
//  Apple account first gets a fresh code from Apple (AppleReauthorizer), sent
//  with deleteUser so the server revokes the app's Apple authorization;
//  closing Apple's sheet cancels the delete, and no code doesn't stop it.
//

import SwiftUI
import Apollo
import WodAiAPI

struct AccountProfile: Equatable {
    var firstName: String
    var lastName: String
    var username: String
    var email: String
    var signedInWithApple = false
}

struct AccountProfileAPI {
    var load: () async throws -> AccountProfile
    /// Returns the profile as saved (the username lowercased).
    var save: (AccountProfile) async throws -> AccountProfile
    /// The Apple authorization code is sent for a Sign in with Apple account.
    var deleteAccount: (_ appleAuthorizationCode: String?) async throws -> Void
    /// Apple's sheet, for a fresh authorization code before deleting.
    var requestAppleCode: () async -> AppleReauthorization

    static let live = AccountProfileAPI(
        load: {
            let user = try await GraphQLCall.fetch(AccountProfileQuery(), operation: "AccountProfile").user
            return AccountProfile(
                firstName: user?.firstName ?? "",
                lastName: user?.lastName ?? "",
                username: user?.username ?? "",
                email: user?.email ?? "",
                signedInWithApple: user?.signedInWithApple ?? false
            )
        },
        save: { profile in
            let input = UpdateUserInput(
                firstName: .some(profile.firstName.trimmingCharacters(in: .whitespaces)),
                lastName: .some(profile.lastName.trimmingCharacters(in: .whitespaces)),
                username: .some(profile.username)
            )
            let user = try await GraphQLCall.perform(
                UpdateAccountProfileMutation(input: input),
                operation: "UpdateAccountProfile"
            ).updateUser
            return AccountProfile(
                firstName: user.firstName ?? "",
                lastName: user.lastName ?? "",
                username: user.username ?? "",
                email: profile.email,
                signedInWithApple: profile.signedInWithApple
            )
        },
        deleteAccount: { code in
            _ = try await GraphQLCall.perform(
                DeleteUserMutation(appleAuthorizationCode: code.map { .some($0) } ?? .none),
                operation: "DeleteUser"
            )
        },
        requestAppleCode: { await AppleReauthorizer.requestCode() }
    )

    static let preview = AccountProfileAPI(
        load: { AccountProfile(firstName: "Ada", lastName: "Lovelace", username: "ada", email: "ada@example.com") },
        save: { $0 },
        deleteAccount: { _ in },
        requestAppleCode: { .unavailable }
    )
}

@MainActor
final class AccountProfileViewModel: ObservableObject {
    @Published var draft = AccountProfile(firstName: "", lastName: "", username: "", email: "")
    @Published private(set) var saved: AccountProfile?
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false
    @Published private(set) var isDeleting = false
    /// Shown under the username field.
    @Published private(set) var usernameError: String?
    @Published private(set) var errorMessage: String?
    /// Briefly true after a save, for the "Saved" confirmation.
    @Published private(set) var didSave = false

    private let api: AccountProfileAPI

    init(api: AccountProfileAPI = .live) {
        self.api = api
    }

    /// Lowercase letters, digits, underscore and dot, 3-20 long: the server's rule.
    static func usernameProblem(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if value.isEmpty { return nil } // clears it
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789_.")
        guard (3...20).contains(value.count),
              value.unicodeScalars.allSatisfy(allowed.contains) else {
            return "3-20 characters: letters, numbers, underscores and dots."
        }
        return nil
    }

    var hasChanges: Bool {
        guard let saved else { return false }
        return normalized(draft) != saved
    }

    var canSave: Bool { hasChanges && !isSaving && Self.usernameProblem(draft.username) == nil }

    func load() async {
        guard saved == nil, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let profile = try await api.load()
            saved = profile
            draft = profile
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func usernameEdited() {
        usernameError = nil
        didSave = false
    }

    func save() async {
        if let problem = Self.usernameProblem(draft.username) {
            usernameError = problem
            return
        }
        guard canSave else { return }
        isSaving = true
        errorMessage = nil
        usernameError = nil
        defer { isSaving = false }
        let sent = normalized(draft)
        do {
            let result = try await api.save(sent)
            saved = result
            // Edits typed while the save was in flight are kept (and still
            // unsaved); only an untouched form takes the server's values.
            if normalized(draft) == sent {
                draft = result
                didSave = true
            }
        } catch let error as GraphQLCallError where error.code == "USERNAME_TAKEN" || error.code == "USERNAME_INVALID" {
            usernameError = error.message
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// True once the server has deleted the account; the caller signs out.
    func deleteAccount() async -> Bool {
        guard !isDeleting else { return false }
        isDeleting = true
        errorMessage = nil
        defer { isDeleting = false }
        var appleCode: String?
        if saved?.signedInWithApple == true {
            switch await api.requestAppleCode() {
            case .code(let code): appleCode = code
            case .canceled: return false
            case .unavailable: break // still delete; the server logs it unrevoked
            }
        }
        do {
            try await api.deleteAccount(appleCode)
            return true
        } catch {
            errorMessage = "We couldn't delete your account. Check your connection and try again."
            return false
        }
    }

    private func normalized(_ profile: AccountProfile) -> AccountProfile {
        var profile = profile
        profile.firstName = profile.firstName.trimmingCharacters(in: .whitespaces)
        profile.lastName = profile.lastName.trimmingCharacters(in: .whitespaces)
        profile.username = profile.username.trimmingCharacters(in: .whitespaces).lowercased()
        return profile
    }
}

struct AccountProfileView: View {
    @StateObject private var viewModel: AccountProfileViewModel
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false
    /// The profile as loaded and after each save, for the menu's header.
    private let onProfileChange: (AccountProfile) -> Void

    /// Read wherever loads are shown; a change is saved to the account too
    /// (WeightUnitSync).
    @AppStorage(WeightUnit.storageKey) private var weightUnit: WeightUnit = .lb

    @MainActor private static var weightUnitSync: WeightUnitSync {
        #if DEBUG
        WeightUnitSync(api: UITestMode.isActive ? .off : .live)
        #else
        WeightUnitSync(api: .live)
        #endif
    }

    init(
        viewModel: @autoclosure @escaping () -> AccountProfileViewModel,
        onProfileChange: @escaping (AccountProfile) -> Void = { _ in }
    ) {
        self._viewModel = StateObject(wrappedValue: viewModel())
        self.onProfileChange = onProfileChange
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("First name", text: $viewModel.draft.firstName)
                        .textContentType(.givenName)
                    TextField("Last name", text: $viewModel.draft.lastName)
                        .textContentType(.familyName)
                }

                Section {
                    TextField("Username", text: $viewModel.draft.username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: viewModel.draft.username) { viewModel.usernameEdited() }
                        .accessibilityIdentifier("usernameField")
                } header: {
                    Text("Username")
                } footer: {
                    if let error = viewModel.usernameError {
                        Text(error).foregroundColor(Color("Error"))
                    } else {
                        Text("Letters, numbers, underscores and dots.")
                    }
                }

                if !viewModel.draft.email.isEmpty {
                    Section("Email") {
                        Text(viewModel.draft.email)
                            .foregroundColor(Color("SecondaryText"))
                    }
                }

                Section {
                    Picker("Weights in", selection: $weightUnit) {
                        ForEach(WeightUnit.allCases) { unit in
                            Text(unit.title).tag(unit)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("weightUnitPicker")
                    .onChange(of: weightUnit) { _, unit in
                        Task { await Self.weightUnitSync.push(unit) }
                    }
                } header: {
                    Text("Weights in")
                } footer: {
                    Text("Loads written in the other unit are converted and rounded down.")
                }

                if let error = viewModel.errorMessage {
                    Section {
                        Text(error).foregroundColor(Color("Error"))
                    }
                }

                Section {
                    Button(role: .destructive) {
                        confirmingDelete = true
                    } label: {
                        HStack {
                            Text("Delete Account")
                            Spacer()
                            if viewModel.isDeleting { ProgressView() }
                        }
                    }
                    .disabled(viewModel.isDeleting)
                    .accessibilityIdentifier("deleteAccountButton")
                } footer: {
                    Text("Permanently deletes your account, saved workouts and workout history.")
                }
            }
            .disabled(viewModel.isLoading)
            .overlay { if viewModel.isLoading { ProgressView() } }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isSaving {
                        ProgressView()
                    } else if viewModel.didSave && !viewModel.hasChanges {
                        Label("Saved", systemImage: "checkmark").labelStyle(.titleAndIcon)
                            .foregroundColor(Color("SecondaryText"))
                    } else {
                        Button("Save") { Task { await viewModel.save() } }
                            .disabled(!viewModel.canSave)
                    }
                }
            }
            .alert("Delete your account?", isPresented: $confirmingDelete) {
                Button("Delete", role: .destructive) {
                    Task {
                        if await viewModel.deleteAccount() {
                            dismiss()
                            authManager.signOut()
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your account, saved workouts and workout history will be deleted. This can't be undone.")
            }
            .task { await viewModel.load() }
            .onChange(of: viewModel.saved) { _, saved in
                if let saved { onProfileChange(saved) }
            }
        }
    }
}

#Preview {
    AccountProfileView(viewModel: AccountProfileViewModel(api: .preview))
        .environmentObject(AuthManager())
}
