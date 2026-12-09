// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class AvailableFormatsQuery: GraphQLQuery {
  public static let operationName: String = "AvailableFormats"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "d239bc0880989bebc3a1ba007364788cc00d277f38c880552b66f4ef8d940519",
    definition: .init(
      #"query AvailableFormats($tagIds: [Int!], $exerciseIds: [Int!]) { availableFormats(tagIds: $tagIds, exerciseIds: $exerciseIds) { __typename format count } }"#
    ))

  public var tagIds: GraphQLNullable<[Int]>
  public var exerciseIds: GraphQLNullable<[Int]>

  public init(
    tagIds: GraphQLNullable<[Int]>,
    exerciseIds: GraphQLNullable<[Int]>
  ) {
    self.tagIds = tagIds
    self.exerciseIds = exerciseIds
  }

  public var __variables: Variables? { [
    "tagIds": tagIds,
    "exerciseIds": exerciseIds
  ] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("availableFormats", [AvailableFormat].self, arguments: [
        "tagIds": .variable("tagIds"),
        "exerciseIds": .variable("exerciseIds")
      ]),
    ] }

    public var availableFormats: [AvailableFormat] { __data["availableFormats"] }

    /// AvailableFormat
    ///
    /// Parent Type: `FormatFacet`
    public struct AvailableFormat: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.FormatFacet }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("format", GraphQLEnum<WodAiAPI.MetconFormat>.self),
        .field("count", Int.self),
      ] }

      public var format: GraphQLEnum<WodAiAPI.MetconFormat> { __data["format"] }
      public var count: Int { __data["count"] }
    }
  }
}
