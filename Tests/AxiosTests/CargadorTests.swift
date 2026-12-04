import XCTest
import Foundation
@testable import AxiosCore

final class CargadorTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private let t1 = Date(timeIntervalSince1970: 2_000_000)
    private let t2 = Date(timeIntervalSince1970: 3_000_000)
    private let t3 = Date(timeIntervalSince1970: 4_000_000)

    private func nuevaBD(en fecha: Date) throws -> BaseDatos {
        let bd = try BaseDatos(ruta: ":memory:")
        bd.reloj = { fecha }
        return bd
    }

    /// Escribe `contenido` en un archivo temporal que se borra al terminar el test.
    private func archivoTemporal(_ contenido: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("txt")
        try Data(contenido.utf8).write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    // MARK: - Léxico

    func testCargaLexicoV07() throws {
        let bd = try nuevaBD(en: t0)
        let r = try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))

        XCTAssertEqual(r.tipo, .lexico)
        XCTAssertEqual(try bd.versionesCarga(), ["0.7"])
        XCTAssertEqual(r.errores, [])
        XCTAssertEqual(r.nuevas, 96)
        XCTAssertEqual(try bd.contarFilas("lexico"), 96)
        XCTAssertEqual(try bd.contarLexico(lengua: .kethari), 46)
        XCTAssertEqual(try bd.contarLexico(lengua: .ozh), 50)

        XCTAssertEqual(bd.traduccion(es: "nave", lengua: .kethari, en: nil), "kum")
        XCTAssertEqual(bd.traduccion(es: "nave", lengua: .ozh, en: nil), "gor")
        XCTAssertNil(bd.traduccion(es: "6", lengua: .kethari, en: nil))
        XCTAssertEqual(bd.traduccion(es: "6", lengua: .ozh, en: nil), "sab")
        XCTAssertEqual(bd.traduccion(es: "año", lengua: .ozh, en: nil), "drümak")
        XCTAssertEqual(bd.traduccion(es: "cuando", lengua: .kethari, en: nil), "kom")
    }

    func testRecargarLexicoEsIdempotente() throws {
        let bd = try nuevaBD(en: t0)
        try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        let r = try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))

        XCTAssertEqual(r.nuevas, 0)
        XCTAssertEqual(r.omitidas, 96)
        XCTAssertEqual(try bd.contarFilas("lexico"), 96)
    }

    // MARK: - Reglas

    func testCargaReglasV07() throws {
        let bd = try nuevaBD(en: t0)
        let r = try bd.cargar(archivo: archivoDatos("reglas_v0.7.txt"))

        XCTAssertEqual(r.tipo, .reglas)
        XCTAssertEqual(r.errores, [])
        XCTAssertEqual(r.nuevas, 29)
        XCTAssertEqual(try bd.contarFilas("regla"), 29)
        XCTAssertEqual(bd.regla("particula_pregunta", lengua: .ozh), "mar")
        XCTAssertEqual(bd.regla("base", lengua: .kethari), "6")
    }

    // MARK: - Señales

    func testCargaSenalesSemana1() throws {
        let bd = try nuevaBD(en: t0)
        let r = try bd.cargar(archivo: archivoDatos("senales_semana1.txt"))

        XCTAssertEqual(r.tipo, .senales)
        XCTAssertEqual(try bd.versionesCarga(), ["0.7"])
        XCTAssertEqual(r.errores, [])
        XCTAssertEqual(r.nuevas, 15)
        XCTAssertEqual(try bd.contarFilas("senal"), 15)

        let desconocidas = try bd.todasLasSenales().filter { $0.voz == "desconocida" }
        XCTAssertEqual(desconocidas.count, 1)
        XCTAssertEqual(desconocidas.first?.dia, 6)
        XCTAssertEqual(desconocidas.first?.transcripcion, "")
        XCTAssertEqual(desconocidas.first?.salida, "Ya los escuchamos.")

        let conKumesh = bd.senales(conPalabra: "kumesh")
        XCTAssertEqual(conKumesh.count, 1)
        XCTAssertEqual(conKumesh.first?.dia, 3)
        XCTAssertEqual(conKumesh.first?.voz, "kethari")
    }

    func testVersionDeCadaCarga() throws {
        let bd = try nuevaBD(en: t0)
        try bd.cargar(archivo: archivoDatos("senales_semana1.txt"))
        try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        bd.reloj = { self.t1 }
        try bd.cargar(archivo: archivoDatos("senales_semana2.txt"))
        XCTAssertEqual(try bd.versionesCarga(), ["0.7", "0.7", "0.8"])
    }

    func testRecargarSemana1EsIdempotente() throws {
        let bd = try nuevaBD(en: t0)
        try bd.cargar(archivo: archivoDatos("senales_semana1.txt"))
        let r = try bd.cargar(archivo: archivoDatos("senales_semana1.txt"))

        XCTAssertEqual(r.nuevas, 0)
        XCTAssertEqual(r.omitidas, 15)
        XCTAssertEqual(try bd.contarFilas("senal"), 15)
    }

    // MARK: - Tarea 2.6: integración con la corrección de la semana 2

    func testSemana2AplicaLaCorreccion() throws {
        var ahora = t0
        let bd = try BaseDatos(ruta: ":memory:")
        bd.reloj = { ahora }

        try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        try bd.cargar(archivo: archivoDatos("senales_semana1.txt"))

        ahora = t1
        let r = try bd.cargar(archivo: archivoDatos("senales_semana2.txt"))

        XCTAssertEqual(r.tipo, .senales)
        XCTAssertEqual(r.errores, [])
        XCTAssertEqual(r.nuevas, 7, "6 señales + 1 corrección")
        XCTAssertEqual(try bd.contarFilas("senal"), 21)

        XCTAssertNil(bd.traduccion(es: "tierra", lengua: .kethari, en: nil))
        XCTAssertEqual(bd.traduccion(es: "tierra", lengua: .kethari, en: t0), "teka")
        XCTAssertEqual(bd.traduccion(es: "territorio reclamado", lengua: .kethari, en: nil), "teka")
        XCTAssertEqual(bd.traduccion(es: "tierra", lengua: .ozh, en: nil), "mak")
        XCTAssertEqual(bd.significados(forma: "teka", lengua: .kethari, en: nil), ["territorio reclamado"])

        let filasLexico = try bd.contarFilas("lexico")
        let otra = try bd.cargar(archivo: archivoDatos("senales_semana2.txt"))
        XCTAssertEqual(otra.nuevas, 0)
        XCTAssertEqual(otra.omitidas, 7, "6 señales repetidas + la corrección ya aplicada")
        XCTAssertEqual(otra.errores, [])
        XCTAssertEqual(try bd.contarFilas("lexico"), filasLexico)
    }

    func testRecargarLexicoNoRevierteLaCorreccion() throws {
        var ahora = t0
        let bd = try BaseDatos(ruta: ":memory:")
        bd.reloj = { ahora }

        try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        ahora = t1
        try bd.cargar(archivo: archivoDatos("senales_semana2.txt"))
        let filasTrasCorreccion = try bd.contarFilas("lexico")

        ahora = t2
        let r = try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))

        XCTAssertEqual(r.nuevas, 0)
        XCTAssertEqual(r.omitidas, 96)
        XCTAssertEqual(r.errores, [])
        XCTAssertNil(bd.traduccion(es: "tierra", lengua: .kethari, en: nil))
        XCTAssertEqual(bd.traduccion(es: "territorio reclamado", lengua: .kethari, en: nil), "teka")
        XCTAssertEqual(try bd.contarFilas("lexico"), filasTrasCorreccion, "tierra/teka no se vuelve a insertar")
    }

    func testCorreccionInversaCreaFilaNueva() throws {
        var ahora = t0
        let bd = try BaseDatos(ruta: ":memory:")
        bd.reloj = { ahora }

        try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        ahora = t1
        try bd.cargar(archivo: archivoDatos("senales_semana2.txt"))
        ahora = t2
        try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        let filasAntes = try bd.contarFilas("lexico")

        ahora = t3
        let r = try bd.cargar(archivo: archivoTemporal("CORRECCION|kethari|teka|territorio reclamado|tierra\n"))

        XCTAssertEqual(r.errores, [])
        XCTAssertEqual(r.nuevas, 1, "la corrección se aplicó")
        XCTAssertEqual(r.omitidas, 0)
        XCTAssertEqual(bd.traduccion(es: "tierra", lengua: .kethari, en: nil), "teka")
        XCTAssertNil(bd.traduccion(es: "territorio reclamado", lengua: .kethari, en: nil))
        XCTAssertEqual(bd.traduccion(es: "territorio reclamado", lengua: .kethari, en: t2), "teka")
        XCTAssertEqual(try bd.contarFilas("lexico"), filasAntes + 1)
    }

    // MARK: - Errores de línea

    func testLineasMalasSeReportanYLasBuenasSeCargan() throws {
        let contenido = """
            # señales de prueba · manual versión 0.9
            SENAL|1|kethari|anir ombraesh salok|Nosotros enviamos mensajes.
            SENAL|x|kethari|a b|c
            SENAL|1|ozh

            BASURA
            SENAL|2|ozh|lom tho oruvi ilu|Ellos quieren paz. [tho]

            """
        let bd = try nuevaBD(en: t0)
        let r = try bd.cargar(archivo: archivoTemporal(contenido))

        XCTAssertEqual(r.tipo, .senales)
        XCTAssertEqual(r.nuevas, 2)
        XCTAssertEqual(r.errores.map(\.linea), [3, 4, 6])
        XCTAssertEqual(r.errores.map(\.contenido), ["SENAL|x|kethari|a b|c", "SENAL|1|ozh", "BASURA"])
        XCTAssertTrue(r.errores[0].motivo.contains("día no válido"), r.errores[0].motivo)
        XCTAssertTrue(r.errores[1].motivo.contains("5 campos"), r.errores[1].motivo)
        XCTAssertTrue(r.errores[2].motivo.contains("no reconocida"), r.errores[2].motivo)
        XCTAssertEqual(try bd.contarFilas("senal"), 2)
    }

    func testFinDeLineaWindowsCargaIgual() throws {
        let original = try String(contentsOf: archivoDatos("senales_semana1.txt"), encoding: .utf8)
        let conCRLF = original.replacingOccurrences(of: "\n", with: "\r\n")
        XCTAssertNotEqual(conCRLF, original)

        let bdLF = try nuevaBD(en: t0)
        let bdCRLF = try nuevaBD(en: t0)
        let rLF = try bdLF.cargar(archivo: archivoDatos("senales_semana1.txt"))
        let rCRLF = try bdCRLF.cargar(archivo: archivoTemporal(conCRLF))

        XCTAssertEqual(rCRLF.tipo, rLF.tipo)
        XCTAssertEqual(rCRLF.nuevas, rLF.nuevas)
        XCTAssertEqual(rCRLF.errores, [])
        XCTAssertEqual(try bdCRLF.versionesCarga(), ["0.7"])
        XCTAssertEqual(bdCRLF.senales(conPalabra: "salok"), bdLF.senales(conPalabra: "salok"))
        XCTAssertEqual(bdCRLF.senales(conPalabra: "drüm").first?.salida, "Yo espero seis ciclos. [mar]")
    }

    func testBOMSeIgnora() throws {
        let bd = try nuevaBD(en: t0)
        let r = try bd.cargar(archivo: archivoTemporal("\u{FEFF}#reglas|version=0.7\nozh|base|10\n"))
        XCTAssertEqual(r.tipo, .reglas)
        XCTAssertEqual(bd.regla("base", lengua: .ozh), "10")
    }

    func testRutaInexistente() throws {
        let bd = try nuevaBD(en: t0)
        let ruta = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("txt")
        XCTAssertThrowsError(try bd.cargar(archivo: ruta)) { error in
            XCTAssertEqual(error as? ErrorCarga, .archivoNoEncontrado(ruta.path))
        }
    }

    func testNoEsUTF8() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("txt")
        try Data([0x23, 0x6C, 0xFF, 0xFE, 0x0A]).write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }

        let bd = try nuevaBD(en: t0)
        XCTAssertThrowsError(try bd.cargar(archivo: url)) { error in
            XCTAssertEqual(error as? ErrorCarga, .noEsUTF8(url.path))
        }
    }

    func testFormatoDesconocido() throws {
        let bd = try nuevaBD(en: t0)
        let url = try archivoTemporal("hola\nmundo\n")
        XCTAssertThrowsError(try bd.cargar(archivo: url)) { error in
            XCTAssertEqual(error as? ErrorCarga, .formatoDesconocido(url.lastPathComponent))
        }
        XCTAssertEqual(try bd.contarFilas("carga"), 0)
    }

    func testCorreccionDePalabraInexistenteEsErrorDeLinea() throws {
        let bd = try nuevaBD(en: t0)
        let url = try archivoTemporal("CORRECCION|kethari|zzz|nada|algo\n")

        let r = try bd.cargar(archivo: url)
        XCTAssertEqual(r.errores.count, 1)
        XCTAssertEqual(r.errores.first?.linea, 1)
        XCTAssertEqual(r.errores.first?.motivo, "no se encontró 'zzz' = 'nada' vigente en kethari")
        XCTAssertEqual(r.nuevas, 0)
    }

    // MARK: - Registro de cargas

    func testRegistroDeCargas() throws {
        let bd = try nuevaBD(en: t0)
        try bd.cargar(archivo: archivoDatos("reglas_v0.7.txt"))
        try bd.cargar(archivo: archivoTemporal("#lexico|version=0.7\nnave|kum|gor|sustantivo\n|||\n"))

        let cargas = try bd.registrosCarga()
        XCTAssertEqual(cargas.count, 2)
        XCTAssertEqual(cargas[0], BaseDatos.RegistroCarga(tipo: "reglas", filas: 29, errores: nil))
        XCTAssertEqual(cargas[1].tipo, "lexico")
        XCTAssertEqual(cargas[1].filas, 2)
        XCTAssertEqual(cargas[1].errores, "línea 3: falta la palabra en español")
    }

    // MARK: - Blindaje del cargador (auditoría de robustez)

    /// CLI con el pipeline real sobre `bd`, como la usa el jurado.
    private func cli(_ bd: BaseDatos) throws -> CLI {
        CLI(
            bd: bd, traductor: Pipeline.traducir, raizDatos: try raizRepo().appendingPathComponent("data"),
            zonaHoraria: TimeZone(identifier: "UTC")!
        )
    }

    // X1
    func testPalabraDemasiadoLargaEsErrorDeLinea() throws {
        let maximo = Corrector.maximoLetras
        let larga = String(repeating: "x", count: maximo + 1)
        let justa = String(repeating: "y", count: maximo)
        let bd = try nuevaBD(en: t0)

        let lexico = try bd.cargar(archivo: archivoTemporal("""
            #lexico
            \(larga)|k|o|sustantivo
            nave|\(larga)|gor|sustantivo
            territorio \(larga)|k|o|sustantivo
            \(justa)|kj|oj|sustantivo

            """))
        XCTAssertEqual(lexico.errores.map(\.linea), [2, 3, 4])
        for error in lexico.errores {
            XCTAssertTrue(error.motivo.hasPrefix("palabra de más de \(maximo) letras"), error.motivo)
        }
        XCTAssertEqual(lexico.nuevas, 2, "la palabra de \(maximo) letras sí entra, en las dos lenguas")
        XCTAssertNil(bd.traduccion(es: "nave", lengua: .kethari, en: nil))

        let vocab = try bd.cargar(archivo: archivoTemporal("#vocab_es\n\(larga)|x|sustantivo|\n"))
        XCTAssertEqual(vocab.errores.count, 1)
        XCTAssertTrue(vocab.errores[0].motivo.hasPrefix("palabra de más de \(maximo) letras"), vocab.errores[0].motivo)
        XCTAssertEqual(try bd.contarFilas("vocab_es"), 0)
    }

    // X1: sin el límite, una palabra de 8 000 letras hacía tardar 24 s esta pregunta (release).
    func testPalabraLargaEnElLexicoNoCuelgaLaTraduccion() throws {
        let bd = try nuevaBD(en: t0)
        let cli = try cli(bd)
        _ = cli.ejecutar(["inicializar"])
        let archivo = try archivoTemporal("#lexico\n\(String(repeating: "x", count: 8_000))|k|o|sustantivo\n")
        XCTAssertTrue(cli.ejecutar(["cargar", archivo.path]).contains("palabra de más de"))

        let inicio = Date()
        let salida = cli.ejecutar(["traducir", "¿Vienen las nabes?"])
        let segundos = Date().timeIntervalSince(inicio)

        XCTAssertTrue(salida.contains("Registrada como"), salida)
        XCTAssertLessThan(segundos, 1, "traducir tardó \(segundos) s")
    }

    // A3
    func testLexicoConOtraFormaVigenteEsErrorDeLinea() throws {
        let bd = try nuevaBD(en: t0)
        try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        let filas = try bd.contarFilas("lexico")

        let r = try bd.cargar(archivo: archivoTemporal("#lexico|version=0.9\nnave|kumo|gor|sustantivo\n"))

        XCTAssertEqual(r.errores.map(\.motivo), ["'nave' ya es 'kum' en kethari; para cambiarla use CORRECCION"])
        XCTAssertEqual(r.nuevas, 0)
        XCTAssertEqual(try bd.contarFilas("lexico"), filas)
        XCTAssertEqual(bd.traduccion(es: "nave", lengua: .kethari, en: nil), "kum")

        let palabra = try cli(bd).ejecutar(["palabra", "nave"])
        let vigentesKethari = palabra.split(separator: "\n").filter { $0.contains("kethari:") && $0.contains("→ vigente]") }
        XCTAssertEqual(vigentesKethari.count, 1, palabra)
        XCTAssertFalse(palabra.contains("kumo"), palabra)
    }

    // A3: si una lengua choca, la otra lengua de la misma línea tampoco entra.
    func testLineaDeLexicoConChoqueNoEntraAMedias() throws {
        let bd = try nuevaBD(en: t0)
        try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        XCTAssertNil(bd.traduccion(es: "6", lengua: .kethari, en: nil))

        let r = try bd.cargar(archivo: archivoTemporal("#lexico\n6|nuevo|sax|numero\n"))

        XCTAssertEqual(r.errores.map(\.motivo), ["'6' ya es 'sab' en ozh; para cambiarla use CORRECCION"])
        XCTAssertNil(bd.traduccion(es: "6", lengua: .kethari, en: nil), "la forma Kethari de la línea no se quedó")
        XCTAssertEqual(bd.traduccion(es: "6", lengua: .ozh, en: nil), "sab")
    }

    // R3
    func testBaseImposibleEsErrorDeLinea() throws {
        let bd = try nuevaBD(en: t0)
        try bd.cargar(archivo: archivoDatos("reglas_v0.7.txt"))
        let valores = ["0", "1", "-5", "999", "abc"]

        let r = try bd.cargar(archivo: archivoTemporal(
            "#reglas\n" + valores.map { "kethari|base|\($0)\n" }.joined()
        ))

        let rango = Cifras.basesValidas
        XCTAssertEqual(r.errores.map(\.motivo), valores.map {
            "base no válida: '\($0)' (debe ser un entero entre \(rango.lowerBound) y \(rango.upperBound))"
        })
        XCTAssertEqual(r.nuevas, 0)
        XCTAssertEqual(bd.regla("base", lengua: .kethari), "6")

        let extremos = try bd.cargar(archivo: archivoTemporal(
            "#reglas\nkethari|base|\(rango.lowerBound)\nozh|base|\(rango.upperBound)\n"
        ))
        XCTAssertEqual(extremos.errores, [])
        XCTAssertEqual(bd.regla("base", lengua: .kethari), String(rango.lowerBound))
    }

    // B4 a
    func testCargarUnaCarpetaDiceQueEsCarpeta() throws {
        let bd = try nuevaBD(en: t0)
        let carpeta = try raizRepo().appendingPathComponent("data")
        XCTAssertThrowsError(try bd.cargar(archivo: carpeta)) { error in
            XCTAssertEqual(error as? ErrorCarga, .esCarpeta(carpeta.path))
        }
        let salida = try cli(bd).ejecutar(["cargar", carpeta.path])
        XCTAssertTrue(salida.contains("es una carpeta"), salida)
        XCTAssertEqual(try bd.contarFilas("carga"), 0)
    }

    // B4 a
    func testArchivoSinPermisoDeLectura() throws {
        let url = try archivoTemporal("SENAL|1|kethari|an|x\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        addTeardownBlock { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path) }
        try XCTSkipIf(FileManager.default.isReadableFile(atPath: url.path), "el usuario puede leerlo igual (root)")

        let bd = try nuevaBD(en: t0)
        XCTAssertThrowsError(try bd.cargar(archivo: url)) { error in
            XCTAssertEqual(error as? ErrorCarga, .sinPermisoLectura(url.path))
        }
        let salida = try cli(bd).ejecutar(["cargar", url.path])
        XCTAssertTrue(salida.contains("sin permiso de lectura"), salida)
    }

    // B4 b
    func testVozDeSenalNoValidaEsErrorDeLinea() throws {
        let bd = try nuevaBD(en: t0)
        let r = try bd.cargar(archivo: archivoTemporal("""
            SENAL|60|pepito|an teka|x
            SENAL|61|es|an teka|x
            SENAL|62|KETHARI|an teka|x
            SENAL|63|ozh|ʔen mak|x
            SENAL|64|desconocida||x

            """))

        XCTAssertEqual(r.errores.map(\.linea), [1, 2])
        XCTAssertEqual(r.errores.first?.motivo, "voz no válida: 'pepito' (debe ser kethari, ozh o desconocida)")
        XCTAssertEqual(r.nuevas, 3)
        XCTAssertEqual(try bd.todasLasSenales().map(\.voz), ["kethari", "ozh", "desconocida"])
    }

    // B4 c
    func testVocabConCategoriaVaciaNoSeDuplica() throws {
        let bd = try nuevaBD(en: t0)
        let r = try bd.cargar(archivo: archivoTemporal("#vocab_es\nzzz|zzz||\nzzz|zzz||\nzzz|zzz|sustantivo|\n"))

        XCTAssertEqual(r.errores, [])
        XCTAssertEqual(r.nuevas, 2, "sin categoría y sustantivo")
        XCTAssertEqual(r.omitidas, 1)
        XCTAssertEqual(try bd.contarFilas("vocab_es"), 2)

        let otra = try bd.cargar(archivo: archivoTemporal("#vocab_es\nzzz|zzz||\n"))
        XCTAssertEqual(otra.nuevas, 0)
        XCTAssertEqual(try bd.contarFilas("vocab_es"), 2)
    }

    // B1
    func testCaracterNuloEsErrorDeLinea() throws {
        let bd = try nuevaBD(en: t0)
        let senales = try bd.cargar(archivo: archivoTemporal("SENAL|50|kethari|an\u{0}teka secreta|x\nSENAL|51|kethari|an|x\n"))
        XCTAssertEqual(senales.errores.map(\.motivo), ["carácter nulo en la línea"])
        XCTAssertEqual(try bd.todasLasSenales().map(\.dia), [51])

        let lexico = try bd.cargar(archivo: archivoTemporal("#lexico\ngato\u{0}perro|mau|miu|sustantivo\n"))
        XCTAssertEqual(lexico.errores.map(\.linea), [2])
        XCTAssertNil(bd.traduccion(es: "gato", lengua: .kethari, en: nil))
    }

    // N3
    func testMilLineasRotasListanCincuentaErrores() throws {
        let bd = try nuevaBD(en: t0)
        let contenido = "SENAL|1|kethari|an|x\n"
            + (1...1_000).map { "SENAL|cero|kethari|rota \($0)|x\n" }.joined()
        let url = try archivoTemporal(contenido)

        let r = try bd.cargar(archivo: url)
        XCTAssertEqual(r.errores.count, 1_000, "ResultadoCarga conserva todos")
        XCTAssertEqual(r.resumenErrores.count, ResultadoCarga.maximoErroresListados + 1)
        XCTAssertEqual(r.resumenErrores.first, "línea 2: día no válido: 'cero' (debe ser un entero mayor que 0)")
        XCTAssertEqual(r.resumenErrores.last, "…y 950 más")

        let guardados = try XCTUnwrap(try bd.registrosCarga().last?.errores)
        XCTAssertEqual(guardados.split(separator: "\n").map(String.init), r.resumenErrores)

        let salida = try cli(bd).ejecutar(["cargar", url.path])
        let lineas = salida.split(separator: "\n")
        XCTAssertTrue(lineas.contains("  errores: 1000"), salida)
        XCTAssertEqual(lineas.filter { $0.hasPrefix("  línea ") }.count, 50)
        XCTAssertEqual(lineas.last, "  …y 950 más")
    }

    // MARK: - N1: vocab_es en una BD existente

    func testVocabActualizaLemaYRasgosEnUnaBDExistente() throws {
        let bd = try nuevaBD(en: t0)
        try bd.cargar(archivo: archivoTemporal("#vocab_es\nnavíos|navío|sustantivo|g=m;n=sg\n"))

        let cambio = try archivoTemporal("#vocab_es\nnavíos|navío|sustantivo|g=m;n=pl\n")
        let r = try bd.cargar(archivo: cambio)
        XCTAssertEqual(r.actualizadas, 1)
        XCTAssertEqual(r.nuevas, 0)
        XCTAssertEqual(r.omitidas, 0)
        XCTAssertEqual(r.avisos, [])
        XCTAssertEqual(bd.entradasEspanol(forma: "navios").map(\.rasgos), [["g": "m", "n": "pl"]])
        XCTAssertEqual(try bd.contarFilas("vocab_es"), 1)

        let otraVez = try bd.cargar(archivo: cambio)
        XCTAssertEqual(otraVez.nuevas, 0)
        XCTAssertEqual(otraVez.actualizadas, 0)
        XCTAssertEqual(otraVez.omitidas, 1)

        let salida = try cli(bd).ejecutar(["cargar", cambio.path])
        XCTAssertTrue(salida.contains("  actualizadas: 0"), salida)
    }

    /// El archivo real: "ustedes" sin `pv=3` llega a una BD ya inicializada.
    func testVocabRealCambiadoLlegaAUnaBDInicializada() throws {
        let bd = try nuevaBD(en: t0)
        let original = try String(contentsOf: archivoDatos("vocab_es_v0.7.txt"), encoding: .utf8)
        try bd.cargar(archivo: archivoDatos("vocab_es_v0.7.txt"))
        XCTAssertEqual(bd.entradasEspanol(forma: "ustedes").first?.rasgos["pv"], "3")

        let cambiado = original.replacingOccurrences(
            of: "ustedes|ustedes|pronombre|p=2;n=pl;pv=3", with: "ustedes|ustedes|pronombre|p=2;n=pl"
        )
        XCTAssertNotEqual(cambiado, original)
        let r = try bd.cargar(archivo: archivoTemporal(cambiado))

        XCTAssertEqual(r.actualizadas, 1)
        XCTAssertNil(bd.entradasEspanol(forma: "ustedes").first?.rasgos["pv"])
    }

    /// Recargar el mismo archivo con otra categoría para una forma: se agrega y se avisa.
    func testVocabConCambioDeCategoriaAvisa() throws {
        let bd = try nuevaBD(en: t0)
        let url = try archivoTemporal("#vocab_es\nustedes|ustedes|pronombre|p=2;n=pl;pv=3\n")
        try bd.cargar(archivo: url)

        try Data("#vocab_es\nustedes|ustedes|sustantivo|n=pl\n".utf8).write(to: url)
        let r = try bd.cargar(archivo: url)

        XCTAssertEqual(r.errores, [])
        XCTAssertEqual(r.nuevas, 1)
        XCTAssertEqual(r.avisos.map(\.linea), [2])
        XCTAssertEqual(
            r.avisos.first?.motivo,
            "'ustedes' cambia de categoría: ya estaba como 'pronombre' y se agrega como 'sustantivo'; la fila anterior se conserva"
        )
        XCTAssertEqual(bd.entradasEspanol(forma: "ustedes").map(\.categoria), ["pronombre", "sustantivo"])

        try Data("#vocab_es\nustedes|ustedes|pronombre|p=2;n=pl;pv=3\nustedes|ustedes|sustantivo|n=pl\n".utf8).write(to: url)
        let salida = try cli(bd).ejecutar(["cargar", url.path])
        XCTAssertFalse(salida.contains("avisos:"), "el archivo ya da las dos categorías: \(salida)")
    }

    /// Una forma con otra categoría que viene de otro archivo no es un cambio de categoría.
    func testVocabConOtraCategoriaDeOtroArchivoNoAvisa() throws {
        let bd = try nuevaBD(en: t0)
        try bd.cargar(archivo: archivoTemporal("#vocab_es\nun|un|articulo|g=m;n=sg\n"))
        let r = try bd.cargar(archivo: archivoTemporal("#vocab_es\nun|uno|numeral|v=1\n"))
        XCTAssertEqual(r.nuevas, 1)
        XCTAssertEqual(r.avisos, [])
    }
}
