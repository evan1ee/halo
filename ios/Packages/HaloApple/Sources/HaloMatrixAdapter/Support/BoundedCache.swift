/// What was read from an event, by its ID. When full it forgets the older half, so a long session can't grow it forever.
struct BoundedCache<Value> {
    private var entries: [String: Value] = [:]
    private var order: [String] = []
    private let capacity: Int

    init(capacity: Int) { self.capacity = capacity }

    subscript(key: String) -> Value? { entries[key] }

    mutating func insert(_ value: Value, for key: String) {
        if entries.updateValue(value, forKey: key) == nil { order.append(key) }
        guard order.count > capacity else { return }
        let dropped = order.prefix(order.count - capacity / 2)
        for key in dropped { entries.removeValue(forKey: key) }
        order.removeFirst(dropped.count)
    }

    mutating func removeAll() {
        entries = [:]
        order = []
    }
}
