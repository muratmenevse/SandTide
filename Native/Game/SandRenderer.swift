import MetalKit

// Transparent Metal surface above the wheel. One instanced draw for every occupied cell.
final class SandRenderer {
    private let pipeline: MTLRenderPipelineState
    private let queue: MTLCommandQueue
    private let buffers: [MTLBuffer]
    private var index = 0
    private static let frameCount = 3
    private let slots = DispatchSemaphore(value:frameCount)
    private enum ResourceError: Error {case allocationFailed}
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Out { float4 position [[position]]; float2 local; half3 color; };
    vertex Out grain(uint v [[vertex_id]], uint i [[instance_id]],
                     device const float4 *cells [[buffer(0)]],constant float4 &params [[buffer(1)]]) {
        float2 q = float2((v&1)?1:-1,(v&2)?1:-1);
        float4 g = cells[i];
        float2 p = (g.xy+q*(0.91*params.w))*params.z;
        float2 r = float2(p.x*params.x-p.y*params.y,p.x*params.y+p.y*params.x);
        half3 tint = g.w<1.5 ? half3(.255,.73,1.) : g.w<2.5 ? half3(1.,.322,.522) :
                     g.w<3.5 ? half3(1.,.74,.18) : g.w<4.5 ? half3(.14,.89,.61) : half3(.64,.43,1.);
        return {float4(r.x/164.,-r.y/164.,0,1),q,tint+half(g.z)};
    }
    fragment half4 shade(Out in [[stage_in]]) {
        float rr=dot(in.local,in.local);
        if(rr>1.26)discard_fragment();
        half light=half(.045*(-in.local.y-in.local.x*.45)-.05*rr);
        return half4(in.color+light,1.);
    }
    """
    init(device:MTLDevice) throws {
        let lib = try device.makeLibrary(source:Self.shader,options:nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = lib.makeFunction(name:"grain")
        desc.fragmentFunction = lib.makeFunction(name:"shade")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try device.makeRenderPipelineState(descriptor:desc)
        guard let queue = device.makeCommandQueue() else {throw ResourceError.allocationFailed}
        self.queue = queue
        let length = Level.n * Level.n * MemoryLayout<SIMD4<Float>>.stride
        buffers = try (0..<Self.frameCount).map { _ in
            guard let buffer = device.makeBuffer(length:length,options:.storageModeShared) else {
                throw ResourceError.allocationFailed
            }
            return buffer
        }
    }
    func draw(_ view: MTKView,_ g: Level) {
        guard slots.wait(timeout:.now()) == .success else {return}
        guard let drawable = view.currentDrawable,let pass = view.currentRenderPassDescriptor,
              let command = queue.makeCommandBuffer(),let enc = command.makeRenderCommandEncoder(descriptor:pass) else {
            slots.signal()
            return
        }
        let buffer = buffers[index];index = (index+1)%buffers.count
        let data = buffer.contents().assumingMemoryBound(to:SIMD4<Float>.self)
        let u = unit(g.rotation), up = -Int(u.y.rounded())-Level.n*Int(u.x.rounded())
        var count = 0
        var glow = g.released.map { 0.23*sin(Float.pi*clamp((g.time-$0)/0.55)) }
        // Sand behind a wall breathes while one of its sleeping elephants is out.
        let out = g.docked.compactMap{$0?.color}+g.belt.map(\.side)+g.stage.compactMap{$0?.side}
        let sleeping = Set(out.filter{g.asleep($0)})
        let breath = 0.12+0.10*sin(g.time*3.2)
        for s in g.colors.indices where g.released[s]<0 && sleeping.contains(g.colors[s]) {glow[s] += breath}
        for i in g.cells.indices where g.cells[i]>0 {
            let p = Level.point(i)
            let light = (Float(g.cells[i])/255-0.5)*g.t.shade+(g.cells[i+up]==0 ? g.t.highlight : 0)
            let region = Int(g.region[i])-1
            let color = g.colors[region]
            data[count] = SIMD4(p.x,p.y,light+g.accents[i]+glow[region],Float(color+1));count += 1
        }
        var params = SIMD4<Float>(u.x,u.y,(g.t.sandSpan+18)/126,g.t.grainScale)
        enc.setRenderPipelineState(pipeline)
        enc.setVertexBuffer(buffer,offset:0,index:0)
        enc.setVertexBytes(&params,length:16,index:1)
        if count>0 {enc.drawPrimitives(type:.triangleStrip,vertexStart:0,vertexCount:4,instanceCount:count)}
        enc.endEncoding()
        command.addCompletedHandler { [slots] _ in slots.signal() }
        command.present(drawable);command.commit()
    }
}
