// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class WorkoutPreviewSubscription: GraphQLSubscription {
  public static let operationName: String = "WorkoutPreview"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "886f6e3d46fb8aab080b814e15d64a102a883b11602c5d23ed6c56420cdaa828",
    definition: .init(
      #"subscription WorkoutPreview($request: String, $scheduledDate: String, $conversationId: ID, $reviseDraftId: ID, $feedback: String) { workoutPreview( request: $request scheduledDate: $scheduledDate conversationId: $conversationId reviseDraftId: $reviseDraftId feedback: $feedback ) { __typename ... on GenerationSession { name description stimulus } ... on GenerationStrengthBlock { order name instructions } ... on GenerationStrengthSet { order setOrder reps weight rpe exercise { __typename name muscleGroups videoUrl } } ... on GenerationHiitBlock { order hiitWorkout { __typename ...GeneratedHiitWorkout } } ... on GenerationDraftHiitBlock { order name format displayText stimulus } ... on GenerationPreview { draft { __typename id revision message } } ... on GenerationFailed { message } } }"#,
      fragments: [GeneratedHiitWorkout.self]
    ))

  public var request: GraphQLNullable<String>
  public var scheduledDate: GraphQLNullable<String>
  public var conversationId: GraphQLNullable<WodAiAPI.ID>
  public var reviseDraftId: GraphQLNullable<WodAiAPI.ID>
  public var feedback: GraphQLNullable<String>

  public init(
    request: GraphQLNullable<String>,
    scheduledDate: GraphQLNullable<String>,
    conversationId: GraphQLNullable<WodAiAPI.ID>,
    reviseDraftId: GraphQLNullable<WodAiAPI.ID>,
    feedback: GraphQLNullable<String>
  ) {
    self.request = request
    self.scheduledDate = scheduledDate
    self.conversationId = conversationId
    self.reviseDraftId = reviseDraftId
    self.feedback = feedback
  }

  public var __variables: Variables? { [
    "request": request,
    "scheduledDate": scheduledDate,
    "conversationId": conversationId,
    "reviseDraftId": reviseDraftId,
    "feedback": feedback
  ] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Subscription }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("workoutPreview", WorkoutPreview.self, arguments: [
        "request": .variable("request"),
        "scheduledDate": .variable("scheduledDate"),
        "conversationId": .variable("conversationId"),
        "reviseDraftId": .variable("reviseDraftId"),
        "feedback": .variable("feedback")
      ]),
    ] }

    public var workoutPreview: WorkoutPreview { __data["workoutPreview"] }

    /// WorkoutPreview
    ///
    /// Parent Type: `WorkoutGenerationEvent`
    public struct WorkoutPreview: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Unions.WorkoutGenerationEvent }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .inlineFragment(AsGenerationSession.self),
        .inlineFragment(AsGenerationStrengthBlock.self),
        .inlineFragment(AsGenerationStrengthSet.self),
        .inlineFragment(AsGenerationHiitBlock.self),
        .inlineFragment(AsGenerationDraftHiitBlock.self),
        .inlineFragment(AsGenerationPreview.self),
        .inlineFragment(AsGenerationFailed.self),
      ] }

      public var asGenerationSession: AsGenerationSession? { _asInlineFragment() }
      public var asGenerationStrengthBlock: AsGenerationStrengthBlock? { _asInlineFragment() }
      public var asGenerationStrengthSet: AsGenerationStrengthSet? { _asInlineFragment() }
      public var asGenerationHiitBlock: AsGenerationHiitBlock? { _asInlineFragment() }
      public var asGenerationDraftHiitBlock: AsGenerationDraftHiitBlock? { _asInlineFragment() }
      public var asGenerationPreview: AsGenerationPreview? { _asInlineFragment() }
      public var asGenerationFailed: AsGenerationFailed? { _asInlineFragment() }

      /// WorkoutPreview.AsGenerationSession
      ///
      /// Parent Type: `GenerationSession`
      public struct AsGenerationSession: WodAiAPI.InlineFragment {
        public let __data: DataDict
        public init(_dataDict: DataDict) { __data = _dataDict }

        public typealias RootEntityType = WorkoutPreviewSubscription.Data.WorkoutPreview
        public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.GenerationSession }
        public static var __selections: [ApolloAPI.Selection] { [
          .field("name", String.self),
          .field("description", String.self),
          .field("stimulus", String.self),
        ] }

        public var name: String { __data["name"] }
        public var description: String { __data["description"] }
        public var stimulus: String { __data["stimulus"] }
      }

      /// WorkoutPreview.AsGenerationStrengthBlock
      ///
      /// Parent Type: `GenerationStrengthBlock`
      public struct AsGenerationStrengthBlock: WodAiAPI.InlineFragment {
        public let __data: DataDict
        public init(_dataDict: DataDict) { __data = _dataDict }

        public typealias RootEntityType = WorkoutPreviewSubscription.Data.WorkoutPreview
        public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.GenerationStrengthBlock }
        public static var __selections: [ApolloAPI.Selection] { [
          .field("order", Int.self),
          .field("name", String.self),
          .field("instructions", String.self),
        ] }

        public var order: Int { __data["order"] }
        public var name: String { __data["name"] }
        public var instructions: String { __data["instructions"] }
      }

      /// WorkoutPreview.AsGenerationStrengthSet
      ///
      /// Parent Type: `GenerationStrengthSet`
      public struct AsGenerationStrengthSet: WodAiAPI.InlineFragment {
        public let __data: DataDict
        public init(_dataDict: DataDict) { __data = _dataDict }

        public typealias RootEntityType = WorkoutPreviewSubscription.Data.WorkoutPreview
        public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.GenerationStrengthSet }
        public static var __selections: [ApolloAPI.Selection] { [
          .field("order", Int.self),
          .field("setOrder", Int.self),
          .field("reps", Int.self),
          .field("weight", Double?.self),
          .field("rpe", Int?.self),
          .field("exercise", Exercise.self),
        ] }

        public var order: Int { __data["order"] }
        public var setOrder: Int { __data["setOrder"] }
        public var reps: Int { __data["reps"] }
        public var weight: Double? { __data["weight"] }
        public var rpe: Int? { __data["rpe"] }
        public var exercise: Exercise { __data["exercise"] }

        /// WorkoutPreview.AsGenerationStrengthSet.Exercise
        ///
        /// Parent Type: `HIITExercise`
        public struct Exercise: WodAiAPI.SelectionSet {
          public let __data: DataDict
          public init(_dataDict: DataDict) { __data = _dataDict }

          public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.HIITExercise }
          public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("name", String.self),
            .field("muscleGroups", String.self),
            .field("videoUrl", String?.self),
          ] }

          public var name: String { __data["name"] }
          public var muscleGroups: String { __data["muscleGroups"] }
          public var videoUrl: String? { __data["videoUrl"] }
        }
      }

      /// WorkoutPreview.AsGenerationHiitBlock
      ///
      /// Parent Type: `GenerationHiitBlock`
      public struct AsGenerationHiitBlock: WodAiAPI.InlineFragment {
        public let __data: DataDict
        public init(_dataDict: DataDict) { __data = _dataDict }

        public typealias RootEntityType = WorkoutPreviewSubscription.Data.WorkoutPreview
        public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.GenerationHiitBlock }
        public static var __selections: [ApolloAPI.Selection] { [
          .field("order", Int.self),
          .field("hiitWorkout", HiitWorkout.self),
        ] }

        public var order: Int { __data["order"] }
        public var hiitWorkout: HiitWorkout { __data["hiitWorkout"] }

        /// WorkoutPreview.AsGenerationHiitBlock.HiitWorkout
        ///
        /// Parent Type: `HIITWorkout`
        public struct HiitWorkout: WodAiAPI.SelectionSet {
          public let __data: DataDict
          public init(_dataDict: DataDict) { __data = _dataDict }

          public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.HIITWorkout }
          public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .fragment(GeneratedHiitWorkout.self),
          ] }

          public var id: Int { __data["id"] }
          public var name: String? { __data["name"] }
          public var format: String? { __data["format"] }
          public var stimulus: String { __data["stimulus"] }
          @available(*, deprecated, message: "Render formatHeader (or format) and prescriptions.")
          public var displayText: String { __data["displayText"] }
          public var constraintType: String { __data["constraintType"] }
          public var constraintMagnitude: Int { __data["constraintMagnitude"] }
          public var timeCap: Int? { __data["timeCap"] }
          public var timingScheme: TimingScheme? { __data["timingScheme"] }

          public struct Fragments: FragmentContainer {
            public let __data: DataDict
            public init(_dataDict: DataDict) { __data = _dataDict }

            public var generatedHiitWorkout: GeneratedHiitWorkout { _toFragment() }
          }

          public typealias TimingScheme = GeneratedHiitWorkout.TimingScheme
        }
      }

      /// WorkoutPreview.AsGenerationDraftHiitBlock
      ///
      /// Parent Type: `GenerationDraftHiitBlock`
      public struct AsGenerationDraftHiitBlock: WodAiAPI.InlineFragment {
        public let __data: DataDict
        public init(_dataDict: DataDict) { __data = _dataDict }

        public typealias RootEntityType = WorkoutPreviewSubscription.Data.WorkoutPreview
        public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.GenerationDraftHiitBlock }
        public static var __selections: [ApolloAPI.Selection] { [
          .field("order", Int.self),
          .field("name", String.self),
          .field("format", String.self),
          .field("displayText", String.self),
          .field("stimulus", String.self),
        ] }

        public var order: Int { __data["order"] }
        public var name: String { __data["name"] }
        public var format: String { __data["format"] }
        public var displayText: String { __data["displayText"] }
        public var stimulus: String { __data["stimulus"] }
      }

      /// WorkoutPreview.AsGenerationPreview
      ///
      /// Parent Type: `GenerationPreview`
      public struct AsGenerationPreview: WodAiAPI.InlineFragment {
        public let __data: DataDict
        public init(_dataDict: DataDict) { __data = _dataDict }

        public typealias RootEntityType = WorkoutPreviewSubscription.Data.WorkoutPreview
        public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.GenerationPreview }
        public static var __selections: [ApolloAPI.Selection] { [
          .field("draft", Draft.self),
        ] }

        public var draft: Draft { __data["draft"] }

        /// WorkoutPreview.AsGenerationPreview.Draft
        ///
        /// Parent Type: `WorkoutDraft`
        public struct Draft: WodAiAPI.SelectionSet {
          public let __data: DataDict
          public init(_dataDict: DataDict) { __data = _dataDict }

          public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.WorkoutDraft }
          public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", WodAiAPI.ID.self),
            .field("revision", Int.self),
            .field("message", String.self),
          ] }

          public var id: WodAiAPI.ID { __data["id"] }
          public var revision: Int { __data["revision"] }
          public var message: String { __data["message"] }
        }
      }

      /// WorkoutPreview.AsGenerationFailed
      ///
      /// Parent Type: `GenerationFailed`
      public struct AsGenerationFailed: WodAiAPI.InlineFragment {
        public let __data: DataDict
        public init(_dataDict: DataDict) { __data = _dataDict }

        public typealias RootEntityType = WorkoutPreviewSubscription.Data.WorkoutPreview
        public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.GenerationFailed }
        public static var __selections: [ApolloAPI.Selection] { [
          .field("message", String.self),
        ] }

        public var message: String { __data["message"] }
      }
    }
  }
}
