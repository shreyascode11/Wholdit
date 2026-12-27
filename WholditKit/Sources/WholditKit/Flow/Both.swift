/// Runs two things at the same time and waits for both. Cancelling the caller cancels them.
/// Not `async let`: on macOS 15 that ended the whole app while it checked a file (see FINDINGS.md).
func both<A: Sendable, B: Sendable>(_ a: @escaping @Sendable () async -> A, _ b: @escaping @Sendable () async -> B) async -> (A, B) {
    let first = Task { await a() }, second = Task { await b() }
    return await withTaskCancellationHandler { (await first.value, await second.value) } onCancel: { first.cancel(); second.cancel() }
}
