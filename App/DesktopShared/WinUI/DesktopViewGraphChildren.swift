@_spi(Backends) import SwiftCrossUI

extension ViewGraphNodeChildren {
    /// Each backend callback must receive the storage produced by its view's `children` method.
    func requiring<Storage: ViewGraphNodeChildren>(_ type: Storage.Type) -> Storage {
        guard let storage = self as? Storage else {
            fatalError("Expected \(type) view graph children, got \(Swift.type(of: self))")
        }
        return storage
    }
}
