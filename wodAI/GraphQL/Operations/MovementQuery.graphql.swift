// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class MovementQuery: GraphQLQuery {
  public static let operationName: String = "MovementQuery"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "96240576d49a1857be8a06c9db3dfdf4499f8e6e40450d7e68c0b86dea6abd15",
    definition: .init(
      #"query MovementQuery($id: Int!) { movement(id: $id) { __typename id name description muscleGroups videoUrl excluded } }"#
    ))

  public var id: Int

  public init(id: Int) {
    self.id = id
  }

  public var __variables: Variables? { ["id": id] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("movement", Movement?.self, arguments: ["id": .variable("id")]),
    ] }

    public var movement: Movement? { __data["movement"] }

    /// Movement
    ///
    /// Parent Type: `HIITExercise`
    public struct Movement: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.HIITExercise }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("id", Int.self),
        .field("name", String.self),
        .field("description", String.self),
        .field("muscleGroups", String.self),
        .field("videoUrl", String?.self),
        .field("excluded", Bool.self),
      ] }

      public var id: Int { __data["id"] }
      public var name: String { __data["name"] }
      public var description: String { __data["description"] }
      public var muscleGroups: String { __data["muscleGroups"] }
      public var videoUrl: String? { __data["videoUrl"] }
      public var excluded: Bool { __data["excluded"] }
    }
  }
}
