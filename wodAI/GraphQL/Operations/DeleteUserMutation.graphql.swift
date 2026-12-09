// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class DeleteUserMutation: GraphQLMutation {
  public static let operationName: String = "DeleteUser"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "05223f00e6dbbfc7a27c485dca1c9cfbe4682f4b62251a5b932865f6859f8da3",
    definition: .init(
      #"mutation DeleteUser($appleAuthorizationCode: String) { deleteUser(appleAuthorizationCode: $appleAuthorizationCode) { __typename id } }"#
    ))

  public var appleAuthorizationCode: GraphQLNullable<String>

  public init(appleAuthorizationCode: GraphQLNullable<String>) {
    self.appleAuthorizationCode = appleAuthorizationCode
  }

  public var __variables: Variables? { ["appleAuthorizationCode": appleAuthorizationCode] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Mutation }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("deleteUser", DeleteUser.self, arguments: ["appleAuthorizationCode": .variable("appleAuthorizationCode")]),
    ] }

    public var deleteUser: DeleteUser { __data["deleteUser"] }

    /// DeleteUser
    ///
    /// Parent Type: `User`
    public struct DeleteUser: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.User }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("id", Int.self),
      ] }

      public var id: Int { __data["id"] }
    }
  }
}
