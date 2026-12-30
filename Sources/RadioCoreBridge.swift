import RadioCore

// The stream model moved to RadioCore (StreamModel.swift). An unqualified
// `Stream` from here on would be ambiguous between RadioCore.Stream and the
// legacy Foundation.Stream class — same-module declarations win over
// imports, so this one alias keeps every existing call site in the app
// target writing plain `Stream`. (The iOS test target hit the identical
// collision: see the `Radio.Stream` type-position rule in ios/RadioTests.)
typealias Stream = RadioCore.Stream
