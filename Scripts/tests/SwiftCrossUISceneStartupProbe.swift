// Compile this probe alongside the pinned SwiftCrossUI _App.swift. The scene and
// backend below are test doubles. The runner compiles each exact _App.swift variant.
import Foundation

struct EnvironmentValues {
    var active = false
    init(backend: some BaseAppBackend) {}
}

struct Cancellable {}

@MainActor final class ChangeSignal {
    func observeAsUIUpdater(backend: some BaseAppBackend, _ action: @escaping @MainActor () -> Void) -> Cancellable {
        Cancellable()
    }
}

@MainActor protocol ObservableProperty { var didChange: ChangeSignal { get } }
@MainActor func forEachField<Value>(of value: Value, _ body: (String, Any.Type, Any) -> Void) {}
@MainActor protocol ModelObserver {}
extension ModelObserver {
    func observe<Result>(with backend: some BaseAppBackend, _ body: () -> Result) -> Result { body() }
}

@MainActor struct DynamicPropertyUpdater<Value> {
    init(for value: Value) {}
    func update(_ value: Value, with environment: EnvironmentValues, previousValue: Value?) {}
}

struct Commands { func resolve() {} }
struct Preferences { let commands = Commands() }
struct NodeResult { let preferences = Preferences() }
enum BackendFeatures {
    @MainActor protocol ApplicationMenus {
        func setApplicationMenu(_ commands: Void, environment: EnvironmentValues)
    }
}

@MainActor protocol BaseAppBackend: AnyObject {
    func runMainLoop(_ callback: @escaping @MainActor () -> Void)
    func computeRootEnvironment(defaultEnvironment: EnvironmentValues) -> EnvironmentValues
    func setRootEnvironmentChangeHandler(to action: @escaping @Sendable @MainActor () -> Void)
}

@MainActor protocol TestScene {
    associatedtype Node: TestSceneNode where Node.Scene == Self
}
@MainActor protocol TestSceneNode: AnyObject {
    associatedtype Scene: TestScene
    init(from body: Scene, backend: some BaseAppBackend, environment: EnvironmentValues)
    func updateNode(_ body: Scene?, environment: EnvironmentValues) -> NodeResult
    func update(backend: some BaseAppBackend, environment: EnvironmentValues)
}
@MainActor protocol App {
    associatedtype Backend: BaseAppBackend
    associatedtype Body: TestScene
    var body: Body { get }
}

@MainActor final class StartupBackend: BaseAppBackend {
    private var handler: (@Sendable @MainActor () -> Void)?
    private var active = false
    var initialEvents: [Bool] = []
    var updates: [Bool] = []
    var inInitialUpdate = false

    func runMainLoop(_ callback: @escaping @MainActor () -> Void) { callback() }
    func computeRootEnvironment(defaultEnvironment: EnvironmentValues) -> EnvironmentValues {
        var result = defaultEnvironment
        result.active = active
        return result
    }
    func setRootEnvironmentChangeHandler(to action: @escaping @Sendable @MainActor () -> Void) { handler = action }
    func emit(_ state: Bool) {
        active = state
        handler?()
    }
}

struct StartupScene: TestScene {
    final class Node: TestSceneNode {
        typealias Scene = StartupScene
        init(from body: Scene, backend: some BaseAppBackend, environment: EnvironmentValues) {}
        func updateNode(_ body: Scene?, environment: EnvironmentValues) -> NodeResult { NodeResult() }
        func update(backend: some BaseAppBackend, environment: EnvironmentValues) {
            let backend = backend as! StartupBackend
            precondition(!backend.inInitialUpdate, "Reentrant initial graph update")
            backend.updates.append(environment.active)
            if backend.updates.count == 1 {
                backend.inInitialUpdate = true
                for state in backend.initialEvents { backend.emit(state) }
                backend.inInitialUpdate = false
            }
        }
    }
}
struct StartupApp: App {
    typealias Backend = StartupBackend
    var body: StartupScene { StartupScene() }
}

@main struct StartupProbe {
    @MainActor static func main() {
        let test = CommandLine.arguments.dropFirst().first ?? "activation"
        let backend = StartupBackend()
        var expected: [Bool]
        switch test {
        case "activation":
            backend.initialEvents = [true]
            expected = [false, true]
        case "coalescing":
            backend.initialEvents = [true, false]
            expected = [false, false]
        case "no-event":
            expected = [false]
        default:
            fatalError("Unexpected probe name")
        }
        let app = _App(StartupApp(), backend: backend)
        app.run()
        guard backend.updates == expected else {
            print("FAIL \(test): expected \(expected), observed \(backend.updates)")
            exit(1)
        }
        backend.emit(false)
        expected.append(false)
        precondition(backend.updates == expected, "Deactivation was not processed synchronously")
        backend.emit(true)
        expected.append(true)
        precondition(backend.updates == expected, "Reactivation was not processed synchronously")
        print("PASS \(test): \(backend.updates)")
    }
}
