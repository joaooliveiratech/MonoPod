final class Memo<Key: Equatable, Value> {
    private var entry: (key: Key, value: Value)?

    func value(for key: Key, compute: () -> Value) -> Value {
        if let entry, entry.key == key {
            return entry.value
        }
        let value = compute()
        entry = (key, value)
        return value
    }
}
