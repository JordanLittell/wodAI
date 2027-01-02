// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class CatalogMovementsQuery: GraphQLQuery {
  public static let operationName: String = "CatalogMovements"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "f22a4086a156fd3086d3411416876c3729f2d8fe595af238e3825bba04ceefb9",
    definition: .init(
      #"query CatalogMovements($exerciseIds: [Int!], $search: String, $limit: Int, $metconFormat: MetconFormat, $duration: DurationRangeInput) { catalogMovements( exerciseIds: $exerciseIds search: $search limit: $limit metconFormat: $metconFormat duration: $duration ) { __typename id name count } }"#
    ))

  public var exerciseIds: GraphQLNullable<[Int]>
  public var search: GraphQLNullable<String>
  public var limit: GraphQLNullable<Int>
  public var metconFormat: GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>>
  public var duration: GraphQLNullable<WodAiAPI.DurationRangeInput>

  public init(
    exerciseIds: GraphQLNullable<[Int]>,
    search: GraphQLNullable<String>,
    limit: GraphQLNullable<Int>,
    metconFormat: GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>>,
    duration: GraphQLNullable<WodAiAPI.DurationRangeInput>
  ) {
    self.exerciseIds = exerciseIds
    self.search = search
    self.limit = limit
    self.metconFormat = metconFormat
    self.duration = duration
  }

  public var __variables: Variables? { [
    "exerciseIds": exerciseIds,
    "search": search,
    "limit": limit,
    "metconFormat": metconFormat,
    "duration": duration
  ] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("catalogMovements", [CatalogMovement].self, arguments: [
        "exerciseIds": .variable("exerciseIds"),
        "search": .variable("search"),
        "limit": .variable("limit"),
        "metconFormat": .variable("metconFormat"),
        "duration": .variable("duration")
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
