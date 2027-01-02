// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class HIITWorkoutsQuery: GraphQLQuery {
  public static let operationName: String = "HIITWorkoutsQuery"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "44237129d67c9e743286cf3f4a4b17cc2f4ae58756ebe01a5e1b48276c288463",
    definition: .init(
      #"query HIITWorkoutsQuery($page: Int, $limit: Int, $exerciseIds: [Int!], $metconFormat: MetconFormat, $duration: DurationRangeInput) { hiitWorkouts( page: $page limit: $limit exerciseIds: $exerciseIds metconFormat: $metconFormat duration: $duration ) { __typename data { __typename id name format metconFormat formatHeader formatFooter displayText stimulus constraintType constraintMagnitude timeCap prescriptions { __typename ...HiitLineFields } parts { __typename id order format restAfterSeconds } timingScheme { __typename version segments { __typename rounds phases { __typename durationSeconds direction label } } phases { __typename durationSeconds direction label } } requiredEquipment { __typename id name } tags { __typename id name } } total page limit totalPages } }"#,
      fragments: [HiitLineFields.self]
    ))

  public var page: GraphQLNullable<Int>
  public var limit: GraphQLNullable<Int>
  public var exerciseIds: GraphQLNullable<[Int]>
  public var metconFormat: GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>>
  public var duration: GraphQLNullable<WodAiAPI.DurationRangeInput>

  public init(
    page: GraphQLNullable<Int>,
    limit: GraphQLNullable<Int>,
    exerciseIds: GraphQLNullable<[Int]>,
    metconFormat: GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>>,
    duration: GraphQLNullable<WodAiAPI.DurationRangeInput>
  ) {
    self.page = page
    self.limit = limit
    self.exerciseIds = exerciseIds
    self.metconFormat = metconFormat
    self.duration = duration
  }

  public var __variables: Variables? { [
    "page": page,
    "limit": limit,
    "exerciseIds": exerciseIds,
    "metconFormat": metconFormat,
    "duration": duration
  ] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("hiitWorkouts", HiitWorkouts.self, arguments: [
        "page": .variable("page"),
        "limit": .variable("limit"),
        "exerciseIds": .variable("exerciseIds"),
        "metconFormat": .variable("metconFormat"),
        "duration": .variable("duration")
      ]),
    ] }

    public var hiitWorkouts: HiitWorkouts { __data["hiitWorkouts"] }

    /// HiitWorkouts
    ///
    /// Parent Type: `HIITPaginatedResponse`
    public struct HiitWorkouts: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.HIITPaginatedResponse }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("data", [Datum].self),
        .field("total", Int.self),
        .field("page", Int.self),
        .field("limit", Int.self),
        .field("totalPages", Int.self),
      ] }

      public var data: [Datum] { __data["data"] }
      public var total: Int { __data["total"] }
      public var page: Int { __data["page"] }
      public var limit: Int { __data["limit"] }
      public var totalPages: Int { __data["totalPages"] }

      /// HiitWorkouts.Datum
      ///
      /// Parent Type: `HIITWorkout`
      public struct Datum: WodAiAPI.SelectionSet {
        public let __data: DataDict
        public init(_dataDict: DataDict) { __data = _dataDict }

        public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.HIITWorkout }
        public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", Int.self),
          .field("name", String?.self),
          .field("format", String?.self),
          .field("metconFormat", GraphQLEnum<WodAiAPI.MetconFormat>?.self),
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
          .field("requiredEquipment", [RequiredEquipment].self),
          .field("tags", [Tag]?.self),
        ] }

        public var id: Int { __data["id"] }
        public var name: String? { __data["name"] }
        public var format: String? { __data["format"] }
        public var metconFormat: GraphQLEnum<WodAiAPI.MetconFormat>? { __data["metconFormat"] }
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
        public var requiredEquipment: [RequiredEquipment] { __data["requiredEquipment"] }
        public var tags: [Tag]? { __data["tags"] }

        /// HiitWorkouts.Datum.Prescription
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

        /// HiitWorkouts.Datum.Part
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

        /// HiitWorkouts.Datum.TimingScheme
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

          /// HiitWorkouts.Datum.TimingScheme.Segment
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

            /// HiitWorkouts.Datum.TimingScheme.Segment.Phase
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

          /// HiitWorkouts.Datum.TimingScheme.Phase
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

        /// HiitWorkouts.Datum.RequiredEquipment
        ///
        /// Parent Type: `Equipment`
        public struct RequiredEquipment: WodAiAPI.SelectionSet {
          public let __data: DataDict
          public init(_dataDict: DataDict) { __data = _dataDict }

          public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Equipment }
          public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", Int.self),
            .field("name", String.self),
          ] }

          public var id: Int { __data["id"] }
          public var name: String { __data["name"] }
        }

        /// HiitWorkouts.Datum.Tag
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
