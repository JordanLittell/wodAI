// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
import WodAiAPI

public class SetEquipmentAvailableMutation: GraphQLMutation {
  public static let operationName: String = "SetEquipmentAvailableMutation"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    operationIdentifier: "de94cb45904af034010a38936a59dd916c722a0f6b04f0320541ee0bb2b89bbd",
    definition: .init(
      #"mutation SetEquipmentAvailableMutation($equipmentId: Int!, $available: Boolean!) { setEquipmentAvailable(equipmentId: $equipmentId, available: $available) { __typename id } }"#
    ))

  public var equipmentId: Int
  public var available: Bool

  public init(
    equipmentId: Int,
    available: Bool
  ) {
    self.equipmentId = equipmentId
    self.available = available
  }

  public var __variables: Variables? { [
    "equipmentId": equipmentId,
    "available": available
  ] }

  public struct Data: WodAiAPI.SelectionSet {
    public let __data: DataDict
    public init(_dataDict: DataDict) { __data = _dataDict }

    public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.Mutation }
    public static var __selections: [ApolloAPI.Selection] { [
      .field("setEquipmentAvailable", SetEquipmentAvailable?.self, arguments: [
        "equipmentId": .variable("equipmentId"),
        "available": .variable("available")
      ]),
    ] }

    public var setEquipmentAvailable: SetEquipmentAvailable? { __data["setEquipmentAvailable"] }

    /// SetEquipmentAvailable
    ///
    /// Parent Type: `GymProfile`
    public struct SetEquipmentAvailable: WodAiAPI.SelectionSet {
      public let __data: DataDict
      public init(_dataDict: DataDict) { __data = _dataDict }

      public static var __parentType: any ApolloAPI.ParentType { WodAiAPI.Objects.GymProfile }
      public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("id", Int.self),
      ] }

      public var id: Int { __data["id"] }
    }
  }
}
