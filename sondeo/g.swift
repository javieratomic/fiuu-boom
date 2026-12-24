import Metal
import Foundation
func ahora() -> Double { return Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }
let t0 = ahora()
guard let d = MTLCreateSystemDefaultDevice() else { print("sin GPU"); exit(0) }
let t1 = ahora()
let cab = "#include <metal_stdlib>\nusing namespace metal;\n"
let NP = 25000, NB = 50000, P = 4001
func inv16(_ p: Int) -> Int { var x = p; for _ in 0..<5 { x = x &* (2 - p &* x) }; return x & 0xffff }
let INV = inv16(P)
var r = SystemRandomNumberGenerator()
func plegada(_ tipo: String, _ cuerpo: String, _ u: Int) -> String {
  var s = cab + "kernel void k(device ushort2 *a [[buffer(0)]], constant short4 *t [[buffer(1)]], constant int *q [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
  s += " int p = q[0]; short pi = q[1]; float pf = p, fi = 1.0f / pf; uint n = q[2]; \(tipo) v = \(tipo)(a[i].x), z = \(tipo)(a[i].y);\n for (uint j = 0; j < n; j += \(u)) {\n"
  for x in 0..<u { s += "  { short4 c = t[j + \(x)]; " + cuerpo + " }\n" }
  s += " }\n int vv = int(v) % p, zz = int(z) % p; a[i] = ushort2(vv < 0 ? vv + p : vv, zz < 0 ? zz + p : zz);\n}\n"
  return s
}
let c16 = "int w = int(z) * z + int(v) * c.x; short m = short(w) * pi; v = short((w - int(m) * short(p)) >> 16) + c.y; w = int(v) * v + int(z) * c.z; m = short(w) * pi; z = short((w - int(m) * short(p)) >> 16) + c.w;"
let c32 = "int w = z * z + v * c.x; int m = short(short(w) * pi); v = ((w - m * p) >> 16) + c.y; w = v * v + z * c.z; m = short(short(w) * pi); z = ((w - m * p) >> 16) + c.w;"
let c16b = "int w = int(z) * z + int(v) * c.x; short m = as_type<short2>(w).x * pi; v = as_type<short2>(w - int(m) * short(p)).y + c.y; w = int(v) * v + int(z) * c.z; m = as_type<short2>(w).x * pi; z = as_type<short2>(w - int(m) * short(p)).y + c.w;"
let c32b = "int w = z * z + (v * c.x + (int(c.y) << 16)); v = (w - short(short(w) * pi) * p) >> 16; w = v * v + (z * c.z + (int(c.w) << 16)); z = (w - short(short(w) * pi) * p) >> 16;"
let chf = "float w = fma(z, z, fma(v, float(c.x), float(c.y))); v = fma(-rint(w * fi), pf, w); w = fma(v, v, fma(z, float(c.z), float(c.w))); z = fma(-rint(w * fi), pf, w);"
let cfl = "float w = fma(z, z, fma(v, float(c.x), float(c.y))); v = fma(-rint(w * fi), pf, w); w = fma(v, v, fma(z, float(c.z), float(c.w))); z = fma(-rint(w * fi), pf, w);"
func mitades(_ s: String) -> String { return s.replacingOccurrences(of: "constant short4 *t", with: "constant half4 *t").replacingOccurrences(of: "{ short4 c", with: "{ half4 c") }
func conInt2(_ s: String) -> String { return s.replacingOccurrences(of: "constant short4 *t", with: "constant int4 *t").replacingOccurrences(of: "{ short4 c", with: "{ int4 c") }
func binaria(_ cuerpo: String, _ u: Int) -> String {
  var s = cab + "kernel void k(device ushort2 *a [[buffer(0)]], constant ushort4 *t [[buffer(1)]], constant int *q [[buffer(2)]], uint i [[thread_position_in_grid]]) {\n"
  s += " uint n = q[2]; ushort x = a[i].x, y = a[i].y;\n for (uint j = 0; j < n; j += \(u)) {\n"
  for x in 0..<u { s += "  { ushort4 c = t[j + \(x)]; " + cuerpo + " }\n" }
  return s + " }\n a[i] = ushort2(x & 4095, y & 4095);\n}\n"
}
let bSel = "ushort m = y * (short(c.x) < 0 ? y : c.x) + c.y; x = short(c.y) < 0 ? x ^ m : x + m; m = x * (short(c.z) < 0 ? x : c.z) + c.w; y = short(c.w) < 0 ? y ^ m : y + m;"
let bUno = "ushort m = y * (short(c.x) < 0 ? y : c.x) + c.y; x = (x | m) + select(ushort(x & m), ushort(-(x & m)), short(c.y) < 0); m = x * (short(c.z) < 0 ? x : c.z) + c.w; y = (y | m) + select(ushort(y & m), ushort(-(y & m)), short(c.w) < 0);"
let b32 = "uint m = Y * (short(c.x) < 0 ? Y : uint(c.x)) + c.y; X = short(c.y) < 0 ? X ^ m : X + m; m = X * (short(c.z) < 0 ? X : uint(c.z)) + c.w; Y = short(c.w) < 0 ? Y ^ m : Y + m;"
let bMad = "ushort m = y * (short(c.x) < 0 ? y : c.x) + c.y; x = x + m - (x & m) * ((c.y >> 15) << 1); m = x * (short(c.z) < 0 ? x : c.z) + c.w; y = y + m - (y & m) * ((c.w >> 15) << 1);"
var bCas = "switch (((c.x >> 15) << 3) | ((c.y >> 15) << 2) | ((c.z >> 15) << 1) | (c.w >> 15)) {\n"
for f in 0..<16 {
  let a = (f & 8) != 0 ? "y * y" : "y * c.x", b = (f & 2) != 0 ? "x * x" : "x * c.z"
  bCas += "   case \(f): x \((f & 4) != 0 ? "^=" : "+=") ushort(\(a) + c.y); y \((f & 1) != 0 ? "^=" : "+=") ushort(\(b) + c.w); break;\n"
}
bCas += "  }"
var pasos = [Int16](repeating: 0, count: NP * 2)
for i in 0..<NP * 2 { pasos[i] = Int16(Int.random(in: 0..<P, using: &r) - P / 2) }
var bin = [UInt16](repeating: 0, count: NB * 2)
for i in 0..<NB { let l = Bool.random(); bin[2 * i] = l ? UInt16.random(in: 2..<4096) : 0x8000; bin[2 * i + 1] = UInt16.random(in: 0..<4096) | (Bool.random() ? 0x8000 : 0) }
let medios = pasos.map { Float16($0) }
var anchos = [Int32](repeating: 0, count: NP * 2)
for i in 0..<NP { anchos[2 * i] = Int32(pasos[2 * i]); anchos[2 * i + 1] = Int32(pasos[2 * i + 1]) << 16 }
let N = 1 << 18
if CommandLine.arguments.count > 1 { for _ in 0..<ProcessInfo.processInfo.activeProcessorCount { Thread.detachNewThread { var z = 1.0; while true { z = z * 1.0000001 + 1; if z < 0 { print(z) } } } } }
func ref(_ esBin: Bool, _ esFl: Bool, _ i: Int) -> (Int, Int) {
  if esBin {
    var x = i & 4095, y = (i * 7 + i / 4096) & 4095
    for j in 0..<NB { let c = Int(bin[2 * j]), k = Int(bin[2 * j + 1]); if j & 1 == 0 { let m = (y * (c >= 0x8000 ? y : c) + k) & 4095; x = k >= 0x8000 ? x ^ m : (x + m) & 4095 } else { let m = (x * (c >= 0x8000 ? x : c) + k) & 4095; y = k >= 0x8000 ? y ^ m : (y + m) & 4095 } }
    return (x, y)
  }
  var v = (i & 4095) % P, z = ((i * 7 + i / 4096) & 4095) % P
  var ri = 1; for _ in 0..<(esFl ? 0 : P - 2) { ri = ri * (65536 % P) % P }
  for j in 0..<NP { let s = Int(pasos[2 * j]) + P, k = Int(pasos[2 * j + 1]) + P; let w = ((z * z + v * s) % P * ri + k) % P; v = z; z = w }
  return NP & 1 == 0 ? (v, z) : (z, v)
}
print("GPU:", d.name, "crear", t1 - t0, "familia7", d.supportsFamily(.apple7), "vjobs", d.maxThreadsPerThreadgroup)
let cola = d.makeCommandQueue()!
let b32k = binaria(b32, 4).replacingOccurrences(of: "ushort x = a[i].x, y = a[i].y;", with: "uint X = a[i].x, Y = a[i].y;").replacingOccurrences(of: "x & 4095, y & 4095", with: "X & 4095, Y & 4095")
for (nom, src, esBin) in [("p16bx4", plegada("short", c16b, 4), false), ("p16bx8", plegada("short", c16b, 8), false), ("p32bx4", plegada("int", c32b, 4), false), ("pmix4", conInt2(plegada("int", c32b.replacingOccurrences(of: "(int(c.y) << 16)", with: "c.y").replacingOccurrences(of: "(int(c.w) << 16)", with: "c.w"), 4)), false),
  ("pflhx4", mitades(plegada("float", chf, 4)), false), ("pflhx8", mitades(plegada("float", chf, 8)), false), ("bselx4", binaria(bSel, 4), true), ("bselx8", binaria(bSel, 8), true), ("bunox4", binaria(bUno, 4), true), ("b32x4", b32k, true), ("bseldev", binaria(bSel, 4).replacingOccurrences(of: "constant ushort4", with: "const device ushort4"), true)] {
  let a0 = ahora()
  let l = try d.makeLibrary(source: src, options: nil)
  let a1 = ahora()
  let p = try d.makeComputePipelineState(function: l.makeFunction(name: "k")!)
  let a2 = ahora()
  let b = d.makeBuffer(length: N * 4, options: .storageModeShared)!, q = [Int32(P), Int32(Int16(truncatingIfNeeded: INV)), Int32((esBin ? NB : NP) / 2)]
  let tb = esBin ? d.makeBuffer(bytes: bin, length: NB * 4)! : (nom.hasPrefix("pflh") ? d.makeBuffer(bytes: medios, length: NP * 4)! : nom == "pmix4" ? d.makeBuffer(bytes: anchos, length: NP * 8)! : d.makeBuffer(bytes: pasos, length: NP * 4)!)
  let a = b.contents().bindMemory(to: UInt16.self, capacity: N * 2)
  var ts: [String] = []
  var mal = 0
  for g in [p.maxTotalThreadsPerThreadgroup, 256, 64, p.maxTotalThreadsPerThreadgroup] {
    for i in 0..<N { a[2 * i] = UInt16((i & 4095) % (esBin ? 4096 : P)); a[2 * i + 1] = UInt16(((i * 7 + i / 4096) & 4095) % (esBin ? 4096 : P)) }
    let c0 = ahora(), c = cola.makeCommandBuffer()!, e = c.makeComputeCommandEncoder()!
    e.setComputePipelineState(p); e.setBuffer(b, offset: 0, index: 0); e.setBuffer(tb, offset: 0, index: 1); e.setBytes(q, length: 12, index: 2)
    e.dispatchThreadgroups(MTLSize(width: N / g, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: g, height: 1, depth: 1))
    e.endEncoding(); c.commit(); c.waitUntilCompleted()
    ts.append(String(format: "g%d %.4f(%.4f)", g, ahora() - c0, c.gpuEndTime - c.gpuStartTime))
    for i in stride(from: 5, to: N, by: 20011) { let e = ref(esBin, nom.hasPrefix("pfl"), i); if e.0 != Int(a[2 * i]) || e.1 != Int(a[2 * i + 1]) { mal += 1 } }
  }
  print(nom, String(format: "biblioteca %.4f tuberia %.4f", a1 - a0, a2 - a1), ts.joined(separator: " "), "mal", mal)
}
