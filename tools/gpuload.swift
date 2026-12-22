// Keep the GPU busy with a Metal compute loop and print throughput once a second.
// Usage: gpuload [seconds=30]   (build: swiftc -O gpuload.swift -o gpuload)
// Throughput (G FMA/s) scales with GPU frequency, so it is a second check on the 750 MHz cap.
import Metal
import Foundation

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "30") ?? 30
guard let dev = MTLCreateSystemDefaultDevice(), let q = dev.makeCommandQueue() else {
    print("no Metal device"); exit(1)
}
let src = """
#include <metal_stdlib>
using namespace metal;
kernel void burn(device float *out [[buffer(0)]], uint id [[thread_position_in_grid]]) {
    float a = float(id) * 1e-6f, b = 1.0001f, c = 0.9999f, d = 0.5f;
    for (int i = 0; i < 4096; ++i) {          // 4 FMA per iteration
        a = fma(a, b, c); b = fma(b, c, d); c = fma(c, d, a); d = fma(d, a, b);
    }
    out[id] = a + b + c + d;
}
"""
let lib = try! dev.makeLibrary(source: src, options: nil)
let pipe = try! dev.makeComputePipelineState(function: lib.makeFunction(name: "burn")!)
let threads = 1 << 18
let buf = dev.makeBuffer(length: threads * 4, options: .storageModePrivate)!
let fmaPerDispatch = Double(threads) * 4096 * 4
print("GPU: \(dev.name)   \(Int(seconds)) s")
let start = Date(); var tick = start; var done = 0.0
while Date().timeIntervalSince(start) < seconds {
    let cb = q.makeCommandBuffer()!, enc = cb.makeComputeCommandEncoder()!
    enc.setComputePipelineState(pipe); enc.setBuffer(buf, offset: 0, index: 0)
    enc.dispatchThreads(MTLSize(width: threads, height: 1, depth: 1),
                        threadsPerThreadgroup: MTLSize(width: pipe.maxTotalThreadsPerThreadgroup, height: 1, depth: 1))
    enc.endEncoding(); cb.commit(); cb.waitUntilCompleted()
    done += fmaPerDispatch
    let now = Date(), dt = now.timeIntervalSince(tick)
    if dt >= 1 {
        print(String(format: "%5.1f s  %7.1f G FMA/s", now.timeIntervalSince(start), done / dt / 1e9))
        tick = now; done = 0
    }
}
