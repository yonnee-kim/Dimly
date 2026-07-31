import AppKit

// 파일명이 main.swift여야 최상위 코드가 허용된다.
let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.run()
