// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class AvailableDurationsQuery: GraphQLQuery {
  public static let operationName: String = "AvailableDurations"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "f3d146a90d5fbab4575e86f13a66852b205ec625bd67d98dba2b4e1820010626",
    definition: .init(
      #"query AvailableDurations($exerciseIds: [Int!], $metconFormat: MetconFormat) { availableDurations(exerciseIds: $exerciseIds, metconFormat: $metconFormat) { __typename key label minSeconds belowSeconds } }"#
    ))

  public var exerciseIds: GraphQLNullable<[Int]>
  public var metconFormat: GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>>

  public init(
    exerciseIds: GraphQLNullable<[Int]>,
    metconFormat: GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>>
  ) {
    self.exerciseIds = exerciseIds
    self.metconFormat = metconFormat
  }

  public var __variables: Variables? { [
    "exerciseIds": exerciseIds,
    "metconFormat": metconFormat
  ] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("availableDurations", [AvailableDuration].self, arguments: [
        "exerciseIds": .variable("exerciseIds"),
        "metconFormat": .variable("metconFormat")
      ]),
    ] }

    public var availableDurations: [AvailableDuration] { __data["availableDurations"] }

    /// AvailableDuration
    ///
    /// Parent Type: `DurationFacet`
    public struct AvailableDuration: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.DurationFacet }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("key", String.self),
        .field("label", String.self),
        .field("minSeconds", Int?.self),
        .field("belowSeconds", Int?.self),
      ] }

      public var key: String { __data["key"] }
      public var label: String { __data["label"] }
      public var minSeconds: Int? { __data["minSeconds"] }
      public var belowSeconds: Int? { __data["belowSeconds"] }
    }
  }
}
