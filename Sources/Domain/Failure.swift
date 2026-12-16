import Foundation

public struct Failure: LocalizedError {
  public let errorDescription: String?
  public init(_ message: String) { errorDescription = message }
}
