// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class SetWeightUnitMutation: GraphQLMutation {
  public static let operationName: String = "SetWeightUnit"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "686215b047612282177e7280f5899840f5e15d4ab6ea638fee748a01ea31fe16",
    definition: .init(
      #"mutation SetWeightUnit($unit: WeightUnit!) { updateUser(input: { weightUnit: $unit }) { __typename id weightUnit } }"#
    ))

  public var unit: GraphQLEnum<WodAiAPI.WeightUnit>

  public init(unit: GraphQLEnum<WodAiAPI.WeightUnit>) {
    self.unit = unit
  }

  public var __variables: Variables? { ["unit": unit] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Mutation }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("updateUser", UpdateUser.self, arguments: ["input": ["weightUnit": .variable("unit")]]),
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
        .field("weightUnit", GraphQLEnum<WodAiAPI.WeightUnit>?.self),
      ] }

      public var id: Int { __data["id"] }
      public var weightUnit: GraphQLEnum<WodAiAPI.WeightUnit>? { __data["weightUnit"] }
    }
  }
}
