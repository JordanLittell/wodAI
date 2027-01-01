//
//  AppNavigationView.swift
//  wodAI
//

import SwiftUI

enum AppDestination {
    case workout, training, saved, activity, equipment, skills, devices, connect
}

struct AppNavigationView: View {
    @State private var destination: AppDestination
    @State private var showMenu: Bool
    @State private var showProfile = false
    @StateObject private var featureFlags: FeatureFlags
    @EnvironmentObject var authManager: AuthManager
    @Environment(\.scenePhase) private var scenePhase

    private var weightUnitSync: WeightUnitSync {
        #if DEBUG
        WeightUnitSync(api: UITestMode.isActive ? .off : .live)
        #else
        WeightUnitSync(api: .live)
        #endif
    }

    init(showMenu: Bool = false) {
        self._showMenu = State(initialValue: showMenu)
        #if DEBUG
        self._destination = State(initialValue: UITestMode.initialDestination ?? .workout)
        self._featureFlags = StateObject(wrappedValue: FeatureFlags(api: UITestMode.isActive ? .off : .live))
        #else
        self._destination = State(initialValue: .workout)
        self._featureFlags = StateObject(wrappedValue: FeatureFlags())
        #endif
    }

    var body: some View {
        ZStack(alignment: .leading) {
            NavigationStack {
                contentView
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    showMenu = true
                                }
                            } label: {
                                Image(systemName: "line.3.horizontal")
                                    .font(.title3)
                                    .foregroundColor(Color("PrimaryText"))
                            }
                        }
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button {
                                showProfile = true
                            } label: {
                                Image(systemName: "person.crop.circle")
                                    .font(.title3)
                                    .foregroundColor(Color("PrimaryText"))
                            }
                            .accessibilityLabel("Profile")
                            .accessibilityIdentifier("profileButton")
                        }
                    }
            }
            .sheet(isPresented: $showProfile) {
                #if DEBUG
                if UITestMode.isActive {
                    AccountProfileView(viewModel: AccountProfileViewModel(api: .preview))
                } else {
                    AccountProfileView()
                }
                #else
                AccountProfileView()
                #endif
            }

            if showMenu {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            showMenu = false
                        }
                    }
                    .zIndex(1)

                SideMenuView(destination: $destination, showMenu: $showMenu)
                    .transition(.move(edge: .leading))
                    .zIndex(2)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: showMenu)
        .environmentObject(featureFlags)
        // Per-athlete features and the account's weight unit, read again
        // whenever the app comes back.
        .task {
            async let units: Void = weightUnitSync.pull()
            await featureFlags.refresh()
            await units
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                async let units: Void = weightUnitSync.pull()
                await featureFlags.refresh()
                await units
            }
        }
    }

    @ViewBuilder
    private var contentView: some View {
        switch destination {
        case .workout:
            // The curated metcon feed, one at a time.
            #if DEBUG
            if UITestMode.isActive {
                MetconFeedView(viewModel: MetconFeedViewModel(api: .fixtures, track: { _ in }), onOpenEquipment: { destination = .equipment })
            } else {
                MetconFeedView(onOpenEquipment: { destination = .equipment })
            }
            #else
            MetconFeedView(onOpenEquipment: { destination = .equipment })
            #endif
        case .training:
            // The week's sessions (the weekly plan and the coach chat), on
            // for the athletes the server says (`FeatureFlags.training`). The old Training
            // page (coach memory, TrainingMemoryView) is retired.
            #if DEBUG
            if UITestMode.isActive {
                AssistantView(viewModel: .uiTesting(), makeChat: AssistantChatViewModel.uiTesting)
            } else {
                AssistantView()
            }
            #else
            AssistantView()
            #endif
        case .saved:
            SavedWorkoutsView()
        case .activity:
            ActivityView()
        case .equipment:
            GymProfilesView()
        case .skills:
            SkillsView()
        case .devices:
            HeartRateDevicesView()
        case .connect:
            ConnectView()
        }
    }
}

struct SideMenuView: View {
    @Binding var destination: AppDestination
    @Binding var showMenu: Bool
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var featureFlags: FeatureFlags

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 6) {
                Text("wodAI")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(Color("PrimaryText"))
            }
            .padding(.horizontal, 24)
            .padding(.top, 60)
            .padding(.bottom, 32)

            Divider()
                .padding(.horizontal, 16)

            // Navigation items
            VStack(alignment: .leading, spacing: 4) {
                MenuRow(
                    icon: "bolt.heart.fill",
                    label: "Workout",
                    isSelected: destination == .workout
                ) {
                    navigate(to: .workout)
                }

                MenuRow(
                    icon: "bookmark.fill",
                    label: "Saved",
                    isSelected: destination == .saved
                ) {
                    navigate(to: .saved)
                }

                MenuRow(
                    icon: "dumbbell.fill",
                    label: "Equipment",
                    isSelected: destination == .equipment
                ) {
                    navigate(to: .equipment)
                }

                MenuRow(
                    icon: "figure.strengthtraining.traditional",
                    label: "Skills",
                    isSelected: destination == .skills
                ) {
                    navigate(to: .skills)
                }

                // Per athlete: the server turns it on (User.features).
                if featureFlags.training {
                    MenuRow(
                        icon: "calendar",
                        label: "Training",
                        isSelected: destination == .training
                    ) {
                        navigate(to: .training)
                    }
                }

                if ReleaseFeatures.activity {
                    MenuRow(
                        icon: "chart.bar.fill",
                        label: "Activity",
                        isSelected: destination == .activity
                    ) {
                        navigate(to: .activity)
                    }
                }

                if ReleaseFeatures.devices {
                    MenuRow(
                        icon: "applewatch.radiowaves.left.and.right",
                        label: "Devices",
                        isSelected: destination == .devices
                    ) {
                        navigate(to: .devices)
                    }
                }

                if ReleaseFeatures.connect {
                    MenuRow(
                        icon: "link",
                        label: "Connect",
                        isSelected: destination == .connect
                    ) {
                        navigate(to: .connect)
                    }
                }
            }
            .padding(.top, 16)

            Spacer()

            Divider()
                .padding(.horizontal, 16)

            // Sign Out
            Button(action: {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showMenu = false
                }
                authManager.signOut()
            }) {
                HStack(spacing: 14) {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 18))
                        .frame(width: 24)
                    Text("Sign Out")
                        .font(.system(size: 16, weight: .medium))
                }
                .foregroundColor(Color("Error"))
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            .padding(.bottom, 32)
        }
        .frame(width: 280)
        .frame(maxHeight: .infinity)
        .background(Color("Surface"))
        .edgesIgnoringSafeArea(.vertical)
    }

    private func navigate(to dest: AppDestination) {
        withAnimation(.easeInOut(duration: 0.25)) {
            showMenu = false
        }
        destination = dest
    }
}

private struct MenuRow: View {
    let icon: String
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(isSelected ? Color("BrandPrimary") : Color("SecondaryText"))
                    .frame(width: 24)

                Text(label)
                    .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? Color("PrimaryText") : Color("SecondaryText"))

                Spacer()

                if isSelected {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color("BrandPrimary"))
                        .frame(width: 4, height: 20)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(
                isSelected
                    ? Color("BrandPrimary").opacity(0.08)
                    : Color.clear
            )
            .cornerRadius(12)
            .padding(.horizontal, 8)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview("Workout destination") {
    AppNavigationView()
        .environmentObject(AuthManager())
}

#Preview("Menu open") {
    AppNavigationView(showMenu: true)
        .environmentObject(AuthManager())
}
