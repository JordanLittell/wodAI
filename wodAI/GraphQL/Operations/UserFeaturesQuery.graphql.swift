// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class UserFeaturesQuery: GraphQLQuery {
  public static let operationName: String = "UserFeatures"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "a7c9fe9cba87ad281f2eb2161b134928750cc88897886bbbb42b8eab05b196d0",
    definition: .init(
      #"query UserFeatures { user { __typename id features } }"#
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
        .field("features", [GraphQLEnum<WodAiAPI.Feature>].self),
      ] }

      public var id: Int { __data["id"] }
      public var features: [GraphQLEnum<WodAiAPI.Feature>] { __data["features"] }
    }
  }
}
