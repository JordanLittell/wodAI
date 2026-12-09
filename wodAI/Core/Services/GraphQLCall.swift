//
//  GraphQLCall.swift
//  wodAI
//
//  async/await over the shared Apollo client for the injectable APIs (feed,
//  profile): the data, or the server's first error with its
//  `extensions.code`, reported to Sentry either way.
//

import Apollo
import ApolloAPI
import Foundation

struct GraphQLCallError: LocalizedError, Equatable {
    /// The server's message, written for the athlete.
    let message: String
    /// `extensions.code` (e.g. "USERNAME_TAKEN"), when the server sent one.
    let code: String?

    var errorDescription: String? { message }
}

enum GraphQLCall {
    static func fetch<Query: GraphQLQuery>(_ query: Query, operation: String) async throws -> Query.Data {
        try await withCheckedThrowingContinuation { continuation in
            Network.shared.client.fetch(query: query, cachePolicy: .fetchIgnoringCacheCompletely) { result in
                continuation.resume(with: unwrap(result, operation: operation))
            }
        }
    }

    static func perform<Mutation: GraphQLMutation>(_ mutation: Mutation, operation: String) async throws -> Mutation.Data {
        try await withCheckedThrowingContinuation { continuation in
            Network.shared.client.perform(mutation: mutation) { result in
                continuation.resume(with: unwrap(result, operation: operation))
            }
        }
    }

    private static func unwrap<Data>(_ result: Result<GraphQLResult<Data>, Error>, operation: String) -> Result<Data, Error> {
        switch result {
        case let .success(graphQLResult):
            if let errors = graphQLResult.errors, let first = errors.first {
                let messages = errors.compactMap(\.message).joined(separator: "; ")
                TelemetryService.captureGraphQLErrors(messages: messages, operation: operation)
                return .failure(GraphQLCallError(
                    message: first.message ?? messages,
                    code: first.extensions?["code"] as? String
                ))
            }
            guard let data = graphQLResult.data else {
                return .failure(GraphQLCallError(message: "Something went wrong. Please try again.", code: nil))
            }
            return .success(data)
        case let .failure(error):
            TelemetryService.captureError(error, tags: ["operation": operation])
            return .failure(error)
        }
    }
}
