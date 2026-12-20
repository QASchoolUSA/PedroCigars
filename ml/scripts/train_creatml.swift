#!/usr/bin/env swift
import CreateML
import Foundation

let repo = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let trainDir = repo.appendingPathComponent("ml/datasets/bands/createml")
let outDir = repo.appendingPathComponent("ml/datasets/bands/exports")
let modelURL = outDir.appendingPathComponent("CigarBandEmbedding.mlmodel")

var isDir: ObjCBool = false
guard FileManager.default.fileExists(atPath: trainDir.path, isDirectory: &isDir), isDir.boolValue else {
    fputs("Missing training data at \(trainDir.path)\n", stderr)
    exit(1)
}

try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

print("Loading labeled directories from \(trainDir.path)")
let source = MLImageClassifier.DataSource.labeledDirectories(at: trainDir)

print("Training MLImageClassifier…")
let parameters = MLImageClassifier.ModelParameters(
    featureExtractor: .scenePrint(revision: 1),
    validation: .split(strategy: .automatic),
    maxIterations: 25,
    augmentationOptions: [.crop, .rotation, .blur, .exposure, .noise]
)

let classifier = try MLImageClassifier(trainingData: source, parameters: parameters)
print(classifier)

if FileManager.default.fileExists(atPath: modelURL.path) {
    try FileManager.default.removeItem(at: modelURL)
}
try classifier.write(to: modelURL)
print("Wrote \(modelURL.path)")
print("Training accuracy: \(classifier.trainingMetrics)")
print("Validation accuracy: \(classifier.validationMetrics)")
