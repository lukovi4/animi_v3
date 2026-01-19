//
//  TemplateDetailView.swift
//  DeviceSmokeApp
//
//  Created by PR#21: Template Bundle Inspector
//  PR#22: Added user photo binding support
//

import SwiftUI
import PhotosUI
import Importer
import SceneIR
import CoreTypes

/// PR#21: Detail view for template pipeline results
/// PR#22: Added user photo binding for MediaBlocks
struct TemplateDetailView: View {
    let result: TemplateSmokeRunner.DetailedResult
    @State private var selectedNodeId: String?
    @State private var selectedTab = 0
    @State private var resolvedImages: [String: CGImage] = [:]
    @State private var jsonCopied = false

    // PR#22: Photo binding state
    @State private var boundSceneIR: SceneIR?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var bindingBlockId: String?
    @State private var bindingError: String?

    // MARK: - Pipeline Stage Pass Logic

    /// decode passed if template was successfully parsed
    private var decodePassed: Bool {
        result.template != nil
    }

    /// template_validate passed if decode passed AND we didn't stop at decode or template_validate
    private var templateValidatePassed: Bool {
        decodePassed &&
        result.testResult.stage != .decode &&
        result.testResult.stage != .templateValidate
    }

    /// load_image passed if we got past load_image stage
    private var loadImagePassed: Bool {
        templateValidatePassed &&
        result.testResult.stage != .loadImage
    }

    /// load_animation passed if we got past load_animation stage
    private var loadAnimationPassed: Bool {
        loadImagePassed &&
        result.testResult.stage != .loadAnimation
    }

    /// lottie_validate passed if we got past lottie_validate stage
    private var lottieValidatePassed: Bool {
        loadAnimationPassed &&
        result.testResult.stage != .lottieValidate
    }

    /// lottie_compile passed if we got past lottie_compile stage
    private var lottieCompilePassed: Bool {
        lottieValidatePassed &&
        result.testResult.stage != .lottieCompile
    }

    /// compile passed if sceneIR was successfully created
    private var compilePassed: Bool {
        result.sceneIR != nil
    }

    /// sceneir_validate passed only on full success
    private var sceneIRValidatePassed: Bool {
        result.testResult.stage == .success
    }

    // PR#22: SceneIR to use for preview (bound or original)
    private var displaySceneIR: SceneIR? {
        boundSceneIR ?? result.sceneIR
    }

    /// PR#22: Extract MediaBlock IDs from SceneIR (nodes with mb_ prefix that have slot dimensions)
    private var mediaBlockIds: [String] {
        guard let sceneIR = result.sceneIR else { return [] }
        return sceneIR.nodes.compactMap { node -> String? in
            guard node.id.hasPrefix("mb_"),
                  let ext = node.ext,
                  ext["slotW"] != nil,
                  ext["slotH"] != nil else {
                return nil
            }
            // Extract blockId from "mb_block-1" -> "block-1"
            return String(node.id.dropFirst(3))
        }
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
        .navigationTitle(result.testResult.folder)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: result.testResult.folder) {
            // Load images once per folder (not on every SwiftUI update)
            // Reset bound state when changing templates
            boundSceneIR = nil
            bindingError = nil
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
                stageRow("template_validate", passed: templateValidatePassed)
                stageRow("load_image", passed: loadImagePassed)
                stageRow("load_animation", passed: loadAnimationPassed)
                stageRow("lottie_validate", passed: lottieValidatePassed)
                stageRow("lottie_compile", passed: lottieCompilePassed)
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

            // Loaded Images (PR#21)
            if !result.loadedImages.isEmpty {
                Section("Loaded Images (\(result.loadedImages.count))") {
                    ForEach(Array(result.loadedImages.keys.sorted()), id: \.self) { imageId in
                        if let info = result.loadedImages[imageId] {
                            HStack {
                                Text(imageId)
                                    .font(.system(.caption, design: .monospaced))
                                Spacer()
                                Text("\(info.width)x\(info.height)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }

            // Compiled Animations
            if !result.compiledAnimations.isEmpty {
                Section("Compiled Animations (\(result.compiledAnimations.count))") {
                    ForEach(Array(result.compiledAnimations.keys.sorted()), id: \.self) { animId in
                        if let animSceneIR = result.compiledAnimations[animId] {
                            HStack {
                                Text(animId)
                                    .font(.system(.caption, design: .monospaced))
                                Spacer()
                                Text("\(animSceneIR.nodes.count) nodes")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }

            // Node Tree
            if !result.rootNodes.isEmpty {
                Section("Node Tree (\(result.nodeIndex.count) nodes)") {
                    ForEach(result.rootNodes, id: \.id) { node in
                        TemplateNodeTreeRow(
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

            // Resources Summary
            if let resources = result.sceneIR?.resources {
                Section("Resources") {
                    if let images = resources.images {
                        HStack {
                            Text("Images")
                            Spacer()
                            Text("\(images.count)")
                                .foregroundColor(.secondary)
                        }
                    }
                    if let precomps = resources.precomps {
                        HStack {
                            Text("Precomps")
                            Spacer()
                            Text("\(precomps.count)")
                                .foregroundColor(.secondary)
                        }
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

        // ext fields
        if let ext = node.ext, !ext.isEmpty {
            ForEach(Array(ext.keys.sorted()), id: \.self) { key in
                if let value = ext[key] {
                    propertyRow("ext.\(key)", value)
                }
            }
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
        let resolver = ImageResolver(baseSubdirectory: "RealTemplates")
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

    private var previewTab: some View {
        VStack(spacing: 0) {
            // PR#22: MediaBlock photo binding controls
            if !mediaBlockIds.isEmpty {
                mediaBlockBindingControls
            }

            // Error display
            if let error = bindingError {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
                    .padding(.horizontal)
                    .padding(.top, 4)
            }

            GeometryReader { geometry in
                if let sceneIR = displaySceneIR {
                    PreviewCanvas(
                        sceneIR: sceneIR,
                        nodeIndex: buildNodeIndex(for: sceneIR),
                        availableSize: geometry.size,
                        resolvedImages: resolvedImages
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
    }

    // PR#22: Build node index for bound SceneIR
    private func buildNodeIndex(for sceneIR: SceneIR) -> [String: SceneIRNode] {
        var index: [String: SceneIRNode] = [:]
        for node in sceneIR.nodes {
            index[node.id] = node
        }
        return index
    }

    // PR#22: MediaBlock binding controls
    private var mediaBlockBindingControls: some View {
        VStack(spacing: 8) {
            ForEach(mediaBlockIds, id: \.self) { blockId in
                HStack {
                    Text("Block: \(blockId)")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Spacer()

                    PhotosPicker(
                        selection: Binding(
                            get: { selectedPhotoItem },
                            set: { newItem in
                                selectedPhotoItem = newItem
                                bindingBlockId = blockId
                            }
                        ),
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        HStack(spacing: 4) {
                            Image(systemName: "photo.badge.plus")
                            Text("Select Photo")
                        }
                        .font(.caption)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.blue.opacity(0.1))
                        .foregroundColor(.blue)
                        .cornerRadius(6)
                    }
                }
                .padding(.horizontal)
            }
        }
        .padding(.vertical, 8)
        .background(Color(.systemGray6))
        .onChange(of: selectedPhotoItem) { oldValue, newValue in
            Task {
                await handlePhotoSelection(newValue)
            }
        }
    }

    // PR#22: Handle photo selection and binding
    private func handlePhotoSelection(_ item: PhotosPickerItem?) async {
        guard let item = item,
              let blockId = bindingBlockId else {
            return
        }

        bindingError = nil

        // Load image data
        guard let data = try? await item.loadTransferable(type: Data.self),
              let uiImage = UIImage(data: data) else {
            bindingError = "Failed to load image"
            return
        }

        // Store in sandbox
        guard let stored = UserContentStorage.shared.storeImage(uiImage) else {
            bindingError = "Failed to store image"
            return
        }

        // Get current SceneIR (bound or original)
        guard let currentSceneIR = displaySceneIR else {
            bindingError = "No SceneIR to bind"
            return
        }

        // Apply binding
        let userImage = SceneIRUserContentBinder.BoundImage(
            uri: stored.uri,
            width: stored.width,
            height: stored.height
        )

        let bindResult = SceneIRUserContentBinder.applyImage(
            sceneIR: currentSceneIR,
            blockId: blockId,
            userImage: userImage
        )

        // Update state on main actor
        await MainActor.run {
            switch bindResult {
            case .success(let newSceneIR):
                boundSceneIR = newSceneIR
                // Reload images to include user content
                resolvedImages = loadImagesOnce(for: newSceneIR)
            case .failure(let error):
                bindingError = "\(error.category): \(error.message)"
            }

            // Reset selection
            selectedPhotoItem = nil
            bindingBlockId = nil
        }
    }

    // MARK: - JSON Tab

    private var jsonTab: some View {
        VStack(spacing: 0) {
            // Copy button
            if result.sceneIRJson != nil {
                HStack {
                    Spacer()
                    Button(action: copyJsonToClipboard) {
                        HStack(spacing: 4) {
                            Image(systemName: jsonCopied ? "checkmark" : "doc.on.doc")
                            Text(jsonCopied ? "Copied" : "Copy")
                        }
                        .font(.caption)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(jsonCopied ? Color.green.opacity(0.2) : Color.blue.opacity(0.1))
                        .foregroundColor(jsonCopied ? .green : .blue)
                        .cornerRadius(6)
                    }
                    .padding(.trailing, 16)
                    .padding(.top, 8)
                }
            }

            ScrollView {
                if let json = result.sceneIRJson {
                    Text(json)
                        .font(.system(.caption2, design: .monospaced))
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                } else {
                    VStack {
                        Image(systemName: "doc.text.fill")
                            .font(.largeTitle)
                            .foregroundColor(.secondary)
                        Text("No JSON available")
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                }
            }
        }
    }

    private func copyJsonToClipboard() {
        guard let json = result.sceneIRJson else { return }
        UIPasteboard.general.string = json
        jsonCopied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            jsonCopied = false
        }
    }
}

// MARK: - Template Node Tree Row

struct TemplateNodeTreeRow: View {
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
                TemplateNodeTreeRow(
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
