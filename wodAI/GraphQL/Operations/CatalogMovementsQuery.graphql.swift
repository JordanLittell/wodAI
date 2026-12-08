// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class CatalogMovementsQuery: GraphQLQuery {
  public static let operationName: String = "CatalogMovements"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "7393dd52811edf3875c0fa81a9853b2e27981ea118adaef7ed86b0d329cfb23d",
    definition: .init(
      #"query CatalogMovements($tagIds: [Int!], $exerciseIds: [Int!], $search: String, $limit: Int) { catalogMovements( tagIds: $tagIds exerciseIds: $exerciseIds search: $search limit: $limit ) { __typename id name count } }"#
    ))

  public var tagIds: GraphQLNullable<[Int]>
  public var exerciseIds: GraphQLNullable<[Int]>
  public var search: GraphQLNullable<String>
  public var limit: GraphQLNullable<Int>

  public init(
    tagIds: GraphQLNullable<[Int]>,
    exerciseIds: GraphQLNullable<[Int]>,
    search: GraphQLNullable<String>,
    limit: GraphQLNullable<Int>
  ) {
    self.tagIds = tagIds
    self.exerciseIds = exerciseIds
    self.search = search
    self.limit = limit
  }

  public var __variables: Variables? { [
    "tagIds": tagIds,
    "exerciseIds": exerciseIds,
    "search": search,
    "limit": limit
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
        "limit": .variable("limit")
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
