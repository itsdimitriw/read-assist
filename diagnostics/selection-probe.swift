// Read-only compatibility probe. No network, clipboard access, or captured-text logging.
// Usage: swift diagnostics/selection-probe.swift com.apple.iBooksX
import AppKit
import ApplicationServices
import Foundation

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
    return result
}

func elements(_ value: CFTypeRef?) -> [AXUIElement] {
    guard let value else { return [] }
    if CFGetTypeID(value) == AXUIElementGetTypeID() { return [value as! AXUIElement] }
    return (value as? [AnyObject] ?? []).compactMap {
        CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil
    }
}

func names(_ element: AXUIElement, parameterized: Bool = false) -> [String] {
    var result: CFArray?
    if parameterized { _ = AXUIElementCopyParameterizedAttributeNames(element, &result) }
    else { _ = AXUIElementCopyAttributeNames(element, &result) }
    return result as? [String] ?? []
}

func parameter(_ element: AXUIElement, _ name: String, _ value: CFTypeRef) -> CFTypeRef? {
    var result: CFTypeRef?
    guard AXUIElementCopyParameterizedAttributeValue(element, name as CFString, value, &result) == .success else { return nil }
    return result
}

func selectionRange(_ element: AXUIElement) -> CFRange? {
    guard let raw = attribute(element, "AXSelectedTextRange"), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
    let value = raw as! AXValue
    guard AXValueGetType(value) == .cfRange else { return nil }
    var range = CFRange()
    return AXValueGetValue(value, .cfRange, &range) ? range : nil
}

func emit(_ report: [String: Any]) {
    let data = try! JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
    print(String(decoding: data, as: UTF8.self))
}

guard AXIsProcessTrusted() else {
    emit(["status": "permission_required"])
    exit(2)
}
let bundleID = CommandLine.arguments.dropFirst().first ?? "com.apple.iBooksX"
guard ["com.apple.iBooksX", "com.google.Chrome"].contains(bundleID) else { exit(2) }
guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else {
    emit(["status": "app_not_running", "app": bundleID])
    exit(1)
}
let root = AXUIElementCreateApplication(app.processIdentifier)
AXUIElementSetMessagingTimeout(root, 0.25)
// FocusedWindow can remain stale when the user returns to the diagnostic chat.
var queue = elements(attribute(root, "AXFocusedUIElement"))
    + elements(attribute(root, "AXMainWindow"))
    + elements(attribute(root, "AXFocusedWindow"))
    + elements(attribute(root, "AXWindows"))
var seen: [AXUIElement] = []
var observations: [[String: Any]] = []
var candidates: [[String: Any]] = []
let deadline = Date().addingTimeInterval(12)
var roles: [String: Int] = [:]
var readableTextNodes = 0
var largestTextNodeUTF16Count = 0

while !queue.isEmpty && seen.count < 400 && Date() < deadline {
    let element = queue.removeFirst()
    if seen.contains(where: { CFEqual($0, element) }) { continue }
    seen.append(element)
    let role = attribute(element, "AXRole") as? String ?? "unknown"
    roles[role, default: 0] += 1
    let available = names(element)
    let textNames = available.filter { $0.contains("Text") || $0.contains("Range") }
    var selected = attribute(element, "AXSelectedText") as? String ?? ""
    let marker = attribute(element, "AXSelectedTextMarkerRange")
    let parameterNames = names(element, parameterized: true)
    if selected.isEmpty, let marker, parameterNames.contains("AXStringForTextMarkerRange") {
        selected = parameter(element, "AXStringForTextMarkerRange", marker) as? String ?? ""
    }
    if ["AXStaticText", "AXTextArea", "AXWebArea"].contains(role),
       let value = attribute(element, "AXValue") as? String, !value.isEmpty {
        readableTextNodes += 1
        largestTextNodeUTF16Count = max(largestTextNodeUTF16Count, value.utf16.count)
    }
    let range = selectionRange(element)
    if !textNames.isEmpty || !selected.isEmpty {
        var observation: [String: Any] = ["role": role, "attributes": textNames, "selectedUTF16Count": selected.utf16.count]
        if let range { observation["selectionLocation"] = range.location; observation["selectionLength"] = range.length }
        observation["parameterizedAttributes"] = parameterNames
        observation["hasSelectedTextMarkerRange"] = marker != nil
        if observations.count < 35 { observations.append(observation) }
    }
    if !selected.isEmpty || (range?.length ?? 0) > 0 {
        var candidate: [String: Any] = ["role": role, "selectedUTF16Count": selected.utf16.count]
        if let range, range.location >= 0, range.length > 0 {
            let total = (attribute(element, "AXNumberOfCharacters") as? NSNumber)?.intValue
            let start = max(0, range.location - 250)
            let end = min(total ?? (range.location + range.length), range.location + range.length + 250)
            var expanded = CFRange(location: start, length: max(0, end - start))
            var context: String?
            if let value = AXValueCreate(.cfRange, &expanded) {
                context = parameter(element, "AXStringForRange", value) as? String
            }
            var base = start
            if context == nil { context = attribute(element, "AXValue") as? String; base = 0 }
            if let context {
                let text = context as NSString
                let local = NSRange(location: range.location - base, length: range.length)
                if local.location >= 0 && NSMaxRange(local) <= text.length {
                    let extracted = text.substring(with: local)
                    candidate["contextUTF16Count"] = text.length
                    candidate["beforeSelectionCount"] = local.location
                    candidate["afterSelectionCount"] = text.length - NSMaxRange(local)
                    candidate["selectionMatchesContext"] = selected.isEmpty ? false : extracted == selected
                    candidate["selectionExtractedByRange"] = !extracted.isEmpty
                    candidate["automaticContextAvailable"] = local.location > 0 || NSMaxRange(local) < text.length
                }
            }
        }
        candidates.append(candidate)
    }
    let children = elements(attribute(element, "AXChildren"))
        + elements(attribute(element, "AXChildrenInNavigationOrder"))
        + elements(attribute(element, "AXContents"))
    queue.append(contentsOf: children.prefix(400))
}
emit([
    "app": bundleID, "status": "probe_complete", "nodesInspected": seen.count,
    "truncated": !queue.isEmpty, "roles": roles, "observations": observations,
    "selectionCandidates": candidates,
    "readableTextNodes": readableTextNodes,
    "largestTextNodeUTF16Count": largestTextNodeUTF16Count,
    "privacy": "No selected text or surrounding text is included in this report."
])
