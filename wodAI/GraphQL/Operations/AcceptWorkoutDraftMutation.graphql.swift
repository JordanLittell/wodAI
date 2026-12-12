// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class AcceptWorkoutDraftMutation: GraphQLMutation {
  public static let operationName: String = "AcceptWorkoutDraft"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "85d4ce0b3089851fad1e0f8c2c825a752663fa109d0bb3aadf244ddfcebd1c11",
    definition: .init(
      #"mutation AcceptWorkoutDraft($id: ID!) { acceptWorkoutDraft(id: $id) { __typename ...SessionDetails } }"#,
      fragments: [HiitLineFields.self, SessionDetails.self]
    ))

  public var id: WodAiAPI.ID

  public init(id: WodAiAPI.ID) {
    self.id = id
  }

  public var __variables: Variables? { ["id": id] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Mutation }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("acceptWorkoutDraft", AcceptWorkoutDraft.self, arguments: ["id": .variable("id")]),
    ] }

    public var acceptWorkoutDraft: AcceptWorkoutDraft { __data["acceptWorkoutDraft"] }

    /// AcceptWorkoutDraft
    ///
    /// Parent Type: `Workout`
    public struct AcceptWorkoutDraft: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Workout }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .fragment(SessionDetails.self),
      ] }

      public var id: String { __data["id"] }
      public var name: String { __data["name"] }
      public var description: String { __data["description"] }
      public var stimulus: String? { __data["stimulus"] }
      public var coaching: String? { __data["coaching"] }
      public var scheduledDate: WodAiAPI.DateTime { __data["scheduledDate"] }
      public var createdAt: WodAiAPI.DateTime { __data["createdAt"] }
      public var source: GraphQLEnum<WodAiAPI.WorkoutSource> { __data["source"] }
      public var optional: Bool { __data["optional"] }
      public var blocks: [Block] { __data["blocks"] }

      public struct Fragments: FragmentContainer {
        public let __data: DataDict
        public init(_dataDict: DataDict) { __data = _dataDict }

        public var sessionDetails: SessionDetails { _toFragment() }
      }

      public typealias Block = SessionDetails.Block
    }
  }
}
