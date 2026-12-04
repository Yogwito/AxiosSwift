import XCTest
import Foundation
@testable import AxiosCore

final class CLITests: XCTestCase {
    // Fechas a mediodía UTC; la CLI de los tests muestra las fechas en UTC (ver nuevaCLI).
    private let t0 = Date(timeIntervalSince1970: 1_763_467_200) // 2025-11-18 12:00 UTC
    private let t1 = Date(timeIntervalSince1970: 1_764_072_000) // 2025-11-25 12:00 UTC

    private func nuevaCLI(traductor: CLI.Traductor? = nil) throws -> (CLI, BaseDatos) {
        let bd = try BaseDatos(ruta: ":memory:")
        bd.reloj = { [t0] in t0 }
        // Zona horaria fija: las fechas mostradas no dependen de la máquina que corre el test.
        let cli = CLI(
            bd: bd, traductor: traductor, raizDatos: try raizRepo().appendingPathComponent("data"),
            zonaHoraria: TimeZone(identifier: "UTC")!
        )
        return (cli, bd)
    }

    // MARK: - Ayuda

    func testSinArgumentosYOrdenDesconocidaMuestranLaAyuda() throws {
        let (cli, _) = try nuevaCLI()
        XCTAssertTrue(cli.ejecutar([]).contains(CLI.ayuda))
        XCTAssertTrue(cli.ejecutar(["ayuda"]).contains(CLI.ayuda))

        let desconocida = cli.ejecutar(["xyz"])
        XCTAssertTrue(desconocida.contains(CLI.ayuda))
        XCTAssertTrue(desconocida.contains("xyz"))
        for orden in ["traducir", "cargar", "inicializar", "historial", "palabra"] {
            XCTAssertTrue(CLI.ayuda.contains(orden), orden)
        }
    }

    // MARK: - inicializar / cargar / palabra

    func testInicializarYPalabraNave() throws {
        let (cli, _) = try nuevaCLI()
        let salida = cli.ejecutar(["inicializar"])
        XCTAssertTrue(salida.contains("lexico_v0.7.txt"), salida)
        XCTAssertTrue(salida.contains("reglas_v0.7.txt"), salida)
        XCTAssertTrue(salida.contains("senales_semana1.txt"), salida)
        XCTAssertFalse(salida.contains("senales_semana2.txt"), salida)
        XCTAssertFalse(salida.contains("Error"), salida)

        let nave = cli.ejecutar(["palabra", "nave"])
        XCTAssertTrue(nave.contains("kum"), nave)
        XCTAssertTrue(nave.contains("gor"), nave)
    }

    func testInicializarCargaElVocabularioEspanol() throws {
        let (cli, bd) = try nuevaCLI()
        let salida = cli.ejecutar(["inicializar"])
        XCTAssertTrue(salida.contains("Archivo: vocab_es_v0.7.txt\n  tipo: vocab_es\n  versión: 0.7\n  nuevas: 117"), salida)
        XCTAssertFalse(salida.contains("Error"), salida)
        XCTAssertEqual(bd.entradasEspanol(forma: "van").first?.lemas, ["ir"])
    }

    func testCargarSemana2YPalabraTeka() throws {
        let (cli, bd) = try nuevaCLI()
        _ = cli.ejecutar(["inicializar"])

        bd.reloj = { [t1] in t1 }
        let semana2 = try raizRepo().appendingPathComponent("data").appendingPathComponent("senales_semana2.txt")
        let carga = cli.ejecutar(["cargar", rutaSistema(semana2)])
        XCTAssertTrue(carga.contains("tipo: senales"), carga)
        XCTAssertTrue(carga.contains("versión: 0.8"), carga)
        XCTAssertTrue(carga.contains("nuevas: 7"), carga)
        XCTAssertTrue(carga.contains("errores: 0"), carga)

        let teka = cli.ejecutar(["palabra", "teka"])
        XCTAssertTrue(teka.contains("español: territorio reclamado"), teka)
        XCTAssertTrue(teka.contains("teka = tierra  [2025-11-18 → 2025-11-25]  (lexico_v0.7.txt)"), teka)
        XCTAssertTrue(teka.contains("teka = territorio reclamado  [2025-11-25 → vigente]  (senales_semana2.txt)"), teka)
        XCTAssertTrue(teka.contains("día 8 kethari: iresh tekaesh nuthal"), teka)
    }

    func testCargarRutaInexistenteNoCrashea() throws {
        let (cli, _) = try nuevaCLI()
        let ruta = rutaSistema(FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let salida = cli.ejecutar(["cargar", ruta])
        XCTAssertTrue(salida.hasPrefix("Error al cargar"), salida)
        XCTAssertTrue(salida.contains("no se encontró el archivo"), salida)

        XCTAssertEqual(cli.ejecutar(["cargar"]), "Uso: cargar <archivo>")
    }

    func testPalabraDesconocida() throws {
        let (cli, _) = try nuevaCLI()
        XCTAssertTrue(cli.ejecutar(["palabra", "telescopio"]).contains("No se sabe nada de 'telescopio'"))
    }

    // MARK: - palabra: señales con variantes de las reglas

    /// CLI con léxico, reglas, semana 1 y semana 2 cargados.
    private func cliCompleta() throws -> CLI {
        let (cli, bd) = try nuevaCLI()
        _ = cli.ejecutar(["inicializar"])
        bd.reloj = { [t1] in t1 }
        let semana2 = try raizRepo().appendingPathComponent("data").appendingPathComponent("senales_semana2.txt")
        _ = cli.ejecutar(["cargar", rutaSistema(semana2)])
        return cli
    }

    /// Líneas de la sección "Señales:" de la salida de `palabra`.
    private func lineasSenales(_ salida: String) -> [String] {
        guard let inicio = salida.range(of: "Señales:\n") else { return [] }
        return salida[inicio.upperBound...].split(separator: "\n").map {
            $0.trimmingCharacters(in: .whitespaces)
        }
    }

    func testPalabraTekaEncuentraElPlural() throws {
        let salida = try cliCompleta().ejecutar(["palabra", "teka"])
        XCTAssertEqual(lineasSenales(salida), ["día 8 kethari: iresh tekaesh nuthal"], salida)
    }

    func testPalabraThalEncuentraLaNegacion() throws {
        let salida = try cliCompleta().ejecutar(["palabra", "thal"])
        XCTAssertEqual(lineasSenales(salida), [
            "día 2 kethari: anul parn thal",
            "día 8 kethari: iresh tekaesh nuthal",
        ], salida)
    }

    func testPalabraIrNoConfundeConIresh() throws {
        let salida = try cliCompleta().ejecutar(["palabra", "ir"])
        XCTAssertEqual(lineasSenales(salida), ["día 9 kethari: ir yorr mi ka"], salida)
        XCTAssertFalse(salida.contains("iresh"), salida)
    }

    func testPalabraAnNoConfundeConAnirNiAnul() throws {
        let salida = try cliCompleta().ejecutar(["palabra", "an"])
        let senales = lineasSenales(salida).filter { $0.contains("kethari") }
        XCTAssertEqual(senales, [], salida)
        XCTAssertFalse(salida.contains("anir"), salida)
        XCTAssertFalse(salida.contains("anul"), salida)
    }

    func testVariantesSalenDeLasReglas() throws {
        let (cli, bd) = try nuevaCLI()
        XCTAssertEqual(bd.variantes(de: "teka", lengua: .kethari), ["teka"], "sin reglas cargadas no hay variantes")

        _ = cli.ejecutar(["inicializar"])
        let variantes = bd.variantes(de: "teka", lengua: .kethari)
        XCTAssertEqual(variantes.count, 8, "forma + 3 sufijos, y las 4 con negación: \(variantes)")
        XCTAssertTrue(variantes.contains("tekaesh"))
        XCTAssertTrue(variantes.contains("nuteka"))
        XCTAssertEqual(bd.variantes(de: "mak", lengua: .ozh), ["mak"], "ozh no tiene sufijos ni prefijo de negación")
        XCTAssertFalse(bd.variantes(de: "ir", lengua: .kethari).contains("iresh"), "iresh es palabra propia del léxico")
    }

    // MARK: - validar

    func testValidar() throws {
        let (cli, _) = try nuevaCLI()
        _ = cli.ejecutar(["inicializar"])

        let valida = cli.ejecutar(["validar", "kethari", "kom ulesh vinime ka"])
        XCTAssertTrue(valida.hasPrefix("válida: "), valida)
        XCTAssertTrue(valida.contains("[INT kom]"), valida)

        let invalida = cli.ejecutar(["validar", "ozh", "lom oruvi ilu"])
        XCTAssertTrue(invalida.hasPrefix("inválida (columna 5): "), invalida)
        XCTAssertTrue(invalida.contains("partícula"), invalida)

        XCTAssertTrue(cli.ejecutar(["validar", "klingon", "x"]).hasPrefix("Uso: validar"))
        XCTAssertTrue(cli.ejecutar(["validar"]).hasPrefix("Uso: validar"))
        XCTAssertTrue(CLI.ayuda.contains("validar"))
    }

    // MARK: - traducir

    func testEtiquetasDeResultado() {
        XCTAssertEqual(CLI.resultado(nil, valida: false), "—   [sin traducción]")
        XCTAssertEqual(CLI.resultado("", valida: true), "—   [sin traducción]")
        XCTAssertEqual(CLI.resultado("kom vinime ka", valida: true), "kom vinime ka   [válida]")
        XCTAssertEqual(CLI.resultado("kom vinime", valida: false), "kom vinime   [rechazada por el validador]")
    }

    func testTraducirConValidadorQueRechazaUnaLengua() throws {
        let falso: CLI.Traductor = { pregunta, bd, _ in
            RegistroPregunta(
                fecha: bd.reloj(), original: pregunta, kethari: "kom vinime ka", ozh: "wem sur",
                validaK: true, validaO: false, motivo: "ozh: falta la partícula de pregunta"
            )
        }
        let (cli, _) = try nuevaCLI(traductor: falso)
        let salida = cli.ejecutar(["traducir", "cuando llegan"])
        XCTAssertTrue(salida.contains("Kethari: kom vinime ka   [válida]"), salida)
        XCTAssertTrue(salida.contains("Ozh:     wem sur   [rechazada por el validador]"), salida)
        XCTAssertTrue(salida.contains("Motivo:  ozh: falta la partícula de pregunta"), salida)
    }

    func testTraducirSinTraductorRegistraYApareceEnHistorial() throws {
        let (cli, bd) = try nuevaCLI()
        let salida = cli.ejecutar(["traducir", "¿Cuándo llegan?"])
        XCTAssertTrue(salida.contains("Kethari: —   [sin traducción]"), salida)
        XCTAssertTrue(salida.contains("Ozh:     —   [sin traducción]"), salida)
        XCTAssertTrue(salida.contains("Motivo:  traductor no integrado todavía"), salida)

        let registradas = bd.preguntas(desde: nil)
        XCTAssertEqual(registradas.count, 1)
        XCTAssertEqual(registradas.first?.original, "¿Cuándo llegan?")
        XCTAssertEqual(registradas.first?.traza, "[entrada] ¿Cuándo llegan?")

        let historial = cli.ejecutar(["historial"])
        XCTAssertTrue(historial.contains("¿Cuándo llegan?"), historial)
        XCTAssertTrue(historial.contains("K: — | O: —"), historial)
        XCTAssertTrue(historial.contains("[traductor no integrado todavía]"), historial)
        XCTAssertTrue(historial.hasPrefix("#1  2025-11-1"), historial)
    }

    func testTraducirVacioSeRegistra() throws {
        let (cli, bd) = try nuevaCLI()
        let salida = cli.ejecutar(["traducir", ""])
        XCTAssertTrue(salida.contains("Motivo:  pregunta vacía"), salida)
        _ = cli.ejecutar(["traducir"])

        let registradas = bd.preguntas(desde: nil)
        XCTAssertEqual(registradas.count, 2)
        XCTAssertEqual(registradas.map(\.motivo), ["pregunta vacía", "pregunta vacía"])
    }

    // MARK: - Límite de longitud de la pregunta

    /// Traductor falso que cuenta cuántas veces se le llama.
    private final class Contador {
        var llamadas = 0
        var traductor: CLI.Traductor {
            { [self] pregunta, bd, _ in
                llamadas += 1
                return RegistroPregunta(fecha: bd.reloj(), original: pregunta, motivo: "traducida")
            }
        }
    }

    func testPreguntaDe499Y500CaracteresSeTraduce() throws {
        for n in [499, CLI.longitudMaxima] {
            let contador = Contador()
            let (cli, bd) = try nuevaCLI(traductor: contador.traductor)
            let salida = cli.ejecutar(["traducir", String(repeating: "a", count: n)])
            XCTAssertEqual(contador.llamadas, 1, "\(n) caracteres")
            XCTAssertFalse(salida.contains("demasiado larga"), salida)
            XCTAssertEqual(bd.preguntas(desde: nil).map(\.motivo), ["traducida"])
        }
    }

    /// Con 501 caracteres no se traduce (C1 del barrido: una entrada larga tardaba
    /// minutos), pero la pregunta se registra completa con el motivo.
    func testPreguntaDe501CaracteresSeRegistraSinTraducir() throws {
        let contador = Contador()
        let (cli, bd) = try nuevaCLI(traductor: contador.traductor)
        let larga = String(repeating: "a", count: CLI.longitudMaxima + 1)
        let salida = cli.ejecutar(["traducir", larga])

        XCTAssertEqual(contador.llamadas, 0)
        XCTAssertTrue(salida.contains("Motivo:  pregunta demasiado larga (501 caracteres; máximo 500)"), salida)
        let r = try XCTUnwrap(bd.preguntas(desde: nil).first)
        XCTAssertEqual(r.original, larga)
        XCTAssertEqual(r.motivo, "pregunta demasiado larga (501 caracteres; máximo 500)")
        XCTAssertNil(r.kethari)
        XCTAssertNil(r.ozh)
    }

    /// Informe de seguridad 3, N7: el límite de 500 caracteres no dejaba la fase
    /// `[limite]` en la traza, como sí hacen los límites de palabras y de letras del pipeline.
    func testLimiteDeCaracteresDejaLaFaseLimiteEnLaTraza() throws {
        let (cli, bd) = try nuevaCLI(traductor: Contador().traductor)
        let larga = String(repeating: "a", count: CLI.longitudMaxima + 1)
        let linea = "[limite] error · pregunta demasiado larga (501 caracteres; máximo 500)"

        let salida = cli.ejecutar(["traducir", larga, "--traza"])
        XCTAssertTrue(salida.contains(linea), salida)
        let r = try XCTUnwrap(bd.preguntas(desde: nil).first)
        XCTAssertTrue(r.traza?.contains("limite") == true, r.traza ?? "")
    }

    /// Los espacios de los extremos no cuentan, igual que para la pregunta vacía.
    func testLosEspaciosDeLosExtremosNoCuentan() throws {
        let contador = Contador()
        let (cli, _) = try nuevaCLI(traductor: contador.traductor)
        _ = cli.ejecutar(["traducir", "   " + String(repeating: "a", count: CLI.longitudMaxima) + "   "])
        XCTAssertEqual(contador.llamadas, 1)
    }

    func testTraducirConTrazaMuestraLasFases() throws {
        let (cli, _) = try nuevaCLI()
        let salida = cli.ejecutar(["traducir", "cuando llegan", "--traza"])
        XCTAssertTrue(salida.hasPrefix("[entrada] cuando llegan"), salida)

        let sinTraza = cli.ejecutar(["traducir", "cuando llegan"])
        XCTAssertFalse(sinTraza.contains("[entrada]"), sinTraza)
    }

    func testTraducirConTraductorFalso() throws {
        let falso: CLI.Traductor = { pregunta, bd, traza in
            traza.agregar(fase: "lexico", salida: "2 tokens")
            return RegistroPregunta(
                fecha: bd.reloj(), original: pregunta, normalizada: "cuando llegan",
                correcciones: [Correccion(original: "cuado", corregida: "cuando", distancia: 1)],
                kethari: "kom vinime ka", ozh: "ʔasur mar wem", validaK: true, validaO: true
            )
        }
        let (cli, bd) = try nuevaCLI(traductor: falso)
        let salida = cli.ejecutar(["traducir", "cuado llegan", "--traza"])

        XCTAssertTrue(salida.contains("[entrada] cuado llegan"), salida)
        XCTAssertTrue(salida.contains("[lexico] 2 tokens"), salida)
        XCTAssertTrue(salida.contains("Kethari: kom vinime ka   [válida]"), salida)
        XCTAssertTrue(salida.contains("Ozh:     ʔasur mar wem   [válida]"), salida)
        XCTAssertFalse(salida.contains("Motivo:"), salida)

        let r = try XCTUnwrap(bd.preguntas(desde: nil).first)
        XCTAssertEqual(r.kethari, "kom vinime ka")
        XCTAssertEqual(r.ozh, "ʔasur mar wem")
        XCTAssertTrue(r.validaK && r.validaO)
        XCTAssertEqual(r.correcciones.first?.corregida, "cuando")
        XCTAssertEqual(r.traza, "[entrada] cuado llegan\n[lexico] 2 tokens")
    }

    func testCorreccionesSeMuestranSinTraza() throws {
        let (cli, _) = try nuevaCLI(traductor: Pipeline.traducir)
        _ = cli.ejecutar(["inicializar"])

        let salida = cli.ejecutar(["traducir", "¿Cuántas nabes enviaron?"])
        let lineas = salida.components(separatedBy: "\n")
        XCTAssertEqual(lineas.first, "Corregido: nabes → naves", salida)
        XCTAssertTrue(lineas.count > 1 && lineas[1].hasPrefix("Kethari: "), salida)

        let sinErrores = cli.ejecutar(["traducir", "queremos paz"])
        XCTAssertFalse(sinErrores.contains("Corregido:"), sinErrores)
    }

    func testVariasCorreccionesVanSeparadasPorComa() throws {
        let falso: CLI.Traductor = { pregunta, bd, _ in
            RegistroPregunta(
                fecha: bd.reloj(), original: pregunta,
                correcciones: [
                    Correccion(original: "cuado", corregida: "cuando", distancia: 1),
                    Correccion(original: "nabes", corregida: "naves", distancia: 1),
                ]
            )
        }
        let (cli, _) = try nuevaCLI(traductor: falso)
        let salida = cli.ejecutar(["traducir", "cuado llegan las nabes", "--traza"])
        XCTAssertTrue(salida.contains("\n\nCorregido: cuado → cuando, nabes → naves\nKethari: "), salida)
    }

    func testConElPipelineCadaPreguntaSeRegistraUnaVez() throws {
        let (cli, bd) = try nuevaCLI(traductor: Pipeline.traducir)
        _ = cli.ejecutar(["inicializar"])

        // Una que se traduce, una con número fuera de rango, una con palabra desconocida y una vacía.
        let preguntas = ["queremos paz", "llegaron 15000 naves", "¿Tienen telescopio?", ""]
        for (i, pregunta) in preguntas.enumerated() {
            let salida = cli.ejecutar(["traducir", pregunta])
            XCTAssertTrue(salida.contains("Registrada como #\(i + 1)"), salida)
            XCTAssertEqual(bd.preguntas(desde: nil).count, i + 1, pregunta)
        }
        let motivos = bd.preguntas(desde: nil).map(\.motivo)
        XCTAssertNil(motivos[0])
        XCTAssertTrue(motivos[2]?.contains("palabra desconocida") ?? false, "\(motivos)")
        XCTAssertEqual(motivos[3], "pregunta vacía")
    }

    // MARK: - retro

    func testRetroKethariPregunta() throws {
        let (cli, _) = try nuevaCLI()
        _ = cli.ejecutar(["inicializar"])
        let salida = cli.ejecutar(["retro", "kethari", "kom ulesh vinime ka"])
        XCTAssertTrue(salida.hasPrefix("español: "), salida)
        XCTAssertTrue(salida.contains("cuándo"), salida)
        XCTAssertTrue(salida.contains("ustedes"), salida)
        XCTAssertTrue(salida.contains("estructura: [INT kom] [S ulesh] [V vinime] [PREG]"), salida)
    }

    func testRetroOzh() throws {
        let (cli, _) = try nuevaCLI()
        _ = cli.ejecutar(["inicializar"])
        let salida = cli.ejecutar(["retro", "ozh", "lom tho oruvi ilu"])
        XCTAssertTrue(salida.hasPrefix("español: "), salida)
        XCTAssertTrue(salida.contains("paz"), salida)
    }

    func testRetroSegunLaFecha() throws {
        let (cli, bd) = try nuevaCLI()
        _ = cli.ejecutar(["inicializar"])                       // 2025-11-18
        bd.reloj = { [t1] in t1 }
        _ = cli.ejecutar(["cargar", rutaSistema(try archivoDatos("senales_semana2.txt"))]) // 2025-11-25

        let hoy = cli.ejecutar(["retro", "kethari", "iresh tekaesh nuthal"])
        XCTAssertTrue(hoy.contains("territorio reclamado"), hoy)
        XCTAssertFalse(hoy.contains("tierra"), hoy)

        let antes = cli.ejecutar(["retro", "kethari", "iresh tekaesh nuthal", "--fecha", "2025-11-20"])
        XCTAssertTrue(antes.contains("tierra"), antes)
        XCTAssertFalse(antes.contains("territorio"), antes)
        XCTAssertTrue(antes.contains("significados al 2025-11-20"), antes)

        // El mismo día de la carga ya cuenta la corrección.
        let mismoDia = cli.ejecutar(["retro", "kethari", "--fecha", "2025-11-25", "iresh tekaesh nuthal"])
        XCTAssertTrue(mismoDia.contains("territorio reclamado"), mismoDia)
    }

    func testRetroFraseInvalidaMuestraElMotivo() throws {
        let (cli, _) = try nuevaCLI()
        _ = cli.ejecutar(["inicializar"])
        let salida = cli.ejecutar(["retro", "kethari", "kom ulesh vinime"])
        XCTAssertTrue(salida.hasPrefix("inválida"), salida)
        XCTAssertFalse(salida.contains("español:"), salida)
        let motivo = cli.ejecutar(["validar", "kethari", "kom ulesh vinime"])
        XCTAssertEqual(salida, motivo, "retro debe dar el mismo motivo que el validador")
    }

    func testRetroUsoYFechaInvalida() throws {
        let (cli, _) = try nuevaCLI()
        XCTAssertTrue(cli.ejecutar(["retro"]).hasPrefix("Uso: retro"))
        XCTAssertTrue(cli.ejecutar(["retro", "es", "hola"]).hasPrefix("Uso: retro"))
        XCTAssertTrue(cli.ejecutar(["retro", "kethari", "kom ka", "--fecha"]).hasPrefix("Uso: retro"))
        XCTAssertTrue(cli.ejecutar(["retro", "ozh", "x", "--fecha", "ayer"]).hasPrefix("Fecha no válida: 'ayer'"))
        XCTAssertTrue(CLI.ayuda.contains("retro <kethari|ozh>"))
    }

    // MARK: - historial

    func testHistorialFiltrosYFechaInvalida() throws {
        let (cli, _) = try nuevaCLI()
        XCTAssertEqual(cli.ejecutar(["historial"]), "No hay preguntas registradas.")

        _ = cli.ejecutar(["traducir", "cuando llegan"])
        XCTAssertEqual(cli.ejecutar(["historial", "desde", "2099-01-01"]), "No hay preguntas registradas.")
        XCTAssertTrue(cli.ejecutar(["historial", "desde", "2025-01-01"]).contains("cuando llegan"))

        let ayer = cli.ejecutar(["historial", "desde", "ayer"])
        XCTAssertTrue(ayer.hasPrefix("Fecha no válida: 'ayer'"), ayer)
        XCTAssertTrue(cli.ejecutar(["historial", "desde", "2026-13-45"]).hasPrefix("Fecha no válida"))
        XCTAssertEqual(cli.ejecutar(["historial", "hasta", "2026-01-01"]), "Uso: historial [desde AAAA-MM-DD]")
    }

    // MARK: - Robustez (informe de seguridad 2: B2, B3)

    /// B2: el formateador aceptaba "26-1-1" (año 26) y " 2026-12-03". La fecha debe
    /// tener exactamente la forma AAAA-MM-DD y existir.
    func testFechasMalFormadasSeRechazan() throws {
        let (cli, _) = try nuevaCLI()
        for fecha in ["26-1-1", " 2026-12-03", "2026-12-03 ", "2026-1-1", "2026-02-30", "02026-12-03", "2026/12/03"] {
            let h = cli.ejecutar(["historial", "desde", fecha])
            XCTAssertTrue(h.hasPrefix("Fecha no válida"), "historial \(fecha): \(h)")
            let r = cli.ejecutar(["retro", "kethari", "iresh kumesh vinok", "--fecha", fecha])
            XCTAssertTrue(r.hasPrefix("Fecha no válida"), "retro \(fecha): \(r)")
        }
        XCTAssertEqual(cli.ejecutar(["historial", "desde", "2026-12-03"]), "No hay preguntas registradas.")
    }

    /// B3: la CLI salía siempre con código 0. Ahora un error de uso, una orden
    /// desconocida o un archivo que no se puede cargar dan código 1.
    func testCodigoDeSalida() throws {
        let (cli, _) = try nuevaCLI()
        let inexistente = rutaSistema(FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))

        XCTAssertEqual(cli.ejecutarConCodigo(["ayuda"]).codigo, 0)
        XCTAssertEqual(cli.ejecutarConCodigo([]).codigo, 0)
        XCTAssertEqual(cli.ejecutarConCodigo(["foo"]).codigo, 1)
        XCTAssertEqual(cli.ejecutarConCodigo(["cargar"]).codigo, 1)
        XCTAssertEqual(cli.ejecutarConCodigo(["cargar", inexistente]).codigo, 1)
        XCTAssertEqual(cli.ejecutarConCodigo(["historial", "desde", "ayer"]).codigo, 1)
        XCTAssertEqual(cli.ejecutarConCodigo(["validar"]).codigo, 1)
        XCTAssertEqual(cli.ejecutarConCodigo(["palabra"]).codigo, 1)
        XCTAssertEqual(cli.ejecutarConCodigo(["historial"]).codigo, 0)
        // Una pregunta sin traducción o una frase inválida son respuestas, no errores.
        XCTAssertEqual(cli.ejecutarConCodigo(["traducir", "cuando llegan"]).codigo, 0)
        XCTAssertEqual(cli.ejecutarConCodigo(["validar", "kethari", "vin kum"]).codigo, 0)
        // El texto es el mismo que devuelve ejecutar.
        XCTAssertEqual(cli.ejecutarConCodigo(["foo"]).salida, cli.ejecutar(["foo"]))
    }

    func testCargarArchivoBinarioDaCodigoDeError() throws {
        let (cli, _) = try nuevaCLI()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bin")
        try Data([0xFF, 0xFE, 0x00, 0xC3, 0x28]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let r = cli.ejecutarConCodigo(["cargar", rutaSistema(url)])
        XCTAssertEqual(r.codigo, 1, r.salida)
        XCTAssertTrue(r.salida.hasPrefix("Error al cargar"), r.salida)
    }

    // MARK: - Auditoría de robustez

    /// M2: si registrar falla no se muestra ninguna traducción (lo que se muestra está
    /// registrado) y la orden termina con error.
    func testSiNoSePuedeRegistrarNoSeMuestraLaTraduccion() throws {
        let falso: CLI.Traductor = { pregunta, bd, _ in
            RegistroPregunta(
                fecha: bd.reloj(), original: pregunta, kethari: "kom vinime ka", ozh: "ʔasur mar oruvi wem",
                validaK: true, validaO: true
            )
        }
        let (cli, bd) = try nuevaCLI(traductor: falso)
        try bd.prohibirEscrituras()

        let r = cli.ejecutarConCodigo(["traducir", "¿Cuándo llegan?", "--traza"])

        XCTAssertNotEqual(r.codigo, 0)
        XCTAssertFalse(r.salida.contains("Kethari:"), r.salida)
        XCTAssertFalse(r.salida.contains("Ozh:"), r.salida)
        XCTAssertFalse(r.salida.contains("kom vinime ka"), r.salida)
        XCTAssertTrue(r.salida.hasPrefix("Error: no se pudo registrar la pregunta ("), r.salida)
        XCTAssertTrue(r.salida.hasSuffix("). No se transmite nada."), r.salida)
    }

    /// Sin la carpeta data/, un solo mensaje claro y código de error.
    func testInicializarSinCarpetaDataDaUnSoloMensaje() throws {
        let bd = try BaseDatos(ruta: ":memory:")
        let otro = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let cli = CLI(bd: bd, raizDatos: otro.appendingPathComponent("data"))

        let r = cli.ejecutarConCodigo(["inicializar"])

        XCTAssertEqual(r.codigo, 1)
        XCTAssertEqual(r.salida, "No encuentro la carpeta data/ en \(otro.path). Ejecute desde la raíz del repo.")
        XCTAssertEqual(try bd.contarFilas("carga"), 0)
    }

    /// Un inicializar limpio no da avisos: "un" es artículo y numeral, "-amos" presente y
    /// pasado, y eso no es un cambio de categoría.
    func testInicializarNoDaAvisosNiActualizaciones() throws {
        let (cli, _) = try nuevaCLI()
        let primera = cli.ejecutar(["inicializar"])
        XCTAssertFalse(primera.contains("avisos:"), primera)
        XCTAssertFalse(primera.contains("actualizadas: 1"), primera)

        let segunda = cli.ejecutar(["inicializar"])
        XCTAssertFalse(segunda.contains("avisos:"), segunda)
        XCTAssertEqual(segunda.components(separatedBy: "  nuevas: 0").count - 1, 6, segunda)
        XCTAssertEqual(segunda.components(separatedBy: "  actualizadas: 0").count - 1, 6, segunda)
    }
}
