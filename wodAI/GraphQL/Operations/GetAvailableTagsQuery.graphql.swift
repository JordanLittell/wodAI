// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class GetAvailableTagsQuery: GraphQLQuery {
  public static let operationName: String = "GetAvailableTagsQuery"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "d0aebf1ae9975576eb618087798c96f0c84617042188975a7f49380a56ec8d27",
    definition: .init(
      #"query GetAvailableTagsQuery($selectedTagIds: [Int!], $exerciseIds: [Int!], $metconFormat: MetconFormat) { availableTags( selectedTagIds: $selectedTagIds exerciseIds: $exerciseIds metconFormat: $metconFormat ) { __typename id name description category count } }"#
    ))

  public var selectedTagIds: GraphQLNullable<[Int]>
  public var exerciseIds: GraphQLNullable<[Int]>
  public var metconFormat: GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>>

  public init(
    selectedTagIds: GraphQLNullable<[Int]>,
    exerciseIds: GraphQLNullable<[Int]>,
    metconFormat: GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>>
  ) {
    self.selectedTagIds = selectedTagIds
    self.exerciseIds = exerciseIds
    self.metconFormat = metconFormat
  }

  public var __variables: Variables? { [
    "selectedTagIds": selectedTagIds,
    "exerciseIds": exerciseIds,
    "metconFormat": metconFormat
  ] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("availableTags", [AvailableTag].self, arguments: [
        "selectedTagIds": .variable("selectedTagIds"),
        "exerciseIds": .variable("exerciseIds"),
        "metconFormat": .variable("metconFormat")
      ]),
    ] }

    public var availableTags: [AvailableTag] { __data["availableTags"] }

    /// AvailableTag
    ///
    /// Parent Type: `TagFacet`
    public struct AvailableTag: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.TagFacet }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("id", Int.self),
        .field("name", String.self),
        .field("description", String.self),
        .field("category", String?.self),
        .field("count", Int.self),
      ] }

      public var id: Int { __data["id"] }
      public var name: String { __data["name"] }
      public var description: String { __data["description"] }
      public var category: String? { __data["category"] }
      public var count: Int { __data["count"] }
    }
  }
}
