// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class SavedHiitWorkoutsQuery: GraphQLQuery {
  public static let operationName: String = "SavedHiitWorkoutsQuery"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "c54f1146d11b00a76e38f819dc01bc7ebcce3145a44244c4794a4b405a08d997",
    definition: .init(
      #"query SavedHiitWorkoutsQuery { savedHiitWorkouts { __typename id savedAt workout { __typename id name format formatHeader formatFooter displayText stimulus constraintType constraintMagnitude timeCap prescriptions { __typename ...HiitLineFields } parts { __typename id order format restAfterSeconds } timingScheme { __typename version segments { __typename rounds phases { __typename durationSeconds direction label } } phases { __typename durationSeconds direction label } } tags { __typename id name } } } }"#,
      fragments: [HiitLineFields.self]
    ))

  public init() {}

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("savedHiitWorkouts", [SavedHiitWorkout].self),
    ] }

    public var savedHiitWorkouts: [SavedHiitWorkout] { __data["savedHiitWorkouts"] }

    /// SavedHiitWorkout
    ///
    /// Parent Type: `SavedHIITWorkout`
    public struct SavedHiitWorkout: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.SavedHIITWorkout }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("id", Int.self),
        .field("savedAt", WodAiAPI.DateTime.self),
        .field("workout", Workout.self),
      ] }

      public var id: Int { __data["id"] }
      public var savedAt: WodAiAPI.DateTime { __data["savedAt"] }
      public var workout: Workout { __data["workout"] }

      /// SavedHiitWorkout.Workout
      ///
      /// Parent Type: `HIITWorkout`
      public struct Workout: WodAiAPI.SelectionSet {
        public let __data: DataDict
        public init(_dataDict: DataDict) { __data = _dataDict }

        public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.HIITWorkout }
        public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", Int.self),
          .field("name", String?.self),
          .field("format", String?.self),
          .field("formatHeader", String?.self),
          .field("formatFooter", String?.self),
          .field("displayText", String.self),
          .field("stimulus", String.self),
          .field("constraintType", String.self),
          .field("constraintMagnitude", Int.self),
          .field("timeCap", Int?.self),
          .field("prescriptions", [Prescription].self),
          .field("parts", [Part].self),
          .field("timingScheme", TimingScheme?.self),
          .field("tags", [Tag]?.self),
        ] }

        public var id: Int { __data["id"] }
        public var name: String? { __data["name"] }
        public var format: String? { __data["format"] }
        public var formatHeader: String? { __data["formatHeader"] }
        public var formatFooter: String? { __data["formatFooter"] }
        @available(*, deprecated, message: "Render formatHeader (or format) and prescriptions.")
        public var displayText: String { __data["displayText"] }
        public var stimulus: String { __data["stimulus"] }
        public var constraintType: String { __data["constraintType"] }
        public var constraintMagnitude: Int { __data["constraintMagnitude"] }
        public var timeCap: Int? { __data["timeCap"] }
        public var prescriptions: [Prescription] { __data["prescriptions"] }
        public var parts: [Part] { __data["parts"] }
        public var timingScheme: TimingScheme? { __data["timingScheme"] }
        public var tags: [Tag]? { __data["tags"] }

        /// SavedHiitWorkout.Workout.Prescription
        ///
        /// Parent Type: `HIITPrescription`
        public struct Prescription: WodAiAPI.SelectionSet {
          public let __data: DataDict
          public init(_dataDict: DataDict) { __data = _dataDict }

          public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.HIITPrescription }
          public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .fragment(HiitLineFields.self),
          ] }

          public var id: Int { __data["id"] }
          public var line: Int { __data["line"] }
          public var partId: Int? { __data["partId"] }
          public var amount: Double? { __data["amount"] }
          public var amountUnit: GraphQLEnum<WodAiAPI.AmountUnit> { __data["amountUnit"] }
          public var max: Bool { __data["max"] }
          public var load: Double? { __data["load"] }
          public var loadUnit: GraphQLEnum<WodAiAPI.LoadUnit>? { __data["loadUnit"] }
          public var exercise: Exercise { __data["exercise"] }

          public struct Fragments: FragmentContainer {
            public let __data: DataDict
            public init(_dataDict: DataDict) { __data = _dataDict }

            public var hiitLineFields: HiitLineFields { _toFragment() }
          }

          public typealias Exercise = HiitLineFields.Exercise
        }

        /// SavedHiitWorkout.Workout.Part
        ///
        /// Parent Type: `HIITPart`
        public struct Part: WodAiAPI.SelectionSet {
          public let __data: DataDict
          public init(_dataDict: DataDict) { __data = _dataDict }

          public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.HIITPart }
          public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", Int.self),
            .field("order", Int.self),
            .field("format", String?.self),
            .field("restAfterSeconds", Int?.self),
          ] }

          public var id: Int { __data["id"] }
          public var order: Int { __data["order"] }
          public var format: String? { __data["format"] }
          public var restAfterSeconds: Int? { __data["restAfterSeconds"] }
        }

        /// SavedHiitWorkout.Workout.TimingScheme
        ///
        /// Parent Type: `WodTimerConfig`
        public struct TimingScheme: WodAiAPI.SelectionSet {
          public let __data: DataDict
          public init(_dataDict: DataDict) { __data = _dataDict }

          public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.WodTimerConfig }
          public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("version", Int.self),
            .field("segments", [Segment]?.self),
            .field("phases", [Phase]?.self),
          ] }

          public var version: Int { __data["version"] }
          public var segments: [Segment]? { __data["segments"] }
          public var phases: [Phase]? { __data["phases"] }

          /// SavedHiitWorkout.Workout.TimingScheme.Segment
          ///
          /// Parent Type: `TimerSegment`
          public struct Segment: WodAiAPI.SelectionSet {
            public let __data: DataDict
            public init(_dataDict: DataDict) { __data = _dataDict }

            public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.TimerSegment }
            public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("rounds", Int.self),
              .field("phases", [Phase].self),
            ] }

            public var rounds: Int { __data["rounds"] }
            public var phases: [Phase] { __data["phases"] }

            /// SavedHiitWorkout.Workout.TimingScheme.Segment.Phase
            ///
            /// Parent Type: `TimerPhase`
            public struct Phase: WodAiAPI.SelectionSet {
              public let __data: DataDict
              public init(_dataDict: DataDict) { __data = _dataDict }

              public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.TimerPhase }
              public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("durationSeconds", Int?.self),
                .field("direction", GraphQLEnum<WodAiAPI.PhaseDirection>.self),
                .field("label", String?.self),
              ] }

              public var durationSeconds: Int? { __data["durationSeconds"] }
              public var direction: GraphQLEnum<WodAiAPI.PhaseDirection> { __data["direction"] }
              public var label: String? { __data["label"] }
            }
          }

          /// SavedHiitWorkout.Workout.TimingScheme.Phase
          ///
          /// Parent Type: `TimerPhase`
          public struct Phase: WodAiAPI.SelectionSet {
            public let __data: DataDict
            public init(_dataDict: DataDict) { __data = _dataDict }

            public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.TimerPhase }
            public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("durationSeconds", Int?.self),
              .field("direction", GraphQLEnum<WodAiAPI.PhaseDirection>.self),
              .field("label", String?.self),
            ] }

            public var durationSeconds: Int? { __data["durationSeconds"] }
            public var direction: GraphQLEnum<WodAiAPI.PhaseDirection> { __data["direction"] }
            public var label: String? { __data["label"] }
          }
        }

        /// SavedHiitWorkout.Workout.Tag
        ///
        /// Parent Type: `Tag`
        public struct Tag: WodAiAPI.SelectionSet {
          public let __data: DataDict
          public init(_dataDict: DataDict) { __data = _dataDict }

          public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Tag }
          public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", Int.self),
            .field("name", String.self),
          ] }

          public var id: Int { __data["id"] }
          public var name: String { __data["name"] }
        }
      }
    }
  }
}
