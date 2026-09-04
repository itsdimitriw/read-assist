// Read-only Books structure probe: roles, ownership and hit-test results only. No text or titles.
import AppKit
import ApplicationServices
func attr(_ e: AXUIElement,_ name: String) -> CFTypeRef? {
    var value: CFTypeRef?; guard AXUIElementCopyAttributeValue(e,name as CFString,&value) == .success else { return nil }; return value
}
func elements(_ value: CFTypeRef?) -> [AXUIElement] {
    guard let value else { return [] }
    if CFGetTypeID(value) == AXUIElementGetTypeID() { return [value as! AXUIElement] }
    return value as? [AXUIElement] ?? []
}
func rect(_ e: AXUIElement) -> CGRect? {
    guard let p=attr(e,"AXPosition"), CFGetTypeID(p)==AXValueGetTypeID(), let s=attr(e,"AXSize"),CFGetTypeID(s)==AXValueGetTypeID() else {return nil}
    var point=CGPoint.zero,size=CGSize.zero
    guard AXValueGetValue(p as! AXValue,.cgPoint,&point), AXValueGetValue(s as! AXValue,.cgSize,&size) else { return nil }
    return CGRect(origin:point,size:size)
}
guard AXIsProcessTrusted(),let books=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.iBooksX").first else {print("Books or probe permission unavailable");exit(1)}
let root=AXUIElementCreateApplication(books.processIdentifier)
AXUIElementSetMessagingTimeout(root,0.2)
var queue=elements(attr(root,"AXWindows")),seen:[AXUIElement]=[],roles:[String:Int]=[:],hits:[[String:Any]]=[]
let deadline=Date().addingTimeInterval(8)
while !queue.isEmpty && seen.count<350 && Date()<deadline {
    let e=queue.removeFirst()
    if seen.contains(where:{CFEqual($0,e)}) { continue };seen.append(e)
    let role=attr(e,"AXRole") as? String ?? "unknown"
    roles[role,default:0] += 1
    if ["AXWindow","AXWebArea","AXTextArea"].contains(role),let frame=rect(e),frame.width>50,frame.height>12,hits.count<16 {
        let point=CGPoint(x:frame.minX+min(60,frame.width/2),y:frame.minY+min(12,frame.height/2))
        var hit:AXUIElement?;let error=AXUIElementCopyElementAtPosition(root,Float(point.x),Float(point.y),&hit)
        var row:[String:Any]=["sourceRole":role,"width":frame.width,"height":frame.height,"hitError":error.rawValue]
        if let hit {
            var pid:pid_t=0;AXUIElementGetPid(hit,&pid)
            row["hitRole"]=attr(hit,"AXRole") as? String ?? "unknown"
            row["sourceOrigin"]=[frame.minX,frame.minY]
            if role == "AXWindow" {
                var grid:[[String:Any]]=[]
                for dx in [0.25,0.5,0.75] {
                    var middle:AXUIElement?
                    let code=AXUIElementCopyElementAtPosition(root,Float(frame.minX+frame.width*dx),Float(frame.midY),&middle)
                    var item:[String:Any]=["error":code.rawValue]
                    if let middle {
                        item["role"]=attr(middle,"AXRole") as? String ?? "unknown"
                        var parent=middle,chain:[String]=[]
                        for _ in 0..<6 {chain.append(attr(parent,"AXRole") as? String ?? "unknown");guard let next=elements(attr(parent,"AXParent")).first else {break};parent=next}
                        item["parents"]=chain
                    };grid.append(item)
                }
                row["interiorHits"]=grid
            }
            row["hitOwnedByBooks"]=pid==books.processIdentifier
            var ancestors:[String]=[],parent=hit
            for _ in 0..<4 {
                ancestors.append(attr(parent,"AXRole") as? String ?? "unknown")
                guard let next=elements(attr(parent,"AXParent")).first else {break};parent=next
            }
            row["hitAncestors"]=ancestors
        }
        hits.append(row)
    }
    queue += elements(attr(e,"AXChildren"))+elements(attr(e,"AXContents"))+elements(attr(e,"AXChildrenInNavigationOrder"))
}
let report:[String:Any]=["nodes":seen.count,"roles":roles,"hits":hits,"focusedRole":elements(attr(root,"AXFocusedUIElement")).first.flatMap{attr($0,"AXRole") as? String} ?? "unavailable"]
print(String(decoding:try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]),as:UTF8.self))
