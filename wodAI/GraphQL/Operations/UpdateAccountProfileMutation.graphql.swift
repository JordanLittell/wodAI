// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class UpdateAccountProfileMutation: GraphQLMutation {
  public static let operationName: String = "UpdateAccountProfile"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "91bf2442d55cb13b134c85117ad4dc6a083ecd2d3338e72db09ef25e6701193e",
    definition: .init(
      #"mutation UpdateAccountProfile($input: UpdateUserInput!) { updateUser(input: $input) { __typename id firstName lastName username } }"#
    ))

  public var input: WodAiAPI.UpdateUserInput

  public init(input: WodAiAPI.UpdateUserInput) {
    self.input = input
  }

  public var __variables: Variables? { ["input": input] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Mutation }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("updateUser", UpdateUser.self, arguments: ["input": .variable("input")]),
    ] }

    public var updateUser: UpdateUser { __data["updateUser"] }

    /// UpdateUser
    ///
    /// Parent Type: `User`
    public struct UpdateUser: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.User }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("id", Int.self),
        .field("firstName", String?.self),
        .field("lastName", String?.self),
        .field("username", String?.self),
      ] }

      public var id: Int { __data["id"] }
      public var firstName: String? { __data["firstName"] }
      public var lastName: String? { __data["lastName"] }
      public var username: String? { __data["username"] }
    }
  }
}
