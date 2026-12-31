import Foundation
import FoundationNetworking
extension URLSession {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        fatalError("仅用于 Linux 类型检查")
    }
}
