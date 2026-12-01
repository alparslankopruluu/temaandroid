import Foundation
import Network

/// Minimal HTTP/1.1 rules for serving one file. Pure, so it is unit-tested without sockets.
enum LoopbackHTTP {
    static let profileContentType = "application/x-apple-aspen-config"

    struct Reply: Equatable {
        let data: Data
        /// `true` only when this reply carries the file body (a GET of the secret path).
        let deliversBody: Bool
    }

    /// `head` is the request up to and including the blank line.
    static func reply(to head: Data, path: String, body: Data, filename: String, contentType: String = profileContentType) -> Reply {
        let requestLine = String(decoding: head, as: UTF8.self).components(separatedBy: "\r\n").first ?? ""
        let parts = requestLine.split(separator: " ")
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1.") else { return Reply(data: status("400 Bad Request"), deliversBody: false) }
        let method = parts[0]
        let target = parts[1].split(separator: "?", maxSplits: 1).first.map(String.init) ?? ""
        guard target == path else { return Reply(data: status("404 Not Found"), deliversBody: false) }
        guard method == "GET" || method == "HEAD" else { return Reply(data: status("405 Method Not Allowed"), deliversBody: false) }
        let headers = [
            "HTTP/1.1 200 OK",
            "Content-Type: \(contentType)",
            "Content-Length: \(body.count)",
            "Content-Disposition: attachment; filename=\"\(filename)\"",
            "Cache-Control: no-store",
            "Connection: close",
            "", "",
        ].joined(separator: "\r\n")
        var data = Data(headers.utf8)
        if method == "GET" { data.append(body) }
        return Reply(data: data, deliversBody: method == "GET")
    }

    static func isComplete(_ head: Data) -> Bool { head.range(of: Data("\r\n\r\n".utf8)) != nil }

    private static func status(_ line: String) -> Data {
        Data("HTTP/1.1 \(line)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
    }
}

protocol ProfileServing: AnyObject, Sendable {
    /// Starts listening on 127.0.0.1 and returns the one URL that serves the file.
    func start() async throws -> URL
    /// Finishes once the body has been sent or the server stopped; `true` when it was delivered.
    func waitUntilServed() async -> Bool
    func stop()
}

/// Serves one file once over loopback, then stops (or stops after `lifetime`).
///
/// Invariant behind `@unchecked Sendable`: every mutable property is read and written only on `queue`.
final class LoopbackProfileServer: ProfileServing, @unchecked Sendable {
    private let body: Data
    private let filename: String
    private let lifetime: TimeInterval
    private let path = "/" + UUID().uuidString.lowercased() + ".mobileconfig"
    private let queue = DispatchQueue(label: "com.screenmotion.icontheme.server")
    private var listener: NWListener?
    private var delivered = false
    private var finished = false
    private var startContinuation: CheckedContinuation<URL, Error>?
    private var waiters: [CheckedContinuation<Bool, Never>] = []

    init(body: Data, filename: String, lifetime: TimeInterval = 120) {
        self.body = body
        self.filename = filename
        self.lifetime = lifetime
    }

    func start() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { self.listen(continuation) }
        }
    }

    func waitUntilServed() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                if self.finished { continuation.resume(returning: self.delivered) } else { self.waiters.append(continuation) }
            }
        }
    }

    func stop() { queue.async { self.finish() } }

    private func listen(_ continuation: CheckedContinuation<URL, Error>) {
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
            let listener = try NWListener(using: parameters)
            self.listener = listener
            startContinuation = continuation
            listener.stateUpdateHandler = { [weak self] state in self?.listenerChanged(state) }
            listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
            listener.start(queue: queue)
            queue.asyncAfter(deadline: .now() + lifetime) { [weak self] in self?.finish() }
        } catch {
            continuation.resume(throwing: error)
        }
    }

    private func listenerChanged(_ state: NWListener.State) {
        switch state {
        case .ready:
            guard let port = listener?.port?.rawValue, let url = URL(string: "http://127.0.0.1:\(port)\(path)") else { return }
            startContinuation?.resume(returning: url)
            startContinuation = nil
        case .failed(let error):
            startContinuation?.resume(throwing: error)
            startContinuation = nil
            finish()
        default: break
        }
    }

    private func accept(_ connection: NWConnection) {
        guard !finished else { connection.cancel(); return }
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var head = buffer
            if let data { head.append(data) }
            if LoopbackHTTP.isComplete(head) || head.count > 16_384 {
                let reply = LoopbackHTTP.reply(to: head, path: self.path, body: self.body, filename: self.filename)
                // Send with FIN, then let the client close first: cancelling with unread bytes resets the socket.
                connection.send(content: reply.data, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] sendError in
                    self?.drain(connection)
                    guard let self, reply.deliversBody, sendError == nil else { return }
                    self.delivered = true
                    self.finish()
                })
            } else if isComplete || error != nil {
                connection.cancel()
            } else {
                self.receive(on: connection, buffer: head)
            }
        }
    }

    private func drain(_ connection: NWConnection, armTimeout: Bool = true) {
        if armTimeout { queue.asyncAfter(deadline: .now() + 5) { connection.cancel() } }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] _, _, isComplete, error in
            if isComplete || error != nil { connection.cancel() } else { self?.drain(connection, armTimeout: false) }
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        listener?.cancel()
        listener = nil
        startContinuation?.resume(throwing: CancellationError())
        startContinuation = nil
        waiters.forEach { $0.resume(returning: delivered) }
        waiters = []
    }
}
