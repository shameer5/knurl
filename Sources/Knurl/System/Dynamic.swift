import Foundation

/// Runtime lookup into Apple's private frameworks.
/// Resolving symbols by name means a symbol that disappears in a future macOS disables one feature
/// instead of stopping the app from launching.
struct DynamicLibrary {
    let handle: UnsafeMutableRawPointer?

    init(_ path: String) {
        handle = dlopen(path, RTLD_NOW)
    }

    func symbol<T>(_ name: String) -> T? {
        guard let handle, let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: T.self)
    }

    static let multitouch = DynamicLibrary("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport")
}
