// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public struct DurationRangeInput: InputObject {
  public private(set) var __data: InputDict

  public init(_ data: InputDict) {
    __data = data
  }

  public init(
    minSeconds: GraphQLNullable<Int> = nil,
    belowSeconds: GraphQLNullable<Int> = nil
  ) {
    __data = InputDict([
      "minSeconds": minSeconds,
      "belowSeconds": belowSeconds
    ])
  }

  public var minSeconds: GraphQLNullable<Int> {
    get { __data["minSeconds"] }
    set { __data["minSeconds"] = newValue }
  }

  public var belowSeconds: GraphQLNullable<Int> {
    get { __data["belowSeconds"] }
    set { __data["belowSeconds"] = newValue }
  }
}
