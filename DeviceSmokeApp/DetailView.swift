//
//  DetailView.swift
//  DeviceSmokeApp
//
//  Created by PR#16: SceneIR Inspector + Static Preview
//

import SwiftUI
import LottieImport
import SceneIR

struct DetailView: View {
    let result: SmokeRunner.DetailedResult
    @State private var selectedNodeId: String?
    @State private var selectedTab = 0
    @State private var resolvedImages: [String: CGImage] = [:]

    // MARK: - Pipeline Stage Pass Logic
    // A stage is passed only if the pipeline reached at least the next stage (or success)

    /// decode passed if lottie was successfully parsed
    private var decodePassed: Bool {
        result.lottie != nil
    }

    /// lottie_validate passed if decode passed AND we didn't stop at decode or lottie_validate
    private var lottieValidatePassed: Bool {
        decodePassed && result.testResult.stage != .decode && result.testResult.stage != .lottieValidate
    }

    /// compile passed if sceneIR was successfully created
    private var compilePassed: Bool {
        result.sceneIR != nil
    }

    /// sceneir_validate passed only on full success
    private var sceneIRValidatePassed: Bool {
        result.testResult.stage == .success
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            // Tab 1: Inspector
            inspectorTab
                .tabItem {
                    Label("Inspector", systemImage: "list.bullet.indent")
                }
                .tag(0)

            // Tab 2: Preview
            previewTab
                .tabItem {
                    Label("Preview", systemImage: "rectangle.on.rectangle")
                }
                .tag(1)

            // Tab 3: JSON
            jsonTab
                .tabItem {
                    Label("JSON", systemImage: "doc.text")
                }
                .tag(2)
        }
        .navigationTitle(result.testResult.file)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: result.testResult.file) {
            // Load images once per file (not on every SwiftUI update)
            if let sceneIR = result.sceneIR {
                resolvedImages = loadImagesOnce(for: sceneIR)
            }
        }
    }

    // MARK: - Inspector Tab

    private var inspectorTab: some View {
        List {
            // Pipeline Stages
            Section("Pipeline Stages") {
                stageRow("decode", passed: decodePassed)
                stageRow("lottie_validate", passed: lottieValidatePassed)
                stageRow("compile", passed: compilePassed)
                stageRow("sceneir_validate", passed: sceneIRValidatePassed)
            }

            // Error (if any)
            if let category = result.testResult.errorCategory,
               let message = result.testResult.errorMessage {
                Section("Error at \(result.testResult.stage.rawValue)") {
                    Text("\(category): \(message)")
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }

            // Node Tree
            if !result.rootNodes.isEmpty {
                Section("Node Tree (\(result.nodeIndex.count) nodes)") {
                    ForEach(result.rootNodes, id: \.id) { node in
                        NodeTreeRow(
                            node: node,
                            childrenByParent: result.childrenByParent,
                            selectedNodeId: $selectedNodeId,
                            depth: 0
                        )
                    }
                }
            }

            // Selected Node Properties
            if let nodeId = selectedNodeId,
               let node = result.nodeIndex[nodeId] {
                Section("Node: \(node.id)") {
                    nodePropertiesView(node)
                }
            }

            // Render Order
            if let sceneIR = result.sceneIR, !sceneIR.renderOrder.isEmpty {
                Section("Render Order (\(sceneIR.renderOrder.count))") {
                    ForEach(sceneIR.renderOrder, id: \.self) { id in
                        Text(id)
                            .font(.system(.caption, design: .monospaced))
                    }
                }
            }

            // Canvas Info
            if let canvas = result.sceneIR?.canvas {
                Section("Canvas") {
                    HStack {
                        Text("Size")
                        Spacer()
                        Text("\(canvas.width) x \(canvas.height)")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("FPS")
                        Spacer()
                        Text("\(canvas.fps)")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Frames")
                        Spacer()
                        Text("\(canvas.frameCount)")
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    private func stageRow(_ name: String, passed: Bool) -> some View {
        HStack {
            Image(systemName: passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundColor(passed ? .green : .red)
            Text(name)
                .font(.system(.body, design: .monospaced))
        }
    }

    @ViewBuilder
    private func nodePropertiesView(_ node: SceneIRNode) -> some View {
        // Basic info
        propertyRow("id", node.id)
        propertyRow("ty", node.ty.rawValue)
        if let parent = node.parent {
            propertyRow("parent", parent)
        }
        if let name = node.name {
            propertyRow("name", name)
        }

        // Timing
        if let inFrame = node.in {
            propertyRow("in", "\(inFrame)")
        }
        if let out = node.out {
            propertyRow("out", "\(out)")
        }
        if let start = node.start {
            propertyRow("start", "\(start)")
        }

        // Transform
        if let tr = node.tr {
            if let p = tr.p?.v {
                propertyRow("position", "[\(formatFloats(p))]")
            }
            if let s = tr.s?.v {
                propertyRow("scale", "[\(formatFloats(s))]")
            }
            if let r = tr.r?.v {
                propertyRow("rotation", String(format: "%.3f", r))
            }
            if let a = tr.a?.v {
                propertyRow("anchor", "[\(formatFloats(a))]")
            }
            if let o = tr.o?.v {
                propertyRow("opacity", String(format: "%.2f", o))
            }
        }

        // Payload
        if let payload = node.payload {
            switch payload {
            case .image(let img):
                propertyRow("res", img.res)
            case .precomp(let pc):
                propertyRow("ref", pc.ref)
            case .shape:
                propertyRow("type", "shape (fill)")
            }
        }

        // Masks
        if let masks = node.masks, !masks.isEmpty {
            propertyRow("masks", "\(masks.count) mask(s)")
        }

        // Matte
        if let matte = node.matte {
            propertyRow("matte", "\(matte.mode.rawValue) -> \(matte.ref)")
        }
    }

    private func propertyRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(.caption, design: .monospaced))
        }
    }

    private func formatFloats(_ values: [Float]) -> String {
        values.map { String(format: "%.1f", $0) }.joined(separator: ", ")
    }

    // MARK: - Preview Tab

    /// Load all images from SceneIR resources (called once via .task)
    private func loadImagesOnce(for sceneIR: SceneIR) -> [String: CGImage] {
        let resolver = ImageResolver(baseSubdirectory: "RealInputs")
        var resolved: [String: CGImage] = [:]

        guard let images = sceneIR.resources?.images else {
            return resolved
        }

        for (resourceId, resource) in images {
            if let cgImage = resolver.resolveImage(uri: resource.uri) {
                resolved[resourceId] = cgImage
            }
        }

        return resolved
    }

    /// Get resolved images (cached or load synchronously on first access)
    private func getResolvedImages(for sceneIR: SceneIR) -> [String: CGImage] {
        // If already cached via .task, use cached version
        if !resolvedImages.isEmpty {
            return resolvedImages
        }
        // Otherwise load synchronously (first render before .task completes)
        return loadImagesOnce(for: sceneIR)
    }

    private var previewTab: some View {
        GeometryReader { geometry in
            if let sceneIR = result.sceneIR {
                PreviewCanvas(
                    sceneIR: sceneIR,
                    nodeIndex: result.nodeIndex,
                    availableSize: geometry.size,
                    resolvedImages: getResolvedImages(for: sceneIR)
                )
            } else {
                VStack {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundColor(.orange)
                    Text("No SceneIR available")
                        .foregroundColor(.secondary)
                    if result.testResult.stage != .success {
                        Text("Failed at: \(result.testResult.stage.rawValue)")
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // MARK: - JSON Tab

    private var jsonTab: some View {
        ScrollView {
            if let json = result.sceneIRJson {
                Text(json)
                    .font(.system(.caption2, design: .monospaced))
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack {
                    Image(systemName: "doc.text.fill")
                        .font(.largeTitle)
                        .foregroundColor(.secondary)
                    Text("No JSON available")
                        .foregroundColor(.secondary)
                    if let error = result.encodeErrorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            }
        }
    }
}

// MARK: - Node Tree Row

struct NodeTreeRow: View {
    let node: SceneIRNode
    let childrenByParent: [String?: [SceneIRNode]]
    @Binding var selectedNodeId: String?
    let depth: Int

    private var children: [SceneIRNode] {
        childrenByParent[node.id] ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Node row
            Button(action: {
                selectedNodeId = (selectedNodeId == node.id) ? nil : node.id
            }) {
                HStack(spacing: 4) {
                    // Indent
                    if depth > 0 {
                        Text(String(repeating: "  ", count: depth))
                            .font(.system(.caption, design: .monospaced))
                    }

                    // Expand indicator
                    if !children.isEmpty {
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    } else {
                        Text("  ")
                            .font(.caption2)
                    }

                    // Type icon
                    nodeTypeIcon(node.ty)

                    // Node id
                    Text(node.id)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(selectedNodeId == node.id ? .blue : .primary)

                    Spacer()
                }
            }
            .buttonStyle(.plain)

            // Children (always expanded for simplicity)
            ForEach(children, id: \.id) { child in
                NodeTreeRow(
                    node: child,
                    childrenByParent: childrenByParent,
                    selectedNodeId: $selectedNodeId,
                    depth: depth + 1
                )
            }
        }
    }

    @ViewBuilder
    private func nodeTypeIcon(_ ty: NodeType) -> some View {
        switch ty {
        case .group:
            Image(systemName: "folder")
                .foregroundColor(.blue)
        case .null:
            Image(systemName: "circle.dotted")
                .foregroundColor(.gray)
        case .image:
            Image(systemName: "photo")
                .foregroundColor(.green)
        case .shape:
            Image(systemName: "square.on.circle")
                .foregroundColor(.orange)
        case .precomp:
            Image(systemName: "square.stack.3d.up")
                .foregroundColor(.purple)
        }
    }
}
