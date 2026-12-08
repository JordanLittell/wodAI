// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class AccountProfileQuery: GraphQLQuery {
  public static let operationName: String = "AccountProfile"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "b372006eb2f18bed4df928c475aebaf383ee9ea52468b16bbb9629c1cd770aa5",
    definition: .init(
      #"query AccountProfile { user { __typename id firstName lastName username email signedInWithApple } }"#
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
        .field("firstName", String?.self),
        .field("lastName", String?.self),
        .field("username", String?.self),
        .field("email", String.self),
        .field("signedInWithApple", Bool.self),
      ] }

      public var id: Int { __data["id"] }
      public var firstName: String? { __data["firstName"] }
      public var lastName: String? { __data["lastName"] }
      public var username: String? { __data["username"] }
      public var email: String { __data["email"] }
      public var signedInWithApple: Bool { __data["signedInWithApple"] }
    }
  }
}
