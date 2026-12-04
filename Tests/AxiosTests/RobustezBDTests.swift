import XCTest
import Foundation
import CSQLite
@testable import AxiosCore

/// Hallazgos de la auditoría de robustez de la base de datos que no son del cargador:
/// bloqueos entre procesos (M1, N2), BD dañada (X2), preguntas gigantes (X3),
/// `user_version` y BD en una carpeta de solo lectura.
final class RobustezBDTests: XCTestCase {

    // MARK: - Utilidades

    /// Ruta de una BD temporal. Al terminar se borran la BD y los archivos que SQLite deja
    /// a su lado (`-wal`, `-shm`, `-journal`).
    private func rutaTemporal() -> String {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("db")
        addTeardownBlock {
            for sufijo in ["", "-wal", "-shm", "-journal"] {
                try? FileManager.default.removeItem(atPath: url.path + sufijo)
            }
        }
        return rutaSistema(url)
    }

    private func pregunta(_ texto: String) -> RegistroPregunta {
        RegistroPregunta(fecha: Date(timeIntervalSince1970: 1_000_000), original: texto)
    }

    /// Errores recogidos desde varios hilos.
    private final class Errores: @unchecked Sendable {
        private let cerrojo = NSLock()
        private var lista: [String] = []

        func agregar(_ error: Error) {
            cerrojo.lock()
            lista.append("\(error)")
            cerrojo.unlock()
        }

        var todos: [String] {
            cerrojo.lock()
            defer { cerrojo.unlock() }
            return lista
        }
    }

    /// Ejecuta una consulta con una conexión propia de SQLite, sin pasar por `BaseDatos`,
    /// y devuelve la primera columna de cada fila.
    private func consultaDirecta(_ ruta: String, _ sql: String) throws -> [String] {
        var db: OpaquePointer?
        guard sqlite3_open(ruta, &db) == SQLITE_OK else {
            sqlite3_close(db)
            throw ErrorBD.apertura("no se pudo abrir \(ruta)")
        }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw ErrorBD.sql(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        var filas: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            filas.append(sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? "")
        }
        return filas
    }

    // MARK: - M1 / N2: bloqueos

    /// Una conexión tiene la BD tomada (BEGIN IMMEDIATE) y la suelta a los ~300 ms desde
    /// otro hilo. La otra registra mientras tanto: tiene que esperar, no dar "locked".
    func testRegistrarEsperaAQueOtraConexionSuelteLaBD() throws {
        let ruta = rutaTemporal()
        let duena = try BaseDatos(ruta: ruta)
        let otra = try BaseDatos(ruta: ruta)

        let tomada = DispatchSemaphore(value: 0)
        let soltar = DispatchSemaphore(value: 0)
        let terminada = expectation(description: "la primera conexión soltó la BD")
        let errores = Errores()

        Thread.detachNewThread {
            do {
                try duena.transaccion {
                    _ = try duena.registrar(self.pregunta("primera"))
                    tomada.signal()
                    soltar.wait()
                }
            } catch {
                errores.agregar(error)
                tomada.signal()
            }
            terminada.fulfill()
        }
        XCTAssertEqual(tomada.wait(timeout: .now() + 10), .success)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { soltar.signal() }

        let inicio = Date()
        XCTAssertNoThrow(try otra.registrar(pregunta("segunda")))
        let espera = Date().timeIntervalSince(inicio)

        wait(for: [terminada], timeout: 10)
        XCTAssertEqual(errores.todos, [])
        XCTAssertGreaterThanOrEqual(espera, 0.2, "registró sin esperar a que la otra conexión soltara la BD")
        XCTAssertEqual(otra.preguntas(desde: nil).map(\.original), ["primera", "segunda"])
    }

    /// 20 hilos, cada uno con su conexión, registran a la vez: quedan las 20.
    func testVeinteRegistrosConcurrentesQuedanTodos() throws {
        let ruta = rutaTemporal()
        do { _ = try BaseDatos(ruta: ruta) }  // crea el esquema antes de la carrera
        let errores = Errores()

        DispatchQueue.concurrentPerform(iterations: 20) { i in
            do {
                let bd = try BaseDatos(ruta: ruta)
                try bd.registrar(pregunta("pregunta \(i)"))
            } catch {
                errores.agregar(error)
            }
        }

        XCTAssertEqual(errores.todos, [])
        XCTAssertEqual(try BaseDatos(ruta: ruta).preguntas(desde: nil).count, 20)
    }

    func testUnaBDEnArchivoQuedaEnModoWAL() throws {
        let ruta = rutaTemporal()
        do { _ = try BaseDatos(ruta: ruta) }
        XCTAssertEqual(try consultaDirecta(ruta, "PRAGMA journal_mode"), ["wal"])
    }

    // MARK: - user_version

    func testUnaBDNuevaQuedaConUserVersion1() throws {
        let ruta = rutaTemporal()
        do { _ = try BaseDatos(ruta: ruta) }
        XCTAssertEqual(try consultaDirecta(ruta, "PRAGMA user_version"), [String(BaseDatos.versionEsquema)])
    }

    /// Una BD creada antes de `user_version` (tablas sí, versión 0) sigue funcionando y
    /// queda marcada.
    func testUnaBDAnteriorSinUserVersionSigueFuncionando() throws {
        let ruta = rutaTemporal()
        do {
            let bd = try BaseDatos(ruta: ruta)
            try bd.registrar(pregunta("de antes"))
        }
        _ = try consultaDirecta(ruta, "PRAGMA user_version = 0")
        XCTAssertEqual(try consultaDirecta(ruta, "PRAGMA user_version"), ["0"])

        let bd = try BaseDatos(ruta: ruta)
        XCTAssertEqual(bd.preguntas(desde: nil).map(\.original), ["de antes"])
        XCTAssertNoThrow(try bd.registrar(pregunta("de después")))
        XCTAssertEqual(try consultaDirecta(ruta, "PRAGMA user_version"), ["1"])
    }

    // MARK: - X2: BD dañada

    /// Crea una BD con datos reales, la cierra y llena de basura la página `raiz` de
    /// `objeto` (una tabla o un índice), sin tocar la cabecera.
    private func bdConPaginaDanada(raizDe objeto: String) throws -> String {
        let ruta = rutaTemporal()
        do {
            let bd = try BaseDatos(ruta: ruta)
            for archivo in ["lexico_v0.7.txt", "reglas_v0.7.txt", "vocab_es_v0.7.txt", "senales_semana1.txt"] {
                try bd.cargar(archivo: archivoDatos(archivo))
            }
        }
        let tamano = try XCTUnwrap(Int(try consultaDirecta(ruta, "PRAGMA page_size").first ?? ""))
        let raiz = try XCTUnwrap(Int(try consultaDirecta(
            ruta, "SELECT rootpage FROM sqlite_master WHERE name = '\(objeto)'"
        ).first ?? ""))
        XCTAssertGreaterThan(raiz, 1, "la página 1 tiene la cabecera")

        let archivo = try FileHandle(forWritingTo: URL(fileURLWithPath: ruta))
        defer { try? archivo.close() }
        try archivo.seek(toOffset: UInt64((raiz - 1) * tamano))
        try archivo.write(contentsOf: Data(repeating: 0xA5, count: tamano))
        return ruta
    }

    private func assertDanada(_ ruta: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try BaseDatos(ruta: ruta), file: file, line: line) { error in
            guard case ErrorBD.apertura(let mensaje) = error else {
                return XCTFail("se esperaba ErrorBD.apertura y llegó \(error)", file: file, line: line)
            }
            XCTAssertTrue(mensaje.hasPrefix("La base de datos está dañada ("), mensaje, file: file, line: line)
            XCTAssertTrue(mensaje.hasSuffix("Bórrela y ejecute `axios inicializar`."), mensaje, file: file, line: line)
        }
    }

    func testBDConLaTablaLexicoDanadaNoSeAbre() throws {
        assertDanada(try bdConPaginaDanada(raizDe: "lexico"))
    }

    func testBDConUnIndiceDanadoNoSeAbre() throws {
        assertDanada(try bdConPaginaDanada(raizDe: "idx_lexico_forma"))
    }

    /// Un archivo que no es una BD no está "dañado": no se aconseja borrarlo.
    func testUnArchivoQueNoEsUnaBDNoSeDaPorDanado() throws {
        let ruta = rutaTemporal()
        try Data("no soy una base de datos, soy un texto cualquiera\n".utf8).write(to: URL(fileURLWithPath: ruta))
        XCTAssertThrowsError(try BaseDatos(ruta: ruta)) { error in
            guard case ErrorBD.apertura(let mensaje) = error else {
                return XCTFail("se esperaba ErrorBD.apertura y llegó \(error)")
            }
            XCTAssertFalse(mensaje.contains("Bórrela"), mensaje)
        }
    }

    // MARK: - X3: preguntas gigantes

    func testPreguntaGiganteSeGuardaRecortada() throws {
        let bd = try BaseDatos(ruta: ":memory:")
        let cli = CLI(bd: bd, raizDatos: try raizRepo().appendingPathComponent("data"))
        let gigante = String(repeating: "a", count: 100_000)

        let salida = cli.ejecutar(["traducir", gigante])

        XCTAssertTrue(salida.contains("100000 caracteres"), "la validación usa la entrada completa")
        let guardada = try XCTUnwrap(bd.preguntas(desde: nil).first)
        XCTAssertEqual(guardada.original.count, BaseDatos.maximoOriginal)
        XCTAssertTrue(guardada.original.hasSuffix("…"))
        let traza = try XCTUnwrap(guardada.traza)
        XCTAssertLessThanOrEqual(traza.count, BaseDatos.maximoTraza)
        XCTAssertTrue(traza.hasSuffix("…"))

        // Una pregunta normal se guarda tal cual.
        _ = cli.ejecutar(["traducir", "¿Cuándo llegan?"])
        XCTAssertEqual(bd.preguntas(desde: nil).last?.original, "¿Cuándo llegan?")
    }

    // MARK: - Carpeta de solo lectura

    /// Una BD ya creada (en modo WAL) dentro de una carpeta sin permiso de escritura se
    /// tiene que poder leer; escribir falla con un error, no se pierde nada en silencio.
    func testBDEnCarpetaDeSoloLecturaSePuedeLeer() throws {
        #if os(Windows)
        throw XCTSkip("Windows no aplica los permisos POSIX de las carpetas")
        #else
        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: carpeta.path)
            try? FileManager.default.removeItem(at: carpeta)
        }
        let ruta = rutaSistema(carpeta.appendingPathComponent("axios.db"))
        do {
            let bd = try BaseDatos(ruta: ruta)
            try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
            try bd.registrar(pregunta("antes de cerrar la carpeta"))
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: carpeta.path)
        try XCTSkipIf(FileManager.default.isWritableFile(atPath: carpeta.path), "el usuario puede escribir igual (root)")

        let bd = try BaseDatos(ruta: ruta)
        XCTAssertEqual(bd.preguntas(desde: nil).map(\.original), ["antes de cerrar la carpeta"])
        XCTAssertEqual(bd.traduccion(es: "nave", lengua: .kethari, en: nil), "kum")
        XCTAssertThrowsError(try bd.registrar(pregunta("no cabe")))
        #endif
    }

    // MARK: - El -wal de un proceso que no cerró

    private func tamanoWAL(_ ruta: String) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: ruta + "-wal")[.size] as? Int) ?? 0
    }

    /// `cerrar()` pasa el `-wal` al archivo principal: una copia de solo `axios.db` tiene
    /// los datos. Antes, el programa terminaba con `exit()` sin cerrar y todo quedaba en
    /// el `-wal`.
    func testCerrarDejaLosDatosEnElArchivoPrincipal() throws {
        let ruta = rutaTemporal()
        let bd = try BaseDatos(ruta: ruta)
        try bd.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        XCTAssertGreaterThan(tamanoWAL(ruta), 0, "mientras está abierta, los datos van al -wal")

        bd.cerrar()
        XCTAssertEqual(tamanoWAL(ruta), 0)

        let copia = rutaTemporal()
        try FileManager.default.copyItem(atPath: ruta, toPath: copia)
        XCTAssertEqual(try BaseDatos(ruta: copia).traduccion(es: "nave", lengua: .kethari, en: nil), "kum")
    }

    /// Un proceso escribió y no cerró (quedó el `-wal` con los datos) y luego el archivo
    /// pasa a solo lectura: la BD se lee entera, no la versión vieja del archivo principal.
    func testBDDeSoloLecturaConWALPendienteVeLosDatos() throws {
        #if os(Windows)
        throw XCTSkip("Windows no aplica los permisos POSIX")
        #else
        let ruta = rutaTemporal()
        let escritora = try BaseDatos(ruta: ruta)
        try escritora.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        try escritora.registrar(pregunta("sin cerrar"))
        XCTAssertGreaterThan(tamanoWAL(ruta), 0)

        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: ruta)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: ruta)
            escritora.cerrar()
        }
        try XCTSkipIf(FileManager.default.isWritableFile(atPath: ruta), "el usuario puede escribir igual (root)")

        let lectora = try BaseDatos(ruta: ruta)
        XCTAssertEqual(lectora.preguntas(desde: nil).map(\.original), ["sin cerrar"])
        XCTAssertEqual(lectora.traduccion(es: "nave", lengua: .kethari, en: nil), "kum")
        XCTAssertThrowsError(try lectora.registrar(pregunta("no cabe")))
        #endif
    }

    /// Lo mismo con la carpeta sin permiso de escritura.
    func testCarpetaDeSoloLecturaConWALPendienteVeLosDatos() throws {
        #if os(Windows)
        throw XCTSkip("Windows no aplica los permisos POSIX de las carpetas")
        #else
        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: carpeta) }
        let ruta = rutaSistema(carpeta.appendingPathComponent("axios.db"))
        let escritora = try BaseDatos(ruta: ruta)
        try escritora.cargar(archivo: archivoDatos("lexico_v0.7.txt"))
        try escritora.registrar(pregunta("sin cerrar"))

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: carpeta.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: carpeta.path)
            escritora.cerrar()
        }
        try XCTSkipIf(FileManager.default.isWritableFile(atPath: carpeta.path), "el usuario puede escribir igual (root)")

        let lectora = try BaseDatos(ruta: ruta)
        XCTAssertEqual(lectora.preguntas(desde: nil).map(\.original), ["sin cerrar"])
        XCTAssertEqual(lectora.traduccion(es: "nave", lengua: .kethari, en: nil), "kum")
        #endif
    }
}
