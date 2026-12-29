import CryptoKit
import Foundation

public struct KuberaAPIClient: Sendable {
    private let credentials: KuberaCredentials
    private let baseURL: URL
    private let session: URLSession
    private let jsonDecoder: JSONDecoder

    public init(
        credentials: KuberaCredentials,
        baseURL: URL = URL(string: "https://api.kubera.com")!,
        session: URLSession = .shared
    ) {
        self.credentials = credentials
        self.baseURL = baseURL
        self.session = session
        self.jsonDecoder = JSONDecoder()
    }

    public func fetchPortfolioDescriptors() async throws -> [KuberaPortfolioDescriptor] {
        let envelope: KuberaPortfolioListEnvelope = try await request(path: "/api/v3/data/portfolio")
        return envelope.data
    }

    public func fetchPortfolio(id requestedID: String? = nil) async throws -> KuberaPortfolio {
        let portfolioID: String
        if let requestedID, !requestedID.isEmpty {
            portfolioID = requestedID
        } else if let configuredID = credentials.portfolioID, !configuredID.isEmpty {
            portfolioID = configuredID
        } else {
            let descriptors = try await fetchPortfolioDescriptors()
            guard let first = descriptors.first else {
                throw KuberaAPIError.noPortfolio
            }
            portfolioID = first.id
        }

        let envelope: KuberaPortfolioEnvelope = try await request(path: "/api/v3/data/portfolio/\(portfolioID)")
        return envelope.data
    }

    public func fetchNetWorthHistory(portfolioID: String) async throws -> KuberaPortfolioHistory {
        let envelope: KuberaPortfolioHistoryEnvelope = try await request(path: "/api/v3/data/portfolio/\(portfolioID)/history")
        return envelope.data
    }

    public func fetchItemHistory(itemID: String) async throws -> KuberaItemHistory {
        let envelope: KuberaItemHistoryEnvelope = try await request(path: "/api/v3/data/item/\(itemID)/history")
        return envelope.data
    }

    public func request<Response: Decodable>(
        path: String,
        method: String = "GET",
        body: Data? = nil
    ) async throws -> Response {
        let bodyString = body.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let timestamp = String(Int(Date().timeIntervalSince1970.rounded(.down)))
        let signature = KuberaSigner.signature(
            apiKey: credentials.apiKey,
            secret: credentials.secret,
            timestamp: timestamp,
            method: method,
            path: path,
            body: bodyString
        )

        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw KuberaAPIError.invalidURL(path)
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(credentials.apiKey, forHTTPHeaderField: "x-api-token")
        request.setValue(timestamp, forHTTPHeaderField: "x-timestamp")
        request.setValue(signature, forHTTPHeaderField: "x-signature")

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw KuberaAPIError.invalidResponse
        }

        guard 200..<300 ~= httpResponse.statusCode else {
            throw KuberaAPIError.httpStatus(httpResponse.statusCode, String(data: data, encoding: .utf8))
        }

        do {
            return try jsonDecoder.decode(Response.self, from: data)
        } catch let error as DecodingError {
            throw KuberaAPIError.decodingFailed(Self.describe(error))
        }
    }

    private static func describe(_ error: DecodingError) -> String {
        let context: DecodingError.Context
        switch error {
        case .typeMismatch(_, let mismatchContext):
            context = mismatchContext
        case .valueNotFound(_, let valueContext):
            context = valueContext
        case .keyNotFound(_, let keyContext):
            context = keyContext
        case .dataCorrupted(let corruptedContext):
            context = corruptedContext
        @unknown default:
            return "Unknown decode error"
        }

        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        if path.isEmpty {
            return context.debugDescription
        }
        return "\(path): \(context.debugDescription)"
    }
}

public enum KuberaSigner {
    public static func signature(
        apiKey: String,
        secret: String,
        timestamp: String,
        method: String,
        path: String,
        body: String = ""
    ) -> String {
        let payload = apiKey + timestamp + method + path + body
        let key = SymmetricKey(data: Data(secret.utf8))
        let signature = HMAC<SHA256>.authenticationCode(for: Data(payload.utf8), using: key)
        return signature.map { String(format: "%02x", $0) }.joined()
    }
}

public enum KuberaAPIError: LocalizedError, Equatable {
    case invalidURL(String)
    case invalidResponse
    case httpStatus(Int, String?)
    case noPortfolio
    case decodingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let path):
            return "Invalid Kubera API path: \(path)"
        case .invalidResponse:
            return "Kubera returned an invalid response."
        case .httpStatus(let status, let body):
            if status == 401 {
                return "Kubera authentication failed. Check the API key and secret."
            }
            if status == 429 {
                return "Kubera rate limit exceeded. Wait before refreshing widgets again."
            }
            return "Kubera request failed with HTTP \(status): \(body ?? "No response body")"
        case .noPortfolio:
            return "No Kubera portfolio was returned for this account."
        case .decodingFailed(let message):
            return "Kubera response could not be decoded: \(message)"
        }
    }
}
