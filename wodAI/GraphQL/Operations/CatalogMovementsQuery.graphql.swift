// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class CatalogMovementsQuery: GraphQLQuery {
  public static let operationName: String = "CatalogMovements"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "09b7414e6649b9a5f2afa0dae01393bd1ed967f73d6975849428d5c55417e007",
    definition: .init(
      #"query CatalogMovements($tagIds: [Int!], $exerciseIds: [Int!], $search: String, $limit: Int, $metconFormat: MetconFormat) { catalogMovements( tagIds: $tagIds exerciseIds: $exerciseIds search: $search limit: $limit metconFormat: $metconFormat ) { __typename id name count } }"#
    ))

  public var tagIds: GraphQLNullable<[Int]>
  public var exerciseIds: GraphQLNullable<[Int]>
  public var search: GraphQLNullable<String>
  public var limit: GraphQLNullable<Int>
  public var metconFormat: GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>>

  public init(
    tagIds: GraphQLNullable<[Int]>,
    exerciseIds: GraphQLNullable<[Int]>,
    search: GraphQLNullable<String>,
    limit: GraphQLNullable<Int>,
    metconFormat: GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>>
  ) {
    self.tagIds = tagIds
    self.exerciseIds = exerciseIds
    self.search = search
    self.limit = limit
    self.metconFormat = metconFormat
  }

  public var __variables: Variables? { [
    "tagIds": tagIds,
    "exerciseIds": exerciseIds,
    "search": search,
    "limit": limit,
    "metconFormat": metconFormat
  ] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("catalogMovements", [CatalogMovement].self, arguments: [
        "tagIds": .variable("tagIds"),
        "exerciseIds": .variable("exerciseIds"),
        "search": .variable("search"),
        "limit": .variable("limit"),
        "metconFormat": .variable("metconFormat")
      ]),
    ] }

    public var catalogMovements: [CatalogMovement] { __data["catalogMovements"] }

    /// CatalogMovement
    ///
    /// Parent Type: `MovementFacet`
    public struct CatalogMovement: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.MovementFacet }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("id", Int.self),
        .field("name", String.self),
        .field("count", Int.self),
      ] }

      public var id: Int { __data["id"] }
      public var name: String { __data["name"] }
      public var count: Int { __data["count"] }
    }
  }
}
