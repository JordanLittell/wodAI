// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class UserWeightUnitQuery: GraphQLQuery {
  public static let operationName: String = "UserWeightUnit"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "1f2141f678bd1009b81e1a690fe4bc757a9b98d0eb307e78921ea90ff5c72f61",
    definition: .init(
      #"query UserWeightUnit { user { __typename id weightUnit } }"#
    ))

  public init() {}

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Query }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("user", User?.self),
    ] }

    public var user: User? { __data["user"] }

    /// User
    ///
    /// Parent Type: `User`
    public struct User: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.User }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("id", Int.self),
        .field("weightUnit", GraphQLEnum<WodAiAPI.WeightUnit>?.self),
      ] }

      public var id: Int { __data["id"] }
      public var weightUnit: GraphQLEnum<WodAiAPI.WeightUnit>? { __data["weightUnit"] }
    }
  }
}
