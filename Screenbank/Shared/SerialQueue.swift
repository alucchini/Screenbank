/// Exécute des opérations asynchrones dans l'ordre où elles sont demandées.
final class SerialQueue {
    private var last: Task<Void, Never>?

    func run(_ operation: @escaping @MainActor () async -> Void) {
        let previous = last
        last = Task {
            await previous?.value
            await operation()
        }
    }
}
