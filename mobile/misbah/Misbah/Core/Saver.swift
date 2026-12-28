import Foundation

/// الحفظ مجمّع: كذا تغيير ورا بعض (مية تسبيحة مثلًا) ينكتبون مرة وحدة وبخيط ثاني، فما تتعطل الحركة.
/// وقبل ما يروح التطبيق للخلفية ينكتب كل اللي باقي
@MainActor
enum Saver {
    private static var jobs: [String: () -> Data?] = [:]
    private static var waiting = false
    private static let queue = DispatchQueue(label: "app.kon.nazm.save", qos: .utility)
    static var changed: ((String) -> Void)?           // المزامنة تسمع من هنا

    static func later<T: Encodable>(_ v: T, _ k: String) {
        jobs[k] = { try? JSONEncoder().encode(v) }; changed?(k)
        guard !waiting else { return }
        waiting = true; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { flush() }
    }
    static func flush(wait: Bool = false) {
        waiting = false; let j = jobs; guard !j.isEmpty || wait else { return }
        jobs = [:]
        let work = { for (k, f) in j { if let d = f() { UserDefaults.standard.set(d, forKey: k) } } }
        if wait { queue.sync(execute: work) } else { queue.async(execute: work) }
    }
}
