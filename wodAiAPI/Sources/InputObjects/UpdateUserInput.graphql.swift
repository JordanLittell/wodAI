// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public struct UpdateUserInput: InputObject {
  public private(set) var __data: InputDict

  public init(_ data: InputDict) {
    __data = data
  }

  public init(
    firstName: GraphQLNullable<String> = nil,
    lastName: GraphQLNullable<String> = nil,
    username: GraphQLNullable<String> = nil,
    email: GraphQLNullable<String> = nil,
    age: GraphQLNullable<Int> = nil,
    gender: GraphQLNullable<GraphQLEnum<WodAiAPI.Gender>> = nil,
    fitnessLevel: GraphQLNullable<GraphQLEnum<WodAiAPI.FitnessLevel>> = nil,
    equipment: GraphQLNullable<[GraphQLEnum<WodAiAPI.FitnessEquipment>]> = nil,
    goal: GraphQLNullable<String> = nil,
    weight: GraphQLNullable<Int> = nil,
    height: GraphQLNullable<Int> = nil,
    activeDaysPerWeek: GraphQLNullable<Int> = nil,
    sessionLengthMinutes: GraphQLNullable<Int> = nil,
    restDays: GraphQLNullable<[GraphQLEnum<WodAiAPI.RestDay>]> = nil,
    primaryGoal: GraphQLNullable<GraphQLEnum<WodAiAPI.TrainingGoal>> = nil,
    trainingYears: GraphQLNullable<Int> = nil,
    weightUnit: GraphQLNullable<GraphQLEnum<WodAiAPI.WeightUnit>> = nil
  ) {
    __data = InputDict([
      "firstName": firstName,
      "lastName": lastName,
      "username": username,
      "email": email,
      "age": age,
      "gender": gender,
      "fitnessLevel": fitnessLevel,
      "equipment": equipment,
      "goal": goal,
      "weight": weight,
      "height": height,
      "activeDaysPerWeek": activeDaysPerWeek,
      "sessionLengthMinutes": sessionLengthMinutes,
      "restDays": restDays,
      "primaryGoal": primaryGoal,
      "trainingYears": trainingYears,
      "weightUnit": weightUnit
    ])
  }

  public var firstName: GraphQLNullable<String> {
    get { __data["firstName"] }
    set { __data["firstName"] = newValue }
  }

  public var lastName: GraphQLNullable<String> {
    get { __data["lastName"] }
    set { __data["lastName"] = newValue }
  }

  public var username: GraphQLNullable<String> {
    get { __data["username"] }
    set { __data["username"] = newValue }
  }

  public var email: GraphQLNullable<String> {
    get { __data["email"] }
    set { __data["email"] = newValue }
  }

  public var age: GraphQLNullable<Int> {
    get { __data["age"] }
    set { __data["age"] = newValue }
  }

  public var gender: GraphQLNullable<GraphQLEnum<WodAiAPI.Gender>> {
    get { __data["gender"] }
    set { __data["gender"] = newValue }
  }

  public var fitnessLevel: GraphQLNullable<GraphQLEnum<WodAiAPI.FitnessLevel>> {
    get { __data["fitnessLevel"] }
    set { __data["fitnessLevel"] = newValue }
  }

  public var equipment: GraphQLNullable<[GraphQLEnum<WodAiAPI.FitnessEquipment>]> {
    get { __data["equipment"] }
    set { __data["equipment"] = newValue }
  }

  public var goal: GraphQLNullable<String> {
    get { __data["goal"] }
    set { __data["goal"] = newValue }
  }

  public var weight: GraphQLNullable<Int> {
    get { __data["weight"] }
    set { __data["weight"] = newValue }
  }

  public var height: GraphQLNullable<Int> {
    get { __data["height"] }
    set { __data["height"] = newValue }
  }

  public var activeDaysPerWeek: GraphQLNullable<Int> {
    get { __data["activeDaysPerWeek"] }
    set { __data["activeDaysPerWeek"] = newValue }
  }

  public var sessionLengthMinutes: GraphQLNullable<Int> {
    get { __data["sessionLengthMinutes"] }
    set { __data["sessionLengthMinutes"] = newValue }
  }

  public var restDays: GraphQLNullable<[GraphQLEnum<WodAiAPI.RestDay>]> {
    get { __data["restDays"] }
    set { __data["restDays"] = newValue }
  }

  public var primaryGoal: GraphQLNullable<GraphQLEnum<WodAiAPI.TrainingGoal>> {
    get { __data["primaryGoal"] }
    set { __data["primaryGoal"] = newValue }
  }

  public var trainingYears: GraphQLNullable<Int> {
    get { __data["trainingYears"] }
    set { __data["trainingYears"] = newValue }
  }

  public var weightUnit: GraphQLNullable<GraphQLEnum<WodAiAPI.WeightUnit>> {
    get { __data["weightUnit"] }
    set { __data["weightUnit"] = newValue }
  }
}
