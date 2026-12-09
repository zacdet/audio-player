import Foundation
import Testing
import Kern

@Suite("Quellordner")
struct QuellordnerTests {
    private func leererOrdner() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test("Beim ersten Start entstehen Musik/ und Hörbücher/")
    func ersterStartLegtBeideOrdnerAn() throws {
        let dokumente = try leererOrdner()

        try Quellordner.anlegen(in: dokumente)

        let inhalt = try FileManager.default.contentsOfDirectory(atPath: dokumente.path)
        #expect(Set(inhalt) == ["Musik", "Hörbücher"])
    }

    @Test("Ein weiterer Start lässt vorhandene Dateien in Ruhe")
    func weitererStartBehaeltInhalt() throws {
        let dokumente = try leererOrdner()
        try Quellordner.anlegen(in: dokumente)
        let buch = dokumente.appendingPathComponent("Hörbücher/Buch.m4b")
        try Data("x".utf8).write(to: buch)

        try Quellordner.anlegen(in: dokumente)

        #expect(try Data(contentsOf: buch) == Data("x".utf8))
    }

    @Test("Jeder Modus hat seinen Quellordner")
    func modusZuOrdner() {
        let basis = URL(fileURLWithPath: "/Dokumente", isDirectory: true)
        #expect(Quellordner.url(für: .musik, in: basis).path == "/Dokumente/Musik")
        #expect(Quellordner.url(für: .hoerbuecher, in: basis).path == "/Dokumente/Hörbücher")
    }
}
