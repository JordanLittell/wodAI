// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class GetAvailableTagsQuery: GraphQLQuery {
  public static let operationName: String = "GetAvailableTagsQuery"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "131d2b62b57428533e72f36ea85c49067a8347cec5e97e9044dc8688cbf078ed",
    definition: .init(
      #"query GetAvailableTagsQuery($selectedTagIds: [Int!], $exerciseIds: [Int!]) { availableTags(selectedTagIds: $selectedTagIds, exerciseIds: $exerciseIds) { __typename id name description category count } }"#
    ))

  public var selectedTagIds: GraphQLNullable<[Int]>
  public var exerciseIds: GraphQLNullable<[Int]>

  public init(
    selectedTagIds: GraphQLNullable<[Int]>,
    exerciseIds: GraphQLNullable<[Int]>
  ) {
    self.selectedTagIds = selectedTagIds
    self.exerciseIds = exerciseIds
  }

  public var __variables: Variables? { [
    "selectedTagIds": selectedTagIds,
    "exerciseIds": exerciseIds
  ] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("availableTags", [AvailableTag].self, arguments: [
        "selectedTagIds": .variable("selectedTagIds"),
        "exerciseIds": .variable("exerciseIds")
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
