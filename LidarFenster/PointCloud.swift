import ARKit
import SceneKit
import simd

// All mutations happen on the main queue (ARSession.delegateQueue = .main).
// Positions stay in the AR world's coordinate system, not on the screen.
final class PointCloud {
    struct Sample {
        var position: SIMD3<Float>
        var born: TimeInterval
    }

    let node = SCNNode()
    private(set) var samples: [Sample] = []

    func clear() {
        samples.removeAll(keepingCapacity: true)
        node.geometry = nil
    }

    func expire(now: TimeInterval, settings: ScanSettings) {
        if !settings.keepUntilLimit {
            samples.removeAll { now - $0.born > settings.lifetime }
        }
        if samples.count > settings.maxPoints {
            samples.removeFirst(samples.count - settings.maxPoints)
        }
    }

    @discardableResult
    func append(frame: ARFrame, now: TimeInterval, settings: ScanSettings) -> Bool {
        let depthData = settings.smoothing ? frame.smoothedSceneDepth : frame.sceneDepth
        guard let depthData = depthData else { return false }
        let depth = depthData.depthMap
        guard CVPixelBufferGetPixelFormatType(depth) == kCVPixelFormatType_DepthFloat32 else { return false }
        CVPixelBufferLockBaseAddress(depth, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depth, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(depth) else { return false }

        let confidence = depthData.confidenceMap
        if settings.minimumConfidence > 0 && confidence == nil { return false }
        if let confidence = confidence { CVPixelBufferLockBaseAddress(confidence, .readOnly) }
        defer {
            if let confidence = confidence { CVPixelBufferUnlockBaseAddress(confidence, .readOnly) }
        }
        let width = CVPixelBufferGetWidth(depth)
        let height = CVPixelBufferGetHeight(depth)
        let rowBytes = CVPixelBufferGetBytesPerRow(depth)
        let confidenceBase = confidence.flatMap { CVPixelBufferGetBaseAddress($0) }
        let confidenceRowBytes = confidence.map { CVPixelBufferGetBytesPerRow($0) } ?? 0
        if let confidence = confidence {
            guard CVPixelBufferGetWidth(confidence) == width,
                  CVPixelBufferGetHeight(confidence) == height else { return false }
        }
        if settings.minimumConfidence > 0 && confidenceBase == nil { return false }

        let camera = frame.camera
        let sx = Float(width) / Float(camera.imageResolution.width)
        let sy = Float(height) / Float(camera.imageResolution.height)
        let k = camera.intrinsics
        let fx = k.columns.0.x * sx
        let fy = k.columns.1.y * sy
        let cx = k.columns.2.x * sx
        let cy = k.columns.2.y * sy
        let transform = camera.transform

        // Limit incoming density as well as total memory. These are samples from
        // ARKit's depth map, not individual raw laser returns.
        let step = max(1, Int(ceil(sqrt(Double(width * height) / 2500.0))))
        for y in stride(from: 0, to: height, by: step) {
            let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: Float.self)
            for x in stride(from: 0, to: width, by: step) {
                let z = row[x]
                guard z.isFinite, z > 0 else { continue }
                if let confidenceBase = confidenceBase {
                    let quality = confidenceBase.advanced(by: y * confidenceRowBytes + x)
                        .assumingMemoryBound(to: UInt8.self).pointee
                    if Int(quality) < settings.minimumConfidence { continue }
                }
                // ARKit camera looks along -Z; image Y points down, world Y up.
                let local = SIMD4<Float>((Float(x) - cx) * z / fx,
                                         -(Float(y) - cy) * z / fy, -z, 1)
                let localDistance = simd_length(SIMD3<Float>(local.x, local.y, local.z))
                guard localDistance <= settings.range else { continue }
                let world = transform * local
                samples.append(Sample(position: SIMD3(world.x, world.y, world.z), born: now))
            }
        }
        expire(now: now, settings: settings)
        return true
    }

    func render(camera: SIMD3<Float>, now: TimeInterval, settings: ScanSettings) {
        expire(now: now, settings: settings)
        guard !samples.isEmpty else { node.geometry = nil; return }
        var vertices: [SCNVector3] = []
        var colors: [SIMD4<Float>] = []
        vertices.reserveCapacity(samples.count)
        colors.reserveCapacity(samples.count)
        for sample in samples {
            vertices.append(SCNVector3(sample.position.x, sample.position.y, sample.position.z))
            let t = min(1, max(0, simd_distance(camera, sample.position) / settings.range))
            // Near = red, middle = green, far = blue. Recomputed from current camera.
            let rgb: SIMD3<Float>
            if settings.distanceColors {
                rgb = t < 0.5 ? SIMD3(1 - 2 * t, 2 * t, 0) : SIMD3(0, 2 - 2 * t, 2 * t - 1)
            } else {
                rgb = SIMD3(settings.red, settings.green, settings.blue)
            }
            colors.append(SIMD4(rgb.x, rgb.y, rgb.z, 1))
        }
        let colorData = colors.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSource = SCNGeometrySource(data: colorData, semantic: .color,
            vectorCount: colors.count, usesFloatComponents: true, componentsPerVector: 4,
            bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
            dataStride: MemoryLayout<SIMD4<Float>>.stride)
        let indices = (0..<vertices.count).map { Int32($0) }
        let element = SCNGeometryElement(indices: indices, primitiveType: .point)
        let size: CGFloat = [1.5, 3.0, 5.0][settings.sizeIndex]
        element.pointSize = size
        element.minimumPointScreenSpaceRadius = size / 2
        element.maximumPointScreenSpaceRadius = size / 2
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), colorSource], elements: [element])
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = UIColor.white
        material.readsFromDepthBuffer = true
        material.writesToDepthBuffer = true
        geometry.materials = [material]
        node.geometry = geometry
    }
}
