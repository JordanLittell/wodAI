// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class AvailableFormatsQuery: GraphQLQuery {
  public static let operationName: String = "AvailableFormats"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "5a08b1bf930396f0d6982c53d1fe2ae33c51eb003852e33bcbab1313eafe5ea4",
    definition: .init(
      #"query AvailableFormats($exerciseIds: [Int!], $duration: DurationRangeInput) { availableFormats(exerciseIds: $exerciseIds, duration: $duration) { __typename format count } }"#
    ))

  public var exerciseIds: GraphQLNullable<[Int]>
  public var duration: GraphQLNullable<WodAiAPI.DurationRangeInput>

  public init(
    exerciseIds: GraphQLNullable<[Int]>,
    duration: GraphQLNullable<WodAiAPI.DurationRangeInput>
  ) {
    self.exerciseIds = exerciseIds
    self.duration = duration
  }

  public var __variables: Variables? { [
    "exerciseIds": exerciseIds,
    "duration": duration
  ] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("availableFormats", [AvailableFormat].self, arguments: [
        "exerciseIds": .variable("exerciseIds"),
        "duration": .variable("duration")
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
