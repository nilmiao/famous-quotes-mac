// 逐像素比较两个目录里的同名 PNG，用来做界面改动的回归检查。
// 用法：swift scripts/pixdiff.swift <基线目录> <待测目录> [容差 0-255，默认 0]
// 典型流程：改代码前 `FamousPeople --snapshot dist/baseline <人物 id...>`，改完再出一套，然后比对。
// 同一份代码重复渲染是逐像素一致的，所以容差 0 下的任何差异都是改动带来的。
// 每个文件输出：不同像素占比、最大通道差。任何文件缺失、尺寸不同或超出容差，退出码 1。
import AppKit

let args = CommandLine.arguments
guard args.count >= 3 else { print("用法: swift pixdiff.swift <基线目录> <待测目录> [容差]"); exit(2) }
let tolerance = args.count > 3 ? Int(args[3]) ?? 0 : 0
let fm = FileManager.default
let names = ((try? fm.contentsOfDirectory(atPath: args[1])) ?? []).filter { $0.hasSuffix(".png") }.sorted()
guard !names.isEmpty else { print("基线目录里没有 PNG"); exit(2) }

func pixels(_ path: String) -> (w: Int, h: Int, data: [UInt8])? {
    guard let image = NSImage(contentsOfFile: path),
          let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let w = cg.width, h = cg.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    guard let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    return (w, h, data)
}

var failed = 0
for name in names {
    guard let a = pixels(args[1] + "/" + name) else { print("读不了基线 \(name)"); failed += 1; continue }
    guard let b = pixels(args[2] + "/" + name) else { print("缺失  \(name)"); failed += 1; continue }
    guard a.w == b.w, a.h == b.h else { print("尺寸变了 \(name): \(a.w)x\(a.h) -> \(b.w)x\(b.h)"); failed += 1; continue }
    var different = 0, maxDelta = 0
    for i in stride(from: 0, to: a.data.count, by: 4) {
        let d = max(abs(Int(a.data[i]) - Int(b.data[i])), abs(Int(a.data[i + 1]) - Int(b.data[i + 1])),
                    abs(Int(a.data[i + 2]) - Int(b.data[i + 2])))
        if d > tolerance { different += 1 }
        maxDelta = max(maxDelta, d)
    }
    let ratio = Double(different) / Double(a.w * a.h) * 100
    if different > 0 { failed += 1 }
    print(String(format: "%@  %@  不同像素 %.3f%%  最大差 %d", different == 0 ? "一致" : "不同", name, ratio, maxDelta))
}
print(failed == 0 ? "全部一致（\(names.count) 张，容差 \(tolerance)）" : "有 \(failed) 张不一致或缺失")
exit(failed == 0 ? 0 : 1)
